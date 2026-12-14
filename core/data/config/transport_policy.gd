## 製品ビルドの通信の安全（https / wss のみ）を判定する純粋関数（release-transport-security 設計 2-1）。
##
## 目的: 「製品は https / wss だけ」の定義を 1 か所（ここ）に置く。ApiClient の送信前と ReverbClient の
##       接続前・チャンネル認証前が、同じ規則で URL のスキームを見る。master_data の MasterBaseUrl も
##       allow_insecure_default() をここから呼ぶ（master_data → core は許可。core は master_data に依存しない）。
## 規則:
##   - https / wss は常に可。http / ws は allow_insecure が真のとき（debug ビルド）だけ可
##   - スキームは小文字の完全一致（大文字・前後の空白・スキーム無し・ftp:// などは不可）。ホストは空でないこと
##   - localhost・127.0.0.1 も特別扱いしない（製品では localhost でも https が要る）
## 見るのは「スキームと空でないホスト」だけ。形の細部（パス・ポート）は見ない。
## 副作用なし。理由コードとメッセージに URL の値を含めない（値を画面・ログに出さないため）。
class_name TransportPolicy
extends RefCounted

## 理由コード（空文字 = 通る）
const REASON_NONE := ""
## http / ws を許さない場面での http / ws
const REASON_INSECURE_SCHEME := "insecure_scheme"
## スキームが https / wss（debug は http / ws も）のどれでもない、ホストが空、など
const REASON_INVALID_URL := "invalid_url"

const _SECURE_SCHEMES := ["https", "wss"]
const _INSECURE_SCHEMES := ["http", "ws"]


## http / ws を許すか。debug ビルド（エディタ・debug の書き出し・ヘッドレス）で真、release で偽。
## 「製品は https のみ」の定義の唯一の場所（MasterBaseUrl.allow_insecure_default() もこれを呼ぶ）。
## debug ビルドかどうかの判定そのものは core/domain/debug_build.gd の DebugBuild.is_debug()
## （OS.is_debug_build() を返す状態なしの純粋関数）に委ね、他の層（core/presentation の
## ErrorMessages）と同じ判定を共有する（複製しない）。
static func allow_insecure_default() -> bool:
	return DebugBuild.is_debug()


## url を検査する。通れば REASON_NONE、通らなければ理由コード。
static func check(url: String, allow_insecure: bool) -> String:
	var scheme_end := url.find("://")
	if scheme_end <= 0:
		return REASON_INVALID_URL
	var scheme := url.substr(0, scheme_end)
	var authority := url.substr(scheme_end + 3)
	var host_end := authority.length()
	for terminator in ["/", "?", "#"]:
		var position := authority.find(terminator)
		if position >= 0 and position < host_end:
			host_end = position
	var host_part := authority.substr(0, host_end)
	if scheme in _SECURE_SCHEMES:
		return REASON_NONE if _has_host(host_part) else REASON_INVALID_URL
	if scheme in _INSECURE_SCHEMES:
		if not _has_host(host_part):
			return REASON_INVALID_URL
		return REASON_NONE if allow_insecure else REASON_INSECURE_SCHEME
	return REASON_INVALID_URL


## url が通るか（check の真偽版）。
static func is_allowed(url: String, allow_insecure: bool) -> bool:
	return check(url, allow_insecure) == REASON_NONE


## 利用者に出す文言（理由によらず同じ。URL の値は含めない）。
## 翻訳: client-localization（client_design.md 6 節 PR12）で tr() に移行した。この static func から
## `tr()`（`Object.tr()`）は呼べない（settings_text.gd の docstring 参照）ため、他の data 層の静的な
## 文言（master_data_api_repository.gd）と同じく `TranslationServer.translate(key)` を使う。
static func message_for(_reason: String) -> String:
	return TranslationServer.translate("error.insecure_transport")


## authority（ユーザー情報・ポートを含む）に、空でないホストがあるか。
## 空・ポートだけ（:8080）・空白類を含むものは不可。
static func _has_host(authority: String) -> bool:
	if authority == "" or authority != authority.strip_edges() or " " in authority:
		return false
	var host := authority.substr(authority.rfind("@") + 1)
	var colon := host.rfind(":")
	if colon >= 0:
		host = host.substr(0, colon)
	return host != ""
