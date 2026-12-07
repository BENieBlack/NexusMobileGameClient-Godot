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
- 禁止（新規のコードに適用する）: 秘密（署名の鍵・トークン・パスワード）、URL・接続先（app_key を含む）、端末 ID（device_id）、応答の本文は、値をログに出さない。秘密でない設定値（X-Platform の値など）は出してよい。秘密・本文の代わりには「何が・どの件数で」を書く。製品ビルドで URL を出さない扱いは `TransportPolicy`・`ReverbClient` の実装に従う（`allow_insecure` が真の開発時だけ出す）
- テスト: GdUnit4 にはログを捕まえる手段が無いものとして扱い（既存テストの注記による。公式の確認はまだ）、ログが出ることを検証しない（`push_error` でテストが失敗になるかも未確認。仮置き）。ログが出ること自体はテストせず、戻り値（空・`AppError`・`false`）と、ログを出す分岐に入ったことを検証する。本文に値が載らないことはコードレビューで見る（例: `tests/unit/master_data/data/version_response_test.gd` の注記）
- 仮置き: 「設定の欠落（署名の鍵なし）」「起動を続けられる初期化の失敗（マスター DB を開けない）」は、現状 `push_warning`。誤りか想定内の失敗かの線引きは、実コードの慣習に合わせた暫定。判断が割れたら直さず相談する。呼び出し側の誤りを警告で出している例（成功の結果に `ApiResult.to_app_error` を呼ぶ場合）は、基準の 1 行目と食い違う。基準の例外・仮置きとして残し、直すかは別途判断する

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
