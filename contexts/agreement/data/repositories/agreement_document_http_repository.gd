## 規約本文（HTML）の取得（AgreementDocumentRepository の実装）。
##
## 目的: 規約の URL を解決し、認証なしの GET で本文を取り、UTF-8 の文字列にして返す。
## 流れ:
##   1. URL を解決する（resolve_url）。不正なら通信せず LOCAL の失敗
##   2. ApiClient.download で取得する（認証・X-Master ヘッダー無し。timeout は DEFAULT_TIMEOUT）。
##      通信断・タイムアウトは NETWORK、HTTP 200 以外は SERVER_ERROR（ApiClient が分類する）
##   3. 本文を UTF-8 の文字列にする。空（空白だけを含む）は PARSE の失敗
## 命名: 通信先が JSON API ではなく静的ファイルなので *_api_repository ではなく *_http_repository とした。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR3・0 節 m）で
##       LOCAL の message を tr() 化した。RefCounted の static func から tr() は呼べないため
##       TranslationServer.translate(key) を使う（settings_text.gd と同じ理由）。
class_name AgreementDocumentHttpRepository
extends AgreementDocumentRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


## URL が解決できない（空など）ときの失敗の文言。
static func invalid_url_message() -> String:
	return TranslationServer.translate("agreement.invalid_url")


func fetch_document(url: String) -> FetchAgreementDocumentResult:
	# --- 1. URL の解決 ---
	var resolved := resolve_url(url, ApiConfig.api_origin())
	if resolved == "":
		return FetchAgreementDocumentResult.new(
			"", AppError.new(AppError.Kind.LOCAL, invalid_url_message())
		)

	# --- 2. 取得 ---
	var api_result := await _api_client.download(resolved, ApiClient.DEFAULT_TIMEOUT)
	if not api_result.ok:
		return FetchAgreementDocumentResult.new("", api_result.to_app_error())

	# --- 3. UTF-8 の文字列にする ---
	# 本文が空のとき、空の規約を「表示できた」ことにしない（サーバーの設定ミスに気づけるよう失敗にする）
	var html := api_result.raw_body.get_string_from_utf8()
	if html.strip_edges() == "":
		return FetchAgreementDocumentResult.new("", AppError.new(AppError.Kind.PARSE))
	return FetchAgreementDocumentResult.new(html)


## 規約の URL を、取得できる絶対 URL にする。規則は core の DocumentUrl.resolve（お知らせと共通）に
## 移した。既存の呼び出しとテストを変えないよう、この static は委譲だけで残している。
static func resolve_url(url: String, origin: String) -> String:
	return DocumentUrl.resolve(url, origin)
