# アセット

## 背景動画（自作）

`assets/video/bg_loop.ogv`（タイトル・ログインボーナス・ホームの背景）は自作の動画で、外部の素材は使っていない。夜空のグラデーション・横にたなびく霧状の薄い雲（周期的なノイズを重ねた帯を、奥は暗く遅く・手前は明るく速く動かす）・星・流れ星を numpy で描いて生成している（1080x1920・25fps・20 秒・音声なし・シームレスにループ・約 1.9MB。1,869,429 B）。月・光のにじみ・霧の月明かりは動画に含めず、実行時に `core/presentation/background_moon` が重ね描きする（満ち欠けは端末の現在時刻から決まる。設計: `docs/design/background-moon-phase/client_design.md`）。

- 生成スクリプト: `tools/bg_video/generate_bg_video.py`（Ogg Theora への変換は同じ場所の `yuv2theora.c`。libtheora を使う小さな C のエンコーダで、スクリプトが clang でビルドする）
- 作り直し: `python3 tools/bg_video/generate_bg_video.py`（numpy・clang・libtheora/libogg が要る。macOS は `brew install theora`）。乱数の種は固定なので、同じ動画になる
- ビルドした実行ファイルは `build/bgvideo/` に出る（git に入れない）

## アイコン（自作）

`assets/icons/` のアイコン（SVG）は自作で、**アイコンには**外部の素材・フォント・画像を使っていない（アイコンの SVG に文字・ラスター画像を含めない。クライアントは公開リポジトリなので、ライセンスの問題を避ける）。画面の文字に使うフォントは外部のもので、次の「フォント」の節に書いた。`THIRD_PARTY_NOTICES.md` は変えない。要件・設計は Nexus の `docs/requirements/login-bonus-calendar.md`（I1〜I12）と、この機能の `docs/design/login-bonus-calendar/client_design.md` の 5 節。

### 置き場と規格

| 置き場 | 内容 |
| --- | --- |
| `assets/icons/items/<mst_item.id>.svg` | `mst_item` の全行（29 点）。ID で引く（例: `coin.svg`・`free_diamond.svg`・`stamina_50.svg`） |
| `assets/icons/fallback/category_<mst_item.type>.svg` | カテゴリの汎用の絵（9 種類）。ID の絵が無いときに出す |
| `assets/icons/fallback/unknown.svg` | 最後の砦（未知の ID・`unit`・`equipment` などの報酬。枠のアイコンは対象外） |
| `assets/icons/ui/stamp_check.svg` | カレンダーのスタンプ |
| `assets/icons/ui/nav_mail.svg`・`nav_info.svg`・`nav_bell.svg`・`nav_calendar.svg`・`nav_settings.svg` | ホームの導線（メール＝封筒・お知らせ＝i・通知＝鈴・ログインボーナス＝カレンダー・設定＝歯車。`Button.icon` に入れる。`nav_settings` は client-localization client_design.md 5-3） |
| `assets/icons/ui/stamina.svg`・`coin.svg`・`diamond.svg` | ホームの最上段の値の横の絵（雷・金色のコイン・ダイヤ。`ItemIcon.setup_key` で引く）。報酬・所持品の `items/` の絵（`coin` は橙）とは別で、ホームだけがこちらを使う |
| `core/presentation/item_icon/item_icon_table.gd` | 生成物。キー（例 `items/coin`）→ `preload` した絵の表 |

