# クライアントの多言語対応（client-localization）クライアント設計

- 要件（正。ここには複製せず記号で指す）: `Nexus/docs/requirements/client-localization.md`（F = 機能要件、Q = 確認事項）
- 全体設計（入力。マージ済み）: `Nexus/docs/design/client-localization/overview.md`（サーバー側の変更は無し、と判断済み。S2・S3 は省略）
- ADR（入力。方針・翻訳ファイル形式・初期対応言語・言語切り替え・サーバー `message` の補助表示は決定済み）: `Nexus/docs/adr/0011-client-localization-godot-translation.md`
- 規約: `.claude/architecture.md`（3 層・依存ルール・命名・9 節の依存検査）、`.claude/coding-standards.md`、`.claude/api.md`

> 状態: 設計（S4）。実コード（`contexts/`・`core/`・`master_data/`・`app/`・`project.godot`）を読んで、推測ではなく確認できたことだけを書いた。確認できない・決まっていない点は 8 節「未解決点」に書く。**Godot エディタ／ `godot` バイナリがこの作業環境に無く、実行して確かめることができない**ため、CSV 翻訳の取り込み結果・`.tscn` ラベルの自動翻訳・`RefCounted` からの `tr()` 呼び出し（ADR 0011 (a) ですでに「要確認」とされている 3 点）は、実装の最初の PR（6 節 PR1）で最小の試作により確認することを前提に設計している。数値（配置・余白・アイコンの位置）は人の静止画確認待ちの仮置き（他の設計 md と同じ流儀）。

## 0. 現状の確認結果（コードを読んで確かめたこと）

