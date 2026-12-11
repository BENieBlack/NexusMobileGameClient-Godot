## 通知の数値の置き場（client_design 3-2・5-5・6-2・8-2）。
##
## Slack の仕様で決まる値は MAX_TEXT_CHARS だけで、残りはこの設計の仮置き（P-13・P-14）。
## 値を変えるときはここだけを直す（テストは定数を参照するので、値に依存しない）。
class_name ReportLimits
extends RefCounted

## 投稿の本文（Slack の text）の上限（文字数）。
## 出典: Slack 公式 docs.slack.dev の chat.postMessage（text の推奨上限は 4,000 文字）。
## 数え方は「文字」（バイトではない）。String.length() は文字数（Unicode のコードポイント）を返す。
## 上限を超えても投稿は試みる設計（5-5。概要は切り詰めない）が、上限内に収めるのが既定。
const MAX_TEXT_CHARS := 4000

## webhook への送信のタイムアウト（秒。仮置き）。ApiClient の 15 秒より短くしたのは、
## 通知のために利用者を待たせないため。Slack の仕様ではない（6-2）。
const POST_TIMEOUT_SEC := 10.0

## 「Slack に通知」を押せなくする秒数（仮置き。8-2）。投稿の試行が終わった時点から数える
const THROTTLE_SEC := 30

## Logger から積むキューの長さの上限と、1 フレームに処理する数の上限（仮置き。4-2）。
## エラーが毎フレーム出る場合の保護で、超えた分は捨てる
const QUEUE_MAX := 20
const PER_FRAME_MAX := 5

## 同じ指紋のエラーを、キューから取り出した時点から出さない秒数（仮置き。4-2 ⑤）
const FINGERPRINT_SUPPRESS_SEC := 10

## 失敗したリクエストの観測を保持する件数（仮置き。古いものから捨てる。4-4）
const OBSERVATION_KEEP := 8
