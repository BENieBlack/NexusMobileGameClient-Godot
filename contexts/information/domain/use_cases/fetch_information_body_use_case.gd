## お知らせの本文（HTML）を取得する UseCase。開くたびに取得する（キャッシュしない）。
##
## 失敗は握りつぶさず、結果の error をそのまま返す。GET の静的ファイルなので冪等キーは付けない。
class_name FetchInformationBodyUseCase
extends RefCounted

var _body_repository: InformationBodyRepository


func _init(body_repository: InformationBodyRepository) -> void:
	_body_repository = body_repository


func handle(url: String) -> FetchInformationBodyResult:
	return await _body_repository.fetch_body(url)
