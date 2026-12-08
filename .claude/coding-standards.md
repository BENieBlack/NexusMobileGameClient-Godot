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
- ファイルの大きさの目安: presenter・`app/`・`core/presentation/` は 400 行以下（規則 F1）。400 行を超える既存のファイル（presenter 3 件。分割は見送り。mailbox は `MailboxListView` などへ分割済み。`tools/dependency_pending.txt`）は行数を増やさない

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

使い分けは「呼び出した側・実装側の誤りか、起こりうる失敗か」で決める。画面に出す失敗は `AppError`・`Result` で返し、ログは開発者が気づくための補助にする（ログだけで失敗を伝えない）。

| 使うもの | いつ | 例 |
| --- | --- | --- |
| `push_error` | 直せるのは開発者だけの誤り。契約の未実装、守るべき制約の違反、設定・接続先が製品の前提を満たさない | 契約の基底クラスの `push_error("未実装: X.y")`（`core/domain/clock.gd`。書き方は architecture.md 7 節）、https でない接続先（`core/data/http/api_client.gd`） |
| `push_warning` | 起こりうる失敗や不正な入力を、既定値・空・読み飛ばしで続行するとき | 保存ファイルを読めず空扱い（`contexts/information/data/repositories/local_information_read_repository.gd`）、応答の型違い（`core/domain/json_reader.gd`）、設定値が不正で OS の既定へ戻す（`core/data/config/api_config.gd`） |
| `print` | 経過の記録。新規のコードでは、失敗の通知に `print` を使わない（`push_error` / `push_warning` か `AppError`）。既存の `print` は個別に見直す | 接続状況の記録 |

- 同じ原因で毎回出る `push_error` は、1 起動に 1 回へ絞ることが多い（例: `api_client.gd` の `_transport_error_logged`）
- 禁止（新規のコードに適用する）: 秘密（署名の鍵・トークン・パスワード）、URL・接続先（app_key を含む）、端末 ID（device_id）、応答の本文は、値をログに出さない。秘密でない設定値（X-Platform の値など）は出してよい。秘密・本文の代わりには「何が・どの件数で」を書く。`TransportPolicy`・`ReverbClient` は、製品も debug も URL・接続先をログに出さない
- テスト: GdUnit4 にはログを捕まえる手段が無いものとして扱い（既存テストの注記による。公式の確認はまだ）、ログが出ることを検証しない（`push_error` でテストが失敗になるかも未確認。仮置き）。ログが出ること自体はテストせず、戻り値（空・`AppError`・`false`）と、ログを出す分岐に入ったことを検証する。本文に値が載らないことはコードレビューで見る（例: `tests/unit/master_data/data/version_response_test.gd` の注記）
- 仮置き: 「設定の欠落（署名の鍵なし）」「起動を続けられる初期化の失敗（マスター DB を開けない）」は、現状 `push_warning`。誤りか想定内の失敗かの線引きは、実コードの慣習に合わせた暫定。判断が割れたら直さず相談する。呼び出し側の誤りを警告で出している例（成功の結果に `ApiResult.to_app_error` を呼ぶ場合）は、基準の 1 行目と食い違う。基準の例外・仮置きとして残し、直すかは別途判断する

## 画面に重ねる部品（ウィンドウ・ポップアップ・ダイアログ・結果表示など）

画面（シーン）の上に重ねて出す部品の規約。個々の部品の中身・文言・寸法は各機能の `docs/design/<機能>/client_design.md` が正本で、ここには**共通の規則と理由**だけを書く。前例は mailbox の詳細・結果・確認（`MailboxOverlayFlow`）、information のお知らせ本文、home のスタミナのポップアップ、`Toast`。

### 規則

