## タイトル画面の固定文言（client_design.md 0 節 j・6 節 PR9。純粋な関数）。
##
## 目的: 画面（presenter）が固定文字を持たず、ここから引く（他画面の `*_text.gd` と同じ形）。
##       旧実装では `title_presenter.gd` が文字列を直書きしていた（`*_text.gd` を持たない唯一の画面だった）ので、
##       tr() 移行に合わせてこのファイルへ抜き出した。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR9）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（mailbox_text.gd・notification_text.gd と同じ理由）。
## マスター更新失敗の文（master_failure_label・master_failure_toast）: 原因（CheckMasterDataResult.FailureReason の
##   int 値）ごとに label・toast のキーを引き、共通の「保存済みのデータで続行します」（continue_suffix）を
##   後ろに付ける（旧実装の `CONTINUE` 定数を文字列連結していたのと同じ組み立て）。未知の値・NONE は
##   unknown のキーに落ちる（旧実装と同じ分岐）。
class_name TitleText
extends RefCounted

## 原因（FailureReason の int 値）→ label のキー（continue_suffix は含まない。関数側で後ろに付ける）
const _MASTER_FAILURE_LABEL_KEYS := {
	CheckMasterDataResult.FailureReason.VERSION_UNAVAILABLE:
	"auth.title.master_failure_version_unavailable_label",
	CheckMasterDataResult.FailureReason.INVALID_DISTRIBUTION:
	"auth.title.master_failure_invalid_distribution_label",
	CheckMasterDataResult.FailureReason.DOWNLOAD_FAILED:
	"auth.title.master_failure_download_failed_label",
	CheckMasterDataResult.FailureReason.LOCAL_FAILED:
	"auth.title.master_failure_local_failed_label",
}
## 原因（FailureReason の int 値）→ toast のキー（_MASTER_FAILURE_LABEL_KEYS と対になる短い文）
const _MASTER_FAILURE_TOAST_KEYS := {
	CheckMasterDataResult.FailureReason.VERSION_UNAVAILABLE:
	"auth.title.master_failure_version_unavailable_toast",
	CheckMasterDataResult.FailureReason.INVALID_DISTRIBUTION:
	"auth.title.master_failure_invalid_distribution_toast",
	CheckMasterDataResult.FailureReason.DOWNLOAD_FAILED:
	"auth.title.master_failure_download_failed_toast",
	CheckMasterDataResult.FailureReason.LOCAL_FAILED:
	"auth.title.master_failure_local_failed_toast",
}


## 起動直後の状態表示（`.tscn` の既定値と同じキー。presenter が _ready で即座に上書きするが、
## エディタ上の値も翻訳キー表記に揃えるため同じキーを使う）。
static func loading() -> String:
	return TranslationServer.translate("auth.title.loading")


## 再試行ボタンの文字（`.tscn` 側は Control の自動翻訳に任せ、同じキーをそのまま text に置く）。
static func retry() -> String:
	return TranslationServer.translate("auth.title.retry")


static func checking_master() -> String:
	return TranslationServer.translate("auth.title.checking_master")


## マスター更新失敗の通知（Toast）のタイトル。
static func master_toast_title() -> String:
	return TranslationServer.translate("auth.title.master_toast_title")


static func signing_up() -> String:
	return TranslationServer.translate("auth.title.signing_up")


static func signing_in() -> String:
	return TranslationServer.translate("auth.title.signing_in")


static func fetching_game_data() -> String:
	return TranslationServer.translate("auth.title.fetching_game_data")


static func login_success() -> String:
	return TranslationServer.translate("auth.title.login_success")


## マスターの更新の進捗「マスターデータを更新中 (n/m)」。差し込みは 2 つだが、語順を変える要求がまだ無いので
## `%` 演算子をそのまま使う（5-1 節の既定案）。
static func downloading_progress(current: int, total: int) -> String:
	return TranslationServer.translate("auth.title.downloading_progress") % [current, total]


## マスター更新失敗の label（原因ごとの文 + 共通の続行の文）。
static func master_failure_label(reason: int) -> String:
	var key: String = _MASTER_FAILURE_LABEL_KEYS.get(
		reason, "auth.title.master_failure_unknown_label"
	)
	return TranslationServer.translate(key) + _continue_suffix()


## マスター更新失敗の Toast 本文（原因ごとの短い文 + 共通の続行の文）。
static func master_failure_toast(reason: int) -> String:
	var key: String = _MASTER_FAILURE_TOAST_KEYS.get(
		reason, "auth.title.master_failure_unknown_toast"
	)
	return TranslationServer.translate(key) + _continue_suffix()


## 「保存済みのデータで続行します」。label・toast の両方の末尾に付く共通の文。
static func _continue_suffix() -> String:
	return TranslationServer.translate("auth.title.continue_suffix")
