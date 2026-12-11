#!/usr/bin/env python3
"""QA 用のプロジェクトの複製を作る（エラーの Slack 通知を入れた検証ビルド用）。

error-report-to-slack の client_design 7-2。製品の複製ツール（prepare_release_project.py）とは別ターゲット:
製品のツールは webhook を一切読まない・知らない。このツールだけが、QA の複製の中のスタブに webhook を差し込む。

流れ（通常）:
  1. 出力先の保護を検査し（build/ 配下以外は拒否）、古い出力先を消す
  2. 環境変数 NEXUS_QA_EMBED_REPORT_WEBHOOK_URL の webhook を検査する（https・許可ホスト。使えなければ終了コード 11）
  3. 製品と同じ複製を、製品用の prepare() をそのまま呼んで作る（鍵 NEXUS_QA_CLIENT_SECRET と接続先 NEXUS_QA_* の 6 つ。
     製品と同じ変換・ガード・接続先の検査を通す。製品の環境変数 NEXUS_RELEASE_* は読まない）
  4. 複製に qa/ をコピーし、project.godot の [autoload] に QaErrorReporter の行を足す（Toast の行の直後）
  5. スタブ（embedded_report_webhook.gd）の `const VALUE := ""` を webhook に、qa_build_info.gd の
     KIND・COMMIT・BUILT_AT を書く。置換は行の固定の文字列で行い、re.sub を使わない
  6. QA の複製の印 .qa-copy（空）を置く（製品の書き出しツールが QA の複製を見分ける）
  7. 検査（スタブに値が 1 つ・qa/ と autoload の行がある・webhook の値がスタブ以外に無い・ビルド時の環境変数名が無い）。
     落ちたら複製を消して終了コード 10
  webhook・鍵・接続先の値は標準出力・標準エラー・例外メッセージに出さない（環境変数の名前だけ出す）。

検査用（--check-only。make check-qa）: 鍵・接続先・webhook なしで prepare() を呼び、4 と 6 だけを行う
  （webhook は空のまま）。複製をヘッドレスで起動して、qa/ の autoload が ERROR なしで読み込めることを確かめるための複製。

使い方: python3 tools/prepare_qa_project.py [--root .] --out build/release-qa
        python3 tools/prepare_qa_project.py [--root .] --out build/qa-project --check-only
終了コード: 0 = 成功 / 2 = 引数・出力先の誤り / 10 = 複製の検査の不合格 / 11 = webhook の環境変数が未設定・空・不正
  / 1・3・5・6 = 製品用の prepare() の失敗（未分類・ガード / 鍵 / 接続先の環境変数 / 接続先の検査。製品のツールと同じ意味）
Python 3.9 互換・標準ライブラリのみ。
"""
import argparse
import datetime
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prepare_release_project as prp  # noqa: E402

EXIT_QA_COPY_NG = 10
EXIT_WEBHOOK = 11

# ビルド時の環境変数の名前（製品の NEXUS_RELEASE_* とは別。実行時の NEXUS_QA_REPORT_WEBHOOK_URL とも別。要件 Q12）
WEBHOOK_ENV = "NEXUS_QA_EMBED_REPORT_WEBHOOK_URL"
SECRET_ENV = "NEXUS_QA_CLIENT_SECRET"
TRANSPORT_ENV = {
    "api_base_url": "NEXUS_QA_API_BASE_URL",
    "master_base_url": "NEXUS_QA_MASTER_BASE_URL",
    "reverb_host": "NEXUS_QA_REVERB_HOST",
    "reverb_port": "NEXUS_QA_REVERB_PORT",
    "reverb_scheme": "NEXUS_QA_REVERB_SCHEME",
    "reverb_app_key": "NEXUS_QA_REVERB_APP_KEY",
}

QA_DIR = "qa"
WEBHOOK_STUB = "qa/error_report/embedded_report_webhook.gd"
BUILD_INFO_STUB = "qa/error_report/qa_build_info.gd"
STUB_EMPTY_LINE = 'const VALUE := ""'

# qa/ の autoload の行。Toast の行の直後に足す（無ければ [autoload] の末尾）。名前は WebhookUrl と同じく QaErrorReporter
AUTOLOAD_LINE = 'QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"'
AUTOLOAD_AFTER = "Toast"

# WebhookUrl（qa/error_report/webhook_url.gd）と同じ規則。ホストとパスの接頭辞は仮置き（Slack の公式で確認する）
ALLOWED_HOSTS = ("hooks.slack.com",)
PATH_PREFIX = "/services/"