| # | 確認したこと | 場所 |
| --- | --- | --- |
| a | `project.godot` に `[internationalization]` セクションは無い。`[autoload]` は `EventBus`→`AppContext`→`SceneRouter`→`Toast`→`QaErrorReporter`→`E2EDriver` の順（`EventBus`・`AppContext` はメインシーン〔タイトル〕より前に `_ready` が走る） | `project.godot` |
| b | 設定画面・`settings` という名前のコンテキスト・画面はまだ無い（`contexts/` は auth・agreement・login・information・mailbox・notification・player のみ） | `find contexts -maxdepth 1` |
| c | `ApiConfig.language()` は `LANGUAGE_JA`（`"ja"` 固定）を返すだけ。環境変数・設定では上書きしない。コメントに「切り替え（OS のロケール・設定画面）は別機能で、そのときこの関数の中身だけ差し替える」とある | `core/data/config/api_config.gd` |
| d | `Accept-Language` ヘッダーは `ApiHeaders.build()`（`core/data/http/api_headers.gd`）の 1 か所だけが付ける（`ApiClient._send` から呼ぶ）。`request()` を通る全リクエスト（refresh・version を含む）に付き、`download()` と `ReverbClient` の `/broadcasting/auth` には付かない | `.claude/api.md`、`core/data/http/api_headers.gd` |
| e | **重要な発見**: `master_data/data/repositories/local_mst_item_repository.gd` は `_language` を `_init(database, language)` の**構築時の引数**としてメンバーに保持するだけで、以後は固定（セッターが無い）。構築は `app/modules/master_data_module.gd` の `build()` が起動時に 1 回だけ `LocalMstItemRepository.new(database, ApiConfig.language())` で行う。**全体設計 2 節の「渡す言語の値は `ApiConfig.language()` 経由なので、表示言語の切り替えに自動で追従する」は、現状のコードのままでは成り立たない**（起動後に設定画面でロケールを変えても、アイテム名の l10n の引き先は起動時の値のまま）。この設計では、構築時の引数を無くし `get_by_id()` の呼び出しのたびに `ApiConfig.language()` を読む形に直して、全体設計の記述を実際に成り立たせる（2-5 節・5 節） | `master_data/data/repositories/local_mst_item_repository.gd`、`app/modules/master_data_module.gd` |
| f | `app/app_context.gd` の組み立て順は「保存の窓口 → `CoreModule`（時計・月） → `ApiClient` 生成 → `MasterDataModule` → `AuthModule` → `PlayerModule` → `InformationModule` → `LoginModule` → `MailboxModule` → `NotificationModule` → `AgreementModule`」。`_ready` は他のオートロードを呼ばない（`EventBus` の購読登録のみ）という既存規則がある | `app/app_context.gd` 47〜48 行目・285〜333 行目 |
| g | `core/domain/clock.gd`（契約）/ `core/data/clock/system_clock.gd`（実装）が「エンジンの値を使う契約は core/domain に置き、実装（エンジン呼び出し）は core/data に置く」という前例になっている。同じ形を言語にも使える | `core/domain/clock.gd`、`core/data/clock/system_clock.gd` |
| h | `ApiConfig`（`core/data/config/`）は `OS.get_environment` / `OS.get_name()` を**直接**呼んでいる（データ層はエンジン呼び出しを直接してよい。依存チェック D2 は domain 層だけを見る）。ロケールの既定値解決も同様に `core/data` 側で `TranslationServer` を直接呼んでよい | `core/data/config/api_config.gd`（`platform()` など） |
| i | 画面文言は `*_text.gd`（`RefCounted`）に `const`（`SCREAMING_SNAKE_CASE`）で集約されている（例: `mailbox_text.gd` の `BACK`・`TITLE` など）。**`tr()` はコンパイル時定数ではないので、`const X := "..."` のままでは `tr()` に置き換えられない**。移行は `const` を `static func` に変える機械的な書き換えを伴う（例: `const BACK := "戻る"` → `static func back() -> String: return tr("mailbox.common.back")`。呼び出し側も `MailboxText.BACK` → `MailboxText.back()` に変える） | `contexts/mailbox/presentation/mailbox/mailbox_text.gd` ほか全 `*_text.gd` |
| j | `contexts/auth/presentation/title/title_presenter.gd` は `*_text.gd` を持たず、ステータス表示・トーストの文字列をメソッド内に直書きしている（18 行）。他画面と形を揃えるため、移行の際に `title_text.gd` を新設する | `contexts/auth/presentation/title/title_presenter.gd` 83〜267 行目 |
| k | `master_data/domain/use_cases/check_master_data_use_case.gd` の日本語 7 行は、`CheckMasterDataResult` ではなく**`push_warning` のログ本文としてのみ**使われている（`_on_update_failed(message)` → `push_warning("マスターデータ更新失敗: " + message)`。画面には `title_presenter.gd` 側が別に持つ固定文を出す）。ログは翻訳対象外（`.claude/coding-standards.md`）なので、**この 7 行は `tr()` 移行の対象外**（日本語ハードコード検知の許可リストにも「恒久」として入れる） | `master_data/domain/use_cases/check_master_data_use_case.gd` 48〜142 行目、`contexts/auth/presentation/title/title_presenter.gd` 159〜184 行目 |
| l | `contexts/notification/data/realtime/reverb_client.gd` の日本語の文字列リテラルは全 34 行。うち **32 行は `print` / `push_error` / `push_warning` の引数（接続状況のログ）で画面には出ず、対象外**（恒久の許可リスト行にする）。だが残り **2 行（364 行目・394 行目）は画面に出る文言**: `ReverbProtocol.notification_fields(ReverbProtocol.decode_data(msg), "通知")` / `"ギルド通知"` の `default_title` 引数で、サーバーの push に `title` が無いときの既定表示名として使われる（`reverb_protocol.gd` の `notification_fields()` の実装で確認）。この `fields["title"]` は `notification_arrived` / `guild_notification_arrived` シグナルで emit され、`EventBusBridge`（`app/event_bus_bridge.gd`）が `EventBus.toast_requested(title, body, type)` に中継し、`Toast`（`core/presentation/toast.gd`）がそのまま画面に表示する。**この 2 行は `tr()` 移行の対象に含める**（他の画面表示文言と同じ扱い。6 節 PR5） | `grep` と `python3` で全行確認（0 節末尾の調査結果）、`contexts/notification/data/realtime/reverb_protocol.gd` の `notification_fields()`、`app/event_bus_bridge.gd`、`core/presentation/toast.gd` |
| m | `AppError.Kind.LOCAL` の `message` で**画面に出る**日本語は、`*_text.gd` 以外にも data 層の `const`（例: `auth_api_repository.gd` の `MISSING_SECRET_MESSAGE`、`information_body_http_repository.gd` / `agreement_document_http_repository.gd` の `INVALID_URL_MESSAGE`）や presentation 層の `const`（`terms_viewer_presenter.gd` の `CONTENT_UNREADABLE_MESSAGE`）にも散らばっている。置き場は変えず、その場で `const` → `static func`（`tr()` 呼び出し）に変える（i と同じ機械的な書き換え） | `contexts/auth/data/repositories/auth_api_repository.gd` 30 行目ほか |
| n | GdUnit4 のテストは `before_test()`（スイート共通の準備。例 `home_presenter_suite.gd`）か、各テストファイル内の準備関数でフィクスチャを作る。プロジェクト全体で共通する「テスト前フック」の仕組みは無い（各スイートが個別に持つ） | `tests/unit/contexts/player/presentation/home_presenter_suite.gd` 35 行目 |
| o | `tools/prepare_release_project.py` の `INCLUDE` は `contexts` ディレクトリそのものを丸ごと含めている。新設する `contexts/settings/` は既存の `contexts` 配下なので、**INCLUDE/EXCLUDE の追加分類は不要**（新しいトップレベルのディレクトリを作るときだけ要る） | `tools/prepare_release_project.py` 76〜82 行目 |
| p | `docs/ASSETS.md` に翻訳ファイル用のディレクトリは無い（`assets/` 配下は `video/`・`icons/`・`fonts/`・`ui/` のみ）。新設する `assets/i18n/` は `assets/` の配下なので、同じ理由で INCLUDE の追加分類は不要 | `docs/ASSETS.md`、`ls assets` |

## 1. 画面・シーン構成と遷移

### 1-1. 新設: 設定画面（`contexts/settings/presentation/settings/settings.tscn`）

