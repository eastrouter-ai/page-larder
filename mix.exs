defmodule App.MixProject do
  use Mix.Project

  def project do
    [
      app: :app,
      version: "0.1.0",
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  def application do
    [mod: {App.Application, []}, extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:phoenix, "== 1.8.19"},
      {:phoenix_html, "== 4.4.0"},
      {:bandit, "== 1.16.0"},
      {:ecto_sql, "== 3.15.0"},
      {:ecto_sqlite3, "== 0.27.0"},
      {:pbkdf2_elixir, "== 3.0.0"},
      {:mint, "== 1.12.1"},
      {:floki, "== 0.38.5"},
      {:jason, "== 1.4.5"},
      {:esbuild, "== 0.10.1", runtime: false}
    ]
  end

  defp aliases do
    [
      # Builds the page into priv/static/built.
      assets: [
        "cmd --cd assets/elm elm make src/Main.elm --optimize --output=../../priv/static/built/elm.js",
        "esbuild app"
      ],
      # Every run starts with an empty database.
      test: ["ecto.drop --quiet", "test"]
    ]
  end
end
