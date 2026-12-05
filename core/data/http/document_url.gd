## 静的ファイル（規約・お知らせの本文）の URL の解決（core/data/http。複数のコンテキストが使う）。
##
## 目的: サーバーが返す url（絶対 URL か "/" 始まりの相対パス）を、ApiClient.download に渡せる絶対 URL にする。
##       規約（agreement）とお知らせ（information）の両方が同じ規則を通るよう、コンテキストの外に置く。
##       状態なしの純関数（Node・通信に依存しない）。
## 使い方: var resolved := DocumentUrl.resolve(url, ApiConfig.api_origin())。空文字なら不正（呼び出し側が失敗にする）
class_name DocumentUrl
extends RefCounted


## url を取得できる絶対 URL にする。
## 絶対 URL（http:// https://）はそのまま、"/" 始まりの相対パス（"//" 始まりは別ホストになるので除く）は
## origin（例: http://localhost:8090）に付ける。それ以外（空・不正）は空文字。
static func resolve(url: String, origin: String) -> String:
	var trimmed := url.strip_edges()
	if trimmed.begins_with("http://") or trimmed.begins_with("https://"):
		return trimmed
	if trimmed.begins_with("/") and not trimmed.begins_with("//"):
		return origin.rstrip("/") + trimmed
	return ""