| 項目 | 内容 |
| --- | --- |
| 入口 | **ホーム画面に新しい導線ボタン（歯車アイコン）を追加**（既定案。1-3 節）。`SceneRouter.goto_settings()` を呼ぶ |
| 戻り先 | 「戻る」ボタンで `SceneRouter.goto_home()`。Android の戻る操作も同じ（他画面と同じ流儀。実機未確認は他画面と同様） |
| 画面の内容 | ① タイトル「設定」 ② 言語の節: ラベル＋選択肢 2 つ（「日本語」「Japanese の native 表記」「English」）。現在選択中の方をハイライト（押せないボタンまたは選択済みの見た目） ③ 戻るボタン |
| 通信 | 無し（ローカルの設定のみ。サーバー API を呼ばない） |
| 状態 | 読み込み中・エラー・空は無い（ローカル処理のみで失敗がほぼ無いため。保存に失敗しても画面は継続し、メモリ上の選択は反映する。`LocalAuthTokenRepository` の「保存に失敗してもメモリには保持する」と同じ考え方） |
| 言語選択时の挙動 | 押すと `ChangeLocaleUseCase.handle(locale)` を呼び、保存＋`TranslationServer.set_locale()` の適用まで終わらせたあと、**`get_tree().reload_current_scene()`** で設定画面自体を作り直す（ADR 0011 (c) の「画面を作り直して反映」。現在の画面がそのまま対象になるので、設定画面のラベルが新しい言語で出ることをその場で確認できる。戻ってホームへ移動すれば、ホームも作り直しなので新しい言語で出る）。**`reload_current_scene()` が実際に `tr()` を再評価して見た目を更新するかは未確認**（8 節） |
| 言語名のラベル自体 | 「日本語」「English」という選択肢のラベル自体は `tr()` で翻訳**しない**（固定の native 表記。どの言語の UI からでも自分の言語を見つけられるようにするため。一般的なアプリの言語設定画面の慣習に合わせた仮置き） |

```
Settings (Control, settings_presenter.gd)
├─ BgVideo / BackgroundMoon            … 他画面と同じ背景（home・title と共通部品）
└─ Margin (MarginContainer)             … 安全領域＋基本余白（他画面と同じ値を踏襲）
   └─ Root (VBoxContainer)
      ├─ Header (PanelContainer)
      │  └─ HeaderRow (HBoxContainer) ├─ BackButton「戻る」 └─ TitleLabel「設定」
      └─ LanguageSection (PanelContainer)
         └─ VBoxContainer ├─ LanguageLabel「言語」
                          └─ LanguageRow (HBoxContainer) ├─ JapaneseButton「日本語」
                                                          └─ EnglishButton「English」
```

配置・余白・色は、他画面（mailbox・notification・information）と同じ暗い紺のパネル（`Color(0.07, 0.11, 0.2, 0.92)`・角丸 28・縁 `Color(0.45, 0.6, 0.85, 0.7)`）に揃える案を既定にする（仮置き。人の静止画確認待ち）。

### 1-2. ホーム画面への導線の追加

`contexts/player/presentation/home/home_presenter.gd` の導線ボタンは現状、右の列（ログインボーナス・メール）と左の列（お知らせ・通知）の 2×2（0 節 f の対になる記述は `.claude/architecture.md` のホーム presenter の冒頭コメント）。設定ボタンをこの 2 列に加えると左右非対称になるため、**TopBar（レベル表示の並び）の右端に歯車の小さいアイコンボタンを追加する案を既定**とする（仮置き。人の静止画確認待ち。8 節の未解決点にも挙げる）。

- `home.tscn` に `SettingsButton`（`Button`、アイコンのみ）を足す
- `home_presenter.gd` に `_settings_button: Button = %SettingsButton` と `_on_settings_pressed()`（`_is_leaving` を他の導線ボタンと共有し、連打しても 1 回だけ `SceneRouter.goto_settings()` を呼ぶ。既存の `_on_mail_pressed` 等と同じ形）を足す
- アイコンは新規の `assets/icons/ui/nav_settings.svg`（歯車）。5 節参照

### 1-3. 遷移図

```
ホーム ─(TopBar 右端の歯車アイコン)→ [設定画面] ─(戻る)→ ホーム
設定画面内: 言語の選択 → ChangeLocaleUseCase → 画面の作り直し（同じ設定画面にとどまる）
```

### 1-4. タイトル画面には言語切替 UI を置かない（既定案）

要件は「設定画面」単数で、ホームからの導線で足りる（未ログイン時に言語を変える必要があるのは主にエラー文言の確認用途だが、OS ロケールの自動検出で大半は賄える）。タイトル画面にも置く案は 8 節の未解決点に残す。

## 2. scripts の分担とオートロードへの影響

### 2-1. 新設: core 層（エンジンのロケールを扱う契約と実装）

`Clock`/`SystemClock`（0 節 g）と同じ形にする。

| ファイル | 役割 |
| --- | --- |
| `core/domain/locale_source.gd`（`LocaleSource`、契約・`RefCounted`） | `current_locale() -> String`（現在のエンジンのロケール、例 `"ja_JP"`）、`set_locale(locale: String) -> void`。`push_error("未実装: ...")` を持つ基底クラス（7 節の契約の書き方と同じ） |
| `core/data/locale/system_locale.gd`（`SystemLocale`、実装） | `current_locale()` は `TranslationServer.get_locale()` をそのまま返す。`set_locale()` は `TranslationServer.set_locale(locale)` を呼ぶだけ |
| `core/domain/locale_code.gd`（`LocaleCode`、`RefCounted`、状態なしの純粋関数） | `const SUPPORTED: Array[String] = ["ja", "en"]`、`const DEFAULT := "ja"`。`static func normalize(locale: String) -> String`: `locale` を `"_"`・`"-"` で分けた先頭要素を小文字化し、`SUPPORTED` に無ければ `DEFAULT` を返す（例: `"ja_JP"` → `"ja"`、`"en-US"` → `"en"`、`"fr_FR"` → `"ja"`、`""` → `"ja"`）。ADR 0011 の未解決点 4（ロケール表記の対応）をここで解決する |

