## マスクの規則 M1〜M11（client_design 5-2。要件 F8・F9・F10・U-S4-5）。ReportSnapshot → MaskedReport。
##
## 流れ:
##   1. mask() が ReportSnapshot の全フィールドを反射で回し、文字列は mask_text() に通す
##      （新しい文字列フィールドを足しても、マスクを通し忘れない）。辞書はヘッダー・クエリ・本文として別に扱う
##   2. mask_text() が規則を M1 → M11 の順に適用する（先の規則が後の規則の対象を消してよい）
## 規則は表のデータ（定数）で持ち、秘密の新しい形式が見つかったらその場で足せるようにする。
## 偽陰性（規則に当たらない新しい形式）は残るリスクで、一次の防御は RequestAllowlist（項目の選別）。
## マスク前の値を、ログ・ファイル・投稿に残さない。この型は push_* も print も呼ばない。
## MaskedReport を new() してよいのはここだけ（型で「マスクを通ったもの」だけを組み立てに渡す。D-3）。
class_name ReportMasker
extends RefCounted

## 置換後の伏せ字
const MASK := "***"

## M2 のプレイヤー ID: この長さ未満は復元できてしまうので全て伏せる。以上は先頭・末尾の 2 文字だけ残す
const PLAYER_ID_KEEP_MIN_LENGTH := 10

## M10 の連なりの下限（文字数）。トークン・鍵・ハッシュの長さを狙う仮置き
const LONG_RUN_MIN_LENGTH := 32

## M5 のキー名（部分一致・大文字小文字を区別しない）。X-Client-* は接頭辞
const _KEYS := (
	"token|password|secret|device_id|authorization|" + "signature|nonce|api_key|app_key|x-client-"
)

## M1・M2 の後、URL（M8）の前に順に当てる規則。{id, pattern, replace}。replace の $1 は 1 番目のグループ
const RULES_BEFORE_URL := [
	# M8（の一部）: URL のユーザー情報（`user:pw@`）の除去。M6（メール）より前に出してある。
	# 後ろに回すと、ドット入りホストの `user:pw@host.example.test` の `pw@…` が  # private-info:allow
	# メールとして先に [email] になり、`user:` が残ってしまうため。例 → `https://host.example.test/x`
	{"id": "M8", "pattern": "(?i)([A-Za-z][A-Za-z0-9+.\\-]*://)[^\\s/?#@\"']*@", "replace": "$1"},
	# M3: `Bearer <値>`（Authorization ヘッダーの値）。例 `Bearer abc.def` → `Bearer ***`
	{"id": "M3", "pattern": "(?i)\\bBearer\\s+[A-Za-z0-9\\-._~+/]+=*", "replace": "Bearer ***"},
	# M4: JWT の形（eyJ で始まる 3 区切り）。例 `eyJhbGc.eyJzdWI.sig_-1` → `[jwt]`
	{
		"id": "M4",
		"pattern": "eyJ[A-Za-z0-9_\\-]+\\.[A-Za-z0-9_\\-]+\\.[A-Za-z0-9_\\-]*",
		"replace": "[jwt]",
	},
	# M5a: `キー=値`。例 `device_id=abc` → `device_id=***`、`access_token="x y"` → `access_token=***`
	{
		"id": "M5",
		"pattern":
		(
			"(?i)((?:"
			+ _KEYS
			+ ')[\\w.\\-]*"?\\s*=\\s*)'
			+ "(\"(?:[^\"\\\\]|\\\\.)*\"|'[^']*'|[^\\s&,;\"'}\\]]+)"
		),
		"replace": "$1***",
	},
	# M5b: `"キー": "値"`（JSON）。値は文字列でも数値でもよい。例 `"nonce": 123` → `"nonce": "***"`
	{
		"id": "M5",
		"pattern":
		(
			'(?i)("[\\w.\\-]*(?:'
			+ _KEYS
			+ ')[\\w.\\-]*"\\s*:\\s*)'
			+ '("(?:[^"\\\\]|\\\\.)*"|[^\\s,}\\]]+)'
		),
		"replace": '$1"***"',
	},
	# M5c: ヘッダー行の形 `Authorization: Basic abc`・`X-Client-Nonce: abc`（設計の例の外の追加。
	# ログに生のヘッダー行が出た場合の保険。パスの `authorization.gd:12` には当たらない）
	{
		"id": "M5",
		"pattern":
		"(?i)\\b(authorization|x-client-[\\w\\-]+)\\s*:\\s*(?:(?:Bearer|Basic|Digest)[ \\t]+)?[^\\s,;]+",
		"replace": "$1: ***",
	},
	# M6: メールに見える文字列。例 `user@example.test` → `[email]`  # private-info:allow
	{
		"id": "M6",
		"pattern": "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}",
		"replace": "[email]",
	},
	# M7: UUID（8-4-4-4-12 の 16 進。端末識別子・冪等キー）
	{
		"id": "M7",
		"pattern": "(?i)\\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\b",
		"replace": "[uuid]",
	},
]

