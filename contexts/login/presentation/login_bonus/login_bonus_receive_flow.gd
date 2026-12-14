## VIP の再受け取りボタンの置き場（ReceiveSlot）と、押したあとの流れ（client_design.md 3-2・3-4）。
##
## 目的: login_bonus_presenter.gd から、受け取りボタンの表示・押下・成功／失敗の分岐・冪等キー・取り直しを切り出した。
##       受け取り中（is_receiving）・ボタンの表示値（offer）・冪等キーの状態もここが持つ。画面の作り直し（render）・
##       スタンプの停止・Toast・タイトルへ戻る待ちは presenter 側で、signal と Callable でつなぐ。
## 流れ:
##   押す → is_receiving を立ててボタンを無効にし「受け取り中…」→ ReceiveVipLoginBonusUseCase（冪等キーつき）
##   成功: キーを捨てて succeeded を出す（presenter が画面を作り直す）
##   失敗: SESSION_EXPIRED はボタンを消して go_title。BUSINESS（26001〜26003 など。コードでは分岐しない）はキーを作り直し、
##         FetchLoginBonusCalendarsUseCase で状態を取り直して refreshed を出す（取り直しも失敗ならボタンを消してエラー文）。
##         それ以外（通信断・409・503・429 など）はエラー文を出してボタンを戻す。再送は同じキー
##   二重送信の防止: is_receiving の間は押しても何もしない
## 画面の破棄: await から戻ったとき、presenter が解放済み・ツリーの外・離れる途中なら何も触らない（1-5 の 4）。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR6）でボタンの文言
##       （「受け取る」「受け取り中…」）を tr() に移行した。この部品は RefCounted のインスタンスメソッドだが、
##       文言は呼び出し元 presenter と同じく常に LoginBonusText 経由で引く（mailbox_overlay_flow.gd が
##       MailboxText 経由で引くのと同じ形。文言の持ち場を 1 か所〔*_text.gd〕に揃えるため）。
class_name LoginBonusReceiveFlow
extends RefCounted

## 受け取りが成功した（所持数の反映は UseCase が済ませている）。presenter が画面を作り直す
signal succeeded(result: ReceiveVipLoginBonusResult)
## 業務エラーのあと、状態とマスターを取り直せた。presenter がアニメーションなしで画面を作り直し、Toast を出す
signal refreshed(masters: LoginBonusStageMasters)

## 受け取り中か（二重送信の防止。応答が戻るまで立つ。presenter はこの間タップで閉じない）
var is_receiving: bool = false

## ボタンの表示値（VIP の can_re_receive が真のときだけ visible）
var _offer: ReceiveOffer = ReceiveOffer.new()
## 冪等キー（3-4）。空なら次の送信で作る。通信断・409・503 の再送は同じキー、成功・BUSINESS の後は新しいキー
var _key: String = ""
var _host: Node
var _slot: VBoxContainer
var _button: Button
var _message: Label
var _receive_vip: ReceiveVipLoginBonusUseCase
var _fetch_calendars: FetchLoginBonusCalendarsUseCase
var _prepare_master: PrepareLoginBonusMasterUseCase
## 離れる途中か（presenter の _is_leaving）と、SESSION_EXPIRED の文を見せてからタイトルへ戻る待ち（await できる）
var _is_leaving: Callable
var _go_title: Callable


## host は presenter（ツリーに居るかの確認に使う）。receive_vip・fetch_calendars は null でもよい（その場合の押下は何もしない／
## 取り直しは失敗扱い）。ボタンの pressed の接続もここで行う。
func setup(
	host: Node,
	slot: VBoxContainer,
	button: Button,
	message: Label,
	receive_vip: ReceiveVipLoginBonusUseCase,
	fetch_calendars: FetchLoginBonusCalendarsUseCase,
	prepare_master: PrepareLoginBonusMasterUseCase,
	is_leaving: Callable,
	go_title: Callable
) -> void:
	_host = host
	_slot = slot
	_button = button
	_message = message
	_receive_vip = receive_vip
	_fetch_calendars = fetch_calendars
	_prepare_master = prepare_master
	_is_leaving = is_leaving
	_go_title = go_title
	_button.pressed.connect(_on_pressed)


## 画面を描くとき、ボタンの表示値を受け取って置き場を描き直す。
func show_offer(offer: ReceiveOffer) -> void:
	_offer = offer
	render_slot()


## 「読み込み中…」のとき: 置き場とメッセージを隠す。
func hide_for_loading() -> void:
	_slot.visible = false
	set_message("")


## 受け取りボタンの置き場（VIP の段の下・報酬の行の上）。_offer.visible が真のときだけボタンを出す。
## 押せない状態の印（灰色のボタンなど）は出さない（H4）。メッセージ（失敗の文）だけ残るときは枠だけ出す。
func render_slot() -> void:
	_button.visible = _offer.visible
	_button.disabled = is_receiving
	_button.text = LoginBonusText.receiving() if is_receiving else LoginBonusText.receive()
	_slot.visible = _offer.visible or _message.visible


