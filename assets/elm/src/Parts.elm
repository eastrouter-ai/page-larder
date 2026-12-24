module Parts exposing (Bar, Tone(..), badge, bars, card, choice, confirm, copy, field, figures, longField, problem, table, tick)

{-| Ready parts of a page. Their styles are in base.css; page.css may change them.
-}

import Html exposing (Attribute, Html, article, button, dd, div, dl, dt, h2, input, label, option, p, select, span, tbody, td, text, textarea, th, thead, tr)
import Html.Attributes as Attr exposing (attribute, class, for, id, type_, value)
import Html.Events exposing (onCheck, onClick, onInput)
import Html.Keyed as Keyed


{-| Why something was refused. An empty text shows nothing.
-}
problem : String -> Html msg
problem why =
    if why == "" then
        text ""

    else
        p [ class "problem", attribute "role" "alert" ] [ text why ]


type alias Field msg =
    { id : String, label : String, value : String, onInput : String -> msg }


{-| A label and its field, one line of text. The attributes are for the field: `type_ "date"`, `placeholder`.
-}
field : List (Attribute msg) -> Field msg -> Html msg
field attributes options =
    div [ class "field" ]
        [ label [ for options.id ] [ text options.label ]
        , input ([ id options.id, type_ "text", Attr.autocomplete False, value options.value, onInput options.onInput ] ++ attributes) []
        ]


{-| The same for a text of many lines.
-}
longField : List (Attribute msg) -> Field msg -> Html msg
longField attributes options =
    div [ class "field" ]
        [ label [ for options.id ] [ text options.label ]
        , textarea ([ id options.id, Attr.rows 5, value options.value, onInput options.onInput ] ++ attributes) []
        ]


{-| One of a few. An option is its value and what the visitor reads.
-}
choice : { id : String, label : String, value : String, options : List ( String, String ), onInput : String -> msg } -> Html msg
choice options =
    div [ class "field" ]
        [ label [ for options.id ] [ text options.label ]
        , select [ id options.id, onInput options.onInput ]
            (List.map
                (\( key, words ) -> option [ value key, Attr.selected (key == options.value) ] [ text words ])
                options.options
            )
        ]


tick : { label : String, checked : Bool, onCheck : Bool -> msg } -> Html msg
tick options =
    label [ class "tick" ]
        [ input [ type_ "checkbox", Attr.checked options.checked, onCheck options.onCheck ] []
        , text options.label
        ]


{-| A button for what cannot be undone. It asks first: `asked` says whether the question is open.
-}
confirm :
    { asked : Bool, label : String, question : String, yes : String, onAsk : msg, onYes : msg, onNo : msg }
    -> Html msg
confirm options =
    -- Keyed, so that the button that asks never turns into the one that deletes while it has the focus.
    Keyed.node "div"
        [ class "actions" ]
        (if options.asked then
            [ ( "question", span [] [ text options.question ] )
            , ( "yes", button [ type_ "button", class "danger", onClick options.onYes ] [ text options.yes ] )
            , ( "no", button [ type_ "button", class "quiet", onClick options.onNo ] [ text "Keep" ] )
            ]

         else
            [ ( "ask", button [ type_ "button", class "quiet", onClick options.onAsk ] [ text options.label ] ) ]
        )


{-| A button that puts a text on the clipboard. app.js does it, and says beside the button how it went.
-}
copy : { label : String, text : String } -> Html msg
copy options =
    span [ class "copy" ]
        [ button [ type_ "button", class "quiet", attribute "data-copy" options.text ] [ text options.label ]
        , span [ class "muted", attribute "role" "status" ] []
        ]


{-| A box with a title, what stands beside the title, and the rest.
-}
card : String -> List (Html msg) -> List (Html msg) -> Html msg
card title beside content =
    article [ class "card" ]
        (div [ class "card-head" ] (h2 [] [ text title ] :: beside) :: content)


type Tone
    = Good
    | Bad
    | Neutral


{-| A state in a word or two.
-}
badge : Tone -> String -> Html msg
badge tone words =
    span
        [ class "badge"
        , class
            (case tone of
                Good ->
                    "good"

                Bad ->
                    "bad"

                Neutral ->
                    "neutral"
            )
        ]
        [ text words ]


{-| Numbers that matter, each with its name.
-}
figures : List ( String, String ) -> Html msg
figures pairs =
    dl [ class "figures" ]
        (List.map (\( name, amount ) -> div [] [ dt [] [ text name ], dd [] [ text amount ] ]) pairs)


{-| The names of the columns, then the cells of each row. A table wider than a phone scrolls by itself.
-}
table : List String -> List (List (Html msg)) -> Html msg
table names rows =
    div [ class "table", Attr.tabindex 0 ]
        [ Html.table []
            [ thead [] [ tr [] (List.map (\name -> th [ attribute "scope" "col" ] [ text name ]) names) ]
            , tbody [] (List.map (\cells -> tr [] (List.map (\cell -> td [] [ cell ]) cells)) rows)
            ]
        ]


type alias Bar =
    { value : Float, title : String, good : Bool }


{-| A small chart, at most about 40 bars. A bar that is not good has the full height in the colour of a problem, and does
not count for the scale. `about` says what the chart shows, for those who can't see it.
-}
bars : String -> List Bar -> Html msg
bars about values =
    let
        top =
            values |> List.filter .good |> List.map .value |> List.maximum |> Maybe.withDefault 0

        height bar =
            if not bar.good then
                100

            else if top <= 0 then
                2

            else
                max 2 (round (100 * bar.value / top))
    in
    if List.isEmpty values then
        text ""

    else
        div [ class "bars", attribute "role" "img", attribute "aria-label" about ]
            (List.map
                (\bar ->
                    span
                        [ class "bar"
                        , Attr.classList [ ( "bad", not bar.good ) ]
                        , Attr.title bar.title
                        , Attr.style "height" (String.fromInt (height bar) ++ "%")
                        ]
                        []
                )
                values
            )
