## お知らせ本文（静的ファイルの HTML）の取得の契約。
##
## 実装: contexts/information/data/repositories/information_body_http_repository.gd。
## 失敗は例外にせず、結果の error（AppError）で返す。
class_name InformationBodyRepository
extends RefCounted


## url（絶対 URL か "/" 始まりの相対パス）から HTML を取得する。
func fetch_body(_url: String) -> FetchInformationBodyResult:
	push_error("未実装: InformationBodyRepository.fetch_body")
	return null
