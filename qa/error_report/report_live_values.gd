## 実行中のアプリから読む値（M1 の既知の秘密値・プレイヤー ID）。QaErrorReporter から切り出した（400 行以下のため）。
##
## 型名は書かず、AppContext の debug_* をオートロード名で呼んで文字列だけを使う（設計 3-4 の意図した例外）。
class_name ReportLiveValues
extends RefCounted


## M1 の既知の秘密値（現在のトークン・端末 ID と webhook の URL）。空文字は含めない
static func known_secrets(webhook_url: String) -> PackedStringArray:
	var secrets := PackedStringArray()
	if webhook_url != "":
		secrets.append(webhook_url)
	var tokens: Object = AppContext.debug_auth_token_repository()
	if tokens != null:
		for method in ["access_token", "refresh_token", "device_id"]:
			secrets.append(str(tokens.call(method)))
	return secrets


## プレイヤー ID（取れなければ空）。M2 で照合できる形に伏せる前の値
static func player_id() -> String:
	var state: Object = AppContext.debug_player_state()
	if state == null:
		return ""
	var player: Variant = state.get("sys_player")
	if player == null or not (player is Object):
		return ""
	return str((player as Object).get("my_id"))
