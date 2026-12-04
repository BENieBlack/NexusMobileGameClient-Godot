## メール固有のエラーの分類（client_design.md 1-5・5-6。error_code で分類する。Kind は問わない）。
##
## 目的: HTTP 299（BUSINESS）の 20001〜20005 と 99999 を、画面が文言・再試行の可否に使う種別に直す。
## 文言そのものは presentation（MailboxText）。サーバーの message には頼らない（本番では固定文にマスクされる）。
## 20003 は返らないので使わない。
class_name MailboxError
extends RefCounted

enum Type {
	## 4 つ以外（通信断・503・409・429・それ以外の BUSINESS など。ErrorMessages に任せる）
	OTHER,
	## 20001 MAILBOX_NOT_FOUND
	NOT_FOUND,
	## 20002 MAILBOX_ALREADY_RECEIVED
	ALREADY_RECEIVED,
	## 20004 MAILBOX_ALREADY_DELETED（lock だけが返す）
	ALREADY_DELETED,
	## 20005 MAILBOX_EXPIRED
	EXPIRED,
	## 99999 INTERNAL_ERROR（付与の失敗など。HTTP が 299 か 500 系かは未確認なので Kind を問わない）
	INTERNAL,
}

const CODE_NOT_FOUND := 20001
const CODE_ALREADY_RECEIVED := 20002
const CODE_ALREADY_DELETED := 20004
const CODE_EXPIRED := 20005
const CODE_INTERNAL := 99999


## error の error_code から種別を返す。error が null・コード無し（-1）は OTHER。
static func classify(error: AppError) -> Type:
	if error == null:
		return Type.OTHER
	match error.error_code:
		CODE_NOT_FOUND:
			return Type.NOT_FOUND
		CODE_ALREADY_RECEIVED:
			return Type.ALREADY_RECEIVED
		CODE_ALREADY_DELETED:
			return Type.ALREADY_DELETED
		CODE_EXPIRED:
			return Type.EXPIRED
		CODE_INTERNAL:
			return Type.INTERNAL
	return Type.OTHER


## 4 つのメール固有のエラー（再試行しても同じ結果。「閉じる」だけを出して閉じたとき一覧を取り直す。1-4）か。
## 99999 は含まない（付与の失敗は再試行を出す。5-7）。
static func is_final(error: AppError) -> bool:
	var type := classify(error)
	return (
		type == Type.NOT_FOUND
		or type == Type.ALREADY_RECEIVED
		or type == Type.ALREADY_DELETED
		or type == Type.EXPIRED
	)
