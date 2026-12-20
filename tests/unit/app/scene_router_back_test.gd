## 戻る操作でアプリを閉じるかの判定（app/scene_router.gd の quits_on_back）。
## 通知・メール・お知らせ・設定・規約は presenter が戻るを処理するので閉じない。
## それ以外（ホーム・タイトルなど）は、これまでどおり閉じる（C2。DEVICE_CHECKS の C2 を参照）。
extends GdUnitTestSuite

const SceneRouterScript := preload("res://app/scene_router.gd")


func test_handled_scenes_stay_open_on_back() -> void:
	for path in [
		SceneRouterScript.NOTIFICATION_SCENE,
		SceneRouterScript.MAILBOX_SCENE,
		SceneRouterScript.INFORMATION_SCENE,
		SceneRouterScript.SETTINGS_SCENE,
		SceneRouterScript.AGREEMENT_SCENE,
	]:
		assert_bool(SceneRouterScript.quits_on_back(path)).is_false()


func test_home_and_title_quit_on_back() -> void:
	assert_bool(SceneRouterScript.quits_on_back(SceneRouterScript.HOME_SCENE)).is_true()
	assert_bool(SceneRouterScript.quits_on_back(SceneRouterScript.TITLE_SCENE)).is_true()


func test_empty_path_quits_on_back() -> void:
	assert_bool(SceneRouterScript.quits_on_back("")).is_true()