## 受け取りボタンの下のメッセージ（失敗の文）。空文字なら隠す。
## 文を書き換える前に、動いている 429 のカウントダウンを止める（古い秒数で上書きされないように）。
func set_message(text: String) -> void:
	ErrorView.invalidate(_button)
	_message.text = text
	_message.visible = text != ""


## 待っている間に画面が破棄された・離れた（ホームへ戻った等）か。真なら何も触らない。
func _is_gone() -> bool:
	return not is_instance_valid(_host) or not _host.is_inside_tree() or _is_leaving.call()


## 受け取りボタンが押された（3-2）。二重送信を防ぎ、成功・失敗で画面を更新する。
func _on_pressed() -> void:
	# 連打・受け取り中の再タップ・ボタンが出ていない（古い値）・UseCase 未設定のときは何もしない。
	# is_receiving は await の前に同期で立てるので、同じフレームの 2 回目は弾かれる
	# ボタンが無効（受け取り中・429 の待ち）のときも送らない（signal を直接出されても弾く）
	if (
		is_receiving
		or _is_leaving.call()
		or _button.disabled
		or not _offer.visible
		or _receive_vip == null
	):
		return
	is_receiving = true
	set_message("")
	render_slot()
	# --- 冪等キー: 空なら作る。通信断・409・503 の再送は前のキーのまま（3-4） ---
	if _key == "":
		_key = IdempotencyKey.generate()
	var result := await _receive_vip.handle(_offer.mst_vip_login_bonus_id, _key)
	if _is_gone():
		return
	is_receiving = false
	if result.ok:
		# 成功の後は新しいキー（同じキーだと保存済みの応答が返るだけ。3-4）
		_key = ""
		set_message("")
		succeeded.emit(result)
	else:
		await _on_failed(result.error)


## 失敗: BUSINESS は状態を取り直す。それ以外はエラー文を出してボタンを戻す。
func _on_failed(error: AppError) -> void:
	match error.kind:
		AppError.Kind.SESSION_EXPIRED:
			await _expire_session(error)
		AppError.Kind.BUSINESS:
			await _refresh_after_business_error()
		_:
			# 通信断・409・503・429 など。キーは変えず（応答が届いていないだけかもしれない）、文を出してボタンを戻す。
			# 429 は ErrorView が受け取りボタンを retry_after 秒だけ無効にして、文の秒数を毎秒減らす（待たない）。
			# 順序: 文の枠を出す → 枠とボタンの表示を決める → ErrorView（ボタンの有効・無効を最後に決める）
			_message.visible = true
			render_slot()
			ErrorView.show_error(_message, _button, error)


## 受け取り・取り直しの SESSION_EXPIRED: ボタンを消して文を出し、タイトルへ戻る（取得の失敗と同じ経路）。
func _expire_session(error: AppError) -> void:
	is_receiving = false
	_offer = ReceiveOffer.new()
	set_message(ErrorMessages.text(error))
	render_slot()
	await _go_title.call()


## 業務エラー（26001〜26003 など。コードでは分岐しない）の後: キーを作り直し、状態を取り直して画面を更新する。
## ボタンは取得結果で出し直す（もう受け取れないなら消える）。取り直しに失敗したら、表示は維持したままボタンを消してエラー文。
func _refresh_after_business_error() -> void:
	# 業務エラーも保存される（HTTP 299 が 24 時間再生される）ので、同じキーで再送すると古いエラーが返り続ける（3-4）
	_key = IdempotencyKey.generate()
	is_receiving = true  # 取り直しの間も二重に押せない・閉じない
	render_slot()
	var fetched: FetchLoginBonusCalendarsResult = null
	if _fetch_calendars != null:
		fetched = await _fetch_calendars.handle()
	if _is_gone():
		return
	if fetched != null and not fetched.ok and fetched.error.kind == AppError.Kind.SESSION_EXPIRED:
		await _expire_session(fetched.error)
		return
	if fetched == null or not fetched.ok:
		is_receiving = false
		# 古い状態でボタンを押させない（ボタンを消し、今の画面の表示は維持）
		_offer = ReceiveOffer.new()
		set_message(ErrorMessages.text(fetched.error if fetched != null else null))
		render_slot()
		# ErrorView を通らず文を書いたので、出したことだけ伝える（文言は変えない）
		if fetched != null:
			ErrorView.announce(fetched.error, _message)
		return
	# 取り直した進捗の段の ID（VIP のレベルが変わると ID も変わる）でマスターを引き直す
	var prepared := await _prepare_master.handle()
	if _is_gone():
		return
	is_receiving = false
	set_message("")
	refreshed.emit(prepared.masters)
