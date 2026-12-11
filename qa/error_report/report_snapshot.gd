## マスク前の材料の値（client_design 3-2・5 節）。**生の値を持つのはこの型だけ**。
##
## 流れ: QaErrorReporter が、エラーが起きた時点の材料をこの型に詰める → ReportMasker が MaskedReport に直す
## → ReportBuilder が投稿の文字列にする。この型の値を、ログ・ファイル・投稿に直接出さない。
## リクエストの項目は、観測した時点で RequestAllowlist にかけて選別済みのものだけを入れる
## （秘密を含む生のヘッダー全体をここへ持ち込まない。4-4）。
## **フィールドを足したら MaskedReport にも同じ名前で足す**（ReportMasker が反射で全フィールドを写す。
## 単体テストが、全フィールドにマスクが効くことと MaskedReport に同名があることを確かめる）。
## 空の文字列は「取れなかった」を表し、ReportBuilder が「取得できず」と書く。
class_name ReportSnapshot
extends RefCounted

## 発生元（A: AppError / B: 実行時エラー・push_error）
var source: ReportSource.Value = ReportSource.Value.APP_ERROR
## 種別の名前。A は AppError.Kind の名前（例 SERVER_ERROR）、B は発生元に応じた名前
var kind: String = ""
## AppError.error_code。無ければ -1
var error_code: int = -1
## 利用者向けでなく開発者向けの文言（AppError.message・ログの本文）
var message: String = ""

## 発生した画面（scene_file_path。無ければ unknown）
var screen: String = ""
## 操作。A は「メソッド パス」（クエリなし）、B は「関数 file:line」。取れなければ空
var operation: String = ""

## 環境情報（ReportEnvironment の値）
var app_version: String = ""
var build: String = ""
var godot_version: String = ""
var os_name: String = ""
var model: String = ""
var occurred_at_utc: String = ""

## プレイヤー ID（照合できる形に伏せる前の値。M2）
var player_id: String = ""

## データ不整合の手がかり（5-6。取れたときだけ。空なら節を出さない）
var inconsistency_hint: String = ""

## 失敗したリクエストと対応が付いたか。false なら「対応なし」とだけ書く（download() の失敗など）
var has_request: bool = false
## HTTP ステータス。無ければ -1
var http_status: int = -1
## RequestAllowlist に登録された API か。false なら「未登録の API です」とだけ書き、ヘッダー・本文を出さない
var request_registered: bool = false
var request_method: String = ""
## クエリを除いたパス（例 /mailbox/receive）
var request_endpoint: String = ""
## 許可したヘッダー {名前: 値}、許可したクエリ {名前: 値}、許可した本文（入れ子の辞書。値は文字列・数値・真偽）
var request_headers: Dictionary = {}
var request_query: Dictionary = {}
var request_body: Dictionary = {}

## スタックトレース（取れた形のまま。無ければ空）
var stack_trace: String = ""
