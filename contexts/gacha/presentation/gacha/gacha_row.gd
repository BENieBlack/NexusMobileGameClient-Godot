## 一覧の 1 行（ガチャ 1 つ。gacha client_design.md 1-3）: タイトル・ステップ式の印・日次「本日 N / M 回」。
##
## 目的: 行のタップを pressed_gacha で伝える。何を開くかは presenter が決める。文字は GachaText から引く。
## タップ: 子はすべて mouse_filter = IGNORE（背面の Button がタップを受ける）。
class_name GachaRow
extends Button

signal pressed_gacha(mst_gacha_id: String)

var mst_gacha_id: String = ""

@onready var _title_label: Label = $Margin/VBox/TitleRow/TitleLabel
@onready var _step_label: Label = $Margin/VBox/TitleRow/StepLabel
@onready var _daily_label: Label = $Margin/VBox/DailyLabel


func _ready() -> void:
	pressed.connect(func() -> void: pressed_gacha.emit(mst_gacha_id))
	add_theme_stylebox_override("normal", GachaText.panel_style())
	add_theme_stylebox_override("hover", GachaText.panel_style())
	add_theme_stylebox_override("pressed", GachaText.panel_style(GachaText.PANEL_BORDER))
	add_theme_stylebox_override("disabled", GachaText.panel_style(Color(GachaText.PANEL_BG, 0.5)))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 一覧の表示値を出す。タイトルが空（l10n が無い）ときは ID を出す。上限が無いガチャは日次の行を出さない。
func setup(summary: GachaSummary) -> void:
	mst_gacha_id = summary.mst_gacha_id
	_title_label.text = summary.title if summary.title != "" else summary.mst_gacha_id
	_step_label.visible = summary.has_step_up
	_step_label.text = GachaText.step_text(summary.current_step) if summary.has_step_up else ""
	_daily_label.visible = summary.has_daily_limit()
	_daily_label.text = (
		GachaText.daily_text(summary.daily_draw_count, summary.daily_limit)
		if summary.has_daily_limit()
		else ""
	)
