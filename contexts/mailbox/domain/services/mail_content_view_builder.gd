## 添付（type・id・数量）を表示用の値（名前・絵の引き方）に直す service（client_design.md 5-4）。
##
## 規則（type ごと）:
##   item                     名前は mst_item(id) の名前。引けない・空 → 「<ラベル> (ID:<id>)」。絵は item・id
##                            （mst_item.type が引ければ item_type に入れる。カテゴリの絵のため）
##   gold・coin・food・wood・stone・iron（通貨系）
##                            名前は mst_item(id) の名前。引けない・空 → ラベル。絵は item に読み替えて id
##   それ以外（stamina・paid_diamond・unit・equipment・experience・alliance_points・custom・未知）
##                            名前はラベルだけ（マスターを引かない）。絵はその type・id のまま（unknown になる）
## ラベル: 受け取り結果の応答にはラベルが無いので、受け取り直前の一覧から (type, id) → ラベルの表を作って引く
##   （label_table_of）。表に無い・空のときは type の文字そのもの（落とさない）。
## マスター: MstItemRepository を引くのは表示のたび（件数は数件。キャッシュなし）。引けない・null は fallback。
## 例外にしない。Node に依存しない。
class_name MailContentViewBuilder
extends RefCounted

const TYPE_ITEM := "item"
## 絵の引き方（ItemIconResolver）が id で引くのは item・wallet だけ。通貨系の type は item に読み替える
## （GetLoginBonusDisplaysUseCase.WALLET_TYPES と同じ）
const WALLET_TYPES: Array[String] = ["gold", "coin", "food", "wood", "stone", "iron"]

var _mst_item_repository: MstItemRepository


func _init(mst_item_repository: MstItemRepository) -> void:
	_mst_item_repository = mst_item_repository


## 添付の一覧から (type, id) → ラベルの表を作る。空のラベルは入れない。
static func label_table_of(mails: Array[MailItem]) -> Dictionary:
	var table := {}
	for mail in mails:
		for content in mail.contents:
			if content.content_type_label != "":
				table[_key_of(content.content_type, content.content_mst_id)] = (
					content.content_type_label
				)
	return table


## contents（type・id・amount）を表示用の値にする（順序はそのまま。合算は表示側）。
func build_views(contents: Array[MailContent], labels: Dictionary) -> Array[MailContentView]:
	var views: Array[MailContentView] = []
	for content in contents:
		views.append(build_view(content, labels))
	return views


## 1 件分。labels は label_table_of の表。
func build_view(content: MailContent, labels: Dictionary) -> MailContentView:
	var type := content.content_type
	var id := content.content_mst_id
	var label := _label_of(content, labels)
	var is_wallet := WALLET_TYPES.has(type)
	if type != TYPE_ITEM and not is_wallet:
		return MailContentView.new(label, type, id, "", content.amount, type, id)
	var item := _lookup_item(id)
	var icon_type := TYPE_ITEM if is_wallet else type
	var item_type := item.type if item != null else ""
	var item_name := item.name if item != null else ""
	if item_name == "":
		# 引けない・名前が空。item は ID を添えて区別できるようにし、通貨系はラベルだけ
		item_name = "%s (ID:%s)" % [label, id] if type == TYPE_ITEM else label
	return MailContentView.new(item_name, icon_type, id, item_type, content.amount, type, id)


## ラベル。表に無い・空は type の文字そのもの。
func _label_of(content: MailContent, labels: Dictionary) -> String:
	var label: String = str(labels.get(_key_of(content.content_type, content.content_mst_id), ""))
	if label == "" and content.content_type_label != "":
		label = content.content_type_label
	return label if label != "" else content.content_type


## mst_item を引く。ID が空・Repository が null・行なしは null。
func _lookup_item(id: String) -> MstItem:
	if _mst_item_repository == null or id == "":
		return null
	return _mst_item_repository.get_by_id(id)


static func _key_of(type: String, id: String) -> String:
	return "%s|%s" % [type, id]
