# コーディング規約

## 言語・フレームワーク

- **言語**: GDScript (Godot 4)
- **命名規則**: snake_case（変数・関数・ファイル名）、PascalCase（クラス名）

## GDScript規約

### 変数・関数名

```gdscript
# ✅ Good: snake_case
var auth_token: String = ""
func get_user_data() -> Dictionary:

# ❌ Bad
var authToken: String = ""
func GetUserData() -> Dictionary:
```

### 型アノテーション

```gdscript
# ✅ Good: 型を明示する
var is_logged_in: bool = false
var auth_token: String = ""
func set_auth_data(access_token: String, p_refresh_token: String, data: Dictionary) -> void:

# ❌ Bad: 型なし
var is_logged_in = false
func set_auth_data(token, data):
```

- 型なしの `var`（`var x = 1`・初期値なしの `var x`）は書かない。`var x: int = 1` か `var x := 1` にする。依存検査の規則 V2 が `app/ core/ master_data/ contexts/` を調べる（違反は 0 件で、許可リストには無い。新しく足さない）
- 可変の `static var` は使わない（規則 V1。違反は 0 件。状態を static に持たせると、テストの間で値が残る）。`RegEx` のキャッシュ（`static var _名前: RegEx`）だけ許す
- ファイルの大きさの目安: presenter・`app/`・`core/presentation/` と `reverb_client.gd`（`F1_EXTRA_FILES`。再接続・再開を `ReverbReconnect` に切り出して 400 行以下にした）は 400 行以下（規則 F1）。presenter は 400 行を超える既存のファイルが無い（mailbox・notification・information・login_bonus は分割済み。許可リスト `tools/dependency_pending.txt` に F1 の行は無い）。超えそうなら責務ごとに部品へ切り出す

### シグナル定義

```gdscript
# ✅ Good: 引数に型を付ける
signal auth_completed(access_token: String, refresh_token: String, user_data: Dictionary)
signal request_failed(error: String)
```

### コメント

コメントは日本語で書く。目的は「処理の内容と流れ、そしてなぜそうしたかが、コードを追わなくても分かる」こと。

#### 基本の書き方

```gdscript
# ✅ Good: 日本語でコメントを書く
## デバイスIDをリセット（新しいUUIDを生成）
func reset_device_id() -> void:

## HTTPリクエスト完了時のコールバック
func _on_request_completed(...) -> void:
```

#### 規約

1. **ファイル冒頭**: 何のためのファイルか、全体の流れ（番号付きの手順）、使い方・入出力・終了コードを書く。設計の根拠（`.claude/architecture.md` の節など）を参照する
2. **関数・クラス**: GDScript は `##` のドキュメントコメント、Python は docstring。何をするか、引数、戻り値、失敗時の扱い（例外・エラー値）を書く。呼び出し側が知るべき前提も書く
3. **処理のかたまりごとに見出しコメント**: 長い関数は `# --- 1. 〜 ---` のように手順を番号で区切り、なぜその処理が要るのかを書く。流れが追えるようにする
4. **why を書く**: コードを日本語に言い換えるだけのコメント（`# i を 1 増やす`）は書かない。判断の理由、除外・例外・順序が重要な理由、落とし穴（Godot のバージョン依存、誤検出を避ける理由）を書く
5. **ルール・正規表現・マジックナンバー・固定値**: それが何で、なぜその値かを書く。正規表現は何にマッチさせたいかを具体例つきで書く
6. **データ構造**: 辞書やタプルの形（キーと意味）をコメントで示す
7. **テスト**: 各テストに「前提 → 操作 → 期待」を 1〜3 行で書く。なぜそのケースが必要か（どの違反・誤検出を守るか）も書く
8. **設定ファイル（Makefile・CI）**: 各ターゲット・各ステップの目的、依存関係、前提の環境変数、失敗時の挙動を書く
9. **更新**: コメントがコードと食い違ったら、コメントも直す。古くなる情報（行数、ファイル数）は書かない

