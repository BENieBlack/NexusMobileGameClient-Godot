## InformationRow（一覧の 1 行）・InformationBody（本文）と、お知らせ画面のシーンの検査の単体テスト
## （client_design.md 1-3・1-6・4-3・8-1）。
## 本文は偽の本文取得（応答を止められる）で、取得中・表示・失敗・古い応答の破棄を作る。
extends GdUnitTestSuite

const ROW_SCENE := "res://contexts/information/presentation/information/information_row.tscn"
const BODY_SCENE := "res://contexts/information/presentation/information/information_body.tscn"
const INFORMATION_SCENE := "res://contexts/information/presentation/information/information.tscn"

var _body_api: GatedBody


## 応答を止められる偽の本文取得（hold が真の間、応答を返さずに待つ。release で再開する）。
class GatedBody:
	extends FakeInformationRepositories.FakeBody
	signal released
	var hold: bool = false

	func release() -> void:
		hold = false
		released.emit()

	func fetch_body(url: String) -> FetchInformationBodyResult:
		var result := super.fetch_body(url)
		if hold:
			await released
		return result


var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)
	_body_api = GatedBody.new()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _entry(
	is_unread: bool, title: String = "【録画用】重要", category: String = "important"
) -> InformationEntry:
	var item := SysInformation.new(7, title, category, "/information/a.html", "2026-12-05 09:00:00")
	return InformationEntry.new(item, is_unread)


func _row(entry: InformationEntry) -> InformationRow:
	var row: InformationRow = load(ROW_SCENE).instantiate()
	add_child(auto_free(row))
	row.setup(entry)
	return row


func _label(node: Node, path: String) -> Label:
	return node.get_node(path) as Label


func _open_body(ids: Array[int]) -> InformationBody:
	var body: InformationBody = load(BODY_SCENE).instantiate()
	body.setup(FetchInformationBodyUseCase.new(_body_api), func(_url: String) -> void: pass)
	add_child(auto_free(body))
	body.displayed.connect(func(id: int) -> void: ids.append(id))
	await get_tree().process_frame
	return body


# --- InformationRow ---


## 前提: 未読の行。期待: 「●」・Bold のタイトル・「カテゴリ｜日付」・カテゴリの色の帯。item を外から読める（e2e 用）。
func test_unread_row() -> void:
	var row := _row(_entry(true))
	assert_bool(_label(row, "Margin/VBox/TitleRow/UnreadDot").visible).is_true()
	assert_str(_label(row, "Margin/VBox/TitleRow/TitleLabel").text).is_equal("【録画用】重要")
	assert_str(_label(row, "Margin/VBox/MetaLabel").text).is_equal("重要｜2026/12/05")
	assert_object((row.get_node("Stripe") as ColorRect).color).is_equal(Color("#E5484D"))
	assert_str(row.item.title).is_equal("【録画用】重要")
	assert_bool(row.is_unread).is_true()


## 前提: 既読の行。期待: 「●」なし・タイトルは Regular フォント。
func test_read_row() -> void:
	var row := _row(_entry(false))
	assert_bool(_label(row, "Margin/VBox/TitleRow/UnreadDot").visible).is_false()
	var font := _label(row, "Margin/VBox/TitleRow/TitleLabel").get_theme_font("font")
	assert_object(font).is_equal(InformationRow.REGULAR_FONT)


## 前提: 未読の行を既読で setup し直す。期待: 「●」が消える（行を作り直さずに反映できる）。
func test_setup_again_updates_read_state() -> void:
	var entry := _entry(true)
	var row := _row(entry)
	entry.is_unread = false
	row.setup(entry)
	assert_bool(_label(row, "Margin/VBox/TitleRow/UnreadDot").visible).is_false()


## 前提: タイトルが空・カテゴリが未知・日付なし。期待: 「（タイトルなし）」・「お知らせ」・灰の帯・日付は区切りごと省く。
func test_row_fallbacks() -> void:
	var entry := _entry(false, "", "zzz")
	entry.item.start_at = ""
	var row := _row(entry)
	assert_str(_label(row, "Margin/VBox/TitleRow/TitleLabel").text).is_equal("（タイトルなし）")
	assert_str(_label(row, "Margin/VBox/MetaLabel").text).is_equal("お知らせ")
	assert_object((row.get_node("Stripe") as ColorRect).color).is_equal(Color("#6C757D"))


## 前提: 行を押す。期待: pressed_information が行の ID で 1 回出る。
func test_row_press_emits_id() -> void:
	var row := _row(_entry(true))
	var ids: Array[int] = []
	row.pressed_information.connect(func(id: int) -> void: ids.append(id))
	row.pressed.emit()
	assert_array(ids).is_equal([7])


