## リクエスト・レスポンスのヘッダーの組み立てと読み取り（client_design.md 3-5。core/data/http）。
##
## 目的: ヘッダーの規則（付ける項目・順・名前）を ApiClient の送受信から切り離して 1 か所に置く。
##       状態なしの純関数（Node・通信に依存しない）。token・master_hash・platform は呼び出し側が渡す。
class_name ApiHeaders
extends RefCounted

## 言語ヘッダーの名前（サーバーの ResolveLanguage が解釈する標準ヘッダー。名前を変えるときはここだけ）
const LANGUAGE_HEADER := "Accept-Language"


## リクエストヘッダーを組み立てる。
## token は認証付きのときだけ呼び出し側が渡す（空なら Authorization を付けない）。X-Master-Hash は全リクエストに（空なら付けない）。
## Accept-Language（ApiConfig.language()）も X-Platform と同じ 1 か所で全リクエストに付ける（download() には付かない）。
## X-Platform は ApiClient.request() を通る全リクエスト（refresh・GET /auth/version を含む）にここ 1 か所で付ける
## （空なら付けない）。署名の対象ではない。download()（配信ホスト・規約本文）は _send を通らないので付かない。
## ログにトークンや本文を出さない（client_design.md 8 節 11）。
static func build(
	token: String,
	master_hash: String,
	platform: String,
	idempotency_key: String,
	extra_headers: Variant
) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	if master_hash != "":
		headers.append("X-Master-Hash: " + master_hash)
	if platform != "":
		headers.append("X-Platform: " + platform)
	# 言語は固定（ja）。X-Platform と同じ位置で全 request() に付ける。付けない状態は作らない
	headers.append(LANGUAGE_HEADER + ": " + ApiConfig.language())
	if idempotency_key != "":
		headers.append("X-Unique-Request-Identifier: " + idempotency_key)
	for header in extra_headers:
		headers.append(str(header))
	return headers


## レスポンスヘッダーから X-Master-Update-Required を判定する。
## ヘッダー名は大文字小文字を区別せず、値は "true" か "1" を真とする（旧 master_hash_test の期待）。
static func has_master_update_required(headers: PackedStringArray) -> bool:
	for header in headers:
		var separator_index := header.find(":")
		if separator_index < 0:
			continue
		var header_name := header.substr(0, separator_index).strip_edges().to_lower()
		var value := header.substr(separator_index + 1).strip_edges().to_lower()
		if header_name == "x-master-update-required":
			return value == "true" or value == "1"
	return false


## ヘッダー配列から名前に一致する値を返す（無ければ空文字）。名前は大文字小文字を区別しない
## （has_master_update_required と同じ走査）。サーバー時刻の Date の取り出しに使う。
static func find_header(headers: PackedStringArray, header_name: String) -> String:
	var wanted := header_name.to_lower()
	for header in headers:
		var separator_index := header.find(":")
		if separator_index < 0:
			continue
		if header.substr(0, separator_index).strip_edges().to_lower() == wanted:
			return header.substr(separator_index + 1).strip_edges()
	return ""