1. **作り方**: Godot の `Popup`・`PopupPanel`・`AcceptDialog`（ウィンドウ系）は使わない。自前の `Control`（`PanelContainer` など）を、画面と**同じ `.tscn` の子**として置き、`visible` で出し入れする（`OverlayHost` ができるまでは自前で作ってよいが、規則 2〜8 の挙動〔排他・遮断・暗幕の種類分け・戻る〕に揃える。できたあとの新規の部品は `OverlayHost` を使う）。別シーンを重ねるのは、規約の閲覧のような全面の画面に近いものだけ。理由: ウィンドウ系はモバイルでの挙動が未確認で、位置・見た目・テストを他の部品と揃えられない。実コードにも使用例は無い
2. **排他**: 画面ごとに重ねる部品は **1 つだけ**。複数を同時に出さない。排他が保てる形にする（mailbox は `enum Overlay` と切り替えの関数 1 か所〔`_show_overlay`〕で全部の `visible` を決め、information は `bool`〔`_body_open`〕。enum は義務ではない）。理由: 重ね順・入力・戻る操作の組み合わせが増えるのを防ぐ
3. **背面の入力遮断**: 部品の背面に**全面の `Control`（`mouse_filter = STOP`）**を敷いて、背面にタップを通さない。暗幕ありでもなしでも同じ。加えて presenter 側でも、重ねている間は背面の操作（行のタップ・ボタンなど）を受けない（`is_input_blocked` 相当。全面の `Control` だけに頼らない。キー操作や、開く直前に入った操作を止めるため）。部品の中の装飾（ラベル・アイコン）は `IGNORE` にして、タップを奪わせない。パネル自体が全面を覆う場合（information の本文）は、別のブロッカーは不要で、`is_input_blocked` 相当は各画面の既存の判定（`_body_open`・`_is_leaving` など）でよい
4. **暗幕**: 部品の種類で分ける（3 つの型）。
   - 操作を伴うもの（確認・結果・詳細など）: 黒の半透明（`Color(0, 0, 0, 0.6)` 相当。mailbox の `Dim`）の暗幕を敷き、**暗幕のタップで閉じる**。通信中は閉じない（結果を取りこぼさないため）。
   - 長文・全面のもの（お知らせ本文・規約など）: 暗幕は敷かず、**閉じるボタンと戻る操作だけ**で閉じる。誤タップで読みかけが消えるのを避けるため。
   - 軽い案内（ポップアップ。例: ホームのスタミナ）: 暗幕なし。全面の透明レイヤー（`STOP`）のタップと、自動のタイマーで閉じる。閉じるボタンは持たない。戻る操作は処理しない（画面の「戻る」へ流す）。閉じ方の正は [home-player-info の設計](../docs/design/home-player-info/client_design.md) の H-U13。
   - 閉じるタップは**マウス左ボタンの押下と、タッチ（`InputEventScreenTouch` の押下）の両方**を受ける。実機で閉じない可能性があるため両方受ける（前例: `MailboxOverlayFlow._on_dim_input`、ログインボーナスの `_on_tap_catcher_input`）。エミュレーション（タッチをマウスに変換する設定）の有無は未確認
5. **閉じ方**: 通信中に閉じてよいかを**部品ごとに決め、設計に書く**。
   - 閉じてはいけない部品（結果が返る前の確認・結果など）は、通信中は閉じる操作をすべて無視する。
   - 閉じてよい部品（通信中でも閉じられるもの）は、閉じたあと、進行中の応答を捨てる（世代番号を持ち、古い応答は反映しない。`InformationBody` が前例）。
   - 閉じたあとの後始末をそろえる: 部品への参照を `null` に戻す、接続したシグナルを切る（または、閉じるたびに接続し直さない作りにする）、保持していた状態（選択中のメールなど）と、タイマー（スタミナのポップアップの自動で閉じる 5 秒）を止める。
