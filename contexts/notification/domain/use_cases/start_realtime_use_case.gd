## リアルタイム通知（Reverb）の購読を始める UseCase（client-architecture 設計 2-3）。
##
## 目的: タイトルの完了時に、プレイヤー ID とアクセストークンを取り出して購読を始める。
##       presenter が ID・トークン・接続先を集めて Toast へ渡していたのを、ここへ移した。
## 流れ（handle）: GetPlayerIdUseCase・GetAccessTokenUseCase（公開 UseCase）から値を取り、契約の start を呼ぶ。
## 注意: 接続できなくても画面の進行には影響しない（ReverbClient が再接続を試みるだけ）。
class_name StartRealtimeUseCase
extends RefCounted

var _repository: NotificationRealtimeRepository
var _get_player_id: GetPlayerIdUseCase
var _get_access_token: GetAccessTokenUseCase


func _init(
	repository: NotificationRealtimeRepository,
	get_player_id: GetPlayerIdUseCase,
	get_access_token: GetAccessTokenUseCase
) -> void:
	_repository = repository
	_get_player_id = get_player_id
	_get_access_token = get_access_token


func handle() -> void:
	_repository.start(_get_player_id.handle(), _get_access_token.handle())
