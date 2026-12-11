#!/usr/bin/env python3
"""製品の複製（build/release-product）を release テンプレートで書き出す。書き出しプリセットの検査もする。

なぜ専用のツールか:
  - 書き出しは release のテンプレートで行う（debug だと https / wss の強制が外れる。release-transport-security
    設計 2-4）。`--export-release` を必ず使い、debug 用のプリセットを許さない（verify-presets）
  - 秘密（keystore・パスワード・Apple の Team ID・プロビジョニング・署名 ID）は export_presets.cfg に書かない。
    Android の keystore は Godot が読む環境変数 GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD で渡す。
    iOS の署名は、プリセットの穴埋め（@NEXUS_IOS_TEAM_ID@ など）を、環境変数から複製の中のコピーにだけ埋める
    （書き出しの後に穴埋めへ戻す。元のリポジトリのファイルは変えない）
  - 環境変数が 1 つでも欠けたら、Godot を呼ぶ前に止まる。値は標準出力・標準エラーに出さない（名前だけ出す）

使い方:
  python3 tools/export_product.py verify-presets build/release-product
  python3 tools/export_product.py export android|ios [--project build/release-product] [--out build/export] [--godot godot]
  どちらも、複製が QA の複製（.qa-copy）や QA 専用の部品入りの汚れた複製なら、Godot を呼ばずに止まる
  （prepare_release_project.verify_no_qa。最後の砦。error-report-to-slack の client_design 7-4）。
終了コード: 0 = 成功 / 2 = 引数・複製の誤り / 7 = プリセットの検査の不合格 / 8 = 環境変数の不足・不正
  / 9 = Godot の書き出しの失敗（出力物が無い場合を含む）/ 10 = 複製に QA 専用の部品が入っている
Python 3.9 互換・標準ライブラリのみ。
"""
import argparse
import os
import re
import subprocess
import sys

from prepare_release_project import EXIT_QA_NG, verify_no_qa

EXIT_USAGE = 2
EXIT_PRESET_NG = 7
EXIT_ENV = 8
EXIT_EXPORT_FAILED = 9

PRESETS_FILE = "export_presets.cfg"

# 秘密（空か @NAME@ の穴埋めだけを許すキー）。値ではなくキー名で見る
SECRET_KEY_RE = re.compile(r"(keystore/|password|app_store_team_id|code_sign_identity|provisioning_profile|signature)")
PLACEHOLDER_RE = re.compile(r"^@[A-Z0-9_]+@$")

# プラットフォームごとの、プリセット名・出力ファイル名・必須の環境変数・穴埋め
PLATFORMS = {
    "android": {
        "preset": "Android Release",
        "file": "nexus.apk",
        "env": [
            "GODOT_ANDROID_KEYSTORE_RELEASE_PATH",
            "GODOT_ANDROID_KEYSTORE_RELEASE_USER",
            "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD",
        ],
        "fill": {},
    },
    "ios": {
        "preset": "iOS Release",
        "file": "nexus.ipa",
        "env": ["NEXUS_IOS_TEAM_ID", "NEXUS_IOS_CODE_SIGN_IDENTITY", "NEXUS_IOS_PROVISIONING_PROFILE_UUID"],
        "fill": {
            "@NEXUS_IOS_TEAM_ID@": "NEXUS_IOS_TEAM_ID",
            "@NEXUS_IOS_CODE_SIGN_IDENTITY@": "NEXUS_IOS_CODE_SIGN_IDENTITY",
            "@NEXUS_IOS_PROVISIONING_PROFILE_UUID@": "NEXUS_IOS_PROVISIONING_PROFILE_UUID",
        },
    },
}


def parse_presets(text):
    """[(セクション名, {キー: 生の値})] を返す。コメント行（; 始まり）は無視する。"""
    sections = []
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith(";"):
            continue
        if stripped.startswith("[") and stripped.endswith("]"):
            sections.append((stripped[1:-1], {}))
        elif "=" in stripped and sections:
            key, _, value = stripped.partition("=")
            sections[-1][1][key.strip()] = value.strip()
    return sections


def unquote(raw):
    return raw[1:-1] if len(raw) >= 2 and raw[0] == raw[-1] == '"' else raw


def preset_problems(text):
    """プリセットの問題を理由コードの一覧で返す（値は含めない）。"""
    problems = []
    sections = parse_presets(text)
    if not any("platform" in values for _name, values in sections):
        return ["presets.empty"]
    for name, values in sections:
        if "platform" in values:
            # 回帰防止: 安全側の値（全リソース・フィルタなし・追加の機能タグなし）に固定する
            if unquote(values.get("export_filter", "")) != "all_resources":
                problems.append("preset.export_filter (%s)" % name)
            for key in ("exclude_filter", "custom_features"):
                if unquote(values.get(key, "")):
                    problems.append("preset.%s_set (%s)" % (key, name))
            if not unquote(values.get("name", "")).endswith(" Release"):
                problems.append("preset.not_release (%s)" % name)
            if unquote(values.get("export_path", "")):
                problems.append("preset.export_path_set (%s)" % name)
        if name.endswith(".options"):
            for key, raw in values.items():
                value = unquote(raw)
                if key.startswith("custom_template/") and value:
                    problems.append("preset.custom_template_set (%s: %s)" % (name, key))
                if SECRET_KEY_RE.search(key) and value and not PLACEHOLDER_RE.match(value):
                    problems.append("secret.value_in_preset (%s: %s)" % (name, key))
    return problems


