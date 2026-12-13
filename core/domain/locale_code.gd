## 言語コードの正規化（client_design.md 2-1）。状態を持たない純粋関数。
##
## 目的: OS のロケール表記（"ja_JP"・"en-US" など）や保存済みの値・ApiConfig.language() の戻り値を、
##       対応言語の "ja" / "en" の 2 値だけに揃える。l10n の照合・Accept-Language・翻訳ファイルの
##       切り替えが、すべてこの 2 値のどちらかであることを前提にできる。
## 未対応のロケール（例 "fr_FR"）・空文字は DEFAULT（"ja"）に落とす（ADR 0011 の未解決点 4 の決定）。
class_name LocaleCode
extends RefCounted

## 対応言語（要件・ADR 0011 で決まっている初期の 2 言語）
const SUPPORTED: Array[String] = ["ja", "en"]
## 未対応・未設定のときの既定（project.godot の locale/fallback と同じ値にそろえる。8 節未解決点 12）
const DEFAULT := "ja"


## locale を "ja" か "en" に正規化する。
## "_" "-" のどちらで区切られていても、先頭要素（言語部分）だけを見て小文字で比較する。
## 例: "ja_JP" → "ja"、"en-US" → "en"、"fr_FR" → "ja"（未対応）、"" → "ja"（未設定）。
static func normalize(locale: String) -> String:
	var head := locale.replace("-", "_").split("_")[0].to_lower()
	if head in SUPPORTED:
		return head
	return DEFAULT
