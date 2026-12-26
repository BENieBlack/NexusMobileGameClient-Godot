## LoginUseCase の単体テスト。偽の login API で、結果の取り込み（player・ログインボーナス）、
## 失敗時に何も書き換えないこと、冪等キーの扱いを確かめる。
extends GdUnitTestSuite

var _login: FakeLoginRepositories.FakeLogin
var _bonuses: LocalLoginBonusStateRepository
var _player: LocalPlayerRepository
var _information: LocalInformationRepository
var _gacha: LocalGachaStateRepository
var _use_case: LoginUseCase


func before_test() -> void:
	_login = FakeLoginRepositories.FakeLogin.new()
	_bonuses = LocalLoginBonusStateRepository.new()
	_player = LocalPlayerRepository.new()
	_information = LocalInformationRepository.new()
	_gacha = LocalGachaStateRepository.new()
	_use_case = LoginUseCase.new(
		_login,
		_bonuses,
		ApplyLoginDataUseCase.new(_player),
		ApplyLoginInformationUseCase.new(_information, FakeInformationRepositories.FakeRead.new()),
		ApplyLoginGachaUseCase.new(_gacha)
	)


func _player_of(my_id: String) -> PlayerSnapshot:
	return PlayerFixtures.snapshot({"sys_player": {"my_id": my_id}})


## 前提: 成功の結果（プレイヤー・所持データ・ログインボーナス 1 件）。操作: handle("k")。
## 期待: player に反映され、ログインボーナスが login の Repository に入り、指定した冪等キーで送る。
func test_success_applies_player_and_bonuses() -> void:
	var bonus := LoginBonus.new("u", "gold", "gold", 100)
	var bonuses: Array[LoginBonus] = [bonus]
	var player := PlayerFixtures.snapshot(
		{"sys_player": {"my_id": "abc"}, "trx_wallet_list": [{"mst_item_id": "gold"}]}
	)
	_login.result = LoginDataResult.new(null, player, bonuses)
	var result := await _use_case.handle("k")

	assert_bool(result.ok).is_true()
	assert_array(_login.keys).contains_exactly(["k"])
	assert_str(_player.current().user_id()).is_equal("abc")
	assert_int(_player.current().wallets.size()).is_equal(1)
	assert_int(_bonuses.list().size()).is_equal(1)


## 前提: 付与の無い日（ログインボーナスが空の成功）。期待: 前回の受取を残さず、空に置き換える。
func test_empty_bonus_replaces_previous() -> void:
	var old: Array[LoginBonus] = [LoginBonus.new("old")]
	_bonuses.replace(old)
	_login.result = LoginDataResult.new(
		null, PlayerFixtures.snapshot({"sys_player": {"my_id": "abc"}})
	)
	await _use_case.handle("k")
	assert_array(_bonuses.list()).is_empty()


## 前提: 失敗の結果（BUSINESS）。期待: その AppError を返し、player・ログインボーナスは書き換えない
## （失敗したのに古い状態を中途半端に壊さない。login が成功するまで先へ進ませない。D4）。
func test_failure_returns_error_and_keeps_state() -> void:
	var old: Array[LoginBonus] = [LoginBonus.new("old")]
	_bonuses.replace(old)
	var error := AppError.new(AppError.Kind.BUSINESS)
	error.error_code = 99999
	_login.result = LoginDataResult.new(error)

	var result := await _use_case.handle("k")

	assert_bool(result.ok).is_false()
	assert_int(result.error.error_code).is_equal(99999)
	assert_bool(_player.current().is_empty()).is_true()
	assert_int(_bonuses.list().size()).is_equal(1)


## 前提: 冪等キーを渡さない。期待: キー無しで送らず、新しく作った UUID を付ける（D6）。
func test_empty_key_is_generated() -> void:
	await _use_case.handle()
	assert_int(_login.keys.size()).is_equal(1)
	assert_str(_login.keys[0]).has_length(36)


