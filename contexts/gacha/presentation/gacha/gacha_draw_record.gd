## draw の結果の写し（録画ドライバー debug/e2e_gacha_driver.gd が読む。画面の動きには使わない）。
##
## 形: {ok: bool, error: String（失敗のとき。error_code か種別の名前）, prizes: "type:id:amount,..."}。
## 冪等キーなど秘密は入れない。
class_name GachaDrawRecord
extends RefCounted


static func build(result: DrawGachaResult) -> Dictionary:
	var prizes: Array[String] = []
	for prize in result.prizes:
		prizes.append("%s:%s:%d" % [prize.content_type, prize.content_mst_id, prize.amount])
	var error_text := ""
	if not result.ok:
		var error := result.error
		error_text = (
			str(error.error_code)
			if error.error_code >= 0
			else AppError.Kind.keys()[error.kind].to_lower()
		)
	return {"ok": result.ok, "error": error_text, "prizes": ",".join(prizes)}
