## 規約の閲覧画面（terms_viewer.tscn）の固定文字を作る静的関数
## （title-to-home/client_design.md 1-2・client-localization/client_design.md 6 節 PR11）。
##
## 目的: 画面（terms_viewer_presenter.gd）が固定文字を直書きせず、ここから引く（他画面の `*_text.gd` と同じ形）。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR11）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（title_text.gd・mailbox_text.gd と同じ理由）。
## 取得できない内容の文言（content_unreadable_message）は terms_viewer_presenter.gd に残したまま
## （PR3 で const → static func にした置き場を変えない。client_design.md 0 節 m）。ここには新規の文言だけを置く。
## retry()（「再試行」）は agreement_text.gd と同じキー（agreement.common.retry）を引く（同じ理由はそちら参照）。
class_name TermsViewerText
extends RefCounted


## 取得中の状態表示（`.tscn` の既定値と同じキー。presenter が _load で上書きするが、エディタ上の値も
## 翻訳キー表記に揃えるため同じキーを使う）。
static func loading() -> String:
	return TranslationServer.translate("agreement.terms_viewer.loading")


## 再試行ボタン（agreement_text.gd の retry() と同じキーを引く）。
static func retry() -> String:
	return TranslationServer.translate("agreement.common.retry")


## 「ブラウザで開く」ボタン（取得に失敗したときの逃げ道）。
static func open_browser() -> String:
	return TranslationServer.translate("agreement.terms_viewer.open_browser")


## 「閉じる」ボタン。
static func close() -> String:
	return TranslationServer.translate("agreement.terms_viewer.close")
