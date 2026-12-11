"""export_product.py のテスト。秘密がプリセットに入らないことと、環境変数が欠けたら Godot を呼ばないことを確かめる。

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
import export_product as ep  # noqa: E402

REPO_PRESETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "export_presets.cfg")

GOOD = """[preset.0]

name="Android Release"
platform="Android"
export_filter="all_resources"
exclude_filter=""
custom_features=""
export_path=""

[preset.0.options]

custom_template/release=""
keystore/release=""
keystore/release_password=""
"""


class Case(unittest.TestCase):
    def run_quiet(self, fn, *args):
        with contextlib.redirect_stdout(io.StringIO()) as out:
            code = fn(*args)
        return code, out.getvalue()

    def project(self, text):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        with open(os.path.join(tmp.name, "export_presets.cfg"), "w", encoding="utf-8") as f:
            f.write(text)
        return tmp.name


class PresetProblems(Case):
    def test_repo_presets_are_clean(self):
        with open(REPO_PRESETS, encoding="utf-8") as f:
            self.assertEqual([], ep.preset_problems(f.read()))

    def test_good_passes(self):
        self.assertEqual([], ep.preset_problems(GOOD))

    def test_placeholder_is_allowed(self):
        text = GOOD + 'application/app_store_team_id="@NEXUS_IOS_TEAM_ID@"\n'
        self.assertEqual([], ep.preset_problems(text))

    def test_secret_value_is_rejected_without_echo(self):
        text = GOOD.replace('keystore/release_password=""', 'keystore/release_password="hunter2-value"')
        problems = ep.preset_problems(text)
        self.assertEqual(1, len(problems))
        self.assertNotIn("hunter2-value", problems[0])

    def test_team_id_value_is_rejected(self):
        self.assertTrue(ep.preset_problems(GOOD + 'application/app_store_team_id="ABCDE12345"\n'))

    def test_debug_preset_is_rejected(self):
        self.assertTrue(ep.preset_problems(GOOD.replace("Android Release", "Android Debug")))

    def test_export_path_is_rejected(self):
        self.assertTrue(ep.preset_problems(GOOD.replace('export_path=""', 'export_path="x/y.apk"')))

    def test_empty_is_rejected(self):
        self.assertEqual(["presets.empty"], ep.preset_problems("; nothing\n"))

    def test_missing_file_fails(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(ep.EXIT_PRESET_NG, self.run_quiet(ep.verify_presets, d)[0])


class Export(Case):
    def test_missing_env_stops_before_godot(self):
        project = self.project(GOOD)
        env = {k: v for k, v in os.environ.items() if not k.startswith("GODOT_ANDROID_KEYSTORE")}
        with unittest.mock.patch.dict(os.environ, env, clear=True), unittest.mock.patch("subprocess.run") as run:
            code, out = self.run_quiet(ep.export, "android", project, os.path.join(project, "out"), "godot")
        self.assertEqual(ep.EXIT_ENV, code)
        run.assert_not_called()
        self.assertIn("GODOT_ANDROID_KEYSTORE_RELEASE_PATH", out)

    def ios_text(self):
        return (
            GOOD.replace("Android Release", "iOS Release").replace("Android", "iOS")
            + 'application/app_store_team_id="@NEXUS_IOS_TEAM_ID@"\n'
            + 'application/code_sign_identity_release="@NEXUS_IOS_CODE_SIGN_IDENTITY@"\n'
            + 'application/provisioning_profile_uuid_release="@NEXUS_IOS_PROVISIONING_PROFILE_UUID@"\n'
        )

    def test_filters_and_custom_template_are_rejected(self):
        self.assertTrue(ep.preset_problems(GOOD + 'custom_template/release="x"\n'))
        self.assertTrue(ep.preset_problems(GOOD.replace("all_resources", "selected_scenes")))
        self.assertTrue(ep.preset_problems(GOOD.replace('exclude_filter=""', 'exclude_filter="*.gd"')))
        self.assertTrue(ep.preset_problems(GOOD.replace('custom_features=""', 'custom_features="debug"')))

    def test_bad_env_values_are_rejected(self):
        for bad in ['a"b', "a\nb", "a\\b", "a@b", "@NEXUS_IOS_TEAM_ID@", "x@NEXUS_IOS_TEAM_ID@", " "]:
            with unittest.mock.patch.dict(os.environ, {"NEXUS_IOS_TEAM_ID": bad}):
                self.assertEqual(["NEXUS_IOS_TEAM_ID"], ep.env_problems(["NEXUS_IOS_TEAM_ID"]), repr(bad))

    def test_export_path_preset_stops_export(self):
        project = self.project(GOOD.replace('export_path=""', 'export_path="x.apk"'))
        with unittest.mock.patch("subprocess.run") as run:
            code, _out = self.run_quiet(ep.export, "android", project, os.path.join(project, "out"), "godot")
        self.assertEqual(ep.EXIT_PRESET_NG, code)
        run.assert_not_called()

    def test_missing_placeholder_stops_ios_export(self):
        project = self.project(self.ios_text().replace("@NEXUS_IOS_TEAM_ID@", ""))
        env = {k: "v" for k in ep.PLATFORMS["ios"]["env"]}
        with unittest.mock.patch.dict(os.environ, env), unittest.mock.patch("subprocess.run") as run:
            code, _out = self.run_quiet(ep.export, "ios", project, os.path.join(project, "out"), "godot")
        self.assertEqual(ep.EXIT_PRESET_NG, code)
        run.assert_not_called()

    def test_restores_presets_when_godot_raises(self):
        text = self.ios_text()
        project = self.project(text)
        env = {k: "v" for k in ep.PLATFORMS["ios"]["env"]}
        with unittest.mock.patch.dict(os.environ, env), unittest.mock.patch("subprocess.run", side_effect=KeyboardInterrupt):
            with self.assertRaises(KeyboardInterrupt):
                self.run_quiet(ep.export, "ios", project, os.path.join(project, "out"), "godot")
        with open(os.path.join(project, "export_presets.cfg"), encoding="utf-8") as f:
            self.assertEqual(text, f.read())

    def test_ios_fills_then_restores_and_never_prints_values(self):
        text = self.ios_text()
        project = self.project(text)
        env = {
            "NEXUS_IOS_TEAM_ID": "TEAMVALUE99",
            "NEXUS_IOS_CODE_SIGN_IDENTITY": "identity-value",
            "NEXUS_IOS_PROVISIONING_PROFILE_UUID": "uuid-value",
        }
        seen = []

        def fake_run(cmd, check=False):
            with open(os.path.join(project, "export_presets.cfg"), encoding="utf-8") as f:
                seen.append(f.read())
            if "--export-release" in cmd:
                open(cmd[-1], "w").close()
            return unittest.mock.Mock(returncode=0)

        with unittest.mock.patch.dict(os.environ, env), unittest.mock.patch("subprocess.run", fake_run):
            code, out = self.run_quiet(ep.export, "ios", project, os.path.join(project, "out"), "godot")
        self.assertEqual(0, code)
        for value in env.values():
            self.assertIn(value, seen[-1])
            self.assertNotIn(value, out)
        with open(os.path.join(project, "export_presets.cfg"), encoding="utf-8") as f:
            self.assertEqual(text, f.read())

    def test_failed_godot_is_reported(self):
        project = self.project(GOOD)
        env = {k: "v" for k in ep.PLATFORMS["android"]["env"]}
        with unittest.mock.patch.dict(os.environ, env), unittest.mock.patch(
            "subprocess.run", return_value=unittest.mock.Mock(returncode=1)
        ):
            code, _out = self.run_quiet(ep.export, "android", project, os.path.join(project, "out"), "godot")
        self.assertEqual(ep.EXIT_EXPORT_FAILED, code)


class RejectQaCopy(Case):
    """QA の複製・汚れた複製は、書き出しツールが Godot を呼ばず終了コード 10 で止める（最後の砦。設計 7-4）。"""

    def dirty_project(self, dirty):
        """合格するプリセットのある複製に、QA の汚れを 1 つ足して返す。"""
        project = self.project(GOOD)
        dirty(project)
        return project

    DIRTY = {
        "qa.dir": lambda d: os.makedirs(os.path.join(d, "qa")),
        "qa.marker": lambda d: open(os.path.join(d, ".qa-copy"), "w").close(),
        "qa.symbol": lambda d: open(os.path.join(d, "note.txt"), "w").write("QaErrorReporter\n"),
    }

    def test_clean_copy_still_passes_presets(self):
        """前提: QA の汚れのない複製。 期待: これまでどおり verify_presets は 0（既存の挙動を変えない）。"""
        self.assertEqual(0, self.run_quiet(ep.verify_presets, self.project(GOOD))[0])

    def test_verify_presets_rejects_qa_copy_with_10(self):
        """期待: 理由ごとに verify_presets が 10 を返し、プリセットが正しくても通さない。"""
        for name, dirty in self.DIRTY.items():
            with self.subTest(name):
                code, out = self.run_quiet(ep.verify_presets, self.dirty_project(dirty))
                self.assertEqual(10, code)
                self.assertIn(name, out)

    def test_export_rejects_qa_copy_without_calling_godot(self):
        """前提: 環境変数は全部揃っている（QA 以外の理由では止まらない）。
        期待: export が 10 で止まり、Godot（subprocess.run）を 1 度も呼ばない。"""
        env = {k: "v" for k in ep.PLATFORMS["android"]["env"]}
        for name, dirty in self.DIRTY.items():
            with self.subTest(name):
                project = self.dirty_project(dirty)
                with unittest.mock.patch.dict(os.environ, env), unittest.mock.patch("subprocess.run") as run:
                    code, _out = self.run_quiet(ep.export, "android", project, os.path.join(project, "out"), "godot")
                self.assertEqual(10, code)
                run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
