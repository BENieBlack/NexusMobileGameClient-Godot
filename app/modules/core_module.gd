## core の組み立て（端末の時計・背景の月。特定のコンテキストに属さない。client_design.md 2-4）。
##
## 注意: 時計は他のモジュールが使うので、AppContext は ApiClient より前にこのモジュールを作る
##       （SettingsModule〔言語の確定〕の次。client-localization client_design.md 2-5）。
class_name CoreModule
extends RefCounted

var _clock: SystemClock
var _moon_override: MoonOverride
var _get_background_moon_use_case: GetBackgroundMoonUseCase


func build(_shared: ModuleShared) -> void:
	_clock = SystemClock.new()
	# 上書きは e2e だけが設定する
	_moon_override = MoonOverride.new()
	_get_background_moon_use_case = GetBackgroundMoonUseCase.new(
		_clock, SystemTimeZone.new(), _moon_override
	)


## 端末の時計（SystemClock）。他のモジュールが Clock の契約で受け取る。
func clock() -> SystemClock:
	return _clock


## 月の上書き（録画・e2e 用）。
func moon_override() -> MoonOverride:
	return _moon_override


## 背景の月の表示値を作る（画面を開くたびに呼ぶ。保存しない）。
func get_background_moon_use_case() -> GetBackgroundMoonUseCase:
	return _get_background_moon_use_case
