## CheckMasterDataUseCase.handle() の結果（client_design.md 5 節）。
##
## status:
##   UP_TO_DATE  更新不要
##   UPDATED     差分を取得して DB を切り替えた
##   IN_PROGRESS 別の同期が実行中のため何もしなかった（更新済みの意味ではない。呼び出し側は結果を
##               待たずに続けてよい。実行中の同期は、終了後に 1 回だけ再実行される）
##   FAILED      更新できなかった。端末は同梱（または前回取得済み）の DB のまま。呼び出し元（タイトル）は
##               止めずに続行し、通知する。ok = false で、error に理由（AppError）が入る
## message: 人が読む補足（ログ・通知用）。
## failure_reason: FAILED の原因（呼んだ段階で決める。AppError.Kind からは導かない）。FAILED 以外は NONE。
##   タイトルが原因ごとの文を出し分ける（client_design.md 5 節「失敗の種類」）。
class_name CheckMasterDataResult
extends Result

enum Status { UP_TO_DATE, UPDATED, FAILED, IN_PROGRESS }

## FAILED の原因。
##   NONE                 原因なし（FAILED 以外。FAILED では通常付かず、付いたら従来文で表示する防御）
##   VERSION_UNAVAILABLE  version の取得に失敗（更新があるか分からない）
##   INVALID_DISTRIBUTION 更新ありなのに master.tables が空（配信内容の異常）
##   DOWNLOAD_FAILED      テーブルのダウンロードに失敗（更新があることは分かっている）
##   LOCAL_FAILED         保存・DB の切り替えに失敗（端末側の失敗）
enum FailureReason {NONE, VERSION_UNAVAILABLE, INVALID_DISTRIBUTION, DOWNLOAD_FAILED, LOCAL_FAILED}

var status: Status = Status.UP_TO_DATE
var message: String = ""
var failure_reason: FailureReason = FailureReason.NONE


func _init(
	p_status: Status = Status.UP_TO_DATE,
	p_message: String = "",
	p_error: AppError = null,
	p_reason: FailureReason = FailureReason.NONE
) -> void:
	super(p_status != Status.FAILED, p_error)
	status = p_status
	message = p_message
	failure_reason = p_reason
