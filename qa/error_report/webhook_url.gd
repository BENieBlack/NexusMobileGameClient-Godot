## webhook の URL の検査（client_design 6-2。要件 F18）。純粋関数。
##
## 通すのは次のすべてを満たす値だけ: https・許可したホスト（完全一致。サブドメインの
## ワイルドカードは使わない）・ユーザー情報（user@）なし・ポート指定なし・フラグメント（#）なし・
## パスが /services/ で始まる。**値は返さず、可否と理由コードだけ返す**（ログ・画面に URL を出さないため）。
## 環境変数由来の値も同じ検査を通す。通らない webhook はゲート（ReportGate）でも未設定と同じに扱い、
## 「Slack に通知」を出さない。debug ビルドでも http は通さない（開発・QA の例外を作らない）。
## ホストとパスの接頭辞は仮置き（公式での確認は S5 の前。要確認）。
class_name WebhookUrl
extends RefCounted

enum Reason {
	OK,
	EMPTY,
	## 空白・制御文字を含む、または形が読めない
	MALFORMED,
	NOT_HTTPS,
	HAS_USERINFO,
	HAS_PORT,
	HAS_FRAGMENT,
	HOST_NOT_ALLOWED,
	BAD_PATH,
}

## 許可するホスト（完全一致）。Slack の incoming webhook の投稿用ホスト
const ALLOWED_HOSTS: Array[String] = ["hooks.slack.com"]

## パスの接頭辞。これに続く文字が 1 字以上要る
const PATH_PREFIX := "/services/"

const _SCHEME := "https://"


## 検査して理由を返す。OK なら使ってよい。
static func check(url: String) -> Reason:
	if url.is_empty():
		return Reason.EMPTY
	# 空白・制御文字（改行を含む）は、ヘッダーや本文を壊す・別の値が紛れるので形が不正とする
	for i in range(url.length()):
		if url.unicode_at(i) <= 0x20 or url.unicode_at(i) == 0x7f:
			return Reason.MALFORMED
	if not url.to_lower().begins_with(_SCHEME):
		return Reason.NOT_HTTPS
	if url.contains("#"):
		return Reason.HAS_FRAGMENT
	var rest := url.substr(_SCHEME.length())
	# 認可部（ユーザー情報・ホスト・ポート）は、最初の / か ? の手前まで
	var end := rest.length()
	for stop in ["/", "?"]:
		var at := rest.find(stop)
		if at >= 0:
			end = mini(end, at)
	var authority := rest.left(end)
	var path := rest.substr(end)
	if authority.contains("@"):
		return Reason.HAS_USERINFO
	if authority.contains(":"):
		return Reason.HAS_PORT
	if not (authority.to_lower() in ALLOWED_HOSTS):
		return Reason.HOST_NOT_ALLOWED
	if not path.begins_with(PATH_PREFIX) or path.length() <= PATH_PREFIX.length():
		return Reason.BAD_PATH
	return Reason.OK


static func is_valid(url: String) -> bool:
	return check(url) == Reason.OK


## ログ・テスト用の理由コード（URL の値は含めない）
static func reason_code(reason: Reason) -> String:
	return String(Reason.keys()[reason]).to_lower()