def webhook_problem(url):
    """webhook として使えなければ理由コード、使えれば None（値は含めない）。WebhookUrl.check と同じ規則。"""
    if url == "":
        return "empty"
    # 空白・制御文字・ASCII 以外は不正（スタブの 1 行を壊す・別の値が紛れる）。引用符・バックスラッシュも GDScript の文字列を壊す
    if any(ord(c) <= 0x20 or ord(c) >= 0x7F or c in '"\\' for c in url):
        return "malformed"
    if not url.lower().startswith("https://"):
        return "not_https"
    if "#" in url:
        return "has_fragment"
    rest = url[len("https://") :]
    end = len(rest)
    for stop in ("/", "?"):
        at = rest.find(stop)
        if at >= 0:
            end = min(end, at)
    authority, path = rest[:end], rest[end:]
    if "@" in authority:
        return "has_userinfo"
    if ":" in authority:
        return "has_port"
    if authority.lower() not in ALLOWED_HOSTS:
        return "host_not_allowed"
    if not path.startswith(PATH_PREFIX) or len(path) <= len(PATH_PREFIX):
        return "bad_path"
    return None


def replace_one_line(text, old_line, new_line):
    """本文の中の old_line（行全体が一致）がちょうど 1 つなら new_line に置き換える。そうでなければ ValueError。

    行単位の固定の文字列の組み立てで、re.sub を使わない（値の \\ が置換の記法として解釈されないため）。
    メッセージに値を含めない。
    """
    lines = text.splitlines(keepends=True)
    indexes = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == old_line]
    if len(indexes) != 1:
        raise ValueError("%s の行がちょうど 1 つありません（%d 個）" % (old_line, len(indexes)))
    i = indexes[0]
    lines[i] = new_line + lines[i][len(lines[i].rstrip("\r\n")) :]
    return "".join(lines)


def add_qa_autoload(text):
    """project.godot の本文の [autoload] に QaErrorReporter の行を足した本文を返す。

    位置は相対で決める: Toast の行の直後。Toast が無ければ [autoload] の末尾（末尾の空行の手前）。
    [autoload] が無い・既に QaErrorReporter の行がある・Toast の行が複数ある場合は ValueError。
    """
    lines = text.splitlines(keepends=True)
    start = None
    end = len(lines)
    for i, line in enumerate(lines):
        header = re.match(r"^\s*\[([^\]]+)\]", line)
        if header:
            if start is not None:
                end = i
                break
            if header.group(1) == "autoload":
                start = i
    if start is None:
        raise ValueError("project.godot に [autoload] がありません")
    toast = None
    for i in range(start + 1, end):
        if prp._is_qa_autoload_line(lines[i]):
            raise ValueError("既に QA の autoload の行があります")
        if re.match(r"^\s*%s\s*=" % AUTOLOAD_AFTER, lines[i]):
            toast = i
    if toast is not None:
        at = toast + 1
    else:
        at = end
        while at > start + 1 and lines[at - 1].strip() == "":
            at -= 1
    if at > 0 and not lines[at - 1].endswith("\n"):
        lines[at - 1] += "\n"
    lines.insert(at, AUTOLOAD_LINE + "\n")
    return "".join(lines)


def git_commit(root):
    """コミットの短縮形。取れなければ unknown。"""
    try:
        out = subprocess.run(
            ["git", "-C", root, "rev-parse", "--short", "HEAD"], capture_output=True, text=True, timeout=10
        )
    except (OSError, subprocess.SubprocessError):
        return "unknown"
    value = out.stdout.strip()
    if out.returncode != 0 or not re.fullmatch(r"[0-9a-f]{4,40}", value):
        return "unknown"
    return value


