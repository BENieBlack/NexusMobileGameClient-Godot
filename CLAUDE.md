# NexusMobileGameClient-Godot

モバイルゲームのクライアント（Godot 4 / GDScript）。バックエンド API は `NexusMobileGameServer-Laravel` が提供する。

このファイルは Claude Code と opencode の両方が毎回読む。ここには毎回守ることだけを書き、詳細は下の「参照資料」に置く。

## 進め方

- 応答・コメント・コミットメッセージ・ドキュメントは日本語。識別子は英語（[.claude/language.md](.claude/language.md)）
- コードには処理の流れと理由が分かるコメントを書く（[coding-standards.md](.claude/coding-standards.md) のコメントの節）
- コミットメッセージと PR に AI の共同作者表記（`Co-Authored-By` などの trailer、`Generated with ...` などの署名）を付けない
- 個人情報（個人名・個人や会社のメール・会社名・ホーム配下の絶対パス・トークン）をコミット・PR・文書・コードに入れない。コミット前に `bash scripts/check-private-info.sh`（追跡ファイル全体は `--all`。CI の「個人情報の検査」も同じ）。個人名・会社名はローカルの `.private-denylist`（git に入れない）にだけ書く。規則は Nexus の `docs/workflow/private-info.md`
- main へ直接コミットしない。作業ブランチ（`feature/` `fix/` `docs/` `refactor/` + 英語ケバブケース）を切って PR でマージする
- 設計は Nexus リポジトリ（`docs/requirements/` と `docs/design/`）と、サーバーの `docs/design/<機能>/` が正本。クライアントの設計は `docs/design/<機能>/client_design.md` に置き、仕様を複製しない
- マージ済みの設計と食い違う実装が要るときは、実装で吸収せず設計の修正を先に出す
- 仕上げに `make check-quiet`（依存方向 → lint → format → テスト）を通す。実装中は関係するテストだけ回す。全文のログは `.make-logs/` を必要な部分だけ読む
- リポジトリ直下にファイル・ディレクトリ（`README.md` などの md を含む）を足したら、同じ PR で `tools/prepare_release_project.py` の `INCLUDE` / `EXCLUDE` に分類する（詳細は下の「製品ビルド（書き出し）の手順」の節の「新しいトップレベルのディレクトリ・ファイル・アドオンを足したら…」の段落）。分類が無いと `make check-release` が落ちる（README の追加で main の CI が落ちた: このリポジトリの #34 → #36）。md だけの PR でも、出す直前に上の `make check-quiet` を 1 回通す
- 接続先は `ApiConfig`（`core/data/config/`）の 1 か所で、環境変数 → `project.godot` の `[nexus]` → 既定値の順に決まる: `NEXUS_API_BASE_URL` / `NEXUS_MASTER_BASE_URL`、Reverb は `NEXUS_REVERB_HOST` / `_PORT` / `_SCHEME` / `_APP_KEY`（`[nexus]` は `api_base_url` `master_base_url` `reverb_host` `reverb_port` `reverb_scheme` `reverb_app_key`）。`X-Platform` の値は `NEXUS_PLATFORM` → `[nexus]` の `platform` → OS の既定（iOS → Apple、Android → Google、それ以外 → Apple。許可値は `Apple` / `Google`）。言語は `ApiConfig.language()` の固定 `ja`（上書きなし。全 `request()` に `Accept-Language: ja` を付け、`mst_item` の名前の引きにも使う）。Reverb のアプリキーの既定値は `nexus-local-key`（ローカル開発用。製品・他環境では `NEXUS_REVERB_APP_KEY` か `[nexus]` で上書き）。`NEXUS_MASTER_BASE_URL`（`master_base_url`）は、サーバーが version 応答で基準 URL（`master.base_url`）を返さない・不正なときの前置（サーバーの有効な値が優先）。URL を直書きしない（[api.md](.claude/api.md)）。**製品（release ビルド）は https / wss のみ**（http / ws は debug ビルドだけ。実行時は `TransportPolicy`、製品の複製は `make verify-product` が見る）

## コマンド（初回は `make setup-tools`。Godot は PATH 上の `godot`、別の場所なら `GODOT_BIN=/path/to/godot make ...`）

