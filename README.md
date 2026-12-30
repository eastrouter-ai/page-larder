<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/readme/banner-dark.png">
    <img src="docs/readme/banner-light.png" alt="page-larder" width="1280">
  </picture>
</p>

<p align="center"><strong>A read-it-later library for your own server. It opens on the sentence you stopped at.</strong></p>

<p align="center"><b>English</b> · <a href="docs/readme/README.zh-CN.md">简体中文</a> · <a href="docs/readme/README.es.md">Español</a> · <a href="docs/readme/README.ja.md">日本語</a> · <a href="docs/readme/README.pt-BR.md">Português (Brasil)</a></p>

<p align="center"><a href="https://eastrouter.com/?utm_source=github&amp;utm_campaign=oss-page-larder">Website</a> · <a href="#install">Install</a> · <a href="GUIDE.md">Guide</a></p>

## What it does

- **Keeps your place.** Looking around or jumping elsewhere keeps your place, until you read on from there or choose `Read on from here`.
- **Keeps the text.** Paste an address, and the readable text is stored on your server. If a page can’t be fetched, paste its text.
- **Finds a word.** Search the full text of everything you saved, also in the archive. Sentences with your words are shown, and each leads to its place.
- **Marks passages.** Highlight sentences and add a remark. All highlights are listed in one place, each with the way back to the text.
- **Stays tidy.** Tags, favourites, read, and an archive that search still reaches.
- **Reads the way you like.** Three text sizes, three widths, light and dark, on a computer and in the browser of a phone.
- **Lets you leave.** All your pages and highlights come out as one Markdown file.

## See it work

### 1. Save an article by its address

Press `Save a page`, paste the address and press `Save`. Your server keeps the readable text, without menus and advertising.

<p align="center"><img src="docs/readme/step-1.png" alt="The library of page-larder while the server is fetching a page that is being saved" width="860"></p>

### 2. Go on at your sentence

The library shows the sentence where you stopped, in large letters. Press it, and you are back in the middle of the text.

<p align="center"><img src="docs/readme/step-2.png" alt="The library of page-larder: the sentence you stopped at in large letters, with a blue caret in front of it, and the list of saved pages below" width="860"></p>

### 3. Mark what you want to keep

Press `Mark passages` and then a sentence. Add a remark if you like, and save the highlight.

<p align="center"><img src="docs/readme/step-3.png" alt="The reading view with one chosen sentence, the same sentence shown as the passage to be marked, a field for a remark, and the choice to save or cancel" width="860"></p>

### 4. Find it again

`Search` looks through titles and texts. Press a found sentence, and the page opens at that place.

<p align="center"><img src="docs/readme/step-4.png" alt="Search results: the number of pages found, and each page with its matching sentences, the found words marked" width="860"></p>

## Install

Needs [Docker](https://docs.docker.com/get-started/get-docker/).

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

The first start builds the app, which can take a few minutes. Then open `http://localhost:4000`.

## What it doesn't do

There are no apps for phones and no browser extension. It doesn’t keep pictures, read aloud, share pages or use AI.

It can’t fetch pages that need a log-in. Pages that need JavaScript give little or no text.

## Guide

Settings, your data, development and more are in the [guide](GUIDE.md).

---

An open-source take on Acme Reader, not affiliated with Acme Inc.

Built by [EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder)

Published as-is by an automated build and not maintained.

Licence: [MIT](LICENSE)