#### 書き方の例（見出しコメントと why）

```gdscript
## 保存済みのトークンでログインし、失敗したら再ログインへ回す。
## 戻り値: 成功なら true。通信エラーは例外にせず false を返し、理由は error_message に入れる。
func try_login() -> bool:
	# --- 1. 保存済みのトークンを読む ---
	# 起動のたびに通信すると遅いので、まずローカルを見る

	# --- 2. 期限を確かめる ---
	# 期限切れのトークンでサーバーへ送ると 401 になり、再試行が 1 回無駄になるため先に弾く
```

#### 外部ライブラリ

`addons/` 配下は外部ライブラリなので、コメントを足さない。

## ログ（push_error と push_warning）

使い分けは「起きてはならないことか、起きうるが続けられることか」で決める。画面に出す失敗は `AppError`・`Result` で返し、ログは開発者が気づくための補助にする（ログだけで失敗を伝えない）。

### 基準

| 使うもの | いつ | 例 |
| --- | --- | --- |
| `push_error` | **起きてはならないこと**。直せるのは開発者だけで、同じ操作を繰り返しても直らない。次のどれか: (1) 契約の未実装（基底クラスのメソッド）、(2) 呼び出し側のバグ（null・未設定・順序違いなど、型や引数の前提違反）、(3) 製品の前提を満たさない必須の設定・接続先（https / wss でない、X-Platform をサーバーが 99003 で拒否した（`core/data/http/api_client.gd:298`））、(4) 到達しないはずの分岐（存在しないシーンへの遷移） | `push_error("未実装: X.y")`（`core/domain/clock.gd`。書き方は architecture.md 7 節）、https でない接続先（`core/data/http/api_client.gd`）、`SceneRouter` の遷移失敗（`app/scene_router.gd`） |
| `push_warning` | **起きうるが、既定値・空・読み飛ばし・停止のいずれかで続けられること**。外部入力・通信・保存データ・端末の状態の異常、想定内の縮退、使える既定のある設定値の不正 | 保存ファイルを読めず空扱い（`contexts/information/data/repositories/local_information_read_repository.gd`）、応答の型違い・読めない行を捨てる（`core/domain/json_reader.gd`）、設定値が不正で OS の既定へ戻す（`core/data/config/api_config.gd`）、WebSocket の接続失敗・再接続の上限（`contexts/notification/data/realtime/reverb_client.gd`） |
| `print` | 経過の記録。新規のコードでは、失敗の通知に `print` を使わない（`push_error` / `push_warning` か `AppError`）。既存の `print` は個別に見直す | 接続状況の記録 |

- QA の通知（`qa/`。error-report-to-slack）は、`push_error` の例にも使い分けの基準にも含めない。QA の複製だけが `push_error` を捕まえて通知するが、通知の有無で `push_error` と `push_warning` の選び方を変えない（通知されるから `push_error` にする、通知を避けるために `push_warning` にする、をしない）。`qa/` 自身は `push_error` を使わない（再帰を避ける。設計 4 節）

迷ったときの問い（**問 3 が優先**。問 3 に当たっても、組み立ての誤りで常に起きるなら問 1 の `push_error`）:

1. 呼び出し側のコードを直せば起きなくなるか。はい → `push_error`
2. 製品の設定・ビルドが正しければ起きないか（環境・設定の誤り）。はい → `push_error`
3. 正しいコードと設定でも、相手・端末・保存データ・タイミング次第で起きるか。はい → `push_warning`

境界の指針:

