# 実機の確認項目の手順書

実機（iOS・Android）でしか確かめられない項目の一覧と手順。機能の PR・台帳・振り返りに「未確認（実機）」として残っていたものを、ここに集めた。**項目を足す・直すのはこのファイルだけ**にする（PR 本文には「DEVICE_CHECKS の XX」と ID だけ書く）。

## 1. 目的と使い方

| 事 | 内容 |
| --- | --- |
| いつ | 人が決める（機能のマージ後、実機が手元にあるとき）。マージの条件にはしない |
| 誰が | 人が決める。項目ごとの「担当」に名前ではなく**呼び名（例: 担当 A）**を書く（個人名・メールは書かない） |
| 進め方 | 1. 「2. 実機の準備」を済ませる → 2. 共通の項目（3 節）を 1 回通す → 3. 機能の節（4 節〜）の項目を実施する → 4. 各行の「担当・日付・結果」を埋める |
| 結果の残し方 | この表を直接編集して PR にする（`docs/` のため `docs/<題>` ブランチ）。**確認できなかったら空欄にせず `NG` と原因を書く**。NG の直し方は別 PR（`fix/`）か、設計の食い違いなら `design-change` |
| 台帳との関係 | 全項目が OK になったら、Nexus の該当機能の progress.md の「未確認: 実機」を、この表への参照つきで消す（Nexus 側の変更は別 PR） |
| 項目の足し方 | 出どころ（PR 番号・設計の節・Nexus の台帳）を必ず書く。推測で足さない |

### 結果の書き方

| 記号 | 意味 | 判断の基準 |
| --- | --- | --- |
| `OK` | 確認できた | 「期待結果」を、手順どおりの実機で、実際に目で見て（または聞いて）確かめた |
| `NG` | 確認できなかった・期待と違った | 期待と 1 つでも違う。**何が違ったか・端末・OS を同じセルに書く** |
| `未` | まだ実施していない | 実施前の初期値 |
| `対象外` | 実施できない | 端末・環境が無い。理由を書く（`NG` ではない。理由なしの `対象外` は認めない） |

記入例（担当・日付・結果の列）:

| 担当 | 日付 | 結果 |
| --- | --- | --- |
| 担当 A | 2026-12-20 | `OK`（iPhone 12・iOS 18） |
| 担当 B | 2026-12-21 | `NG`: Pixel 7・Android 15 で、スクロール後に指を離すと詳細が開いた（3 回中 2 回） |
| 担当 B | 2026-12-21 | `対象外`: VoiceOver 用の iOS 端末が無い |

## 2. 実機の準備

