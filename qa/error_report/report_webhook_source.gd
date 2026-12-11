## 通知先（webhook）の値の解決（client_design 7-1）。ClientSecretSource（署名の鍵）に倣う。
##
## 読む順: ① EmbeddedReportWebhook.VALUE（QA の複製に埋め込まれた値）が空でなければそれ
##         ② allow_env（= OS.is_debug_build()。開発の実行だけ）が真なら環境変数 NEXUS_QA_REPORT_WEBHOOK_URL
##         ③ どちらも無ければ ""
## release テンプレートの QA ビルドは環境変数を読まない（モバイルでは使えないことがあり、読む意味が無い。
## 製品に近い挙動を保つ意味もある）。値の前後の空白は加工しない。
## ここは値を返すだけで、使ってよい値かは WebhookUrl の検査が決める。値をログ・画面に出さない（名前は秘密でない）。
class_name ReportWebhookSource
extends RefCounted

## 開発の実行（debug ビルド）で通知先を渡す環境変数の名前。ビルド時に埋め込む側の変数とは別の名前にしてある
## （要件 Q12。ビルド時と実行時を取り違えない）
const ENV_NAME := "NEXUS_QA_REPORT_WEBHOOK_URL"


## 実行時に使う通知先を返す。無ければ ""。
static func read() -> String:
	return resolve(EmbeddedReportWebhook.VALUE, OS.get_environment(ENV_NAME), OS.is_debug_build())


## 環境に触れない純粋関数（テストが全組み合わせを確かめる）。
static func resolve(embedded_value: String, env_value: String, allow_env: bool) -> String:
	if embedded_value != "":
		return embedded_value
	if allow_env:
		return env_value
	return ""
