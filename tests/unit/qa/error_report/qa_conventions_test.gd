## qa/ の規約を grep で守るテスト（client_design 4-2 ①・10 節の「規約の grep」）。
## 通知の部品が自分のエラーで自分を呼ぶ再帰（push_error → Logger → 通知）を、機械で防ぐ。
extends GdUnitTestSuite

const QA_DIR := "res://qa"

## qa/ で new() してよい MaskedReport の唯一の場所（型で「マスクを通ったもの」だけを組み立てに渡す。D-3）
const MASKED_REPORT_FACTORY := "res://qa/error_report/report_masker.gd"


func _qa_scripts() -> PackedStringArray:
	var files := PackedStringArray()
	_collect(QA_DIR, files)
	return files


func _collect(dir_path: String, files: PackedStringArray) -> void:
	for name in DirAccess.get_files_at(dir_path):
		if name.ends_with(".gd"):
			files.append(dir_path + "/" + name)
	for sub in DirAccess.get_directories_at(dir_path):
		_collect(dir_path + "/" + sub, files)


## コメント行を除いた本文（# で始まる行を除く。行末コメントは残す）
func _code_lines(path: String) -> PackedStringArray:
	var lines := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if not line.strip_edges().begins_with("#"):
			lines.append(line)
	return lines


## 前提: qa/ の全 .gd。期待: push_error・print・print_rich・printerr がコードに無い。
## ERROR 型のログは ScriptErrorLogger の対象なので、自分で出すと自分を呼ぶ（再帰。4-2）。
## 呼んでよいのは push_warning だけ（WARNING 型は対象外）。
func test_no_push_error_or_print_in_qa() -> void:
	var files := _qa_scripts()
	assert_bool(files.size() >= 15).override_failure_message("走査するファイルが少なすぎる").is_true()
	var forbidden := RegEx.create_from_string(
		"\\b(push_error|print|print_rich|printerr|print_debug)\\s*\\("
	)
	for path in files:
		for line in _code_lines(path):
			(
				assert_bool(forbidden.search(line) != null)
				. override_failure_message("%s に再帰の原因になる呼び出し: %s" % [path, line.strip_edges()])
				. is_false()
			)


## 前提: qa/ の全 .gd。期待: Popup・AcceptDialog・z_index を使わない（画面に重ねる部品の規約の規則 1・7）。
func test_no_popup_dialog_or_z_index_in_qa() -> void:
	var forbidden := RegEx.create_from_string("\\b(Popup|PopupPanel|AcceptDialog|z_index)\\b")
	for path in _qa_scripts():
		for line in _code_lines(path):
			(
				assert_bool(forbidden.search(line) != null)
				. override_failure_message("%s: %s" % [path, line.strip_edges()])
				. is_false()
			)


## 前提: qa/ の全ファイル（.gd・.tscn）。期待: webhook の値（Slack の webhook の URL の形）が書かれていない。
## 値を書いてよいのは QA の複製の中だけ（git の版は常に空）。ホスト名は WebhookUrl の許可リストにある 1 か所だけ。
func test_no_webhook_value_in_qa() -> void:
	var value_form := RegEx.create_from_string("https?://[^\\s\"']*services/[A-Z0-9]+")
	for path in _qa_scripts():
		(
			assert_bool(value_form.search(FileAccess.get_file_as_string(path)) != null)
			. override_failure_message("%s に webhook の URL の形がある" % path)
			. is_false()
		)


## 前提: qa/ の全 .gd。期待: MaskedReport.new() を呼ぶのは ReportMasker だけ
## （他で作ると、マスクを通らない値が組み立てに渡る）。
func test_only_masker_creates_masked_reports() -> void:
	for path in _qa_scripts():
		if path == MASKED_REPORT_FACTORY:
			continue
		for line in _code_lines(path):
			(
				assert_bool(line.contains("MaskedReport.new("))
				. override_failure_message("%s が MaskedReport を作っている" % path)
				. is_false()
			)


## 前提: qa/ の全 .gd。期待: 各ファイルが 400 行以下（F1。check-deps も見るが、ここでも早めに気づく）。
func test_qa_files_stay_small() -> void:
	for path in _qa_scripts():
		var count := FileAccess.get_file_as_string(path).count("\n")
		assert_bool(count <= 400).override_failure_message("%s: %d 行" % [path, count]).is_true()


## 前提: qa/ の .tscn。期待: z_index・Popup 系を使わない（重ね順は CanvasLayer.layer で決める。規則 1・7）。
func test_no_popup_or_z_index_in_qa_scenes() -> void:
	var forbidden := RegEx.create_from_string("\\b(Popup|PopupPanel|AcceptDialog|z_index)\\b")
	var found := 0
	for name in DirAccess.get_files_at(QA_DIR + "/error_report"):
		if name.ends_with(".tscn"):
			found += 1
			var text := FileAccess.get_file_as_string(QA_DIR + "/error_report/" + name)
			assert_bool(forbidden.search(text) != null).override_failure_message(name).is_false()
	assert_int(found).is_greater(0)


## 前提: qa_error_reporter.gd。期待: class_name が無い（オートロード名と同じ class_name は禁止。L1）。
## オートロードの登録は E2EDriver の前（project.godot）。
func test_reporter_is_an_autoload_without_class_name() -> void:
	var lines := _code_lines("res://qa/error_report/qa_error_reporter.gd")
	for line in lines:
		assert_bool(line.strip_edges().begins_with("class_name")).is_false()
	var project := FileAccess.get_file_as_string("res://project.godot")
	var reporter_at := project.find('QaErrorReporter="*res://qa/error_report/qa_error_reporter.gd"')
	var e2e_at := project.find('E2EDriver="*res://debug/e2e_driver.gd"')
	assert_int(reporter_at).is_greater(0)
	assert_int(e2e_at).is_greater(reporter_at)


## 前提: WebhookSender。期待: ApiClient・AppContext・認証のヘッダー名を参照しない
## （認証情報が webhook の宛先に混ざる経路そのものを持たない。6-1）。
func test_webhook_sender_does_not_touch_api_client_or_auth() -> void:
	var forbidden := RegEx.create_from_string(
		"\\b(ApiClient|AppContext|Authorization|X-Master-Hash|X-Platform)\\b"
	)
	for line in _code_lines("res://qa/error_report/webhook_sender.gd"):
		assert_bool(forbidden.search(line) != null).override_failure_message(line).is_false()
