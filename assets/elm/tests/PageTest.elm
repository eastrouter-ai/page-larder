module PageTest exposing (suite)

import Expect
import Html.Attributes as Attr
import Json.Encode as Encode exposing (Value)
import Page exposing (Model, Msg)
import Reader
import State exposing (Jump)
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector exposing (attribute, class, containing, exactText, id, tag, text)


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
    Query.fromHtml (Page.view False model)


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
                |> has [ text "Your first page goes here." ]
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
                |> click "soup"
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
                |> has [ text "51 pages with “fern”" ]
    , test "scrolling a page opened from the list moves the place" <|
        \_ ->
            opened Nothing
                |> receive "dom:reading" scrolled
                |> has [ text "50%" ]
    , test "jumping to a passage keeps the reading place" <|
        \_ ->
            opened (Just passage)
                |> receive "dom:reading" scrolled
                |> Expect.all
                    [ has [ text "0%" ]
                    , has [ text "You’re at a sentence you searched for. " ]
                    ]
    , test "reading on from a passage moves the place there" <|
        \_ ->
            opened (Just passage)
                |> receive "dom:reading" scrolled
                |> click "Read on from here"
                |> has [ text "50%" ]
    , test "a page that already is there is said to be" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "page:save:ok" (Encode.object [ ( "id", Encode.int 1 ), ( "again", Encode.bool True ) ])
                |> has [ text "You have this page already. " ]
    , test "an address that could not be fetched offers pasting when that helps" <|
        \_ ->
            start joined
                |> receive "page:save:error"
                    (Encode.object [ ( "message", Encode.string "The site did not answer." ), ( "paste", Encode.bool True ) ])
                |> has [ text "Save text" ]
    , test "a shelf is named without its number" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> page
                |> Query.find [ tag "button", containing [ text "Favourites" ] ]
                |> Expect.all
                    [ Query.has [ attribute (Attr.attribute "aria-description" "0 pages") ]
                    , Query.find [ tag "span" ] >> Query.has [ attribute (Attr.attribute "aria-hidden" "true") ]
                    ]
    , test "scrolling after a jump leaves the reader's place where it was" <|
        \_ ->
            opened (Just passage)
                |> receive "dom:reading" scrolled
                |> has [ text "Your place is still at the beginning." ]
    , test "a highlight and its remark show only on their own page" <|
        \_ ->
            Expect.all
                [ receive "highlight:saved" (highlight 1) >> has [ text "Seen." ]
                , receive "highlight:saved" (highlight 2) >> page >> Query.hasNot [ text "Seen." ]
                ]
                (opened Nothing)
    , test "narrow text is narrow in the styles too" <|
        \_ ->
            opened Nothing
                |> receive "prefs:saved" (Encode.object [ ( "size", Encode.string "medium" ), ( "width", Encode.string "narrow" ) ])
                |> page
                |> Query.has [ attribute (Attr.attribute "data-width" "s") ]
    , test "an archived favourite is still a favourite" <|
        \_ ->
            start joined
                |> receive "page:saved" (flagged True)
                |> click "Favourites"
                |> has [ text "Fern care" ]
    , test "when every page is archived, the shelf says so and leads there" <|
        \_ ->
            start joined
                |> receive "page:saved" (flagged True)
                |> Expect.all
                    [ has [ text "Every page is in the archive." ]
                    , click "Show the archive" >> has [ text "Fern care" ]
                    ]
    , test "a press in the reader does not put a page on a shelf it was never on" <|
        \_ ->
            start joined
                |> receive "page:saved" (tagged [] 0)
                |> click "Favourites"
                |> send (Page.opened 1 Nothing)
                |> receive "page:open:ok"
                    (Encode.object [ ( "id", Encode.int 1 ), ( "blocks", Encode.list paragraph [ 0, 1 ] ) ])
                |> click "Mark as read"
                |> send (Page.received { name = "dom:popped", payload = Encode.object [ ( "view", Encode.string "library" ) ] })
                |> has [ text "No favourites yet." ]
    , test "a page that is gone is said to be" <|
        \_ ->
            start joined
                |> send (Page.opened 9 Nothing)
                |> has [ text "This page is gone." ]
    , test "line breaks stay between the words that can travel" <|
        \_ ->
            start joined
                |> receive "page:saved" (tagged [] 0)
                |> send (Page.opened 1 (Just { block = 0, first = 0, last = 0, highlight = Nothing }))
                |> receive "page:open:ok" (Encode.object [ ( "id", Encode.int 1 ), ( "blocks", Encode.list identity [ code "one two\nthree four" ] ) ])
                |> page
                |> Query.findAll [ class "w" ]
                |> Expect.all
                    [ Query.count (Expect.equal 4)
                    , Query.index 1 >> Query.has [ exactText "two" ]
                    , Query.index 2 >> Query.has [ exactText "three" ]
                    ]
    , test "results that arrive after a page was opened change nothing" <|
        \_ ->
            opened Nothing
                |> receive "search:ok" (found "fern")
                |> send (Page.received { name = "dom:popped", payload = Encode.object [ ( "view", Encode.string "library" ) ] })
                |> page
                |> Query.hasNot [ text "51 pages with “fern”" ]
    , test "after a reload, back still names the highlights it leads to" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "dom:popped"
                    (Encode.object [ ( "view", Encode.string "reader" ), ( "p", Encode.int 1 ), ( "from", Encode.string "highlights" ) ])
                |> receive "page:open:ok" (Encode.object [ ( "id", Encode.int 1 ), ( "blocks", Encode.list paragraph [ 0 ] ) ])
                |> has [ text " to Highlights" ]
    , test "a tag chosen with every page of it archived leads to the archive" <|
        \_ ->
            start joined
                |> receive "page:saved" (tagged [ "soup" ] 0)
                |> click "soup"
                |> receive "page:saved" (archived [ "soup" ])
                |> click "Unread"
                |> click "All"
                |> Expect.all
                    [ has [ text "Every page with the tag “soup” is in the archive." ]
                    , click "Show the archive" >> has [ text "Fern care" ]
                    ]
    , test "tags typed while others are being saved stay" <|
        \_ ->
            opened Nothing
                |> fill "tags" "soup, more"
                |> receive "page:tags:ok"
                    (Encode.object [ ( "connection:sent", Encode.object [ ( "id", Encode.int 1 ), ( "tags", Encode.string "soup" ) ] ) ])
                |> fieldHas "tags" "soup, more"
    , test "what was wrong with an address goes when it is corrected" <|
        \_ ->
            start joined
                |> receive "page:save:error"
                    (Encode.object [ ( "message", Encode.string "The site did not answer." ), ( "paste", Encode.bool True ) ])
                |> fill "address" "example.com/b"
                |> page
                |> Query.hasNot [ text "The site did not answer." ]
    , test "a text is split where sentences end" <|
        \_ ->
            Reader.sentences { kind = "p", spans = [ { text = "One, e.g. this. Two? Three", href = "" } ] }
                |> Expect.equal [ { start = 0, end = 15 }, { start = 16, end = 20 }, { start = 21, end = 26 } ]
    ]