## 前提: 行の中のノード。期待: 帯・ラベルは mouse_filter = IGNORE（タップを奪わない）。ラベルは幅 0 に潰れない。
func test_row_children_ignore_mouse_and_labels_have_width() -> void:
	var host := SubViewport.new()
	host.size = Vector2i(1080, 1920)
	add_child(auto_free(host))
	var row: InformationRow = load(ROW_SCENE).instantiate()
	host.add_child(row)
	row.setup(_entry(true))
	row.size = Vector2(984, 144)
	await get_tree().process_frame
	await get_tree().process_frame
	var stack: Array[Node] = row.get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Control:
			assert_int((node as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
		stack.append_array(node.get_children())
	assert_float(_label(row, "Margin/VBox/TitleRow/TitleLabel").size.x).is_greater(100.0)
	assert_float(_label(row, "Margin/VBox/MetaLabel").size.x).is_greater(100.0)
	host.queue_free()


# --- InformationBody ---


## 前提: 取得が止まっている。期待: タイトル・2 行目が出て「読み込み中…」。displayed は出ない。
## 応答が来ると本文が出て、displayed が 1 回だけ ID つきで出る（既読の合図）。
func test_body_loading_then_shown() -> void:
	_body_api.hold = true
	_body_api.result = FetchInformationBodyResult.new("<h1>見出し</h1><p>本文</p>")
	var ids: Array[int] = []
	var body := await _open_body(ids)
	body.open(_entry(true).item)
	await get_tree().process_frame
	assert_int(body.state()).is_equal(InformationBody.State.LOADING)
	assert_str(_label(body, "VBox/Panel/Content/TitleLabel").text).is_equal("【録画用】重要")
	assert_str(_label(body, "VBox/Panel/Content/MetaLabel").text).is_equal("重要｜2026/12/05")
	assert_str(_label(body, "VBox/Panel/Content/BodyArea/StatusBox/StatusLabel").text).is_equal(
		"読み込み中…"
	)
	assert_array(ids).is_empty()
	_body_api.release()
	await get_tree().process_frame
	assert_int(body.state()).is_equal(InformationBody.State.SHOWN)
	assert_array(ids).is_equal([7])
	assert_array(_body_api.urls).is_equal(["/information/a.html"])
	var label := body.get_node("VBox/Panel/Content/BodyArea/BodyScroll/BodyLabel") as RichTextLabel
	assert_str(label.get_parsed_text()).contains("見出し")
	(
		assert_bool((body.get_node("VBox/Panel/Content/BodyArea/BodyScroll") as Control).visible)
		. is_true()
	)


## 前提: 通信断で取得に失敗。期待: ErrorMessages の文と「再試行」。displayed は出ない（既読にしない。N5）。
func test_body_fetch_failure_does_not_emit_displayed() -> void:
	_body_api.result = FetchInformationBodyResult.new("", AppError.new(AppError.Kind.NETWORK))
	var ids: Array[int] = []
	var body := await _open_body(ids)
	await body.open(_entry(true).item)
	assert_int(body.state()).is_equal(InformationBody.State.ERROR)
	var status := _label(body, "VBox/Panel/Content/BodyArea/StatusBox/StatusLabel")
	assert_str(status.text).is_equal("通信できませんでした。電波の良い場所でお試しください")
	(
		assert_bool(
			(body.get_node("VBox/Panel/Content/BodyArea/StatusBox/RetryButton") as Button).visible
		)
		. is_true()
	)
	assert_array(ids).is_empty()


## 前提: URL が不正（LOCAL の失敗）。期待: LOCAL の文がそのまま出て、既読にならない。
func test_body_local_failure_shows_message() -> void:
	_body_api.result = FetchInformationBodyResult.new(
		"", AppError.new(AppError.Kind.LOCAL, InformationText.content_unreadable_message())
	)
	var ids: Array[int] = []
	var body := await _open_body(ids)
	await body.open(_entry(true).item)
	var status := _label(body, "VBox/Panel/Content/BodyArea/StatusBox/StatusLabel")
	assert_str(status.text).is_equal(InformationText.content_unreadable_message())
	assert_array(ids).is_empty()


## 前提: 取得できたが許可タグの外だけ（img）で BBCode が空。期待: 失敗扱い（文＋再試行）。displayed は出ない。
func test_body_unreadable_html_is_failure() -> void:
	_body_api.result = FetchInformationBodyResult.new('<img src="a.png">')
	var ids: Array[int] = []
	var body := await _open_body(ids)
	await body.open(_entry(true).item)
	assert_int(body.state()).is_equal(InformationBody.State.ERROR)
	var status := _label(body, "VBox/Panel/Content/BodyArea/StatusBox/StatusLabel")
	assert_str(status.text).is_equal("お知らせの内容を表示できませんでした")
	assert_array(ids).is_empty()


## 前提: 失敗したあと、再試行で成功する。期待: 取得をやり直し、成功で displayed が 1 回出る。
func test_body_retry_refetches_and_emits_once() -> void:
	_body_api.result = FetchInformationBodyResult.new("", AppError.new(AppError.Kind.NETWORK))
	var ids: Array[int] = []
	var body := await _open_body(ids)
	await body.open(_entry(true).item)
	_body_api.result = FetchInformationBodyResult.new("<p>本文</p>")
	(body.get_node("VBox/Panel/Content/BodyArea/StatusBox/RetryButton") as Button).pressed.emit()
	await get_tree().process_frame
	assert_int(_body_api.urls.size()).is_equal(2)
	assert_array(ids).is_equal([7])


## 前提: 取得中に再試行を連打する。期待: 2 本目は送らない（取得は 1 回）。
func test_body_retry_while_loading_sends_once() -> void:
	_body_api.hold = true
	var ids: Array[int] = []
	var body := await _open_body(ids)
	body.open(_entry(true).item)
	await get_tree().process_frame
	(body.get_node("VBox/Panel/Content/BodyArea/StatusBox/RetryButton") as Button).pressed.emit()
	(body.get_node("VBox/Panel/Content/BodyArea/StatusBox/RetryButton") as Button).pressed.emit()
	assert_int(_body_api.urls.size()).is_equal(1)
	_body_api.release()
	await get_tree().process_frame
	assert_array(ids).is_equal([7])


## 前提: 取得中に本文を閉じ、その後に応答が来る。期待: 応答は捨てる（displayed を出さない＝既読にしない）。
func test_body_response_after_close_is_discarded() -> void:
	_body_api.hold = true
	var ids: Array[int] = []
	var body := await _open_body(ids)
	body.open(_entry(true).item)
	await get_tree().process_frame
	body.close()
	_body_api.release()
	await get_tree().process_frame
	assert_array(ids).is_empty()
	assert_int(body.state()).is_equal(InformationBody.State.IDLE)


## 前提: 本文のリンクを押す（http・https・javascript・file）。期待: http / https だけ shell_open に渡る。
func test_body_links_open_only_http() -> void:
	var opened: Array[String] = []
	var body: InformationBody = load(BODY_SCENE).instantiate()
	body.setup(
		FetchInformationBodyUseCase.new(_body_api), func(url: String) -> void: opened.append(url)
	)
	add_child(auto_free(body))
	await get_tree().process_frame
	var label := body.get_node("VBox/Panel/Content/BodyArea/BodyScroll/BodyLabel") as RichTextLabel
	for url in [
		"https://example.com/a", "http://example.com/b", "javascript:alert(1)", "file:///x"
	]:
		label.meta_clicked.emit(url)
	assert_array(opened).is_equal(["https://example.com/a", "http://example.com/b"])


## 前提: 本文のパネル。期待: 全面のパネルは mouse_filter = STOP（背面の一覧にタップを通さない）。
func test_body_panel_stops_mouse() -> void:
	var body: InformationBody = auto_free(load(BODY_SCENE).instantiate())
	body.setup(FetchInformationBodyUseCase.new(_body_api))
	add_child(body)
	await get_tree().process_frame
	assert_int(body.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)


# --- シーン・ルーター ---


## 前提: お知らせ画面のシーン（偽の UseCase）。期待: 1080x1920 と 720x1280 で主な部品が画面の中に収まり
## （幅 0 に潰れない）、一覧の領域が縦に伸びて高さがある。装飾のラベルは mouse_filter = IGNORE。
func test_information_layout_fits_sizes() -> void:
	for size in [Vector2(1080, 1920), Vector2(720, 1280)]:
		var host := SubViewport.new()
		host.size = Vector2i(size)
		add_child(auto_free(host))
		var screen: InformationPresenter = load(INFORMATION_SCENE).instantiate()
		var memory := LocalInformationRepository.new()
		var read := FakeInformationRepositories.FakeRead.new()
		var list_api := FakeInformationRepositories.FakeList.new()
		screen.setup(
			GetInformationListUseCase.new(memory, read),
			FetchInformationListUseCase.new(list_api, memory, read),
			FetchInformationBodyUseCase.new(FakeInformationRepositories.FakeBody.new()),
			MarkInformationReadUseCase.new(read),
			null
		)
		host.add_child(screen)
		screen.size = size
		await get_tree().process_frame
		await get_tree().process_frame
		var area := screen.get_node("Margin/Root/ListArea") as Control
		assert_float(area.size.y).is_greater(300.0)
		for path in ["Margin/Root/Header", "Margin/Root/CategoryScroll"]:
			var rect := (screen.get_node(path) as Control).get_global_rect()
			assert_float(rect.size.x).is_greater(100.0)
			assert_bool(Rect2(Vector2.ZERO, size).encloses(rect)).is_true()
		for path in [
			"Margin/Root/Header/HeaderRow/TitleLabel",
			"Margin/Root/Header/HeaderRow/RefreshLabel",
			"Margin/Root/Banner/BannerRow/BannerLabel",
		]:
			assert_int((screen.get_node(path) as Control).mouse_filter).is_equal(
				Control.MOUSE_FILTER_IGNORE
			)
		host.queue_free()


## 前提: SceneRouter。期待: INFORMATION_SCENE が実在し、goto_information がある。
func test_scene_router_information_scene_exists() -> void:
	var router_script: GDScript = load("res://app/scene_router.gd")
	var path: String = router_script.get_script_constant_map()["INFORMATION_SCENE"]
	assert_bool(ResourceLoader.exists(path)).is_true()
	assert_str(path).is_equal(INFORMATION_SCENE)
	var methods: Array[String] = []
	for method in router_script.get_script_method_list():
		methods.append(method["name"])
	assert_array(methods).contains(["goto_information"])