## M8 の後に順に当てる規則（端末の絶対パス）。res://・user://（直前が `res:/`・`user:/`）と URL のパス（直前が英数字）は対象外。
## `err:/Users/x`・`file:///Users/x` のように `:` や `/` の直後に現れる絶対パスは伏せる  # private-info:allow
const RULES_AFTER_URL := [
	# M9: macOS・Linux のホーム配下。ユーザー名の区間だけ伏せる。例 `/Users/alice/x`  # private-info:allow
	{
		"id": "M9",
		"pattern": "(?<![\\w.])(?<!res:/)(?<!user:/)/(Users|home)/[^/\\s\"'<>]+",
		"replace": "/$1/***",
	},
	# M9: Windows。例 `C:\\Users\\alice\\x.gd` → `C:\\Users\\***\\x.gd`
	{"id": "M9", "pattern": "(?i)([A-Za-z]:\\\\Users\\\\)[^\\\\\\s\"']+", "replace": "$1***"},
	# M9: アプリの保存先などの端末のパス（ID・ユーザー名を含みうる）。全体を [path] にする
	{
		"id": "M9",
		"pattern":
		"(?<![\\w.])(?<!res:/)(?<!user:/)/(?:private|var|data|storage|sdcard)/[^\\s\"'<>\\)\\]\\}]*",
		"replace": "[path]",
	},
]

## M8: Slack の webhook の URL の形（hooks.slack.com 以降）。スキーム・ユーザー情報も含めて全体を [webhook] にする
const _WEBHOOK_PATTERN := (
	"(?i)(?:[A-Za-z][A-Za-z0-9+.\\-]*://)?(?:[^\\s/@\"']*@)?hooks\\.slack\\.com"
	+ "(?:[/?#][^\\s\"'<>\\)\\]\\}]*)?"
)

## M8: URL 全般。スキーム `://` から、空白・引用符・括弧の手前まで
const _URL_PATTERN := "[A-Za-z][A-Za-z0-9+.\\-]*://[^\\s\"'<>\\)\\]\\}]+"

## M8 で触れないスキーム（Godot のリソースパス）
const _KEEP_SCHEMES := ["res", "user"]

## M10 の前後に付いていたら対象外にする文字（パス・ファイル名・スタックの行・endpoint の区間）
const _PATH_NEIGHBORS := "/.:\\"


## 材料の全フィールドにマスクを通し、MaskedReport を作る。
## known_secrets は M1 の既知の秘密値（現在のアクセストークン・リフレッシュトークン・device_id と、
## webhook の URL そのもの。空文字は無視される）。
static func mask(
	snapshot: ReportSnapshot, known_secrets: PackedStringArray = PackedStringArray()
) -> MaskedReport:
	var masked := MaskedReport.new()
	var player_id := snapshot.player_id
	for prop in snapshot.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var field: String = prop["name"]
		var value: Variant = snapshot.get(field)
		match typeof(value):
			TYPE_STRING:
				masked.set(field, mask_text(value, known_secrets, player_id))
			TYPE_DICTIONARY:
				pass  # ヘッダー・クエリ・本文は下で別に扱う
			_:
				masked.set(field, value)  # 数値・真偽・列挙（秘密を持てない型）はそのまま
	masked.request_headers = _mask_pairs(snapshot.request_headers, known_secrets, player_id)
	masked.request_query = _mask_pairs(snapshot.request_query, known_secrets, player_id)
	# 本文は JSON の文字列にしてから通す（数値の中のプレイヤー ID なども同じ規則で見る）
	if not snapshot.request_body.is_empty():
		masked.request_body = mask_text(
			JSON.stringify(snapshot.request_body), known_secrets, player_id
		)
	return masked


