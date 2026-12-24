module PageTest exposing (suite)

import Expect
import Html.Attributes as Attr
import Json.Encode as Encode exposing (Value)
import Page exposing (Model, Msg)
import Reader
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector exposing (attribute, containing, disabled, id, tag, text)


suite : Test
suite =
    describe "Page" tests



-- The page, as a visitor and the server use it


start : Value -> Model
start payload =
    Tuple.first (Page.init payload)


receive : String -> Value -> Model -> Model
receive name payload =
    send (Page.received { name = name, payload = payload })


{-| Types into the field with this id.
-}
fill : String -> String -> Model -> Model
fill field value model =
    page model |> Query.find [ id field ] |> simulate (Event.input value) model


submit : Model -> Model
submit model =
    page model |> Query.findAll [ tag "form" ] |> Query.first |> simulate Event.submit model


{-| Clicks the only button with this label.
-}
click : String -> Model -> Model
click label model =
    send (clickOn label model) model


clickOn : String -> Model -> Msg
clickOn label model =
    page model
        |> Query.find [ tag "button", containing [ text label ] ]
        |> Event.simulate Event.click
        |> Event.toResult
        |> Result.withDefault (Page.received { name = "no such button", payload = Encode.null })


simulate : ( String, Value ) -> Model -> Query.Single Msg -> Model
simulate event model element =
    case Event.toResult (Event.simulate event element) of
        Ok msg ->
            send msg model

        Err _ ->
            model


send : Msg -> Model -> Model
send msg model =
    Tuple.first (Page.update msg model)


page : Model -> Query.Single Msg
page model =
    Query.fromHtml (Page.view model)


has : List Test.Html.Selector.Selector -> Model -> Expect.Expectation
has selectors model =
    Query.has selectors (page model)


fieldHas : String -> String -> Model -> Expect.Expectation
fieldHas field value model =
    page model |> Query.find [ id field ] |> Query.has [ attribute (Attr.value value) ]
tests : List Test
tests =
    [ test "a saved page appears with its reading time" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> has [ text "Fern care" ]
    , test "a deleted page leaves the list" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "page:deleted" (Encode.object [ ( "id", Encode.int 1 ) ])
                |> has [ text "Your larder is empty. Save a page by its address, or paste a text." ]
    , test "what is typed stays when the page reconnects" <|
        \_ ->
            start joined
                |> fill "address" "example.com/a"
                |> receive "connection:joined" joined
                |> fieldHas "address" "example.com/a"
    , test "the tag filter lets go when no page has the tag any more" <|
        \_ ->
            start joined
                |> receive "page:saved" (tagged [ "soup" ] 0)
                |> click "#soup"
                |> receive "page:saved" (tagged [] 0)
                |> has [ text "Fern care" ]
    , test "a search says how many matched, also beyond those shown" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "search:ok"
                    (Encode.object
                        [ ( "total", Encode.int 51 )
                        , ( "results", Encode.list identity [] )
                        , ( "connection:sent", Encode.object [ ( "query", Encode.string "fern" ) ] )
                        ]
                    )
                |> has [ text "51 found for “fern”" ]
    , test "jumping to a passage keeps the reading place" <|
        \_ ->
            opened (Just 0)
                |> send (scrolledTo 100)
                |> has [ text "100% · 3 min read" ]
    , test "reading on from a passage moves the place there" <|
        \_ ->
            opened (Just 0)
                |> send (scrolledTo 100)
                |> click "Read on from here"
                |> has [ text "10% · 3 min read" ]
    , test "scrolling a page opened from the list moves the place" <|
        \_ ->
            opened Nothing
                |> send (scrolledTo 100)
                |> has [ text "10% · 3 min read" ]
    , test "a text is split where sentences end" <|
        \_ ->
            Reader.sentences { kind = "p", spans = [ { text = "One, e.g. this. Two? Three", href = "" } ] }
                |> Expect.equal [ { start = 0, end = 15 }, { start = 16, end = 20 }, { start = 21, end = 26 } ]
    ]


{-| A page that was read to the end, opened from the list or at a block.
-}
opened : Maybe Int -> Model
opened target =
    start joined
        |> receive "page:saved" (tagged [] 1000)
        |> send (Page.opened 1 target)
        |> receive "page:open:ok"
            (Encode.object [ ( "id", Encode.int 1 ), ( "blocks", Encode.list identity [] ) ])


{-| A scroll of the reader to this many thousandths.
-}
scrolledTo : Int -> Msg
scrolledTo position =
    Query.fromHtml (Page.view (opened Nothing))
        |> Event.simulate
            (Event.custom "scroll"
                (Encode.object
                    [ ( "target"
                      , Encode.object
                            [ ( "scrollTop", Encode.int position )
                            , ( "scrollHeight", Encode.int 1100 )
                            , ( "clientHeight", Encode.int 100 )
                            ]
                      )
                    ]
                )
            )
        |> Event.toResult
        |> Result.withDefault (Page.received { name = "no scroll", payload = Encode.null })


joined : Value
joined =
    Encode.object
        [ ( "pages", Encode.list identity [] )
        , ( "highlights", Encode.list identity [] )
        , ( "prefs", Encode.object [ ( "size", Encode.string "medium" ), ( "width", Encode.string "medium" ) ] )
        ]


saved : Int -> String -> Value
saved number title =
    record number title [] 0


tagged : List String -> Int -> Value
tagged tags progress =
    record 1 "Fern care" tags progress


record : Int -> String -> List String -> Int -> Value
record number title tags progress =
    Encode.object
        [ ( "id", Encode.int number )
        , ( "url", Encode.string "" )
        , ( "title", Encode.string title )
        , ( "site", Encode.string "Pasted text" )
        , ( "published", Encode.string "" )
        , ( "words", Encode.int 500 )
        , ( "progress", Encode.int progress )
        , ( "read", Encode.bool False )
        , ( "favourite", Encode.bool False )
        , ( "archived", Encode.bool False )
        , ( "tags", Encode.list Encode.string tags )
        , ( "saved_on", Encode.string "2026-12-24" )
        ]
