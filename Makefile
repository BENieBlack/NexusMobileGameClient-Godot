# クライアントの開発コマンド集。使い方は `make help`。
#
# 検査の流れ（make check = CI と同じ。順に実行し、1 つでも失敗したらそこで止まる）:
#   check-deps（依存方向チェックと、その単体テスト）
#     → check-icons（アイコンの規格と、生成スクリプトの出力との一致）
#     → lint（gdlint）→ format-check（gdformat --check）→ test（GdUnit4）
#     → check-release（製品用の複製を作り、ヘッドレスで起動して確かめる）
# QA の複製（release-qa / check-qa。エラーの Slack 通知入り）は製品とは別ターゲット。check-qa（鍵・webhook なしの検査用の複製）は
# make check に含める（qa/ は製品に入らないので check-release では拾えず、autoload の読み込み崩れを CI で見るため）。
# release-qa は鍵・webhook・接続先の環境変数が要るので make check には含めない（CI に渡さない）。
# *-quiet 系（check-quiet / test-quiet / check-release-quiet）は同じ検査で、画面には結果だけを出す。全文は .make-logs/ に残る。
#
# 前提:
#   - 初回は `make setup-tools`（lint / format 用の Python 環境 .venv-tools を作り、GdUnit4 を固定した版で addons/ に入れる。
#     GdUnit4 は git に入れていない。make test / import も、無ければ自動で入れる）
#   - Godot は PATH 上の godot。別の場所なら `GODOT_BIN=/path/to/godot make ...`
#   - lint / format-check / format は .venv-tools が無いと失敗する（setup-tools を先に）

.PHONY: help setup-tools setup-gdunit4 check-deps lint format-check format import test test-quiet check check-quiet clean-reports release-project release-product verify-product export-android export-ios check-release check-release-quiet icons check-icons release-qa check-qa

# Godot 本体。環境変数 GODOT_BIN で上書きできる（GdUnit4 の runtest.sh と同じ変数名）。
# 未指定なら PATH 上の godot を使う。
GODOT_BIN ?= godot
export GODOT_BIN

SHELL := /bin/bash
VENV := .venv-tools
PYTHON ?= python3
# lint / format の対象は、下のコードのディレクトリだけ。
# $(wildcard ...) は実在するものだけに展開されるので、まだ無いディレクトリ（debug/ など）があっても
# 引数に紛れ込まない。新構成のディレクトリを足したら、ここと tools/check_dependencies.py の
# CHECK_DIRS の両方に足す
SRC_DIRS := $(wildcard app core master_data contexts tests debug qa)

# *-quiet はエージェント向け。全文は QUIET_LOG_DIR に書き、画面には結果だけを出す
QUIET_LOG_DIR := .make-logs

# 成功なら1行、失敗ならログの末尾を出す（check-quiet が段ごとに使う）
# $(1)=ログ名 $(2)=コマンド $(3)=失敗時に出す末尾の行数（省略時80）
# 流れ: コマンドの全出力を .make-logs/<ログ名>.log に書く → 成功なら "OK <ログ名>" だけ表示
#       → 失敗ならログの末尾と全文の場所を表示し、exit 1 で make を止める（後続の段は実行しない）
define run_quiet
	@mkdir -p $(QUIET_LOG_DIR)
	@if $(2) > $(QUIET_LOG_DIR)/$(1).log 2>&1; then echo "OK $(1)"; \
	else tail -n $(or $(3),80) $(QUIET_LOG_DIR)/$(1).log; echo "NG $(1)（全文: $(QUIET_LOG_DIR)/$(1).log）"; exit 1; fi
endef

# GdUnit4 をヘッドレスで実行するコマンド（test と test-quiet が共有する）。
# 結果は reports/report_1/results.xml（JUnit 形式）。--add res://tests で tests/ 以下の全テストを集める
# -rd reports: レポートの出力先 / -c: 色付き出力（test-quiet は後で色を外す）
# --ignoreHeadlessMode: ヘッドレスでもシーンランナー系のテストを許す
# --remote-debug: スクリプトの構文エラーで対話デバッガに入って止まるのを防ぐ（runtest.sh と同じ）
GDUNIT_RUN = $(GODOT_BIN) --headless --path . -s -d --remote-debug tcp://127.0.0.1:0 \
	res://addons/gdUnit4/bin/GdUnitCmdTool.gd --add res://tests -rd reports --ignoreHeadlessMode -c