| 事 | 内容 |
| --- | --- |
| 端末 | iOS と Android を 1 台ずつ以上。ノッチ付き（安全領域が 0 でない）端末を含める。小さい端末（高さが足りないもの）があれば加える |
| クライアントを入れる | 書き出しは [CLAUDE.md](../CLAUDE.md) の「製品ビルド（書き出し）の手順」（`make release-product` → `make verify-product` → `make export-android` / `make export-ios`。**release テンプレート**。書き出しテンプレート・SDK・署名の材料は人が用意する）。**書き出し自体はまだ一度も実行していない**（preset の読み込みまでをヘッドレスで確認）。最初の 1 回は下の「2-1」 |
| サーバーへの接続 | 実機から `localhost` は見えない。端末と開発機を同じ LAN に置き、`NEXUS_API_BASE_URL`・`NEXUS_MASTER_BASE_URL`・Reverb（`NEXUS_REVERB_HOST` など）を開発機の LAN の IP にする（[CLAUDE.md](../CLAUDE.md) の `ApiConfig`）。**http / ws を使えるのは debug ビルドだけ**（release は API・Reverb・マスター配信のすべてが https / wss のみ。実行時と複製の検査で強制。[release-transport-security 設計](design/release-transport-security/client_design.md)）。実機では環境変数が使えないことがあり、その場合は `project.godot` の `[nexus]` を書き換えて書き出す（実機での効き方は項目 S2 で確かめる。**仮置き**） |
| 署名の鍵 | サーバーの `CLIENT_SECRET` と同じ値をクライアントに渡す（[CLAUDE.md](../CLAUDE.md) の「署名の鍵」）。鍵の値をコマンドライン・画面・スクリーンショット・この表に出さない |
| サーバー | `make up` と `make seed`。録画用データは Nexus の `docs/workflow/recording.md` の 1 節と、サーバーの `api/database/seeders/Recording/README.md` に従う（`make seed-recording`、`make seed-recording-one SEEDER=<クラス名>`）。録画用の版（`7777777777`）が要る画面は、その README の「録画用の版と配信ファイル」 |
| プレイヤーの指定 | メール・通知・ログインボーナスの状態は `RECORDING_PLAYER_MY_ID=<my_id>` で**既存の 1 人**に入れる。`my_id` は画面には出ない。サーバーの `sys_player` から選ぶ。端末とプレイヤーの対応は取れないので、**実機で（アプリを新規に起動して）作った直後の、最新の行**を使う（**仮置き**。サーバー README の「クライアントを `--e2e-reset` で起動して控える」はデスクトップ向けなので写さない） |
| 撮り直し | 録画用のデータを消すのは種別ごとのリセット（`SEEDER=RecordingNotificationResetSeeder`・`RecordingMailboxResetSeeder`・`RecordingInformationResetSeeder`）。**`make seed-recording-reset` は他の録画用データも消す**ので使わない（人の決定。Nexus の通知の progress R8）。レート制限の回数は `make seed-recording-clear-cache`（開発専用）で戻す |
| メールの前提 | メールの mst（`rec_mail_`）は**基底 DB にだけ**入る。API から見えるのは、いまの版が基底 DB のときだけ。録画用の版（`7777777777`）を build 済みで `make seed-recording` がそれを最新にしていると、メールは見えない。順序の例: `make seed` → `make seed-recording-one SEEDER=RecordingMailboxSeeder RECORDING_PLAYER_MY_ID=<my_id>`（メールの確認では `make seed-recording` を流さない）。すでに録画用の版が最新なら、先に版を基底 DB に戻す（サーバーの Recording/README.md の「録画用の版と配信ファイル」のリセット。他の録画用データも消える）。詳細は同 README の「メールボックス」 |

### 2-1. 実機での最初の 1 回

実施した結果は各項目の表に書く（ここは導線だけ）。**未実施。手順は仮置き（実機で直す）**

1. 環境変数（鍵・接続先の 6 つ。https / wss の**ステージング以上**が要る。release は http / ws に繋がらない）を設定し、`make release-product` → `make verify-product`
2. `make export-android`（Android）/ `make export-ios`（iOS）。Android は `adb install build/export/nexus.apk`。iOS は Xcode の「Devices and Simulators」などで `build/export/nexus.ipa` を入れる（署名の材料は人が用意）
3. 起動は、`NEXUS_CLIENT_SECRET` と `NEXUS_RELEASE_CLIENT_SECRET` を外した環境でインストールした端末で行う（端末側に環境変数は無いが、手順の取り違えを防ぐ）。sign_up まで進める → **S1・S4**
4. **S5**（release で書き出せている確認）: 検査用に `[nexus]` の `api_base_url` を http にした複製を書き出す（`make verify-product` が落ちるので、`build/release-product/project.godot` を書き換えたあと、`python3 tools/export_product.py export android` を直接呼ぶ。製品として配らない）。起動して「接続先の設定が正しくありません」が出れば release。通ってしまえば debug テンプレートで書き出している
5. 続けて **C3**（安全領域）・**C6**（背面からの復帰）・**C8**（通信。通知の発生は **N2**）を、4 節以降の手順どおりに通す

## 3. 共通の項目

