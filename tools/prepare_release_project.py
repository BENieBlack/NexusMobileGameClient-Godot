#!/usr/bin/env python3
"""製品ビルド用に、開発専用のものを除いたプロジェクトの複製を作る。

なぜ複製か:
  E2EDriver（debug/）は project.godot の [autoload] に登録してある。製品ビルドで debug/ だけを
  除外して autoload の行を残すと、起動時にオートロードのロードエラーになる。Godot 4.7 は autoload の
  キーに機能タグ（debug など）を付けても条件付きにしてくれない（すべての場合に読み込まれる）ので、
  「除外して、この 1 行も外す」を人の手順にせず、複製を作る段階で機械的に行う。
  元の project.godot は変えない（開発では E2EDriver が要るため）。

許可リスト方式を選んだ理由:
  除外リスト方式（「開発用のものを除く」）だと、新しい開発用ファイルの足し忘れが製品に混ざる。
  これは誰も気付かない「見えない失敗」になる。許可リスト方式は「迷ったら含めない」になり、
  足し忘れ（含めるべきものを INCLUDE に書き忘れた）は起動検査で壊れて見える。さらに、リポジトリの
  トップレベルとアドオンの全エントリを INCLUDE / EXCLUDE の明示的な 2 リストに分類させ、
  どちらにも無い名前（未分類）があれば失敗にする。足し忘れを「見える失敗」にするための仕組み。

流れ:
  1. 出力先の保護を検査する
  2. 未分類のトップレベル・アドオンが無いか調べる（あれば名前を列挙して終了コード 1。何も消さない）
  3. 出力先を作り直し、INCLUDE のものだけを複製する（アドオンは ADDONS_INCLUDE だけ）
  4. 複製の project.godot から、除外したものを指す autoload と editor_plugins を外す
  5. ガード: 複製の中に、除外したものへの参照、または複製に実在しない res:// の参照が無いか調べる
     （あれば終了コード 1）

製品用の複製（--embed-secret-env。client_design.md 6 節。client-secret-protection）:
  署名の鍵（sign_up の HMAC の鍵）を、複製の中のスタブ（SECRET_STUB）だけに埋め込む。
  鍵は環境変数から読む（引数には環境変数の「名前」だけを渡す。鍵の値をコマンドラインに出さない）。
  元の作業ツリーのスタブは変えない（git の版は常に空）。順序は次のとおり。
    1. 出力先の保護 → 2. 古い出力先を消す → 3. 環境変数の検査（空・不正なら終了コード 3）
    → 未分類の検出・複製・変換 → ガード（鍵を書く前に走らせる。失敗時の行出力に鍵が出ないため）
    → スタブの置換（固定の文字列置換。re.sub を使わない）
  どこかで失敗したら、製品用の出力先を消す（鍵なしの複製を製品用として残さない）。
  鍵・その一部・長さを標準出力・標準エラー・例外メッセージに出さない。
書き出す前の確認（--verify-embedded <複製のパス>）: 複製のスタブに鍵が入っているかだけを確かめる
  （入っていれば 0、いなければ 4。値は出さない。複製は変えない）。他の引数と併用できない。

製品の接続先（release-transport-security 設計 2-2・3-1）:
  製品用の複製の project.godot の [nexus] に、環境変数から接続先を書く（--api-base-url-env など 6 つの引数。
  引数には環境変数の「名前」だけを渡す。URL・host・app_key の値を標準出力・標準エラーに出さない）。
  未設定・空・不正なら終了コード 5。複製を作った後に、接続先と文字列リテラルの検査（下の --verify-transport の
  1 と 2）をツール内で実行し、不合格（終了コード 6）なら製品用の出力先を消す。
書き出す前の確認（--verify-no-qa <複製のパス>）: 複製に QA 専用の通知の部品（qa/・Slack への投稿）が
  入っていないかを確かめる（合格 0 / 不合格 10。理由コードだけを出し、値は出さない。複製は変えない。
  他の動作の引数と併用できない。error-report-to-slack の client_design 7-3・7-4）。
    qa.dir / qa.marker / qa.autoload / qa.ref / qa.symbol（見るものは verify_no_qa の docstring）
  製品用の複製（--embed-secret-env）は、複製の完成の直後にこの検査をツール内でも実行し、不合格なら製品用の出力先を消す。
  このツールは webhook の環境変数を一切読まない（QA の複製は別ツール tools/prepare_qa_project.py で作る。
  製品には webhook を渡さない・入れない）。出力先が QA の複製（.qa-copy あり）なら、上書きせず終了コード 2 で拒否する。
  tools/export_product.py も QA の複製・汚れた複製を書き出さない（10）。製品の複製と QA の複製は混ぜない。
書き出す前の確認（--verify-transport <複製のパス> [--literals-only]）: 複製が https / wss だけかを確かめる
  （合格 0 / 不合格 6。理由コードだけを出し、値は出さない。複製は変えない。他の動作の引数と併用できない）。
    1. [nexus] の接続先（製品用の複製のみ）  2. .gd / .tscn / .tres の http:// ws:// が許可リスト
    （LITERAL_ALLOWLIST）の外に無い  3. debug/ が無い
  --literals-only は 2（と 3）だけ（鍵・URL の無い検査用の複製向け。単独では引数エラー）。

使い方: python3 tools/prepare_release_project.py [--root .] --out build/release-project [--force]
        python3 tools/prepare_release_project.py [--root .] --out build/release-product --embed-secret-env NEXUS_RELEASE_CLIENT_SECRET
        python3 tools/prepare_release_project.py --verify-embedded build/release-product
終了コード: 0 = 成功 / 1 = 未分類の検出、またはガードが参照を検出、またはスタブの形が想定と違う
  / 2 = 引数・出力先の誤り（何も消さない。製品用は make が先に出力先を消す）
  / 3 = 製品用の鍵の環境変数が空・使えない文字を含む / 4 = --verify-embedded で鍵が入っていない
  / 5 = 製品用の接続先の環境変数が未設定・空・不正 / 6 = 接続先の検査の不合格（--verify-transport、製品用の作成中を含む）
  / 10 = 複製に QA 専用の部品が入っている（--verify-no-qa、製品用の作成中を含む。7 〜 9 は export_product.py が使う）
Python 3.9 互換・標準ライブラリのみ。
"""
import argparse
import os
import re
import shutil
import subprocess
import sys

# --- トップレベルの分類（INCLUDE と EXCLUDE の 2 つ。どちらにも無い名前は未分類として失敗にする） ---
# 新しいトップレベルのディレクトリ・ファイルを足したら、どちらかに書く。

