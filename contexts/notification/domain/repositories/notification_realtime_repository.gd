## リアルタイム通知（Reverb）の購読の契約（client-architecture 設計 2-3）。
##
## 目的: 通知を受け取り始める・止めるを、UseCase から呼べる形にする。テストで偽物に差し替えるための契約。
##       届いた通知は、この契約の戻り値ではなくシグナル（実装が持つ ReverbClient → AppContext の中継）で出る。
## メソッド名: connect・disconnect は Object の既存メソッドと衝突する（GDScript では上書きできない）ので、
##       start・stop にする。
## 実装: contexts/notification/data/repositories/notification_realtime_api_repository.gd。
class_name NotificationRealtimeRepository
extends RefCounted


## 購読を始める（login 成功後に 1 回。user_id はチャンネル名に、access_token は認証の Bearer に使う）。
func start(_user_id: String, _access_token: String) -> void:
	push_error("未実装: NotificationRealtimeRepository.start")


## 購読を止める（切断する。再接続もしない。セッション切れで呼ぶ）。
func stop() -> void:
	push_error("未実装: NotificationRealtimeRepository.stop")


## チャンネル認証に使うアクセストークンを、最新のものに差し替える（画面復帰の再開の前に呼ぶ）。
func update_access_token(_access_token: String) -> void:
	push_error("未実装: NotificationRealtimeRepository.update_access_token")