| 用途 | コマンド |
| --- | --- |
| CI と同じ検査 | `make check`（結果だけ: `make check-quiet`） |
| 依存方向チェック | `make check-deps`（`tools/check_dependencies.py` とその単体テスト。既存の違反の棚上げは `tools/dependency_pending.txt` の許可リスト。縮みも失敗にするので、解消したら件数を減らす。詳細は architecture.md 9 節） |
| 初回の準備（GdUnit4 と lint 用の Python 環境） | `make setup-tools`（GdUnit4 は git に入れず、`tools/install_gdunit4.sh` が版と SHA を固定して `addons/gdUnit4/` に入れる） |
| テスト（GdUnit4、ヘッドレス） | `make test`（結果だけ: `make test-quiet`）。結果の XML は `reports/` |
| lint / 整形 | `make lint` / `make format-check` / `make format`（新構成のディレクトリだけ） |
| アイコン（自作の SVG）の生成・検査 | `make icons`（`assets/icons/` と `core/presentation/item_icon/item_icon_table.gd` を生成。手順は [docs/ASSETS.md](docs/ASSETS.md)）/ `make check-icons`（規格と生成との一致。`make check` に含む） |
| 検査用の複製（debug/・tests/・qa/・gdUnit4 と E2EDriver の autoload を除く。鍵なし。**書き出さない**） | `make release-project`（出力: `build/release-project`）。複製の起動検査は `make check-release`（起動の前に、文字列リテラルの http:// ws:// が許可リストの外に無いか、QA 専用の部品〔`qa/` など〕が混ざっていないか〔`--verify-no-qa`〕も見る。結果だけ: `make check-release-quiet`。`make check` に含む） |
| 製品の書き出し用の複製（署名の鍵・接続先入り） | `make release-product`（出力: `build/release-product`。環境変数 `NEXUS_RELEASE_CLIENT_SECRET` と、接続先の `NEXUS_RELEASE_API_BASE_URL` など 6 つが必須）→ `make verify-product`（書き出す前に必須。鍵・接続先・QA 専用の部品が無いことを見る）。`make check` には含めない（CI に鍵を渡さない） |
| QA の複製（エラーの Slack 通知入り。**製品には使わない**。設計 `docs/design/error-report-to-slack/client_design.md` 7-2） | `make release-qa`（出力: `build/release-qa`。環境変数 `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL`〔webhook。https・Slack のホストのみ。無い・不正は終了コード 11〕・`NEXUS_QA_CLIENT_SECRET`・接続先の `NEXUS_QA_API_BASE_URL` など 6 つが必須。値は出さない）。書き出しは人が行い、`make export-*` は QA の複製を終了コード 10 で拒否する。検査用（鍵・webhook なし）の複製を起動して確かめるのは `make check-qa`（`make check` に含む。鍵・webhook は要らない。`release-qa` だけが含めない） |
| 製品の書き出し（release テンプレート。要 verify-product） | `make export-android`（`build/export/nexus.apk`）/ `make export-ios`（`build/export/nexus.ipa`）。秘密は環境変数（下の「製品ビルド（書き出し）の手順」の 6〜7）。足りなければ Godot を呼ばずに失敗する |
| 一部だけ | `GODOT_BIN=godot` を付けて `godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --add res://tests/unit/xxx_test.gd --ignoreHeadlessMode` |

## 製品ビルド（書き出し）の手順

設計: [docs/design/client-secret-protection/client_design.md](docs/design/client-secret-protection/client_design.md)（鍵）、[docs/design/release-transport-security/client_design.md](docs/design/release-transport-security/client_design.md)（接続先の https / wss。鍵が pck に平文で入ることの許容は同 4 節）。

**製品を作る人は、鍵に加えて接続先の環境変数 `NEXUS_RELEASE_API_BASE_URL` `NEXUS_RELEASE_MASTER_BASE_URL` `NEXUS_RELEASE_REVERB_HOST` `NEXUS_RELEASE_REVERB_PORT` `NEXUS_RELEASE_REVERB_SCHEME` `NEXUS_RELEASE_REVERB_APP_KEY` の 6 つが必要**（どれか 1 つでも未設定・空・不正なら `make release-product` は失敗し、製品を残さない）。製品は https / wss のみで、接続先が http / ws・localhost の複製は作れない（終了コード 5・6）。値はコマンドラインに直書きせず、ログにも出さない。署名の鍵（sign_up の HMAC の鍵）は git に入れない。`contexts/auth/data/api/embedded_client_secret.gd`（git の版は常に空）を、製品用の複製の中だけで鍵入りに書き換える。

