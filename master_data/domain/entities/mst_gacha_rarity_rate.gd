## ガチャの排出率マスター（mst_gacha_rarity_rate）の読み取りモデル（1 行 = 1 レアリティの率）。
##
## 目的: 排出率の表示の元になる値（client_design.md 1-6）。景品の重みから確率を計算しない（要件の決定 1）ので、
##       この列をそのまま持つ。
## 項目: id・mst_gacha_id・rarity（1〜5。5 が最高）・rate（1/10000 単位。300 = 3%。換算は GachaRateView）
class_name MstGachaRarityRate
extends RefCounted

var id: String = ""
var mst_gacha_id: String = ""
var rarity: int = 0
var rate: int = 0