# 製品に含めるもの（ゲームの実行に要るもの）
INCLUDE = [
    "project.godot",  # プロジェクト設定（複製では変換する）
    "icon.svg",  # アプリのアイコン（config/icon が参照する）
    "icon.svg.import",  # アイコンのインポート設定
    "THIRD_PARTY_NOTICES.md",  # 第三者の素材・ライブラリの表記（製品にも同梱する。Godot のリソースとしては読まれない）
    "app",  # AppContext・SceneRouter（オートロードの実体）
    "core",  # 共通の基盤
    "contexts",  # 機能ごとのコンテキスト（シーン・スクリプト）
    "master_data",  # マスターデータの取り込み
    "data",  # データ（マスターの DB など）
    "assets",  # フォント・UI 画像
    "addons",  # 実行に要るアドオン（中身は ADDONS_INCLUDE / ADDONS_EXCLUDE で分類）
    "export_presets.cfg",  # 書き出しプリセット（元にあれば複製にも入れる。無ければ複製の中に置く）
]

# 製品に含めないもの（理由つき）
EXCLUDE = [
    ".git",  # バージョン管理
    ".godot",  # エディタのキャッシュ（複製側で import が作り直す）
    ".gitignore",  # バージョン管理の設定
    ".gitattributes",  # バージョン管理の設定
    ".editorconfig",  # エディタの設定
    ".gdlintrc",  # lint の設定（開発用）
    ".claude",  # AI エージェントの設定・規約
    ".opencode",  # AI エージェントの設定
    ".github",  # CI の設定
    "opencode.json",  # AI エージェントの設定
    "CLAUDE.md",  # 開発の案内
    "Makefile",  # 開発コマンド
    "LICENSE",  # リポジトリのライセンス表記（製品側の表記は別途用意する）
    "README.md",  # リポジトリの案内（開発者向け。製品には入れない）
    "docs",  # 設計・手順の文書
    "debug",  # 開発専用（E2EDriver・検証スクリプト）
    "qa",  # QA 専用の通知の部品（Slack への投稿）。製品には入れない。QA の複製だけ別ツールが丸ごと足す。足さないと未分類で check-release が落ちる
    "tests",  # テスト
    "scripts",  # 開発用スクリプト（個人情報の検査）
    "tools",  # 開発用ツール（この複製の生成を含む）
    "reports",  # テストの出力
    "build",  # この複製の出力先
    ".make-logs",  # make の検査ログ
    ".venv-tools",  # lint 用の Python 環境
]

# addons/ 直下の分類。ここも未分類があれば失敗にする（実在のディレクトリが対象。git 管理外で入るものも含む）
ADDONS_INCLUDE = ["godot-sqlite"]  # SQLite（マスターデータの読み込みに要る）
ADDONS_EXCLUDE = ["gdUnit4"]  # テスト基盤。実行には要らない（git に入れず make setup-tools で入る）

# 複製の中に残ってはいけない参照（これらのパスはガードで検出する。製品コードが開発専用のものに依存している誤り）
# res://qa/ は QA 専用の通知の部品（静的な参照は check-deps の T1 でも落ちる。ここは二重の防御）
FORBIDDEN_REFS = ["res://debug/", "res://tests/", "res://addons/gdUnit4", "res://qa/"]

# autoload のスクリプトがこの接頭辞で始まるエントリは、複製の project.godot から削除する（E2EDriver など）
# res://qa/ は QaErrorReporter の autoload の行を外すため（E2EDriver と同じ仕組み）
EXCLUDED_AUTOLOAD_PREFIXES = ["res://debug/", "res://tests/", "res://addons/gdUnit4/", "res://qa/"]

# editor_plugins の enabled から外すプラグイン（plugin.cfg のパスの接頭辞。godot-sqlite は残す）
EXCLUDED_PLUGIN_PREFIXES = ["res://addons/gdUnit4/"]

# 無視するファイル名（OS・Python のゴミ。分類の対象にせず、複製もしない）
IGNORE_NAMES = {".DS_Store", "__pycache__"}

# ガードで読む拡張子（project.godot は名前で判定）
GUARD_EXTENSIONS = (".gd", ".tscn", ".tres")

# 署名の鍵を埋め込むスタブ（root からの相対。git の版は常に空の定数 1 個だけ）
SECRET_STUB = "contexts/auth/data/api/embedded_client_secret.gd"

# スタブの空の定数の行（この行が全体でちょうど 1 つあるときだけ鍵入りの行に置き換える）
STUB_EMPTY_LINE = 'const VALUE := ""'

# 鍵に使える文字: 表示可能な ASCII（0x21-0x7E）から、GDScript の文字列を壊す " と \ を除く
SECRET_CHARS = frozenset(chr(c) for c in range(0x21, 0x7F)) - {'"', "\\"}

# 鍵入りの定数の行の形（全体が一致するものだけ。鍵は 1 字以上）
STUB_EMBEDDED_RE = re.compile(r'const VALUE := "[\x21\x23-\x5b\x5d-\x7e]+"')

# 出力先として --force なしで消してよい場所（root からの相対）
SAFE_OUT_DIR = "build"


# --- 製品の接続先（https / wss の強制。release-transport-security 設計 2-2・3-1） ---

# [nexus] のキー → 製品用の接続先を読む環境変数の名前を渡す引数（値ではなく名前だけを渡す）
TRANSPORT_ENV_ARGS = [
    ("api_base_url", "--api-base-url-env"),
    ("master_base_url", "--master-base-url-env"),
    ("reverb_host", "--reverb-host-env"),
    ("reverb_port", "--reverb-port-env"),
    ("reverb_scheme", "--reverb-scheme-env"),
    ("reverb_app_key", "--reverb-app-key-env"),
]

# 接続先の値の形（不正なら終了コード 5。引用符・空白・バックスラッシュを含められないので project.godot を壊さない）
API_URL_RE = re.compile(r"https://([A-Za-z0-9.-]+)(?::([0-9]{1,5}))?(/[^\s\"\\]*)?")
MASTER_URL_RE = re.compile(r"https://([A-Za-z0-9.-]+)(?::([0-9]{1,5}))?")  # マスターは origin だけ（MasterBaseUrl と同じ）
HOST_RE = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?")  # 英数字で始まり終わる
PORT_RE = re.compile(r"[0-9]{1,5}")
APP_KEY_RE = re.compile(r"[A-Za-z0-9._-]+")

