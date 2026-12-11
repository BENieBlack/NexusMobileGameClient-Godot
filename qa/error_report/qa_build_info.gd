## QA の複製のビルド情報の置き場（client_design 3-2・8-1）。
##
## git に入れる版は常に空。QA の複製を作るツールが、複製の中のこのファイルだけを書き換える
## （KIND は "qa"、COMMIT はコミットの短縮形、BUILT_AT は生成時刻 UTC）。
## KIND は ReportGate が「QA の複製か」を見る一次の判別で、COMMIT・BUILT_AT は投稿の build 欄に使う
## （アプリの版の代わりの手がかり）。個人情報は入れない。
## 次の 3 行は、複製ツールが固定の文字列で探して置き換えるので、書式を変えない。
class_name QaBuildInfo
extends RefCounted

const KIND := ""
const COMMIT := ""
const BUILT_AT := ""
