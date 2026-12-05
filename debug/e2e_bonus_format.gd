## ログインボーナス画面の最後の状態の文字列化（e2e の E2E_RESULT 用。debug/ なので製品の複製には入らない）。
##
## 目的: E2EDriver が 1000 行（lint の上限）を超えないよう、状態管理を持たない整形の関数だけを分けた
##       （お知らせの e2e 引数を足すための場所づくり）。中身は E2EDriver にあったものと同じ。
class_name E2eBonusFormat
extends RefCounted


## ログインボーナス画面の状態を 1 つの文字列にする（E2E_RESULT 用。空白を含まない）。
## 形: `normal[<マス>,..]/vip[<マス>,..]/button=yes|no/rows=<今日配られた報酬の行数>`。
## マスは状態の 1 文字（T=今日・R=受け取り済み・F=未来・N=強調なし）で、スタンプを再生するマスは後ろに `!`。
## 段が無ければ `none`。文字の画面は `text_fallback/button=…/rows=…`。
static func format_bonus_state(screen: LoginBonusScreen, button_visible: bool) -> String:
	var button := "yes" if button_visible else "no"
	if screen.use_text_fallback:
		return "text_fallback/button=%s/rows=%d" % [button, screen.rewards.size()]
	return (
		"normal[%s]/vip[%s]/button=%s/rows=%d"
		% [_format_stage(screen.normal), _format_stage(screen.vip), button, screen.rewards.size()]
	)


static func _format_stage(stage: CalendarStageView) -> String:
	if stage == null:
		return "none"
	var letters := {
		CalendarCellView.State.TODAY: "T",
		CalendarCellView.State.RECEIVED: "R",
		CalendarCellView.State.FUTURE: "F",
		CalendarCellView.State.NEUTRAL: "N",
	}
	var parts: Array[String] = []
	for cell in stage.cells:
		parts.append(str(letters.get(cell.state, "?")) + ("!" if cell.play_stamp else ""))
	return ",".join(parts)


## E2E_RESULT: OK の末尾に足す文字列。入口ごとの最後の状態と受け取りの結果。画面を開かなかったら空。
static func bonus_result_suffix(states: Dictionary, receive_outcome: String) -> String:
	var suffix := ""
	for entry in ["login", "home"]:
		if states.has(entry):
			suffix += " bonus_%s=%s" % [entry, states[entry]]
	if suffix != "":
		suffix += " receive=%s" % receive_outcome
	return suffix
