## お知らせの UseCase の単体テスト（偽の Repository。既読は偽のメモリ、一覧は本物のメモリ保持を使う）。
extends GdUnitTestSuite

var _list_api: FakeInformationRepositories.FakeList
var _body_api: FakeInformationRepositories.FakeBody
var _read: FakeInformationRepositories.FakeRead
var _memory: LocalInformationRepository


func before_test() -> void:
	_list_api = FakeInformationRepositories.FakeList.new()
	_body_api = FakeInformationRepositories.FakeBody.new()
	_read = FakeInformationRepositories.FakeRead.new()
	_memory = LocalInformationRepository.new()


func _items(ids: Array[int]) -> Array[SysInformation]:
	var out: Array[SysInformation] = []
	for id in ids:
		out.append(FakeInformationRepositories.item(id))
	return out


# --- ApplyLoginInformationUseCase ---


## 前提: SysInformation の配列（id 1 と 2）。期待: そのままメモリに置かれ、既読が一覧に無い ID（99）だけ捨てられる。
func test_apply_login_places_items_and_retains_read() -> void:
	_read.ids = {1: true, 99: true}
	var use_case := ApplyLoginInformationUseCase.new(_memory, _read)
	var items: Array[SysInformation] = [SysInformation.new(1, "a"), SysInformation.new(2, "b")]
	use_case.handle(items)

	assert_int(_memory.list().size()).is_equal(2)
	assert_int(_memory.list()[0].id).is_equal(1)
	assert_array(_read.read_ids()).contains_exactly([1])


## 前提: メモリに前回の一覧、既読あり。操作: 空の配列で handle。
## 期待: メモリは空に置き換わる（古い一覧を残さない）が、既読は整理しない（0 件では呼ばない）。
func test_apply_login_empty_replaces_memory_but_keeps_read() -> void:
	_memory.replace(_items([1, 2]))
	_read.ids = {1: true}
	ApplyLoginInformationUseCase.new(_memory, _read).handle([])

	assert_array(_memory.list()).is_empty()
	assert_int(_read.retain_calls.size()).is_equal(0)
	assert_bool(_read.is_read(1)).is_true()


# --- FetchInformationListUseCase ---


## 前提: 成功の応答（2 件）。期待: メモリが置き換わり、整理が 1 回呼ばれる。通信は 1 回。
func test_fetch_list_success_replaces_and_retains() -> void:
	_memory.replace(_items([9]))
	_read.ids = {1: true, 9: true}
	_list_api.result = FetchInformationListResult.new(null, _items([1, 2]))
	var result := await FetchInformationListUseCase.new(_list_api, _memory, _read).handle()

	assert_bool(result.ok).is_true()
	assert_int(_list_api.count).is_equal(1)
	assert_int(_memory.list().size()).is_equal(2)
	assert_array(_read.read_ids()).contains_exactly([1])


## 前提: 成功だが 0 件。期待: メモリは空に置き換わる。既読は整理しない（全部が未読に戻るのを避ける）。
func test_fetch_list_zero_items_replaces_but_does_not_retain() -> void:
	_memory.replace(_items([1]))
	_read.ids = {1: true}
	_list_api.result = FetchInformationListResult.new(null, _items([]))
	await FetchInformationListUseCase.new(_list_api, _memory, _read).handle()

	assert_array(_memory.list()).is_empty()
	assert_int(_read.retain_calls.size()).is_equal(0)
	assert_bool(_read.is_read(1)).is_true()


## 前提: 失敗の応答（NETWORK）。期待: error をそのまま返し、メモリも既読も変えない。
func test_fetch_list_failure_keeps_state() -> void:
	_memory.replace(_items([1]))
	_read.ids = {1: true}
	_list_api.result = FetchInformationListResult.new(AppError.new(AppError.Kind.NETWORK))
	var result := await FetchInformationListUseCase.new(_list_api, _memory, _read).handle()

	assert_bool(result.ok).is_false()
	assert_int(result.error.kind).is_equal(AppError.Kind.NETWORK)
	assert_int(_memory.list().size()).is_equal(1)
	assert_int(_read.retain_calls.size()).is_equal(0)


# --- GetInformationListUseCase / HasUnreadInformationUseCase ---


## 前提: 一覧 3 件（順 3,1,2）、1 が既読。期待: 順序を変えず、既読の ID だけ is_unread が偽。
func test_get_list_marks_unread_and_keeps_order() -> void:
	_memory.replace(_items([3, 1, 2]))
	_read.ids = {1: true}
	var entries := GetInformationListUseCase.new(_memory, _read).handle()

	assert_int(entries.size()).is_equal(3)
	assert_int(entries[0].item.id).is_equal(3)
	assert_bool(entries[0].is_unread).is_true()
	assert_int(entries[1].item.id).is_equal(1)
	assert_bool(entries[1].is_unread).is_false()
	assert_bool(entries[2].is_unread).is_true()


## 前提: 一覧が空 / 全件既読 / 1 件未読。期待: 偽 / 偽 / 真。
func test_has_unread() -> void:
	var use_case := HasUnreadInformationUseCase.new(_memory, _read)
	assert_bool(use_case.handle()).is_false()

	_memory.replace(_items([1, 2]))
	_read.ids = {1: true, 2: true}
	assert_bool(use_case.handle()).is_false()

	_read.ids = {1: true}
	assert_bool(use_case.handle()).is_true()


# --- MarkInformationReadUseCase / FetchInformationBodyUseCase ---


## 期待: MarkInformationReadUseCase は既読の Repository に ID を渡す。
func test_mark_read_passes_id() -> void:
	MarkInformationReadUseCase.new(_read).handle(7)
	assert_bool(_read.is_read(7)).is_true()


## 期待: FetchInformationBodyUseCase は url をそのまま渡し、結果（成功・失敗）をそのまま返す。
func test_fetch_body_passes_url_and_result() -> void:
	var use_case := FetchInformationBodyUseCase.new(_body_api)
	var ok := await use_case.handle("/information/1.html")
	assert_bool(ok.ok).is_true()
	assert_str(ok.html).is_equal("<p>x</p>")
	assert_array(_body_api.urls).contains_exactly(["/information/1.html"])

	_body_api.result = FetchInformationBodyResult.new("", AppError.new(AppError.Kind.LOCAL))
	var ng := await use_case.handle("")
	assert_bool(ng.ok).is_false()
	assert_int(ng.error.kind).is_equal(AppError.Kind.LOCAL)
