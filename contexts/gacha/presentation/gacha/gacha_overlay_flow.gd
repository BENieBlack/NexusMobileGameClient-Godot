## ガチャ画面の重ねる部品（排出率・候補の選択・結果）の切り替え（gacha client_design.md 1-1・1-3・1-8）。
##
## 目的: gacha_presenter.gd から、3 部品の登録・開閉・通信中のゲートを切り出した。暗幕・排他・戻る操作・ゲートは
##       共通部品 OverlayHost（シーンの Overlay ノード）に任せる。どの部品を何の値で開くかだけを持つ。
## ゲート: 通信中（can_close が偽）の間は、暗幕のタップ・戻る操作で閉じない（結果の取りこぼしと二重実行を防ぐ。G-U5 (c)）。
##   部品の「閉じる」ボタンも request_close を通る（ゲートを見る）。セッション切れだけは close_all で、ゲートを見ずに閉じる。
## 部品: 排出率は FULLSCREEN（暗幕なし。閉じるボタンと戻る操作）、候補の選択・結果は ACTION（暗幕あり）。
class_name GachaOverlayFlow
extends RefCounted

## 候補の「決定」が押された（部品は閉じてから伝える。続きは presenter が draw を送る）
signal candidate_decided(candidate_id: String)

## 重ねている部品
enum Overlay { NONE, RATES, CANDIDATE, RESULT }

const KIND_RATES := &"rates"
const KIND_CANDIDATE := &"candidate"
const KIND_RESULT := &"result"

## 遷移中（その間は部品を開かない・閉じない）。正はここで、ホストの is_leaving へ流す
var is_leaving: bool = false:
	set(value):
		is_leaving = value
		if _host != null:
			_host.is_leaving = value
var overlay_kind: Overlay = Overlay.NONE

var _host: OverlayHost
var _rates: GachaRates
var _candidate: GachaCandidate
var _result: GachaResult
var _can_close: Callable


## root は画面のルート。can_close は「今は閉じてよいか」（通信中でなければ真）を返す Callable。
func setup(root: Node, can_close: Callable) -> void:
	_can_close = can_close
	_host = root.get_node("Overlay")
	_rates = root.get_node("Overlay/Center/RatesPanel")
	_candidate = root.get_node("Overlay/Center/CandidatePanel")
	_result = root.get_node("Overlay/Center/ResultPanel")
	_host.register(KIND_RATES, _rates, OverlayHost.DimType.FULLSCREEN, _gate)
	_host.register(KIND_CANDIDATE, _candidate, OverlayHost.DimType.ACTION, _gate)
	_host.register(KIND_RESULT, _result, OverlayHost.DimType.ACTION, _gate)
	_host.opened.connect(_on_host_opened)
	_host.closed.connect(_on_host_closed)
	_host.is_leaving = is_leaving
	_rates.close_pressed.connect(request_close)
	_result.close_pressed.connect(request_close)
	_candidate.cancelled.connect(request_close)
	_candidate.decided.connect(_on_candidate_decided)


## 排出率を重ねる。
func open_rates(rates: Array[GachaRateRow]) -> bool:
	_rates.show_rates(rates)
	return _host.open(KIND_RATES)


## 候補の選択を重ねる。notice が空でなければ見出しの下に出す（19007 の選び直しの案内）。
func open_candidates(candidates: Array[GachaContentView], notice: String = "") -> bool:
	_candidate.show_candidates(candidates, notice)
	return _host.open(KIND_CANDIDATE)


## 結果を重ねる。
func open_result(views: Array[GachaContentView], next_step: GachaNextStep) -> bool:
	_result.show_result(views, next_step)
	return _host.open(KIND_RESULT)


## 利用者の閉じる操作（部品の「閉じる」「キャンセル」）。ゲートを見て閉じる。
func request_close() -> bool:
	return _host.request_close()


## セッション切れ用: ゲート（通信中）を見ずに閉じる。is_leaving を立てる前に呼ぶ（立てたあとは閉じない）。
func close_all() -> void:
	if _host.is_open():
		_host.close()


## Android の戻る操作。重ねた部品があれば閉じる（通信中は閉じない）ので true。無ければ false（画面の「戻る」へ流す）。
func handle_back_request() -> bool:
	return _host.handle_back_request()


## 部品が開いているか（背面の操作を受けない）。
func is_open() -> bool:
	return _host.is_open()


## 録画・テスト用: 開いている部品の中身。
func result_part() -> GachaResult:
	return _result


func candidate_part() -> GachaCandidate:
	return _candidate


func rates_part() -> GachaRates:
	return _rates


func _gate() -> bool:
	return not is_leaving and (not _can_close.is_valid() or bool(_can_close.call()))


## 「決定」: 先に閉じてから draw を始める（部品が開いたままだと、通信中に閉じられない部品が残る）。
func _on_candidate_decided(candidate_id: String) -> void:
	_host.close()
	candidate_decided.emit(candidate_id)


func _on_host_opened(kind: StringName) -> void:
	match kind:
		KIND_RATES:
			overlay_kind = Overlay.RATES
		KIND_CANDIDATE:
			overlay_kind = Overlay.CANDIDATE
		KIND_RESULT:
			overlay_kind = Overlay.RESULT


func _on_host_closed(_kind: StringName) -> void:
	overlay_kind = Overlay.NONE
