module PartsTest exposing (suite)

import Expect
import Html exposing (Html, div, text)
import Html.Attributes as Attr
import Parts exposing (Tone(..))
import Records
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query
import Test.Html.Selector as Selector exposing (attribute, class, id, tag)


type Msg
    = Typed String
    | Ticked Bool
    | Asked
    | Confirmed
    | Kept


view : Html msg -> Query.Single msg
view part =
    Query.fromHtml (div [] [ part ])


suite : Test
suite =
    describe "Parts and Records"
        [ test "a problem is read out, and no problem shows nothing" <|
            \_ ->
                Expect.all
                    [ \_ -> view (Parts.problem "No room.") |> Query.has [ attribute (Attr.attribute "role" "alert"), Selector.text "No room." ]
                    , \_ -> view (Parts.problem "") |> Query.children [] |> Query.each (Query.hasNot [ tag "p" ])
                    ]
                    ()
        , test "a field belongs to its label" <|
            \_ ->
                let
                    field =
                        view (Parts.field [ Attr.maxlength 9 ] { id = "name", label = "Name", value = "Fern", onInput = Typed })
                in
                Expect.all
                    [ Query.find [ tag "label" ] >> Query.has [ attribute (Attr.for "name"), Selector.text "Name" ]
                    , Query.find [ tag "input" ] >> Query.has [ id "name", attribute (Attr.value "Fern"), attribute (Attr.maxlength 9) ]
                    , Query.find [ tag "input" ] >> Event.simulate (Event.input "Ivy") >> Event.expect (Typed "Ivy")
                    ]
                    field
        , test "a long text has a field of its own" <|
            \_ ->
                view (Parts.longField [] { id = "body", label = "Text", value = "a\nb", onInput = Typed })
                    |> Expect.all
                        [ Query.find [ tag "label" ] >> Query.has [ attribute (Attr.for "body") ]
                        , Query.find [ tag "textarea" ] >> Query.has [ id "body", attribute (Attr.value "a\nb") ]
                        ]
        , test "a choice shows what is chosen" <|
            \_ ->
                view (Parts.choice { id = "size", label = "Size", value = "l", options = [ ( "s", "Small" ), ( "l", "Large" ) ], onInput = Typed })
                    |> Expect.all
                        [ Query.find [ tag "option", attribute (Attr.selected True) ] >> Query.has [ Selector.text "Large" ]
                        , Query.find [ tag "select" ] >> Event.simulate (Event.input "s") >> Event.expect (Typed "s")
                        ]
        , test "a tick box can be clicked by its label" <|
            \_ ->
                view (Parts.tick { label = "Public", checked = True, onCheck = Ticked })
                    |> Expect.all
                        [ Query.find [ tag "label" ] >> Query.has [ Selector.text "Public" ]
                        , Query.find [ tag "label" ]
                            >> Query.find [ tag "input" ]
                            >> Expect.all
                                [ Query.has [ Selector.checked True ]
                                , Event.simulate (Event.check False) >> Event.expect (Ticked False)
                                ]
                        ]
        , test "deleting asks first" <|
            \_ ->
                let
                    delete asked =
                        view (Parts.confirm { asked = asked, label = "Delete", question = "Delete Fern?", yes = "Yes, delete", onAsk = Asked, onYes = Confirmed, onNo = Kept })

                    click label =
                        Query.find [ tag "button", Selector.containing [ Selector.text label ] ] >> Event.simulate Event.click
                in
                Expect.all
                    [ \_ -> delete False |> click "Delete" |> Event.expect Asked
                    , \_ -> delete False |> Query.hasNot [ Selector.text "Yes, delete" ]
                    , \_ -> delete True |> Query.has [ Selector.text "Delete Fern?" ]
                    , \_ -> delete True |> click "Yes, delete" |> Event.expect Confirmed
                    , \_ -> delete True |> click "Keep" |> Event.expect Kept
                    ]
                    ()
        , test "a text to copy is on its button, for app.js" <|
            \_ ->
                view (Parts.copy { label = "Copy the plan", text = "a\nb" })
                    |> Expect.all
                        [ Query.find [ tag "button" ] >> Query.has [ attribute (Attr.attribute "data-copy" "a\nb"), Selector.text "Copy the plan" ]
                        , Query.has [ attribute (Attr.attribute "role" "status") ]
                        ]
        , test "a card has its title and what is beside it" <|
            \_ ->
                view (Parts.card "Fern" [ Parts.badge Bad "Dry" ] [ text "Water it." ])
                    |> Expect.all
                        [ Query.find [ tag "h2" ] >> Query.has [ Selector.text "Fern" ]
                        , Query.find [ class "badge", class "bad" ] >> Query.has [ Selector.text "Dry" ]
                        , Query.has [ Selector.text "Water it." ]
                        ]
        , test "a table has its names in the first row and scrolls by itself" <|
            \_ ->
                view (Parts.table [ "Plant", "Height" ] [ [ text "Fern", text "3" ], [ text "Ivy", text "9" ] ])
                    |> Expect.all
                        [ Query.has [ class "table" ]
                        , Query.findAll [ tag "th", attribute (Attr.attribute "scope" "col") ] >> Query.count (Expect.equal 2)
                        , Query.findAll [ tag "td" ] >> Query.index 3 >> Query.has [ Selector.text "9" ]
                        ]
        , test "figures are pairs of a name and a value" <|
            \_ ->
                view (Parts.figures [ ( "Plants", "3" ), ( "Dry", "1" ) ])
                    |> Expect.all
                        [ Query.findAll [ tag "dt" ] >> Query.count (Expect.equal 2)
                        , Query.findAll [ tag "dd" ] >> Query.index 1 >> Query.has [ Selector.text "1" ]
                        ]
        , test "the highest good bar has the full height, whatever a bad one has" <|
            \_ ->
                view (Parts.bars "Heights" [ bar 50 True, bar 25 True, bar 9000 False, bar 0 True ])
                    |> Expect.all
                        [ Query.has [ attribute (Attr.attribute "role" "img"), attribute (Attr.attribute "aria-label" "Heights") ]
                        , Query.findAll [ class "bar" ]
                            >> Expect.all
                                [ Query.index 0 >> Query.has [ Selector.style "height" "100%" ]
                                , Query.index 1 >> Query.has [ Selector.style "height" "50%" ]
                                , Query.index 2 >> Query.has [ class "bad", Selector.style "height" "100%" ]
                                , Query.index 3 >> Query.has [ Selector.style "height" "2%" ]
                                ]
                        ]
        , test "without values there is no chart" <|
            \_ -> view (Parts.bars "Heights" []) |> Query.hasNot [ class "bars" ]
        , test "put replaces a record in its place, and adds a new one at the end" <|
            \_ ->
                Expect.all
                    [ Records.put { id = 1, name = "c" } >> Expect.equal [ { id = 1, name = "c" }, { id = 2, name = "b" } ]
                    , Records.put { id = 3, name = "c" } >> List.map .id >> Expect.equal [ 1, 2, 3 ]
                    , Records.drop 1 >> List.map .id >> Expect.equal [ 2 ]
                    ]
                    [ { id = 1, name = "a" }, { id = 2, name = "b" } ]
        ]


bar : Float -> Bool -> Parts.Bar
bar value good =
    { value = value, title = String.fromFloat value, good = good }