# 製品の接続先にしてはいけない host（開発の宛先）
LOCAL_HOSTS = ("localhost", "0.0.0.0", "::1")


def is_local_host(host):
    """開発の宛先（localhost・127.0.0.0/8・0.0.0.0・::1）か。末尾のドットを落とし、小文字で比べる。"""
    h = host.strip().rstrip(".").lower().strip("[]")
    return h in LOCAL_HOSTS or re.fullmatch(r"127(\.[0-9]{1,3}){3}", h) is not None


def is_valid_host(host):
    """ホスト名の形（英数字で始まり終わり、`..` を含まない）。"""
    return HOST_RE.fullmatch(host) is not None and ".." not in host


def is_valid_port(raw):
    """ポート番号（数字のみで 1〜65535）。"""
    return PORT_RE.fullmatch(raw) is not None and 1 <= int(raw) <= 65535

# --verify-transport の不合格の終了コード
EXIT_TRANSPORT_ENV = 5
EXIT_TRANSPORT_NG = 6

# --- 製品の複製に QA 専用の部品が無いことの検査（verify_no_qa。error-report-to-slack 設計 7-4） ---

# 不合格の終了コード（既存の 0〜9 の次。7 〜 9 は export_product.py のプリセット・環境変数・書き出し）
EXIT_QA_NG = 10

# QA の複製だけに置くマーカーファイル（複製のルート。製品の書き出しツールが QA の複製を見分けるため）
QA_MARKER = ".qa-copy"

# qa.symbol で探す文字列。Slack の投稿用ホスト名・QA の部品のクラス名・QA 用の環境変数名の接頭辞。
# このリストの文字列は tools/（複製に入らない）にだけ置く。製品のコードには出さない（F19）
QA_SYMBOLS = (
    "hooks.slack.com",
    "QaErrorReporter",
    "EmbeddedReportWebhook",
    "ReportWebhookSource",
    "NEXUS_QA_",
    "res://qa/",  # .cfg・.json など qa.ref の対象外の拡張子にある参照も拾う
)

# qa.ref で探す参照（res:// の qa/）を持ちうるファイル
QA_REF_NAMES = ("project.godot", "export_presets.cfg")
QA_REF_EXTENSIONS = (".gd", ".tscn", ".tres")

# 文字列リテラルの検査で許す http:// ・ ws:// の行（ファイル → [(コメントを除いた行の全文, 理由)]）。
# 足すときは理由を書く。許可は行単位で、行の全文が一致するものだけ。複製に実在しない項目は失敗にする（古い許可を残さない）。
LITERAL_ALLOWLIST = {
    "core/data/config/api_config.gd": [
        (
            'const DEFAULT_API_BASE_URL := "http://localhost:8090/api"',
            "開発の既定値。製品では実行時の検証（TransportPolicy）が弾き、製品用の複製は [nexus] で上書きする",
        ),
        (
            'const DEFAULT_MASTER_BASE_URL := "http://localhost:8091"',
            "開発の既定値。同上",
        ),
    ],
    "core/data/http/document_url.gd": [
        (
            'if trimmed.begins_with("http://") or trimmed.begins_with("https://"):',
            "スキームの判定だけ（接続先ではない）",
        ),
    ],
    "core/presentation/html_to_bbcode.gd": [
        (
            'if not (lower.begins_with("http://") or lower.begins_with("https://")):',
            "リンクのスキームの判定だけ（接続先ではない）",
        ),
    ],
    "contexts/information/presentation/information/information_body.gd": [
        (
            'const OPENABLE_SCHEMES: Array[String] = ["http://", "https://"]',
            "外部リンクを開けるスキームの判定だけ（接続先ではない）",
        ),
    ],
    "contexts/agreement/presentation/terms_viewer/terms_viewer_presenter.gd": [
        (
            'const OPENABLE_SCHEMES: Array[String] = ["http://", "https://"]',
            "外部リンクを開けるスキームの判定だけ（接続先ではない）",
        ),
    ],
}

# 見つけたら不合格にする平文のスキーム（"https://" "wss://" はこの文字列を部分文字列に持たない）
INSECURE_SCHEMES = ("http://", "ws://")


class UsageError(Exception):
    """引数・出力先の誤り。終了コード 2 にする。"""


def check_out_dir(root, out, force):
    """出力先を消してよいか検査する。危険なら UsageError（何も消さない）。

    守るもの: ルート（/）・ホーム・リポジトリのルート・その親（祖先）・複製元として使うトップのものを
    消さない。--force でも同じ。build/ 配下以外は、--force が無ければ拒否する。
    """
    root = os.path.realpath(root)
    out = os.path.realpath(out)
    if out == os.path.dirname(out):
        raise UsageError("出力先がファイルシステムのルートです: " + out)
    if out == os.path.realpath(os.path.expanduser("~")):
        raise UsageError("出力先がホームディレクトリです: " + out)
    # 出力先が root と同じ、または root を含む（祖先）なら、リポジトリごと消してしまう
    if out == root or root.startswith(out + os.sep):
        raise UsageError("出力先がリポジトリのルート（またはその祖先）です: " + out)
    # 出力先が複製元（INCLUDE のもの）と同じ、またはその中だと、元を消す・自分自身を複製してしまう
    for name in INCLUDE:
        source = os.path.join(root, name)
        if out == source or out.startswith(source + os.sep):
            raise UsageError("出力先が複製元の中です: " + out)
    safe = os.path.join(root, SAFE_OUT_DIR) + os.sep
    if not (out + os.sep).startswith(safe) and not force:
        raise UsageError(
            "出力先が %s/ 配下ではありません（消してよいなら --force）: %s" % (SAFE_OUT_DIR, out)
        )
    return out


