## 排出率の表示 1 行（レアリティと率）。gacha client_design.md 1-6。
##   rarity        レアリティ（5 が最高）
##   rate          マスターの値そのまま（1/10000 単位）
##   percent_text  表示の文字列（GachaRateView.format。例 "3%"）
class_name GachaRateRow
extends RefCounted

var rarity: int = 0
var rate: int = 0
var percent_text: String = ""