# 各ターゲットの `## 説明` を拾って一覧にする（make help）
help: ## ヘルプを表示
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# GdUnit4 を addons/gdUnit4 に入れる（版と SHA を固定。git には入れていない）。
# 導入済みで版が同じなら何もしない。版の上げ方は tools/install_gdunit4.sh の冒頭を参照
setup-gdunit4: ## GdUnit4（テスト基盤）を固定した版で addons/gdUnit4 に入れる
	bash tools/install_gdunit4.sh

# 依存: Python 3 のみ。.venv-tools が既にあれば再利用し、パッケージを入れ直す（版は requirements.txt で固定）
setup-tools: setup-gdunit4 ## lint / format 用の venv（.venv-tools）と gdtoolkit、GdUnit4 を入れる
	$(PYTHON) -m venv $(VENV)
	$(VENV)/bin/pip install -q -r tools/requirements.txt

# 順序が大事: 先に単体テストで検査ツール自身が正しいことを確かめ、その上で実リポジトリを検査する
# （ツールが壊れていると「違反なし」が信用できないため）。どちらかが失敗したら make は止まる。
# ルールの一覧は tools/check_dependencies.py の冒頭を参照
check-deps: ## 依存方向チェック（単体テスト → 実リポジトリの検査）
	$(PYTHON) -m unittest discover -s tools/tests
	$(PYTHON) tools/check_dependencies.py

# アイコン（自作の SVG）と読み込み表 item_icon_table.gd を生成する。標準ライブラリだけの Python なので
# setup-tools は不要。出力は決定的（何度実行しても同じ）。mst_item に行が増えたら tools/icons/generate_icons.py の
# 表に 1 行足してから実行する（手順は docs/ASSETS.md）
icons: ## アイコン（assets/icons/）と core/presentation/item_icon/item_icon_table.gd を生成する
	$(PYTHON) tools/icons/generate_icons.py

# 生成と同じ内容か（手編集・再生成し忘れ・表に無い SVG・SVG の無い表の行）と、各 SVG の規格
# （viewBox・サイズ・禁止要素・線の太さ・余白）を検査する。ファイルは書き換えない。軽いので make check に含む。
# 検査ツール自身の単体テスト（tools/tests/test_check_icons.py）は check-deps が先に回す
check-icons: ## アイコンの規格と、生成スクリプトの出力との一致を検査する（書き換えない）
	$(PYTHON) tools/icons/check_icons.py

# 前提: setup-tools 済み。設定は .gdlintrc。違反があると終了コード 1
lint: ## gdlint（新構成のディレクトリ）
	$(VENV)/bin/gdlint $(SRC_DIRS)

# 前提: setup-tools 済み。整形が必要なファイルがあると失敗する（CI 用。直すには make format）
format-check: ## gdformat --check（書き換えない）
	$(VENV)/bin/gdformat --check $(SRC_DIRS)

# 前提: setup-tools 済み。ファイルを書き換える。コミット前に実行する
format: ## gdformat で整形する
	$(VENV)/bin/gdformat $(SRC_DIRS)

# 初回やアドオン追加の後は、先に import が要る（class_name のキャッシュを作る）。
# キャッシュが無いと、テストが class_name を解決できず失敗することがある
import: setup-gdunit4 ## Godot のインポートを実行（ヘッドレス。GdUnit4 が無ければ先に入れる）
	$(GODOT_BIN) --headless --path . --import

# GdUnit4 は reports/report_N を増やしていくので、実行のたびに消して作り直す（古い結果と混ざらないように）。
# 内部用で、test / test-quiet から依存として呼ばれる
clean-reports:
	rm -rf reports

# 依存の順序: import → clean-reports → テスト本体。失敗するテストがあれば Godot の終了コードで make が失敗する
test: import clean-reports ## GdUnit4 の全テスト（ヘッドレス）
	$(GDUNIT_RUN)

