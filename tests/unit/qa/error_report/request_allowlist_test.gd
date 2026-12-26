## RequestAllowlist（API ごとの許可リスト。client_design 5-3）の単体テスト。
## 5-3 の表を丸ごと期待値にし、コード中の request() の呼び出しを走査して、全 API が登録済みであることを確かめる。
extends GdUnitTestSuite

## 設計 5-3 の表の期待値（API → 出す本文・クエリの項目）。RequestAllowlist.API_RULES とは別に書き写してある
const EXPECTED := {
	"GET /auth/version": {"query": ["deploy_version"], "body": []},
	"POST /auth/sign_up":
	{
		"query": [],
		"body":
		[
			"device_info.os",
			"device_info.os_version",
			"device_info.model",
			"device_info.app_version"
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
			"device_info.app_version"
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

## 全 API に付けるヘッダー（許可外のものを含む）。許可は 3 つだけ
const ALL_HEADERS := [
	"Authorization: Bearer SECRET-token-1",
	"X-Client-Timestamp: 1700000000",
	"X-Client-Nonce: nonce-xyz",
	"X-Client-Signature: sig-xyz",
	"X-Unique-Request-Identifier: 123e4567-e89b-12d3-a456-426614174000",
	"Content-Type: application/json",
	"Accept: application/json",
	"X-Platform: Apple",
	"Accept-Language: ja",
	"X-Master-Hash: 0123456789abcdef0123456789abcdef",
	"X-Other: other-value",
]


## 前提: 登録済みの API の一覧。期待: 5-3 の表と同じ件数・同じキー・同じ項目（表を丸ごと期待値にする）。
func test_rules_match_the_design_table() -> void:
	var keys: Array = RequestAllowlist.registered_keys()
	assert_int(keys.size()).is_equal(EXPECTED.size())
	for key in EXPECTED:
		(
			assert_bool(RequestAllowlist.API_RULES.has(key))
			. override_failure_message("未登録: " + key)
			. is_true()
		)
		assert_array(RequestAllowlist.API_RULES[key]["query"]).is_equal(EXPECTED[key]["query"])
		assert_array(RequestAllowlist.API_RULES[key]["body"]).is_equal(EXPECTED[key]["body"])


## 前提: 登録済みの全 API に、全ヘッダーと「許可した項目 + 許可していない項目」の本文を渡す。
## 期待: 許可したヘッダー 3 つ・許可した項目だけが出て、他は名前も値も出力に無い。
func test_each_api_outputs_only_allowed_items() -> void:
	for key in EXPECTED:
		var parts: PackedStringArray = key.split(" ")
		var body := {
			"device_id": "DEVICE-xyz", "refresh_token": "REFRESH-xyz", "extra": "EXTRA-xyz"
		}
		for item in EXPECTED[key]["body"]:
			_put(body, String(item).split("."), "v-" + String(item))
		var endpoint: String = parts[1]
		if not EXPECTED[key]["query"].is_empty():
			endpoint += "?deploy_version=7&token=QTOKEN-xyz"
		var selected := RequestAllowlist.select(
			parts[0], endpoint, PackedStringArray(ALL_HEADERS), JSON.stringify(body)
		)
		assert_bool(selected["registered"]).is_true()
		assert_str(selected["path"]).is_equal(parts[1])
		assert_array(selected["headers"].keys()).contains_exactly(
			["X-Platform", "Accept-Language", "X-Master-Hash"]
		)
		# path は API 名（/auth/refresh_token など）なので、出力の中身（ヘッダー・クエリ・本文）だけを見る
		var rendered := JSON.stringify([selected["headers"], selected["query"], selected["body"]])
		for secret in [
			"SECRET-token-1",
			"nonce-xyz",
			"sig-xyz",
			"123e4567",
			"application/json",
			"other-value",
			"DEVICE-xyz",
			"REFRESH-xyz",
			"EXTRA-xyz",
			"QTOKEN-xyz",
			"Authorization",
			"X-Client",
			"X-Unique",
			"Content-Type",
			"device_id",
			"refresh_token",
			"extra",
		]:
			(
				assert_bool(rendered.contains(secret))
				. override_failure_message("%s の出力に %s が出た" % [key, secret])
				. is_false()
			)
		# 許可した本文の項目は、入れ子のまま全部出る
		for item in EXPECTED[key]["body"]:
			(
				assert_bool(_has_path(selected["body"], String(item).split(".")))
				. override_failure_message("%s の本文に %s が無い" % [key, item])
				. is_true()
			)


## 前提: GET /auth/version のクエリ（許可: deploy_version）に、許可外のクエリ（token）が付く。
## 期待: deploy_version だけが残る（値は文字列）。path にクエリは含まれない。
func test_query_is_filtered_and_path_has_no_query() -> void:
	var selected := RequestAllowlist.select(
		"GET", "/auth/version?deploy_version=7&token=QTOKEN-xyz", PackedStringArray(), ""
	)
	assert_dict(selected["query"]).is_equal({"deploy_version": "7"})
	assert_str(selected["path"]).is_equal("/auth/version")
	assert_str(RequestAllowlist.path_of("/a/b?x=1")).is_equal("/a/b")


## 前提: 未登録の API（閉じた世界）。期待: registered が偽で、ヘッダー・クエリ・本文が全て空
## （伏せ字にもしない。名前も値も出さない）。メソッドが違うだけの登録済みパスも未登録。
func test_unregistered_api_outputs_nothing() -> void:
	var selected := RequestAllowlist.select(
		"POST", "/new/api?token=T", PackedStringArray(ALL_HEADERS), '{"a": 1}'
	)
	assert_bool(selected["registered"]).is_false()
	assert_dict(selected["headers"]).is_empty()
	assert_dict(selected["query"]).is_empty()
	assert_dict(selected["body"]).is_empty()
	(
		assert_bool(
			(
				RequestAllowlist
				. select("GET", "/mailbox/receive", PackedStringArray(), "")["registered"]
			)
		)
		. is_false()
	)


## 前提: 本文が空・JSON として読めない・配列。期待: 本文は空（例外にしない）。
func test_bad_bodies_give_empty_body() -> void:
	for body in ["", "not json", "[1, 2]", "null"]:
		var selected := RequestAllowlist.select(
			"POST", "/mailbox/receive", PackedStringArray(), body
		)
		assert_bool(selected["registered"]).is_true()
		assert_dict(selected["body"]).is_empty()


## 前提: JSON の整数（12）。期待: 投稿に "12.0" と出ないよう、整数のまま残る。
func test_integer_values_stay_integers() -> void:
	var selected := RequestAllowlist.select(
		"POST", "/mailbox/receive", PackedStringArray(), '{"trx_mailbox_id": 12}'
	)
	assert_str(JSON.stringify(selected["body"])).is_equal('{"trx_mailbox_id":12}')


## 前提: ヘッダー名の大文字小文字違い・値に : を含む行。期待: 許可の綴りに揃えて出す。値は : 以降をそのまま。
func test_header_names_are_case_insensitive() -> void:
	var selected := RequestAllowlist.select(
		"POST", "/auth/login", PackedStringArray(["x-platform: a:b", "bad line"]), ""
	)
	assert_dict(selected["headers"]).is_equal({"X-Platform": "a:b"})


# --- エンドポイントの網羅 ---


## 前提: core/data/http/・contexts/*/data/・master_data/data/ の .gd にある ApiClient の呼び出し
## （request( と _send(）。操作: メソッドとエンドポイントを集める。
## 期待: 全て RequestAllowlist に登録済み（新しい API を足した PR が許可リストを選ばずに通るのを防ぐ。閉じた世界）。
## 走査の形: request( の後の空白・改行、`. request(` の形（gdformat の整形）、定数のエンドポイント
## （api_client.gd の *_PATH 系の定数）、動的なクエリ（?deploy_version=%d）はクエリを除いたパスで見る。
func test_every_endpoint_in_code_is_registered() -> void:
	var files := _data_layer_files()
	assert_bool(files.size() > 5).override_failure_message("走査するファイルが少なすぎる").is_true()
	var constants := _path_constants("res://core/data/http/api_client.gd")
	assert_bool(constants.has("REFRESH_PATH")).is_true()
	var found := {}
	var call_regex := RegEx.create_from_string(
		'(?:\\.\\s*request|\\b_send)\\s*\\(\\s*"([A-Z]+)"\\s*,\\s*(?:"([^"]*)"|([A-Z_]+))'
	)
	for path in files:
		for match_item in call_regex.search_all(FileAccess.get_file_as_string(path)):
			var endpoint := match_item.get_string(2)
			if endpoint == "":
				var constant := match_item.get_string(3)
				(
					assert_bool(constants.has(constant))
					. override_failure_message("%s: 未知の定数 %s" % [path, constant])
					. is_true()
				)
				endpoint = constants[constant]
			found["%s %s" % [match_item.get_string(1), RequestAllowlist.path_of(endpoint)]] = path
	# 集められていること自体の確認（正規表現が壊れて 0 件になり、素通りするのを防ぐ）
	(
		assert_bool(found.size() >= 15)
		. override_failure_message("集めた API が少なすぎる: %d" % found.size())
		. is_true()
	)
	for key in found:
		(
			assert_bool(RequestAllowlist.API_RULES.has(key))
			. override_failure_message(
				(
					"許可リストに無い API: %s（%s）。RequestAllowlist.API_RULES に 1 行足す（出す項目を決める）"
					% [key, found[key]]
				)
			)
			. is_true()
		)
	# 逆向き: 登録されているのにコードに無い API（消した API の古い行）も見つける
	for key in RequestAllowlist.registered_keys():
		(
			assert_bool(found.has(key))
			. override_failure_message("コードに無い API が登録されている: %s" % key)
			. is_true()
		)


## 走査の対象: core/data/http/・contexts/*/data/・master_data/data/ の .gd（再帰）
func _data_layer_files() -> PackedStringArray:
	var files := PackedStringArray()
	_collect("res://core/data/http", files)
	_collect("res://master_data/data", files)
	for context in DirAccess.get_directories_at("res://contexts"):
		_collect("res://contexts/%s/data" % context, files)
	return files


func _collect(dir_path: String, files: PackedStringArray) -> void:
	for name in DirAccess.get_files_at(dir_path):
		if name.ends_with(".gd"):
			files.append(dir_path + "/" + name)
	for sub in DirAccess.get_directories_at(dir_path):
		_collect(dir_path + "/" + sub, files)


## api_client.gd の `const XXX_PATH := "/..."` を {名前: 値} にする
func _path_constants(path: String) -> Dictionary:
	var result := {}
	var regex := RegEx.create_from_string('const\\s+([A-Z_]*PATH[A-Z_]*)\\s*:?=\\s*"([^"]*)"')
	for match_item in regex.search_all(FileAccess.get_file_as_string(path)):
		result[match_item.get_string(1)] = match_item.get_string(2)
	return result


func _put(target: Dictionary, parts: PackedStringArray, value: Variant) -> void:
	var cursor := target
	for i in range(parts.size() - 1):
		if not cursor.has(parts[i]):
			cursor[parts[i]] = {}
		cursor = cursor[parts[i]]
	cursor[parts[parts.size() - 1]] = value


func _has_path(source: Dictionary, parts: PackedStringArray) -> bool:
	var cursor: Variant = source
	for part in parts:
		if typeof(cursor) != TYPE_DICTIONARY or not cursor.has(part):
			return false
		cursor = cursor[part]
	return true
