## VersionResponse の単体テスト（version API の応答 → 型付き。D3: null と欠落を同じに扱う）。
extends GdUnitTestSuite


## 前提: サーバー api.md 2 節の needs_update: true の応答。操作: from_dict → to_domain。
## 期待: needs_update・sys_deploy_id・master.hash・tables が domain の MasterVersion に入る。
func test_parses_full_response() -> void:
	var response := (
		VersionResponse
		. from_dict(
			{
				"needs_update": true,
				"sys_deploy_id": 12,
				"master":
				{
					"hash": "abc",
					"tables":
					{"mst_item": {"hash": "t1", "url": "/masterdata/t1/a.sqlite", "file_size": 3}},
				},
			}
		)
	)
	var version := response.to_domain()
	assert_bool(version.needs_update).is_true()
	assert_int(version.sys_deploy_id).is_equal(12)
	assert_str(version.master_hash).is_equal("abc")
	assert_int(version.tables.size()).is_equal(1)
	var table := version.tables[0]
	assert_str(table.name).is_equal("mst_item")
	assert_str(table.hash).is_equal("t1")
	assert_str(table.url).is_equal("/masterdata/t1/a.sqlite")
	assert_int(table.file_size).is_equal(3)


## 前提: needs_update: false だけの応答 / master が null の応答。操作: from_dict。
## 期待: 例外にならず、既定値（偽・0・空）になる。サーバーは false のとき master を返さないため。
func test_missing_and_null_use_defaults() -> void:
	var only_flag := VersionResponse.from_dict({"needs_update": false})
	assert_bool(only_flag.needs_update).is_false()
	assert_dict(only_flag.tables).is_empty()
	var null_master := VersionResponse.from_dict({"needs_update": true, "master": null})
	assert_str(null_master.master_hash).is_empty()
	assert_dict(null_master.tables).is_empty()
	assert_array(null_master.to_domain().tables).is_empty()


func _response_with_base_url(base_url: Variant) -> VersionResponse:
	return VersionResponse.from_dict(
		{"needs_update": true, "master": {"hash": "h", "base_url": base_url, "tables": {}}}
	)


## 前提: master.base_url が有効な https / ポート付き。操作: to_domain。
## 期待: MasterVersion.master_base_url にそのまま入る（http の可否は MasterBaseUrl のテストで見る）。
func test_valid_base_url_is_kept() -> void:
	(
		assert_str(_response_with_base_url("https://cdn.example.com").to_domain().master_base_url)
		. is_equal("https://cdn.example.com")
	)
	(
		assert_str(
			_response_with_base_url("https://cdn.example.com:8443").to_domain(false).master_base_url
		)
		. is_equal("https://cdn.example.com:8443")
	)


## 前提: キー無し / null / 空文字 / master が null / needs_update が偽。操作: to_domain。
## 期待: すべて空文字（フォールバック）。
func test_unset_base_url_is_empty() -> void:
	(
		assert_str(VersionResponse.from_dict({"master": {"hash": "h"}}).to_domain().master_base_url)
		. is_empty()
	)
	assert_str(_response_with_base_url(null).to_domain().master_base_url).is_empty()
	assert_str(_response_with_base_url("").to_domain().master_base_url).is_empty()
	(
		assert_str(
			(
				VersionResponse
				. from_dict({"needs_update": true, "master": null})
				. to_domain()
				. master_base_url
			)
		)
		. is_empty()
	)
	(
		assert_str(VersionResponse.from_dict({"needs_update": false}).to_domain().master_base_url)
		. is_empty()
	)


## 前提: 不正な値（パスあり・数値・http を許さない設定）。操作: to_domain。
## 期待: 空文字になる（フォールバック）。
func test_invalid_base_url_is_empty() -> void:
	(
		assert_str(_response_with_base_url("https://cdn.example.com/x").to_domain().master_base_url)
		. is_empty()
	)
	assert_str(_response_with_base_url(123).to_domain().master_base_url).is_empty()
	(
		assert_str(
			_response_with_base_url("http://localhost:8091").to_domain(false).master_base_url
		)
		. is_empty()
	)
	(
		assert_str(_response_with_base_url("http://localhost:8091").to_domain(true).master_base_url)
		. is_equal("http://localhost:8091")
	)


## 前提: 応答に asset.base_url が付いている。操作: to_domain で MasterVersion にする。
## 期待: asset.base_url は読まない（MasterVersion に影響しない）。
## push_warning が出ること・本文に値が載らないことは、ここではテストしていない
## （意図して出すログは assert_error(...).is_push_error(...) で検証できるが、本文は戻り値で見る方針）
## （validate が理由コードを返すことは master_base_url_test.gd で見ている。本文はコードレビューで確かめる）。
func test_asset_base_url_is_ignored() -> void:
	var response := (
		VersionResponse
		. from_dict(
			{
				"needs_update": true,
				"master": {"hash": "h", "tables": {}},
				"asset": {"base_url": "https://asset.example.com"},
			}
		)
	)
	assert_str(response.to_domain().master_base_url).is_empty()
	var both := (
		VersionResponse
		. from_dict(
			{
				"needs_update": true,
				"master": {"hash": "h", "base_url": "https://cdn.example.com", "tables": {}},
				"asset": {"base_url": "https://asset.example.com"},
			}
		)
	)
	assert_str(both.to_domain().master_base_url).is_equal("https://cdn.example.com")
