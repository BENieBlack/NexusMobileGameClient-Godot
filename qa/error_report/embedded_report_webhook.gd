## QA の複製に埋め込む通知先（webhook）の置き場（client_design 3-2・7-2）。
##
## git に入れる版は常に空（値を書いてコミットしない）。QA の複製を作るツール（prepare_qa_project.py）が、
## 複製の中のこのファイルだけを 1 行書き換える。製品の複製には qa/ ごと入らない。
## 読むのは ReportWebhookSource だけ。webhook を置く場所はここ 1 か所だけにする（7-5）。
## 次の 1 行は、複製ツールが固定の文字列で探して置き換えるので、書式（空白・引用符）を変えない。
class_name EmbeddedReportWebhook
extends RefCounted

const VALUE := ""