- 規格: ビューボックス 128×128（`width`・`height` も 128）・余白 8（図形は 8〜120 の内側）・背景は透明・線の太さは 4 以上 10 以下（輪郭線は使わない。線は「?」だけ）・文字・ラスター画像・フィルターなし・1 枚 4KB 以下。フラットな塗りに、ごく控えめな縦のグラデーション（明 → 基準）と、床の半透明の楕円の影。色は夜空（青紫）に合わせた限定パレット（`generate_icons.py` の `PALETTE`）を全アイコンで共有する。同じカテゴリは形を共通にし、色・中身の量・小さな丸の印の数で見分ける。形が違う差（強化薬の記号・ポイントのバッジの記号）も入れ、色だけで意味を伝えない
- 読み込み（`ui/` のキー）: `ItemIconTable.texture_of("ui/nav_mail")` を `Button.icon` へ、最上段は `ItemIcon.setup_key("ui/stamina", 48)`。キーが無ければ `fallback/unknown`
- 読み込み: 動的なパス（`"res://assets/icons/%s.svg" % id` の `load`）は使わない。`ItemIcon`（`core/presentation/item_icon/`）が `ItemIconResolver`（`core/domain/`）で絵のキーを決め、`ItemIconTable` の `preload` から引く。順は ① `items/<id>` → ② `fallback/category_<type>`（`mst_item` が引けたとき）→ ③ `fallback/unknown`。どの段でも例外・空表示にしない
- import は SVG の既定（スケール 1.0）。`.svg.import` はリポジトリに入れる

### 生成と検査（再生成の手順）

- 生成: `make icons`（= `python3 tools/icons/generate_icons.py`。標準ライブラリだけの Python 3.9 以上。乱数を使わないので、何度実行しても同じ出力）。図形のテンプレート（瓶・フラスコ・結晶・カード・袋・コイン・延べ棒・宝石・バッジ・封筒・i・鈴・カレンダーなど）と、ID ごとの差分の表（`SPECS`）・`ui/` の絵の表（`UI_SPECS`。ホームの導線・最上段の絵とスタンプ）から、全 SVG と `item_icon_table.gd` を出力する
- 検査: `make check-icons`（= `python3 tools/icons/check_icons.py`。`make check` に含む）。生成の出力と同じ内容か（手編集・再生成し忘れ）、表に無い SVG・SVG の無い表の行、各 SVG の規格を検査する。検査ツール自身の単体テストは `tools/tests/test_check_icons.py`（`make check-deps` が先に回す）
- 見た目の確認: `godot --path . res://debug/icon_gallery.tscn`（全アイコンを 1 枚に並べる。端末に取得済みのマスターがあれば、絵の無い ID を赤く出す）。撮影は末尾に `-- --e2e-shot=<出力先ディレクトリ>`（ヘッドレスでは描画されないので撮れない）
- **`mst_item` に行が増えたとき**: `tools/icons/generate_icons.py` の `ITEMS`（ID と type）と `SPECS`（テンプレートと差分）に 1 行ずつ足して `make icons`。足し忘れても画面は壊れない（カテゴリの絵か `unknown` が出る）が、ギャラリーが赤く出す。`mst_item.type` が増えたときは `FALLBACK_SPECS` にも足す。`ITEMS` の正本はサーバーの `MstItemSeeder`（二重管理）
- 作り方の段取り: 先に比較用の 3 点（`free_diamond`・`gold`・`unknown`）で画風と import 後の容量を確かめてから全点を作った

### 容量の実測（R4）

基準は「アイコン全体 1MB 以内（目安）、かつ背景動画（約 1.9MB）を超えない」。(a) は SVG のバイト数の合計、(b) は import 後の `.godot/imported/` の該当 `.ctex` の合計、(c) は製品用の複製（`make release-project`）を `--export-pack` で pck にしたときの、アイコンあり・なしのサイズ差（アイコンの表 `item_icon_table.gd` を含む。書き出しテンプレートは要らない）。

| 時点 | (a) SVG | (b) import 後 | (c) pck の差 |
| --- | --- | --- | --- |
| 比較用の 3 点（`free_diamond`・`gold`・`unknown`） | 2,427 B | 9,122 B | 10,468 B |
| 全 40 点（`items` 29・`fallback` 10・`ui` 1） | 41,792 B | 155,552 B（約 152KB） | 176,660 B（約 173KB） |
| 全 47 点（`items` 29・`fallback` 10・`ui` 8。ホームのアイコン 7 点を追加） | 47,453 B | 未計測 | 未計測 |

背景動画 `bg_loop.ogv` は 1,869,429 B（月を外して作り直した値。旧版は 2,028,637 B）。アイコン全体は 1MB を大きく下回り、動画の約 9% で、基準を満たす。(c) は pck の差で、実機の APK / IPA の容量そのものではない（実機の書き出しは未確認。CLAUDE.md の「未確認」）。

