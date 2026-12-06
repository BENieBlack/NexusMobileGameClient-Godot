## 起きたことを伝えるだけのシグナルの置き場（オートロード EventBus。architecture.md 3 節）。
##
## 目的: コンテキスト・master_data が互いを参照せずに通知し合う（サーバーの Dispatcher に相当）。
## 注意:
##   - class_name を付けない。オートロード名と同じ class_name は Godot 4 で
##     "Class hides an autoload singleton" になる（依存チェック L1）。
##   - project.godot の [autoload] に登録済み（依存チェック D2 は、登録されたオートロードだけ Node 継承を
##     許すため、core/domain に置くこのファイルは登録が要る）。AppContext の登録と、受け手の接続は第 2 段。
##   - core/data（ApiClient）のシグナルを載せるときは AppContext が中継する（core/data は
##     オートロード名を参照できないため。依存チェック A1）。Toast（core/presentation）は
##     オートロード名の参照が許されるので直接出す。受け手の登録は AppContext（と、必要な presenter）。
extends Node

## refresh に失敗してセッションを破棄したとき。受け手: auth（トークン）・player・login。
## master_data は受けない（マスターは端末のもので、アカウントに依存しない）
@warning_ignore("unused_signal")
signal session_expired

## 起動後にサーバーのマスターが更新されたとき（X-Master-Update-Required）。受け手: master_data だけ
@warning_ignore("unused_signal")
signal master_update_required

## 個人宛の通知をトーストとして受けたとき（Toast が出す。ギルド全員宛は出さない。保存されず一覧に出ないため）。
## type はサーバーの通知の種別。受け手: AppContext（未読ありにする）・HomePresenter（点を付け直す）
@warning_ignore("unused_signal")
signal notification_received(type: String)
