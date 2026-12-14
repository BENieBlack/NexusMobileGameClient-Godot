## TransportPolicy の単体テスト（release-transport-security 設計 3-3）。
## 製品相当（allow_insecure = false）と debug 相当（true）を引数で注入して確かめる（OS.is_debug_build() は呼ばない）。
## 後半は ApiConfig の解決後の URL（環境変数・[nexus] の値）が製品で拒否されること。
extends GdUnitTestSuite

const ENVS := [
	ApiConfig.ENV_API_BASE_URL,
	ApiConfig.ENV_REVERB_HOST,
	ApiConfig.ENV_REVERB_PORT,
	ApiConfig.ENV_REVERB_SCHEME,
	ApiConfig.ENV_REVERB_APP_KEY,
]
const SETTINGS := [
	ApiConfig.SETTING_API_BASE_URL,
	ApiConfig.SETTING_REVERB_HOST,
	ApiConfig.SETTING_REVERB_PORT,
	ApiConfig.SETTING_REVERB_SCHEME,
	ApiConfig.SETTING_REVERB_APP_KEY,
]

var _saved_settings: Array = []


func before_test() -> void:
	_saved_settings = []
	for name in SETTINGS:
		_saved_settings.append(ProjectSettings.get_setting(name, null))
		ProjectSettings.set_setting(name, null)
	for name in ENVS:
		OS.unset_environment(name)


func after_test() -> void:
	for i in SETTINGS.size():
		ProjectSettings.set_setting(SETTINGS[i], _saved_settings[i])
	for name in ENVS:
		OS.unset_environment(name)


# --- check（純粋関数） ---


## 前提: 製品相当。期待: https / wss は可（localhost も可。特別扱いしない）。
func test_release_allows_https_and_wss() -> void:
	for url in [
		"https://api.example.com/api",
		"wss://reverb.example.com:443/app/k",
		"https://localhost:8090/api",
		"https://127.0.0.1/api",
	]:
		assert_str(TransportPolicy.check(url, false)).is_equal(TransportPolicy.REASON_NONE)
		assert_bool(TransportPolicy.is_allowed(url, false)).is_true()


## 前提: 製品相当。期待: http / ws は不可（localhost でも）。理由は insecure_scheme。
func test_release_rejects_http_and_ws() -> void:
	for url in [
		"http://api.example.com/api", "ws://reverb.example.com/app/k", "http://localhost:8090/api"
	]:
		assert_str(TransportPolicy.check(url, false)).is_equal(
			TransportPolicy.REASON_INSECURE_SCHEME
		)
		assert_bool(TransportPolicy.is_allowed(url, false)).is_false()


## 前提: 空・スキーム無し・ftp・大文字スキーム・前後の空白・ホスト無し。期待: どちらのモードでも不可（invalid_url）。
func test_malformed_is_rejected_in_both_modes() -> void:
	for url in [
		"",
		"api.example.com/api",
		"//api.example.com",
		"ftp://api.example.com",
		"HTTPS://api.example.com",
		"Http://api.example.com",
		" https://api.example.com",
		"https://api.example.com ",
		"https://",
		"https:///api",
		"https://:8090/api",
		"://host",
	]:
		for allow in [false, true]:
			assert_str(TransportPolicy.check(url, allow)).is_equal(
				TransportPolicy.REASON_INVALID_URL
			)


## 前提: debug 相当。期待: http / ws も可。
func test_debug_allows_http_and_ws() -> void:
	for url in ["http://localhost:8090/api", "ws://localhost:8080/app/k", "https://a.example.com"]:
		assert_bool(TransportPolicy.is_allowed(url, true)).is_true()


## 理由コード・メッセージに URL の値が入らない。
func test_reason_and_message_do_not_contain_url() -> void:
	var url := "http://secret-host.example/api?token=abc"
	var reason := TransportPolicy.check(url, false)
	var message := TransportPolicy.message_for(reason)
	assert_bool("secret-host" in reason or "abc" in reason).is_false()
	assert_bool("secret-host" in message or "abc" in message).is_false()
	assert_str(message).is_equal(TranslationServer.translate("error.insecure_transport"))


