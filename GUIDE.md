# page-larder

**A read-it-later library for your own server. It opens on the sentence you stopped at.**

![Demo](docs/demo.png)

Save articles to read later on your own server: just the text, without the clutter, searchable and with your highlights.

An open-source take on Acme Reader, not affiliated with Acme Inc.

Built by [EastRouter](https://eastrouter.com/?utm_source=github&utm_campaign=oss-page-larder)

Published as-is by an automated build and not maintained.

## Install

Needs [Docker](https://docs.docker.com/get-started/get-docker/).

```sh
git clone https://github.com/eastrouter-ai/page-larder && cd page-larder && docker compose up
```

The first start builds the app, which can take a few minutes. Then open <http://localhost:4000>. Ctrl+C stops it, and `docker compose up` in the same folder starts it again. After a `git pull`, run `docker compose up --build`.

## What it does

- **Keeps your place.** The library shows the sentence where you stopped, in large letters. Press it, and you are back in the middle of the text. At the end of a text, the sentence that waits in another one is there to go on with. Looking around or jumping elsewhere keeps your place, until you read on from there or choose *Read on from here*.
- **Keeps the text.** Press *Save a page*, paste an address and press *Save*. The server keeps the title, site, date and the readable text, without menus and advertising. A page you have already comes back out of the archive, with its place, tags and highlights.
- **Takes a pasted text.** If a page can’t be fetched, choose *or paste a text*. Empty lines divide paragraphs. Lines starting with `# `, `- ` or `> ` become headings, list items and quotes.
- **Finds a word.** *Search* looks through titles and texts, also in the archive. Every word you type must be there. Each page shows up to five of the sentences with your words, those with all of them first, and each leads to its place. A search can have 500 characters and lists the newest 50 matching pages.
- **Marks passages.** Press *Mark passages* and then a sentence, and a second one in the same paragraph to take all between. Add a remark (up to 5,000 characters) and save the highlight. *Highlights* lists them all, each with how far in the text it is and the way back there.
- **Stays tidy.** Tags (up to 20 a page, 40 characters each), favourites, read, an archive, and deleting.
- **Reads the way you like.** Three text sizes, three widths, light and dark, on a computer and in the browser of a phone.
- **Lets you leave.** *Download everything as Markdown* gives you all pages and highlights as one file.

## What it doesn’t do

There are no apps for phones and no browser extension. It doesn’t keep pictures, read aloud, share pages or use AI, and it can’t fetch pages that need a log-in.

## Settings

Settings are read from environment variables, or from a file named `.env` next to `compose.yml`:

- `PORT`: where the app listens on your computer. `4000` if not set.
- `PHX_HOST`: the name in the address you open it with, if that is not `localhost`. Needed when a web server on the same computer passes visitors on to the app.
- `PHX_SCHEME`: `https` if visitors open it with https. The browser then sends the log-in cookie over https only.
- `ALLOW_SIGNUPS`: `true` lets everyone who can open the app create an account. Otherwise only the first account can be created.

The app fetches web pages from the server it runs on. It refuses addresses of that computer and of private networks, and gives up after 8 seconds. Pages that need JavaScript or a log-in give little or no text.

## Accounts

At first the app may let you try it without an account. The first account that is created is yours: what was tried out before is deleted then, and nobody else can create one.

Logging out ends your sessions in every browser. After ten wrong passwords for an address within 15 minutes, a browser that has not logged in with it before is refused for the rest of them, and for as long as somebody goes on guessing. A browser that has logged in with it before still can. While somebody floods the app with log-ins, a new browser may also be told that the app is busy.

If you forgot your password, get a new one. This also logs you out everywhere:

```sh
docker compose exec app bin/app eval 'App.Release.reset_password("you@example.com")'
```

The same command shuts out somebody else: run it with their address, and keep the new password to yourself.

## Opening it to others

The app can only be reached from your own computer, unless you put a web server in front of it.

1. **Create your account first.** Until there is one, everyone who can open the app can make the first account and lock you out.
2. Point a web server with https at `http://localhost:4000`. With [Caddy](https://caddyserver.com): `caddy reverse-proxy --from app.example.com --to localhost:4000`.
3. Set `PHX_HOST=app.example.com` and `PHX_SCHEME=https`, and run `docker compose up` again.
4. To let others create accounts, set `ALLOW_SIGNUPS=true`. Everyone sees only what is their own. Remove it once they have one: until then every stranger who finds the address can make an account too, and fill your disk.

## Your data

Everything is in the Docker volume mounted at `/data`: the SQLite database `app.db`, and `secret`, which the app makes at its first start and signs with.

Back it up into the file `backup.tar`:

```sh
docker compose stop
docker compose run --rm -T app tar -cC /data . > backup.tar
docker compose start
```

Put a backup back:

```sh
docker compose down --volumes
docker compose run --rm -T app tar -xC /data < backup.tar
docker compose up
```

Delete the app and all of its data:

```sh
docker compose down --volumes
```

## Development

The page is written in Elm (`assets/elm`), the server in Elixir with Phoenix (`lib`). They talk over one channel.

After a change, `docker compose up --build` shows the result.

`./check` checks the formatting, compiles and runs the tests. It needs Elixir 1.20, Elm and elm-test:

```sh
mix local.hex
mix local.rebar
npm install -g elm@0.19.3-0 elm-test@0.19.3-0
```

## Fonts

The program includes [Brygada 1918](https://github.com/kosmynkab/Brygada-1918) and [Host Grotesk](https://github.com/Element-Type/HostGrotesk), both under the SIL Open Font License 1.1. The licences are in `priv/static/design/fonts/`.

## Licence

MIT