## 1 つの文字列に M1〜M11 を順に適用する。skip_long_run が真なら M10 だけ免除する
## （秘密でないハッシュの印がついた項目。M1〜M9・M11 は通す）。
static func mask_text(
	text: String,
	known_secrets: PackedStringArray = PackedStringArray(),
	player_id: String = "",
	skip_long_run: bool = false
) -> String:
	var result := text
	# --- M1: 既知の秘密値の完全一致。どこにあっても伏せる（空文字は無視。replace("") は全文を壊すため） ---
	for secret in known_secrets:
		if not secret.is_empty():
			result = result.replace(secret, MASK)
	# --- M2: プレイヤー ID は照合できる形に ---
	result = _mask_player_id_in_text(result, player_id)
	# --- M3〜M7 ---
	result = _apply_rules(result, RULES_BEFORE_URL)
	# --- M8: URL ---
	result = _mask_urls(result)
	# --- M9: 端末の絶対パス ---
	result = _apply_rules(result, RULES_AFTER_URL)
	# --- M10: 長い秘密らしい連なり（バックストップ） ---
	if not skip_long_run:
		result = _mask_long_runs(result)
	# --- M11: Slack の書式の無害化。必ず最後（M1〜M10 の置換文字列は山括弧を使わないので変わらない） ---
	return _escape_for_slack(result)


## M2 の形。10 文字未満は全て伏せ、10 文字以上は先頭 2 + *** + 末尾 2。空は空
static func mask_player_id(player_id: String) -> String:
	if player_id.is_empty():
		return ""
	if player_id.length() < PLAYER_ID_KEEP_MIN_LENGTH:
		return MASK
	return player_id.left(2) + MASK + player_id.right(2)


## M11: `&` → `&amp;`、`<` → `&lt;`、`>` → `&gt;`（Slack 公式。メンション `<!channel>` を無効にする）。
## コードブロックの区切り ``` は ''' に直す（本文でブロックを壊されないため）。
## `&` を先に直す: 後から足した `&lt;` の `&` をもう一度直さないため。
static func _escape_for_slack(text: String) -> String:
	return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace(
		"```", "'''"
	)


## ヘッダー・クエリの {名前: 値} の値にマスクを通す。名前は許可リストの固定の綴りだが、念のため通す。
## 秘密でないハッシュの印がある項目（RequestAllowlist.HASH_ITEMS）の値は M10 だけ免除する。
static func _mask_pairs(
	pairs: Dictionary, known_secrets: PackedStringArray, player_id: String
) -> Dictionary:
	var result := {}
	for key in pairs:
		var name := mask_text(str(key), known_secrets, player_id)
		var exempt: bool = str(key) in RequestAllowlist.HASH_ITEMS
		result[name] = mask_text(str(pairs[key]), known_secrets, player_id, exempt)
	return result


## 表の規則を順に当てる（正規表現の置換）
static func _apply_rules(text: String, rules: Array) -> String:
	var result := text
	for rule in rules:
		var regex := RegEx.create_from_string(rule["pattern"])
		result = regex.sub(result, rule["replace"], true)
	return result


## M2: 文中の同じ ID も同じ形にする。長い ID は境界を見ずに伏せる。短い ID（10 文字未満）だけ、
## 前後が英数字の出現（より長い数字列の一部）を別物として残す（例: ID が 5 のとき http_status の 500 を壊さない）。
static func _mask_player_id_in_text(text: String, player_id: String) -> String:
	if player_id.is_empty():
		return text
	var replacement := mask_player_id(player_id)
	var result := ""
	var from := 0
	while true:
		var at := text.find(player_id, from)
		if at < 0:
			break
		var end := at + player_id.length()
		# 長い ID（PLAYER_ID_KEEP_MIN_LENGTH 以上）は、前後が何であっても伏せる
		# （`user_12345678901234` のように英数字・_ に続く形でも漏らさない）。前後の確認は、
		# 500 などの数値と衝突する短い ID だけに使う
		var standalone := (
			player_id.length() >= PLAYER_ID_KEEP_MIN_LENGTH
			or (
				(at == 0 or not _is_alnum(text.unicode_at(at - 1)))
				and (end >= text.length() or not _is_alnum(text.unicode_at(end)))
			)
		)
		result += text.substr(from, at - from)
		result += replacement if standalone else player_id
		from = end
	return result + text.substr(from)


