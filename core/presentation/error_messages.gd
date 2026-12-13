## エラー種別ごとの表示文言（client_design.md 1-3 の表）。画面（presenter）が共通で使う。
##
## 目的: どの画面でも同じ失敗が同じ文言で出るように、AppError → 文字列の対応を 1 か所に置く。
##       純粋な関数だけで Node に依存しないので、単体テストで文言を確かめられる。
## 使い方:
##   ErrorMessages.text(error)               表示する文言（メンテナンスはサーバーの title / message / end_at）
##   ErrorMessages.retry_lock_seconds(error) 再試行ボタンを無効にしておく秒数（429 の retry_after。無ければ 0）
##   ErrorMessages.rate_limited_countdown_text(残り秒数) 429 のカウントダウン中の文（ErrorView が毎秒呼ぶ）
## 注意: 文言は設計の既定案（Q3）。BUSINESS の message は本番でマスクされるので補助表示にとどめる。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR3）で tr() に移行した。
##       このクラスは static func だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（`*_text.gd` と同じ理由。settings_text.gd の docstring 参照）。
##       `%d`・`%s` の差し込みは、引数が 1 つだけなので `%` 演算子をそのまま使う（5-1 節の既定案）。
## 本番/非本番の出し分け:
##   方針（人の決定。ADR 0011 (b)・2026-12-13）: 本番では BUSINESS・MAINTENANCE のサーバー message を
##   補助表示せず、クライアント翻訳済みの主文言のみ出す。非本番では引き続き補助表示する。
##   実装手段（この実装時の判断。仮置き。人が決めたのは上の方針までで、判定にどの関数を使うかは
##   決めていない）: 本番判定は core/domain/debug_build.gd の DebugBuild.is_debug()
##   （OS.is_debug_build() を返す状態なしの純粋関数。真 = 非本番・debug ビルド）を呼ぶ。
##   core/data/config/transport_policy.gd の TransportPolicy.allow_insecure_default() も同じ
##   DebugBuild.is_debug() を呼んでおり、「debug ビルドか」の判定を複製しない。presentation は
##   core/data を参照できない（規則 P1）ため TransportPolicy クラス自体は呼ばず、どちらからも
##   参照できる core/domain の DebugBuild を呼ぶ（_show_server_message 参照）。
class_name ErrorMessages
extends RefCounted

## 署名の時刻ずれ（sign_up の 401。本文の error）。端末の時刻を直せば直るので別の文言にする
const SIGNATURE_REQUEST_EXPIRED := "REQUEST_EXPIRED"


## 失敗の種別から、利用者に見せる文言を返す。
## allow_insecure: サーバーの message を補助表示するか（省略時は TransportPolicy.allow_insecure_default()
##   と同じ判定。テストでは true/false を渡して本番・非本番を差し替える。version_response.gd の
##   to_domain(allow_insecure) と同じ DI のパターン）。
static func text(error: AppError, allow_insecure: Variant = null) -> String:
	if error == null:
		return TranslationServer.translate("error.generic")
	match error.kind:
		AppError.Kind.NETWORK:
			return TranslationServer.translate("error.network")
		AppError.Kind.MAINTENANCE:
			return _maintenance_text(error.maintenance, allow_insecure)
		AppError.Kind.SERVER_BUSY:
			return TranslationServer.translate("error.server_busy")
		AppError.Kind.RATE_LIMITED:
			# retry_after が無い（0 以下）ときは数えないので、秒数なしの文（カウントダウンの 0 の文とは別）
			if error.retry_after > 0:
				return rate_limited_countdown_text(error.retry_after)
			return TranslationServer.translate("error.rate_limited")
		AppError.Kind.CONFLICT:
			return TranslationServer.translate("error.conflict")
		AppError.Kind.BUSINESS:
			return _business_text(error, allow_insecure)
		AppError.Kind.SESSION_EXPIRED:
			return TranslationServer.translate("error.session_expired")
		AppError.Kind.VALIDATION:
			return TranslationServer.translate("error.validation")
		AppError.Kind.PARSE:
			return TranslationServer.translate("error.parse_failed")
		AppError.Kind.SIGNATURE:
			if error.error_name == SIGNATURE_REQUEST_EXPIRED:
				return TranslationServer.translate("error.signature_time_skew")
			return TranslationServer.translate("error.signature_generic")
		AppError.Kind.LOCAL:
			return (
				error.message
				if error.message != ""
				else TranslationServer.translate("error.local_generic")
			)
		_:
			return _server_error_text(error)


## 再試行ボタンを無効にしておく秒数。429 の retry_after だけが対象で、他は即座に押せる（0）。
## 自動で再送しない（レート制限を悪化させない）ので、押せる時刻を知らせるだけ。
static func retry_lock_seconds(error: AppError) -> int:
	if error != null and error.kind == AppError.Kind.RATE_LIMITED:
		return maxi(error.retry_after, 0)
	return 0


static func _maintenance_text(maintenance: Dictionary, allow_insecure: Variant = null) -> String:
	var show_server_message := _show_server_message(allow_insecure)
	var title := str(maintenance.get("title", ""))
	var message := str(maintenance.get("message", ""))
	var end_at: Variant = maintenance.get("end_at", null)
	var lines: Array[String] = []
	if title != "":
		lines.append(title)
	# message は補助表示（本番では出さない。クラス冒頭の「本番/非本番の出し分け」参照）
	if message != "" and show_server_message:
		lines.append(message)
	# end_at は null のことがある（終了未定）。あるときだけ終了予定を足す
	if end_at != null and str(end_at) != "":
		lines.append(TranslationServer.translate("error.maintenance_end_at") % str(end_at))
	if lines.is_empty():
		return TranslationServer.translate("error.maintenance_default")
	return "\n".join(lines)


## 429 のカウントダウンの文。remaining 秒が正なら「あと約 N 秒後に」、0 以下は待ち終わりの文。
## 表示を毎秒更新するのは ErrorView。ここは残り秒数から文を作るだけの純粋関数。
static func rate_limited_countdown_text(remaining: int) -> String:
	if remaining > 0:
		return TranslationServer.translate("error.rate_limited_with_seconds") % remaining
	return TranslationServer.translate("error.rate_limited_done")


static func _business_text(error: AppError, allow_insecure: Variant = null) -> String:
	var text := TranslationServer.translate("error.business_code") % error.error_code
	# message は補助表示（本番では出さない。クラス冒頭の「本番/非本番の出し分け」参照）
	if error.message != "" and _show_server_message(allow_insecure):
		text += "\n" + error.message
	return text


static func _server_error_text(error: AppError) -> String:
	if error.error_code >= 0:
		return TranslationServer.translate("error.server_code") % error.error_code
	return TranslationServer.translate("error.server_generic")


## サーバーの message（BUSINESS・MAINTENANCE）を補助表示するか。
## allow_insecure が null（省略）なら core/domain/debug_build.gd の DebugBuild.is_debug() で判定する
## （真 = debug ビルド = 非本番 = 表示する）。これは core/data/config/transport_policy.gd の
## TransportPolicy.allow_insecure_default() と同じ DebugBuild.is_debug() を呼ぶ形で、判定を複製しない
## （presentation は core/data を参照できない〔規則 P1〕ため、TransportPolicy クラス自体は呼ばない）。
## テストは allow_insecure に true/false を渡して本番・非本番を差し替える。
static func _show_server_message(allow_insecure: Variant = null) -> bool:
	return DebugBuild.is_debug() if allow_insecure == null else allow_insecure