`LocaleCode` は `core/domain/` に置く（`JsonReader`・`ServerDatetime` と同じ「状態を持たない純粋関数は core/domain に置いてよい」前例）。domain からも data からも参照できる。

### 2-2. `ApiConfig.language()` の変更

```gdscript
## 言語（Accept-Language ヘッダーと mst_item__l10n の引きに使う値）。
## TranslationServer の現在のロケールを LocaleCode.normalize() で ja/en に正規化して返す（固定 "ja" をやめる）。
static func language() -> String:
	return LocaleCode.normalize(TranslationServer.get_locale())
```

- `ApiConfig` は `core/data` なので `TranslationServer` を直接呼んでよい（0 節 h）。`LANGUAGE_JA` 定数は `LocaleCode.DEFAULT` に委譲するか、重複を避けて削除する
- 呼び出し側（`ApiHeaders.build()`・`LocalMstItemRepository`）は変更不要（0 節 d）。**ただし `LocalMstItemRepository` 自身は 2-5 節のとおり変更する**

### 2-3. 新設: `contexts/settings/`（言語の保存・初期解決・切り替え）

| 層 | ファイル | 内容 |
| --- | --- | --- |
| `domain/repositories/` | `locale_settings_repository.gd`（`LocaleSettingsRepository`、契約） | `saved_locale() -> String`（未保存なら空文字）、`save_locale(locale: String) -> void` |
| `domain/use_cases/` | `resolve_initial_locale_use_case.gd`（`ResolveInitialLocaleUseCase`） | `handle() -> String`。優先順: ① 保存済みの値（`LocaleSettingsRepository.saved_locale()`、空でなければ `LocaleCode.normalize()` を通す） ② エンジンの現在ロケール（`LocaleSource.current_locale()` を正規化。Godot はエンジン起動時に OS のロケールを初期値にするため、ここで OS 検出を兼ねる） ③ `LocaleCode.DEFAULT`（`"ja"`）。決めた値を `LocaleSource.set_locale()` で適用してから返す |
| `domain/use_cases/` | `change_locale_use_case.gd`（`ChangeLocaleUseCase`） | `handle(locale: String) -> void`。`LocaleCode.normalize(locale)` → `LocaleSettingsRepository.save_locale()` → `LocaleSource.set_locale()`。保存に失敗しても（`push_warning`）`set_locale()` は実行し、今回の起動中は選んだ言語で表示する（`LocalAuthTokenRepository.save_tokens()` と同じ「保存失敗でもメモリは反映」の考え方） |
| `data/repositories/` | `local_locale_settings_repository.gd`（`LocalLocaleSettingsRepository extends LocaleSettingsRepository`） | `user://locale_settings.json`（`{"locale": "en"}`）に保存。`LocalAuthTokenRepository` と同じ「一時ファイルに書いて rename」の手順を流用し、`storage_root` を受け取る（テストで実機の `user://` を汚さない） |
| `presentation/settings/` | `settings.tscn`・`settings_presenter.gd`（`SettingsPresenter`）・`settings_text.gd`（`SettingsText`） | 1-1 節のとおり。新規画面なので、最初から `tr()` を使って書く（あとから移行しない） |

### 2-4. 新設: `app/modules/settings_module.gd`（`SettingsModule`）

```gdscript
## 言語（ロケール）の組み立て。AppContext が最初に作る（ApiClient より前。2-5 節）。
class_name SettingsModule
extends RefCounted

var _locale_settings_repository: LocaleSettingsRepository
var _locale_source: LocaleSource
var _change_locale_use_case: ChangeLocaleUseCase


func build(shared: ModuleShared) -> void:
	_locale_settings_repository = LocalLocaleSettingsRepository.new(shared.root)
	_locale_source = SystemLocale.new()
	var resolve_initial_locale_use_case := ResolveInitialLocaleUseCase.new(
		_locale_settings_repository, _locale_source
	)
	# 起動のこの時点で TranslationServer にロケールを適用する（以後の ApiConfig.language() や
	# tr() がこの値を使う）。結果は使わない（適用が目的）
	resolve_initial_locale_use_case.handle()
	_change_locale_use_case = ChangeLocaleUseCase.new(_locale_settings_repository, _locale_source)


func change_locale_use_case() -> ChangeLocaleUseCase:
	return _change_locale_use_case
```

### 2-5. `AppContext` の組み立て順の変更

**`SettingsModule` を最初（`CoreModule` より前）に作る**。理由: `ApiClient` を作る前に `Accept-Language` の元になるロケールを確定させる必要があるため（`version`・`sign_up`・`sign_in` は起動直後に呼ばれる。0 節 f の順に「settings →」を追加する）。

```gdscript
func _build() -> void:
	var shared := ModuleShared.new()
	...
	# --- 0. 言語（ロケール）。ApiClient より前に確定させる ---
	_settings_module = SettingsModule.new()
	_settings_module.build(shared)

	# --- 1. 保存の窓口 --- (既存のまま)
	...
	_core_module = CoreModule.new()
	_core_module.build(shared)
	...
```

`AppContext` に `_settings_module: SettingsModule` を足し、`change_locale_use_case() -> ChangeLocaleUseCase: return _settings_module.change_locale_use_case()` を公開メソッドに追加する（既存の委譲メソッドと同じ形）。`.claude/architecture.md` 3 節の「app」の表と、`app_context.gd`・`core_module.gd` のコメントにある組み立て順の記述も、この PR で「settings → core → master_data → …」に直す（コードと食い違うコメントを残さない。`.claude/coding-standards.md` コメント規約 9）。