def _read(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def _write(path, text):
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def copy_qa_dir(root, out):
    """元の qa/ を複製にコピーする（無ければ ValueError）。"""
    source = os.path.join(os.path.realpath(root), QA_DIR)
    if not os.path.isdir(source):
        raise ValueError("元のプロジェクトに qa/ がありません")
    skip = shutil.ignore_patterns(*sorted(prp.IGNORE_NAMES), "*.pyc")
    shutil.copytree(source, os.path.join(out, QA_DIR), ignore=skip)


def embed_webhook(out, webhook, commit, built_at):
    """複製のスタブに webhook とビルド情報を書く（固定の文字列置換）。ValueError はメッセージに値を含まない。"""
    path = os.path.join(out, WEBHOOK_STUB)
    _write(path, replace_one_line(_read(path), STUB_EMPTY_LINE, 'const VALUE := "' + webhook + '"'))
    path = os.path.join(out, BUILD_INFO_STUB)
    text = _read(path)
    for name, value in (("KIND", "qa"), ("COMMIT", commit), ("BUILT_AT", built_at)):
        text = replace_one_line(text, 'const %s := ""' % name, 'const %s := "%s"' % (name, value))
    _write(path, text)


def verify_qa_copy(out, webhook):
    """QA の複製を検査し、不合格の理由コードの一覧を返す（値は含めない）。webhook が None なら検査用の複製（値なし）。

    見るもの: qa/ と autoload の行がある / .qa-copy がある / スタブが webhook を 1 つだけ持つ（検査用は空のまま）/
    webhook の値がスタブ以外のどのファイルにも無い / ビルド時の環境変数の名前が複製のどこにも無い。
    なお実行時の環境変数名（NEXUS_QA_REPORT_WEBHOOK_URL）は qa/ のコード（ReportWebhookSource）に入るので走査しない。
    """
    codes = []
    if not os.path.isdir(os.path.join(out, QA_DIR)):
        codes.append("qa.dir_missing")
    if not os.path.exists(os.path.join(out, prp.QA_MARKER)):
        codes.append("qa.marker_missing")
    godot = os.path.join(out, "project.godot")
    in_autoload = False
    has_autoload = False
    if os.path.isfile(godot):
        for line in _read(godot).splitlines():
            header = re.match(r"^\s*\[([^\]]+)\]", line)
            if header:
                in_autoload = header.group(1) == "autoload"
            elif in_autoload and line.strip() == AUTOLOAD_LINE:
                has_autoload = True
    if not has_autoload:
        codes.append("qa.autoload_missing")
    stub = os.path.join(out, WEBHOOK_STUB)
    if not os.path.isfile(stub):
        codes.append("stub.missing")
    else:
        lines = [line.rstrip("\r\n") for line in _read(stub).splitlines(keepends=True)]
        decls = [line for line in lines if re.match(r"^\s*const\s+VALUE\b", line)]
        expected = STUB_EMPTY_LINE if webhook is None else 'const VALUE := "' + webhook + '"'
        if decls != [expected]:
            codes.append("stub.value")
    needles = [WEBHOOK_ENV.encode("utf-8")]
    if webhook is not None:
        needles.append(webhook.encode("utf-8"))
    for directory, dirs, files in os.walk(out):
        dirs[:] = [d for d in dirs if os.path.relpath(os.path.join(directory, d), out) != ".godot"]
        for name in sorted(files):
            path = os.path.join(directory, name)
            rel = os.path.relpath(path, out).replace(os.sep, "/")
            with open(path, "rb") as f:
                data = f.read()
            if b"\0" in data[:8192]:
                continue
            for index, needle in enumerate(needles):
                # webhook の値はスタブの 1 行にだけ許す。それ以外のファイルにあれば不合格（ファイル名だけ出す）
                if needle in data and not (index == 1 and rel == WEBHOOK_STUB):
                    codes.append("leak.%s (%s)" % ("env_name" if index == 0 else "webhook", rel))
    return codes


def build(root, out, check_only):
    """QA の複製を作る。終了コードを返す。UsageError（出力先の誤り）は呼び出し側で終了コード 2 にする。"""
    out = prp.check_out_dir(root, out, False)
    # 古い出力先を先に消す（以降の失敗で前回の複製が残らない。製品用の make と同じ）
    prp._remove_out(out)
    webhook = None
    if not check_only:
        raw = os.environ.get(WEBHOOK_ENV)
        if raw is None:
            print("NG: 環境変数 %s が設定されていません" % WEBHOOK_ENV)
            return EXIT_WEBHOOK
        reason = webhook_problem(raw)
        if reason:
            print("NG: 環境変数 %s の値が使えません（%s）" % (WEBHOOK_ENV, reason))
            return EXIT_WEBHOOK
        webhook = raw
    code = 1
    try:
        code = _build(root, out, check_only, webhook)
    finally:
        if code != 0:
            prp._remove_out(out)
    return code


def _build(root, out, check_only, webhook):
    # 製品と同じ複製を、製品用の prepare() で作る（変換・ガード・接続先の検査はそのまま）。
    # 検査用は鍵・接続先なし（製品の check-release の複製と同じ）
    if check_only:
        code = prp.prepare(root, out, allow_qa_copy=True)
    else:
        code = prp.prepare(root, out, False, SECRET_ENV, TRANSPORT_ENV, allow_qa_copy=True)
    if code != 0:
        return code
    try:
        copy_qa_dir(root, out)
        godot = os.path.join(out, "project.godot")
        _write(godot, add_qa_autoload(_read(godot)))
        if webhook is not None:
            built_at = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            embed_webhook(out, webhook, git_commit(root), built_at)
        _write(os.path.join(out, prp.QA_MARKER), "")
    except (OSError, ValueError) as e:
        # ValueError のメッセージは値を含まない。OSError は型だけ出す（パスに値は無いが念のため）
        print("NG: QA の複製を作れません: " + (str(e) if isinstance(e, ValueError) else type(e).__name__))
        return EXIT_QA_COPY_NG
    problems = verify_qa_copy(out, webhook)
    if problems:
        for problem in problems:
            print("NG qa-copy: " + problem)
        return EXIT_QA_COPY_NG
    if webhook is None:
        print("QA の検査用の複製を作りました（webhook なし）: " + out)
    else:
        print("QA の複製を作りました: " + out)
        print("webhook・鍵・接続先を書き込みました（値は表示しません）")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="QA 用のプロジェクトの複製を作る")
    parser.add_argument("--root", default=".", help="元のプロジェクト（既定: .）")
    parser.add_argument("--out", required=True, help="出力先（build/ 配下。例: build/release-qa）")
    parser.add_argument(
        "--check-only",
        action="store_true",
        help="検査用: 鍵・接続先・webhook なしで複製を作る（webhook は空のまま。make check-qa）",
    )
    args = parser.parse_args(argv)
    try:
        return build(args.root, args.out, args.check_only)
    except prp.UsageError as e:
        print("エラー: " + str(e), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
