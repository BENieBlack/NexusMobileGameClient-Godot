## 「通知の対象にする想定外のエラーか」を決める純粋関数（client_design 5-1。要件 F2・F3・Q1）。
##
## 流れ: 発生元が APP_ERROR なら AppError.Kind の表で決め、B 系統（SCRIPT_ERROR・PUSH_ERROR）は
## 種別を持たないので常に対象にする（WARNING 型は発生元に無いので、ここへ来ない）。
## 新しい AppError.Kind が足されたら、単体テストの網羅（全 Kind を回す）が落ちて判断を促す。
class_name UnexpectedErrorPolicy
extends RefCounted

## 通知の対象にする AppError.Kind。待てば直るもの（NETWORK・MAINTENANCE・SERVER_BUSY・RATE_LIMITED・
## CONFLICT）、利用者の操作で起きるもの（BUSINESS・SESSION_EXPIRED）、
## 想定内の失敗（SIGNATURE・LOCAL）、成功の値（NONE）は対象にしない。
const TARGET_KINDS: Array[AppError.Kind] = [
	AppError.Kind.SERVER_ERROR,
	AppError.Kind.PARSE,
	AppError.Kind.VALIDATION,
]


## 通知の対象なら true。kind は APP_ERROR のときだけ見る（B 系統は種別を持たない）。
static func is_target(source: ReportSource.Value, kind: AppError.Kind) -> bool:
	if source == ReportSource.Value.APP_ERROR:
		return kind in TARGET_KINDS
	return true
