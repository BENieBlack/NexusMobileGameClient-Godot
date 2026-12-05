## DocumentUrl.resolve の単体テスト。純関数なので入力と出力の文字列だけを比べる。
## 規約の resolve_url のケースを移したもの（AgreementDocumentHttpRepository.resolve_url は委譲で残る）。
extends GdUnitTestSuite

const ORIGIN := "http://localhost:8090"


## 期待: 絶対 URL はそのまま、"/" 始まりは origin に付ける（末尾の / は重ねない）。
func test_resolve_absolute_and_relative() -> void:
	assert_str(DocumentUrl.resolve("https://example.com/t.html", ORIGIN)).is_equal(
		"https://example.com/t.html"
	)
	assert_str(DocumentUrl.resolve("http://example.com/t.html", ORIGIN)).is_equal(
		"http://example.com/t.html"
	)
	assert_str(DocumentUrl.resolve("/legal/a.html", ORIGIN)).is_equal(ORIGIN + "/legal/a.html")
	assert_str(DocumentUrl.resolve("/legal/a.html", ORIGIN + "/")).is_equal(
		ORIGIN + "/legal/a.html"
	)


## 期待: 前後の空白は取り除いて解決する。
func test_resolve_trims_spaces() -> void:
	assert_str(DocumentUrl.resolve("  /a.html \n", ORIGIN)).is_equal(ORIGIN + "/a.html")


## 期待: 空・相対（/ なし）・プロトコル相対（//）・http 以外のスキームは不正（空文字）。
func test_resolve_invalid() -> void:
	for bad in [
		"", "  ", "terms/a.html", "//evil.example/a.html", "javascript:alert(1)", "ftp://x/y"
	]:
		assert_str(DocumentUrl.resolve(bad, ORIGIN)).is_equal("")


## 期待: AgreementDocumentHttpRepository.resolve_url は DocumentUrl.resolve と同じ結果を返す（委譲）。
func test_agreement_resolve_url_delegates() -> void:
	for url in ["https://a.test/x", "/legal/a.html", "//evil/x", ""]:
		assert_str(AgreementDocumentHttpRepository.resolve_url(url, ORIGIN)).is_equal(
			DocumentUrl.resolve(url, ORIGIN)
		)
