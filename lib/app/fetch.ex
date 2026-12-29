defmodule App.Fetch do
  @moduledoc """
  Gets a page whose address a visitor has typed. Such an address must not lead into the network that this app runs in:
  addresses of this computer and of private networks are refused, also after a redirect, and the connection goes to the
  very address that was checked.
  """

  @agent "page-larder"
  @max_bytes 3_000_000
  # Less than the 10 seconds the page waits for an answer.
  @time 8_000
  @memory 400_000_000
  @redirects 5
  @text ["text/html", "application/xhtml", "text/plain"]

  @doc "The address with its scheme, and without a password or what comes after `#`."
  def normalize(address) do
    address = if String.valid?(address), do: String.trim(address), else: ""
    address = if address =~ ~r/^[a-z][a-z0-9+.-]*:\/\//i, do: address, else: "https://" <> address

    case URI.new(encode(address)) do
      {:ok, %URI{scheme: scheme, host: host} = uri} when scheme in ["http", "https"] ->
        url = URI.to_string(%{uri | fragment: nil, userinfo: nil})
        good? = host not in [nil, ""] and uri.port in 1..65_535 and byte_size(url) <= 2000
        if good?, do: {:ok, url}, else: invalid()

      _ ->
        invalid()
    end
  end

  # What is encoded already stays as it is.
  defp encode(address), do: URI.encode(address, &(&1 == ?% or URI.char_unescaped?(&1)))

  defp invalid, do: {:error, wrong_address()}

  def wrong_address,
    do:
      "That is not the address of a web page. It should look like https://example.org/an-article."

  @doc """
  `{:ok, %{url: where it was found, status: status, type: content type, body: bytes}}` or `{:error, message}`, after
  8 seconds at the latest. Options:

    * `:statuses` - `:any` also returns pages with an error status
    * `:types` - `:any` also returns what is not a page of text
    * `:ports` - `:any` also allows others than 80 and 443
    * `:allow` - a function that says whether an IP address may be reached, instead of `public?/1`
    * `:lookup` and `:time` - for tests: the IP addresses of a name, and the longest time in milliseconds
  """
  def get(address, options \\ []), do: get(address, options, &{:ok, &1})

  @doc "The same, and what `then` makes of the page in the time that is left."
  def get(address, options, then) do
    with {:ok, url} <- normalize(address) do
      time = Keyword.get(options, :time, @time)
      deadline = System.monotonic_time(:millisecond) + time

      limited(time, fn ->
        with {:ok, page} <- follow(url, options, deadline, @redirects), do: then.(page)
      end)
    end
  end

  @doc """
  Runs `work` in a process of its own, which ends when `time` is over or when it needs too much memory. So a page that is
  made to keep the server busy can't, and the process that asks goes on in any case.
  """
  def limited(time, work) do
    size = div(@memory, :erlang.system_info(:wordsize))
    options = [:monitor, max_heap_size: %{size: size, kill: true, error_logger: false}]
    {pid, ref} = :erlang.spawn_opt(fn -> exit({:shutdown, {:done, work.()}}) end, options)

    receive do
      {:DOWN, ^ref, _, _, {:shutdown, {:done, result}}} -> result
      {:DOWN, ^ref, _, _, :killed} -> too_large()
      {:DOWN, ^ref, _, _, _} -> failed()
    after
      time ->
        Process.demonitor(ref, [:flush])
        Process.exit(pid, :kill)
        failed()
    end
  end

  defp follow(url, options, deadline, redirects) do
    if sample = App.SamplePages.page(url) do
      {:ok, %{url: url, status: 200, type: "text/html; charset=utf-8", body: sample}}
    else
      uri = URI.parse(url)

      with :ok <- check_port(uri.port, options),
           {:ok, ip} <- find(uri.host, options, deadline),
           {:ok, status, headers, body} <- request(uri, ip, deadline) do
        case headers["location"] do
          location when status in [301, 302, 303, 307, 308] and location != nil ->
            redirect(uri, location, options, deadline, redirects)

          _ ->
            answer(url, status, headers, body, options)
        end
      end
    end
  end

  # Behind others there is more often something that is not meant for everyone.
  defp check_port(port, options) do
    if port in [80, 443] or options[:ports] == :any,
      do: :ok,
      else:
        {:error,
         "Addresses in private networks and unusual ports can’t be fetched. Copy the text and paste it here instead."}
  end

  defp redirect(_uri, _location, _options, _deadline, 0),
    do:
      {:error,
       "The site keeps sending us on to other addresses. Open the page in your browser, copy its text and paste it here."}

  defp redirect(uri, location, options, deadline, redirects) do
    with {:ok, location} <- URI.new(encode(String.replace_invalid(location))),
         %URI{scheme: "http" <> _} = next <- URI.merge(uri, location),
         {:ok, next} <- normalize(URI.to_string(next)) do
      follow(next, options, deadline, redirects - 1)
    else
      _ -> invalid()
    end
  end

  defp answer(url, status, headers, body, options) do
    type = String.downcase(headers["content-type"] || "text/html")

    cond do
      options[:statuses] != :any and status not in 200..299 ->
        {:error,
         "The site answered with an error (#{status}). If you can open the page in your browser, copy its text and paste it here."}

      options[:types] != :any and not String.starts_with?(type, @text) ->
        {:error, "That address is not a page of text. Copy the text you want and paste it here."}

      true ->
        with {:ok, body} <- unpack(body, headers["content-encoding"]),
             do: {:ok, %{url: url, status: status, type: type, body: body}}
    end
  end

  # One private address among those of a name is enough to refuse it.
  defp find(host, options, deadline) do
    allow = Keyword.get(options, :allow, &public?/1)
    lookup = Keyword.get(options, :lookup, &lookup(&1, deadline))
    addresses = lookup.(host)

    cond do
      addresses == [] ->
        {:error, "No site was found under that name. Check the address for a typing mistake."}

      Enum.all?(addresses, allow) ->
        {:ok, hd(addresses)}

      true ->
        {:error,
         "Addresses in private networks and unusual ports can’t be fetched. Copy the text and paste it here instead."}
    end
  end

  # An address written as numbers, in whatever spelling, is not asked about: a slow name server must not decide.
  defp lookup(host, deadline) do
    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, ip} -> [ip]
      {:error, _} -> resolve(host, deadline)
    end
  end

  defp resolve(host, deadline) do
    Enum.flat_map([:inet, :inet6], fn family ->
      case :inet.getaddrs(String.to_charlist(host), family, left(deadline)) do
        {:ok, found} -> found
        {:error, _} -> []
      end
    end)
  end

  @doc "Whether an IP address is one of the public internet."
  def public?({a, b, c, _}) do
    not (a in [0, 10, 127] or a >= 224 or
           (a == 100 and b in 64..127) or
           (a == 169 and b == 254) or
           (a == 172 and b in 16..31) or
           (a == 192 and b == 168) or
           (a == 192 and b == 0 and c in [0, 2]) or
           (a == 192 and b == 88 and c == 99) or
           (a == 198 and b in 18..19) or
           (a == 198 and b == 51 and c == 100) or
           (a == 203 and b == 0 and c == 113))
  end

  # Only the ordinary ones, without the ranges that carry other addresses inside.
  def public?({a, b, _, _, _, _, _, _}) do
    a in 0x2000..0x3FFF and a != 0x2002 and not (a == 0x2001 and (b < 0x200 or b == 0xDB8))
  end

  defp left(deadline), do: max(deadline - System.monotonic_time(:millisecond), 0)

  defp request(uri, ip, deadline) do
    options = [
      hostname: uri.host,
      mode: :passive,
      protocols: [:http1],
      transport_opts: [timeout: left(deadline), inet6: tuple_size(ip) == 8]
    ]

    headers = [
      {"user-agent", @agent},
      {"accept", "text/html,application/xhtml+xml,text/plain;q=0.9,*/*;q=0.1"},
      {"accept-encoding", "gzip"}
    ]

    path = (uri.path || "/") <> if(uri.query, do: "?" <> uri.query, else: "")

    with {:ok, conn} <-
           Mint.HTTP.connect(String.to_existing_atom(uri.scheme), ip, uri.port, options),
         {:ok, conn, _ref} <- Mint.HTTP.request(conn, "GET", path, headers, nil) do
      receive_all(conn, deadline, %{status: nil, headers: %{}, body: []})
    else
      {:error, conn, _reason} -> close(conn, failed())
      {:error, _reason} -> failed()
    end
  end

  defp failed,
    do:
      {:error,
       "The page could not be fetched. If you can open it in your browser, copy its text and paste it here."}

  defp too_large,
    do: {:error, "The page is too large to keep. Copy the part you want and paste it here."}

  defp close(conn, result) do
    Mint.HTTP.close(conn)
    result
  end

  defp receive_all(conn, deadline, got) do
    case Mint.HTTP.recv(conn, 0, left(deadline)) do
      {:ok, conn, responses} ->
        got = Enum.reduce(responses, got, &collect/2)

        cond do
          left(deadline) == 0 ->
            close(conn, failed())

          received(conn) > @max_bytes ->
            close(conn, too_large())

          Enum.any?(responses, &match?({:done, _}, &1)) ->
            close(
              conn,
              {:ok, got.status, got.headers, got.body |> Enum.reverse() |> IO.iodata_to_binary()}
            )

          true ->
            receive_all(conn, deadline, got)
        end

      {:error, conn, _reason, _responses} ->
        close(conn, failed())
    end
  end

  # All that came in, also what is around the body. Mint itself limits the headers.
  defp received(conn) do
    socket = Mint.HTTP.get_socket(conn)
    module = if is_port(socket), do: :inet, else: :ssl

    case module.getstat(socket, [:recv_oct]) do
      {:ok, [recv_oct: bytes]} -> bytes
      # Closed by the other side: there is no more to come.
      {:error, _} -> 0
    end
  end

  defp collect({:status, _, status}, got), do: %{got | status: status}
  defp collect({:headers, _, headers}, got), do: %{got | headers: Map.new(headers)}
  defp collect({:data, _, data}, got), do: %{got | body: [data | got.body]}
  defp collect(_, got), do: got

  defp unpack(body, encoding) when is_binary(encoding) and encoding != "" do
    case String.downcase(encoding) do
      "identity" -> {:ok, body}
      gzip when gzip in ["gzip", "x-gzip"] -> gunzip(body)
      _ -> failed()
    end
  end

  defp unpack(body, _encoding), do: {:ok, body}

  defp gunzip(body) do
    zlib = :zlib.open()

    try do
      :zlib.inflateInit(zlib, 31)
      result = inflate(zlib, :zlib.safeInflate(zlib, body), [], 0)
      # Raises when the end is missing.
      if match?({:ok, _}, result), do: :zlib.inflateEnd(zlib)
      result
    rescue
      ErlangError -> failed()
    after
      :zlib.close(zlib)
    end
  end

  # In pieces, so that a small answer can't fill the memory.
  defp inflate(zlib, {how, output}, done, size) do
    size = size + IO.iodata_length(output)

    cond do
      size > 2 * @max_bytes -> too_large()
      how == :continue -> inflate(zlib, :zlib.safeInflate(zlib, []), [done, output], size)
      true -> {:ok, IO.iodata_to_binary([done, output])}
    end
  end
end