# 失敗したときは、ログの末尾（失敗したテストと集計）を出す。ANSI の色は外す。
# 流れ:
#   1. import（結果は無視。|| true）。失敗してもテスト本体の結果で判定するため
#   2. GdUnit4 を実行し、生ログを test.raw に残す。終了コードは status に取っておく
#   3. 生ログから ANSI のエスケープ（色）を除いて test.log にする（grep・tail で読みやすくするため）
#   4. status が 0 で、かつ "Overall Summary"（GdUnit4 の最終集計行）がログにあれば成功。
#      集計行まで確認するのは、起動に失敗して何も実行されなかったときを成功と取り違えないため
#   5. それ以外はログの末尾を出して exit 1（シェル変数の $ を 2 つ重ねるのは、make に展開させないため）
test-quiet: setup-gdunit4 clean-reports ## GdUnit4 の全テスト。結果だけ表示（エージェント向け）
	@mkdir -p $(QUIET_LOG_DIR)
	@$(GODOT_BIN) --headless --path . --import > $(QUIET_LOG_DIR)/import.log 2>&1 || true
	@$(GDUNIT_RUN) > $(QUIET_LOG_DIR)/test.raw 2>&1; status=$$?; \
	sed $$'s/\x1b\\[[0-9;]*[A-Za-z]//g' $(QUIET_LOG_DIR)/test.raw > $(QUIET_LOG_DIR)/test.log; \
	if [ $$status -eq 0 ] && grep -q 'Overall Summary' $(QUIET_LOG_DIR)/test.log; then \
		grep -E 'Overall Summary' $(QUIET_LOG_DIR)/test.log; echo "全文: $(QUIET_LOG_DIR)/test.log"; \
	else tail -n 80 $(QUIET_LOG_DIR)/test.log; echo "NG test（終了コード $${status}。全文: $(QUIET_LOG_DIR)/test.log）"; exit 1; fi

# 製品ビルド用のプロジェクトの複製。debug/・tests/・gdUnit4・開発用ファイルを除き、複製の project.godot から
# E2EDriver の autoload と gdUnit4 のプラグインを外す。元の project.godot は変えない。
# 出力先は RELEASE_DIR（build/ 配下。tools/prepare_release_project.py が build/ 以外の出力先を拒否する）。
# 書き出しはこの複製を Godot で開いて行う（CLAUDE.md の「製品ビルド（書き出し）の手順」）
RELEASE_DIR := build/release-project
RELEASE_LOG := $(QUIET_LOG_DIR)/release-run.log

release-project: ## 製品ビルド用の複製（build/release-project）を作る
	$(PYTHON) tools/prepare_release_project.py --root . --out $(RELEASE_DIR)

# 製品の書き出し用の複製（署名の鍵入り。client_design.md 6 節）。書き出すのはこの複製だけ（build/release-project は検査用で書き出さない）。
# 鍵は環境変数 NEXUS_RELEASE_CLIENT_SECRET（開発・録画用の NEXUS_CLIENT_SECRET とは別の名前）。無ければ失敗する。
# 鍵の値はコマンドラインに出さない（ツールには環境変数の「名前」だけを渡す）。
# 先頭で固定パスの出力先を消す: ツールが引数エラー（終了コード 2）などで出力先を消す前に止まっても、古い複製が残らない。
# 接続先も環境変数から複製の project.godot の [nexus] に書く（release-transport-security 設計 2-2）:
#   NEXUS_RELEASE_API_BASE_URL / _MASTER_BASE_URL / _REVERB_HOST / _REVERB_PORT / _REVERB_SCHEME / _REVERB_APP_KEY（6 つすべて必須）。
#   未設定・空・不正ならツールの終了コード 5（make 経由では 2）。URL・host・app_key の値は出さない（名前だけを渡す）。
#   ツールは複製を作った後に接続先と文字列リテラルを検査し、不合格なら複製を消す（終了コード 6）。
# 手順: make release-product → make verify-product → すぐ書き出す（間に別の複製の作成を挟まない）。
RELEASE_PRODUCT_DIR := build/release-product

release-product: ## 製品の書き出し用の複製（build/release-product）を、NEXUS_RELEASE_* の環境変数（鍵と接続先）で作る
	rm -rf build/release-product
	$(PYTHON) tools/prepare_release_project.py --root . --out $(RELEASE_PRODUCT_DIR) \
		--embed-secret-env NEXUS_RELEASE_CLIENT_SECRET \
		--api-base-url-env NEXUS_RELEASE_API_BASE_URL \
		--master-base-url-env NEXUS_RELEASE_MASTER_BASE_URL \
		--reverb-host-env NEXUS_RELEASE_REVERB_HOST \
		--reverb-port-env NEXUS_RELEASE_REVERB_PORT \
		--reverb-scheme-env NEXUS_RELEASE_REVERB_SCHEME \
		--reverb-app-key-env NEXUS_RELEASE_REVERB_APP_KEY