## MasterBaseUrl.allow_insecure_default() は TransportPolicy と同じ（定義は 1 つ）。
func test_master_base_url_uses_same_definition() -> void:
	assert_bool(MasterBaseUrl.allow_insecure_default()).is_equal(
		TransportPolicy.allow_insecure_default()
	)
	assert_bool(TransportPolicy.allow_insecure_default()).is_equal(OS.is_debug_build())


# --- 環境変数・[nexus] の値（解決後の URL を検査する） ---


## 前提: 環境変数の API のベース URL が http。期待: 製品は拒否、debug は通る。https は製品でも通る。
func test_env_api_base_url_http_rejected_in_release() -> void:
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "http://api.example.com/api")
	assert_bool(TransportPolicy.is_allowed(ApiConfig.api_base_url(), false)).is_false()
	assert_bool(TransportPolicy.is_allowed(ApiConfig.broadcasting_auth_url(), false)).is_false()
	assert_bool(TransportPolicy.is_allowed(ApiConfig.api_base_url(), true)).is_true()
	OS.set_environment(ApiConfig.ENV_API_BASE_URL, "https://api.example.com/api")
	assert_bool(TransportPolicy.is_allowed(ApiConfig.api_base_url(), false)).is_true()
	assert_bool(TransportPolicy.is_allowed(ApiConfig.broadcasting_auth_url(), false)).is_true()


## 前提: [nexus] の api_base_url が http。期待: 製品は拒否。
func test_setting_api_base_url_http_rejected_in_release() -> void:
	ProjectSettings.set_setting(ApiConfig.SETTING_API_BASE_URL, "http://api.example.com/api")
	assert_bool(TransportPolicy.is_allowed(ApiConfig.api_base_url(), false)).is_false()
	assert_bool(TransportPolicy.is_allowed(ApiConfig.api_base_url(), true)).is_true()


## 前提: 環境変数の Reverb のスキームが ws・http・不正値（空でない）。
## 期待: 解決後の ws_url が ws になり、製品は拒否（不正値を黙って通さない）。debug は従来どおり ws で通る。
## wss・https は製品でも通る。
func test_env_reverb_scheme_ws_or_invalid_rejected_in_release() -> void:
	for scheme in ["ws", "http", "foo", "ftp"]:
		OS.set_environment(ApiConfig.ENV_REVERB_SCHEME, scheme)
		assert_str(ApiConfig.reverb_scheme()).is_equal("ws")
		assert_bool(TransportPolicy.is_allowed(ApiConfig.reverb_ws_url(), false)).is_false()
		assert_bool(TransportPolicy.is_allowed(ApiConfig.reverb_ws_url(), true)).is_true()
	for scheme in ["wss", "https", "WSS"]:
		OS.set_environment(ApiConfig.ENV_REVERB_SCHEME, scheme)
		assert_bool(TransportPolicy.is_allowed(ApiConfig.reverb_ws_url(), false)).is_true()


## 前提: [nexus] の reverb_scheme が ws・不正値。期待: 製品は拒否、wss は通る。
func test_setting_reverb_scheme_ws_or_invalid_rejected_in_release() -> void:
	for scheme in ["ws", "foo"]:
		ProjectSettings.set_setting(ApiConfig.SETTING_REVERB_SCHEME, scheme)
		assert_bool(TransportPolicy.is_allowed(ApiConfig.reverb_ws_url(), false)).is_false()
	ProjectSettings.set_setting(ApiConfig.SETTING_REVERB_SCHEME, "wss")
	assert_bool(TransportPolicy.is_allowed(ApiConfig.reverb_ws_url(), false)).is_true()


## DocumentUrl.resolve は http:// の絶対 URL もそのまま返す（接続先の検査は送信前の TransportPolicy が行う）。
func test_document_url_http_absolute_is_rejected_by_policy() -> void:
	var resolved := DocumentUrl.resolve(
		"http://cdn.example.com/terms.html", "https://api.example.com"
	)
	assert_str(resolved).is_equal("http://cdn.example.com/terms.html")
	assert_bool(TransportPolicy.is_allowed(resolved, false)).is_false()
