# NexusMobileGameClient-Godot

モバイルゲームのクライアントです（Godot 4 / GDScript）。バックエンド API は [NexusMobileGameServer-Laravel](https://github.com/BENieBlack/NexusMobileGameServer-Laravel) が提供します。

要件・全体設計・進め方は、司令塔リポジトリ [Nexus](https://github.com/BENieBlack/Nexus) にあります。このリポジトリに置くのは、クライアントの内部設計と実装です。

## 必要なもの

- Godot 4.7（`project.godot` の `config/features` に合わせています）。PATH 上の `godot` を使います。別の場所にあるときは `GODOT_BIN=/path/to/godot` を付けて make を呼びます
- Python 3（lint・整形・依存方向の検査に使います）
- 動かすには、サーバーが起動している必要があります（手順はサーバーの README）

## はじめかた

```bash
# 初回だけ。lint 用の Python 環境（.venv-tools）と、テスト用の GdUnit4 を入れます
make setup-tools

# CI と同じ検査（個人情報 → 依存方向 → アイコン → lint → format → テスト → 製品用の複製の起動）
make check
```

エディタで動かすときは、Godot でこのディレクトリのプロジェクトを開きます。接続先は環境変数で上書きできます（`NEXUS_API_BASE_URL` など。一覧は [CLAUDE.md](./CLAUDE.md) の「進め方」）。開発・録画では、サーバーの `CLIENT_SECRET` と同じ値を環境変数 `NEXUS_CLIENT_SECRET` に設定します。鍵の値はコマンドラインやログに出さないでください。

## 主なコマンド

| 用途 | コマンド |
| --- | --- |
| CI と同じ検査 | `make check`（結果だけ見るときは `make check-quiet`） |
| テスト（GdUnit4、ヘッドレス） | `make test` |
| 依存方向の検査 | `make check-deps` |
| lint / 整形 | `make lint` / `make format-check` / `make format` |
| アイコンの生成・検査 | `make icons` / `make check-icons` |

コマンドの一覧は `make help`、全体の表と製品ビルド（書き出し）の手順は [CLAUDE.md](./CLAUDE.md) にあります。

## ディレクトリ

| ディレクトリ | 内容 |
| --- | --- |
| `contexts/` | 機能ごとのコンテキスト（agreement・auth・information・login・mailbox・player など）。それぞれ domain / data / presentation の 3 層 |
| `core/` | 共通の部品（通信・EventBus・共通 UI など） |
| `master_data/` | マスターデータの共有モジュール |
| `app/` | オートロード（AppContext・SceneRouter など） |
| `assets/` | 画像・アイコンなど（自作の SVG アイコンは `tools/icons/` で生成） |
| `debug/` | 動作確認・録画用の e2e ドライバー（製品の複製には入れません） |
| `tests/` | 単体テスト（GdUnit4） |
| `docs/` | 画面ごとのクライアント設計（`docs/design/<機能>/client_design.md`）、マスターデータ・アセットの資料 |

構成の詳細は [.claude/architecture.md](./.claude/architecture.md) を見てください。

## 開発の進め方

- ブランチは `feature/` `fix/` `docs/` `refactor/` + 英語ケバブケースで切り、PR でマージします。main へ直接コミットしません
- 仕様の正本は Nexus の `docs/requirements/` と `docs/design/` です。ここには仕様を写しません
- コミット前に `bash scripts/check-private-info.sh` を実行します（個人情報・鍵を入れないための検査）
- 規約: [GDScript の規約](./.claude/coding-standards.md)・[サーバー API との通信仕様](./.claude/api.md)

## サードパーティ

使っている外部素材・ライブラリは [THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md) にまとめています。

## ライセンス

このプロジェクトは [MIT License](./LICENSE) の下でライセンスされています。