# 書き出す前に必ず実行する。鍵 → 接続先 → QA の部品の順に確かめる（どれかが 0 以外なら止まる。環境変数は要らない）:
#   --verify-embedded: 複製のスタブに鍵が入っているか（4 で不合格）
#   --verify-transport: [nexus] の接続先が https / wss か・文字列リテラルに http:// ws:// が無いか（6 で不合格）
#   --verify-no-qa: 複製に QA 専用の通知の部品（qa/・autoload・Slack のホスト名など）が無いか（10 で不合格。
#                   error-report-to-slack の設計 7-4。QA の複製を取り違えて書き出さないため）
verify-product: ## 書き出す前の確認: build/release-product に鍵と https / wss の接続先が入っているか
	$(PYTHON) tools/prepare_release_project.py --verify-embedded $(RELEASE_PRODUCT_DIR)
	$(PYTHON) tools/prepare_release_project.py --verify-transport $(RELEASE_PRODUCT_DIR)
	$(PYTHON) tools/prepare_release_project.py --verify-no-qa $(RELEASE_PRODUCT_DIR)
	$(PYTHON) tools/export_product.py verify-presets $(RELEASE_PRODUCT_DIR)

# 製品の複製（build/release-product）を release テンプレートで書き出す（出力: build/export/）。先に verify-product を通す。
# 秘密は環境変数で渡し、足りなければ Godot を呼ばずに失敗する（値は出さない。tools/export_product.py）:
#   Android: GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD（Godot が読む）。SDK・JDK はエディタ設定
#   iOS: NEXUS_IOS_TEAM_ID / NEXUS_IOS_CODE_SIGN_IDENTITY / NEXUS_IOS_PROVISIONING_PROFILE_UUID（複製の中のコピーにだけ埋める）
export-android: verify-product ## 製品の複製を Android（release）で書き出す（build/export/nexus.apk）
	$(PYTHON) tools/export_product.py export android --project $(RELEASE_PRODUCT_DIR) --godot $(GODOT_BIN)

export-ios: verify-product ## 製品の複製を iOS（release）で書き出す（build/export/nexus.ipa）
	$(PYTHON) tools/export_product.py export ios --project $(RELEASE_PRODUCT_DIR) --godot $(GODOT_BIN)

# 製品用の複製をヘッドレスで起動し、次を確かめる（どれかが崩れたら失敗）:
#   (a) 初回のインポートが成功する
#   (b) `--e2e-case=probe` を付けて起動し、終了コード 0 で、出力に ERROR（SCRIPT ERROR・autoload のロード失敗を含む）が無い。
#       これは「debug/ を除いたのに autoload の行が残る」誤りの検出
#   (c) 出力に `E2E: ドライバー有効` が無い。複製にはドライバーが無いので、--e2e の引数があっても何も起きない
#   (d) 起動の前に、文字列リテラルに許可リストの外の http:// ws:// が無い（--verify-transport --literals-only。
#       鍵なしの複製には製品の接続先が無いので、[nexus] は見ない）
#   (e) 起動の前に、複製に QA 専用の部品（qa/・QaErrorReporter の autoload・Slack のホスト名など）が無い（--verify-no-qa。
#       検査用の複製は鍵なしだが、QA の部品が混ざる誤りは同じ。CI で常時走る）
# --quit-after 60: 60 フレームで終了する。ログは $(RELEASE_LOG)
check-release: release-project ## 製品用の複製をヘッドレスで起動して確かめる
	$(PYTHON) tools/prepare_release_project.py --verify-transport $(RELEASE_DIR) --literals-only
	$(PYTHON) tools/prepare_release_project.py --verify-no-qa $(RELEASE_DIR)
	@mkdir -p $(QUIET_LOG_DIR)
	$(GODOT_BIN) --headless --path $(RELEASE_DIR) --import
	@$(GODOT_BIN) --headless --path $(RELEASE_DIR) --quit-after 60 -- --e2e-case=probe > $(RELEASE_LOG) 2>&1; status=$$?; \
	cat $(RELEASE_LOG); \
	if [ $$status -ne 0 ]; then echo "NG check-release: 終了コード $$status"; exit 1; fi; \
	if grep -q 'ERROR' $(RELEASE_LOG); then echo "NG check-release: 出力に ERROR があります"; exit 1; fi; \
	if grep -q 'E2E: ドライバー有効' $(RELEASE_LOG); then echo "NG check-release: 製品用の複製で E2EDriver が動きました"; exit 1; fi; \
	echo "OK check-release: 複製は起動し、E2EDriver は動きません"

