## version 応答の master.base_url（マスター配信の基準 URL）を検査する純粋関数（client_design.md 4 節、ADR 0008）。
##
## 目的: サーバーが返した基準 URL を、前置に使ってよいか決める。改ざん・設定ミスで変な宛先へ
##       取りに行かないための防御で、規則はサーバーの PublicBaseUrl（api/app/Domain/Version/Support）に揃える。
##       サーバーの規則を変えたら、こちらも同時に直す（片方だけ変えない。テストで一致を見る）。
## 規則:
##   形: スキーム://ホスト[:ポート] だけ。スキームは小文字の http / https のみ。
##       ホストは英数字とハイフンのラベルをドットで連ねたもの（先頭・末尾のハイフン不可。大文字可、そのまま使う）。
##       ポートは数字 1〜5 桁で、整数にして 1〜65535（先頭ゼロ可。00080 は 80）。
##       末尾スラッシュ・パス・クエリ・フラグメント・ユーザー情報・IPv6・アンダースコア・空白類は不可（前後も除かない）。
##   http は allow_insecure が真のときだけ可（https は常に可）。
## 副作用なし: ログは呼び出し側（VersionResponse.to_domain）が reason を見て出す。
class_name MasterBaseUrl
extends RefCounted

## 理由コード（サーバーの reason と同じ 4 つ）
const REASON_INVALID_FORMAT := "invalid_format"
const REASON_INVALID_PORT := "invalid_port"
const REASON_HTTPS_REQUIRED := "https_required"
const REASON_NOT_A_STRING := "not_a_string"

## 形の正規表現。例: https://cdn.example.com / http://localhost:8091 にマッチし、
## https://cdn.example.com/ や https://cdn.example.com\n にはマッチしない。
## 末尾は $ ではなく \z（真の末尾）にする。Godot の RegEx には PCRE の D フラグが無く、$ は末尾の改行の
## 手前にも一致するため、そのまま移すとサーバーが不正にする「末尾が改行の値」が通ってしまう。
## グループ 1 = スキーム、2 = ホスト、3 = ポート（任意）。
## ホストのラベル長（63 文字）や全体の長さは見ない（サーバーの PublicBaseUrl も見ていない。サーバーが強化したら同時に直す）。
const PATTERN := (
	"^(https?)://"
	+ "([A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*)"
	+ "(?::([0-9]{1,5}))?\\z"
)

static var _regex: RegEx = null


## raw を検査する。
## 戻り値: {value: String, reason: String}
##   通った: value = raw、reason = ""
##   未設定（null・空文字）: 両方空（警告の対象ではない）
##   不正: value = ""、reason = 理由コード
## allow_insecure: http を許すか（debug ビルドで真。allow_insecure_default()）。
static func validate(raw: Variant, allow_insecure: bool) -> Dictionary:
	# --- 1. 未設定と型 ---
	if raw == null:
		return _unset()
	if typeof(raw) != TYPE_STRING:
		return _invalid(REASON_NOT_A_STRING)
	var text: String = raw
	if text == "":
		return _unset()

	# --- 2. 形 ---
	if _regex == null:
		_regex = RegEx.create_from_string(PATTERN)
	var found := _regex.search(text)
	# 二重の防御: \z が効かない版でも、一部だけ一致した値（末尾の改行など）を通さない
	if found == null or found.get_string() != text:
		return _invalid(REASON_INVALID_FORMAT)

	# --- 3. ポートの範囲（先頭ゼロは許し、整数にして見る。サーバーの (int) と同じ） ---
	var port := found.get_string(3)
	if port != "" and (int(port) < 1 or int(port) > 65535):
		return _invalid(REASON_INVALID_PORT)

	# --- 4. スキーム（http は開発用のときだけ） ---
	if found.get_string(1) != "https" and not allow_insecure:
		return _invalid(REASON_HTTPS_REQUIRED)
	return {"value": text, "reason": ""}


## http を許すか。debug ビルド（エディタ・debug の書き出し）で真、release で偽。
## 製品ビルドを確実に https のみにするため（client_design.md 4-3）。
## 定義は core の TransportPolicy に 1 つだけ置く（release-transport-security 設計 2-1。挙動は同じ）。
static func allow_insecure_default() -> bool:
	return TransportPolicy.allow_insecure_default()


static func _unset() -> Dictionary:
	return {"value": "", "reason": ""}


static func _invalid(reason: String) -> Dictionary:
	return {"value": "", "reason": reason}