- **引数が null・空の不正（呼び出し側が必ず渡せるもの）**: `push_error`。現状の例は `ReverbClient.start()` の `endpoint` が null のみ（`ApiConfig.reverb_endpoint()` が必ず渡すので、null は組み立てのバグ）。UseCase・Repository が受ける依存の null は実コードに例が無く、新規で出たときの指針
- **成功の結果に失敗用のメソッドを呼ぶ**（`ApiResult.to_app_error` など）: 呼び出し側の誤りなので `push_error`。戻り値は安全な値を返して続ける
- **状態しだいで起きる前提の未成立**（未接続での購読解除、接続の識別子（`_socket_id`）が届く前の認証）: 通信の順序・切断との競合で正しいコードでも起きうるので `push_warning`。組み立ての順序の誤りで常に起きるものは `push_error`。1 つの条件に両方が混ざるときは分ける。例: `reverb_client.gd` の認証の前提は `_socket_id == "" or _user_id == ""` で、`_socket_id` の空はタイミング（warning）、`_user_id` の空は呼び出し側のバグ（error）
- **必須の設定の欠落**（署名の鍵なし）: `push_warning`。鍵が空なら送信せず `AppError`（`LOCAL`）を返して続ける想定内の縮退であり、開発では環境変数の未設定が普通にある。製品の複製は、鍵・接続先の環境変数が足りなければ `make release-product` / `make verify-product` が失敗して作れないので、実行時の `push_error` に頼らない
- **設定値の不正とサーバーの拒否は別**: 使える既定がある設定値の不正（X-Platform の上書き。`api_config.gd:144`）は既定へ戻すので `push_warning`。その値をサーバーが拒否した（99003）のはクライアント設定の誤りなので `push_error`。既定が無く続けられない設定も `push_error`
- **起動を続けられる初期化の失敗**（マスター DB を開けない）: `push_warning`
- **ローカル保存の読み書きの失敗**: `push_warning`（メモリには保持して続ける）
- **サーバーの応答の異常**（本文の形違い・読めない行）: `push_warning`

### 運用

- 注: 基準を入れたときの不揃いは揃えた。(1) `ReverbClient.start()` の endpoint が null・`ApiResult.to_app_error` を成功の結果に呼ぶ・`_authenticate_channel` の前提の混在（テストは `reverb_client_log_test.gd`・`api_result_log_test.gd`）。(2) `master_database.gd` の「同梱 SQLite を開けません」は起動を続けられる初期化の失敗なので `push_warning` に変えた（呼び出し側 `app_context.gd` も warning で続ける。テストは `master_database_log_test.gd`）。「SQLite プラグインが利用できません」はビルド構成の誤りなので `push_error` のまま。(3) `ReverbClient.subscribe_guild` の `_socket_id == "" or _access_token == ""` は `push_warning` のまま。`_socket_id` の空は接続前のタイミング、`_access_token` の空は `stop()` で消えるため切断との競合でも起きるため（現状は呼び出し元がない）。呼び出し元ができたとき、組み立ての誤りで常に起きる条件があれば分けて `push_error` にする。判断待ちの不揃いは残っていない
- 同じ原因で毎回出る `push_error` は、1 起動に 1 回へ絞ることが多い（例: `api_client.gd` の `_transport_error_logged`）
- 禁止（新規のコードに適用する）: 秘密（署名の鍵・トークン・パスワード）、URL・接続先（app_key を含む）、端末 ID（device_id）、応答の本文は、値をログに出さない。秘密でない設定値（X-Platform の値など）は出してよい。秘密・本文の代わりには「何が・どの件数で」を書く。`TransportPolicy`・`ReverbClient` は、製品も debug も URL・接続先をログに出さない
- 文言の先頭に出所を付けてよい（`[Reverb]`、`JsonReader:` など）。契約の未実装は `未実装: クラス名.メソッド名`
- テスト: GdUnit4（6.2.3）は `push_error` を失敗として数える設定（`GdUnitSettings.REPORT_PUSH_ERRORS`）を持つが、既定は無効で、このリポジトリは変えていない。つまり `make test` では `push_error` / `push_warning` が出てもテストは失敗しない。意図して出すログは `assert_error(...).is_push_error(...)` で検証できるが、既存テストは使っておらず、ログが出ること自体はテストしない。戻り値（空・`AppError`・`false`）と、ログを出す分岐に入ったことを検証する。本文に値が載らないことはコードレビューで見る（例: `tests/unit/master_data/data/version_response_test.gd` の注記）
- 製品ビルドでも `push_error` / `push_warning` は Godot の標準の出力（標準エラー・ログファイル）に出る。実機での扱いは未確認（クライアント再評価・実機確認 `docs/DEVICE_CHECKS.md` の C 群の機会に確かめる）

