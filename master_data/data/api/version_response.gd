## GET /auth/version の応答を型付きにする（腐敗防止層。client_design.md 4・5 節、サーバー api.md 2 節）。
##
## 目的: 生の Dictionary を domain に渡さない。項目の欠落・null（D3）をここで吸収し、
##       needs_update が偽のときは needs_update と（あれば）maintenance だけという応答の揺れも受ける。
## 項目（サーバー api.md のまま）:
##   needs_update / sys_deploy_id / master.hash / master.base_url
##   master.tables（テーブル名 → {hash, url, file_size}）
## master.base_url は生のまま持ち、to_domain で MasterBaseUrl.validate に通す
## （master-distribution の client_design.md 2-2）。
## maintenance・asset（asset.base_url を含む）は使わない・保持しない（メンテの表示は 503 の本文で行う。
## asset は R23 で形と一緒に設計する）。
class_name VersionResponse
extends RefCounted

var needs_update: bool = false
var sys_deploy_id: int = 0
var master_hash: String = ""
var tables: Dictionary = {}
## master.base_url の生の値（未検査）。キー無し・null は空文字。文字列でない値はそのまま持つ（検査で not_a_string にする）
var master_base_url_raw: Variant = ""


## 応答の JSON（Dictionary）から作る。キー無し・null は既定値（偽・0・空）になる。
static func from_dict(data: Dictionary) -> VersionResponse:
	var response := VersionResponse.new()
	response.needs_update = bool(data.get("needs_update", false))
	response.sys_deploy_id = int(data.get("sys_deploy_id", 0))
	var master := JsonReader.get_dict(data, "master")
	response.master_hash = str(master.get("hash", ""))
	response.tables = JsonReader.get_dict(master, "tables")
	var base_url: Variant = master.get("base_url", null)
	response.master_base_url_raw = "" if base_url == null else base_url
	return response


## domain の MasterVersion に直す。tables の生の辞書は MasterTable の配列に変換する。
## master.base_url は検査して通った値だけを master_base_url に入れる（無い・不正は空文字）。
## 不正のときは push_warning を 1 回出す（理由コードのみ。値は設定ミスで秘密が混ざりうるので出さない）。
## allow_insecure: http の基準 URL を許すか（bool）。
##   null なら MasterBaseUrl.allow_insecure_default()（debug ビルドで真）。
##   テストでは引数で差し替える。
func to_domain(allow_insecure: Variant = null) -> MasterVersion:
	var version := MasterVersion.new()
	version.needs_update = needs_update
	version.sys_deploy_id = sys_deploy_id
	version.master_hash = master_hash
	var insecure: bool = (
		MasterBaseUrl.allow_insecure_default() if allow_insecure == null else allow_insecure
	)
	var check := MasterBaseUrl.validate(master_base_url_raw, insecure)
	version.master_base_url = check["value"]
	# 空文字・null・キー無しは reason も空（未設定）なので警告しない
	if check["reason"] != "":
		push_warning("master.base_url を無視します（理由: %s）。設定値の配信ホストを使います" % check["reason"])
	for table_name: String in tables:
		# テーブルの値が辞書でない（サーバー仕様の変化）ときは、その要素を無視して空の辞書として読む
		var info := JsonReader.get_dict(tables, table_name)
		version.tables.append(
			MasterTable.new(
				table_name,
				str(info.get("hash", "")),
				str(info.get("url", "")),
				int(info.get("file_size", 0))
			)
		)
	return version