## 前提: 段の進捗つきの成功の結果。期待: login の Repository に段の進捗が置かれる。
## 失敗した login では前回の段の進捗を壊さない。
func test_success_replaces_calendars_and_failure_keeps_them() -> void:
	var calendars := LoginBonusCalendars.new(LoginBonusCalendar.new("lb1", 2, true, true))
	_login.result = LoginDataResult.new(null, _player_of("a"), [], calendars)
	await _use_case.handle("k")
	assert_str(_bonuses.calendars().normal.mst_id).is_equal("lb1")
	assert_object(_bonuses.calendars().vip).is_null()

	_login.result = LoginDataResult.new(AppError.new(AppError.Kind.NETWORK))
	await _use_case.handle("k")
	assert_str(_bonuses.calendars().normal.mst_id).is_equal("lb1")

	# 旧サーバー（新キー無し）の成功では、前回の段を残さず空にする。clear でも空になる
	_login.result = LoginDataResult.new(null, _player_of("a"))
	await _use_case.handle("k")
	assert_bool(_bonuses.calendars().has_any()).is_false()
	_bonuses.replace_calendars(calendars)
	_bonuses.clear()
	assert_bool(_bonuses.calendars().has_any()).is_false()


## 前提: お知らせの一覧つきの成功の結果。期待: information の公開 UseCase に渡り、メモリに置かれる。
func test_success_passes_information_list() -> void:
	var rows: Array[SysInformation] = [SysInformation.new(4, "a")]
	_login.result = LoginDataResult.new(null, _player_of("a"), [], null, rows)
	await _use_case.handle("k")
	assert_int(_information.list().size()).is_equal(1)
	assert_int(_information.list()[0].id).is_equal(4)


## 前提: 一覧の無い成功の結果（旧サーバー・読み取り失敗）。期待: 前回の一覧を残さず空に置き換える。
func test_success_without_information_list_clears_memory() -> void:
	var old: Array[SysInformation] = [SysInformation.new(1)]
	_information.replace(old)
	_login.result = LoginDataResult.new(null, _player_of("a"))
	await _use_case.handle("k")
	assert_array(_information.list()).is_empty()


## 前提: 失敗の結果（一覧つき）。期待: information を触らない（古い一覧を中途半端に書き換えない）。
func test_failure_does_not_touch_information() -> void:
	var old: Array[SysInformation] = [SysInformation.new(1)]
	_information.replace(old)
	var rows: Array[SysInformation] = [SysInformation.new(9)]
	_login.result = LoginDataResult.new(AppError.new(AppError.Kind.NETWORK), null, [], null, rows)
	await _use_case.handle("k")
	assert_int(_information.list().size()).is_equal(1)
	assert_int(_information.list()[0].id).is_equal(1)


## 前提: ガチャの進行（trx_gacha_list 1 件・daily_reset_at）を持つ成功の結果。操作: handle。
## 期待: gacha の保持へ置き換わる。失敗の結果のときは、前回の保持を書き換えない。
func test_applies_gacha_only_on_success() -> void:
	var rows: Array[TrxGacha] = [TrxGacha.new("g1", 2, 3, 4)]
	_login.result = LoginDataResult.new(
		null,
		PlayerFixtures.snapshot({"sys_player": {"my_id": "abc"}}),
		[],
		null,
		[],
		rows,
		"2026-12-24T00:00:00+00:00"
	)
	await _use_case.handle("k")
	assert_int(_gacha.list().size()).is_equal(1)
	assert_int(_gacha.find("g1").current_step).is_equal(2)
	assert_str(_gacha.daily_reset_at()).is_equal("2026-12-24T00:00:00+00:00")

	_login.result = LoginDataResult.new(AppError.new(AppError.Kind.NETWORK))
	await _use_case.handle("k")
	assert_int(_gacha.list().size()).is_equal(1)
