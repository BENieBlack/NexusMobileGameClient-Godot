## version API の呼び出しと、マスター配信ファイルのダウンロード（MasterDataRepository の実装）。
##
## 目的: ApiClient の結果（ApiResult）を、domain が扱う結果型（AppError つき）に直す。
## 流れ:
##   fetch_version: GET /auth/version?deploy_version=N（認証なし。X-Master-Hash は ApiClient が付ける）
##     → VersionResponse → MasterVersion。HTTP 200 以外・失敗は AppError で返す
##   download_table: version の url を絶対 URL にして ApiClient.download で取得する
## url の解決（master-distribution の client_design.md 3-2、ADR 0008）: "/" 始まりの相対パスは、
##   サーバーが返した検査済みの基準 URL を優先して前置し、無ければ配信ホストの設定値（ApiConfig）を前置する。
##   "http" 始まりの絶対 URL はそのまま使う。それ以外と "//" 始まりは失敗。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR7）で
##       SERVER_ERROR/PARSE の message を tr() 化した。RefCounted の static func から tr() は呼べないため
##       TranslationServer.translate(key) を使う（settings_text.gd と同じ理由）。
class_name MasterDataApiRepository
extends MasterDataRepository

var _api_client: ApiClient


func _init(api_client: ApiClient) -> void:
	_api_client = api_client


## version が 200 以外（想定外の 2xx）だったときの失敗の文言。http_status を差し込む（5-1 節: 引数 1 つは % 演算子）。
static func unexpected_version_status_message(http_status: int) -> String:
	return TranslationServer.translate("master_data.unexpected_version_status") % http_status


## 配信 url が解決できない（相対パスでも絶対 URL でもない・"//" 始まりなど）ときの失敗の文言。
static func invalid_distribution_url_message() -> String:
	return TranslationServer.translate("master_data.invalid_distribution_url")


## version API を呼ぶ。
func fetch_version(deploy_id: int) -> MasterVersionResult:
	var api_result := await _api_client.request(
		"GET", "/auth/version?deploy_version=%d" % deploy_id, {}, {"auth": false}
	)
	if not api_result.ok:
		return MasterVersionResult.new(null, api_result.to_app_error())
	# 200 以外の 2xx は想定外（サーバー api.md は 200）。成功扱いにせず失敗として返す
	if api_result.http_status != 200:
		var error := AppError.new(
			AppError.Kind.SERVER_ERROR, unexpected_version_status_message(api_result.http_status)
		)
		return MasterVersionResult.new(null, error)
	return MasterVersionResult.new(VersionResponse.from_dict(api_result.data).to_domain())


## テーブル 1 つの SQLite ファイルを取得する。
## master_base_url は version の値を呼び出しごとに受け取る（状態に持たず、同期 1 回の中で同じ version の値を使う）。
## 解決した URL が失敗（空）なら通信しない。サーバーの値が有効ならそのホストだけを使い、失敗しても設定値へは再試行しない。
func download_table(table: MasterTable, master_base_url: String) -> MasterTableFileResult:
	var url := resolve_url(table.url, master_base_url)
	if url == "":
		return MasterTableFileResult.new(
			PackedByteArray(), AppError.new(AppError.Kind.PARSE, invalid_distribution_url_message())
		)
	var api_result := await _api_client.download(url)
	if not api_result.ok:
		return MasterTableFileResult.new(PackedByteArray(), api_result.to_app_error())
	return MasterTableFileResult.new(api_result.raw_body)


## version の url を絶対 URL にする。解決できなければ空文字。
## server_base_url: 検査済みの基準 URL（空 = サーバーが返さない・不正）。
func resolve_url(url: String, server_base_url: String) -> String:
	if url.begins_with("http"):
		return url
	# "//host/..." は連結すると別ホストに見える形になるため、サーバーは返さないが防御として弾く
	if url.begins_with("//"):
		return ""
	if url.begins_with("/"):
		# 基準 URL は末尾スラッシュなし・url は "/" 始まりなので、連結だけでよい
		if server_base_url != "":
			return server_base_url + url
		return ApiConfig.master_base_url() + url
	return ""
