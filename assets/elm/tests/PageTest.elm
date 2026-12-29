module PageTest exposing (suite)

import Dict
import Expect
import Html.Attributes as Attr
import Json.Decode as Decode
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
                |> click "Tags"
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
                |> has [ text "You have this page already." ]
    , test "an address that could not be fetched offers pasting when that helps" <|
        \_ ->
            start joined
                |> receive "page:save:error"
                    (Encode.object [ ( "message", Encode.string "The site did not answer." ), ( "paste", Encode.bool True ) ])
                |> has [ text "Save text" ]
    , test "only the unread shelf has a number, and it is named without it" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> page
                |> Expect.all
                    [ Query.find [ tag "button", containing [ text "Unread" ] ]
                        >> Query.has [ attribute (Attr.attribute "aria-description" "1 page") ]
                    , Query.findAll [ class "count" ] >> Query.count (Expect.equal 1)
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
                |> receive "page:open:ok" (Encode.object [ ( "id", Encode.int 1 ), ( "blocks", Encode.list identity [ lines "one two\nthree four" ] ) ])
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
                |> click "Tags"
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
    , test "one thing opens below the row, and a second press closes it" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> Expect.all
                    [ page >> Query.hasNot [ id "address" ]
                    , click "Save a page" >> has [ id "address" ]
                    , click "Save a page" >> click "Search" >> page >> Query.hasNot [ id "address" ]
                    , click "Save a page" >> click "Save a page" >> page >> Query.hasNot [ id "address" ]
                    ]
    , test "a refused address opens its field, unless the search is open" <|
        \_ ->
            let
                refused =
                    receive "page:save:error"
                        (Encode.object [ ( "message", Encode.string "No site. Check it." ), ( "paste", Encode.bool False ) ])

                over =
                    receive "dom:over" (Encode.object [ ( "over", Encode.bool True ) ])

                library =
                    start joined |> receive "page:saved" (saved 1 "Fern care")
            in
            Expect.all
                [ refused >> has [ id "address" ]
                , click "Search" >> refused >> over >> has [ text "Go to the address" ]
                , click "Search" >> refused >> over >> click "Close" >> page >> Query.hasNot [ text "Go to the address" ]
                ]
                library
    , test "a remark typed while the highlight is being saved is not lost" <|
        \_ ->
            opened Nothing
                |> send (State.MarkingToggled False)
                |> send (State.Picked 2)
                |> fill "remark" "Seen. And more."
                |> receive "highlight:saved" (highlight 1)
                |> receive "highlight:save:ok" (savedReply "Seen.")
                |> Expect.all
                    [ fieldHas "remark" "Seen. And more."
                    , has [ text "Save remark" ]
                    ]
    , test "a saved highlight closes the panel" <|
        \_ ->
            opened Nothing
                |> send (State.MarkingToggled False)
                |> send (State.Picked 2)
                |> fill "remark" "Seen."
                |> receive "highlight:saved" (highlight 1)
                |> receive "highlight:save:ok" (savedReply "Seen.")
                |> page
                |> Query.hasNot [ id "remark" ]
    , test "another sentence chosen meanwhile is left alone" <|
        \_ ->
            opened Nothing
                |> send (State.MarkingToggled False)
                |> send (State.Picked 5)
                |> fill "remark" "For five."
                |> receive "highlight:save:ok" (savedReply "Seen.")
                |> fieldHas "remark" "For five."
    , test "after the end waits the sentence of another text, once" <|
        \_ ->
            opened Nothing
                |> receive "page:saved" (record 2 "Moss" [] 0)
                |> Expect.all
                    [ has [ class "next-title", text "Moss" ]
                    , send (State.NextPressed 2)
                        >> receive "page:open:ok" (Encode.object [ ( "id", Encode.int 2 ), ( "blocks", Encode.list paragraph [ 0 ] ) ])
                        >> page
                        >> Query.hasNot [ class "next" ]
                    ]
    , test "after the first page the field is closed" <|
        \_ ->
            start joined
                |> fill "address" "example.com/a"
                |> submit
                |> receive "page:saved" (saved 1 "Fern care")
                |> page
                |> Query.hasNot [ id "address" ]
    , test "tags that are as saved have no button to save them" <|
        \_ ->
            opened Nothing
                |> Expect.all
                    [ fill "tags" "soup" >> has [ text "Save tags" ]
                    , fill "tags" "soup" >> fill "tags" "" >> page >> Query.hasNot [ text "Save tags" ]
                    ]
    , test "emptied tags can be saved with the button" <|
        \_ ->
            opened Nothing
                |> receive "page:saved" (tagged [ "soup" ] 0)
                |> fill "tags" ""
                |> has [ text "Save tags" ]
    , test "the search field stays where it is when results come and go" <|
        \_ ->
            let
                searching =
                    start joined |> receive "page:saved" (saved 1 "Fern care") |> click "Search"

                third =
                    page >> Query.find [ tag "main" ] >> Query.children [] >> Query.index 2 >> Query.has [ class "tools" ]
            in
            Expect.all
                [ third
                , fill "find" "fern" >> receive "search:ok" (found "fern") >> third
                ]
                searching
    , test "a page that was archived again is not said to be out of the archive" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "page:save:ok"
                    (Encode.object [ ( "id", Encode.int 1 ), ( "again", Encode.bool True ), ( "archived", Encode.bool True ) ])
                |> Expect.all
                    [ has [ text "It is out of the archive again." ]
                    , receive "page:saved" (archived [])
                        >> page
                        >> Query.hasNot [ text "It is out of the archive again." ]
                    ]
    , test "the line about a page that is there already follows to the address field" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> click "Search"
                |> receive "page:save:ok" (Encode.object [ ( "id", Encode.int 1 ), ( "again", Encode.bool True ) ])
                |> click "Save a page"
                |> has [ class "told" ]
    , test "a search that failed says so, also when its field was not open" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> receive "search:error" (Encode.object [ ( "message", Encode.string "No answer. Try again." ) ])
                |> has [ id "refused-search" ]
    , test "a refused pasted text is seen although the field was closed meanwhile" <|
        \_ ->
            let
                refused =
                    receive "page:paste:error" (Encode.object [ ( "message", Encode.string "The text is missing. Paste it." ) ])

                library =
                    start joined |> receive "page:saved" (saved 1 "Fern care")
            in
            Expect.all
                [ refused >> has [ id "refused-paste" ]
                , click "Search"
                    >> refused
                    >> receive "dom:over" (Encode.object [ ( "over", Encode.bool True ) ])
                    >> has [ text "Go to the address" ]
                ]
                library
    , test "going to the address keeps words that were not searched for" <|
        \_ ->
            start joined
                |> receive "page:saved" (saved 1 "Fern care")
                |> click "Search"
                |> fill "find" "moss"
                |> send State.GoToAddress
                |> click "Search"
                |> fieldHas "find" "moss"
    , test "the large page that is marked as read shows its minutes alone" <|
        \_ ->
            start joined
                |> receive "page:saved" (tagged [] 400)
                |> send (State.Went State.Library)
                |> receive "page:saved" (readAfter 400)
                |> page
                |> Query.find [ class "stopped-facts" ]
                |> Query.hasNot [ text "% of" ]
    , test "a text is split where sentences end" <|
        \_ ->
            Reader.sentences { kind = "p", spans = [ { text = "One, e.g. this. Two? Three", href = "" } ] }
                |> Expect.equal [ { start = 0, end = 15 }, { start = 16, end = 20 }, { start = 21, end = 26 } ]
    ]


{-| The answer to saving the highlight on the third sentence.
-}
savedReply : String -> Value
savedReply note =
    Encode.object
        [ ( "id", Encode.int 1 )
        , ( "connection:sent"
          , Encode.object
                [ ( "saved_id", Encode.int 1 )
                , ( "block", Encode.int 2 )
                , ( "first", Encode.int 0 )
                , ( "last", Encode.int 0 )
                , ( "note", Encode.string note )
                , ( "draft", Encode.string "1-2-0" )
                ]
          )
        ]


{-| The first page, begun and then marked as read.
-}
readAfter : Int -> Value
readAfter progress =
    record 1 "Fern care" [] progress
        |> Decode.decodeValue (Decode.dict Decode.value)
        |> Result.withDefault Dict.empty
        |> Dict.insert "read" (Encode.bool True)
        |> Encode.dict identity identity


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


lines : String -> Value
lines content =
    Encode.object
        [ ( "kind", Encode.string "p" )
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
        , ( "at", Encode.int 200 )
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
        , ( "around"
          , Encode.object
                [ ( "sentence", Encode.string "A first sentence." ), ( "cut", Encode.bool False ), ( "code", Encode.bool False ) ]
          )
        ]