`ModuleShared` への追加は不要（後続モジュールが `SettingsModule` を直接参照する必要は無いため。2-3 節のとおり `LocaleSource`・`LocaleSettingsRepository` は `settings` の中で完結する）。

### 2-6. `SceneRouter` の変更

```gdscript
const SETTINGS_SCENE := "res://contexts/settings/presentation/settings/settings.tscn"

func goto_settings() -> void:
	change_scene(SETTINGS_SCENE)
```

### 2-7. 既存の画面文言の移行に伴う scripts の変更（6 節で PR ごとに詳述）

- 全 `*_text.gd` の `const`（文言）を `static func`（`tr()` 呼び出し）に変える。呼び出し側（presenter・他の `*_text.gd`・テスト）も合わせて変える
- `title_presenter.gd` から文字列を抜き出した `title_text.gd`（`TitleText`）を新設する（0 節 j）
- data 層・presentation 層に散った `AppError.Kind.LOCAL` 用の `const` メッセージ（0 節 m）を同様に `static func` 化する
- `master_data/domain/use_cases/check_master_data_use_case.gd` の 7 行と `reverb_client.gd` のログ専用 32 行（`print` / `push_error` / `push_warning` の引数）はログ専用のため変更しない（0 節 k・l。日本語ハードコード検知の許可リストに「恒久」で入れる）。`reverb_client.gd` の残り 2 行（`notification_fields()` の `default_title` 引数「通知」「ギルド通知」）は画面に出る文言なので対象外にせず、notification の移行（PR5）で `tr()` に変える

### 2-8. `LocalMstItemRepository` の修正（0 節 e の是正）

```gdscript
func _init(database: MasterDatabase) -> void:
	_database = database
	# 言語はここでは保持しない（毎回 ApiConfig.language() を読むことで、設定画面での
	# 切り替えに自動で追従させる。全体設計 2 節の前提をコードで成り立たせる）


func get_by_id(id: String) -> MstItem:
	var language := ApiConfig.language()
	...
```

`master_data/data` は `core`（`ApiConfig`）を参照してよい（`.claude/architecture.md` 2-1 節「`master_data` → `core`: 使える」）。呼び出し元 `MasterDataModule.build()` は `LocalMstItemRepository.new(database, ApiConfig.language())` → `LocalMstItemRepository.new(database)` に変える。**l10n の仕組み自体（テーブル・行・言語の連鎖なし）は変えない**（要件 F6 の対象外を維持。変わるのは「どの言語で引くかを毎回読み直す」点だけ）。

既存テスト `tests/unit/master_data/data/local_mst_item_repository_test.gd` は `LocalMstItemRepository.new(_database, "ja")` / `.new(_database, "en")`（計 8 箇所。`en` は l10n の引き当てを確認する目的で明示的に言語を渡している）という呼び方をしており、コンストラクタから `language` 引数を外すとそのままではコンパイルエラーになる。これらは `TranslationServer.set_locale("en")` などを呼んでから `LocalMstItemRepository.new(_database).get_by_id(...)` を呼ぶ形に書き換える（2-9 節のテストのロケール固定と同じ考え方。テスト後に元のロケールへ戻す後始末も合わせて行う）。

### 2-9. テストのロケール固定

既存の文字列比較テストは、各テストスイートの `before_test()`（無ければ新設）の先頭で `TranslationServer.set_locale(LocaleCode.DEFAULT)`（`"ja"`）を呼ぶ形を既定にする（0 節 n。プロジェクト共通のテスト前フックは現状無いため、スイートごとに 1 行足す地道な対応になる。共通化〔基底クラスの追加など〕が要るかは実装時に判断。8 節）。

## 3. API呼び出し

**新規・変更なし**（全体設計 3 節のとおり、サーバー側の API・項目は変わらない）。クライアント側の確認結果:

| 観点 | 確認結果 |
| --- | --- |
| 送信箇所 | `Accept-Language` は `ApiHeaders.build()`（`core/data/http/api_headers.gd`）の 1 か所のみ（0 節 d）。この設計はこの関数を変更しない |
| 送る値 | `ApiConfig.language()` の戻り値が `"ja"` 固定 → `LocaleCode.normalize(TranslationServer.get_locale())` に変わる（2-2 節）。**呼び出し元のコードは 1 行も変えない**（要件が前提にしていた「影響は無いはず」を確認できた） |
| 起動直後の通信 | `version`（`GET /auth/version`）・`sign_up`/`sign_in` は `AppContext._ready()` 完了後、タイトル画面の `_ready()` から呼ばれる。`AppContext._build()` 内で `SettingsModule` を `ApiClient` 生成より前に作り、その中でロケールを確定させる（2-5 節）ため、**最初の API 呼び出しから正しい `Accept-Language` が付く** |
| `download()` / `/broadcasting/auth` | 現状どおり `Accept-Language` を付けない（0 節 d のまま。変更なし） |
| マスターの l10n 照合 | `LocalMstItemRepository` の修正（2-8 節）により、`ApiConfig.language()` と同じ 1 か所の値を常に使う（起動時だけでなく、設定画面での切り替え後も） |

## 4. Responseからモデルへの対応とnullの扱い

**該当なし**。サーバーの応答の形・項目・null の扱いは変わらない（全体設計 3 節・4 節）。`LocalMstItemRepository` の変更（2-8 節）は API 応答の変換ではなく、ローカルの SQLite（マスター配信）への問い合わせ時に使う言語の決め方の修正であり、`*_response.gd` の対象外。

