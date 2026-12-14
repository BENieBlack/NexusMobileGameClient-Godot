## お知らせの本文（一覧の上に重ねる全面のパネル。client_design.md 1-3「本文」・4-3・5-2）。
##
## 目的: 1 件のタイトル・「カテゴリ｜公開日」・本文（HTML → BBCode）・状態の文と「再試行」・「戻る」を出す。
##       何を既読にするかは決めない（表示できたときに displayed を出すだけ。既読の記録は InformationPresenter）。
## 流れ:
##   1. open(item): タイトルと 2 行目を出し、本文を取得する（開くたびに取得。キャッシュしない。IN-P13）
##   2. 取得中は「読み込み中…」。失敗は ErrorView（文＋再試行）。URL が空・不正は LOCAL の文（通信しない）
##   3. 取得できた HTML を HtmlToBbcode で BBCode にし、RichTextLabel に入れる。BBCode が空
##      （許可タグの外だけ）なら失敗扱い（CONTENT_UNREADABLE。既読にしない）
##   4. 表示できた（BBCode が空でなく text に入れた）時点で displayed(information_id) を 1 回だけ出す（N5）
## 取りこぼし防止: 取得のたびに _request_id を進め、応答が来たとき、ツリーの外・閉じた後・別の取得に
##   置き換わっていたら捨てる（displayed も出さない）。再試行の連打で 2 本目は送らない（_is_loading）。
## リンク: meta_clicked で http / https だけ開く（javascript: などは開かない）。開く処理は Callable で受ける
##   （既定は OS.shell_open。テストは記録する偽物）。「ブラウザで開く」は出さない（IN-P8）。
class_name InformationBody
extends MarginContainer

## 本文を表示できた（既読の合図）
signal displayed(information_id: int)
## 「戻る」が押された
signal close_pressed

## 本文の状態
enum State { IDLE, LOADING, SHOWN, ERROR }

const OPENABLE_SCHEMES: Array[String] = ["http://", "https://"]

var _fetch_body: FetchInformationBodyUseCase
## (url: String) -> 外部ブラウザで開く。既定は OS.shell_open
var _shell_open: Callable = Callable()
var _item: SysInformation = SysInformation.new()
var _state: State = State.IDLE
var _is_loading: bool = false
## 取得のたびに進める番号（古い応答を捨てる判定）
var _request_id: int = 0

@onready var _header: PanelContainer = $VBox/Header
@onready var _back_button: Button = $VBox/Header/HeaderRow/BackButton
@onready var _panel: PanelContainer = $VBox/Panel
@onready var _title_label: Label = $VBox/Panel/Content/TitleLabel
@onready var _meta_label: Label = $VBox/Panel/Content/MetaLabel
@onready var _body_scroll: ScrollContainer = $VBox/Panel/Content/BodyArea/BodyScroll
@onready var _body_label: RichTextLabel = $VBox/Panel/Content/BodyArea/BodyScroll/BodyLabel
@onready var _status_box: VBoxContainer = $VBox/Panel/Content/BodyArea/StatusBox
@onready var _status_label: Label = $VBox/Panel/Content/BodyArea/StatusBox/StatusLabel
@onready var _retry_button: Button = $VBox/Panel/Content/BodyArea/StatusBox/RetryButton


## 本文の取得と、リンクを開く処理を渡す。shell_open を渡さなければ OS.shell_open。
func setup(fetch_body: FetchInformationBodyUseCase, shell_open: Callable = Callable()) -> void:
	_fetch_body = fetch_body
	_shell_open = shell_open if shell_open.is_valid() else Callable(OS, "shell_open")


func _ready() -> void:
	# 背面の一覧にタップを通さない（全面のパネル。1-6）
	mouse_filter = Control.MOUSE_FILTER_STOP
	_header.add_theme_stylebox_override("panel", InformationText.panel_style())
	_panel.add_theme_stylebox_override("panel", InformationText.panel_style())
	_back_button.pressed.connect(func() -> void: close_pressed.emit())
	_retry_button.pressed.connect(_on_retry_pressed)
	_body_label.meta_clicked.connect(_on_meta_clicked)


## item の本文を開く。タイトル・2 行目は取得前から出し、取得は await で待つ。
func open(item: SysInformation) -> void:
	_item = item
	_title_label.text = InformationText.title_text(item.title)
	_meta_label.text = InformationText.meta_line(item)
	await _load()


## 本文を閉じる（取得中なら応答は捨てる）。表示のあとの掃除だけで、既読は触らない。
func close() -> void:
	_request_id += 1
	_is_loading = false
	_state = State.IDLE
	_body_label.text = ""


## 今の状態（録画ドライバー・テスト用）。
func state() -> State:
	return _state


## 本文を取得して、状態（読み込み中・表示・失敗）を決める。取得中は 2 本目を始めない。
func _load() -> void:
	if _is_loading:
		return
	# --- 1. 読み込み中にする ---
	_is_loading = true
	_request_id += 1
	var request := _request_id
	_state = State.LOADING
	_body_label.text = ""
	_body_scroll.visible = false
	_status_box.visible = true
	_status_label.text = InformationText.loading()
	ErrorView.hide_retry(_retry_button)

	# --- 2. 取得する ---
	var result := await _fetch_body.handle(_item.url)
	# 閉じた後・別の取得に置き換わった後の応答は捨てる（既読にもしない）
	if not is_inside_tree() or request != _request_id:
		return
	_is_loading = false

	# --- 3. 失敗・空の扱い ---
	var bbcode := HtmlToBbcode.to_bbcode(result.html) if result.ok else ""
	if result.ok and bbcode == "":
		# 取得はできたが、許可したタグの外だけで何も表示できない。空の画面を「成功」にしない
		result = FetchInformationBodyResult.new(
			"", AppError.new(AppError.Kind.LOCAL, InformationText.content_unreadable_message())
		)
	if not result.ok:
		_state = State.ERROR
		_body_scroll.visible = false
		_status_box.visible = true
		ErrorView.show_error(_status_label, _retry_button, result.error)
		return

	# --- 4. 表示して、既読の合図を出す ---
	_state = State.SHOWN
	_status_box.visible = false
	_body_scroll.visible = true
	_body_scroll.scroll_vertical = 0
	_body_label.text = bbcode
	displayed.emit(_item.id)


func _on_retry_pressed() -> void:
	await _load()


## 本文のリンク。http / https 以外（javascript: や file: など）は開かない。
func _on_meta_clicked(meta: Variant) -> void:
	var target := str(meta)
	var lower := target.to_lower()
	for scheme in OPENABLE_SCHEMES:
		if lower.begins_with(scheme):
			_shell_open.call(target)
			return


## 安全領域を含めた余白を反映する（InformationPresenter が一覧と同じ値を渡す）。
func apply_margins(left: int, top: int, right: int, bottom: int) -> void:
	add_theme_constant_override("margin_left", left)
	add_theme_constant_override("margin_top", top)
	add_theme_constant_override("margin_right", right)
	add_theme_constant_override("margin_bottom", bottom)