1. 環境変数 `NEXUS_RELEASE_CLIENT_SECRET` に製品用の鍵を入れる（開発・録画用の `NEXUS_CLIENT_SECRET` とは**別の名前**。開発の鍵で製品を作る事故を防ぐ）。鍵の値をコマンドラインに直書きしない。無い・使えない文字を含むと `make release-product` は失敗する（ツールの終了コードは 3。make 経由では 2。古い `build/release-product` も消える）。接続先の `NEXUS_RELEASE_*`（上の 6 つ。実行時の `NEXUS_API_BASE_URL` などとは別の名前）も同じ。複製の `project.godot` の `[nexus]` に書かれる
2. `make release-product` で `build/release-product` を作る（開発専用のものと E2EDriver の autoload を除いた複製。鍵は複製の中のスタブだけに入り、元のリポジトリは変えない）。ツールを直接呼ばず、必ず make を使う
3. **書き出す前に必ず** `make verify-product` を実行する（鍵入りの確認 `--verify-embedded`、続けて接続先が https / wss かの確認 `--verify-transport`、続けて QA 専用の部品（`qa/`・`QaErrorReporter`・Slack のホスト名など。設計 `docs/design/error-report-to-slack/client_design.md` 7-4）が複製に無いことの確認 `--verify-no-qa`（終了コード 10）。どれかが 0 以外なら書き出さない）。`make export-*` のツール（`tools/export_product.py`）も、QA の複製（`.qa-copy`）や QA の部品が入った複製は Godot を呼ぶ前に終了コード 10 で止める。`make release-product` の直後に verify、その直後に書き出す。間に別の複製の作成（`make release-project`・`make check-release` を含む）を挟まない。**鍵を更新したら必ず `make release-product` からやり直す**（verify は鍵が新しいかを判定できない）
4. **release のエクスポートテンプレートで書き出す（debug のテンプレートで書き出さない）**。debug で書き出すと、実行時の https / wss の強制が外れ、http や環境変数の上書きが通る（設計 2-4。複製の検査ではテンプレート種別は見えない。`DEVICE_CHECKS.md` S5 で確かめる）。書き出すのは `build/release-product` **だけ**。`build/release-project` は鍵なしの検査用で、書き出すと鍵なしの製品ができる（取り違えに注意。鍵なしの複製を書き出す誤りは、verify を飛ばさないことでしか防げない）。書き出しは `make export-android` / `make export-ios`（下の 6〜7）。`export_presets.cfg` はリポジトリ直下にあり（release 専用の 2 つ: `Android Release`・`iOS Release`）、`make release-product` が複製へコピーする。直下から書き出さない
5. 製品の起動確認は、`NEXUS_CLIENT_SECRET` と `NEXUS_RELEASE_CLIENT_SECRET` を外した環境で行う（開発者のシェルの `NEXUS_CLIENT_SECRET` が実行時のフォールバックで効いて、鍵なしの製品が正常に見えるため）
6. **前提（人が 1 回用意する。リポジトリには入らない）**: Godot 4.7.2 と**同じ版**の書き出しテンプレート（Godot のエディタの「エクスポートテンプレートの管理」で入れる。release 用が要る）。Android は JDK と Android SDK（`platform-tools`・`build-tools`）を入れ、Godot のエディタ設定（Android の SDK パス・Java SDK パス。環境変数ではなくエディタ設定）に指定する。iOS は Xcode と Apple Developer の署名の材料
7. `make export-android` または `make export-ios`（内部で `make verify-product` を先に通す。ツール: `tools/export_product.py`。`--export-release` だけを使う）。秘密は環境変数で渡し、1 つでも欠けると Godot を呼ぶ前に失敗する（終了コード 8。値は出さない）。書き出しの後、複製の中の `export_presets.cfg` は元の穴埋めに戻る
   - Android: `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`（keystore のファイル）・`GODOT_ANDROID_KEYSTORE_RELEASE_USER`（alias）・`GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`（Godot が preset の keystore が空のときに読む環境変数。Godot の公式ドキュメントの記述で、この環境では未確認）。keystore は人が作り、リポジトリの外に置く。debug keystore は使わない（`package/signed=true`）
   - iOS: `NEXUS_IOS_TEAM_ID`・`NEXUS_IOS_CODE_SIGN_IDENTITY`・`NEXUS_IOS_PROVISIONING_PROFILE_UUID`。preset の `@...@` の穴埋めを、複製の中のコピーにだけ埋める（Godot に環境変数で渡す仕組みが確認できなかったため、この方式にした）
   - 注意: 書き出しが SIGTERM・SIGKILL などで中断されたら、複製の `export_presets.cfg` に署名の値が残っているかもしれない（例外・Ctrl-C・通常の失敗では穴埋めへ戻る）。**`make release-product` からやり直す**。`python3 tools/export_product.py export ...` を直接呼ぶと `verify-embedded`・`verify-transport` を通らないので、検査用だけにして配布物にしない。Godot 自身の標準出力・標準エラーには、署名のエラーなどで Team ID が出うる。CI のログに出す運用にするなら注意する。書き出しにタイムアウトは付けていない（初回のインポートと書き出し・署名が長時間になりうるため。止めるのは人）
8. 書き出し物の確認: `build/export/` の出力物（`build/` は git 管理外。コミットしない）を実機に入れ、[DEVICE_CHECKS.md](docs/DEVICE_CHECKS.md) の「最初の 1 回」に従う。確認の中心は S5（release で書き出せている確認）と S1（鍵が読める）。書き出し前の確認は verify-product までで、書き出し物そのものを機械で検査する手段は無い（apk / ipa を展開して鍵を探す、は未整備）

