## e2e の偽の失敗の ApiResult を作る（デバッグ専用。debug/ なので製品の複製には入らない）。
##
## 目的: E2EDriver が 1000 行（lint の上限）を超えないよう分けた。login・ログインボーナス・メール・お知らせの
##       偽の失敗（--e2e-fail-login / --e2e-fail-bonus / --e2e-mailbox-fail /
##       --e2e-information-fail）が同じ種別の指定を使う。
class_name E2eFakeFailure
extends RefCounted


## 種別から偽の失敗の ApiResult を作る（503 / 409 / 429 / 500 / parse / 1700（日跨ぎ）/ それ以外は network）。
## 500 と parse は想定外のエラー（SERVER_ERROR・PARSE）で、QA の通知ダイアログの確認に使う（error-report-to-slack 8-3）。
static func make(kind: String) -> ApiResult:
	match kind:
		"503":
			var maintenance := ApiResult.make_error(AppError.Kind.MAINTENANCE, 503)
			maintenance.maintenance = {
				"title": "メンテナンス中",
				"message": "ただいまメンテナンス中です",
				"end_at": "2099-01-01 00:00:00",
			}
			return maintenance
		"409":
			return ApiResult.make_error(AppError.Kind.CONFLICT, 409)
		"429":
			var limited := ApiResult.make_error(AppError.Kind.RATE_LIMITED, 429)
			limited.retry_after = 5
			return limited
		"1700":
			# 日跨ぎ（gacha の draw の再ログインの流れの確認。サーバーが実際に返すかは確かめない）。
			# BUSINESS の HTTP 状態は 299（ApiResponseClassifier.HTTP_BUSINESS_ERROR）
			var day_changed := ApiResult.make_error(
				AppError.Kind.BUSINESS, ApiResponseClassifier.HTTP_BUSINESS_ERROR
			)
			day_changed.error_code = 1700
			return day_changed
		"500":
			return ApiResult.make_error(AppError.Kind.SERVER_ERROR, 500)
		"parse":
			return ApiResult.make_error(AppError.Kind.PARSE, 200)
		_:
			return ApiResult.make_error(AppError.Kind.NETWORK)