{-| A page of ten sentences, opened from the list or at a passage.
-}
opened : Maybe Jump -> Model
opened jump =
    start joined
        |> receive "page:saved" (tagged [] 0)
        |> send (Page.opened 1 jump)
        |> receive "page:open:ok"
            (Encode.object
                [ ( "id", Encode.int 1 )
                , ( "blocks"
                  , Encode.list identity
                        (List.map paragraph (List.range 0 9))
                  )
                ]
            )


paragraph : Int -> Value
paragraph number =
    Encode.object
        [ ( "kind", Encode.string "p" )
        , ( "spans"
          , Encode.list identity
                [ Encode.object
                    [ ( "text", Encode.string ("Sentence number " ++ String.fromInt number ++ ".") )
                    , ( "href", Encode.string "" )
                    ]
                ]
          )
        ]


code : String -> Value
code content =
    Encode.object
        [ ( "kind", Encode.string "code" )
        , ( "spans", Encode.list identity [ Encode.object [ ( "text", Encode.string content ), ( "href", Encode.string "" ) ] ] )
        ]


found : String -> Value
found query =
    Encode.object
        [ ( "total", Encode.int 51 )
        , ( "results", Encode.list identity [] )
        , ( "connection:sent", Encode.object [ ( "query", Encode.string query ) ] )
        ]


archived : List String -> Value
archived tags =
    Encode.object
        [ ( "id", Encode.int 1 )
        , ( "url", Encode.string "" )
        , ( "title", Encode.string "Fern care" )
        , ( "site", Encode.string "Pasted text" )
        , ( "published", Encode.string "" )
        , ( "words", Encode.int 500 )
        , ( "progress", Encode.int 0 )
        , ( "read", Encode.bool False )
        , ( "favourite", Encode.bool False )
        , ( "archived", Encode.bool True )
        , ( "tags", Encode.list Encode.string tags )
        , ( "saved_on", Encode.string "2026-12-24" )
        ]


passage : Jump
passage =
    { block = 2, first = 0, last = 0, highlight = Nothing }


{-| The sixth sentence is where one reads now.
-}
scrolled : Value
scrolled =
    Encode.object
        [ ( "at", Encode.int 5 )
        , ( "end", Encode.bool False )
        , ( "y", Encode.float 500 )
        , ( "h", Encode.float 800 )
        , ( "time", Encode.float 100000 )
        , ( "reset", Encode.bool False )
        ]


{-| A highlight on the third paragraph of the page with this id.
-}
highlight : Int -> Value
highlight savedId =
    Encode.object
        [ ( "id", Encode.int 1 )
        , ( "saved_id", Encode.int savedId )
        , ( "block", Encode.int 2 )
        , ( "first", Encode.int 0 )
        , ( "last", Encode.int 0 )
        , ( "quote", Encode.string "Sentence number 2." )
        , ( "note", Encode.string "Seen." )
        ]


{-| A favourite, archived or not.
-}
flagged : Bool -> Value
flagged isArchived =
    Encode.object
        [ ( "id", Encode.int 1 )
        , ( "url", Encode.string "" )
        , ( "title", Encode.string "Fern care" )
        , ( "site", Encode.string "Pasted text" )
        , ( "published", Encode.string "" )
        , ( "words", Encode.int 500 )
        , ( "progress", Encode.int 0 )
        , ( "read", Encode.bool False )
        , ( "favourite", Encode.bool True )
        , ( "archived", Encode.bool isArchived )
        , ( "tags", Encode.list Encode.string [] )
        , ( "saved_on", Encode.string "2026-12-24" )
        ]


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