def verify_presets(project_dir):
    """複製のプリセットが release 専用で、秘密を含まないかを確かめる（0 = 合格 / 7 = 不合格 / 10 = QA の部品入り）。

    先に QA 専用の部品が無いこと（verify_no_qa）を確かめる。export は最初にこの関数を呼ぶので、
    QA の複製・汚れた複製は Godot を呼ぶ前にここで止まる。複製のディレクトリが無いときは
    従来どおりプリセットの検査（file.missing = 7）に任せる。
    """
    if os.path.isdir(project_dir):
        code = verify_no_qa(project_dir)
        if code != 0:
            return EXIT_QA_NG
    path = os.path.join(project_dir, PRESETS_FILE)
    if not os.path.isfile(path):
        print("NG presets: file.missing")
        return EXIT_PRESET_NG
    with open(path, encoding="utf-8") as f:
        problems = preset_problems(f.read())
    if problems:
        for code in problems:
            print("NG presets: " + code)
        return EXIT_PRESET_NG
    print("OK presets: release 専用で、秘密は入っていません")
    return 0


def env_problems(names):
    """未設定・空・改行や引用符を含む・穴埋めのままの環境変数の名前を返す（値は出さない）。"""
    bad = []
    for name in names:
        value = os.environ.get(name, "")
        # \ " 改行は cfg を壊す。@ は連鎖置換・穴埋めのまま・部分一致を防ぐ（署名の値に @ は要らない）
        if not value.strip() or any(c in value for c in '"\\@\n\r'):
            bad.append(name)
    return bad


def export(platform, project, out_dir, godot):
    """複製を release で書き出す。終了コードを返す。"""
    spec = PLATFORMS[platform]
    if not os.path.isdir(project):
        print("NG: 複製がありません（make release-product → make verify-product が先）")
        return EXIT_USAGE
    # 先頭で QA の部品が無いことを含めて検査する（不合格なら Godot を呼ばず 10 か 7 で止まる）
    code = verify_presets(project)
    if code != 0:
        return code
    bad = env_problems(spec["env"])
    if bad:
        print("NG: 次の環境変数が未設定・空・使えない文字を含みます（値は表示しません）: " + ", ".join(bad))
        return EXIT_ENV
    presets_path = os.path.join(project, PRESETS_FILE)
    with open(presets_path, encoding="utf-8", newline="") as f:
        original = f.read()
    if ('name="%s"' % spec["preset"]) not in original:
        print("NG: プリセット %s がありません" % spec["preset"])
        return EXIT_PRESET_NG
    # 穴埋めが直書きの空文字などに直されていると、署名が空のまま書き出しに進む。全部あることを確かめる
    missing = [token for token in spec["fill"] if token not in original]
    if missing:
        print("NG: プリセットに穴埋めがありません: " + ", ".join(missing))
        return EXIT_PRESET_NG
    filled = original
    for token, env_name in spec["fill"].items():
        filled = filled.replace(token, os.environ[env_name])
    out_dir = os.path.abspath(out_dir)
    os.makedirs(out_dir, exist_ok=True)
    out_file = os.path.join(out_dir, spec["file"])
    if os.path.exists(out_file):
        os.remove(out_file)
    try:
        if filled != original:
            with open(presets_path, "w", encoding="utf-8", newline="") as f:
                f.write(filled)
        # タイムアウトは付けない: 初回のインポートと書き出し・署名は長時間になりうる。止めるのは人（Ctrl-C）。
        # 例外・Ctrl-C・通常の失敗では finally で穴埋めへ戻す（SIGKILL などでは戻らない）
        subprocess.run([godot, "--headless", "--path", project, "--import"], check=False)
        result = subprocess.run(
            [godot, "--headless", "--path", project, "--export-release", spec["preset"], out_file], check=False
        )
    finally:
        # 秘密を複製に残さない（穴埋めへ戻す）
        with open(presets_path, "w", encoding="utf-8", newline="") as f:
            f.write(original)
    if result.returncode != 0 or not os.path.exists(out_file):
        print("NG: 書き出しに失敗しました（終了コード %d。出力物: %s）" % (result.returncode, "あり" if os.path.exists(out_file) else "なし"))
        return EXIT_EXPORT_FAILED
    print("OK: 書き出しました: " + os.path.relpath(out_file))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="製品の複製を release で書き出す")
    sub = parser.add_subparsers(dest="command", required=True)
    verify = sub.add_parser("verify-presets")
    verify.add_argument("project")
    run = sub.add_parser("export")
    run.add_argument("platform", choices=sorted(PLATFORMS))
    run.add_argument("--project", default="build/release-product")
    run.add_argument("--out", default="build/export")
    run.add_argument("--godot", default="godot")
    args = parser.parse_args(argv)
    if args.command == "verify-presets":
        return verify_presets(args.project)
    return export(args.platform, args.project, args.out, args.godot)


if __name__ == "__main__":
    sys.exit(main())