check-release-quiet: ## check-release。結果だけ表示（エージェント向け）
	$(call run_quiet,check-release,$(MAKE) --no-print-directory check-release)

# QA の複製（エラーの Slack 通知入り。設計 docs/design/error-report-to-slack/client_design.md 7-2）。製品の複製とは別ターゲットで、
# 製品のツール（prepare_release_project.py・export_product.py）は QA の複製を拒否する（.qa-copy。make export-* に渡しても止まる）。
# 環境変数（値はコマンドラインに出さない。ツールは名前だけを表示する）:
#   NEXUS_QA_EMBED_REPORT_WEBHOOK_URL（Slack の webhook。https・許可ホストのみ。無い・不正なら終了コード 11）、
#   NEXUS_QA_CLIENT_SECRET、接続先 NEXUS_QA_API_BASE_URL / _MASTER_BASE_URL / _REVERB_HOST / _REVERB_PORT / _REVERB_SCHEME / _REVERB_APP_KEY
#   （製品の NEXUS_RELEASE_* とは別の名前。接続先は製品と同じく https / wss のみ）。
# 書き出しは人が複製を使って行う（この make は書き出さない。make export-* は QA の複製を受け付けない）。
# 先頭で固定パスの出力先を消す: ツールが引数エラーなどで止まっても、古い複製が残らない。
RELEASE_QA_DIR := build/release-qa
QA_CHECK_DIR := build/qa-project
QA_CHECK_LOG := $(QUIET_LOG_DIR)/qa-run.log

release-qa: ## QA の複製（build/release-qa。Slack 通知入り）を、NEXUS_QA_* の環境変数で作る。製品には使わない
	rm -rf $(RELEASE_QA_DIR)
	$(PYTHON) tools/prepare_qa_project.py --root . --out $(RELEASE_QA_DIR)

# 鍵・接続先・webhook なしの検査用の複製（build/qa-project）をヘッドレスで起動し、qa/ の autoload が ERROR なしで読み込めることを確かめる。
# ヘッドレスでは QaErrorReporter は何もしない（ReportGate の headless 入力）ので、ダイアログの動作は確かめない
# （動作は単体テスト・動画・実機で確かめる）。環境変数は要らない。make check には含めない
check-qa: ## QA の検査用の複製（鍵・webhook なし）をヘッドレスで起動して確かめる
	rm -rf $(QA_CHECK_DIR)
	$(PYTHON) tools/prepare_qa_project.py --root . --out $(QA_CHECK_DIR) --check-only
	@mkdir -p $(QUIET_LOG_DIR)
	$(GODOT_BIN) --headless --path $(QA_CHECK_DIR) --import
	@$(GODOT_BIN) --headless --path $(QA_CHECK_DIR) --quit-after 60 > $(QA_CHECK_LOG) 2>&1; status=$$?; \
	cat $(QA_CHECK_LOG); \
	if [ $$status -ne 0 ]; then echo "NG check-qa: 終了コード $$status"; exit 1; fi; \
	if grep -q 'ERROR' $(QA_CHECK_LOG); then echo "NG check-qa: 出力に ERROR があります"; exit 1; fi; \
	echo "OK check-qa: QA の検査用の複製は ERROR なしで起動します"

# CI と同じ検査をローカルで回す。依存の並び順がそのまま実行順（make は左から順に実行し、失敗で止まる）
check: check-deps check-icons lint format-check test check-release check-qa ## CI と同じ検査（依存方向 → アイコン → lint → format → テスト → 製品用の複製の起動 → QA の検査用の複製の起動）

# 実行順は check と同じ。各段のログは .make-logs/<段>.log。どの段で落ちたかは "NG <段>" で分かる
check-quiet: ## check と同じ検査。結果だけを表示（エージェント向け）
	$(call run_quiet,check-deps-test,$(PYTHON) -m unittest discover -s tools/tests)
	$(call run_quiet,check-deps,$(PYTHON) tools/check_dependencies.py)
	$(call run_quiet,check-icons,$(PYTHON) tools/icons/check_icons.py)
	$(call run_quiet,lint,$(VENV)/bin/gdlint $(SRC_DIRS))
	$(call run_quiet,format-check,$(VENV)/bin/gdformat --check $(SRC_DIRS))
	@$(MAKE) --no-print-directory test-quiet
	@$(MAKE) --no-print-directory check-release-quiet
	$(call run_quiet,check-qa,$(MAKE) --no-print-directory check-qa)
