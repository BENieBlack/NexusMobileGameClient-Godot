## 規約同意画面（agreement.tscn）の固定文字を作る静的関数
## （title-to-home/client_design.md 1-2・client-localization/client_design.md 6 節 PR11）。
##
## 目的: 画面（agreement_presenter.gd）が固定文字を直書きせず、ここから引く（他画面の `*_text.gd` と同じ形）。
##       旧実装は agreement_presenter.gd が文字列を直書きしていた（title_presenter.gd と同じ経緯。0 節 j）ので、
##       tr() 移行に合わせてこのファイルへ抜き出した。
## 翻訳: client-localization（docs/design/client-localization/client_design.md 6 節 PR11）で tr() に移行した。
##       `*_text.gd` は `static func` だけで Node のインスタンスを持たないので、`tr()`（`Object.tr()`）ではなく
##       `TranslationServer.translate(key)` を使う（title_text.gd・mailbox_text.gd と同じ理由）。
## retry()（「再試行」）は terms_viewer_text.gd と同じキー（agreement.common.retry）を引く。どちらの画面にも
## 出る同じ文言のため、翻訳ファイルの行を増やさず共有する（mailbox.common.retry と同じ考え方）。
class_name AgreementText
extends RefCounted


## 画面見出し（`.tscn` 側は Control の自動翻訳に任せ、同じキーをそのまま text に置く）。
static func title() -> String:
	return TranslationServer.translate("agreement.list.title")


## 取得中の状態表示（`.tscn` の既定値と同じキー。presenter が _load で上書きするが、エディタ上の値も
## 翻訳キー表記に揃えるため同じキーを使う）。
static func loading() -> String:
	return TranslationServer.translate("agreement.list.loading")


## 規約カードの「確認する」ボタン（カードはコードで作るので、ここから引いて text に入れる）。
static func confirm_button() -> String:
	return TranslationServer.translate("agreement.list.confirm_button")


## 「すべての規約に同意して続ける」ボタン。
static func agree_all() -> String:
	return TranslationServer.translate("agreement.list.agree_all")


## 再試行ボタン（terms_viewer_text.gd の retry() と同じキーを引く）。
static func retry() -> String:
	return TranslationServer.translate("agreement.common.retry")


## 送信中の状態表示。
static func sending() -> String:
	return TranslationServer.translate("agreement.list.sending")
