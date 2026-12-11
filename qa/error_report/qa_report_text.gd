## 通知の固定文字（日本語。client_design 2-3・5-4・6-3）。識別子は英語。
##
## ErrorMessages と同じ「静的な固定文字の置き場」の方針。開発・QA 専用で、利用者向けの多言語化（l10n）の
## 対象にしない。投稿の見出し・項目名（Bot が取り出すもの）は ReportBuilder の定数にあり、ここには置かない。
class_name QaReportText
extends RefCounted

## 値が取れなかったときの表示（投稿は止めない。F15）
const UNAVAILABLE := "取得できず"
## 失敗したリクエストと対応が付かなかった（download() の失敗など）
const NO_REQUEST := "対応なし"
## 許可リストに無い API（ヘッダー・本文は出さない）
const UNREGISTERED_API := "未登録の API です"
## スタックトレースが取れなかった（release テンプレートでは取れない場合がある。4-2）
const STACK_UNAVAILABLE := "取得できず（release テンプレートでは取れない場合があります）"

## 切り詰めの印。%d は省略した文字数・行数
const TRUNCATED_BODY := "…（ボディを %d 文字省略）"
const TRUNCATED_STACK := "…（スタック %d 行を省略）"

## 投稿の結果の文（ダイアログの状態ラベル。URL・秘密は出さない。2-3）
const POST_OK := "通知しました"
const POST_UNREACHABLE := "通信できませんでした"
const POST_TIMEOUT := "時間切れでした"
## %d は HTTP ステータス（秘密ではないので出してよい）
const POST_REJECTED := "通知先が拒否しました（HTTP %d）"
## 429。待ち時間は案内しない（レート制限の仕組みは公式未確認のため、断定しない）
const POST_RATE_LIMITED := "上限に達した可能性があります。しばらくしてからお試しください"
const POST_REDIRECTED := "通知先が転送を要求したため中止しました"
const POST_INVALID_CONFIG := "通知先の設定が正しくありません"

## ダイアログの固定文字（2-3）。ボタンは親指で押せる大きさに実画面で詰める
const DIALOG_TITLE := "想定外のエラー（開発・QA）"
const BUTTON_NOTIFY := "Slack に通知"
const BUTTON_COPY := "全文をコピー"
const BUTTON_CLOSE := "閉じる"
const STATUS_POSTING := "通知しています…"
## 通知先が無いときの状態ラベル（ボタンは出さない。H-18 の仮置き）
const STATUS_NO_WEBHOOK := "通知先が設定されていません"
## %d は残り秒数（回数で数える。8-2）
const STATUS_THROTTLE := "あと %d 秒で通知できます"

## 概要欄の文（B 系統は画面に出ている文が無いので固定の文）。A 系統は ErrorMessages.text(error)
const SUMMARY_SCRIPT_ERROR := "実行時エラーを検出しました"
const SUMMARY_PUSH_ERROR := "エラーログ（push_error）を検出しました"

## --qa-report-trigger で意図して出す push_error の文言（確認用であることを明示する）
const TRIGGER_PUSH_MESSAGE := "QA 通知の確認用に意図して出したエラーです"