def top_level_entries(root):
    """リポジトリのルート直下のエントリ名を返す。

    git 管理下なら `git ls-files` の最上位（管理されているものだけ。個人の未追跡ファイルや
    エディタ・OS のゴミで失敗しないため）。git が無い・使えないときは os.listdir（IGNORE_NAMES を除く）。
    """
    if os.path.isdir(os.path.join(root, ".git")):
        try:
            result = subprocess.run(
                ["git", "-C", root, "ls-files", "-z"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                check=True,
            )
            names = {p.split(b"/")[0].decode("utf-8") for p in result.stdout.split(b"\0") if p}
            return sorted(names - IGNORE_NAMES)
        except (OSError, subprocess.CalledProcessError):
            pass  # git が使えない: listdir に回る
    return sorted(set(os.listdir(root)) - IGNORE_NAMES)


def find_unclassified(root):
    """INCLUDE / EXCLUDE に無いトップレベルと、ADDONS_* に無いアドオンの名前を返す。

    戻り値: (未分類のトップレベル, 未分類のアドオン)。アドオンは実在のディレクトリだけが対象
    （addons/README.md のようなファイルは見ない）。
    """
    known = set(INCLUDE) | set(EXCLUDE)
    top = [n for n in top_level_entries(root) if n not in known]
    addons = []
    addons_dir = os.path.join(root, "addons")
    if os.path.isdir(addons_dir):
        known_addons = set(ADDONS_INCLUDE) | set(ADDONS_EXCLUDE)
        for name in sorted(os.listdir(addons_dir)):
            if name in IGNORE_NAMES or not os.path.isdir(os.path.join(addons_dir, name)):
                continue
            if name not in known_addons:
                addons.append(name)
    return top, addons


def copy_project(root, out):
    """INCLUDE のものを out に複製し、コピーしたファイル数を返す。addons/ は ADDONS_INCLUDE だけ。"""
    root = os.path.realpath(root)
    os.makedirs(out)
    skip = shutil.ignore_patterns(*sorted(IGNORE_NAMES), "*.pyc")
    for name in INCLUDE:
        source = os.path.join(root, name)
        target = os.path.join(out, name)
        if name == "addons":
            os.makedirs(target, exist_ok=True)
            for addon in ADDONS_INCLUDE:
                if os.path.isdir(os.path.join(source, addon)):
                    shutil.copytree(os.path.join(source, addon), os.path.join(target, addon), ignore=skip)
        elif os.path.isdir(source):
            shutil.copytree(source, target, ignore=skip)
        elif os.path.isfile(source):
            shutil.copy2(source, target)
        # data/ や export_presets.cfg は無いことがある
    count = 0
    for _dir, _dirs, files in os.walk(out):
        count += len(files)
    return count


def _autoload_script(line):
    """autoload の行（例: `E2EDriver="*res://debug/e2e_driver.gd"`）から res:// のパスを取り出す。無ければ None。

    先頭の `*` は「シングルトンとして有効」の印なので落とす。
    """
    match = re.match(r'^\s*[A-Za-z_][A-Za-z0-9_]*\s*=\s*"\*?(res://[^"]*)"', line)
    return match.group(1) if match else None


def transform_project_godot(text):
    """project.godot の本文を製品用に変換する。(新しい本文, 削除した autoload 名, 外したプラグイン) を返す。

    変換:
      - [autoload]: スクリプトが除外ディレクトリ（debug/・tests/・gdUnit4）にあるエントリを行ごと削除
        （残すとオートロードのロードエラーになる）。他のエントリと順序は変えない。
      - [editor_plugins] の enabled: 除外したアドオンの plugin.cfg を外す。複製に gdUnit4 が無いので、
        残すとプラグインの読み込み失敗になる。godot-sqlite など他のプラグインは残す。
    """
    section = ""
    removed_autoloads = []
    removed_plugins = []
    out_lines = []
    for line in text.splitlines(keepends=True):
        header = re.match(r"^\s*\[([^\]]+)\]", line)
        if header:
            section = header.group(1)
        elif section == "autoload":
            script = _autoload_script(line)
            if script and any(script.startswith(p) for p in EXCLUDED_AUTOLOAD_PREFIXES):
                removed_autoloads.append(line.split("=")[0].strip())
                continue
        elif section == "editor_plugins" and re.match(r"^\s*enabled\s*=", line):
            kept = []
            for path in re.findall(r'"([^"]*)"', line):
                if any(path.startswith(p) for p in EXCLUDED_PLUGIN_PREFIXES):
                    removed_plugins.append(path)
                else:
                    kept.append(path)
            newline = "\n" if line.endswith("\n") else ""
            line = "enabled=PackedStringArray(%s)%s" % (
                ", ".join('"%s"' % p for p in kept),
                newline,
            )
        out_lines.append(line)
    return "".join(out_lines), removed_autoloads, removed_plugins


# res:// のパスを取り出す正規表現。引用符・空白・括弧・カンマ・`]` までをパスとする
# 例: `preload("res://core/toast.gd")` → core/toast.gd /  `path="res://assets/ui/a.png"` → assets/ui/a.png
RES_PATH_RE = re.compile(r"res://([^\"'\s)\],]*)")


def _is_comment(name, line):
    """コメント行か。project.godot は `;`、.gd は `#` で始まる行（説明文なので参照として見ない）。"""
    stripped = line.lstrip()
    if name == "project.godot":
        return stripped.startswith(";")
    if name.endswith(".gd"):
        return stripped.startswith("#")
    return False


def find_bad_refs(out):
    """複製に残った問題のある参照を [(相対パス, 行番号, 行, 理由)] で返す。

    最終防衛線として 2 種類を調べる:
      - 除外したもの（FORBIDDEN_REFS）への参照: 製品コードが debug/ や tests/ に依存している誤り
      - 複製に実在しない res:// の参照: INCLUDE への入れ忘れ（書き出す前に検出する）
    対象外: コメント行、`.godot` 配下（インポートの生成物）、動的に組み立てる文字列
    （`%` `{` `*` を含む。例: "res://assets/%s.png" % name）、末尾が `/` のディレクトリ接頭辞は
    ディレクトリの実在だけ見る。
    """
    found = []
    for directory, _dirs, files in os.walk(out):
        # 生成物（.godot）は見ない
        if os.path.relpath(directory, out).split(os.sep)[0] == ".godot":
            continue
        for name in sorted(files):
            if not (name.endswith(GUARD_EXTENSIONS) or name == "project.godot"):
                continue
            path = os.path.join(directory, name)
            rel = os.path.relpath(path, out)
            with open(path, encoding="utf-8", errors="replace") as f:
                for number, line in enumerate(f, 1):
                    if _is_comment(name, line):
                        continue
                    if any(ref in line for ref in FORBIDDEN_REFS):
                        found.append((rel, number, line.rstrip(), "除外したものへの参照"))
                        continue  # 実在チェックと二重に出さない
                    for ref in RES_PATH_RE.findall(line):
                        if not ref or any(c in ref for c in "%{*"):
                            continue
                        if ref.split("/")[0] == ".godot":
                            continue
                        if not os.path.exists(os.path.join(out, ref)):
                            found.append((rel, number, line.rstrip(), "複製に無い res://" + ref + " への参照"))
    return found


def check_secret(secret):
    """鍵として使えるか。使えれば None、使えなければ理由（値は含めない）を返す。"""
    if secret == "":
        return "空です"
    if any(c not in SECRET_CHARS for c in secret):
        return "使えない文字（空白・制御文字・引用符・バックスラッシュ・ASCII 以外）を含みます"
    return None


def _split_lines(text):
    """改行を保ったまま行に分ける。"""
    return text.splitlines(keepends=True)


def _line_body(line):
    """行末の改行（\\n / \\r\\n）を除いた本体。"""
    return line.rstrip("\r\n")


def embed_secret_text(text, secret):
    """スタブの本文の空の定数の行を、鍵入りの行に置き換えた本文を返す。

    空の定数の行（STUB_EMPTY_LINE。行全体が一致）がちょうど 1 つでなければ ValueError。
    置換は行単位の固定の文字列の組み立てで行い、re.sub を使わない（鍵の中の \\ や \\1 が置換の記法として
    解釈されないため）。鍵の検査（check_secret）は呼び出し側が先に行う。メッセージに鍵を含めない。
    """
    lines = _split_lines(text)
    indexes = [i for i, line in enumerate(lines) if _line_body(line) == STUB_EMPTY_LINE]
    if len(indexes) != 1:
        raise ValueError("スタブに %s の行がちょうど 1 つありません（%d 個）" % (STUB_EMPTY_LINE, len(indexes)))
    i = indexes[0]
    newline = lines[i][len(_line_body(lines[i])) :]
    lines[i] = 'const VALUE := "' + secret + '"' + newline
    return "".join(lines)


def stub_has_secret(text):
    """スタブの本文に、鍵入りの定数の行がちょうど 1 つあり、他に VALUE を宣言する行が無いか。

    コメント行・空文字に文字を足す式・static var など別の宣言での上書き・VALUE が複数・空の定数は通らない。
    """
    lines = [_line_body(line) for line in _split_lines(text)]
    matches = [i for i, line in enumerate(lines) if STUB_EMBEDDED_RE.fullmatch(line)]
    if len(matches) != 1:
        return False
    for i, line in enumerate(lines):
        if i != matches[0] and not line.lstrip().startswith("#") and re.search(r"\bVALUE\b", line):
            return False
    return True


def verify_embedded(project_dir):
    """複製のスタブに鍵が入っているか確かめ、終了コード（0 = 鍵入り / 4 = 鍵なし）を返す。

    複製のパス・スタブが無いときも 4（書き出さない側に倒す）。値・長さ・一部は出力しない。複製は変えない。
    """
    stub = os.path.join(project_dir, SECRET_STUB)
    if not os.path.isdir(project_dir):
        print("鍵なし（複製のディレクトリがありません）")
        return 4
    if not os.path.isfile(stub):
        print("鍵なし（スタブがありません）")
        return 4
    with open(stub, encoding="utf-8", newline="") as f:
        text = f.read()
    if not stub_has_secret(text):
        print("鍵なし（スタブに鍵入りの定数がありません）")
        return 4
    print("鍵入り")
    return 0


def strip_code_comment(line):
    """GDScript の 1 行から、文字列の外の `#` 以降（行末コメント）を除く。判定は「コメントを除いたコード部分」で行う。"""
    quote = ""
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 1  # エスケープの次の 1 字は文字列の終わりと見なさない
            elif c == quote:
                quote = ""
        elif c in "\"'":
            quote = c
        elif c == "#":
            return line[:i]
        i += 1
    return line


def parse_nexus_section(text):
    """project.godot の本文から [nexus] の key="value" を {キー: 値} で返す。セクションが無ければ None。

    値が引用符で囲まれていない行は無視する（欠けているのと同じ扱い）。
    """
    section = None
    values = None
    for line in text.splitlines():
        header = re.match(r"^\s*\[([^\]]+)\]", line)
        if header:
            section = header.group(1)
            if section == "nexus" and values is None:
                values = {}
            continue
        if section != "nexus" or line.lstrip().startswith(";"):
            continue
        match = re.match(r'^\s*([A-Za-z0-9_/.]+)\s*=\s*"(.*)"\s*$', line)
        if match:
            values[match.group(1)] = match.group(2)
    return values


def normalize_reverb_scheme(raw):
    """reverb_scheme の表記ゆれ（https / wss、大文字小文字、末尾の :// や :）を wss に直す。他は None（ws・不正）。"""
    scheme = raw.strip().lower()
    for suffix in ("://", ":"):
        if scheme.endswith(suffix):
            scheme = scheme[: -len(suffix)]
            break
    return "wss" if scheme in ("https", "wss") else None


def transport_setting_problems(values):
    """[nexus] の値の辞書（無ければ None）から、不合格の理由コードの一覧を返す。値は含めない。"""
    if values is None:
        return ["nexus.section.missing"]
    problems = []
    for key in ("api_base_url", "master_base_url"):
        value = values.get(key)
        if value is None or value == "":
            problems.append("nexus.%s.missing" % key)
        elif not (value.startswith("https://") and len(value) > len("https://")):
            problems.append("nexus.%s.not_https" % key)
    scheme = values.get("reverb_scheme")
    if scheme is None or scheme == "":
        problems.append("nexus.reverb_scheme.missing")
    elif normalize_reverb_scheme(scheme) is None:
        problems.append("nexus.reverb_scheme.not_wss")
    host = values.get("reverb_host")
    if host is None or host.strip() == "":
        problems.append("nexus.reverb_host.missing")
    elif is_local_host(host):
        problems.append("nexus.reverb_host.local")
    return problems


def transport_literal_problems(project_dir, allowlist=None):
    """複製の .gd / .tscn / .tres にある http:// ・ ws:// を、許可リストと突き合わせる。

    戻り値: [(相対パス, 行番号 または 0, 理由コード)]。行の内容（URL）は返さない。
      - literal.unlisted: 許可リストに無い出現（コメントを除いたコード部分に平文のスキームがある行）
      - allowlist.stale: 許可リストの項目が複製に実在しない（リネームや削除で古くなった）
    .gd は行末コメントを除いて判定し、.tscn / .tres は `;` で始まる行を除く。アドオンも対象（製品に入る物）。
    """
    allowlist = LITERAL_ALLOWLIST if allowlist is None else allowlist
    allowed = {rel: {text for text, _reason in items} for rel, items in allowlist.items()}
    seen = {rel: set() for rel in allowlist}
    problems = []
    for directory, _dirs, files in os.walk(project_dir):
        if os.path.relpath(directory, project_dir).split(os.sep)[0] == ".godot":
            continue  # 生成物
        for name in sorted(files):
            if not name.endswith(GUARD_EXTENSIONS):
                continue
            path = os.path.join(directory, name)
            rel = os.path.relpath(path, project_dir).replace(os.sep, "/")
            with open(path, encoding="utf-8", errors="replace") as f:
                for number, line in enumerate(f, 1):
                    if name.endswith(".gd"):
                        code = strip_code_comment(line).strip()
                    elif line.lstrip().startswith(";"):
                        continue
                    else:
                        code = line.strip()
                    if not any(scheme in code.lower() for scheme in INSECURE_SCHEMES):  # HTTP:// も検出
                        continue
                    if code in allowed.get(rel, ()):
                        seen[rel].add(code)
                    else:
                        problems.append((rel, number, "literal.unlisted"))
    # 許可した行が複製に 1 つも無い項目（行が変わった・ファイルが無い）は古い許可として失敗にする
    for rel, items in allowlist.items():
        for text, _reason in items:
            if text not in seen[rel]:
                problems.append((rel, 0, "allowlist.stale"))
    return problems


def verify_transport(project_dir, literals_only=False, allowlist=None):
    """複製が https / wss だけかを確かめ、終了コード（0 = 合格 / 6 = 不合格）を返す。

    見るもの: 1. [nexus] の接続先（literals_only なら見ない）、2. 文字列リテラル、3. debug/ が無いこと。
    パスが無い・ディレクトリでないときも 6（書き出さない側に倒す）。複製は変えない。
    出力は理由コードとファイル・行番号だけ（URL・host・app_key の値は出さない）。
    """
    if not os.path.isdir(project_dir):
        print("NG transport: dir.missing")
        return EXIT_TRANSPORT_NG
    codes = []
    if not literals_only:
        godot_path = os.path.join(project_dir, "project.godot")
        if not os.path.isfile(godot_path):
            codes.append("project_godot.missing")
        else:
            with open(godot_path, encoding="utf-8") as f:
                codes.extend(transport_setting_problems(parse_nexus_section(f.read())))
    for rel, number, code in transport_literal_problems(project_dir, allowlist):
        codes.append("%s (%s%s)" % (code, rel, ":%d" % number if number else ""))
    if os.path.exists(os.path.join(project_dir, "debug")):
        codes.append("debug.exists")
    if codes:
        for code in codes:
            print("NG transport: " + code)
        return EXIT_TRANSPORT_NG
    print("OK transport: " + ("文字列リテラルは https / wss のみ" if literals_only else "接続先と文字列リテラルは https / wss のみ"))
    return 0


def read_transport_env(env_names):
    """環境変数（名前の辞書 {キー: 環境変数名}）から接続先を読む。(値の辞書, None) か (None, エラーの文) を返す。

    エラーの文は環境変数の名前と理由だけ（値を含めない）。reverb_scheme は wss に正規化する。
    """
    checks = {
        "api_base_url": (API_URL_RE, "https:// で始まる URL"),
        "master_base_url": (MASTER_URL_RE, "https:// で始まる origin（パスなし）"),
        "reverb_host": (HOST_RE, "ホスト名"),
        "reverb_port": (PORT_RE, "ポート番号"),
        "reverb_app_key": (APP_KEY_RE, "英数字と . _ - の文字列"),
    }
    values = {}
    for key, _arg in TRANSPORT_ENV_ARGS:
        name = env_names[key]
        raw = os.environ.get(name)
        if raw is None:
            return None, "環境変数 %s が設定されていません" % name
        if raw == "":
            return None, "環境変数 %s が空です" % name
        if key == "reverb_scheme":
            scheme = normalize_reverb_scheme(raw)
            if scheme is None:
                return None, "環境変数 %s の値が使えません（https または wss）" % name
            values[key] = scheme
            continue
        pattern, label = checks[key]
        match = pattern.fullmatch(raw)
        if key == "reverb_host":
            host, port = raw, None
        elif match and key in ("api_base_url", "master_base_url"):
            host, port = match.group(1), match.group(2)
        else:
            host, port = None, None
        # host を持つ値（URL の host と reverb_host）は同じ判定を通す。値は出さない
        if host is not None and is_local_host(host):
            return None, "環境変数 %s の値が使えません（開発用の宛先）" % name
        if not match or (host is not None and not is_valid_host(host)):
            return None, "環境変数 %s の値が使えません（%s）" % (name, label)
        if key == "reverb_port" and not is_valid_port(raw):
            return None, "環境変数 %s の値が使えません（1〜65535）" % name
        if port is not None and not is_valid_port(port):
            return None, "環境変数 %s の値が使えません（ポートは 1〜65535）" % name
        values[key] = raw
    return values, None


def set_nexus_values(text, values):
    """project.godot の本文の [nexus] に key="value" を書く（あるキーは置き換え、無ければセクション末尾に足す）。

    [nexus] が無ければ末尾にセクションごと足す。他のセクション・コメントは変えない。値は read_transport_env で
    形を検査済み（引用符・バックスラッシュを含まない）の前提。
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
            if header.group(1) == "nexus":
                start = i
    if start is None:
        if lines and not lines[-1].endswith("\n"):
            lines[-1] += "\n"
        lines += ["\n", "[nexus]\n", "\n"] + ['%s="%s"\n' % kv for kv in values.items()]
        return "".join(lines)
    pending = dict(values)
    for i in range(start + 1, end):
        match = re.match(r"^\s*([A-Za-z0-9_/.]+)\s*=", lines[i])
        if match and match.group(1) in pending:
            lines[i] = '%s="%s"\n' % (match.group(1), pending.pop(match.group(1)))
    # セクション末尾の空行の手前に、無かったキーを足す
    insert_at = end
    while insert_at > start + 1 and lines[insert_at - 1].strip() == "":
        insert_at -= 1
    if insert_at > 0 and not lines[insert_at - 1].endswith("\n"):
        lines[insert_at - 1] += "\n"
    lines[insert_at:insert_at] = ['%s="%s"\n' % kv for kv in pending.items()]
    return "".join(lines)


def _is_qa_autoload_line(line):
    """[autoload] の 1 行が QaErrorReporter か、res://qa/ を指すか。"""
    if _autoload_script(line) is not None and _autoload_script(line).startswith("res://qa/"):
        return True
    return re.match(r"^\s*QaErrorReporter\s*=", line) is not None


def _qa_symbol_problems(project_dir):
    """複製のテキストファイルすべて（.godot を除く）を調べ、[(相対パス, 理由コード)] を返す。

    理由コード: qa.symbol = QA_SYMBOLS のどれかを含む / qa.unreadable = 読めなかった
    （読めないファイルは中身を確かめられないので、黙って飛ばさず不合格側に倒す）。
    照合は大文字小文字を区別しない（`Hooks.Slack.com` のような綴りも拾う）。
    テキストかどうかは「先頭 8 KB に NUL バイトが無い」で見る。SQLite・画像・フォントなどのバイナリは
    偶然の一致で製品の複製を落とさないよう読み飛ばす（QA の文字列は文字として書かれるテキストに入る）。
    どの文字列に当たったかは返さない（出力に QA の部品の名前を増やさないため）。
    """
    found = []
    needles = [sym.lower().encode("utf-8") for sym in QA_SYMBOLS]
    for directory, dirs, files in os.walk(project_dir):
        dirs[:] = [d for d in dirs if not (os.path.relpath(os.path.join(directory, d), project_dir) == ".godot")]
        for name in sorted(files):
            path = os.path.join(directory, name)
            rel = os.path.relpath(path, project_dir).replace(os.sep, "/")
            try:
                with open(path, "rb") as f:
                    data = f.read()
            except OSError:
                found.append((rel, "qa.unreadable"))
                continue
            if b"\0" in data[:8192]:
                continue
            lowered = data.lower()
            if any(needle in lowered for needle in needles):
                found.append((rel, "qa.symbol"))
    return found


def verify_no_qa(project_dir):
    """製品の複製に QA 専用の部品が無いかを確かめ、終了コード（0 = 合格 / 10 = 不合格）を返す。

    見るもの（落ちたら 10。出力は理由コードとファイル・行番号だけで、値は出さない。複製は変えない）:
      - qa.dir     : ルートに qa/ がある
      - qa.marker  : ルートに .qa-copy がある（QA の複製の印）
      - qa.autoload: project.godot の [autoload] に QaErrorReporter か res://qa/ を指す行がある
      - qa.ref     : .gd・.tscn・.tres・project.godot・export_presets.cfg に res://qa/ がある（コメント行も数える。
                     コメントに書いても製品に痕跡が残るため）
      - qa.symbol  : テキストファイルすべて（.godot を除く）に QA_SYMBOLS がある
    複製のパスが無い・ディレクトリでないときも 10（書き出さない側に倒す）。
    """
    if not os.path.isdir(project_dir):
        print("NG no-qa: dir.missing")
        return EXIT_QA_NG
    codes = []
    if os.path.exists(os.path.join(project_dir, "qa")):
        codes.append("qa.dir")
    if os.path.exists(os.path.join(project_dir, QA_MARKER)):
        codes.append("qa.marker")
    godot_path = os.path.join(project_dir, "project.godot")
    if os.path.isfile(godot_path):
        section = ""
        with open(godot_path, encoding="utf-8", errors="replace") as f:
            for number, line in enumerate(f, 1):
                header = re.match(r"^\s*\[([^\]]+)\]", line)
                if header:
                    section = header.group(1)
                elif section == "autoload" and _is_qa_autoload_line(line):
                    codes.append("qa.autoload (project.godot:%d)" % number)
    for directory, dirs, files in os.walk(project_dir):
        dirs[:] = [d for d in dirs if os.path.relpath(os.path.join(directory, d), project_dir) != ".godot"]
        for name in sorted(files):
            if not (name.endswith(QA_REF_EXTENSIONS) or name in QA_REF_NAMES):
                continue
            path = os.path.join(directory, name)
            rel = os.path.relpath(path, project_dir).replace(os.sep, "/")
            with open(path, encoding="utf-8", errors="replace") as f:
                for number, line in enumerate(f, 1):
                    if "res://qa/" in line:
                        codes.append("qa.ref (%s:%d)" % (rel, number))
    for rel, code in _qa_symbol_problems(project_dir):
        codes.append("%s (%s)" % (code, rel))
    if codes:
        for code in codes:
            print("NG no-qa: " + code)
        return EXIT_QA_NG
    print("OK no-qa: 製品の複製に QA 専用の部品はありません")
    return 0


def _remove_out(out):
    """製品用の出力先を消す（無ければ何もしない）。"""
    if os.path.lexists(out):
        shutil.rmtree(out)


def prepare(root, out, force=False, embed_secret_env=None, transport_env=None, allow_qa_copy=False):
    """複製を作って変換・検査する。終了コードを返す。

    出力先に QA の複製（.qa-copy）が既にあれば拒否する（UsageError。製品のツールが QA の複製を上書き・再利用しない。
    QA の複製を作るツール prepare_qa_project.py だけが allow_qa_copy=True で呼ぶ）。

    embed_secret_env が環境変数の名前なら製品用（鍵を複製のスタブに埋め込む）。製品用は、どの段階で
    失敗しても（終了コード 0 以外）出力先を消す。出力先の保護で失敗（UsageError）したときは消さない。
    transport_env は {[nexus] のキー: 環境変数の名前}（製品の接続先。値ではなく名前）。指定すると複製の
    [nexus] に書き、複製を作った後に接続先と文字列リテラルの検査をして、不合格なら複製を消す。
    """
    out = check_out_dir(root, out, force)
    if not allow_qa_copy and os.path.exists(os.path.join(out, QA_MARKER)):
        raise UsageError("出力先は QA の複製です（製品のツールは QA の複製を扱いません）: " + out)
    if embed_secret_env is None:
        return _prepare(root, out, None, transport_env)
    # 製品用: 古い出力を先に消す（以降の失敗で前回の複製が残らない）
    _remove_out(out)
    code = 1
    try:
        code = _prepare(root, out, embed_secret_env, transport_env)
    finally:
        if code != 0:
            _remove_out(out)
    return code


def _prepare(root, out, embed_secret_env, transport_env=None):
    secret = None
    if embed_secret_env is not None:
        secret = os.environ.get(embed_secret_env, "")
        reason = check_secret(secret)
        if reason:
            print("NG: 環境変数 %s の値が使えません: %s" % (embed_secret_env, reason))
            return 3
    transport_values = None
    if transport_env is not None:
        transport_values, error = read_transport_env(transport_env)
        if error:
            print("NG: " + error)
            return EXIT_TRANSPORT_ENV

    # 未分類があれば、何も消さずに失敗する（足し忘れを必ず気付かせる）
    unclassified_top, unclassified_addons = find_unclassified(os.path.realpath(root))
    if unclassified_top or unclassified_addons:
        print("NG: 製品に含めるか除外するか未分類のものがあります:")
        for name in unclassified_top:
            print("  トップレベル: " + name)
        for name in unclassified_addons:
            print("  addons/" + name)
        print(
            "製品に含めるか除外するかを tools/prepare_release_project.py の INCLUDE / EXCLUDE"
            "（アドオンは ADDONS_INCLUDE / ADDONS_EXCLUDE）に追加してください"
        )
        return 1

    if os.path.lexists(out):
        shutil.rmtree(out)
    count = copy_project(root, out)

    godot_path = os.path.join(out, "project.godot")
    with open(godot_path, encoding="utf-8") as f:
        text = f.read()
    new_text, autoloads, plugins = transform_project_godot(text)
    if transport_values is not None:
        new_text = set_nexus_values(new_text, transport_values)
    with open(godot_path, "w", encoding="utf-8") as f:
        f.write(new_text)

    print("製品用の複製を作りました: " + out)
    print("コピーしたファイル数: %d" % count)
    print("削除した autoload: " + (", ".join(autoloads) or "なし"))
    print("外したプラグイン: " + (", ".join(plugins) or "なし"))

    found = find_bad_refs(out)
    if found:
        print("NG: 複製に、問題のある参照が残っています:")
        for rel, number, line, reason in found:
            print("  %s:%d: [%s] %s" % (rel, number, reason, line))
        return 1
    print("OK: 未分類・除外したものへの参照・複製に無い参照はありません")

    if transport_values is not None:
        # 接続先と文字列リテラルを検査する。不合格なら呼び出し元が製品用の出力先を消す（値は出さない）
        if verify_transport(out) != 0:
            return EXIT_TRANSPORT_NG
        print("接続先を書き込みました（値は表示しません）")

    if embed_secret_env is not None:
        # 製品用の複製は、完成の直後に QA 専用の部品が無いことも確かめる（verify-transport と同じ位置。
        # make verify-product を通らずに汚れた複製が残らないように）。不合格なら呼び出し元が出力先を消す
        if verify_no_qa(out) != 0:
            return EXIT_QA_NG

    if secret is not None:
        # ガードを通した後に鍵を書く（ガードが失敗時に行を出力するので、鍵がそこに出ないように）
        stub_path = os.path.join(out, SECRET_STUB)
        try:
            with open(stub_path, encoding="utf-8", newline="") as f:
                text = f.read()
            new_text = embed_secret_text(text, secret)
        except (OSError, ValueError) as e:
            print("NG: 鍵を埋め込めません: " + str(e))
            return 1
        with open(stub_path, "w", encoding="utf-8", newline="") as f:
            f.write(new_text)
        with open(stub_path, encoding="utf-8", newline="") as f:
            if not stub_has_secret(f.read()):
                print("NG: 鍵を埋め込んだ後の確認に失敗しました")
                return 1
        print("鍵を埋め込みました（値は表示しません）")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="製品ビルド用のプロジェクトの複製を作る")
    parser.add_argument("--root", default=None, help="元のプロジェクト（既定: .）")
    parser.add_argument("--out", default=None, help="出力先（例: build/release-project）")
    parser.add_argument("--force", action="store_true", help="build/ 配下以外の出力先を消して作り直す")
    parser.add_argument(
        "--embed-secret-env",
        default=None,
        metavar="NAME",
        help="製品用: 署名の鍵を読む環境変数の名前（値ではない）。複製のスタブだけに鍵を埋め込む",
    )
    parser.add_argument(
        "--verify-embedded",
        default=None,
        metavar="DIR",
        help="書き出す前の確認: 複製のスタブに鍵が入っているか（他の引数と併用不可）",
    )
    for key, arg in TRANSPORT_ENV_ARGS:
        parser.add_argument(
            arg,
            default=None,
            metavar="NAME",
            help="製品用: [nexus] の %s を読む環境変数の名前（値ではない）。6 つすべて指定する" % key,
        )
    parser.add_argument(
        "--verify-transport",
        default=None,
        metavar="DIR",
        help="書き出す前の確認: 複製が https / wss だけか（他の動作の引数と併用不可。--literals-only だけ併用できる）",
    )
    parser.add_argument(
        "--verify-no-qa",
        default=None,
        metavar="DIR",
        help="書き出す前の確認: 複製に QA 専用の部品（qa/・Slack への投稿）が無いか（他の引数と併用不可）",
    )
    parser.add_argument(
        "--literals-only",
        action="store_true",
        help="--verify-transport の修飾子: 文字列リテラルだけを見る（接続先の [nexus] は見ない）",
    )
    args = parser.parse_args(argv)
    env_names = {key: getattr(args, arg[2:].replace("-", "_")) for key, arg in TRANSPORT_ENV_ARGS}
    given = [key for key, name in env_names.items() if name is not None]
    other_args = (
        args.root is not None
        or args.out is not None
        or args.force
        or args.embed_secret_env is not None
        or bool(given)
    )
    if args.verify_no_qa is not None:
        if other_args or args.verify_embedded is not None or args.verify_transport is not None or args.literals_only:
            parser.error("--verify-no-qa は他の引数と併用できません")
        return verify_no_qa(args.verify_no_qa)
    if args.literals_only and args.verify_transport is None:
        parser.error("--literals-only は --verify-transport と一緒にだけ使えます")
    if args.verify_transport is not None:
        if other_args or args.verify_embedded is not None:
            parser.error("--verify-transport は他の動作の引数と併用できません（--literals-only だけ併用できます）")
        return verify_transport(args.verify_transport, args.literals_only)
    if args.verify_embedded is not None:
        if other_args:
            parser.error("--verify-embedded は他の引数と併用できません")
        return verify_embedded(args.verify_embedded)
    if given and len(given) != len(TRANSPORT_ENV_ARGS):
        parser.error("接続先の環境変数の引数（--api-base-url-env など）は 6 つすべて指定してください")
    if args.embed_secret_env is not None and not given:
        parser.error("製品用（--embed-secret-env）には接続先の環境変数の引数（6 つ）も必要です")
    if given and args.embed_secret_env is None:
        parser.error("接続先の環境変数の引数は --embed-secret-env と一緒にだけ使えます")
    if args.out is None:
        parser.error("--out が必要です")
    if args.embed_secret_env is not None and args.embed_secret_env == "":
        parser.error("--embed-secret-env に環境変数の名前を指定してください")
    try:
        return prepare(args.root or ".", args.out, args.force, args.embed_secret_env, env_names if given else None)
    except UsageError as e:
        print("エラー: " + str(e), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
