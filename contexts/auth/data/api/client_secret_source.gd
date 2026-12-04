## 署名の鍵を読む入口（client_design.md 3-2・4 節）。
##
## 目的: ClientSignature が使う鍵の出どころを 1 か所に集める。鍵の値・一部・長さをログや print に出さない。
## 読む順: ① 埋め込み値（EmbeddedClientSecret.VALUE。製品用の複製だけ空でない）
##         ② 環境変数 NEXUS_CLIENT_SECRET（開発・録画）
##         ③ どちらも空なら ""（鍵が無い）
## 値の前後の空白は加工しない（サーバーが環境変数をそのまま使うのに揃える）。空かどうかしか見ない。
class_name ClientSecretSource
extends RefCounted

const EmbeddedClientSecret := preload("res://contexts/auth/data/api/embedded_client_secret.gd")

## 開発・録画で鍵を渡す環境変数の名前（名前は秘密ではない）
const ENV_NAME := "NEXUS_CLIENT_SECRET"


## 実行時に使う鍵を返す。無ければ ""。
static func read() -> String:
	return resolve(EmbeddedClientSecret.VALUE, OS.get_environment(ENV_NAME))


## 埋め込み値が空でなければそれ、無ければ環境変数の値。どちらも空なら ""。
## 環境に触れない純粋関数（テストが全組み合わせを確かめる）。
static func resolve(embedded_value: String, env_value: String) -> String:
	if embedded_value != "":
		return embedded_value
	return env_value
