## 規約画面の閲覧の e2e 操作（--e2e-view-terms。デバッグ専用。debug/ なので製品の複製には入らない）。
##
## 目的: E2EDriver が大きくなりすぎないよう、規約の閲覧画面の操作の流れをここへ分ける。
##       クリック・静止画・画面の時間のリセットは E2EDriver のものを E2eScreenOps で受ける。
## 流れ（段階 TermsPhase）: OPEN（最初の「確認する」を押す）→ VIEWING（本文が出るまで待ち、dwell 秒見せる）→
##   SCROLLING（本文を数回進める）→ CLOSING（「閉じる」を押す）→ DONE（同意ボタンの操作へ戻る）。
class_name E2eTermsDriver
extends RefCounted

## 規約の閲覧の操作の段階
enum TermsPhase { OPEN, VIEWING, SCROLLING, CLOSING, DONE }

## 画面が出てから操作するまでの待ち（秒。E2EDriver.ACTION_DELAY と同じ）
const ACTION_DELAY := 1.5
## 画面のスクリーンショットを撮るまでの待ち（秒。E2EDriver.SHOT_DELAY と同じ）
const SHOT_DELAY := 1.0

## 規約画面（agreement.tscn）の部品のパス
const AGREEMENT_LIST_PATH := "VBoxContainer/ScrollContainer/AgreementList"
## 規約画面の上に重なる閲覧画面（ノード名と中の部品。terms_viewer.tscn）
const TERMS_VIEWER_NAME := "TermsOverlay/TermsViewer"
const TERMS_BODY_PATH := "VBoxContainer/BodyLabel"
const TERMS_STATUS_PATH := "VBoxContainer/StatusLabel"
const TERMS_CLOSE_PATH := "VBoxContainer/CloseButton"
## 閲覧画面で本文を進める回数と間隔（秒）、1 回に進める量（表示領域の高さに対する割合）
const TERMS_SCROLL_STEPS := 4
const TERMS_SCROLL_INTERVAL := 0.6
const TERMS_SCROLL_RATIO := 0.6

var _args: Dictionary
var _dwell: float
var _ops: E2eScreenOps
## 規約の閲覧の段階と、段階に入ってからの秒数・スクロールした回数
var _terms_phase: TermsPhase = TermsPhase.OPEN
var _terms_time: float = 0.0
var _terms_scrolls: int = 0


func _init(p_args: Dictionary, p_dwell: float, p_ops: E2eScreenOps) -> void:
	_args = p_args
	_dwell = p_dwell
	_ops = p_ops


## --e2e-view-terms の操作。閲覧が終わるまで true（= 同意ボタンはまだ押さない）、終われば false を返す。
## 段階: OPEN（最初の「確認する」を押す）→ VIEWING（本文が出るまで待ち、dwell 秒見せる）→
##       SCROLLING（本文を数回進める）→ CLOSING（「閉じる」を押す）→ DONE。
## 時間は _terms_time（段階ごとに 0 から数える）。クリックは通常の click_at で、閉じる動作まで本物の操作と同じ経路。
func drive(scene: Node, agree: Button, error_delta: float) -> bool:
	if not _args.has("e2e-view-terms") or _terms_phase == TermsPhase.DONE:
		return false
	var viewer := scene.get_node_or_null(TERMS_VIEWER_NAME)
	_terms_time += error_delta
	match _terms_phase:
		TermsPhase.OPEN:
			_terms_open(scene, viewer, agree)
		TermsPhase.VIEWING:
			_terms_view(viewer)
		TermsPhase.SCROLLING:
			_terms_scroll(viewer)
		TermsPhase.CLOSING:
			_terms_close(viewer)
	return _terms_phase != TermsPhase.DONE


## OPEN: 一覧が出てから、最初のカードの「確認する」を押す。閲覧画面が現れたら VIEWING へ。
func _terms_open(scene: Node, viewer: Node, agree: Button) -> void:
	if agree == null or not agree.visible:
		return
	if viewer != null:
		_set_terms_phase(TermsPhase.VIEWING)
		return
	var list := scene.get_node_or_null(AGREEMENT_LIST_PATH)
	if list != null and list.get_child_count() > 0:
		_ops.click_if_ready.call(list.get_child(0).get_node_or_null("OpenButton") as Button, false)


## VIEWING: 取得が終わる（「読み込み中...」でなくなる）まで数えず、終わったら dwell 秒見せる。
func _terms_view(viewer: Node) -> void:
	var status: Label = null
	if viewer != null:
		status = viewer.get_node_or_null(TERMS_STATUS_PATH) as Label
	if status == null or status.text == "読み込み中...":
		_terms_time = 0.0
		return
	_ops.shot.call("terms", SHOT_DELAY, "")
	if _terms_time >= ACTION_DELAY + _dwell:
		_set_terms_phase(TermsPhase.SCROLLING)


## SCROLLING: 一定の間隔で本文を表示領域の一部ずつ進め、最後に dwell 秒見せてから CLOSING へ。
func _terms_scroll(viewer: Node) -> void:
	var body: RichTextLabel = null
	if viewer != null:
		body = viewer.get_node_or_null(TERMS_BODY_PATH) as RichTextLabel
	if body == null:
		_set_terms_phase(TermsPhase.CLOSING)
		return
	if _terms_scrolls >= TERMS_SCROLL_STEPS:
		if _terms_time >= ACTION_DELAY + _dwell:
			_ops.shot.call("terms_scrolled", SHOT_DELAY, "")
			_set_terms_phase(TermsPhase.CLOSING)
		return
	if _terms_time >= TERMS_SCROLL_INTERVAL:
		_terms_time = 0.0
		_terms_scrolls += 1
		var bar := body.get_v_scroll_bar()
		bar.value += bar.page * TERMS_SCROLL_RATIO
		print("E2E: 規約を ", _terms_scrolls, " 回スクロール value=", bar.value)


## CLOSING: 「閉じる」を押す（押し直しは 0.5 秒あける）。閲覧画面が消えたら DONE（同意ボタンの操作へ戻る）。
func _terms_close(viewer: Node) -> void:
	if viewer == null:
		_ops.reset_scene_time.call()
		_set_terms_phase(TermsPhase.DONE)
		return
	var close := viewer.get_node_or_null(TERMS_CLOSE_PATH) as Button
	if close != null and not _ops.is_clicking.call() and _terms_time >= 0.5:
		_terms_time = 0.0
		_ops.click_at.call(close.get_global_rect().get_center(), false)


func _set_terms_phase(phase: TermsPhase) -> void:
	_terms_phase = phase
	_terms_time = 0.0
	print("E2E: 規約の閲覧 段階=", TermsPhase.keys()[phase])