機能の節からは ID で参照する。手順は 1 つだけここに書く。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| C1 | スクロールとタップの見分け | 長い一覧（メール・お知らせ・通知）で、行の上から指でドラッグしてスクロールし、**行の上で指を離す**。次に、行を指で軽くタップする | ドラッグして離しても詳細は開かない。軽いタップでは開く。行以外の場所のドラッグでもスクロールする | mailbox 設計 1-7・MB-U5、Client #25・#29・#38、Nexus の mailbox・information・notification retro | | | 未 |
| C2 | Android の戻る操作 | Android で、各画面（メール一覧・メールの詳細・お知らせの一覧・本文・通知）で端末の戻る（ジェスチャーとボタンの両方）を操作する | 重ねた部品（メールの詳細・結果・確認）があれば部品だけ閉じる。無ければ画面の「戻る」と同じ（ホームへ。お知らせの本文は一覧へ）。アプリが落ちない・ホームで戻るとアプリが閉じる | mailbox 設計（重ねる部品の閉じ方）・information 設計 0 節・notification 設計（いずれも「仮置き。実機は未確認」） | | | 未 |
| C3 | 安全領域 | ノッチ・ホームバー付きの端末で、ホーム・ログインボーナス・メール・お知らせ・通知を縦向きで開く | 上端のノッチ・下端のホームバーに、文字・ボタンが重ならない。下端のボタンが押せる。余白が広すぎて内容が切れない | home-player-info 設計 E6、login-bonus-calendar 設計 1-4（`SafeAreaMargins`。iPhone X の目安は上 約 127・下 約 98）、Client #25・#29・#38 | | | 未 |
| C4 | VoiceOver・TalkBack の読み上げ | iOS は VoiceOver、Android は TalkBack を入れて、ホームのアイコンだけのボタンを順にフォーカスする | 下の「読み上げの名前」どおりに読む。スタミナは押せることも説明される | home-player-info 設計 10-2（N1・H-U14）、Client #30・#32・#33・#38 | | | 未 |
| C5 | 重い画面の 60fps | debug ビルドで FPS を見ながら（Godot のリモートデバッガの FPS、または端末の画面録画で目視。**測り方は仮置き**）、対象の画面を開き、一覧をスクロールする | 60fps 近くを保つ。カクつきが目で見て分かるほど無い（数値の基準があるのはログインボーナスの L1 だけ） | login-bonus-calendar 設計 7 節、mailbox 設計 MB-U5、notification 設計 NC-P11 | | | 未 |
| C6 | バックグラウンドからの復帰 | ホームを開いたまま、アプリを 50 秒ホーム画面へ戻して（バックグラウンド）、戻る。スタミナが回復途中のプレイヤーで行う（回復間隔 20 秒・`current = 40`・`last_recovery_at = 現在`。再現の仕方は home-player-info 設計の 8-1） | 戻った瞬間に、経過した分（2〜3 点）が一度に反映される。画面が固まらない | home-player-info 設計（client_design.md）のケース 14・E5（`NOTIFICATION_APPLICATION_RESUMED`・`FOCUS_IN`。手動・未確認になりうると明記） | | | 未 |
| C7 | アプリが止まっている間のタイマー | 429 を出して「あと約 N 秒後に」を出し（`--e2e-fail-login=429` は実機では使えないので、sign_up の連打で本物の 429 を出す。サーバー側で `THROTTLE_SIGNUP_RATE_LIMIT_WINDOW`（秒。既定 3600。`config/security.php`）を短くして窓を縮めておく。回数は `make seed-recording-clear-cache` で戻す）、N が減っている途中でバックグラウンドへ → 20 秒後に戻る。同様に、スタミナのポップアップを開いたままバックグラウンドへ → 戻る | 戻ったあと、カウントダウンが止まらず 0 まで進み、ボタンが有効になる（止まったぶんは追いつかなくてよい。ずれは許容）。ポップアップは固まらない | title-to-home 設計 確認事項 17、Client #40・#37（429）、Client #33（スタミナ） | | | 未 |
| C8 | 実機の通信（Reverb・トースト） | ホームを開いた状態で、そのプレイヤー宛の通知が来るようにして、トーストの受信を待つ（手順は N2） | トーストが出る。実機の通信が切れても画面が固まらない（機内モードにして戻す）。**再開（notification 設計 5-5。実装後に確かめる。仮置き C7・C8）**: ログは debug ビルドを端末につないで見る（iOS は Xcode のコンソール、Android は `adb logcat`。`[Reverb]` で絞る。**手順は仮置き**）。機内モードのままホームで待ち、**再試行 5 回（3 秒間隔）がすべて失敗して止まった**（ログに「最大再接続回数に達しました」）あと、機内モードを切ってアプリを背面→前面に戻すと、再接続して購読が成功する（ログに「接続確立」「チャンネル購読成功」）。**接続中・再接続の待機中に背面→前面を繰り返しても、二重に接続しない**（確かめ方: ログの「接続確立」が 1 回だけ。サーバー側が見られるなら、そのプレイヤーの Reverb の接続数が 1 本のまま）。**長く背面にしたあと（アクセストークンの期限が切れる長さ。サーバーの設定値は未確認）の復帰**: 再開後にチャンネル認証が失敗しても、再び前面へ戻すと繋ぎ直して購読が成功する（失敗のままにならない）。ログアウト（セッション切れ）後に前面へ戻しても接続しない（実機で再現しにくければ単体テストに委ねる）。ログイン前は起動直後にタイトルで背面→前面にして接続しないことを見る | notification 設計 Q3・Q5・Q10、Client #38（H）、client-architecture S3（Toast の通信を `ReverbClient` へ分けた。接続・認証・再接続は単体テストで通らない） | | | 未 |
| C9 | 文字の大きさ・読みやすさ・絵文字 | 一覧・詳細・ホームを実寸で見る | 最小 24 の文字が読める。ボタンが親指で押せる。カテゴリのタブが右端で見切れても横スクロールで見える。文字が四角い欠字になっていない | Client #26・#31、mailbox 設計 0 節 j・MB-U6、notification 設計 NC-P7 | | | 未 |

