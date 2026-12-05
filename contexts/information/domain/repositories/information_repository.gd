## お知らせ一覧の保持先の契約（メモリのみ）。
##
## 目的: login の応答・取り直しの結果を、画面とホームのバッジが読むまで持つ。
## 実装: contexts/information/data/repositories/local_information_repository.gd。
class_name InformationRepository
extends RefCounted


## 一覧で置き換える（全量。サーバーの順のまま。0 件でも置き換える）。
func replace(_items: Array[InformationItem]) -> void:
	push_error("未実装: InformationRepository.replace")


## 保持している一覧。ログイン前・破棄後は空。
func list() -> Array[InformationItem]:
	push_error("未実装: InformationRepository.list")
	return []


## 保持を空にする（セッション切れのとき）。
func clear() -> void:
	push_error("未実装: InformationRepository.clear")
