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

  def page("https://sample.example/clocks") do
    sample("Why a pendulum clock runs slow in summer", "The Workbench", "2026-02-09", """
    <p>My grandfather set the hall clock every Sunday, and every summer he complained that it could not be trusted. He was right, and the reason is hanging in plain sight behind the little glass door.</p>
    <p>A pendulum keeps time because each swing takes as long as the one before it. That length of time depends on very little. The weight at the bottom hardly matters, and neither does the width of the swing. What matters is how long the rod is.</p>
    <h2>A longer rod on a warm day</h2>
    <p>Metal grows when it is warmed. The change is far too small to see, a fraction of the thickness of a hair on a rod as long as your arm. But the clock does not need to see it. It counts every swing, all day and all night, and a swing that is a shade too slow is counted tens of thousands of times.</p>
    <p>By the end of a week in July the minute hand has fallen behind, and somebody reaches up to move it.</p>
    <p>Makers found several ways around this. Some used a rod of wood, which moves much less with the weather. Others hung two metals side by side, so that one lengthened downwards while the other lengthened upwards.</p>
    <ul><li>A wooden rod is cheap and steady, but it takes up damp.</li>
    <li>A gridiron of brass and steel is handsome and fussy to build.</li>
    <li>A jar of mercury as the weight corrects itself as it warms.</li></ul>
    <blockquote>A good clock is one that knows what the weather is doing.</blockquote>
    <p>None of this was needed in a cottage, where being a few minutes out troubled nobody. It was needed at sea and in observatories, where a few seconds were the difference between a chart and a guess.</p>
    <p>If your own clock drifts with the seasons, there is a small nut under the weight. Turn it so that the weight rises a little, wait a full week, and look again. Do not hurry. The clock certainly will not.</p>
    """)
  end

  def page("https://sample.example/hedges") do
    sample("What an old hedge can tell you", "Field Margins", "2025-11-21", """
    <p>Walk beside a hedge for thirty paces and count the kinds of woody plant you pass. It is a slow game, and it is better played in June than in January.</p>
    <p>A new hedge is usually planted with one thing, most often hawthorn, because it is cheap and it grows thick. Others arrive later. Birds drop seeds from the top of it, and the wind leaves more at the bottom.</p>
    <h2>Reading the gaps</h2>
    <p>A hedge with many kinds in it has probably been standing a long while. This is a rough guide and no more, since some were planted mixed from the first day. Look for the bank and the ditch as well.</p>
    <p>Thick stumps that sprout from the side show that somebody once laid it, cutting each stem part of the way through and bending it over. The stems stayed alive and made a fence that no sheep could argue with.</p>
    <ol><li>Choose a stretch that is not beside a gate or a house.</li>
    <li>Count the kinds on one side only.</li>
    <li>Do it again further along, and take the average.</li></ol>
    <p>Then ask somebody who has farmed the field. They will know things that no count can show, and they will enjoy being asked.</p>
    """)
  end

  def page(_address), do: nil

  defp sample(title, site, date, text) do
    """
    <html><head><title>#{title}</title>
    <meta property="og:site_name" content="#{site}">
    <meta property="article:published_time" content="#{date}"></head>
    <body><article>#{text}</article></body></html>
    """
  end
end
