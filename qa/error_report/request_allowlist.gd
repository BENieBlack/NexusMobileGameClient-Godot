## API ごとの許可リスト（client_design 5-3。要件 F7・C-8・Q4）。**閉じた世界**。
##
## リストにある API・ヘッダー・本文・クエリの項目だけを選んで返す。ないものは名前も値も出さない
## （伏せ字にもしない）。API が未登録なら registered=false で、ヘッダー・本文を返さない。
## 許可した値も、後段の ReportMasker（5-2）を通る。ここは一次の防御で、マスクは二次。
## 新しい API を足したら、表（API_RULES）に 1 行足す。足し忘れは単体テストの網羅
## （コード中の request() の呼び出しを走査）が落ちて気づく。
##
## 使い方: select(method, endpoint, headers, body_string) → Dictionary
##   registered : 登録済みの API か
##   path       : クエリを除いたパス
##   headers    : {名前: 値}（許可したヘッダーだけ。未登録なら空）
##   query      : {名前: 値}（許可したクエリだけ）
##   body       : 許可した本文の項目だけの入れ子の辞書（本文なし・読めない・未登録なら空）
class_name RequestAllowlist
extends RefCounted

## ヘッダー（全 API 共通）。許可は 3 つだけ。Authorization・X-Client-*・X-Unique-Request-Identifier・
## Content-Type・Accept（情報が無い）・その他は入れない
const ALLOWED_HEADERS: Array[String] = ["X-Platform", "Accept-Language", "X-Master-Hash"]

## 秘密でないハッシュの印をつける項目（マスタの版の手がかり。F6）。ReportMasker は、これらの値だけ
## M10（長い秘密らしい連なり）を免除する（M1〜M9 は通す）。ヘッダー名と、本文・クエリの項目名で使う
const HASH_ITEMS: Array[String] = ["X-Master-Hash", "deploy_key"]

## API ごとの許可。キーは「メソッド パス」。query と body は出す項目の名前
## （入れ子は "device_info.os" のようにドットでつなぐ）。出さない項目（device_id・refresh_token など）は
## 書かない（書かない = 出ない）。リストの根拠は設計 5-3 の表で、コードの呼び出しと突き合わせてある
const API_RULES := {
	"GET /auth/version": {"query": ["deploy_version"], "body": []},
	"POST /auth/sign_up":
	{
		"query": [],
		"body":
		[
			"device_info.os",
			"device_info.os_version",
			"device_info.model",
			"device_info.app_version",
		],
	},
	"POST /auth/sign_in":
	{
		"query": [],
		"body":
		[
			"device_info.os",
			"device_info.os_version",
			"device_info.model",
			"device_info.app_version",
		],
	},
	"POST /auth/refresh_token": {"query": [], "body": []},
	"POST /auth/login": {"query": [], "body": []},
	"POST /agreement/pending": {"query": [], "body": []},
	"POST /agreement/consent": {"query": [], "body": ["sys_agreement_id"]},
	"POST /login_bonus/list": {"query": [], "body": []},
	"POST /login_bonus/receive": {"query": [], "body": ["mst_vip_login_bonus_id"]},
	"POST /gacha/draw":
	{"query": [], "body": ["mst_gacha_id", "draw_count", "selected_candidate_id"]},
	"POST /mailbox/list":
	{"query": [], "body": ["category", "priority", "only_unread", "only_locked"]},
	"POST /mailbox/open": {"query": [], "body": ["trx_mailbox_id"]},
	"POST /mailbox/receive": {"query": [], "body": ["trx_mailbox_id"]},
	"POST /mailbox/receive_all": {"query": [], "body": ["category"]},
	"POST /mailbox/lock": {"query": [], "body": ["trx_mailbox_id", "is_locked"]},
	"POST /information/list": {"query": [], "body": []},
	"POST /notification/list": {"query": [], "body": ["only_unread"]},
	"POST /notification/read": {"query": [], "body": ["trx_notification_id"]},
	"POST /notification/read_all": {"query": [], "body": []},
}