C4 の読み上げの名前（ホーム）: ログインボーナス・メール・お知らせ・通知（未読があるときは「お知らせ（未読あり）」「通知（未読あり）」）、コイン・ダイヤ、スタミナ（説明「タップすると次の回復までの時間を表示します」）。

## 4. ホーム（home-player-info）

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| H1 | 左右の縦の列の見た目（ボタン 144・アイコン約 88・バッジ 36） | ホームを開く。右はログインボーナス→メール、左はお知らせ→通知の順 | 大きさ・並び・未読の点が見て取れ、押せる。重なりや切れが無い | Client #31（「人が静止画で確定する」）、#30 | | | 未 |
| H2 | 最上段の幅の収まり（最大桁） | レベル 100・スタミナ 999/999・コイン 999,999,999+・ダイヤ 999,999+ のプレイヤーでホームを開く（スタミナ 999 は Client #33 の mst_player_level.max_stamina の検証用設定。**コイン・ダイヤを 999,999,999+・999,999+ にする所持の書き換えの作り方は未整備（仮置き）**。作れる桁まででよく、作れなかった桁は結果に書く） | 最上段が収まる。溢れ・省略記号が無い。桁が変わってもアイコンの位置が動かない | Client #33（実機は stretch で拡縮される前提・未確認）、#32 | | | 未 |
| H3 | スタミナのタップの押しやすさ | スタミナの数字を指でタップする（片手で 10 回） | 狙ったとおりに押せる（タップ領域の高さは 48px で、目安より小さい） | Client #33（「実機で押しやすさを確認してほしい」） | | | 未 |
| H4 | スタミナのポップアップの開閉 | スタミナをタップ → 表示を確認 → 5 秒待つ → 開き直す → ポップアップの外をタップする | 「次の回復まで mm:ss」が出る（満タンなら「スタミナは満タンです」）。一定時間か外のタップで閉じる。開き直すと 5 秒に戻る | Client #32・#33 | | | 未 |
| H5 | 読み上げ | C4 を実施 | C4 のとおり | home-player-info 設計 10-2 | | | 未 |
| H6 | 安全領域 | C3 を実施（ホームの最上段・下端） | C3 のとおり | Client #31 | | | 未 |

## 5. メールボックス（mailbox）

