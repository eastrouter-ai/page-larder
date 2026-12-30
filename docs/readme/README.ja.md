<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="banner-dark.png">
    <img src="banner-light.png" alt="page-larder" width="1280">
  </picture>
</p>

<p align="center"><strong>自分のサーバーで動かす「あとで読む」ライブラリ。開くと、読むのを止めた文が表示されます。</strong></p>

<p align="center"><a href="../../README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.es.md">Español</a> · <b>日本語</b> · <a href="README.pt-BR.md">Português (Brasil)</a></p>

<p align="center"><a href="https://eastrouter.com/?utm_source=github&amp;utm_campaign=oss-page-larder">ウェブサイト</a> · <a href="#インストール">インストール</a> · <a href="../../GUIDE.md">ガイド</a></p>

<p align="center"><sub>プログラムとガイドは英語です。</sub></p>

## できること

- **読んでいた位置を保持。** ほかの部分を眺めたり別の場所へ飛んだりしても、読んでいた位置はそのままです。移動先から読み進めるか、`Read on from here`を選ぶまで変わりません。
- **本文を保存。** アドレスを貼り付けると、読みやすい本文がサーバーに保存されます。ページを取得できない場合は、本文を貼り付けてください。
- **言葉を検索。** アーカイブも含め、保存したすべてのものを全文検索できます。検索語を含む文が表示され、それぞれから該当の場所へ移動できます。
- **文章に印を付ける。** 文をハイライトして、メモを添えられます。すべてのハイライトは1か所にまとめて一覧表示され、それぞれから本文に戻れます。
- **すっきり整理。** タグ、お気に入り、既読の管理に加え、アーカイブもできます。アーカイブしたものも検索の対象です。
- **好みの表示で読める。** 文字サイズは3種類、表示幅も3種類。ライトとダークを選べて、パソコンでもスマートフォンのブラウザーでも読めます。
- **持ち出しも自由。** すべてのページとハイライトを、1つのMarkdownファイルとして書き出せます。

## 使い方の流れ

### 1. アドレスを指定して記事を保存

`Save a page`を押し、アドレスを貼り付けて`Save`を押します。サーバーには、メニューや広告を除いた読みやすい本文が保存されます。

<p align="center"><img src="step-1.png" alt="保存するページをサーバーが取得している最中の、page-larderのライブラリ画面" width="860"></p>

### 2. 止めた文から読み進める

ライブラリには、読むのを止めた文が大きな文字で表示されます。その文を押せば、本文の途中の元の場所に戻れます。

<p align="center"><img src="step-2.png" alt="page-larderのライブラリ画面。読むのを止めた文が大きな文字で表示され、その前に青いキャレットがあり、下には保存したページの一覧がある" width="860"></p>

### 3. 残したい箇所に印を付ける

`Mark passages`を押してから、文を押します。必要に応じてメモを添えて、ハイライトを保存します。

<p align="center"><img src="step-3.png" alt="文を1つ選んだ状態の閲覧画面。同じ文が印を付ける箇所として示され、メモの入力欄と、保存かキャンセルかの選択肢がある" width="860"></p>

### 4. もう一度見つける

`Search`はタイトルと本文を検索します。見つかった文を押すと、ページのその場所が開きます。

<p align="center"><img src="step-4.png" alt="検索結果。見つかったページの数と、各ページの該当する文が表示され、一致した語には印が付いている" width="860"></p>

## インストール

[Docker](https://docs.docker.com/get-started/get-docker/) が必要です。

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

初回の起動時はアプリをビルドするため、数分かかることがあります。その後、`http://localhost:4000` を開いてください。

## できないこと

スマートフォン向けのアプリやブラウザー拡張機能はありません。画像の保存、読み上げ、ページの共有、AIの利用にも対応していません。

ログインが必要なページは取得できません。JavaScriptが必要なページは、本文がわずかしか取得できないか、まったく取得できません。

## ガイド

設定、データ、開発などの詳細は[ガイド](../../GUIDE.md)（英語）をご覧ください。

---

Acme Reader のオープンソース版です。Acme Inc とは関係ありません。

制作：[EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder)

自動ビルドにより現状のまま公開されています。保守は行われません。

ライセンス：[MIT](../../LICENSE)
