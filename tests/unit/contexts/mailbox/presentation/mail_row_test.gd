## MailRow（一覧の 1 行。client_design.md 1-3・1-7・8-1）と、メール画面のシーンの検査の単体テスト。
## 翻訳移行（client-localization client_design.md 6 節 PR4）: ロケールはテスト間で共有されるエンジンの状態なので、
## before_test で ja に固定し、after_test で元に戻す（error_messages_test.gd・2-9 節と同じ考え方）。
extends GdUnitTestSuite

const ROW_SCENE := "res://contexts/mailbox/presentation/mailbox/mail_row.tscn"
const MAILBOX_SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
const DETAIL_SCENE := "res://contexts/mailbox/presentation/mailbox/mail_detail.tscn"

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	TranslationServer.set_locale(LocaleCode.DEFAULT)


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _row(mail: MailItem, views: Array[MailContentView] = []) -> MailRow:
	var row: MailRow = load(ROW_SCENE).instantiate()
	add_child(auto_free(row))
	row.setup(mail, views)
	return row


func _view(name: String, id: String, amount: int) -> MailContentView:
	return MailContentView.new(name, "item", id, "", amount, "gold", id)


func _mail() -> MailItem:
	var mail := MailItem.new()
	mail.trx_mailbox_id = 7
	mail.mst_mailbox_id = "rec_mail_locked"
	mail.title = "【録画用】ロック済みの重要なお知らせ"
	mail.category_label = "システム"
	mail.priority_label = "緊急"
	mail.sender_name = "システム運営"
	mail.created_at = "2026-12-04 18:30:00"
	mail.priority_color = "#F44336"
	mail.expires_at = "2027-01-03 18:30:00"
	return mail


func _label(row: Node, path: String) -> Label:
	return row.get_node(path) as Label


## 前提: 未読・ロック中・添付 1 件・期限あり。期待: 「●」・タイトル・「ロック」・2 行目（｜区切り）・添付（名前＋×数量）・期限。帯は応答の色。
func test_unread_locked_row() -> void:
	var mail := _mail()
	mail.is_unread = true
	mail.is_protected = true
	var row := _row(mail, [_view("ゴールド", "gold", 5000)])
	assert_bool(_label(row, "Margin/VBox/TitleRow/UnreadDot").visible).is_true()
	assert_str(_label(row, "Margin/VBox/TitleRow/TitleLabel").text).is_equal("【録画用】ロック済みの重要なお知らせ")
	assert_bool(_label(row, "Margin/VBox/TitleRow/LockLabel").visible).is_true()
	assert_str(_label(row, "Margin/VBox/MetaLabel").text).is_equal("システム｜緊急｜システム運営｜12/04 18:30")
	assert_str(_label(row, "Margin/VBox/BottomRow/StatusLabel").text).is_equal("期限 01/03 18:30")
	var content_box := row.get_node("Margin/VBox/BottomRow/ContentBox")
	assert_int(content_box.get_child_count()).is_equal(1)
	var icon := content_box.get_child(0).get_child(0) as ItemIcon
	assert_bool(icon != null).is_true()
	assert_float(icon.custom_minimum_size.x).is_equal(56.0)
	assert_str((content_box.get_child(0).get_child(1) as Label).text).is_equal("ゴールド ×5,000")
	(
		assert_bool((row.get_node("Stripe") as ColorRect).color.is_equal_approx(Color("#F44336")))
		. is_true()
	)
	assert_int(row.mail_id).is_equal(7)
	assert_str(row.mst_mailbox_id).is_equal("rec_mail_locked")


## 前提: 既読・受け取り済み・期限なし・添付なし。期待: 「●」「ロック」なし。「添付なし」と「受け取り済み」（期限は出さない）。
## 色が空・不正のときは灰の帯。
func test_read_received_row_and_no_content() -> void:
	var mail := _mail()
	mail.is_received = true
	mail.expires_at = ""
	mail.priority_color = ""
	var row := _row(mail)
	assert_bool(_label(row, "Margin/VBox/TitleRow/UnreadDot").visible).is_false()
	assert_bool(_label(row, "Margin/VBox/TitleRow/LockLabel").visible).is_false()
	assert_str(_label(row, "Margin/VBox/BottomRow/StatusLabel").text).is_equal("受け取り済み")
	var content_box := row.get_node("Margin/VBox/BottomRow/ContentBox") as Control
	assert_str((content_box.get_child(0) as Label).text).is_equal("添付なし")
	# 受け取り済みは添付の部分だけ不透明度 0.5
	assert_float(content_box.modulate.a).is_equal_approx(0.5, 0.01)
	(
		assert_bool((row.get_node("Stripe") as ColorRect).color.is_equal_approx(Color("#6C757D")))
		. is_true()
	)
	mail.is_received = false
	row.setup(mail, [])
	assert_str(_label(row, "Margin/VBox/BottomRow/StatusLabel").text).is_equal("期限なし")
	assert_float(content_box.modulate.a).is_equal_approx(1.0, 0.01)