## 画面に重ねる部品（ウィンドウ・ポップアップ・ダイアログ・結果表示など）

画面（シーン）の上に重ねて出す部品の規約。個々の部品の中身・文言・寸法は各機能の `docs/design/<機能>/client_design.md` が正本で、ここには**共通の規則と理由**だけを書く。前例は mailbox の詳細・結果・確認（`MailboxOverlayFlow`。`OverlayHost` の ACTION）、information のお知らせ本文、home のスタミナのポップアップ、`Toast`。

### 規則

1. **作り方**: Godot の `Popup`・`PopupPanel`・`AcceptDialog`（ウィンドウ系）は使わない。自前の `Control`（`PanelContainer` など）を、画面と**同じ `.tscn` の子**として置き、`visible` で出し入れする（新規の部品は `OverlayHost` を使う。全画面の適用が済んだので、自前で作らない）。別シーンを重ねるのは、規約の閲覧のような全面の画面に近いものだけ。理由: ウィンドウ系はモバイルでの挙動が未確認で、位置・見た目・テストを他の部品と揃えられない。実コードにも使用例は無い
2. **排他**: 画面ごとに重ねる部品は **1 つだけ**。複数を同時に出さない。排他はホスト（`OverlayHost`）が保つ（mailbox・information とも載せた。mailbox は状態の表現として `enum Overlay` をフローに残し、ホストの `opened`・`closed` から更新する。enum は義務ではない）。理由: 重ね順・入力・戻る操作の組み合わせが増えるのを防ぐ
3. **背面の入力遮断**: 部品の背面に**全面の `Control`（`mouse_filter = STOP`）**を敷いて、背面にタップを通さない。暗幕ありでもなしでも同じ。加えて presenter 側でも、重ねている間は背面の操作（行のタップ・ボタンなど）を受けない（`is_input_blocked` 相当。全面の `Control` だけに頼らない。キー操作や、開く直前に入った操作を止めるため）。部品の中の装飾（ラベル・アイコン）は `IGNORE` にして、タップを奪わせない。パネル自体が全面を覆う場合（information の本文）は、別のブロッカーは不要で、`is_input_blocked` 相当は`_body_host.is_open()`・`_is_leaving` など各画面の既存の判定でよい
4. **暗幕**: 部品の種類で分ける（3 つの型）。
   - 操作を伴うもの（確認・結果・詳細など）: 黒の半透明（`Color(0, 0, 0, 0.6)`。`OverlayHost.DIM_COLOR`）の暗幕を敷き、**暗幕のタップで閉じる**。通信中は閉じない（結果を取りこぼさないため）。
   - 長文・全面のもの（お知らせ本文・規約など）: 暗幕は敷かず、**閉じるボタンと戻る操作だけ**で閉じる。誤タップで読みかけが消えるのを避けるため。
   - 軽い案内（ポップアップ。例: ホームのスタミナ）: 暗幕なし。全面の透明レイヤー（`STOP`）のタップと、自動のタイマーで閉じる。閉じるボタンは持たない。戻る操作は処理しない（画面の「戻る」へ流す）。閉じ方の正は [home-player-info の設計](../docs/design/home-player-info/client_design.md) の H-U13。
   - 閉じるタップは**マウス左ボタンの押下と、タッチ（`InputEventScreenTouch` の押下）の両方**を受ける。実機で閉じない可能性があるため両方受ける（前例: `OverlayHost._on_gui_input`、ログインボーナスの `_on_tap_catcher_input`）。タッチ由来のエミュレートされたマウス（`DEVICE_ID_EMULATION`）は、二重に届くのを避けるため無視する。エミュレーション設定の有無と実機の動作は未確認