準備: `make seed-recording-one SEEDER=RecordingMailboxSeeder RECORDING_PLAYER_MY_ID=<my_id>`（受信箱に 9 通。**いまの版が基底 DB であること**。2 節の「メールの前提」）。終わったら `make seed-recording-one SEEDER=RecordingMailboxResetSeeder`。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| M1 | 実機で一覧が開き、受け取れる | ホームのメールを開く。未読のメールの詳細を開き、添付を受け取る。「一括で受け取る」を押す | 7 通が出る（残り 2 通は期限切れと論理削除済みで出ない。期限が 5 分後のものは 5 分後に消える）。受け取るとホームのコイン・アイテムの数が実サーバーの応答どおりに変わる（メールで gold を受け取ってもホームのコインは変わらない、は仕様） | Client #22（サーバー実機の応答・HTTP 経由は未確認）、#25 | | | 未 |
| M2 | スクロールとタップ | C1 を実施（行はメール） | C1 のとおり | Client #25 | | | 未 |
| M3 | 戻る・安全領域・絵文字・文字 | C2・C3・C9 を実施。メールの本文・タイトルに絵文字を含む行を見る | C2・C3・C9 のとおり。絵文字は欠字（四角）にならない（出ない場合は NG として人に渡す。優先度の帯・ラベルで代替済み） | Client #22・#25（絵文字は未確認）、mailbox 設計 MB-U6 | | | 未 |
| M4 | 件数が多いときの重さ | 数十通を超える受信箱で一覧をスクロール（C5） | C5 のとおり。重ければ仮想化・上限を別機能で検討 | mailbox 設計 MB-U5 | | | 未 |

## 6. お知らせ（information）

準備: `make seed-recording-one SEEDER=RecordingInformationSeeder`（18 行・一覧に出るのは 14 件。プレイヤー指定は不要）。終わったら `make seed-recording-one SEEDER=RecordingInformationResetSeeder`。**入れ直すと `id` が変わり、端末の既読が捨てられる**ので、I1 の途中・前には流さない。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| I1 | 既読ファイルの書き込み | 一覧を開き、お知らせを 1 件開いて本文を表示する → アプリを完全に終了 → 再起動してホーム → 一覧を開く | そのお知らせが既読（「●」なし・タイトル Regular）のまま。他は未読のまま | Client #28（実機での `rename_absolute` による上書き。`LocalAuthTokenRepository` と同じ作り）、information 設計 5 節（既読の行は「●」なし・タイトル Regular・不透明度 0.8。設計で確認済み） | | | 未 |
| I2 | リンクのタップ・長い本文 | 本文にリンクのあるお知らせを開き、リンクをタップする。長い本文をスクロールする | リンクが端末のブラウザで開く。本文がスクロールでき、リンクのタップと見分けられる | Client #27・#29（リンクのタップ。実機は未確認） | | | 未 |
| I3 | スクロールとタップ | C1 を実施（行はお知らせ） | C1 のとおり | Client #29 | | | 未 |
| I4 | 戻る・安全領域 | C2・C3 を実施 | C2・C3 のとおり。本文の戻るは一覧へ | Client #29 | | | 未 |
| I5 | ログイン後に公開されたお知らせ（ケース G の実機版） | ログインしてホームを開いたまま、`make seed-recording-one SEEDER=RecordingInformationAddSeeder` を流す → 一覧を開き直す | 先頭に 1 行増える | information 設計のケース G（実機での確認は出どころに記載なし。**仮置きで足した**） | | | 未 |

## 7. 通知（notification）

準備: `make seed-recording-one SEEDER=RecordingNotificationSeeder RECORDING_PLAYER_MY_ID=<my_id>`（6 件。未読 3）。100 件の上限は `SEEDER=RecordingNotificationManySeeder`（未読 105 件。一覧は新しい 100 件）。終わったら `SEEDER=RecordingNotificationResetSeeder`。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| N1 | スクロールとタップ・戻る・安全領域 | C1・C2・C3 を実施（行は通知） | C1〜C3 のとおり。タップした行だけが既読になる（押していない行が既読にならない） | Client #38・Nexus の通知 progress R1、retro（押していない行に `read` が飛んだ 1 件は原因不明） | | | 未 |
| N2 | トースト受信 → 鈴の点（Reverb の実機） | ホームを開いて待つ。2 人目のアカウントでログインし、対象プレイヤーの `my_id` を宛先にフレンド申請（`POST /friend/apply/send`。`my_id` は申請先。クライアントに申請の画面が無ければ API クライアントで。**手順は仮置き**）を送る | トーストが出て、ホームの鈴に未読の点が付く。通知画面を開くと一覧に増えている。**再開の確認（notification 設計 5-5。実装後。C8 の手順で Reverb の再試行 5 回をすべて失敗させて止めてから）**: 止まっている間に対象宛の通知を作り、機内モードを切って前面へ戻すと、再接続し、**未読の点が付く**（トーストは出なくてよい。通知画面を開いている間は一覧が変わらず、ホームへ戻ると点が付く）。未読の確認の失敗（機内モードのまま前面へ戻す）では何も出ない | Client #38（H の本物の受信は未確認）、Nexus の通知 progress R4、client-architecture S3（Toast の通信を `ReverbClient` へ分けた。接続・認証・再接続は単体テストで通らない） | | | 未 |
| N3 | 100 件の一覧の 60fps | `RecordingNotificationManySeeder` の後、通知画面を開き一覧をスクロール（C5） | 100 件が出る。C5 のとおり。重ければ遅延生成を検討 | Client #38、Nexus の通知 progress R3、notification 設計 NC-P11 | | | 未 |
| N4 | 鈴の読み上げ | C4（未読があるとき「通知（未読あり）」、無いとき「通知」） | C4 のとおり | home-player-info 設計 10-2、Client #38 | | | 未 |
| N5 | 受信時の購読の順 | N2 の受信で、点が付いたあとに通知画面を開き、未読の数が一覧と合っている | 点・一覧・未読の数が食い違わない | notification 設計（`AppContext` と `HomePresenter` の購読の順。実機） | | | 未 |