## フォント（外部。M PLUS Rounded 1c）

画面の文字に使うフォントは外部のもの（`assets/fonts/`。名前・配布元・ライセンスの経緯は同じ場所の `README.md`）。

| 項目 | 内容 |
| --- | --- |
| ファイル | `MPLUSRounded1c-Regular.ttf` 3,380,464 B・`MPLUSRounded1c-Bold.ttf` 3,532,960 B（合計 6,913,424 B） |
| ライセンス | SIL Open Font License 1.1（`assets/fonts/OFL.txt`） |
| 文字の数 | 2 ファイルとも cmap の文字 8,201・glyph 8,532（fontTools で数えた） |
| 参照 | `assets/ui/casual_theme.tres`（Regular が既定のフォント、Bold が `Label` と `Button`）。Regular はほかに、メール・お知らせ・通知の行のスクリプト（`mail_row.gd`・`information_row.gd`・`notification_row.gd`）が `preload` する。参照されないファイルは無い |

### 使っている文字と欠ける文字

- 画面で使う文字は 932 種。このうち 14 種（絵文字）はこのフォントに無く、`allow_system_fallback` による端末のフォントに頼る。**実機では未確認**（DEVICE_CHECKS の C9）

### サイズ削減の候補（未実施・人の決定が要る）

どれも**候補であって未実施**。やるかどうか・どれにするかは人が決める。

| 候補 | 内容 | リスク |
| --- | --- | --- |
| 使用文字 + ASCII へのサブセット化 | 使う文字だけを残す（約 -88%。**見込み**で、作って測ってはいない） | サーバーのマスターや利用者の名前など、リポジトリの外から来る文字が欠ける。見た目の判断が要る |
| Bold を外して擬似太字にする | `Label` と `Button` の Bold をやめ、Regular の擬似太字にする | 見た目が変わる。見た目の判断が要る |

- pck の中の大きさ: デバッグ込みの複製での 1 回の試算で、フォントの `.fontdata` が合計約 4 MB だった。**製品（release）の値ではない**。

## 開発機でのパフォーマンス計測（参考値。評価後対応 CA1）

評価（Nexus の `docs/evaluations/2026-12-11-client.md` 観点②）の推奨どおり、debug ビルド相当で起動時間・メモリ・fps を 1 回だけ測った参考値。**開発機（Mac・Apple M4・メモリ 16GB・macOS 27.2.1）での 1 回の実測であり、実機（Android / iOS の書き出しビルド）は未確認**。書き出しテンプレートが無いため（CLAUDE.md の「製品ビルドの手順」参照）、Godot 4.7.2 のエディタバイナリで `godot --path .` を直接実行した（書き出した debug テンプレートそのものではない。製品の https/wss 強制が無い・エディタの常駐分だけメモリが多めに出る可能性がある等、エディタ実行ゆえの差はある）。サーバーはローカルの Docker（同一マシン内のループバック接続）で、実際のモバイル網の遅延は含まない。

### 測定方法

`debug/e2e_driver.gd` の `--e2e-case=smoke --e2e-reset`（新規ユーザー）で、タイトル → 認証 → 規約 → ログインボーナス → ホームを自動で進め、次の 2 つの仕組みで値を取った。

- 起動時間: `E2E_STARTUP: seconds=…`（本対応で追加。ホームへ最初に入ったフレームで、ドライバーの `_elapsed` を出力。`_ready` が呼ばれた後からの積算秒で、Godot プロセスの起動・エンジン初期化・プロジェクトの読み込みにかかる時間は含まない近似値）。加えて、Godot プロセスを起動した瞬間から `E2E_STARTUP` の行が出るまでの経過時間を外側からも計測した（プロセス起動を含む実測値）
- fps・メモリ・フレーム指標: `--e2e-frame-probe=3`（`debug/frame_probe.gd`。本対応で fps=`Performance.TIME_FPS`、memory_static_mb=`Performance.MEMORY_STATIC` を追加）で、ログインボーナス画面とホーム画面がそれぞれ出てから 3 秒間の平均・最大を記録した