5. **閉じ方**: 通信中に閉じてよいかを**部品ごとに決め、設計に書く**。
   - 閉じてはいけない部品（結果が返る前の確認・結果など）は、通信中は閉じる操作をすべて無視する。
   - 閉じてよい部品（通信中でも閉じられるもの）は、閉じたあと、進行中の応答を捨てる（世代番号を持ち、古い応答は反映しない。`InformationBody` が前例）。
   - 閉じたあとの後始末をそろえる: 部品への参照を `null` に戻す、接続したシグナルを切る（または、閉じるたびに接続し直さない作りにする）、保持していた状態（選択中のメールなど）と、タイマー（スタミナのポップアップの自動で閉じる 5 秒）を止める。
6. **戻る操作（Android。`NOTIFICATION_WM_GO_BACK_REQUEST`）**: 重ねた部品が出ていれば**先にそれを閉じる**。無ければ画面の「戻る」ボタンと同じ。**通信中に閉じない部品のときは何もしない（無視）**。画面の「戻る」へは流さない。ただし軽い案内（規則 4 の 3 つ目の型）は戻る操作を処理せず、画面の「戻る」へ流す。理由: 重ねた部品の裏で画面が遷移すると、結果を見ないまま画面が変わる。実機での動作は**未確認**（各設計で仮置き）
7. **重ね順**: `.tscn` の子の並び（後ろの子ほど前面）で決め、`z_index` は使わない。トースト（`Toast`。オートロードの `CanvasLayer`、`layer = 100`）は常に最前面で、非モーダル（背面の入力を止めない）にする方針。現状はパネルの範囲のタップを奪う差がある（「現状との差」）。トーストは画面に重ねる部品の排他（規則 2）の数に入れない
8. **画面遷移との関係**: 遷移中（`is_leaving` / `_is_leaving`）は、部品を**開かない・閉じられない**。セッション切れ（`SESSION_EXPIRED`）で遷移するときは、重ねた部品を**先に閉じてから**文を出し、遷移する（人の決定・2026-12-09。information の本文が前例）。文は部品の中ではなく、閉じたあとの画面の領域（取得失敗と同じ場所）に出す。（ここまでが人の決定。以下は書き手の整理）閉じるのは遷移中の印（`is_leaving`）を立てる**前**（立てたあとはホストが閉じない。`overlay_host.gd` の `close()` で確認）。理由（書き手の整理。人の決定ではない）: 文の出し場所を画面の領域に揃え、画面ごとに見え方が違う状態（information は閉じてから、mailbox は部品の中）をなくす。mailbox も実装済みで、画面ごとの差はなくなった

規則 2 の enum の扱い・規則 5・7・8 は、人の決定ではなく現状の前例からの帰納だったが、**全画面（ホーム・お知らせ本文・規約閲覧・メール）への適用が済み、次のとおり確定した**: 規則 2（排他はホストが保つ。enum は義務でなく、状態の表現として各画面が持ってよい）、規則 5 の前半（通信中に閉じてよいかは部品ごとに `can_close` で決め、設計に書く。メールは設計 1-8 に書いた）、規則 7（`.tscn` の子の並び）、規則 8 の「遷移中は開かない・閉じられない」（フローの `is_leaving` をホストへ流す）。**暫定のまま**: 規則 5 の後半（閉じてよい部品が進行中の応答を捨てる世代番号の持ち方は information 1 例だけで、メールは通信中に閉じない設計のため例が増えていない）、戻る操作・暗幕のタップの実機での動作（未確認）。**確定（人の決定・2026-12-09）**: 規則 8 の SESSION_EXPIRED の順序は「重ねた部品を先に閉じてから、文を出して遷移する」に揃える（information・mailbox ともにこの形に実装済み）。実装で決まったこと（閉じ処理の最中と再入の拒否・遷移中のタイマー切れの保留）は `overlay_host.gd` の docstring が正。