## 5. マスターデータ・アセット

### 5-1. 翻訳ファイル（CSV）

- 置き場: `res://assets/i18n/text.csv`（新設。`assets/` 配下なので `tools/prepare_release_project.py` の分類追加は不要。0 節 p）
- 形式: 1 行目がヘッダー（1 列目はキー列の名前、以降は言語コードの列。例 `keys,ja,en`）、2 行目以降が `キー,日本語訳,英語訳`。Godot の CSV インポート（ADR 0011 (a) で決定済み）が、列ごとに `.translation` リソースを生成する仕組みを使う
- **未確認（8 節）**: Godot 4.7 の CSV インポートが実際に生成するファイル名・インポート設定（圧縮の有無など）。この環境に Godot が無く確認できないため、実装の最初の PR で Godot エディタ上で 1 行だけの CSV を取り込んで確認してから、本採用のキー一覧を作る
- キーの命名規則（要件 Q1 の既定案を踏襲）: `<コンテキスト>.<画面または用途>.<名前>`。コンテキストをまたいで共有する文言（エラー文言など）は `error.<名前>` のように 2 segment にする（「コンテキスト」を `error` という擬似コンテキストとして扱う）。例:
  - `error.network`・`error.maintenance_default`・`error.server_busy`・`error.rate_limited`・`error.rate_limited_with_seconds`・`error.conflict`・`error.business_code`・`error.session_expired`・`error.validation`・`error.parse_failed`・`error.signature_time_skew`・`error.signature_generic`・`error.local_generic`・`error.server_generic`
  - `mailbox.common.back`・`mailbox.list.empty`・`mailbox.detail.receive_button` …（既存の `MailboxText` の定数名を踏襲した名前を既定にする）
  - `settings.title`・`settings.language_label`・`settings.back`
- 差し込みのある文言（例: `"エラーが発生しました (コード: %d)" % error.error_code`）は、引数が 1 つだけの既存の全ケースでは `tr(key) % [args]`（`%` 演算子）をそのまま使う既定案とする（翻訳後の文の中で `%d` の位置は言語ごとに自由に置ける）。**複数引数の語順を言語間で変えたいキーが今後出たときだけ** `String.format({"name": value})`（名前付きプレースホルダ）に個別で切り替える（ADR 0011 (b) の「名前付きの差し込み」の懸念への回答）
- 言語名のラベル（「日本語」「English」）は翻訳しない（1-1 節）

### 5-2. `project.godot` の変更

```
[internationalization]

locale/translations=PackedStringArray("res://assets/i18n/text.ja.translation", "res://assets/i18n/text.en.translation")
locale/fallback="ja"
```

**`locale/translations` の実際のパス文字列は、CSV インポートの生成結果を見てから確定する**（5-1 節の未確認。仮置き）。`locale/fallback="ja"` は、未対応の OS ロケール（例: `fr_FR`）でも既定で `ja` に落ちるようにする（ADR 0011 (c) の「既定は ja」をエンジンのフォールバックでも裏打ちする）。

### 5-3. 新規アイコン

`assets/icons/ui/nav_settings.svg`（歯車。ホームの導線用）を `tools/icons/generate_icons.py` の `UI_SPECS` に追加し、`make icons` で生成する（`docs/ASSETS.md` の手順のとおり）。`ItemIconTable.texture_of("ui/nav_settings")` で引く。

### 5-4. ローカル保存ファイル

`user://locale_settings.json`（`LocalLocaleSettingsRepository`。2-3 節）。既存の `user://auth_tokens.json`・`user://device_id.save`・`user://master_state.json` と同じ置き場（`storage_root` 配下）に並ぶ。秘密情報ではないので暗号化は不要。

### 5-5. マスターデータの l10n（変更なし・既知の制約）

要件 F6・全体設計 2 節のとおり、`mst_item__l10n` の仕組み（テーブル・配信・解決ロジック）はこの機能では変えない。`mst_item__l10n` に `ja` の行しか投入されていない（全体設計の「見つかった注意点」）ため、英語表示時に該当アイテムの名前が空文字になる既知の挙動は、この設計でも解消しない（5-5 節で変わるのは「どの言語で引くか」が常に最新になることだけ）。

## 6. 既存の画面文言の `tr()` 移行の進め方（PR 分割の具体的な手順）

ADR 0011 (d) の決定（基盤 → `ErrorMessages` → 件数の多いコンテキストの順。1 PR 1 コンテキスト）を、実際のファイル・行数に当てはめた手順。

