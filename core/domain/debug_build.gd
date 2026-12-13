## 実行中のバイナリが debug ビルドかを返すだけの状態なしの純粋関数（LocaleCode・ServerDatetime と同じ置き場）。
##
## 目的: 「debug ビルドか」の判定を 1 か所に置き、呼び出し元ごとに OS.is_debug_build() を直接書いて
##       実装を複製しないため。複数の層（core/data の TransportPolicy、core/presentation の
##       ErrorMessages）が同じ判定を使うが、presentation は core/data を参照できない（規則 P1）ため、
##       どちらからも参照できる core/domain に置く。
## 使う場所:
##   core/data/config/transport_policy.gd の allow_insecure_default()
##     （「製品は https / wss のみ」の定義の土台。設計: release-transport-security）
##   core/presentation/error_messages.gd の _show_server_message()
##     （本番では BUSINESS・MAINTENANCE のサーバー message を補助表示しない判定の土台。ADR 0011 (b)）
class_name DebugBuild
extends RefCounted


## 実行中のバイナリが debug ビルドか（エディタ実行・debug のエクスポート・ヘッドレス = true、
## release のエクスポート = false）。
static func is_debug() -> bool:
	return OS.is_debug_build()