機械で見るのは規則 1（`Popup`・`AcceptDialog` を使わない）と 7（`z_index` を使わない）の grep。ほかは規約とレビューで見る。`OverlayHost` の単体テストで規則 3・4・6 を押さえる。

### 共通部品 OverlayHost

重ねる部品の共通の仕組みとして `OverlayHost`（`core/presentation/`）を作る（人の決定。2026-12-08）。**`OverlayHost` は実装済み（`core/presentation/overlay_host.gd`。API は [architecture.md](architecture.md)）。適用は全画面（ホーム〔ポップアップ〕・お知らせ本文・規約閲覧・メール）が済んだ。メールの載せ方は `docs/design/mailbox/client_design.md` 1-8。**

- 持たせるのは次の 5 つだけ（暗幕なしで全面のタップで閉じる形も選べる）: 全面の入力遮断、暗幕あり・なしの選択、排他の切替、Android の戻る操作（重ねた部品を先に閉じる）、通信中に閉じてよいかのゲート
- 後始末（`_dirty` の再取得・進行中の応答を捨てる・`queue_free` など）は、各部品が持つ
- トーストは対象外（非モーダルで背面を止めない）
- 導入の順序: ① この規約の PR → ② `OverlayHost` の実装と単体テスト → ③ 不一致のある画面（ホーム〔済〕・お知らせ本文〔済〕・規約閲覧〔済〕）から使う → ④ メール（`mailbox_overlay_flow.gd`）は最後に移す（流れが複雑で、危ないため。〔済〕。暗幕・排他・戻る・ゲートだけをホストに任せ、状態はフローに残す案B）
- 適用は全画面で済んだので、新規の重ねる部品は `OverlayHost` を使う

### 現状との差（この規約を入れる時点）

規約を先に入れた。次の差は、`OverlayHost` への移行（上の導入の順序）で揃えた（下の「解消済み」と、残る差）。

- 画面の戻る操作（Android）が**未処理**: ホーム（スタミナのポップアップもあるが、軽い案内は戻る操作を処理しない型なので、差は画面の戻る）・ログインボーナス。ログインボーナスは重ねる部品ではなく画面（規約閲覧の分は解消。下記）
- （解消済み）ホームのポップアップは OverlayHost（HINT）に載せ替え、タッチでも閉じる
- （解消済み）mailbox は OverlayHost（ACTION）に載せ替え、暗幕・排他・戻る操作・通信中のゲートはホストが持つ。変わった挙動はエミュレートされたマウスの押下が暗幕のタップにならない点だけ
- （解消済み）規約閲覧は OverlayHost（FULLSCREEN）に載せ替え、戻る操作で閉じる（開いていなければ何もしない。規約画面自体に「戻る」は無い）。通信中（本文の取得中）も閉じられる
- （解消済み）お知らせ本文は OverlayHost（FULLSCREEN）に載せ替え、暗幕なし・閉じるボタンと戻る操作で閉じ・全面タップでは閉じない
- **mailbox の SESSION_EXPIRED の順序は規則 8 に実装済み**: `mailbox_overlay_flow.gd` の `_expire_session` が、詳細・確認が開いていれば `is_leaving` を立てる前に `close()` で閉じ（取り直しは省く）、一覧の領域に文を出して 2 秒後にタイトルへ。既読・受け取り・ロック・一括受け取りの失敗が共通で通る（設計 `docs/design/mailbox/client_design.md` 1-4・1-8。差は解消）
- 通信中に閉じてよいかは、**mailbox の設計にしか書かれていない**（information のお知らせ本文・ホームのポップアップは設計に無い）
- `Toast` のパネル（`PanelContainer`）は `mouse_filter` を設定しておらず既定（`STOP`）のまま。表示中はパネルの範囲だけタップを受ける。`IGNORE` にするかは別に決める（未確認）
- 戻る操作は、どの機能も実機で動かして確かめていない（**未確認**）。タッチでの暗幕の閉じ方も実機は未確認