## 8. ログインボーナス（login-bonus-calendar）

準備: [2 節](#2-実機の準備)のサーバーに `make seed-recording` と、`daily_login` が有効であること。状態は、その端末のプレイヤーで 1 回ログインし、2 節のとおり `my_id` を選んで、`make seed-recording-one SEEDER=RecordingLoginBonusProgressSeeder RECORDING_PLAYER_MY_ID=<my_id> RECORDING_LOGIN_BONUS_SCENARIO=<番号>` で作る（番号の意味はサーバーの Recording/README.md の「ログインボーナスのカレンダー」。日をまたぐと状態が変わるので、確認の直前に流す）。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| L1 | 最大構成の 60fps（iPhone X 基準） | 通常 7＋VIP 7＋報酬 5 行が出る最大構成にして（その番号は設計 7 節・サーバー README に無い。**番号を実測して結果に書く**）、ログイン直後の画面とホームから開いた画面を表示し、押印のアニメーションを見る | 背景動画の再生中も 60fps（フレーム 16.6ms）。指標は設計 7 節・`v2_measurements.md`（ドロー呼び出し約 123・オブジェクト約 507） | Client #9・#10・#6、login-bonus-calendar 設計 7 節（R2。実機は未測定） | | | 未 |
| L2 | 安全領域 | C3 を実施（ログインボーナス画面） | C3 のとおり。受け取りボタン・「タップの案内」が下端に隠れない | login-bonus-calendar 設計 1-4・Client #3 | | | 未 |
| L3 | アイコンが書き出しで出る | 書き出したアプリで、カレンダーの各マスと報酬の行を見る | アイテムの絵がすべて出る（文字だけになっていない） | Nexus の login-bonus-calendar issues R3（動的パスのアイコンが書き出しに入らない。`preload` の表にした対策の確認） | | | 未 |
| L4 | VIP の再受け取り | 番号 `8` で、再受け取りのボタンを押す | ボタンが出て、押すと配られ、ホームの数字が変わる | Client #10（実機の確認は出どころに記載なし。**仮置きで足した**。実機の通しとして） | | | 未 |

## 9. 背景の月（background-moon-phase）

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| B1 | 端末のタイムゾーンの値 | iOS・Android で、OS の「タイムゾーン」を東京・シドニー（南半球）に切り替えて、タイトル・ログインボーナス・ホームを開く（開発機の `TZ=Australia/Sydney` の確認は済み。実機の値を見るには、debug ビルドで `Time.get_time_zone_from_system()` の返り値を表示するか、月の傾きを目で見る。**確かめ方は仮置き**） | 日本では北の見え方、シドニーでは南の見え方（満ちていく側が逆）。3 画面で同じ月が同じ位置に出る | Client #14・#15・#16、Nexus の background-moon-phase retro（「実機で何を返すかは未確認」） | | | 未 |

## 10. 署名の鍵・書き出し・配信（client-secret-protection・master-distribution）

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| S1 | 書き出したアプリで埋め込んだ鍵が読める | `make release-product` → `make verify-product` で作った複製を書き出し、`NEXUS_CLIENT_SECRET`・`NEXUS_RELEASE_CLIENT_SECRET` を外した環境（実機）で起動し、sign_up まで進める | sign_up が成功する（「鍵が設定されていません」が出ない）。`preload` した定数が読める | Client #20・#21、Nexus の client-secret-protection issues R1（書き出し後の Godot 4.7 の挙動は未確認） | | | 未 |
| S2 | 実機での接続先の上書き | 実機に入れたアプリが、2 節の接続先でサーバーに繋がる（環境変数が効くか、`[nexus]` の書き換えが必要か） | ログイン → ホームまで進む。**どちらで効いたかを結果に書く**（2 節を直す材料） | CLAUDE.md の `ApiConfig`（実機の効き方は記載なし。**仮置きで足した**） | | | 未 |
| S3 | 実 CDN の https 配信でのマスター更新 | release ビルドで、https のマスター配信（実 CloudFront）から更新する | 更新に成功する。http の基準 URL は release で拒否される。**API・Reverb も https / wss で繋がる**（S4） | master-distribution 設計 5 節・Client #18・#19（R24・R58。単体テストのみ） | | | 未 |
| S4 | 製品の実機で https / wss の本番（またはステージング）に接続できる（肯定側） | `NEXUS_RELEASE_*` を設定して `make release-product` → `make verify-product` で作った複製を **release テンプレートで**書き出し、実機で起動する | ログイン・マスター更新・通知（Reverb）が動く | release-transport-security 設計 2-2・2-4 | | | 未 |
| S5 | release で書き出した製品は、接続先を http にすると拒否される（否定側。release で書き出せている確認にもなる） | `[nexus]` の `api_base_url` を http にした複製を書き出して起動する（検査用に `make verify-product` を通さずに作る。製品として配らない） | ログイン前に「接続先の設定が正しくありません」が出て、サーバーにリクエストが届かない。**debug テンプレートで書き出すと通ってしまう**ので、通ったら書き出しが debug である | release-transport-security 設計 2-4 | | | 未 |
| S6 | `make verify-product` が、接続先を http にした複製で不合格になる（実機不要） | `build/release-product` の `[nexus]` の `api_base_url` を http に書き換えて `make verify-product` を実行する | 終了コード 6（make 経由では verify-product が 6 をそのまま返さず 2 になる）。理由コードだけが出て、値は出ない | release-transport-security 設計 3 節 | | | 未 |

## 11. エラーの Slack 通知（error-report-to-slack。QA の複製）

設計: `docs/design/error-report-to-slack/client_design.md` 9-2。QA の複製（`make release-qa`）で行う。結果にチャンネル名・webhook の URL を書かない。

| ID | 確認すること | 手順 | 期待結果 | 出どころ | 担当 | 日付 | 結果 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| V-1 | 本物の webhook で投稿できる（QA の複製） | 専用のテスト用チャンネルの webhook を `NEXUS_QA_EMBED_REPORT_WEBHOOK_URL` に入れて `make release-qa` で QA の複製を作り、書き出して実機に入れる。想定外のエラー（検証用の起こし方は人が決める）を起こし「Slack に通知」を押す | チャンネルに 1 投稿が残る。見出し・項目名が設計 5-4 のとおり。マスク済み（プレイヤー ID が伏せ字・トークン・メール・端末のパスが無い）。リクエストのヘッダー・ボディは許可した項目だけ | 設計 9-2 V-1 | | | 未 |
| V-2 | 製品の複製で出ない | `make release-product` の複製（`NEXUS_QA_*` を環境に入れたまま）を書き出して実機で想定外のエラーを起こす | ダイアログもボタンも出ない。現状の `ErrorView` の表示だけ | 設計 9-2 V-2 | | | 未 |
| V-3 | 通知先の URL が画面・投稿に出ない | V-1 の投稿とダイアログを見る | webhook の値・ホスト以外の URL の一部が無い | 設計 9-2 V-3 | | | 未 |
| V-4 | 失敗の表示 | 機内モードで「Slack に通知」→ 戻して押し直す | 「通信できませんでした」→ 30 秒後に押し直せる。自動では再送されない | 設計 9-2 V-4 | | | 未 |
| V-5 | 実機のダイアログの見た目 | 縦長・ノッチ付き端末 | 安全領域に重ならない・ボタンが押せる・スクロールとコピーが動く（C3・C9） | 設計 9-2 V-5 | | | 未 |
| V-6 | リダイレクトを辿らない | 実機では確認しない。許可リスト外のホストは使えないので**単体テスト**で確かめる（`max_redirects = 0` の結果の形は、Godot の実測を単体テストか手元のヘッドレスで確かめる） | — | 設計 9-2 V-6 | | | 対象外: 実機で 3xx を返す許可ホストを用意できない。単体テストで確認 |
| V-7 | Slack の仕様の確認 | 公式ドキュメントで、メッセージの上限・数え方・レート制限（429 の応答）・書式のエスケープ・成功の応答に加えて、webhook に送る本文の形（`text` だけでよいか）と、必須・不要のヘッダー（`Content-Type`）を確かめる | 設計 5-5・6-3 の定数と分類が合う。合わなければ設計を直す | 設計 9-2 V-7 | | | 未 |
| V-8 | Android の戻る操作 | ダイアログを開いて端末の戻る | 仮置き（案 A）: 投稿中以外はダイアログが戻る操作で閉じる。**背面の画面も同じ操作で「戻る」を実行するか**を記録する（実行するなら案 B か別の対策を設計の H-14 で再検討。C2 と同じ手順に追加） | 設計 9-2 V-8 | | | 未 |
| V-9 | release テンプレートの QA ビルドで想定外を捕まえられる | release テンプレートで書き出した QA の複製で、`push_error`・実行時エラー・`AppError` を起こす | ダイアログが出る。スタックトレースが空でも「取得できず」で投稿できる。**`push_error` の量が多すぎないか数える**（多ければ ERROR 型を外す） | 設計 9-2 V-9 | | | 未 |
| V-10 | ダイアログが最上段に出る | 想定外のエラーを起こしたとき、画面にメール詳細・お知らせ本文・規約閲覧・スタミナのポップアップなどの重ねる部品が開いている状態（メールの詳細を開いたまま、お知らせ本文を開いたままなど。起こし方は開発の実行の `--qa-report-trigger`〔設計 8-3〕か本物の失敗）で、ダイアログを出す。続けて、ダイアログの表示中にトーストを受信させる（C8 の手順） | ダイアログが、画面・`OverlayHost` の部品（暗幕を含む）・全画面の部品のすべてより**上**に出て、背面のどこもタップに反応しない。トーストは設計どおりダイアログの**上**に出る（設計 H-17 の回答で変わる） | 設計 9-2 V-10 | | | 未 |

## 出どころの一覧

PR は [NexusMobileGameClient-Godot](https://github.com/BENieBlack/NexusMobileGameClient-Godot) の番号。台帳は Nexus の `docs/progress/<機能>/`。

| 機能 | 出どころ |
| --- | --- |
| 共通 | Client #25・#26・#29・#38・#40、各機能の client_design.md の「実機」「未確認」、Nexus の mailbox・information・notification の retro |
| ホーム | Client #30〜#33、home-player-info 設計 10 節 |
| メールボックス | Client #22・#25・#26、mailbox 設計 0 節 j・1-7・MB-U5・MB-U6、Nexus の mailbox progress・retro |
| お知らせ | Client #27〜#29、Nexus の information retro |
| 通知 | Client #30・#38・#40、notification 設計、Nexus の notification progress R1〜R8・retro |
| ログインボーナス | Client #3・#6・#9・#10、Nexus の login-bonus-calendar issues R3 |
| 背景の月 | Client #14〜#16、Nexus の background-moon-phase retro |
| エラーの Slack 通知 | error-report-to-slack 設計 9-2（V-1〜V-10） |
| 鍵・配信 | Client #18〜#21、Nexus の client-secret-protection issues R1 |

## この手順書に載せていないもの

クライアントの実機の確認ではないので載せなかった。

- 録画用の版（R19・R14）の実機の build での確認、PCK の実機での読み込み・ストア規約（R23）: サーバー・tool・Nexus の課題。
- 通知・メール・お知らせの時刻が UTC のまま（NC-U3）: 実機でなくても分かる既知の仕様で、直すのは別の機能。
- 録画（Movie Maker のフレーム固定）の下でのタイマー（確認事項 16）: 実機ではなく録画の手順の確認。