| PR | 範囲 | 内容 |
| --- | --- | --- |
| PR1（基盤） | 新規ファイルのみ（既存の `*_text.gd` は触らない） | ① `assets/i18n/text.csv`（ja・en の最小のキーから開始） ② `project.godot` の `[internationalization]`（5-2 節） ③ `core/domain/locale_source.gd`・`core/domain/locale_code.gd`・`core/data/locale/system_locale.gd`（2-1 節） ④ `ApiConfig.language()` の変更（2-2 節） ⑤ `contexts/settings/` 一式と `settings.tscn`（新規画面なので最初から `tr()` で書く） ⑥ ホームへの導線追加（1-2 節）・`SceneRouter.goto_settings()`（2-6 節） ⑦ `SettingsModule` と `AppContext` の組み立て順変更（2-4・2-5 節） ⑧ `LocalMstItemRepository` の修正（2-8 節） ⑨ Godot エディタでの CSV 取り込みの最小の試作確認（5-1 節の未確認を解消） |
| PR2（検査導入） | `tools/check_dependencies.py` と `tools/dependency_pending.txt` | 日本語ハードコード検知の規則を追加（仮の規則 ID: **J1**。最終的な ID は既存の D1〜PL1 と衝突しない番号を実装時に割り当てる）。対象は `.gd` の文字列リテラルと `.tscn` の `text`/`title`/`placeholder_text`/`tooltip_text` の日本語（コメント・`debug/`・`tests/`・ログ専用行は除く）。既存の違反（約 389 行＋約 64 行から、0 節 k・l で対象外と判定した `check_master_data_use_case.gd` 7 行・`reverb_client.gd` のログ専用 32 行を除いた件数。`reverb_client.gd` の残り 2 行〔画面に出るデフォルトタイトル〕は対象のまま許可リストに件数として含め、PR5（notification）で解消する）を、ファイルごとに許可リストへ件数つきで登録してから、PR3 以降で画面ごとに減らす（ADR 0011 (e)。許可リストの形式は 9 節 P3〜F1 と同じ、理由は「移行中」） |
| PR3（`ErrorMessages`） | `core/presentation/error_messages.gd`（18 行）＋ 0 節 m の data/presentation 層の `const` メッセージ（`auth_api_repository.gd`・`information_body_http_repository.gd`・`agreement_document_http_repository.gd`・`terms_viewer_presenter.gd`・`information_text.gd` の該当行） | ADR 0011 (d) の「共通の `ErrorMessages` を先に」どおり。全画面に影響するため最初に行う |
| PR4（mailbox） | `mailbox_text.gd`（53 行）・`mailbox_presenter.gd` ほか mailbox 配下の `.gd`・`.tscn` | ADR 0011 (d) の既定の次の対象（件数の多いコンテキスト） |
| PR5（notification） | `notification_text.gd`（16 行）・`reverb_client.gd` の画面に出る 2 行（`default_title` の「通知」「ギルド通知」。0 節 l）・notification 配下の残り（他ファイルに散った分を含め合計 37 行。`reverb_client.gd` のログ専用 32 行は含まない。0 節の集計を仕分け直した値） | 同上 |
| PR6（login） | `login_bonus_text.gd`（8 行）・`calendar_text.gd`（7 行）・login 配下の残り（合計 32 行） | 件数順（残りのコンテキスト総計: login 32 > master_data 31 > information 28 > auth 25 > player 16 > agreement 10 > app 3）のうち次に多いもの |
| PR7（master_data） | `master_data` 配下の画面文言（31 行。`check_master_data_use_case.gd` の 7 行は対象外。0 節 k） | |
| PR8（information） | `information_text.gd`（14 行）・information 配下の残り（合計 28 行） | |
| PR9（auth） | `title_presenter.gd` を `title_text.gd` に抜き出してから移行（0 節 j。合計 25 行） | |
| PR10（player） | `home_text.gd`（13 行）・player 配下の残り（合計 16 行） | |
| PR11（agreement） | agreement 配下（10 行） | |
| PR12（app） | `app/` 配下（3 行） | |

各 PR 共通の作業:
1. 対象コンテキストの `*_text.gd` の `const` を `static func`（`tr()`）に変える（0 節 i）。呼び出し側（presenter・`.tscn` の `text` プロパティ）を合わせて直す
2. `.tscn` のラベル（`text`/`title`/`placeholder_text`/`tooltip_text`）は、Control の自動翻訳に任せる（ADR 0011 (a)・要件 Q2 の既定案）。PR1 の試作確認（5-1 節）で挙動を確かめたうえで、固定の日本語文字列をキー文字列に置き換える
3. 対象コンテキストの既存テストは、ロケール `ja` 固定（2-9 節）で期待値をそのまま通す。新規に書くテストはキーまたは `tr()` 経由の比較にする（ADR 0011 (d) の 4）
4. 対象コンテキントの許可リスト（PR2 で登録した件数）を 0 に近づけ、0 になった行は削除する
5. `debug/` の開発用文言は対象外のまま、許可リストに「恒久」で残す（ADR 0011 (d) の 5）

## 7. 確認手順（録画・実機確認で見るべき操作と期待結果）

サーバーの前提状態: 特別な準備は不要（認証不要の `version` API から確認できる。ja・en は既にサーバーの `config('language.supported')` に登録済み。全体設計 2 節）。