## 許可した項目だけを選ぶ。headers は ApiClient が組み立てた PackedStringArray（"名前: 値" の行）、
## body_string は送った本文の JSON 文字列（本文なしなら空）。失敗（JSON が読めない等）は空の本文にする。
static func select(
	method: String, endpoint: String, headers: PackedStringArray, body_string: String
) -> Dictionary:
	var path := path_of(endpoint)
	var rule_key := "%s %s" % [method.to_upper(), path]
	var selected := {
		"registered": API_RULES.has(rule_key),
		"path": path,
		"headers": {},
		"query": {},
		"body": {},
	}
	# 閉じた世界: 未登録の API は、ヘッダー・本文・クエリを 1 つも出さない
	if not selected["registered"]:
		return selected
	var rule: Dictionary = API_RULES[rule_key]
	selected["headers"] = _select_headers(headers)
	selected["query"] = _select_query(endpoint, rule["query"])
	selected["body"] = _select_body(body_string, rule["body"])
	return selected


## クエリ（? 以降）を除いたパス。クエリにトークンなどが付いていても、操作の表示に出さないため。
static func path_of(endpoint: String) -> String:
	var question := endpoint.find("?")
	return endpoint if question < 0 else endpoint.left(question)


## 登録済みの「メソッド パス」の一覧（網羅テスト用）
static func registered_keys() -> Array:
	return API_RULES.keys()


## ヘッダーの行から、許可した名前だけを {名前: 値} にする。名前は大文字小文字を区別しない
## （HTTP のヘッダー名の扱い）が、出すときは許可リストの綴りに揃える。
static func _select_headers(lines: PackedStringArray) -> Dictionary:
	var result := {}
	for line in lines:
		var colon := line.find(":")
		if colon <= 0:
			continue
		var name := line.left(colon).strip_edges()
		for allowed in ALLOWED_HEADERS:
			if name.to_lower() == allowed.to_lower():
				result[allowed] = line.substr(colon + 1).strip_edges()
	return result


## エンドポイントのクエリ（a=1&b=2）から、許可した名前だけを {名前: 値} にする
static func _select_query(endpoint: String, allowed: Array) -> Dictionary:
	var result := {}
	var question := endpoint.find("?")
	if question < 0:
		return result
	for pair in endpoint.substr(question + 1).split("&", false):
		var equals := pair.find("=")
		var name := pair if equals < 0 else pair.left(equals)
		if name in allowed:
			result[name] = "" if equals < 0 else pair.substr(equals + 1)
	return result


## 本文の JSON から、許可した項目（"a.b" の形）だけを入れ子の辞書にして返す
static func _select_body(body_string: String, allowed: Array) -> Dictionary:
	var result := {}
	if body_string.is_empty() or allowed.is_empty():
		return result
	# JSON.parse_string は読めない文字列でエンジンの ERROR をログに出す。qa/ の自分のログが
	# Logger（ERROR 型の捕捉）に拾われる再帰を避けるため、エラーコードで返す JSON インスタンスを使う
	var json := JSON.new()
	if json.parse(body_string) != OK:
		return result
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return result
	for item in allowed:
		var parts: PackedStringArray = String(item).split(".")
		var value: Variant = parsed
		var found := true
		for part in parts:
			if typeof(value) == TYPE_DICTIONARY and value.has(part):
				value = value[part]
			else:
				found = false
				break
		if found:
			# JSON.parse_string は整数も float で返す（12 → 12.0）。投稿に "12.0" と出さないため整数に戻す
			if typeof(value) == TYPE_FLOAT and value == floorf(value):
				value = int(value)
			_put_nested(result, parts, value)
	return result


## result[parts[0]][parts[1]]... = value を、途中の辞書を作りながら入れる
static func _put_nested(result: Dictionary, parts: PackedStringArray, value: Variant) -> void:
	var cursor := result
	for i in range(parts.size() - 1):
		if not cursor.has(parts[i]):
			cursor[parts[i]] = {}
		cursor = cursor[parts[i]]
	cursor[parts[parts.size() - 1]] = value
