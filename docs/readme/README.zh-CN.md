<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="banner-dark.png">
    <img src="banner-light.png" alt="page-larder" width="1280">
  </picture>
</p>

<p align="center"><strong>部署在你自己服务器上的稍后读书库。一打开，就是你上次停下的那句话。</strong></p>

<p align="center"><a href="../../README.md">English</a> · <b>简体中文</b> · <a href="README.es.md">Español</a> · <a href="README.ja.md">日本語</a> · <a href="README.pt-BR.md">Português (Brasil)</a></p>

<p align="center"><a href="https://eastrouter.com/?utm_source=github&amp;utm_campaign=oss-page-larder">网站</a> · <a href="#安装">安装</a> · <a href="../../GUIDE.md">指南</a></p>

<p align="center"><sub>程序和指南均为英文。</sub></p>

## 功能

- **记住读到哪里。** 随意翻看或跳到别处，原来的阅读位置都不会变，直到你从新的地方接着往下读，或选择 `Read on from here`。
- **留住正文。** 粘贴网址，便于阅读的正文就会存到你的服务器上。如果页面抓取不了，可以直接粘贴它的正文。
- **按词查找。** 全文搜索你保存过的所有内容，归档里的也能搜。结果会显示包含搜索词的句子，每一句都能直达原文位置。
- **标记重点内容。** 高亮句子，还能添加备注。所有高亮集中列在一处，每一条都能跳回原文。
- **井井有条。** 标签、收藏、已读，还有归档，归档的内容照样搜得到。
- **怎么舒服怎么读。** 三种字号、三种版面宽度，浅色和深色模式，电脑和手机浏览器上都能用。
- **想走就走。** 你的所有页面和高亮都能导出为一个 Markdown 文件。

## 看看效果

### 1. 贴上网址，保存文章

点击 `Save a page`，粘贴网址，再点击 `Save`。你的服务器会保存便于阅读的正文，不带菜单和广告。

<p align="center"><img src="step-1.png" alt="page-larder 的书库，服务器正在抓取一个待保存的页面" width="860"></p>

### 2. 从停下的那句接着读

书库会用大字显示你上次停下的那句话。点一下，就回到了文章中间你读到的地方。

<p align="center"><img src="step-2.png" alt="page-larder 的书库：你停下的那句话以大字显示，前面有一个蓝色插入符，下方是已保存页面的列表" width="860"></p>

### 3. 标记想留下的内容

点击 `Mark passages`，再点一个句子。想加备注就加上，然后保存高亮。

<p align="center"><img src="step-3.png" alt="阅读视图：一个句子已被选中，同一句话显示为待标记的内容，另有备注输入框，以及保存或取消的选项" width="860"></p>

### 4. 随时找回来

`Search` 会查找标题和正文。点击搜到的句子，页面就会在那个位置打开。

<p align="center"><img src="step-4.png" alt="搜索结果：显示找到的页面数量，每个页面下列出匹配的句子，搜到的词带有标记" width="860"></p>

## 安装

需要 [Docker](https://docs.docker.com/get-started/get-docker/)。

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

首次启动时会构建应用，可能需要几分钟。完成后打开 `http://localhost:4000`。

## 不支持的功能

没有手机应用，也没有浏览器扩展。不保存图片，不提供朗读和页面分享，也不使用 AI。

需要登录的页面抓取不了。依赖 JavaScript 的页面只能抓到很少的文字，甚至完全抓不到。

## 指南

设置、数据、开发等更多内容，请参阅[指南](../../GUIDE.md)（英文）。

---

Acme Reader 的开源版本，与 Acme Inc 没有关联。

由 [EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder) 构建

由自动构建流程按原样发布，不提供维护。

许可证：[MIT](../../LICENSE)