preset の設定（根拠）: 縦向きは `project.godot` の `window/handheld/orientation=1`、アイコンは `config/icon`（`icon.svg`）が使われる。Android は arm64-v8a のみ・権限は INTERNET のみ・署名あり・APK 出力（`gradle_build` を使わないため、最小 SDK・ターゲット SDK はテンプレートの既定のまま）。iOS は bundle ID・バージョン以外は既定。Google Play の審査に出す AAB・ターゲット SDK の指定には gradle ビルド（`android/` のビルドテンプレート。`.gitignore` 済み）への切り替えが要り、人が決める。bundle ID / package 名 `com.example.nexus` は仮置き。debug 用の preset は**足さない**（debug の書き出しは https / wss の強制を外す。開発の debug 実機ビルドが要るときは、リポジトリ直下から同じ preset を `--export-debug` で書き出す。**未確認**）。


開発・録画（e2e）では、環境変数 `NEXUS_CLIENT_SECRET`（サーバーの `CLIENT_SECRET` と同じ値）を設定する。無いと sign_up は送られず、AUTH 段階で「鍵が設定されていません（環境変数 NEXUS_CLIENT_SECRET）」になる（sign_in は鍵なしでも動く）。`debug/verify_auth_login.gd` の実行前にも要る。鍵・環境変数の値をコマンドラインやログに出さない。鍵の読み順は 埋め込み値 → `NEXUS_CLIENT_SECRET` → なし（`ClientSecretSource`。`ApiConfig` には置かない）。`embedded_client_secret.gd` に手で値を書いてコミットしない（単体テストが落ちる）。

新しいトップレベルのディレクトリ・ファイル・アドオンを足したら、`tools/prepare_release_project.py` の `INCLUDE` / `EXCLUDE`（アドオンは `ADDONS_INCLUDE` / `ADDONS_EXCLUDE`）に分類する（`qa/` は QA 専用の通知の部品の置き場で `EXCLUDE`。製品に入れない）。忘れると `make check-release`（CI）が失敗する。製品コードが複製に無いもの（`INCLUDE` に無いディレクトリなど）を `res://` で参照している場合も同じく失敗する。

確認できたこと（Godot 4.7.2、ヘッドレス）: `make release-product` → `make verify-product` → 複製に対する `--export-release` で、`export_presets.cfg` の 2 つの preset が読まれ、preset 名が解決されること（存在しない名前では一覧が出る）。テンプレート・Android SDK・JDK が無いときに Godot が書き出しを拒否すること。環境変数が欠けたとき `make export-*` が Godot を呼ばず失敗すること。**未確認（人の作業が要る）**: 実際の書き出し成功（この環境にはテンプレート・JDK・Android SDK・keystore が無い）、書き出したアプリの起動、埋め込んだ鍵が読めること・環境変数が空になること、`GODOT_ANDROID_KEYSTORE_RELEASE_*` の効き方、iOS の署名・書き出し方式（App Store / 開発用など。preset の既定のまま）。確かめたのは上のほかに、複製のヘッドレス起動（`make check-release`、鍵入りの複製の起動）まで。

## 規約（実装前に読む）

| 内容 | 場所 |
| --- | --- |
| 構成・レイヤー（クリーンアーキテクチャ 3 層・コンテキストと共有モジュール master_data・依存ルール・命名・移行方針） | [.claude/architecture.md](.claude/architecture.md) |
| GDScript の規約 | [.claude/coding-standards.md](.claude/coding-standards.md) |
| コメントの規約（ファイル冒頭・関数・処理の見出し・why・テスト・設定ファイル） | [.claude/coding-standards.md](.claude/coding-standards.md) の「コメント」の節 |
| 画面に重ねる部品（ウィンドウ・ポップアップ・ダイアログ・結果表示など）の規約 | [.claude/coding-standards.md](.claude/coding-standards.md) の「画面に重ねる部品」の節 |
| サーバー API との通信仕様 | [.claude/api.md](.claude/api.md) |
| 画面ごとの設計（クライアント側） | `docs/design/<機能>/client_design.md`（例: [title-to-home](docs/design/title-to-home/client_design.md)） |
| 実装履歴 | [.claude/implementation-history.md](.claude/implementation-history.md) |
| マスターデータ・アセット | [docs/MASTER_DATA.md](docs/MASTER_DATA.md) / [docs/ASSETS.md](docs/ASSETS.md) |
| 実機の確認項目・結果の記録 | [docs/DEVICE_CHECKS.md](docs/DEVICE_CHECKS.md) |

`.opencode` は `.claude` へのシンボリックリンク。ドキュメントやスキルの追加・修正は `.claude/` 側だけで行う。
