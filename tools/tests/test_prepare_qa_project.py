"""prepare_qa_project.py のテスト。一時ディレクトリに最小のプロジェクトを作って QA の複製を作る。

流れ: 最小のプロジェクト（qa/・秘密のスタブ・autoload 入り）→ 環境変数（ダミーの値）を設定して build →
複製の中身・終了コード・標準出力に値が出ないことを確かめる。
実行: python3 -m unittest discover -s tools/tests（make check-deps が先に実行する）
"""
import contextlib
import io
import os
import sys
import tempfile
import unittest
import unittest.mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import prepare_qa_project as pqa  # noqa: E402
import prepare_release_project as prp  # noqa: E402

PROJECT_GODOT = """config_version=5

[autoload]

EventBus="*res://core/event_bus.gd"
Toast="*res://core/toast.gd"
QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"
E2EDriver="*res://debug/e2e_driver.gd"

[display]

window/size/viewport_width=1080
"""

# 実在しないダミー値（本物の webhook・鍵ではない）
DUMMY_WEBHOOK = "https://hooks.slack.com/services/DUMMY/DUMMY/dummydummy"  # private-info:allow
DUMMY_SECRET = "dummy-secret-value"
ENV = {
    "NEXUS_QA_EMBED_REPORT_WEBHOOK_URL": DUMMY_WEBHOOK,
    "NEXUS_QA_CLIENT_SECRET": DUMMY_SECRET,
    "NEXUS_QA_API_BASE_URL": "https://qa.example.com/api",
    "NEXUS_QA_MASTER_BASE_URL": "https://qa.example.com",
    "NEXUS_QA_REVERB_HOST": "qa.example.com",
    "NEXUS_QA_REVERB_PORT": "443",
    "NEXUS_QA_REVERB_SCHEME": "wss",
    "NEXUS_QA_REVERB_APP_KEY": "dummykey",
}


class Case(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.root = os.path.realpath(self._tmp.name)
        self.out = os.path.join(self.root, "build", "release-qa")
        self.write("project.godot", PROJECT_GODOT.replace(
            'QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"\n', ""))
        self.write("core/event_bus.gd", "extends Node\n")
        self.write("core/toast.gd", "extends Node\n")
        self.write("debug/e2e_driver.gd", "extends Node\n")
        self.write("contexts/auth/data/api/embedded_client_secret.gd", 'class_name X\nconst VALUE := ""\n')
        self.write("qa/error_report/embedded_report_webhook.gd", 'class_name W\nconst VALUE := ""\n')
        self.write(
            "qa/error_report/qa_build_info.gd",
            'class_name B\nconst KIND := ""\nconst COMMIT := ""\nconst BUILT_AT := ""\n',
        )
        self.write("qa/error_report/qa_error_reporter.gd", "extends Node\n")
        self.write("Makefile", "x")
        # 許可リストの行を持つファイル（許可リストの項目は複製に実在が要る）
        for rel, items in prp.LITERAL_ALLOWLIST.items():
            self.write(rel, "extends Node\n" + "".join(text + "\n" for text, _reason in items))
        self.env = dict(ENV)

    def write(self, rel, text):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)

    def read(self, rel):
        with open(os.path.join(self.out, rel), encoding="utf-8") as f:
            return f.read()

    def run_main(self, args=None, env=None):
        buf, err = io.StringIO(), io.StringIO()
        with unittest.mock.patch.dict(os.environ, self.env if env is None else env, clear=True):
            with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(err):
                code = pqa.main(args or ["--root", self.root, "--out", self.out])
        return code, buf.getvalue() + err.getvalue()


