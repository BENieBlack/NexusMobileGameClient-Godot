## ReverbClient のログの種別のテスト（.claude/coding-standards.md「ログ」）。
##
## 目的: 呼び出し側のバグ（endpoint が null・プレイヤー ID が空）は push_error、
##       タイミング次第（接続の識別子が届く前）は push_warning で、どちらも接続・認証しないことを固定する。
extends ReverbResumeSuite


## 前提: endpoint が null。期待: push_error が出て、接続しない。
func test_start_with_null_endpoint_is_push_error() -> void:
	await (
		assert_error(func() -> void: _client.start("p1", "tok", null))
		. is_push_error("[Reverb] Reverb の接続先が渡されていないため接続しません")
	)
	assert_int(_sockets.size()).is_equal(0)


## 前提: プレイヤー ID が空で、接続の識別子はある。期待: push_error が出て、認証を送らない。
func test_authenticate_without_user_id_is_push_error() -> void:
	_client._socket_id = "1.2"
	_client._user_id = ""
	await (
		assert_error(func() -> void: _client._authenticate_channel())
		. is_push_error("[Reverb] プレイヤー ID が未設定のため認証できません")
	)
	assert_int(_auth_posts.size()).is_equal(0)


## 前提: 接続の識別子が空で、プレイヤー ID はある。期待: push_warning が出て、認証を送らない。
func test_authenticate_without_socket_id_is_push_warning() -> void:
	_client._socket_id = ""
	_client._user_id = "p1"
	await (
		assert_error(func() -> void: _client._authenticate_channel())
		. is_push_warning("[Reverb] 接続の識別子が未設定のため認証できません")
	)
	assert_int(_auth_posts.size()).is_equal(0)
