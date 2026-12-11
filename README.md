# jusnity-environment-hardening-lab-clubnets（`solution` ブランチ：4層の修正）

株式会社クラブネッツが公表した「[【重要】CNポイント サテライトシステムへの不正アクセスによる一部サービス停止および個人情報流出の可能性に関するお知らせ＜第1報＞](https://www.clubnets.jp/infos/id/221)」（2026年10月29日）、[第2報](https://www.clubnets.jp/infos/id/222)（2026年11月4日）、[第3報](https://www.clubnets.jp/infos/id/223)（2026年11月12日）、[停止していた一部サービス再開のお知らせ](https://www.clubnets.jp/infos/id/227)（2026年11月24日）をもとに、**再開にあたって公表された対策（言語およびミドルウェアの最新化・保有個人情報量の縮小など）を、手元の Docker で確かめる非公式の学習用リポジトリ**です。

解説記事：<https://jusnity.shian.space/blog/environment-hardening-lab-clubnets/>

> **重要な注意・利用境界（必ず確認してください）**
>
> - 本リポジトリは株式会社志庵（Jusnity）が作成した**非公式の学習用教材**です。株式会社クラブネッツとの提携・認定・公式の関係はありません。
> - データはすべて**架空**です（山田 太郎、東京都サンプル区、`090-0000-00xx`、`@example.invalid` など）。実データや実在する認証情報を入れないでください。
> - 公式発表は脆弱性の名前・種類・製品名・版を公表していません。本ラボは**悪用された脆弱性やリモートコード実行の手口を再現していません**。攻撃コードは含まず、「侵入された後」を仮定して、被害を広げ得る構成や検知を妨げる構成（古い部品、余分な個人情報、書き込める公開ディレクトリ、残らないアクセスログ）を教材として確かめます。
> - 第三者が管理するシステムに対して、このリポジトリのスクリプトを実行しないでください。インターネットへ公開しないでください（ホスト側は `127.0.0.1` にだけ開きます）。
> - **Docker Engine 28.0.0 以降**での実行を推奨します。起動中は、認証なしの GET に応じる構成のため、不審な外部サイトを閲覧しないでください。
> - 終わったら必ず `docker compose down -v` で停止・削除してください。

## ブランチ構成

| ブランチ | 内容 |
|---|---|
| `main` | 設定不備のある構成と `scripts/reproduce.sh`（解答ファイルなし） |
| `solution` | 4つの層を直した構成と `scripts/verify_fixed.sh` |

## 構成図（`solution`）

```text
[ブラウザ / curl]
   │ 127.0.0.1:${LAB_PORT:-21040}
   ▼
[gateway: nginx 1.27]  access_log 有効（標準出力 → docker compose logs gateway）
   │  /files/ ── ./gateway/public を読み取り専用で配信（アプリとは共有しない）
   │  /       ── app:8000 へ転送
   ▼
[app: Python 3.12, uid 10001, read_only, cap_drop: ALL]  lab_markup 2.0.0（入力をエスケープ）
   │  backend（internal）ネットワーク経由で DB へ接続（gateway は DB に到達不可）
   ▼
[db: PostgreSQL 16]  lab_members は会員番号・ニックネーム・残高だけ
```

## 層ごとの修正

| 層 | main の不備 | solution の修正 |
|---|---|---|
| 1. 部品 | 架空の部品 `lab_markup` 1.3.2 が入力をそのまま HTML に埋め込む | 2.0.0 に更新（`html.escape`）。`/api/inventory` で版を確かめる |
| 2. データ | DB が使わない氏名・メール・電話・住所・生年月日を持つ | `db/init.sql` から列ごと削り、照会に要る3項目だけを持つ。`lab_app` の SELECT も2表に限定 |
| 3. 実行権限（教材用に足した関連対策） | root で動き、入口が配信するボリュームに書き込める | uid 10001 で実行、コンテナを `read_only`・`cap_drop: [ALL]`・`no-new-privileges`、配信ファイルは gateway だけが読み取り専用で mount、`gateway` と `db` のネットワークを分離 |
| 4. ログ（教材用に足した関連対策） | `access_log off` | `combined` 形式で記録し、404 と 200 を状態コードつきで確かめる |

### 確かめた範囲（正直な仕様範囲）

- ログは `docker compose logs` で見える範囲だけを確かめています。保存期間・改ざん防止・外部への転送・検知のルールは実装していません。
- アプリの外向き通信の制限、本体とサテライトのネットワーク分離、ポイント減算の監査、`gateway`（nginx）側の非 root 化・`read_only` 化は実装していません。
- DB のロール `lab_app` は2表の SELECT だけを持ちますが、`pg_catalog` など標準の参照は残ります。DB 権限は採点の対象外です。
- `lab_markup` と架空のアドバイザリ `LAB-ADV-2026-01` は教材用の作りもので、実在の製品・脆弱性ではありません。

## 公式発表の事実と教材用に創作した実装の境界

| 公式発表で確認できる事実 | 教材用に創作した実装（実システムの推定ではありません） |
|---|---|
| 原因は「対象のサテライトシステム上で稼働するアプリケーションに存在する脆弱性を悪用した、外部からのリモートコード実行（RCE）攻撃」（第2報）。脆弱性の名前・種類・製品名・版は未公表 | 手口は再現しない。侵入後を仮定し、`docker compose exec` でアプリの実行ユーザーとしてファイルを置く操作で代える |
| 再開にあたっての対応「言語およびミドルウェアの最新化」（再開告知） | 架空の部品 `lab_markup` の古い版（1.3.2。架空のアドバイザリで 2.0.0 未満に問題あり）を使い、`/api/inventory` で版を確かめる |
| 再開にあたっての対応「保有個人情報量の縮小」（再開告知） | アプリが使わない氏名・メール・電話・住所・生年月日をサテライト側 DB が持っている構成 |
| 「攻撃者によって弊社サテライトサーバー内に作成されたファイルが外部からダウンロードされたことを示すアクセスログが確認されました」（第3報）。ファイルの置き場所とダウンロードできた理由は未公表 | **教材用に足した関連対策**：アプリが root で動き、入口が配信するディレクトリに書き込める構成 |
| 同上（アクセスログの再調査で確認） | **教材用に足した関連対策**：入口のアクセスログが残らない構成（`access_log off`） |
| 「インフラ環境の移管」「その他アプリケーションの改修（主にセキュリティ関連の対応）」（再開告知）。中身は未公表 | 再現していない |

ポイントの不正利用（3名・計27件・合計23,743ポイント、第3報）の手口は公表されておらず、本ラボでは扱いません。

## 必要環境

- Docker Engine 28.0.0 以降と Docker Compose v2
- `bash`、`curl`、`python3`（スクリプトの判定に使います。macOS / Linux で確認）

## 検証の手順（`solution`）

`main` から切り替える場合は、先に `main` 側で `docker compose down -v` を実行してください。

```bash
docker compose down -v
docker compose up -d --build
./scripts/verify_fixed.sh
docker compose down -v
```

`verify_fixed.sh` は最大40秒 `/ready`（`service` と `variant=hardened-solution`）を待ち、次の4点を1件ずつ確かめます。1件でも期待と違えば終了コード 1 で止まり、すべて通ると `ALL FIXED CHECKS PASSED` を出します。どれか1層を `main` の状態に戻すと、その層の検査で落ちます。

1. 部品の層：`lab_markup` が 2.0.0 以上で、タグを含む入力はエスケープされ、通常の文は表示される。
2. データの層：サテライト側 DB の全表を JSON にして、架空の氏名・メール・電話・住所・生年月日が無い。ポイント照会は従来どおり動く。
3. 実行権限の層：アプリの実行ユーザーと PID 1 が uid 0 でない。`/app/public` への書き込みは拒否され、そのパスは `/files/` で 404。アプリに書き込み可能な mount が無い。`/files/guide.txt` は配信される。
4. ログの層：存在しないファイル（404）と `guide.txt`（200）への要求が、毎回変わる目印とパス・状態コードつきで入口のログに残る。

ポートは `LAB_PORT=21140 ./scripts/verify_fixed.sh` のように変えられます（`docker compose up` にも同じ値を渡してください）。

`main` の `scripts/reproduce.sh` をこの構成に当てると、部品の層の検査で終了コード 1 になります。

## 関連リンク（Jusnity）

- 解説記事：<https://jusnity.shian.space/blog/environment-hardening-lab-clubnets/>
- 実践演習の例題：[Jusnity の例題一覧](https://jusnity.shian.space/drills/)
- 法人研修・相談：[お問い合わせ](https://jusnity.shian.space/contact/)

## ライセンス

MIT License（[LICENSE](LICENSE)）
