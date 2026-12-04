## 製品用の複製に埋め込む署名の鍵の置き場（client_design.md 3 節）。
##
## git に入れる版は常に空（鍵を書いてコミットしない）。製品用の複製（make release-product）を作るときに、
## tools/prepare_release_project.py が複製の中のこのファイルだけを鍵入りの 1 行に書き換える。
## 元の作業ツリーのこのファイルは書き換わらない。読むのは ClientSecretSource だけ。
## 次の 1 行は、複製ツールが固定の文字列で探して置き換えるので、書式（空白・引用符）を変えない。
extends RefCounted

const VALUE := ""
