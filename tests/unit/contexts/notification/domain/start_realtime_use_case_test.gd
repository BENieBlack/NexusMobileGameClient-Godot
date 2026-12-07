## StartRealtimeUseCase の単体テスト: プレイヤー ID とアクセストークンを公開 UseCase から取り、契約の start へ渡す。
extends GdUnitTestSuite


## 前提: login 済み（my_id = p1）でトークン保存済み。操作: handle。
## 期待: 契約の start が 1 回呼ばれ、プレイヤー ID とアクセストークンが渡る。stop は呼ばない。
func test_handle_starts_with_player_id_and_access_token() -> void:
	var players := LocalPlayerRepository.new()
	ApplyLoginDataUseCase.new(players).handle(
		PlayerFixtures.snapshot({"sys_player": {"my_id": "p1"}})
	)
	var tokens := FakeApiClient.FakeAuth.new("acc", "ref")
	var realtime := FakeNotificationRepositories.FakeRealtime.new()
	var use_case := StartRealtimeUseCase.new(
		realtime, GetPlayerIdUseCase.new(players), GetAccessTokenUseCase.new(tokens)
	)

	use_case.handle()

	assert_array(realtime.starts).is_equal([["p1", "acc"]])
	assert_int(realtime.stops).is_equal(0)


## 前提: 未ログイン（ID もトークンも空）。操作: handle。期待: 空文字のまま start を呼ぶ（判断は実装側。旧と同じ）。
func test_handle_passes_empty_values_when_not_logged_in() -> void:
	var realtime := FakeNotificationRepositories.FakeRealtime.new()
	var use_case := StartRealtimeUseCase.new(
		realtime,
		GetPlayerIdUseCase.new(LocalPlayerRepository.new()),
		GetAccessTokenUseCase.new(FakeApiClient.FakeAuth.new())
	)
	use_case.handle()
	assert_array(realtime.starts).is_equal([["", ""]])