static func _is_alnum(code: int) -> bool:
	return (
		(code >= 48 and code <= 57)
		or (code >= 65 and code <= 90)
		or (code >= 97 and code <= 122)
		or code == 95
	)


## M8: URL を整える。webhook は全体を [webhook]、それ以外はユーザー情報を消し、クエリを `?***`、
## 数字だけ・20 文字以上の英数字の区間を `:id` にする。res://・user:// は触れない。
static func _mask_urls(text: String) -> String:
	var result := RegEx.create_from_string(_WEBHOOK_PATTERN).sub(text, "[webhook]", true)
	var matches := RegEx.create_from_string(_URL_PATTERN).search_all(result)
	# 後ろから置換する（前の位置がずれないように）
	for i in range(matches.size() - 1, -1, -1):
		var found := matches[i]
		var url := found.get_string()
		var scheme := url.left(url.find("://")).to_lower()
		if scheme in _KEEP_SCHEMES:
			continue
		result = (
			result.left(found.get_start()) + _mask_one_url(url) + result.substr(found.get_end())
		)
	return result


static func _mask_one_url(url: String) -> String:
	var scheme_end := url.find("://") + 3
	var head := url.left(scheme_end)
	var rest := url.substr(scheme_end)
	# 文末の句読点は URL ではない（"…/x." など）。外して最後に戻す
	var tail := ""
	while not rest.is_empty() and rest[rest.length() - 1] in ".,;:!":
		tail = rest[rest.length() - 1] + tail
		rest = rest.left(rest.length() - 1)
	var fragment := ""
	var hash_at := rest.find("#")
	if hash_at >= 0:
		fragment = rest.substr(hash_at)
		rest = rest.left(hash_at)
	var has_query := false
	var question := rest.find("?")
	if question >= 0:
		has_query = true
		rest = rest.left(question)
	var slash := rest.find("/")
	var authority := rest if slash < 0 else rest.left(slash)
	var path := "" if slash < 0 else rest.substr(slash)
	# ユーザー情報（user:pass@）を消す
	var at := authority.rfind("@")
	if at >= 0:
		authority = authority.substr(at + 1)
	var segments := path.split("/")
	for i in range(segments.size()):
		if _is_id_segment(segments[i]):
			segments[i] = ":id"
	return (
		head + authority + "/".join(segments) + ("?" + MASK if has_query else "") + fragment + tail
	)


## パスの区間が ID らしいか: 数字だけ、または 20 文字以上の英数字・_・-
static func _is_id_segment(segment: String) -> bool:
	if segment.is_empty():
		return false
	if segment.is_valid_int() and not segment.begins_with("-") and not segment.begins_with("+"):
		return true
	return (
		segment.length() >= 20
		and RegEx.create_from_string("^[A-Za-z0-9_\\-]+$").search(segment) != null
	)


## M10: `[A-Za-z0-9+_-]{32,}` の連なりのうち、数字と英字の両方を含み、前後が / . : \ でないものを [secret] にする。
## パス・ファイル名・スタックの行・endpoint の区間は、前後が / や . なので対象外（誤検出を避ける）。
static func _mask_long_runs(text: String) -> String:
	var regex := RegEx.create_from_string("[A-Za-z0-9+_\\-]{%d,}" % LONG_RUN_MIN_LENGTH)
	var result := ""
	var from := 0
	for found in regex.search_all(text):
		var start := found.get_start()
		var end := found.get_end()
		var run := found.get_string()
		var before := "" if start == 0 else text[start - 1]
		var after := "" if end >= text.length() else text[end]
		var near_path := (
			(before != "" and before in _PATH_NEIGHBORS)
			or (after != "" and after in _PATH_NEIGHBORS)
		)
		if near_path or not (_has_digit(run) and _has_letter(run)):
			continue
		result += text.substr(from, start - from) + "[secret]"
		from = end
	return result + text.substr(from)


static func _has_digit(text: String) -> bool:
	return RegEx.create_from_string("[0-9]").search(text) != null


static func _has_letter(text: String) -> bool:
	return RegEx.create_from_string("[A-Za-z]").search(text) != null
