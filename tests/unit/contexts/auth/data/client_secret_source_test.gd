## ClientSecretSource（署名の鍵の読み順）と、スタブ EmbeddedClientSecret の単体テスト。
## 鍵の値は使わない。テスト用の明らかなダミー値だけを渡す（環境変数にも触れない）。
extends GdUnitTestSuite


## 前提: 埋め込み値あり・環境変数もあり。操作: resolve。
## 期待: 埋め込み値を返す（製品は環境変数を見ない。開発者のシェルが製品の挙動を変えない）。
func test_embedded_value_wins_over_env() -> void:
	assert_str(ClientSecretSource.resolve("embedded-secret", "env-secret")).is_equal(
		"embedded-secret"
	)
	assert_str(ClientSecretSource.resolve("embedded-secret", "")).is_equal("embedded-secret")


## 前提: 埋め込み値が空で、環境変数あり。操作: resolve。
## 期待: 環境変数の値を返す（開発・録画）。
func test_env_value_is_used_when_embedded_is_empty() -> void:
	assert_str(ClientSecretSource.resolve("", "env-secret")).is_equal("env-secret")


## 前提: どちらも空。操作: resolve。
## 期待: ""（鍵が無い）。
func test_empty_when_both_are_empty() -> void:
	assert_str(ClientSecretSource.resolve("", "")).is_empty()


## 前提: 前後に空白のある値。操作: resolve。
## 期待: 加工しない（サーバーが環境変数をそのまま使うのに揃える）。
func test_value_is_not_trimmed() -> void:
	assert_str(ClientSecretSource.resolve("", " env-secret\n")).is_equal(" env-secret\n")


## 前提: git に入れる版のスタブ。操作: VALUE を読む。
## 期待: 空（鍵を書いてコミットしていない）。値を書くとこのテストが落ちる。
## 製品用の複製だけが、複製の中のスタブを書き換える。
func test_committed_stub_value_is_empty() -> void:
	assert_str(ClientSecretSource.EmbeddedClientSecret.VALUE).is_empty()