## 前提: 添付 3 件。期待: 最大 2 件と「ほか 1 件」。setup を呼び直すと作り直される（増えない）。
func test_three_contents_show_more_text() -> void:
	var views: Array[MailContentView] = [
		_view("ゴールド", "gold", 1), _view("ダイヤ", "free_diamond", 2), _view("薬", "potion", 3)
	]
	var row := _row(_mail(), views)
	var content_box := row.get_node("Margin/VBox/BottomRow/ContentBox")
	await get_tree().process_frame
	assert_int(content_box.get_child_count()).is_equal(3)
	assert_str((content_box.get_child(2) as Label).text).is_equal("ほか 1 件")
	row.setup(_mail(), views)
	await get_tree().process_frame
	assert_int(content_box.get_child_count()).is_equal(3)


## 前提: ラベルが null（空）の項目。期待: 区切りごと省き、ラベルが幅 0 に潰れない（size.x > 0）。
func test_labels_are_not_collapsed() -> void:
	var mail := _mail()
	mail.category_label = ""
	mail.sender_name = ""
	var row := _row(mail, [_view("ゴールド", "gold", 1)])
	row.size = Vector2(984, 216)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_str(_label(row, "Margin/VBox/MetaLabel").text).is_equal("緊急｜12/04 18:30")
	for path in [
		"Margin/VBox/TitleRow/TitleLabel",
		"Margin/VBox/MetaLabel",
		"Margin/VBox/BottomRow/StatusLabel"
	]:
		assert_float(_label(row, path).size.x).is_greater(0.0)


## 前提: タップを受ける行。期待: pressed でメール ID つきのシグナルが出る。中の部品（ラベル・帯・コンテナ）は
## すべて mouse_filter = IGNORE（行のタップを奪わない。1-7）。
func test_press_emits_mail_id_and_children_ignore_mouse() -> void:
	var row := _row(_mail(), [_view("ゴールド", "gold", 1)])
	var emitted: Array[int] = []
	row.pressed_mail.connect(func(id: int) -> void: emitted.append(id))
	row.pressed.emit()
	assert_array(emitted).is_equal([7])
	var stack: Array[Node] = row.get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Control:
			assert_int((node as Control).mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
		stack.append_array(node.get_children())


## 前提: メール画面のシーン（偽の UseCase）。期待: 1080x1920 で主な部品が画面の中に収まり（幅 0 に潰れない）、
## 一覧の領域が縦に伸びて高さがある。小さいウィンドウ（720x1280 など）は project.godot の stretch（canvas_items・
## 基準 1080x1920）で 1080 基準のまま拡縮されるので、ビューポートが 720 幅になる検査はしない
## （絞り込みの行は 3 つの部品の最小幅の合計が 720 より広いため、720 幅のビューポートでは収まらない）。
func test_mailbox_layout_fits_sizes() -> void:
	for size in [Vector2(1080, 1920)]:
		var host := SubViewport.new()
		host.size = Vector2i(size)
		add_child(auto_free(host))
		var screen: MailboxPresenter = load(MAILBOX_SCENE).instantiate()
		var api := FakeMailboxRepositories.FakeMailbox.new()
		var builder := MailContentViewBuilder.new(FakeMailboxRepositories.FakeItems.new())
		var open_mail := OpenMailUseCase.new(api)
		var apply := ApplyUpdatedResourcesUseCase.new(LocalPlayerRepository.new())
		screen.setup(
			FetchMailListUseCase.new(api),
			open_mail,
			ReceiveMailUseCase.new(api, open_mail, apply, builder),
			ReceiveAllMailUseCase.new(api, apply, builder),
			LockMailUseCase.new(api),
			builder,
			null
		)
		host.add_child(screen)
		screen.size = size
		await get_tree().process_frame
		await get_tree().process_frame
		var area := screen.get_node("Margin/Root/ListArea") as Control
		assert_float(area.size.y).is_greater(300.0)
		for path in [
			"Margin/Root/Header",
			"Margin/Root/CategoryScroll",
			"Margin/Root/FilterRow",
			"Margin/Root/BottomBar",
		]:
			var rect := (screen.get_node(path) as Control).get_global_rect()
			assert_float(rect.size.x).is_greater(100.0)
			assert_bool(Rect2(Vector2.ZERO, size).encloses(rect)).is_true()
		host.queue_free()


## 前提: 詳細の部品。期待: 本文は Label（RichTextLabel ではない。BBCode を解釈しない）。
func test_detail_body_is_plain_label() -> void:
	var detail: MailDetail = auto_free(load(DETAIL_SCENE).instantiate())
	add_child(detail)
	var mail := _mail()
	mail.body = "[b]太字[/b] [url=x]リンク[/url]"
	detail.show_mail(mail, [])
	var body := detail.get_node("VBox/BodyScroll/BodyLabel")
	assert_bool(body is Label).is_true()
	assert_bool(body is RichTextLabel).is_false()
	assert_str((body as Label).text).is_equal("[b]太字[/b] [url=x]リンク[/url]")


## 前提: SceneRouter。期待: MAILBOX_SCENE が実在し、goto_mailbox がある。
func test_scene_router_mailbox_scene_exists() -> void:
	var router_script: GDScript = load("res://app/scene_router.gd")
	var path: String = router_script.get_script_constant_map()["MAILBOX_SCENE"]
	assert_bool(ResourceLoader.exists(path)).is_true()
	assert_str(path).is_equal(MAILBOX_SCENE)
	var methods: Array[String] = []
	for method in router_script.get_script_method_list():
		methods.append(method["name"])
	assert_array(methods).contains(["goto_mailbox"])
	var scene: Node = auto_free(load(path).instantiate())
	assert_bool(scene is MailboxPresenter).is_true()
