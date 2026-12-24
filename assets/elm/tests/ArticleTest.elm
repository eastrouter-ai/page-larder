module ArticleTest exposing (tests)

import Article
import Expect
import Html
import Html.Attributes as Attr
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector exposing (attribute, tag, text)


page : Query.Single msg
page =
    """[{"kind":"h","spans":[{"text":"Plums","href":""}]},
        {"kind":"ol","spans":[{"text":"Wash","href":""}]},
        {"kind":"ol","spans":[{"text":"Cook","href":""}]},
        {"kind":"li","spans":[{"text":"Sugar","href":""}]},
        {"kind":"p","spans":[{"text":"Read ","href":""},{"text":"more","href":"https://example.org/"}]}]"""
        |> Decode.decodeString Article.decoder
        |> Result.withDefault []
        |> Article.view
        |> Html.div []
        |> Query.fromHtml


tests : Test
tests =
    describe "Article"
        [ test "a heading is one" <| \_ -> page |> Query.find [ tag "h2" ] |> Query.has [ text "Plums" ]
        , test "items that follow each other are one list" <|
            \_ -> page |> Query.find [ tag "ol" ] |> Query.children [ tag "li" ] |> Query.count (Expect.equal 2)
        , test "another kind of item starts another list" <|
            \_ -> page |> Query.find [ tag "ul" ] |> Query.children [] |> Query.count (Expect.equal 1)
        , test "a link leads to its page and tells it nothing" <|
            \_ ->
                page
                    |> Query.find [ tag "a" ]
                    |> Query.has [ text "more", attribute (Attr.href "https://example.org/"), attribute (Attr.rel "noopener noreferrer") ]
        , test "a very long text is shown" <|
            \_ ->
                List.range 1 30000
                    |> List.map (\n -> { kind = if modBy 2 n == 0 then "li" else "p", spans = [ { text = "x", href = "" } ] })
                    |> Article.view
                    |> List.length
                    |> Expect.equal 30000
        ]
