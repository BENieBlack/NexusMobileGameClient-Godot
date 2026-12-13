## お知らせ本文（HTML）の取得（InformationBodyRepository の実装）。
##
## 流れ（規約の AgreementDocumentHttpRepository と同じ手順。文言だけお知らせ向け）:
##   1. DocumentUrl.resolve で URL を解決する。不正（空など）なら通信せず LOCAL の失敗
##   2. ApiClient.download で取得する（認証・X-Master ヘッダー無し。timeout は DEFAULT_TIMEOUT）。
##      通信断・タイムアウトは NETWORK、HTTP 200 以外は SERVER_ERROR（ApiClient が分類する）
##   3. 本文を UTF-8 の文字列にする。空白だけなら PARSE の失敗
## 命名: 通信先が JSON API ではなく静的ファイルなので *_api_repository ではなく *_http_repository とした。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR3・0 節 m）で
##       LOCAL の message を tr() 化した。RefCounted の static func から tr() は呼べないため
##       TranslationServer.translate(key) を使う（settings_text.gd と同じ理由）。
class_name InformationBodyHttpRepository
extends InformationBodyRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


## URL が解決できない（空など）ときの失敗の文言。
static func invalid_url_message() -> String:
	return TranslationServer.translate("information.invalid_url")


func fetch_body(url: String) -> FetchInformationBodyResult:
	# --- 1. URL の解決 ---
	var resolved := DocumentUrl.resolve(url, ApiConfig.api_origin())
	if resolved == "":
		return FetchInformationBodyResult.new(
			"", AppError.new(AppError.Kind.LOCAL, invalid_url_message())
		)

	# --- 2. 取得 ---
	var api_result := await _api_client.download(resolved, ApiClient.DEFAULT_TIMEOUT)
	if not api_result.ok:
		return FetchInformationBodyResult.new("", api_result.to_app_error())

	# --- 3. UTF-8 の文字列にする ---
	# 空の本文を「表示できた」ことにしない（既読にもしない。サーバーの設定ミスに気づけるよう失敗にする）
	var html := api_result.raw_body.get_string_from_utf8()
	if html.strip_edges() == "":
		return FetchInformationBodyResult.new("", AppError.new(AppError.Kind.PARSE))
	return FetchInformationBodyResult.new(html)