## 通信の失敗と再試行

1. **通信の自動再試行は入れない**（人の決定・2026-12-09。決定は結論だけ: 失敗したら `ErrorView` に文と「再試行」ボタンを出し、**利用者が押したときだけ**同じ操作をやり直す）。以下は**理由（書き手の整理。人の決定ではない）**: (1) 利用者がやり直すかを自分で決められる（電波の悪い場所で裏で繰り返さない・待たされて固まって見えない）。(2) 書き込み系は、応答が返らなかっただけでサーバーでは処理済みかもしれず、自動で再送すると二重に送るおそれがある。**確認できたこと**: 書き込み系（login・consent・ログインボーナスの受け取り・メールの `open`・`receive`・`receive_all`・`lock`）は冪等キー（`X-Unique-Request-Identifier`）を付け、再送では `IdempotencyKey.can_reuse` で同じキーを使う（[api.md](api.md)・`docs/design/mailbox/client_design.md` 4-2）。一方 list 系（`POST /mailbox/list`・`/login_bonus/list`・`/information/list`・`/notification/list`）は冪等キーを付けない（古い一覧が保存されて返るのを避けるため。出典: mailbox・login_bonus は [api.md](api.md)、information・notification は各設計 `docs/design/<機能>/client_design.md`）。**推測**: 冪等キーを使えば自動再送でも二重付与は防げるはずだが、API ごとの保存の期間・範囲は各設計に依るので、全 API を一律に自動再送してよいとは言い切れない。また、自動再送の回数・間隔・どの失敗で再送するかを決めるコストと、再試行ボタンで足りている現状を比べて入れないことにした（根拠はコードと設計の読み取りで、サーバー側の挙動は実機で未確認）
2. **例外**: 今は無い。入れるときは、対象の API と失敗の種類・回数・間隔・冪等キーの扱いを設計で決めてから入れる（コードだけで足さない）
3. 区別: `ApiClient` が 401 のとき refresh してから**同じリクエストを 1 回だけ再送する**（`core/data/http/api_client.gd`）のは、トークンの更新に伴う内部の再送で、上の自動再試行（通信断・5xx などへの再送）には当たらない。冪等キーは同じ値で送られる。また、この規則の対象は `ApiClient` 経由の API 呼び出しに限る。Reverb（WebSocket）の再接続の再試行は `ReverbClient` の内部で、対象外（上限の「5 回」は notification の設計 5-5 の「止まる」の数え方。変えるときは notification の設計で決める）。画面復帰で再開するときの未読確認の `list` は、失敗した呼び出しの再送ではなく新しい取得。Reverb のチャンネル認証の HTTP も `ReverbClient` の内部

## ファイル・ディレクトリ命名規則

| 対象 | 規則 | 例 |
|------|------|-----|
| GDScriptファイル | snake_case | `auth_service.gd`, `user_data_manager.gd` |
| シーンファイル | snake_case | `login_bonus.tscn` |
| ディレクトリ | snake_case | `login_bonus/`, `api_test/` |
| クラス名（class_name） | PascalCase | `MstGachaRepository` |

## Gitコミットメッセージ規約

```
<type>: <日本語の説明>

[任意の本文（日本語）]
```

### コミットタイプ
- `feat`: 新機能
- `fix`: バグ修正
- `refactor`: リファクタリング
- `docs`: ドキュメント
- `style`: コードスタイル
- `test`: テスト
- `chore`: ビルド・ツール関連

### 例

```
feat: ログインボーナス画面にサーバデータを表示

UserDataManager.login_bonus_listからリソースタイプ・量を取得して表示する。
ダイヤ・ゴールド・スタミナ・ユニット・装備・アイテムに対応。
```