6. **戻る操作（Android。`NOTIFICATION_WM_GO_BACK_REQUEST`）**: 重ねた部品が出ていれば**先にそれを閉じる**。無ければ画面の「戻る」ボタンと同じ。**通信中に閉じない部品のときは何もしない（無視）**。画面の「戻る」へは流さない。ただし軽い案内（規則 4 の 3 つ目の型）は戻る操作を処理せず、画面の「戻る」へ流す。理由: 重ねた部品の裏で画面が遷移すると、結果を見ないまま画面が変わる。実機での動作は**未確認**（各設計で仮置き）
7. **重ね順**: `.tscn` の子の並び（後ろの子ほど前面）で決め、`z_index` は使わない。トースト（`Toast`。オートロードの `CanvasLayer`、`layer = 100`）は常に最前面で、非モーダル（背面の入力を止めない）にする方針。現状はパネルの範囲のタップを奪う差がある（「現状との差」）。トーストは画面に重ねる部品の排他（規則 2）の数に入れない
8. **画面遷移との関係**: 遷移中（`is_leaving` / `_is_leaving`）は、部品を**開かない・閉じられない**。セッション切れ（`SESSION_EXPIRED`）で遷移するときは、重ねた部品を**先に閉じてから**文を出し、遷移する（information の本文が前例）。mailbox のように、部品の中に文を出してから遷移する設計は、その旨を設計に書く

規則 2 の enum の扱い・規則 5・7・8 は、人の決定ではなく**現状の前例からの帰納**で、前例からの暫定とする。`OverlayHost` は実装済みだが、これらは**適用の PR（画面への導入）で確定する**（実装で決まったこと〔閉じ処理の最中と再入の拒否・遷移中のタイマー切れの保留〕は `overlay_host.gd` の docstring が正）。

機械で見るのは規則 1（`Popup`・`AcceptDialog` を使わない）と 7（`z_index` を使わない）の grep。ほかは規約とレビューで見る。`OverlayHost` の単体テストで規則 3・4・6 を押さえる。

### 共通部品 OverlayHost

重ねる部品の共通の仕組みとして `OverlayHost`（`core/presentation/`）を作る（人の決定。2026-12-08）。**`OverlayHost` は実装済み（`core/presentation/overlay_host.gd`。API は [architecture.md](architecture.md)）。適用はこれから。**

- 持たせるのは次の 5 つだけ（暗幕なしで全面のタップで閉じる形も選べる）: 全面の入力遮断、暗幕あり・なしの選択、排他の切替、Android の戻る操作（重ねた部品を先に閉じる）、通信中に閉じてよいかのゲート
- 後始末（`_dirty` の再取得・進行中の応答を捨てる・`queue_free` など）は、各部品が持つ
- トーストは対象外（非モーダルで背面を止めない）
- 導入の順序: ① この規約の PR → ② `OverlayHost` の実装と単体テスト → ③ 不一致のある画面（ホーム・お知らせ・規約閲覧）から使う → ④ メール（`mailbox_overlay_flow.gd`）は最後に移す（流れが複雑で、危ないため）
- `OverlayHost` の適用が済むまでは、規則 1〜8 を満たす限り現状どおり自前で作ってよい。適用が済んだあとの新規の重ねる部品は `OverlayHost` を使う

### 現状との差（この規約を入れる時点）

規約を先に入れた。次の差は、この PR では直さず、`OverlayHost` への移行（上の導入の順序）で揃える。

- 画面の戻る操作（Android）が**未処理**: ホーム（スタミナのポップアップもあるが、軽い案内は戻る操作を処理しない型なので、差は画面の戻る）・規約の閲覧・ログインボーナス。後ろの 2 つは重ねる部品ではなく画面
- （解消済み）ホームのポップアップは OverlayHost（HINT）に載せ替え、タッチでも閉じる（mailbox の暗幕と同じ扱い）
- 通信中に閉じてよいかは、**mailbox の設計にしか書かれていない**（information のお知らせ本文・ホームのポップアップは設計に無い）
- `Toast` のパネル（`PanelContainer`）は `mouse_filter` を設定しておらず既定（`STOP`）のまま。表示中はパネルの範囲だけタップを受ける。`IGNORE` にするかは別に決める（未確認）
- 戻る操作は、どの機能も実機で動かして確かめていない（**未確認**）。タッチでの暗幕の閉じ方も実機は未確認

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
