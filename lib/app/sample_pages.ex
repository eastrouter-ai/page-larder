defmodule App.SamplePages do
  @moduledoc """
  Web pages that come from here and not from the internet, so that the app can be shown without it. Their addresses end
  with `.example`, which no real site has.
  """

  def page("https://sample.example/tide-pools") do
    """
    <html><head><title>The quiet life of tide pools</title>
    <meta property="og:site_name" content="Shoreline Notes">
    <meta property="article:published_time" content="2026-03-14"></head>
    <body><nav><a href="/">Home</a> <a href="/shop">Shop</a></nav>
    <article>
    <h1>The quiet life of tide pools</h1>
    <p>A tide pool is a small world that is rebuilt twice a day. When the sea pulls back, it leaves a bowl of water in the rock, and everything inside has to wait for the water to return.</p>
    <p>The waiting is harder than it looks. In summer the sun warms the pool quickly, and after rain the water can turn almost fresh. Animals that live there put up with changes that would kill their cousins a few metres further out.</p>
    <h2>Who lives there</h2>
    <ul><li>An anemone folds itself into a soft knot to keep its water.</li>
    <li>Limpets return to the same spot on the rock and clamp down.</li>
    <li>Small fish hide under weed until the tide comes back.</li></ul>
    <blockquote>Look for a long minute before you touch anything.</blockquote>
    <p>If you turn over a stone, put it back the way you found it. The underside is somebody's roof. Read the <a href="https://sample.example/tides">tide table</a> before you go, and leave well before the water does its own turning.</p>
    </article>
    <aside><p>Advertisement: buy our boots.</p></aside></body></html>
    """
  end

  def page(_address), do: nil
end