| # | 操作 | 期待結果 |
| --- | --- | --- |
| 7-1 | 端末（またはエディタの「ロケールのテスト」設定）を日本語にして起動する | タイトル・ホームの文言が日本語で出る |
| 7-2 | 端末を英語にして起動する（保存済みの設定が無い状態。初回起動、またはアプリデータ削除後） | タイトル・ホームの文言が英語で出る（OS ロケールの自動検出。要件の利用者の体験 1） |
| 7-3 | 端末を未対応の言語（例: フランス語）にして起動する | 日本語にフォールバックする（`LocaleCode.normalize()` の既定 `"ja"`。5-2 節の `locale/fallback` と二重に効く） |
| 7-4 | ホームの歯車アイコン → 設定画面を開き、「English」を選ぶ | 設定画面自体が即座に英語表記に変わる（1-1 節の画面の作り直し）。「戻る」でホームへ戻ると、ホームも英語表記 |
| 7-5 | 7-4 のあと、メール・お知らせ・通知・ログインボーナスなど他画面を開く | すべて英語表記（画面を開くたびに作り直すため、`tr()` 移行済みの箇所は自動で反映される。PR の進み具合によっては未移行のコンテキストが日本語のまま残る点に注意） |
| 7-6 | 7-4 のあと、アプリを終了して再起動する | 英語で起動する（設定の永続化。`user://locale_settings.json`） |
| 7-7 | 英語表示中に、`mst_item__l10n` に `en` の行が無いアイテム（マスターの登録状況に依存。0 節・5-5 節）を含む画面（メールの受け取り結果など）を開く | 名前が空文字で出る既知の挙動（この機能では直さない。対象アイテムの有無は実機のマスターデータで確認する） |
| 7-8 | 開発ビルド（debug。`NEXUS_API_BASE_URL` などでローカルサーバーに接続）で、HTTP 299（BUSINESS）のエラーを発生させる（例: 既存の録画手順にある業務エラーの誘発操作） | 画面にはクライアント翻訳済みの固定文言（例: `error.business_code`）に加え、サーバーの `message` が補助として表示される（非本番は補助表示する。ADR 0011 決定（b）） |
| 7-9 | `make release-product` 相当の製品ビルド（`make verify-product` 済み）で、同じ業務エラーを発生させる | クライアント翻訳済みの固定文言のみが表示され、サーバーの `message`（本番マスクの固定英文）は補助表示されない（本番は補助表示しない。要件 F5・ADR 0011 決定（b）） |
| 7-10 | 開発環境で、設定画面から言語を切り替えたあと何らかの API を呼ぶ操作をし、サーバー側のログ（`ResolveLanguage` ミドルウェアの解釈結果、またはリクエストログ）で `Accept-Language` の値を確認する | 切り替えた言語（`ja`/`en`）がヘッダーに乗っている（3 節）。サーバー側の確認手段は実装時に用意する（この設計はクライアント側の送信までを扱う） |

## 8. 未解決点

| # | 内容 | 扱い（既定案） |
| --- | --- | --- |
| 1 | Godot 4.7 での CSV 翻訳インポートの実際の生成ファイル名・設定（5-1・5-2 節） | PR1 で Godot エディタ上の最小の試作により確認してから、`project.godot` の値を確定する |
| 2 | `.tscn` ラベルの自動翻訳（Control の自動翻訳）の Godot 4.7 での挙動（ADR 0011 要件 Q2。未確認のまま） | PR1 の試作で確認する。挙動が期待と違えば、`_ready()` で明示的に `text = tr(key)` を設定する形に倒す（代替案として本設計に残す） |
| 3 | `RefCounted`（`*_text.gd`・`ErrorMessages` など）から `tr()` / `tr_n()` が呼べるか（Godot 4 の `Object.tr()` を前提にしているが未実行確認。ADR 0011 (a)） | PR1 の試作で確認する。呼べない場合は `TranslationServer.translate(key)` を直接呼ぶ形に統一する（設計のコード例はどちらでも成立するよう、関数の中身だけ変える想定） |
| 4 | `get_tree().reload_current_scene()` が実際に `tr()` の表示を即時反映するか（1-1 節） | PR1（設定画面の実装）で確認する。反映されない場合は `SceneRouter.change_scene(SETTINGS_SCENE)` で同じシーンへ明示的に遷移し直す代替案に倒す |
| 5 | ホームの設定導線の配置（歯車を TopBar 右端に置く案。1-2 節） | 他画面と同じく人の静止画確認待ち。2×2 の列に 5 個目として追加する代替案も検討対象に残す |
| 6 | 日本語ハードコード検知（PR2）の規則 ID（仮に J1 とした）・正規表現の細部・許可リストの初期件数 | 実装時に `tools/check_dependencies.py` の既存ルールと衝突しない ID を割り当て、実測した件数で許可リストを作る |
| 7 | テストのロケール固定（2-9 節）を各スイート個別に書くか、共通の基底・ヘルパーを新設するか | 実装時に対象スイート数を数えてから判断する（件数が多ければ共通化を検討） |
| 8 | タイトル画面（未ログイン）にも言語切替 UI を置くか（1-4 節で「置かない」を既定にした） | 人の確認待ち。要件・ADR に明記が無いため、この設計では「ホームのみ」を既定として進める |
| 9 | メンテナンスの title / message（運営の入力）の言語の扱い（全体設計 7 節の未解決点 6 を引き継ぐ） | この設計でも扱いを決めない（要件側で決まっていないため） |
| 10 | 用語集（ロケール・l10n・翻訳）への追記（Nexus `docs/glossary.md`。ADR 0011「引き受けること」） | この設計の範囲外（Nexus 側の別作業） |
| 11 | 言語名ラベル（「日本語」「English」）を翻訳しない方針（5-1 節）の是非 | 既定案のまま。人の確認待ち |
| 12 | `locale/fallback="ja"` と `LocaleCode.normalize()` の既定値 `"ja"` の二重持ち（5-2 節・2-1 節）を 1 か所に統一できないか | Godot エンジンの設定（`project.godot`）とクライアントのコード（`LocaleCode`）は別の仕組みなので、値の重複は許容する既定案（どちらも `"ja"` で揃えてさえいれば矛盾は起きない）。実装時に定数化の工夫（例: `LocaleCode.DEFAULT` を読んで `project.godot` を書く自動化）までは行わない |