ヘッドレス実行（`--headless`）も試したが、`Performance` の描画統計（`RENDER_TOTAL_DRAW_CALLS_IN_FRAME`・`RENDER_TOTAL_OBJECTS_IN_FRAME`）が 0 になり、fps も vsync の制約が無いため 140〜145 程度（実際の表示とは無関係な値）になった。そのため、fps・メモリ・フレーム指標は**ウィンドウ表示あり（Metal レンダラー）の実行**の値を採用する（この環境には実ディスプレイがあり、ウィンドウを開けたため）。起動時間だけは、計測用の引数（`--e2e-frame-probe`）自体がログインボーナス画面に 3 秒の記録待ちを足して水増しするため、`--e2e-frame-probe` を付けない実行で別途測った。

### 結果（2026-12-14、新規ユーザー 1 回ずつ）

| 項目 | 値 | 備考 |
| --- | --- | --- |
| 起動時間（ドライバー内部計測。`_elapsed`） | 5.475 秒 | タイトル → 規約 → ログインボーナス → ホーム進入まで。`--e2e-frame-probe` なし |
| 起動時間（プロセス起動からの実測。外側で計測） | 6.692 秒 | Godot プロセスの起動・エンジン初期化を含む（上の内部計測より自然な「起動から」に近いが、エディタバイナリの起動分を含む点に注意） |
| fps（ログインボーナス画面、3 秒間） | 平均 59.67 / 最大 60.00 | ウィンドウ表示あり。ディスプレイの 60Hz に vsync で張り付く |
| fps（ホーム画面、3 秒間） | 平均 59.67 / 最大 60.00 | 同上 |
| メモリ常駐（`MEMORY_STATIC`。ログインボーナス画面） | 平均 299.22 MB / 最大 299.30 MB | Godot エディタバイナリで実行した値（書き出した実行ファイル単体より多めに出うる） |
| メモリ常駐（`MEMORY_STATIC`。ホーム画面） | 平均 300.05 MB / 最大 300.11 MB | 同上 |
| 処理時間（`TIME_PROCESS`。ログインボーナス画面） | 平均 28.27 ms / 最大 47.02 ms | 60fps の目安は 16.6ms。この開発機の値は絶対値として見ず、変更前後の比較に使う（frame_probe.gd の方針） |
| 処理時間（`TIME_PROCESS`。ホーム画面） | 平均 18.96 ms / 最大 22.68 ms | 同上 |
| ドロー呼び出し数（ログインボーナス画面） | 平均 17.21 / 最大 21.00 | |
| ドロー呼び出し数（ホーム画面） | 平均 27.00 / 最大 27.00 | |
| 描いたオブジェクト数（ログインボーナス画面） | 平均 114.06 / 最大 150.00 | |
| 描いたオブジェクト数（ホーム画面） | 平均 53.00 / 最大 53.00 | |
| ノード数（ログインボーナス画面） | 平均 47.11 / 最大 49.00 | |
| ノード数（ホーム画面） | 平均 59.12 / 最大 61.00 | |

### 測れなかったこと・注意

- **実機（Android / iOS）は未確認**。書き出しテンプレート・実機が無く、この対応の範囲外（CLAUDE.md の「未確認（人の作業が要る）」と同じ制約）
- 起動時間の「プロセス起動からの実測」は、Godot エディタバイナリの起動・プロジェクトのインポート確認などを含み、書き出した実行ファイル（APK / IPA）そのものの起動時間とは異なる可能性がある
- サーバーがローカルの Docker（ループバック接続）のため、実際のモバイル網（LTE・Wi-Fi の遅延）を経由した起動時間は未計測
- 開発環境でマスターデータの配信ファイル（deploy の `master.tables`）が未整備で、起動中に「マスターデータ更新失敗: master.tables が空です」の警告が毎回出た（ホームまでは到達でき、所持品の値は seed の値が出ている）。この計測自体の対応ではないため、原因調査・修正はしていない
- ヘッドレス実行での fps（約 140〜145）・ドロー呼び出し数・オブジェクト数（0）は、上記の理由で実機の目安にならないため不採用（詳細は上の「測定方法」）
