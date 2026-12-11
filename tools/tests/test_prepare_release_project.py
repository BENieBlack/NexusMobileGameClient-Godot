"""prepare_release_project.py のテスト。一時ディレクトリに最小のプロジェクトを作って検査する。

流れ（各テスト共通）: 一時ディレクトリに最小のプロジェクト（debug/・tests/・gdUnit4・godot-sqlite 入り）を作る
  → prepare を実行 → 複製の中身・project.godot・終了コードを確かめる。
実行: python3 -m unittest discover -s tools/tests（make check-deps が先に実行する）
"""
import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import prepare_release_project as prp  # noqa: E402

PROJECT_GODOT = """config_version=5

[autoload]

; 説明のコメント（res://debug/ という文字が入っていても、コメント行はガードしない）
EventBus="*res://core/event_bus.gd"
E2EDriver="*res://debug/e2e_driver.gd"
Toast="*res://core/toast.gd"

[editor_plugins]

enabled=PackedStringArray("res://addons/godot-sqlite/plugin.cfg", "res://addons/gdUnit4/plugin.cfg")

[display]

window/size/viewport_width=1080
"""


class Case(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.root = os.path.realpath(self._tmp.name)
        self.out = os.path.join(self.root, "build", "release-project")
        self.write("project.godot", PROJECT_GODOT)
        self.write("core/event_bus.gd", "extends Node\n")
        self.write("core/toast.gd", "extends Node\n")
        self.write("debug/e2e_driver.gd", "extends Node\n")
        self.write("tests/unit/a_test.gd", "extends Node\n")
        self.write("addons/gdUnit4/plugin.cfg", "")
        self.write("addons/godot-sqlite/plugin.cfg", "")
        self.write("docs/readme.md", "x")
        self.write("Makefile", "x")

    def write(self, rel, text):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    def read_out(self, rel):
        with open(os.path.join(self.out, rel), encoding="utf-8") as f:
            return f.read()

    def run_prepare(self, force=False, out=None):
        """prepare を実行し、(終了コード, 標準出力) を返す。"""
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.prepare(self.root, out or self.out, force)
        return code, buffer.getvalue()

    def snapshot(self):
        """複製の全ファイルの (相対パス, 内容) を返す（冪等性の比較用）。"""
        result = {}
        for directory, _dirs, files in os.walk(self.out):
            for name in files:
                path = os.path.join(directory, name)
                with open(path, encoding="utf-8") as f:
                    result[os.path.relpath(path, self.out)] = f.read()
        return result


class Copy(Case):
    def test_dev_only_things_are_excluded(self):
        """前提: debug/・tests/・gdUnit4・docs・Makefile がある。期待: 複製に無く、実行に要るものは有る。"""
        self.assertEqual(0, self.run_prepare()[0])
        for gone in ["debug", "tests", "addons/gdUnit4", "docs", "Makefile", "build"]:
            self.assertFalse(os.path.exists(os.path.join(self.out, gone)), gone)
        for kept in ["project.godot", "core/event_bus.gd", "addons/godot-sqlite/plugin.cfg"]:
            self.assertTrue(os.path.exists(os.path.join(self.out, kept)), kept)

    def test_idempotent(self):
        """前提: 2 回実行する（2 回目は出力先が既にある）。期待: 同じ結果（build/ 自身を取り込まない）。"""
        self.run_prepare()
        first = self.snapshot()
        self.assertEqual(0, self.run_prepare()[0])
        self.assertEqual(first, self.snapshot())

    def test_source_is_not_modified(self):
        """期待: 元の project.godot は変えない（開発では E2EDriver が要る）。"""
        self.run_prepare()
        with open(os.path.join(self.root, "project.godot"), encoding="utf-8") as f:
            self.assertEqual(PROJECT_GODOT, f.read())


class Transform(Case):
    def test_only_excluded_autoload_removed(self):
        """期待: E2EDriver だけが消え、他の autoload（順序も）は残る。"""
        _, output = self.run_prepare()
        text = self.read_out("project.godot")
        self.assertNotIn('E2EDriver="', text)
        self.assertLess(text.index("EventBus="), text.index("Toast="))
        self.assertIn("E2EDriver", output)

    def test_only_gdunit_plugin_removed(self):
        """期待: editor_plugins から gdUnit4 だけが消え、godot-sqlite は残る。他の節は変わらない。"""
        self.run_prepare()
        text = self.read_out("project.godot")
        self.assertIn(
            'enabled=PackedStringArray("res://addons/godot-sqlite/plugin.cfg")\n', text
        )
        self.assertNotIn("gdUnit4/plugin.cfg", text)
        self.assertIn("window/size/viewport_width=1080", text)

    def test_all_plugins_excluded_gives_empty_array(self):
        """期待: 全部外れても、有効な空の配列になる（Godot が読める形）。"""
        text, _, _ = prp.transform_project_godot(
            '[editor_plugins]\n\nenabled=PackedStringArray("res://addons/gdUnit4/plugin.cfg")\n'
        )
        self.assertIn("enabled=PackedStringArray()", text)


class Guard(Case):
    def test_product_code_referencing_debug_fails(self):
        """前提: 製品コード（core/）が debug/ を参照。期待: 終了コード 1 で、ファイルと行を表示する。"""
        self.write("core/bad.gd", 'extends Node\nconst D = preload("res://debug/e2e_driver.gd")\n')
        code, output = self.run_prepare()
        self.assertEqual(1, code)
        self.assertIn("core/bad.gd:2", output)

    def test_scene_referencing_tests_fails(self):
        """期待: .tscn の tests/ への参照も検出する。"""
        self.write("core/s.tscn", '[ext_resource path="res://tests/x.gd"]\n')
        self.assertEqual(1, self.run_prepare()[0])

    def test_gdunit_reference_fails(self):
        """期待: gdUnit4 への参照も検出する。"""
        self.write("core/g.gd", 'var x = "res://addons/gdUnit4/a.gd"\n')
        self.assertEqual(1, self.run_prepare()[0])

    def test_clean_project_passes(self):
        """期待: 参照が無ければ 0（誤検出しない。project.godot のコメント行は無視）。"""
        self.assertEqual(0, self.run_prepare()[0])


class GuardMissingRefs(Case):
    """複製に実在しない res:// の参照（INCLUDE への入れ忘れ）の検出。"""

    def test_reference_to_non_included_dir_fails(self):
        """前提: 製品コードが INCLUDE に無いディレクトリ（fonts/）を参照。期待: 終了コード 1 で、場所と参照先を表示する。"""
        self.write("core/f.gd", 'var f = load("res://fonts/a.ttf")\n')
        code, output = self.run_prepare()
        self.assertEqual(1, code)
        self.assertIn("core/f.gd:1", output)
        self.assertIn("fonts/a.ttf", output)

    def test_reference_to_existing_file_passes(self):
        """前提: 複製に実在するファイルを参照。期待: 通る（誤検出しない）。"""
        self.write("core/ok.gd", 'var t = preload("res://core/toast.gd")\nvar p = "res://project.godot"\n')
        self.assertEqual(0, self.run_prepare()[0])

    def test_comment_reference_is_ignored(self):
        """期待: .gd の # コメントと project.godot の ; コメントにある参照は見ない。"""
        self.write("core/c.gd", '# res://fonts/a.ttf を使う予定\nextends Node\n')
        self.assertEqual(0, self.run_prepare()[0])

    def test_dynamic_path_is_ignored(self):
        """期待: 動的に組み立てる文字列（%s を含む）は存在を確かめない。"""
        self.write("core/d.gd", 'var p = "res://fonts/%s.ttf" % name\n')
        self.assertEqual(0, self.run_prepare()[0])


class Classification(Case):
    """未分類のトップレベル・アドオンは失敗にする（足し忘れを必ず気付かせる）。"""

    def test_unclassified_top_level_fails(self):
        """前提: INCLUDE にも EXCLUDE にも無いトップレベル（fonts/）。期待: 終了コード 1、名前と追加先を表示し、複製は作らない。"""
        self.write("fonts/a.ttf", "x")
        code, output = self.run_prepare()
        self.assertEqual(1, code)
        self.assertIn("fonts", output)
        self.assertIn("INCLUDE / EXCLUDE", output)
        self.assertFalse(os.path.exists(self.out))

    def test_unclassified_addon_fails(self):
        """前提: ADDONS_* に無いアドオン（newaddon）。期待: 終了コード 1。git 管理外で入るもの（gdUnit4 のように）も対象。"""
        self.write("addons/newaddon/plugin.cfg", "")
        code, output = self.run_prepare()
        self.assertEqual(1, code)
        self.assertIn("addons/newaddon", output)

    def test_classified_passes(self):
        """期待: 分類済み（setUp の構成）なら通る。アドオンのファイル（addons/README.md）は分類の対象外。"""
        self.write("addons/README.md", "x")
        self.assertEqual(0, self.run_prepare()[0])

    def test_os_junk_ignored_without_git(self):
        """前提: git が無い（listdir の経路）で .DS_Store がある。期待: 失敗しない。"""
        self.write(".DS_Store", "x")
        self.assertEqual(0, self.run_prepare()[0])

    @unittest.skipUnless(shutil.which("git"), "git が無い")
    def test_untracked_junk_ignored_with_git(self):
        """前提: git 管理下で、未追跡の個人ファイル（notes.txt）がある。期待: 失敗しない。
        管理されている未分類（fonts/）は、git 経由でも検出する。"""
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
        subprocess.run(["git", "init", "-q", self.root], check=True, env=env)
        subprocess.run(["git", "-C", self.root, "add", "-A"], check=True, env=env)
        self.write("notes.txt", "個人のメモ")
        self.assertEqual(0, self.run_prepare()[0])
        self.write("fonts/a.ttf", "x")
        subprocess.run(["git", "-C", self.root, "add", "fonts"], check=True, env=env)
        self.assertEqual(1, self.run_prepare()[0])


class OutProtection(Case):
    def test_root_and_ancestors_rejected(self):
        """期待: リポジトリのルート・その親・/ は --force でも拒否し、何も消さない。"""
        for bad in [self.root, os.path.dirname(self.root), os.path.sep]:
            with self.assertRaises(prp.UsageError):
                prp.check_out_dir(self.root, bad, True)
        self.assertTrue(os.path.exists(os.path.join(self.root, "project.godot")))

    def test_source_dir_rejected_even_with_force(self):
        """期待: 複製元（core/ など）を出力先にできない。"""
        with self.assertRaises(prp.UsageError):
            prp.check_out_dir(self.root, os.path.join(self.root, "core"), True)

    def test_outside_build_needs_force(self):
        """期待: build/ 配下以外は --force が要る。要ると通る。"""
        other = os.path.join(self.root, "other-out")
        with self.assertRaises(prp.UsageError):
            prp.check_out_dir(self.root, other, False)
        self.assertEqual(other, prp.check_out_dir(self.root, other, True))

    def test_main_returns_2_on_bad_out(self):
        """期待: main は不正な出力先で終了コード 2。"""
        with contextlib.redirect_stderr(io.StringIO()):
            code = prp.main(["--root", self.root, "--out", self.root])
        self.assertEqual(2, code)


STUB = "contexts/auth/data/api/embedded_client_secret.gd"
STUB_EMPTY = "extends RefCounted\n\nconst VALUE := \"\"\n"
ENV_NAME = "TEST_RELEASE_SECRET_ENV"
# テスト用の明らかなダミー（本番とは無関係）
DUMMY = "test-secret"


class Product(Case):
    """製品用の複製（--embed-secret-env）。鍵は環境変数から読み、複製のスタブだけに入る。"""

    def setUp(self):
        super().setUp()
        self.write(STUB, STUB_EMPTY)
        self.out = os.path.join(self.root, "build", "release-product")
        patcher = unittest.mock.patch.dict(os.environ, {ENV_NAME: DUMMY})
        patcher.start()
        self.addCleanup(patcher.stop)

    def run_product(self, env=ENV_NAME):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.prepare(self.root, self.out, False, env)
        return code, buffer.getvalue()

    def read_source_stub(self):
        with open(os.path.join(self.root, STUB), encoding="utf-8") as f:
            return f.read()

    def test_secret_is_embedded_only_in_copy(self):
        """期待: 複製のスタブに鍵が入り、元の作業ツリーのスタブは空のまま。コンソールに鍵が出ない。"""
        code, output = self.run_product()
        self.assertEqual(0, code)
        self.assertIn('const VALUE := "%s"' % DUMMY, self.read_out(STUB))
        self.assertEqual(STUB_EMPTY, self.read_source_stub())
        self.assertNotIn(DUMMY, output)

    def test_no_secret_copy_keeps_stub_empty_even_if_env_set(self):
        """期待: 鍵なしの複製は、環境変数があってもスタブが空のまま（鍵なしの複製に鍵が混ざらない）。"""
        self.out = os.path.join(self.root, "build", "release-project")
        code, _output = self.run_prepare()
        self.assertEqual(0, code)
        self.assertEqual(STUB_EMPTY, self.read_out(STUB))

    def test_bad_env_returns_3_and_leaves_no_output(self):
        """期待: 空・未設定・使えない文字なら終了コード 3。先に作った古い複製も消え、新しい複製も作らない。出力に値が出ない。"""
        bad_values = {
            "empty": "",
            "quote": 'ab"cd',
            "backslash": "ab\\cd",
            "space": "ab cd",
            "newline": DUMMY + "\n",
            "non_ascii": "ab\u3042cd",
        }
        for label, value in bad_values.items():
            with self.subTest(label):
                os.makedirs(self.out, exist_ok=True)  # 古い複製
                with unittest.mock.patch.dict(os.environ, {ENV_NAME: value}):
                    code, output = self.run_product()
                self.assertEqual(3, code)
                self.assertFalse(os.path.lexists(self.out))
                if len(value) > 1:
                    self.assertNotIn(value.strip(), output)
        with unittest.mock.patch.dict(os.environ):
            os.environ.pop(ENV_NAME, None)
            os.makedirs(self.out, exist_ok=True)
            code, _output = self.run_product()
        self.assertEqual(3, code)
        self.assertFalse(os.path.lexists(self.out))

    def test_guard_failure_returns_1_and_removes_output(self):
        """期待: ガードが失敗したら終了コード 1 で、製品用の出力先が消える（鍵なしの複製を残さない）。"""
        self.write("core/bad.gd", 'var x = preload("res://nowhere/none.gd")\n')
        code, output = self.run_product()
        self.assertEqual(1, code)
        self.assertFalse(os.path.lexists(self.out))
        self.assertNotIn(DUMMY, output)

    def test_missing_stub_returns_1_and_removes_output(self):
        """期待: スタブが無いと終了コード 1 で、出力先が消える。"""
        os.remove(os.path.join(self.root, STUB))
        code, _output = self.run_product()
        self.assertEqual(1, code)
        self.assertFalse(os.path.lexists(self.out))

    def test_hand_written_stub_returns_1(self):
        """期待: 手で値を書いた（空の定数の行が無い）スタブでは失敗し、複製を残さない。出力に値が出ない。"""
        self.write(STUB, 'extends RefCounted\n\nconst VALUE := "hand-written"\n')
        code, output = self.run_product()
        self.assertEqual(1, code)
        self.assertFalse(os.path.lexists(self.out))
        self.assertNotIn("hand-written", output)

    def test_two_empty_lines_returns_1(self):
        """期待: 空の定数の行が 2 つあると失敗する（ちょうど 1 行の検査）。"""
        self.write(STUB, STUB_EMPTY + 'const VALUE := ""\n')
        code, _output = self.run_product()
        self.assertEqual(1, code)

    def test_substitution_is_literal(self):
        """期待: 置換は固定の文字列で、鍵に \\ や \\1 のような文字があってもそのまま入る（関数単位の検査）。"""
        for secret in ["a\\1b", "\\g<0>", "x\\\\y"]:
            with self.subTest(secret):
                result = prp.embed_secret_text(STUB_EMPTY, secret)
                self.assertIn('const VALUE := "%s"\n' % secret, result)

    def test_crlf_is_kept(self):
        """期待: 改行コード（CRLF）を保ったまま置き換える。"""
        result = prp.embed_secret_text('const VALUE := ""\r\n', DUMMY)
        self.assertEqual('const VALUE := "%s"\r\n' % DUMMY, result)

    def test_guard_runs_before_secret_is_written(self):
        """期待: ガードは鍵を書く前に走る（ガードの失敗の行出力に鍵が出ない）。複製の他のファイルに鍵が入らない。"""
        code, _output = self.run_product()
        self.assertEqual(0, code)
        for directory, _dirs, files in os.walk(self.out):
            for name in files:
                path = os.path.join(directory, name)
                if os.path.relpath(path, self.out) == STUB:
                    continue
                with open(path, encoding="utf-8", errors="replace") as f:
                    self.assertNotIn(DUMMY, f.read())

    def test_usage_error_does_not_remove_anything(self):
        """期待: 出力先の保護で失敗（UsageError）したときは何も消さない（make が固定パスを先に消す）。"""
        with self.assertRaises(prp.UsageError):
            prp.prepare(self.root, self.root, False, ENV_NAME)
        self.assertTrue(os.path.exists(os.path.join(self.root, "project.godot")))

    def test_main_passes_env_name_only(self):
        """期待: main は環境変数の名前を受け取って製品用の複製を作る（接続先の引数も要る）。"""
        self.write_allowlisted_files()
        names = {}
        for key, arg in prp.TRANSPORT_ENV_ARGS:
            names[key] = "TEST_" + key.upper()
        with unittest.mock.patch.dict(os.environ, {n: v for n, v in zip(names.values(), VALID_TRANSPORT.values())}):
            buffer = io.StringIO()
            args = ["--root", self.root, "--out", self.out, "--embed-secret-env", ENV_NAME]
            for key, arg in prp.TRANSPORT_ENV_ARGS:
                args += [arg, names[key]]
            with contextlib.redirect_stdout(buffer):
                code = prp.main(args)
        self.assertEqual(0, code)
        self.assertNotIn(DUMMY, buffer.getvalue())

    def write_allowlisted_files(self):
        """許可リストの行を持つファイルを元のプロジェクトに作る（許可リストの項目は複製に実在が要る）。"""
        for rel, items in prp.LITERAL_ALLOWLIST.items():
            self.write(rel, "extends Node\n" + "".join(text + "\n" for text, _reason in items))


# テスト用の接続先（example.invalid は実在しない予約ドメイン）
VALID_TRANSPORT = {
    "api_base_url": "https://api.example.invalid/api",
    "master_base_url": "https://master.example.invalid",
    "reverb_host": "reverb.example.invalid",
    "reverb_port": "443",
    "reverb_scheme": "wss",
    "reverb_app_key": "test-app-key",
}
NEXUS_SECTION = """
[nexus]

api_base_url="http://localhost:8090/api"
master_base_url="http://localhost:8091"
reverb_host="localhost"
reverb_port="8080"
reverb_scheme="ws"
reverb_app_key="nexus-local-key"
"""


def nexus_text(**overrides):
    """[nexus] だけの project.godot の本文（既定は製品として合格する値。キーに None を渡すと行ごと無くす）。"""
    values = dict(VALID_TRANSPORT)
    values.update(overrides)
    lines = ["config_version=5", "", "[nexus]", ""]
    lines += ['%s="%s"' % (k, v) for k, v in values.items() if v is not None]
    return "\n".join(lines) + "\n"


class Transport(Case):
    """--verify-transport と、製品用の複製への接続先の注入（release-transport-security 設計 3-1〜3-3）。"""

    ENV = {key: "TEST_TRANSPORT_" + key.upper() for key, _arg in prp.TRANSPORT_ENV_ARGS}

    def setUp(self):
        super().setUp()
        self.write(STUB, STUB_EMPTY)
        self.out = os.path.join(self.root, "build", "release-product")
        for rel, items in prp.LITERAL_ALLOWLIST.items():
            self.write(rel, "extends Node\n" + "".join(text + "\n" for text, _reason in items))
        env = {self.ENV[k]: v for k, v in VALID_TRANSPORT.items()}
        env[ENV_NAME] = DUMMY
        patcher = unittest.mock.patch.dict(os.environ, env)
        patcher.start()
        self.addCleanup(patcher.stop)

    def run_product(self):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.prepare(self.root, self.out, False, ENV_NAME, self.ENV)
        return code, buffer.getvalue()

    def make_copy(self, godot_text, extra_files=None, with_allowlist=True):
        """検査用の複製のディレクトリを作って返す。"""
        directory = os.path.join(self.root, "build", "copy")
        shutil.rmtree(directory, ignore_errors=True)
        os.makedirs(directory)
        files = {"project.godot": godot_text}
        if with_allowlist:
            for rel, items in prp.LITERAL_ALLOWLIST.items():
                files[rel] = "extends Node\n" + "".join(text + "\n" for text, _reason in items)
        files.update(extra_files or {})
        for rel, text in files.items():
            path = os.path.join(directory, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
        return directory

    def verify(self, directory, literals_only=False):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = prp.verify_transport(directory, literals_only)
        return code, out.getvalue() + err.getvalue()

    def snapshot_dir(self, directory):
        result = {}
        for d, _dirs, files in os.walk(directory):
            for name in files:
                path = os.path.join(d, name)
                with open(path, encoding="utf-8") as f:
                    result[os.path.relpath(path, directory)] = f.read()
        return result

    # --- 3-1 の 1: [nexus] の接続先 ---

    def test_https_wss_copy_passes_and_is_unchanged(self):
        """期待: https / wss の複製は 0。複製を変えない。値を出さない。"""
        directory = self.make_copy(nexus_text())
        before = self.snapshot_dir(directory)
        code, output = self.verify(directory)
        self.assertEqual(0, code)
        self.assertEqual(before, self.snapshot_dir(directory))
        for key in ("api_base_url", "master_base_url", "reverb_host", "reverb_app_key"):
            self.assertNotIn(VALID_TRANSPORT[key], output)

    def test_scheme_spelling_variants_pass(self):
        """期待: reverb_scheme の https / WSS / wss:// の表記ゆれは ApiConfig と同じく許す。"""
        for scheme in ("https", "WSS", "wss://", "https:"):
            with self.subTest(scheme):
                self.assertEqual(0, self.verify(self.make_copy(nexus_text(reverb_scheme=scheme)))[0])

    def test_bad_nexus_values_fail_with_code_only(self):
        """期待: http・ws・空・localhost・127.0.0.1・キー欠け・[nexus] 無しは 6。出力は理由コードだけで値を含まない。"""
        cases = {
            "api_http": (nexus_text(api_base_url="http://api.example.invalid/api"), "nexus.api_base_url.not_https"),
            "api_empty": (nexus_text(api_base_url=""), "nexus.api_base_url.missing"),
            "api_missing": (nexus_text(api_base_url=None), "nexus.api_base_url.missing"),
            "master_http": (nexus_text(master_base_url="http://master.example.invalid"), "nexus.master_base_url.not_https"),
            "scheme_ws": (nexus_text(reverb_scheme="ws"), "nexus.reverb_scheme.not_wss"),
            "scheme_junk": (nexus_text(reverb_scheme="ftp"), "nexus.reverb_scheme.not_wss"),
            "scheme_missing": (nexus_text(reverb_scheme=None), "nexus.reverb_scheme.missing"),
            "host_localhost": (nexus_text(reverb_host="localhost"), "nexus.reverb_host.local"),
            "host_loopback": (nexus_text(reverb_host="127.0.0.1"), "nexus.reverb_host.local"),
            "host_empty": (nexus_text(reverb_host=""), "nexus.reverb_host.missing"),
            "no_section": ("config_version=5\n", "nexus.section.missing"),
        }
        for label, (text, reason) in cases.items():
            with self.subTest(label):
                code, output = self.verify(self.make_copy(text))
                self.assertEqual(6, code)
                self.assertIn(reason, output)
                for value in ("example.invalid", "localhost", "127.0.0.1", "http://"):
                    self.assertNotIn(value, output)

    def test_missing_dir_and_project_godot_fail(self):
        """期待: 複製のパスが無い・project.godot が無いときも 6（書き出さない側に倒す）。"""
        self.assertEqual(6, self.verify(os.path.join(self.root, "none"))[0])
        directory = self.make_copy(nexus_text())
        os.remove(os.path.join(directory, "project.godot"))
        self.assertEqual(6, self.verify(directory)[0])

    # --- 3-1 の 2: 文字列リテラル ---

    def test_literals_only_ignores_nexus_section(self):
        """期待: --literals-only は [nexus] が開発の値（localhost の http）でも、リテラルが許可の範囲なら 0。"""
        directory = self.make_copy(NEXUS_SECTION)
        self.assertEqual(6, self.verify(directory)[0])
        self.assertEqual(0, self.verify(directory, literals_only=True)[0])

    def test_unlisted_http_literal_fails(self):
        """期待: 許可リストの外のファイルに http:// ・ ws:// を足すと 6（.gd・.tscn・.tres）。値は出ない。"""
        for rel, text in {
            "core/new.gd": 'const A := "http://x.example.invalid"\n',
            "core/new2.gd": 'var b = "ws://x.example.invalid"\n',
            "contexts/a.tscn": 'url = "http://x.example.invalid"\n',
            "assets/a.tres": 'url = "ws://x.example.invalid"\n',
        }.items():
            with self.subTest(rel):
                code, output = self.verify(self.make_copy(nexus_text(), {rel: text}), literals_only=True)
                self.assertEqual(6, code)
                self.assertIn("literal.unlisted (%s:1)" % rel, output)
                self.assertNotIn("example.invalid", output)

    def test_allowlisted_file_with_other_line_fails(self):
        """期待: 許可リストのファイルでも、許可した行以外に足すと 6（行単位の許可）。"""
        rel = "core/data/config/api_config.gd"
        text = "extends Node\n" + "".join(t + "\n" for t, _r in prp.LITERAL_ALLOWLIST[rel])
        text += 'const OTHER := "http://x.example.invalid"\n'
        code, output = self.verify(self.make_copy(nexus_text(), {rel: text}), literals_only=True)
        self.assertEqual(6, code)
        self.assertIn("literal.unlisted (%s:4)" % rel, output)

    def test_trailing_comment_does_not_widen_allowance(self):
        """期待: 許可した行の行末コメントの http:// は無視するが、コードを足した行は許可されない。"""
        rel = "core/data/config/api_config.gd"
        lines = [t for t, _r in prp.LITERAL_ALLOWLIST[rel]]
        ok = "extends Node\n" + "".join(t + "  # http://comment.example.invalid\n" for t in lines)
        self.assertEqual(0, self.verify(self.make_copy(nexus_text(), {rel: ok}), literals_only=True)[0])
        bad = ok + 'var x = "http://x.example.invalid" # ' + lines[0] + "\n"
        self.assertEqual(6, self.verify(self.make_copy(nexus_text(), {rel: bad}), literals_only=True)[0])

    def test_comment_lines_are_ignored(self):
        """期待: コメント（.gd の # と、.tscn・.tres の ;）の http:// ・ ws:// は無視する。"""
        files = {
            "core/c.gd": '# http://x.example.invalid\n\t## ws://x.example.invalid\nvar a = 1 # http://y\n',
            "a.tscn": "; http://x.example.invalid\n",
            "a.tres": "; ws://x.example.invalid\n",
        }
        self.assertEqual(0, self.verify(self.make_copy(nexus_text(), files), literals_only=True)[0])

    def test_hash_inside_string_is_not_a_comment(self):
        """期待: 文字列の中の # はコメントにしない（その後ろの http:// を見落とさない）。"""
        files = {"core/c.gd": 'var a = "#" + "http://x.example.invalid"\n'}
        self.assertEqual(6, self.verify(self.make_copy(nexus_text(), files), literals_only=True)[0])

    def test_secure_schemes_are_not_flagged(self):
        """期待: https:// ・ wss:// は誤検出しない（http:// ・ ws:// の部分文字列ではない）。"""
        files = {"core/c.gd": 'var a = "https://x.example.invalid"\nvar b = "wss://x.example.invalid"\n'}
        self.assertEqual(0, self.verify(self.make_copy(nexus_text(), files), literals_only=True)[0])

    def test_stale_allowlist_entry_fails(self):
        """期待: 許可リストの項目が複製に実在しない（ファイルが無い・行が変わった）と 6。"""
        directory = self.make_copy(nexus_text(), with_allowlist=False)
        code, output = self.verify(directory, literals_only=True)
        self.assertEqual(6, code)
        self.assertIn("allowlist.stale", output)
        rel = "core/data/config/api_config.gd"
        renamed = {rel: "extends Node\nconst DEFAULT_API_BASE_URL := \"https://x\"\n"}
        code, output = self.verify(self.make_copy(nexus_text(), renamed), literals_only=True)
        self.assertEqual(6, code)
        self.assertIn("allowlist.stale (%s)" % rel, output)

    def test_debug_dir_fails(self):
        """期待: 複製に debug/ があると 6。"""
        directory = self.make_copy(nexus_text(), {"debug/e2e_driver.gd": "extends Node\n"})
        code, output = self.verify(directory)
        self.assertEqual(6, code)
        self.assertIn("debug.exists", output)

    # --- 製品用の複製への注入（release-product 相当） ---

    def test_product_writes_nexus_values_and_passes(self):
        """期待: 環境変数の接続先が複製の [nexus] に入り、元の project.godot は変わらない。値は出力に出ない。"""
        before = open(os.path.join(self.root, "project.godot"), encoding="utf-8").read()
        code, output = self.run_product()
        self.assertEqual(0, code)
        values = prp.parse_nexus_section(self.read_out("project.godot"))
        self.assertEqual(VALID_TRANSPORT, values)
        self.assertEqual(0, prp.verify_transport(self.out))
        self.assertEqual(before, open(os.path.join(self.root, "project.godot"), encoding="utf-8").read())
        # scheme は wss / port は数字で、説明文に出る語と重なるので、値を見る対象から外す
        for key in ("api_base_url", "master_base_url", "reverb_host", "reverb_app_key"):
            self.assertNotIn(VALID_TRANSPORT[key], output)
        self.assertNotIn(DUMMY, output)

    def test_product_replaces_existing_nexus_keys(self):
        """期待: 元の [nexus] の開発の値は置き換わり、他のセクションは残る。キーが欠けていれば足す。"""
        self.write("project.godot", PROJECT_GODOT + NEXUS_SECTION.replace('reverb_port="8080"\n', "") + "\n[physics]\n\nx=1\n")
        code, _output = self.run_product()
        self.assertEqual(0, code)
        text = self.read_out("project.godot")
        self.assertEqual(VALID_TRANSPORT, prp.parse_nexus_section(text))
        self.assertIn("[physics]", text)
        self.assertNotIn("localhost", text)

    def test_unset_empty_or_bad_env_returns_5_and_leaves_no_output(self):
        """期待: 接続先の環境変数が未設定・空・不正なら 5。古い複製も消え、出力に値が出ない。"""
        bad = {
            "api_http": ("api_base_url", "http://api.example.invalid/api"),
            "api_quote": ("api_base_url", 'https://a.example.invalid/"x'),
            "master_path": ("master_base_url", "https://master.example.invalid/path"),
            "host_local": ("reverb_host", "localhost"),
            "host_local_dot_upper": ("reverb_host", "LocalHost."),
            "host_127_range": ("reverb_host", "127.1.2.3"),
            "host_any": ("reverb_host", "0.0.0.0"),
            "host_ipv6": ("reverb_host", "::1"),
            "host_dots": ("reverb_host", "a..b"),
            "host_dash": ("reverb_host", "-"),
            "host_dash_end": ("reverb_host", "a.example.invalid-"),
            "api_localhost": ("api_base_url", "https://localhost/api"),
            "api_loopback": ("api_base_url", "https://127.0.0.1:8443/api"),
            "master_localhost": ("master_base_url", "https://LOCALHOST."),
            "api_port_zero": ("api_base_url", "https://api.example.invalid:0/api"),
            "api_port_big": ("api_base_url", "https://api.example.invalid:99999/api"),
            "master_port_big": ("master_base_url", "https://m.example.invalid:70000"),
            "port_text": ("reverb_port", "abc"),
            "port_range": ("reverb_port", "70000"),
            "scheme_ws": ("reverb_scheme", "ws"),
            "key_space": ("reverb_app_key", "a b"),
            "empty": ("reverb_app_key", ""),
            "unset": ("api_base_url", None),
        }
        for label, (key, value) in bad.items():
            with self.subTest(label):
                os.makedirs(self.out, exist_ok=True)
                with unittest.mock.patch.dict(os.environ):
                    if value is None:
                        del os.environ[self.ENV[key]]
                    else:
                        os.environ[self.ENV[key]] = value
                    code, output = self.run_product()
                self.assertEqual(5, code)
                self.assertFalse(os.path.lexists(self.out))
                if value and key not in ("reverb_scheme", "reverb_port"):
                    self.assertNotIn(value, output)

    def test_verify_failure_in_product_removes_output(self):
        """期待: 複製を作った後の検査（リテラル）が不合格なら 6 で、製品用の複製が残らない。"""
        self.write("core/new.gd", 'const A := "http://x.example.invalid"\n')
        code, output = self.run_product()
        self.assertEqual(6, code)
        self.assertFalse(os.path.lexists(self.out))
        self.assertNotIn("example.invalid", output)

    def test_stale_allowlist_in_product_removes_output(self):
        """期待: 許可リストの項目が元に無い（古くなった）と、製品の作成が 6 で失敗し複製が残らない。"""
        os.remove(os.path.join(self.root, "core/data/http/document_url.gd"))
        code, _output = self.run_product()
        self.assertEqual(6, code)
        self.assertFalse(os.path.lexists(self.out))

    # --- 引数 ---

    def test_main_exit_codes(self):
        """期待: main --verify-transport は 0 / 6 を返す。"""
        directory = self.make_copy(nexus_text())
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(0, prp.main(["--verify-transport", directory]))
            self.assertEqual(0, prp.main(["--verify-transport", directory, "--literals-only"]))
            self.assertEqual(6, prp.main(["--verify-transport", self.make_copy(NEXUS_SECTION)]))

    def test_uppercase_insecure_literal_is_detected(self):
        """期待: HTTP:// ・ WS:// も検出する。許可リストの行の大文字違いは許可されない。"""
        for text in ('var a = "HTTP://x.example.invalid"\n', 'var a = "Ws://x.example.invalid"\n'):
            with self.subTest(text):
                files = {"core/c.gd": text}
                self.assertEqual(6, self.verify(self.make_copy(nexus_text(), files), literals_only=True)[0])
        rel = "core/data/http/document_url.gd"
        upper = "extends Node\n" + prp.LITERAL_ALLOWLIST[rel][0][0].upper() + "\n"
        self.assertEqual(6, self.verify(self.make_copy(nexus_text(), {rel: upper}), literals_only=True)[0])

    def test_verify_rejects_local_host_variants(self):
        """期待: 複製の reverb_host が 127.0.0.0/8・0.0.0.0・末尾ドットの localhost でも 6。"""
        for host in ("127.0.0.2", "0.0.0.0", "localhost.", "LOCALHOST"):
            with self.subTest(host):
                self.assertEqual(6, self.verify(self.make_copy(nexus_text(reverb_host=host)))[0])

    def test_usage_errors_return_2(self):
        """期待: --literals-only の単独・他の動作の引数との併用・接続先の引数の一部だけは引数エラー（2）。"""
        directory = self.make_copy(nexus_text())
        cases = [
            ["--literals-only"],
            ["--literals-only", "--out", "build/x"],
            ["--verify-transport", directory, "--out", "x"],
            ["--verify-transport", directory, "--root", "."],
            ["--verify-transport", directory, "--force"],
            ["--verify-transport", directory, "--embed-secret-env", ENV_NAME],
            ["--verify-transport", directory, "--api-base-url-env", "X"],
            ["--verify-transport", directory, "--verify-embedded", directory],
            ["--verify-embedded", directory, "--literals-only"],
            ["--verify-embedded", directory, "--api-base-url-env", "X"],
            ["--out", "build/x", "--api-base-url-env", "X"],
            ["--out", "build/x", "--embed-secret-env", ENV_NAME],
            ["--out", "build/x"] + sum([[a, "X"] for _k, a in prp.TRANSPORT_ENV_ARGS], []),
        ]
        for args in cases:
            with self.subTest(args):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as raised:
                        prp.main(args)
                self.assertEqual(2, raised.exception.code)


class Verify(Case):
    """--verify-embedded（書き出す前の確認）。値を出さず、複製を変えない。"""

    def make_dir(self, stub_text):
        directory = os.path.join(self.root, "build", "copy")
        path = os.path.join(directory, STUB)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if stub_text is not None:
            with open(path, "w", encoding="utf-8") as f:
                f.write(stub_text)
        return directory

    def verify(self, directory):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.verify_embedded(directory)
        return code, buffer.getvalue()

    def test_embedded_returns_0_without_value(self):
        """期待: 鍵入りなら 0。出力に値が出ない。複製は変わらない。"""
        text = 'extends RefCounted\n\nconst VALUE := "%s"\n' % DUMMY
        directory = self.make_dir(text)
        code, output = self.verify(directory)
        self.assertEqual(0, code)
        self.assertNotIn(DUMMY, output)
        with open(os.path.join(directory, STUB), encoding="utf-8") as f:
            self.assertEqual(text, f.read())

    def test_not_embedded_returns_4(self):
        """期待: 空の定数・VALUE の行なし・複数・コメント内・式・static var による上書き・スタブ無しは 4。"""
        cases = {
            "empty": STUB_EMPTY,
            "no_value": "extends RefCounted\n",
            "multiple": 'const VALUE := "%s"\nconst VALUE := "%s"\n' % (DUMMY, DUMMY),
            "comment_only": '# const VALUE := "%s"\n' % DUMMY,
            "comment_and_empty": '# const VALUE := "%s"\nconst VALUE := ""\n' % DUMMY,
            "expression": 'const VALUE := "" + "%s"\n' % DUMMY,
            "static_var": 'const VALUE := "%s"\nstatic var VALUE := ""\n' % DUMMY,
            "indented": '\tconst VALUE := "%s"\n' % DUMMY,
        }
        for label, text in cases.items():
            with self.subTest(label):
                code, output = self.verify(self.make_dir(text))
                self.assertEqual(4, code)
                self.assertNotIn(DUMMY, output)

    def test_missing_stub_and_missing_dir_return_4(self):
        """期待: スタブが無い・複製のパスが無い・ディレクトリでないときも 4（書き出さない側に倒す）。"""
        self.assertEqual(4, self.verify(self.make_dir(None))[0])
        self.assertEqual(4, self.verify(os.path.join(self.root, "no-such-dir"))[0])
        self.assertEqual(4, self.verify(os.path.join(self.root, "Makefile"))[0])

    def test_main_returns_exit_code(self):
        """期待: main --verify-embedded は終了コード 0 / 4 を返す。"""
        directory = self.make_dir('const VALUE := "%s"\n' % DUMMY)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(0, prp.main(["--verify-embedded", directory]))
            self.assertEqual(4, prp.main(["--verify-embedded", os.path.join(self.root, "none")]))

    def test_combined_with_other_args_is_usage_error(self):
        """期待: 他の引数と併用すると引数エラー（終了コード 2）。"""
        directory = self.make_dir(STUB_EMPTY)
        for extra in (["--out", "x"], ["--root", "."], ["--force"], ["--embed-secret-env", ENV_NAME]):
            with self.subTest(extra):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as raised:
                        prp.main(["--verify-embedded", directory] + extra)
                self.assertEqual(2, raised.exception.code)


# QA の webhook の環境変数の名前（実行時・ビルド時）。製品のツールはこれらを読まない（設計 7-3・7-4）。
# 値は実在しない形のダミー（example.invalid は予約ドメイン）
QA_WEBHOOK_ENVS = ("NEXUS_QA_EMBED_REPORT_WEBHOOK_URL", "NEXUS_QA_REPORT_WEBHOOK_URL")
QA_DUMMY_WEBHOOK = "https://example.invalid/dummy-qa-webhook-0000"


class NoQa(Case):
    """qa/ の分類と、製品の複製に QA 専用の部品が無いことの検査（verify_no_qa。設計 7-3・7-4）。"""

    def setUp(self):
        super().setUp()
        self.write(STUB, STUB_EMPTY)
        self.out = os.path.join(self.root, "build", "release-product")
        # QA の部品（元のリポジトリには有る。製品の複製には入らない）と、その autoload の行
        self.write("qa/error_report/qa_error_reporter.gd", "extends Node\n")
        self.write("qa/error_report/embedded_report_webhook.gd", 'class_name EmbeddedReportWebhook\nconst VALUE := ""\n')
        self.write(
            "project.godot",
            PROJECT_GODOT.replace(
                'E2EDriver="*res://debug/e2e_driver.gd"',
                'QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"\nE2EDriver="*res://debug/e2e_driver.gd"',
            ),
        )
        patcher = unittest.mock.patch.dict(os.environ, {ENV_NAME: DUMMY})
        patcher.start()
        self.addCleanup(patcher.stop)

    def run_product(self):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.prepare(self.root, self.out, False, ENV_NAME)
        return code, buffer.getvalue()

    def make_clean_copy(self):
        """製品用の複製を作って返す（verify_no_qa の合格・不合格のテストの土台）。"""
        # 前の汚れた複製（.qa-copy 入りを含む）を消してから作る（make release-product の先頭の rm -rf と同じ。
        # 製品のツールは .qa-copy のある出力先を拒否するため）
        shutil.rmtree(self.out, ignore_errors=True)
        self.assertEqual(0, self.run_product()[0])
        return self.out

    def verify(self, directory):
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = prp.verify_no_qa(directory)
        return code, buffer.getvalue()

    # --- 分類 ---

    def test_qa_is_classified_as_exclude(self):
        """期待: qa が EXCLUDE にあり INCLUDE に無い。分類が無いと未分類で check-release が落ちる。"""
        self.assertIn("qa", prp.EXCLUDE)
        self.assertNotIn("qa", prp.INCLUDE)

    def test_qa_dir_is_not_copied_and_autoload_is_removed(self):
        """前提: 元に qa/ と QaErrorReporter の autoload がある。
        期待: 複製に qa/ が無く、autoload の行が消え、他の autoload は残る。ガード・verify_no_qa も通る。"""
        self.make_clean_copy()
        self.assertFalse(os.path.exists(os.path.join(self.out, "qa")))
        text = self.read_out("project.godot")
        self.assertNotIn("QaErrorReporter", text)
        self.assertIn('Toast="*res://core/toast.gd"', text)

    def test_forbidden_refs_detects_qa_ref(self):
        """前提: 製品のコードが res://qa/ を preload する。 期待: ガード（find_bad_refs）が検出して終了コード 1。"""
        self.write("core/x.gd", 'extends Node\nconst A = preload("res://qa/error_report/qa_error_reporter.gd")\n')
        code, output = self.run_prepare()
        self.assertEqual(1, code)
        self.assertIn("除外したものへの参照", output)

    # --- verify_no_qa: 合格 ---

    def test_clean_product_copy_passes(self):
        """期待: 製品用の複製は verify_no_qa が 0（prepare の中でも呼ばれて通っている）。"""
        directory = self.make_clean_copy()
        code, output = self.verify(directory)
        self.assertEqual(0, code)
        self.assertIn("OK no-qa", output)

    def test_verify_does_not_modify_copy(self):
        """期待: verify_no_qa は複製を変えない。"""
        directory = self.make_clean_copy()
        before = self.snapshot_dir(directory)
        self.verify(directory)
        self.assertEqual(before, self.snapshot_dir(directory))

    def snapshot_dir(self, directory):
        result = {}
        for d, _dirs, files in os.walk(directory):
            for name in files:
                path = os.path.join(d, name)
                with open(path, encoding="utf-8") as f:
                    result[os.path.relpath(path, directory)] = f.read()
        return result

    # --- verify_no_qa: 理由コードごとの不合格（R-1 の検証） ---

    def test_each_reason_code_fails_with_10(self):
        """前提: 合格する製品の複製に、理由コードごとに 1 つだけ汚れを足す。
        期待: 終了コード 10 と、その理由コード。値（足した文字列）は出力に出ない。"""
        cases = {
            "qa.dir": lambda d: os.makedirs(os.path.join(d, "qa")),
            "qa.marker": lambda d: open(os.path.join(d, ".qa-copy"), "w").close(),
            "qa.autoload": lambda d: self.add_autoload(d, 'QaErrorReporter="*res://core/toast.gd"'),
            "qa.ref": lambda d: self.append(d, "core/toast.gd", 'const A = preload("res://qa/x.gd")\n'),
            "qa.symbol": lambda d: self.append(d, "core/toast.gd", "# hooks.slack.com\n"),
        }
        for code_name, dirty in cases.items():
            with self.subTest(code_name):
                directory = self.make_clean_copy()
                dirty(directory)
                code, output = self.verify(directory)
                self.assertEqual(10, code)
                self.assertIn(code_name, output)

    def add_autoload(self, directory, line):
        """複製の project.godot の [autoload] の直後に 1 行足す（節の外に足すと autoload として読まれない）。"""
        path = os.path.join(directory, "project.godot")
        with open(path, encoding="utf-8") as f:
            text = f.read()
        with open(path, "w", encoding="utf-8") as f:
            f.write(text.replace("[autoload]\n", "[autoload]\n" + line + "\n", 1))

    def append(self, directory, rel, text):
        with open(os.path.join(directory, rel), "a", encoding="utf-8") as f:
            f.write(text)

    def test_autoload_pointing_to_qa_path_fails(self):
        """前提: クラス名でなく res://qa/ を指す autoload の行が残る。 期待: qa.autoload（名前を変えても見逃さない）。"""
        directory = self.make_clean_copy()
        self.add_autoload(directory, 'Other="*res://qa/other.gd"')
        code, output = self.verify(directory)
        self.assertEqual(10, code)
        self.assertIn("qa.autoload", output)

    def test_each_symbol_is_detected_in_any_text_file(self):
        """前提: 拡張子の違う（.md・.cfg・.gd）テキストファイルに、各文字列を入れる。
        期待: qa.symbol で 10。.godot の下とバイナリ（NUL を含む）は見ない。"""
        for symbol in prp.QA_SYMBOLS:
            for rel in ("note.md", "x.cfg", "core/y.gd"):
                with self.subTest(symbol=symbol, rel=rel):
                    directory = self.make_clean_copy()
                    self.append(directory, rel, "x %s y\n" % symbol)
                    code, output = self.verify(directory)
                    self.assertEqual(10, code)
                    self.assertIn("qa.symbol", output)
                    self.assertNotIn(symbol, output)

    def test_symbols_are_case_insensitive_and_catch_cfg_refs(self):
        """前提: 大文字小文字を変えた文字列と、.cfg・.json にある res://qa/ の参照。
        期待: どれも qa.symbol で 10（拡張子・綴りの違いですり抜けない）。"""
        for rel, text in (("a.md", "Hooks.Slack.Com"), ("b.md", "QAERRORREPORTER"), ("c.cfg", 'p="res://qa/x.gd"'),
                          ("d.json", '{"p": "res://QA/x.gd"}')):
            with self.subTest(rel):
                directory = self.make_clean_copy()
                self.append(directory, rel, text + "\n")
                code, output = self.verify(directory)
                self.assertEqual(10, code)
                self.assertIn("qa.symbol", output)

    def test_unreadable_file_fails_with_10(self):
        """前提: 読めないファイル（open が OSError）。 期待: 黙って飛ばさず 10（qa.unreadable）。"""
        directory = self.make_clean_copy()
        real_open = open

        def fake_open(path, *args, **kwargs):
            if str(path).endswith("core/toast.gd") and args[:1] == ("rb",):
                raise OSError("denied")
            return real_open(path, *args, **kwargs)

        with unittest.mock.patch("builtins.open", fake_open):
            code, output = self.verify(directory)
        self.assertEqual(10, code)
        self.assertIn("qa.unreadable", output)

    def test_godot_dir_and_binary_are_not_scanned(self):
        """前提: .godot の下のテキストと、NUL を含むバイナリに文字列がある。 期待: 合格（生成物・バイナリの偶然の一致で落とさない）。"""
        directory = self.make_clean_copy()
        os.makedirs(os.path.join(directory, ".godot"))
        self.append(directory, ".godot/cache.txt", "QaErrorReporter\n")
        with open(os.path.join(directory, "data.bin"), "wb") as f:
            f.write(b"\0QaErrorReporter\0")
        self.assertEqual(0, self.verify(directory)[0])

    def test_missing_dir_fails_with_10(self):
        """期待: 複製のパスが無い・ディレクトリでないときも 10（書き出さない側に倒す）。"""
        self.assertEqual(10, self.verify(os.path.join(self.root, "no-such-dir"))[0])
        self.assertEqual(10, self.verify(os.path.join(self.root, "Makefile"))[0])

    # --- 製品の作成の中での検査 ---

    def test_product_with_qa_residue_returns_10_and_removes_output(self):
        """前提: 製品用の複製に QA の文字列が入ってしまう（core/ のコメント）。
        期待: prepare が 10 を返し、製品用の出力先を消す（汚れた複製を製品として残さない）。"""
        self.write("core/toast.gd", "extends Node\n# QaErrorReporter を呼ぶ\n")
        code, output = self.run_product()
        self.assertEqual(10, code)
        self.assertFalse(os.path.exists(self.out))
        self.assertNotIn(DUMMY, output)

    def test_webhook_env_is_neither_read_nor_embedded(self):
        """前提: QA の webhook の環境変数（実在しないダミー値）が両方ある。
        期待: 製品の複製の全ファイルにダミー値が無く、verify_no_qa が通る。製品のツールは webhook を読まない（F19 の (3)）。"""
        with unittest.mock.patch.dict(os.environ, {name: QA_DUMMY_WEBHOOK for name in QA_WEBHOOK_ENVS}):
            code, output = self.run_product()
        self.assertEqual(0, code)
        self.assertNotIn(QA_DUMMY_WEBHOOK, output)
        for rel, text in self.snapshot_dir(self.out).items():
            self.assertNotIn(QA_DUMMY_WEBHOOK, text, rel)
        self.assertEqual(0, self.verify(self.out)[0])

    # --- main ---

    def test_main_exit_codes(self):
        """期待: main --verify-no-qa は合格 0 / 不合格 10。"""
        directory = self.make_clean_copy()
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(0, prp.main(["--verify-no-qa", directory]))
            os.makedirs(os.path.join(directory, "qa"))
            self.assertEqual(10, prp.main(["--verify-no-qa", directory]))

    def test_combined_with_other_args_is_usage_error(self):
        """期待: 他の引数と併用すると引数エラー（終了コード 2）。"""
        directory = self.make_clean_copy()
        for extra in (["--out", "x"], ["--root", "."], ["--force"], ["--embed-secret-env", ENV_NAME],
                      ["--verify-embedded", directory], ["--verify-transport", directory], ["--literals-only"]):
            with self.subTest(extra):
                with contextlib.redirect_stderr(io.StringIO()):
                    with self.assertRaises(SystemExit) as raised:
                        prp.main(["--verify-no-qa", directory] + extra)
                self.assertEqual(2, raised.exception.code)


if __name__ == "__main__":
    unittest.main()
