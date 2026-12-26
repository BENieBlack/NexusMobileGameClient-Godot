## GachaRateView（rate → %）と GachaDrawAvailability（引けるかの表示専用の計算）の単体テスト。
extends GdUnitTestSuite


## 前提: rate（1/10000）が 300・50・1000・10000。操作: format。期待: 3%・0.5%・10%・100%（換算だけ）。
func test_rate_converts_to_percent() -> void:
	assert_str(GachaRateView.format(300)).is_equal("3%")
	assert_str(GachaRateView.format(50)).is_equal("0.5%")
	assert_str(GachaRateView.format(1000)).is_equal("10%")
	assert_str(GachaRateView.format(10000)).is_equal("100%")
	assert_str(GachaRateView.format(0)).is_equal("0%")


## 前提: 小数 2 桁以下の rate。操作: format。期待: 小数 1 桁へ四捨五入（333 → 3.3%・335 → 3.4%・1 → 0%・5 → 0.1%）。
func test_rate_rounds_to_one_decimal() -> void:
	assert_str(GachaRateView.format(333)).is_equal("3.3%")
	assert_str(GachaRateView.format(335)).is_equal("3.4%")
	assert_str(GachaRateView.format(1)).is_equal("0%")
	assert_str(GachaRateView.format(5)).is_equal("0.1%")
	assert_int(GachaRateView.percent_x10(9999)).is_equal(1000)


## 前提: 丸めで合計が 100 からずれる率（3333・3333・3334）。操作: 各 format。期待: 補正せずそのまま（33.3% 33.3% 33.3%）。
func test_rounding_is_not_corrected_to_sum_100() -> void:
	assert_str(GachaRateView.format(3333)).is_equal("33.3%")
	assert_str(GachaRateView.format(3334)).is_equal("33.3%")


## 前提: 所持 150・消費 150 と 151。操作: is_short_of_cost。期待: 同じ量は足りる、1 少ないと足りない。
func test_short_of_cost() -> void:
	assert_bool(GachaDrawAvailability.is_short_of_cost(150, 150)).is_false()
	assert_bool(GachaDrawAvailability.is_short_of_cost(150, 151)).is_true()
	assert_bool(GachaDrawAvailability.is_short_of_cost(0, 0)).is_false()


## 前提: 上限 10。操作: exceeds_daily_limit。
## 期待: 残り 1 回（9 回引いた）で 10 連は超える・1 回は超えない。残り 10 回（0 回）で 10 連は通る。上限 0 は無制限。
func test_daily_limit_formula_matches_server() -> void:
	assert_bool(GachaDrawAvailability.exceeds_daily_limit(10, 9, 10)).is_true()
	assert_bool(GachaDrawAvailability.exceeds_daily_limit(10, 9, 1)).is_false()
	assert_bool(GachaDrawAvailability.exceeds_daily_limit(10, 0, 10)).is_false()
	assert_bool(GachaDrawAvailability.exceeds_daily_limit(10, 10, 1)).is_true()
	assert_bool(GachaDrawAvailability.exceeds_daily_limit(0, 9999, 10)).is_false()


## 前提: 理由が重なる場合（消費の行なし・上限超え・足りない）。操作: evaluate。
## 期待: 行なし > 上限 > 足りない の順で、どれも無ければ NONE。
func test_evaluate_priority() -> void:
	var none := GachaBlockReason.Reason.NONE
	assert_int(GachaDrawAvailability.evaluate(true, 150, 150, 0, 0, 10)).is_equal(none)
	assert_int(GachaDrawAvailability.evaluate(true, 0, 150, 0, 0, 10)).is_equal(
		GachaBlockReason.Reason.SHORT_OF_COST
	)
	assert_int(GachaDrawAvailability.evaluate(true, 0, 150, 10, 9, 10)).is_equal(
		GachaBlockReason.Reason.DAILY_LIMIT
	)
	assert_int(GachaDrawAvailability.evaluate(false, 999, 1, 10, 9, 10)).is_equal(
		GachaBlockReason.Reason.NO_COST_MASTER
	)
