## 投稿結果の列挙と、HTTP の結果 → 結果の分類（client_design 6-3）。純粋関数で、通信なしでテストできる。
##
## 入力は HTTPRequest の (result, status)。Slack の応答の本文の形・成功の判定・レート制限のヘッダーは
## 公式未確認なので、本文を読まず、HTTP ステータスだけで分類する。成功は 2xx だけ。
class_name PostOutcome
extends RefCounted

enum Value {
	OK,
	TIMEOUT,
	UNREACHABLE,
	REDIRECTED,
	RATE_LIMITED,
	REJECTED,
	## 送る前の検査（WebhookUrl）に落ちた。通信していない
	INVALID_CONFIG,
}


## (result, status) を結果に分ける。上の行から順に当てる（6-3 の表の順）:
##   1. SUCCESS かつ 2xx → OK
##   2. TIMEOUT → TIMEOUT
##   3. 接続失敗（CANT_CONNECT・CANT_RESOLVE・CONNECTION_ERROR・TLS_HANDSHAKE_ERROR）→ UNREACHABLE
##   4. REDIRECT_LIMIT_REACHED、または 3xx → REDIRECTED（max_redirects = 0 の結果が
##      結果コードか 3xx のどちらで来ても同じに扱う。実測は V-6）
##   5. 429 → RATE_LIMITED
##   6. その他の 4xx・5xx → REJECTED
##   7. それ以外 → UNREACHABLE
static func classify(result: int, status: int) -> Value:
	if result == HTTPRequest.RESULT_SUCCESS and status >= 200 and status < 300:
		return Value.OK
	if result == HTTPRequest.RESULT_TIMEOUT:
		return Value.TIMEOUT
	if (
		result
		in [
			HTTPRequest.RESULT_CANT_CONNECT,
			HTTPRequest.RESULT_CANT_RESOLVE,
			HTTPRequest.RESULT_CONNECTION_ERROR,
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR,
		]
	):
		return Value.UNREACHABLE
	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or (status >= 300 and status < 400):
		return Value.REDIRECTED
	if status == 429:
		return Value.RATE_LIMITED
	if status >= 400 and status < 600:
		return Value.REJECTED
	return Value.UNREACHABLE


## ダイアログの状態ラベルに出す文。URL・秘密・応答の本文は出さない（HTTP の番号だけ）
static func message_of(outcome: Value, status: int = 0) -> String:
	match outcome:
		Value.OK:
			return QaReportText.POST_OK
		Value.TIMEOUT:
			return QaReportText.POST_TIMEOUT
		Value.REDIRECTED:
			return QaReportText.POST_REDIRECTED
		Value.RATE_LIMITED:
			return QaReportText.POST_RATE_LIMITED
		Value.REJECTED:
			return QaReportText.POST_REJECTED % status
		Value.INVALID_CONFIG:
			return QaReportText.POST_INVALID_CONFIG
	return QaReportText.POST_UNREACHABLE


## ログ（push_warning の 1 行）に出す、失敗の種別だけの名前。値は含めない
static func log_name(outcome: Value) -> String:
	return String(Value.keys()[outcome]).to_lower()
