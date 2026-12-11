## 起きたことを伝えるだけのシグナルの置き場（オートロード EventBus。architecture.md 3 節）。
##
## 目的: コンテキスト・master_data が互いを参照せずに通知し合う（サーバーの Dispatcher に相当）。
## 注意:
##   - class_name を付けない。オートロード名と同じ class_name は Godot 4 で
##     "Class hides an autoload singleton" になる（依存チェック L1）。
##   - project.godot の [autoload] に登録済み（依存チェック D2 は、登録されたオートロードだけ Node 継承を
##     許すため、core/domain に置くこのファイルは登録が要る）。AppContext の登録と、受け手の接続は第 2 段。
##   - core/data（ApiClient）・contexts の data（ReverbClient）のシグナルを載せるときは AppContext が
##     中継する（data 層はオートロード名を参照できないため。依存チェック A1）。受け手の登録は
##     AppContext（と、必要な presenter・Toast）。
extends Node

## refresh に失敗してセッションを破棄したとき。受け手: auth（トークン）・player・login。
## master_data は受けない（マスターは端末のもので、アカウントに依存しない）
@warning_ignore("unused_signal")
signal session_expired

## 起動後にサーバーのマスターが更新されたとき（X-Master-Update-Required）。受け手: master_data だけ
@warning_ignore("unused_signal")
signal master_update_required

## トーストを出してほしいとき。出し手: AppContext（ReverbClient の通知を中継する。個人宛・ギルド宛とも）。
## 受け手: Toast（表示だけ）。type はサーバーの通知の種別（アイコンの選択に使う）
@warning_ignore("unused_signal")
signal toast_requested(title: String, body: String, type: String)

## 個人宛の通知を受けたとき（AppContext が toast_requested のあとに出す。ギルド全員宛は出さない。
## 保存されず一覧に出ないため）。type はサーバーの通知の種別。
## 受け手: AppContext（未読ありにする）・HomePresenter（点を付け直す）
@warning_ignore("unused_signal")
signal notification_received(type: String)

## エラーを画面に出した（または出したのと同じ扱いにした）とき。出し手: ErrorView（show_error と announce）。
## anchor はエラー文を出した Label（どの画面で起きたかを辿る手がかり）。伝えるだけで、受け手が無ければ何も起きない
@warning_ignore("unused_signal")
signal app_error_shown(error: AppError, anchor: Node)
