## 画面遷移（architecture.md 3 節 app、client_design.md 2-1）。オートロード `SceneRouter`。
##
## 目的: 画面（シーン）のパスを 1 か所に集め、presenter が `SceneRouter.goto_*()` で遷移できるようにする。
##       遷移先はコンテキストの presentation のシーン。
## 流れ: タイトル → 規約 → ログインボーナス → ホーム ⇄ ログインボーナス（ホームから）・ホーム ⇄ メール・
##       ホーム ⇄ お知らせ・ホーム ⇄ 通知・ホーム ⇄ ガチャ・ホーム ⇄ 設定（login が成功するまで先へ進まない。遷移の判断は各 presenter）。
## 注意:
##   - オートロードなので class_name を付けない（依存チェック L1）。_ready で他のオートロードを呼ばない。
##   - 現在のシーンの管理はエンジンの SceneTree.change_scene_to_file に任せる。旧 SceneManager は
##     _ready で「ルートの最後の子」を現在のシーンと決めていたが、オートロードの _ready 時点では
##     まだメインシーンが無く、別のノードを指してしまうため廃止した。
extends Node

const TITLE_SCENE := "res://contexts/auth/presentation/title/title.tscn"
const AGREEMENT_SCENE := "res://contexts/agreement/presentation/agreement/agreement.tscn"
const LOGIN_BONUS_SCENE := "res://contexts/login/presentation/login_bonus/login_bonus.tscn"
## ホームの「ログインボーナス」ボタンから開く入口（FROM_HOME。login_bonus.tscn の継承シーンで entry だけ違う。1-1）
const LOGIN_BONUS_FROM_HOME_SCENE := (
	"res://contexts/login/presentation/login_bonus/" + "login_bonus_from_home.tscn"
)
const HOME_SCENE := "res://contexts/player/presentation/home/home.tscn"
## メール画面（ホームの「メール」ボタンから。入口は 1 つなので 1 シーン。mailbox client_design.md 1-1・2-1）
const MAILBOX_SCENE := "res://contexts/mailbox/presentation/mailbox/mailbox.tscn"
## お知らせ画面（ホームの「お知らせ」ボタンから。入口は 1 つなので 1 シーン。information client_design.md 1-1・2-1）
const INFORMATION_SCENE := "res://contexts/information/presentation/information/information.tscn"
## 通知画面（ホームの「通知」ボタンから。入口は 1 つなので 1 シーン。notification client_design.md 1-1）
const NOTIFICATION_SCENE := (
	"res://contexts/notification/presentation/notification/" + "notification.tscn"
)
## ガチャ画面（ホームの「ガチャ」ボタンから。一覧と詳細は同じシーンの中で切り替えるので 1 シーン。gacha client_design.md 1-1）
const GACHA_SCENE := "res://contexts/gacha/presentation/gacha/gacha.tscn"
## 設定画面（ホームの TopBar の歯車アイコンから。client-localization client_design.md 1-1・2-6）
const SETTINGS_SCENE := "res://contexts/settings/presentation/settings/settings.tscn"

## Android の戻る操作で、終了せずに presenter へ渡す画面（各 presenter の `_notification` が「戻る」を処理する）。
## project の `application/config/quit_on_go_back=false` にしたので、ここに無い画面の戻るはアプリを閉じる
## （これまでのエンジンの既定と同じ）。通知の一覧で閉じると、既定の終了が presenter の遷移より先に効き、ホームへ戻れなかった（C2）。
const BACK_HANDLED_SCENES := [
	NOTIFICATION_SCENE,
	MAILBOX_SCENE,
	INFORMATION_SCENE,
	SETTINGS_SCENE,
	AGREEMENT_SCENE,
	GACHA_SCENE,
]


## 戻る操作でアプリを閉じるか（純粋な判定。テストで固定する）。
static func quits_on_back(scene_path: String) -> bool:
	return not BACK_HANDLED_SCENES.has(scene_path)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	# 同じ戻る操作を、ダイアログや presenter が先に処理しているかは、通知の後でないと分からない。
	# そこで判定を次の処理（call_deferred）に回す（BackRequest の流れ）。
	BackRequest.begin(self)
	call_deferred("_settle_back")


## 戻る操作の判定: 誰も処理していなければ、今の画面に応じてアプリを閉じる。
func _settle_back() -> void:
	if BackRequest.end(self):
		return
	var current := get_tree().current_scene
	# シーンが無い（起動の途中など）ときは閉じない。判断できないまま閉じるより安全
	if current == null:
		return
	if quits_on_back(current.scene_file_path):
		get_tree().quit()


## 指定のシーンへ切り替える。切り替えはエンジンが現在のフレームの後に行うので、
## 呼び出し元の presenter が実行中でも安全（自分自身を解放しながら動き続けない）。
func change_scene(scene_path: String) -> void:
	print("シーンを変更: ", scene_path)
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("シーンの切り替えに失敗: %s (error=%d)" % [scene_path, error])


## タイトル画面へ（セッションが無効になったとき。最初からやり直す）
func goto_title() -> void:
	change_scene(TITLE_SCENE)


## 利用規約同意画面へ
func goto_agreement() -> void:
	change_scene(AGREEMENT_SCENE)


## ログインボーナス画面へ
func goto_login_bonus() -> void:
	change_scene(LOGIN_BONUS_SCENE)


## ログインボーナス画面へ（ホームのボタンから。開くたびに POST /login_bonus/list で状態を取る）
func goto_login_bonus_from_home() -> void:
	change_scene(LOGIN_BONUS_FROM_HOME_SCENE)


## メール画面へ（ホームの「メール」ボタンから。開くたびに POST /mailbox/list で一覧を取る）
func goto_mailbox() -> void:
	change_scene(MAILBOX_SCENE)


## お知らせ画面へ（ホームの「お知らせ」ボタンから。開くたびに POST /information/list で取り直す）
func goto_information() -> void:
	change_scene(INFORMATION_SCENE)


## 通知画面へ（ホームの「通知」ボタンから。開くたびに POST /notification/list で取り直す）
func goto_notification() -> void:
	change_scene(NOTIFICATION_SCENE)


## ガチャ画面へ（ホームの「ガチャ」ボタンから。引数なし。開くときは通信せず、保持とマスターから一覧を作る）
func goto_gacha() -> void:
	change_scene(GACHA_SCENE)


## ホーム画面へ
func goto_home() -> void:
	change_scene(HOME_SCENE)


## 設定画面へ（ホームの歯車アイコンから。言語の切り替え）
func goto_settings() -> void:
	change_scene(SETTINGS_SCENE)
