defmodule App.FetchTest do
  use ExUnit.Case, async: true

  import Plug.Conn

  @anyone [allow: &__MODULE__.anyone/1, ports: :any]
  def anyone(_ip), do: true

  # A site on this computer. The test gets `{:asked, path}` for each request.
  defp site(answer) do
    test = self()

    plug = fn conn, _ ->
      send(test, {:asked, conn.request_path})
      answer.(conn)
    end

    options = [
      plug: plug,
      ip: :loopback,
      port: 0,
      startup_log: false,
      # Else it packs what the test wants to send as it is.
      http_options: [compress: false],
      thousand_island_options: [shutdown_timeout: 10]
    ]

    {:ok, {_, port}} = ThousandIsland.listener_info(start_supervised!({Bandit, options}))
    "http://127.0.0.1:#{port}"
  end

  defp html(conn, status \\ 200, body),
    do: conn |> put_resp_content_type("text/html") |> send_resp(status, body)

  defp to(conn, location), do: conn |> put_resp_header("location", location) |> send_resp(302, "")

  test "only addresses of the public internet are public" do
    for private <-
          ~w(0.0.0.0 10.1.1.1 100.64.0.1 127.0.0.1 169.254.169.254 172.16.0.1 172.31.255.255 192.0.0.1
          192.168.0.1 198.18.0.1 224.0.0.1 255.255.255.255 :: ::1 ::ffff:127.0.0.1 ::ffff:8.8.8.8 64:ff9b::7f00:1
          fd00::1 fe80::1 ff02::1 2001::1 2001:db8::1 2002:7f00:1::) do
      {:ok, ip} = :inet.parse_address(String.to_charlist(private))
      refute App.Fetch.public?(ip), private
    end

    for public <- ~w(93.184.216.34 172.32.0.1 2606:4700::1111 2a00:1450::1) do
      {:ok, ip} = :inet.parse_address(String.to_charlist(public))
      assert App.Fetch.public?(ip), public
    end
  end

  test "this computer is refused in every spelling, and is never asked" do
    "http://127.0.0.1:" <> port = site(&html(&1, "secret"))

    for host <-
          ~w(127.0.0.1 127.1 0x7f.1 2130706433 0177.0.0.1 localhost localhost. LOCALHOST [::1] [::ffff:127.0.0.1] 0 a@127.0.0.1) do
      assert {:error, message} = App.Fetch.get("http://#{host}:#{port}/", ports: :any)
      assert message =~ ~r/private networks|No site/, "#{host}: #{message}"
    end

    refute_received {:asked, _}
  end

  test "a name with one private address is refused" do
    url = site(&html(&1, "secret"))
    lookup = fn "mixed.example" -> [{93, 184, 216, 34}, {127, 0, 0, 1}] end
    port = URI.parse(url).port

    assert {:error, message} =
             App.Fetch.get("http://mixed.example:#{port}/", lookup: lookup, ports: :any)

    assert message =~ "private networks"
    refute_received {:asked, _}
  end

  test "a redirect is checked like the first address, and is followed five times at most" do
    url =
      site(fn conn ->
        case conn.request_path do
          "/away" ->
            to(conn, "http://0x7f.1/")

          "/mail" ->
            to(conn, "mailto:a@example.org")

          "/file" ->
            to(conn, "file:///etc/passwd")

          "/old" ->
            to(conn, "new?a=b c")

          "/new" ->
            html(conn, "here " <> conn.query_string)

          "/" <> n ->
            if n == "0", do: html(conn, "end"), else: to(conn, "/#{String.to_integer(n) - 1}")
        end
      end)

    port = URI.parse(url).port

    only_site = fn
      "site.example" -> [{127, 0, 0, 1}]
      "0x7f.1" -> [{127, 0, 0, 2}]
    end

    options = [ports: :any, lookup: only_site, allow: &(&1 == {127, 0, 0, 1})]
    assert {:error, message} = App.Fetch.get("http://site.example:#{port}/away", options)
    assert message =~ "private networks"

    for path <- ["/file", "/mail"] do
      assert {:error,
              "That is not the address of a web page. It should look like https://example.org/an-article."} =
               App.Fetch.get(url <> path, @anyone)
    end

    assert {:ok, %{body: "here a=b%20c", url: found}} = App.Fetch.get(url <> "/old", @anyone)
    assert found == url <> "/new?a=b%20c"
    assert {:ok, %{body: "end"}} = App.Fetch.get(url <> "/5", @anyone)

    assert {:error,
            "The site keeps sending us on to other addresses. Open the page in your browser, copy its text and paste it here."} =
             App.Fetch.get(url <> "/6", @anyone)
  end

  test "an address without a scheme gets https, and what is no web address is refused" do
    assert App.Fetch.normalize(" example.org/a b#part ") == {:ok, "https://example.org/a%20b"}
    assert App.Fetch.normalize("http://me:pw@example.org") == {:ok, "http://example.org"}

    assert App.Fetch.normalize("https://example.org/%C3%A4?q=ä") ==
             {:ok, "https://example.org/%C3%A4?q=%C3%A4"}

    for wrong <- [
          "",
          "  ",
          "file:///etc/passwd",
          "ftp://example.org",
          "javascript:alert(1)",
          "http://",
          "https:///a",
          <<255>>,
          "https://example.org/" <> String.duplicate("a", 2000)
        ] do
      assert App.Fetch.normalize(wrong) ==
               {:error,
                "That is not the address of a web page. It should look like https://example.org/an-article."},
             wrong
    end
  end

  test "an answer that is too large is refused, also when it is only large unpacked" do
    zeros = String.duplicate("0", 7_000_000)

    url =
      site(fn
        %{request_path: "/zip"} = conn ->
          conn |> put_resp_header("content-encoding", "gzip") |> html(:zlib.gzip(zeros))

        %{request_path: "/small"} = conn ->
          conn |> put_resp_header("content-encoding", "GZIP") |> html(:zlib.gzip("small"))

        %{request_path: "/cut"} = conn ->
          packed =
            :zlib.gzip(
              String.duplicate("text ", 1000) <> Base.encode64(:crypto.strong_rand_bytes(500))
            )

          conn |> put_resp_header("content-encoding", "gzip") |> html(binary_part(packed, 0, 300))

        %{request_path: "/broken"} = conn ->
          conn |> put_resp_header("content-encoding", "gzip") |> html("not gzip")

        conn ->
          html(conn, zeros)
      end)

    for path <- ["/", "/zip"],
        do:
          assert(
            {:error, "The page is too large to keep. Copy the part you want and paste it here."} =
              App.Fetch.get(url <> path, @anyone)
          )

    assert {:ok, %{body: "small"}} = App.Fetch.get(url <> "/small", @anyone)

    for path <- ["/broken", "/cut"],
        do:
          assert(
            {:error,
             "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
              App.Fetch.get(url <> path, @anyone)
          )
  end

  test "headers without an end are given up" do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listener)

    start_supervised!(
      {Task,
       fn ->
         {:ok, socket} = :gen_tcp.accept(listener)
         :gen_tcp.send(socket, "HTTP/1.1 200 OK\r\n")
         line = String.duplicate("x-a: #{String.duplicate("b", 1000)}\r\n", 100)
         Enum.find(Stream.repeatedly(fn -> :gen_tcp.send(socket, line) end), &(&1 != :ok))
       end}
    )

    assert {:error, _} = App.Fetch.get("http://127.0.0.1:#{port}/", @anyone)
  end

  test "a site that answers drop by drop is given up in time" do
    url =
      site(fn conn ->
        conn = conn |> put_resp_content_type("text/html") |> send_chunked(200)

        Enum.reduce_while(1..200, conn, fn _, conn ->
          Process.sleep(50)

          case chunk(conn, "."),
            do: (
              {:ok, conn} -> {:cont, conn}
              _ -> {:halt, conn}
            )
        end)
      end)

    started = System.monotonic_time(:millisecond)

    assert {:error,
            "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
             App.Fetch.get(url, [time: 300] ++ @anyone)

    assert System.monotonic_time(:millisecond) - started < 4_000
  end

  test "an error status and other kinds of files are refused, unless they are asked for" do
    url =
      site(fn
        %{request_path: "/busy"} = conn -> html(conn, 503, "busy")
        conn -> conn |> put_resp_content_type("image/png") |> send_resp(200, "png")
      end)

    assert {:error,
            "The site answered with an error (503). If you can open the page in your browser, copy its text and paste it here."} =
             App.Fetch.get(url <> "/busy", @anyone)

    assert {:error,
            "That address is not a page of text. Copy the text you want and paste it here."} =
             App.Fetch.get(url, @anyone)

    any = [statuses: :any, types: :any] ++ @anyone
    assert {:ok, %{status: 503, body: "busy"}} = App.Fetch.get(url <> "/busy", any)
    assert {:ok, %{status: 200, type: "image/png" <> _}} = App.Fetch.get(url, any)
  end

  test "only the usual ports of the web, unless others are asked for" do
    for url <- ["http://93.184.216.34:22/", "https://example.org:8443"] do
      assert {:error,
              "Addresses in private networks and unusual ports can’t be fetched. Copy the text and paste it here instead."} =
               App.Fetch.get(url)
    end

    for port <- [0, 99_999] do
      assert {:error, "That is not the address" <> _} =
               App.Fetch.get("http://127.0.0.1:#{port}/", @anyone)
    end
  end

  test "the time is for everything together, also when the data never stops" do
    url =
      site(fn
        %{request_path: "/flood"} = conn ->
          conn = conn |> put_resp_content_type("text/html") |> send_chunked(200)

          Enum.reduce_while(Stream.cycle([0]), conn, fn _, conn ->
            case chunk(conn, "."),
              do: (
                {:ok, conn} -> {:cont, conn}
                _ -> {:halt, conn}
              )
          end)

        conn ->
          Process.sleep(2_000)
          to(conn, "/")
      end)

    for path <- ["/", "/flood"] do
      started = System.monotonic_time(:millisecond)

      assert {:error,
              "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
               App.Fetch.get(url <> path, [time: 250] ++ @anyone)

      assert System.monotonic_time(:millisecond) - started < 4_000
    end
  end

  test "work that crashes, takes too long or fills the memory ends as an error, and leaves nothing behind" do
    assert App.Fetch.limited(1_000, fn -> {:ok, 1} end) == {:ok, 1}

    assert {:error,
            "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
             App.Fetch.limited(1_000, fn -> exit(:oops) end)

    assert {:error,
            "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
             App.Fetch.limited(50, fn -> Process.sleep(:infinity) end)

    assert {:error, "The page is too large to keep. Copy the part you want and paste it here."} =
             App.Fetch.limited(5_000, fn -> Enum.to_list(1..100_000_000) end)

    refute_receive _, 50
  end

  test "a site that is not there is an error" do
    assert {:error,
            "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."} =
             App.Fetch.get("http://127.0.0.1:1/", @anyone)

    assert {:error, "No site was found under that name. Check the address for a typing mistake."} =
             App.Fetch.get("http://gone.example/", lookup: fn _ -> [] end)
  end
end