class BuildTest(Case):
    def test_builds_qa_copy(self):
        code, output = self.run_main()
        self.assertEqual(code, 0, output)
        self.assertIn('const VALUE := "%s"' % DUMMY_WEBHOOK, self.read("qa/error_report/embedded_report_webhook.gd"))
        self.assertIn('const VALUE := "%s"' % DUMMY_SECRET, self.read("contexts/auth/data/api/embedded_client_secret.gd"))
        info = self.read("qa/error_report/qa_build_info.gd")
        self.assertIn('const KIND := "qa"', info)
        self.assertNotIn('const COMMIT := ""', info)
        self.assertNotIn('const BUILT_AT := ""', info)
        self.assertTrue(os.path.exists(os.path.join(self.out, ".qa-copy")))
        self.assertFalse(os.path.exists(os.path.join(self.out, "debug")))

    def test_autoload_right_after_toast(self):
        self.assertEqual(self.run_main()[0], 0)
        lines = self.read("project.godot").splitlines()
        i = lines.index('Toast="*res://core/toast.gd"')
        self.assertEqual(lines[i + 1], pqa.AUTOLOAD_LINE)
        self.assertNotIn("E2EDriver", "\n".join(lines))

    def test_output_has_no_values(self):
        code, output = self.run_main()
        self.assertEqual(code, 0)
        for value in ENV.values():
            if len(value) > 4:
                self.assertNotIn(value, output)

    def test_webhook_only_in_stub(self):
        self.assertEqual(self.run_main()[0], 0)
        for directory, _dirs, files in os.walk(self.out):
            for name in files:
                path = os.path.join(directory, name)
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                if DUMMY_WEBHOOK in text:
                    self.assertTrue(path.endswith("embedded_report_webhook.gd"))

    def test_webhook_missing_or_invalid_is_11_and_removes_out(self):
        os.makedirs(self.out)
        for value in (None, "", "http://hooks.slack.com/services/a", "https://evil.example.com/services/a",
                      "https://hooks.slack.com:8443/services/a", "https://hooks.slack.com/other/a",
                      "https://u@hooks.slack.com/services/a", 'https://hooks.slack.com/services/a"b'):  # private-info:allow
            env = dict(self.env)
            if value is None:
                del env["NEXUS_QA_EMBED_REPORT_WEBHOOK_URL"]
            else:
                env["NEXUS_QA_EMBED_REPORT_WEBHOOK_URL"] = value
            code, output = self.run_main(env=env)
            self.assertEqual(code, pqa.EXIT_WEBHOOK, value)
            self.assertFalse(os.path.exists(self.out))
            if value:
                self.assertNotIn(value, output)

    def test_missing_secret_fails_and_removes_out(self):
        del self.env["NEXUS_QA_CLIENT_SECRET"]
        code, _ = self.run_main()
        self.assertEqual(code, 3)
        self.assertFalse(os.path.exists(self.out))

    def test_http_transport_is_refused(self):
        self.env["NEXUS_QA_API_BASE_URL"] = "http://qa.example.com/api"
        code, _ = self.run_main()
        self.assertEqual(code, prp.EXIT_TRANSPORT_ENV)
        self.assertFalse(os.path.exists(self.out))

    def test_release_env_names_are_not_read(self):
        # 製品の NEXUS_RELEASE_* だけがあっても QA の複製は作れない
        env = {k.replace("NEXUS_QA_", "NEXUS_RELEASE_"): v for k, v in ENV.items() if "WEBHOOK" not in k}
        env["NEXUS_QA_EMBED_REPORT_WEBHOOK_URL"] = DUMMY_WEBHOOK
        self.assertEqual(self.run_main(env=env)[0], 3)

    def test_out_outside_build_is_usage_error(self):
        code, _ = self.run_main(["--root", self.root, "--out", os.path.join(self.root, "elsewhere")])
        self.assertEqual(code, 2)

    def test_missing_qa_dir_fails_with_10(self):
        import shutil

        shutil.rmtree(os.path.join(self.root, "qa"))
        code, _ = self.run_main()
        self.assertEqual(code, pqa.EXIT_QA_COPY_NG)
        self.assertFalse(os.path.exists(self.out))

    def test_rebuild_replaces_previous_qa_copy(self):
        self.assertEqual(self.run_main()[0], 0)
        self.assertEqual(self.run_main()[0], 0)

    def test_verify_qa_copy_detects_problems(self):
        self.assertEqual(self.run_main()[0], 0)
        self.assertEqual(pqa.verify_qa_copy(self.out, DUMMY_WEBHOOK), [])
        with open(os.path.join(self.out, "core/toast.gd"), "a", encoding="utf-8") as f:
            f.write("# %s\n" % DUMMY_WEBHOOK)
        problems = pqa.verify_qa_copy(self.out, DUMMY_WEBHOOK)
        self.assertTrue(any(p.startswith("leak.webhook") for p in problems))
        self.assertNotIn(DUMMY_WEBHOOK, "".join(problems))


class CheckOnlyTest(Case):
    def test_check_only_needs_no_env_and_keeps_webhook_empty(self):
        out = os.path.join(self.root, "build", "qa-project")
        code, output = self.run_main(["--root", self.root, "--out", out, "--check-only"], env={})
        self.assertEqual(code, 0, output)
        with open(os.path.join(out, "qa/error_report/embedded_report_webhook.gd"), encoding="utf-8") as f:
            self.assertIn('const VALUE := ""', f.read())
        self.assertTrue(os.path.exists(os.path.join(out, ".qa-copy")))
        with open(os.path.join(out, "project.godot"), encoding="utf-8") as f:
            self.assertIn(pqa.AUTOLOAD_LINE, f.read())


class HelperTest(unittest.TestCase):
    def test_add_qa_autoload_without_toast_goes_to_section_end(self):
        text = '[autoload]\n\nA="*res://a.gd"\n\n[display]\nx=1\n'
        new = pqa.add_qa_autoload(text)
        self.assertEqual(new, '[autoload]\n\nA="*res://a.gd"\n%s\n\n[display]\nx=1\n' % pqa.AUTOLOAD_LINE)

    def test_add_qa_autoload_refuses_duplicates_and_missing_section(self):
        with self.assertRaises(ValueError):
            pqa.add_qa_autoload("[display]\n")
        with self.assertRaises(ValueError):
            pqa.add_qa_autoload("[autoload]\n%s\n" % pqa.AUTOLOAD_LINE)

    def test_replace_one_line_does_not_interpret_backslashes(self):
        new = pqa.replace_one_line('a\nconst VALUE := ""\n', 'const VALUE := ""', r'const VALUE := "\1\\"')
        self.assertIn(r'"\1\\"', new)

    def test_replace_one_line_needs_exactly_one(self):
        with self.assertRaises(ValueError):
            pqa.replace_one_line("x\n", 'const VALUE := ""', "y")
        with self.assertRaises(ValueError):
            pqa.replace_one_line('const VALUE := ""\nconst VALUE := ""\n', 'const VALUE := ""', "y")


class ProductToolRefusesQaCopyTest(Case):
    def test_product_prepare_refuses_qa_copy_out(self):
        self.assertEqual(self.run_main()[0], 0)
        with self.assertRaises(prp.UsageError):
            prp.prepare(self.root, self.out)


if __name__ == "__main__":
    unittest.main()
