# The Elm compiler, for the kind of processor this is built on.
FROM scratch AS elm-amd64
ADD --checksum=sha256:d11702b31577ed8b720b9d81c52c8a19a52b72b1fcfadef0fcad92f21798c58a https://github.com/elm/compiler/releases/download/0.19.3/elm-0.19.3-linux-x64.gz /elm.gz

FROM scratch AS elm-arm64
ADD --checksum=sha256:4d22c4d10f89e482d3554b7af4f6527f8a05e4d82648a07b23f1f211495b5d24 https://github.com/elm/compiler/releases/download/0.19.3/elm-0.19.3-linux-arm.gz /elm.gz

FROM elm-${TARGETARCH} AS elm

FROM hexpm/elixir:1.20.2-erlang-29.0.5-debian-trixie-20260713-slim@sha256:082d330c6c7cae0d79f14b12d51e6b9cc972c622cb54175cbf6db2ccc25939be AS build
ENV MIX_ENV=prod LANG=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
RUN mix local.hex --force && mix local.rebar --force
COPY --from=elm /elm.gz /tmp/
RUN gunzip -c /tmp/elm.gz > /usr/local/bin/elm && chmod 755 /usr/local/bin/elm
WORKDIR /app

COPY mix.exs ./
COPY config/config.exs config/prod.exs config/
RUN mix deps.get --only prod && mix deps.compile && mix esbuild.install --if-missing

COPY lib lib
RUN mix compile

COPY priv priv
COPY assets assets
RUN mix assets

COPY config/runtime.exs config/
RUN mix release

FROM debian:trixie-20260713-slim@sha256:020c0d20b9880058cbe785a9db107156c3c75c2ac944a6aa7ab59f2add76a7bd
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libncurses6 libsctp1 libssl3t64 libstdc++6 \
  && rm -rf /var/lib/apt/lists/* \
  && useradd --system --home-dir /app app && install -d -o app /data
ENV LANG=C.UTF-8 RELEASE_DISTRIBUTION=none
WORKDIR /app
COPY --from=build /app/_build/prod/rel/app ./
USER app
CMD ["bin/app", "start"]
