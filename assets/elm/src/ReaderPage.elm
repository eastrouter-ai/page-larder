module ReaderPage exposing (view)

{-| A saved page in the calm view: the bar that stays, the text, the panel for marking and what comes after the end.
-}

import Array
import Article exposing (Block, Span)
import Data exposing (..)
import Dict
import Html exposing (..)
import Html.Attributes as Attr exposing (attribute, class, classList, for, href, id, rel, target, type_, value)
import Html.Events exposing (onCheck, onInput, onSubmit, preventDefaultOn)
import Html.Lazy
import Json.Decode as Decode
import Place
import Reader
import State exposing (..)
import Ui


view : Html Msg -> Model -> Open -> Saved -> Html Msg
view lost model open saved =
    let
        marking =
            open.pick.marking

        ( backUrl, backName ) =
            case model.tab of
                Highlights ->
                    ( "/?view=highlights", "Highlights" )

                Library ->
                    ( "/", "Library" )

        progress =
            case ( open.jump, open.text ) of
                ( Nothing, Just text_ ) ->
                    if open.place.done then
                        1000

                    else
                        Reader.progressOf open.place.here text_

                _ ->
                    saved.progress
    in
    div
        [ classList [ ( "reader", True ), ( "is-marking", marking ) ]
        , attribute "data-screen" ("reader-" ++ String.fromInt saved.id)
        , attribute "data-title" saved.title
        , attribute "data-size" (String.left 1 model.prefs.size)
        , attribute "data-width" (String.left 1 (widthKey model.prefs.width))
        ]
        [ header [ class "bar" ]
            [ div [ class "bar-in" ]
                [ a [ class "back", href backUrl, attribute "data-travel" ".is-here", Ui.onFollow BackPressed ]
                    [ text "Back", span [ class "back-to" ] [ text (" to " ++ backName) ] ]
                , p [ class "where" ]
                    [ strong [] [ text (String.fromInt (percent progress) ++ "%") ], text (" of " ++ minutes saved) ]
                , Ui.press "look-open"
                    LookToggled
                    [ attribute "aria-expanded" (Ui.bool model.look), attribute "aria-controls" "look" ]
                    [ text "Text" ]
                , button
                    [ type_ "button"
                    , class "marker"
                    , attribute "aria-pressed" (Ui.bool marking)
                    , Attr.disabled (open.text == Nothing)

                    -- A press from the keyboard has no click count.
                    , Html.Events.on "click"
                        (Decode.map (\clicks -> MarkingToggled (clicks == 0))
                            (Decode.oneOf [ Decode.field "detail" Decode.int, Decode.succeed 1 ])
                        )
                    ]
                    (if marking then
                        [ text "Stop", span [ class "marker-what" ] [ text " marking" ] ]

                     else
                        [ text "Mark", span [ class "marker-what" ] [ text " passages" ] ]
                    )
                ]
            , lost
            , Ui.when (open.problem /= "")
                (p [ class "notice notice-refused", attribute "role" "alert" ]
                    [ span [] (Ui.said open.problem), Ui.press "link" ProblemClosed [] [ text "Close" ] ]
                )
            , placeLine model open
            ]
        , main_ [ class "read" ]
            (look model
                :: header [ class "head" ]
                    [ h1 [ class "head-title", Ui.longTitle saved.title ] [ text saved.title ]
                    , p [ class "page-facts" ]
                        [ Ui.siteLink saved
                        , text " "
                        , span [ class "page-date" ] [ text (dated saved) ]
                        ]
                    ]
                :: (case open.text of
                        Nothing ->
                            [ opening saved ]

                        Just text_ ->
                            [ Html.Lazy.lazy8 body saved.id model.highlights text_ open.pick open.place.here open.jump open.travels open.arriving
                            , panel model open text_
                            , ending model open saved
                            ]
                   )
            )
        ]


widthKey : String -> String
widthKey width =
    case width of
        "narrow" ->
            "s"

        "wide" ->
            "l"

        _ ->
            width


{-| Says where the reader's own place is, when they look at something else.
-}
placeLine : Model -> Open -> Html Msg
placeLine model open =
    case open.text of
        Just text_ ->
            let
                place =
                    open.place

                percentage =
                    percent (Reader.progressOf place.here text_)

                kept =
                    if place.done || percentage == 100 then
                        "Read to the end."

                    else if place.here == 0 then
                        "Your place is still at the beginning."

                    else
                        "Your place at " ++ String.fromInt percentage ++ "% is kept."

                what =
                    case open.jump of
                        Just jump ->
                            case jump.highlight of
                                Just id ->
                                    if List.any (\h -> h.id == id) model.highlights then
                                        "You’re at a highlight. "

                                    else
                                        ""

                                Nothing ->
                                    "You’re at a sentence you searched for. "

                        Nothing ->
                            ""
            in
            Ui.when (open.jump /= Nothing || place.away || (place.done && place.moved))
                (p [ classList [ ( "jump", True ), ( "is-away", open.jump == Nothing ) ], attribute "role" "status" ]
                    [ span []
                        [ text what
                        , span [ class "jump-kept" ] [ Ui.caret
                            , if kept == "Read to the end." then
                                text kept

                              else
                                Ui.press "link" GoToPlace [] [ text kept ]
                            ]
                        ]
                    , text " "
                    , Ui.press "link" ReadOn [] [ text "Read on from here" ]
                    ]
                )

        Nothing ->
            text ""


look : Model -> Html Msg
look model =
    let
        choose name legend_ chosen msg options =
            fieldset [ class "seg" ]
                (node "legend" [] [ text legend_ ]
                    :: List.map
                        (\( key, words ) ->
                            label []
                                [ input
                                    [ type_ "radio"
                                    , Attr.name name
                                    , value key
                                    , Attr.checked (key == chosen)
                                    , onCheck (\_ -> msg key)
                                    ]
                                    []
                                , span [] [ text words ]
                                ]
                        )
                        options
                )
    in
    div [ classList [ ( "look", True ), ( "is-open", model.look ) ], id "look" ]
        [ choose "size" "Text size" model.prefs.size SizeChosen [ ( "small", "Small" ), ( "medium", "Medium" ), ( "large", "Large" ) ]
        , choose "width" "Text width" model.prefs.width WidthChosen [ ( "narrow", "Narrow" ), ( "medium", "Medium" ), ( "wide", "Wide" ) ]
        ]


opening : Saved -> Html Msg
opening saved =
    div [ class "text is-opening" ]
        [ case saved.around of
            Just around ->
                p [ class "opening-place", attribute "data-arrive" "" ]
                    ((if saved.progress > 0 && saved.progress < 1000 then
                        [ Ui.caret ]

                      else
                        []
                     )
                        ++ (if around.code then
                                [ text around.sentence ]

                            else
                                Ui.words around.sentence
                           )
                    )

            Nothing ->
                text ""
        , p [ class "opening-how", attribute "role" "status" ] [ text "Opening the text" ]
        ]



-- The text


type alias Shown =
    { marks : List Highlight
    , pick : Pick
    , here : Int
    , jump : Maybe Jump
    , travels : ( Int, Int )
    , arriving : Bool
    , count : Int
    }


body : Int -> List Highlight -> Reader.Text -> Pick -> Int -> Maybe Jump -> ( Int, Int ) -> Bool -> Html Msg
body savedId highlights text_ pick here jump travels arriving =
    let
        shown =
            { marks = [], pick = pick, here = here, jump = jump, travels = travels, arriving = arriving, count = Reader.size text_ }

        -- The sentences of each block, which follow each other.
        divide blocks items number done =
            case blocks of
                block :: rest ->
                    let
                        ( mine, others ) =
                            take number items []
                    in
                    divide rest others (number + 1) (( number, block, mine ) :: done)

                [] ->
                    List.reverse done

        take number items done =
            case items of
                first :: rest ->
                    if first.block == number then
                        take number rest (first :: done)

                    else
                        ( List.reverse done, items )

                [] ->
                    ( List.reverse done, [] )
    in
    article [ class "text", attribute "data-line" (String.fromFloat Place.line) ]
        (passages (highlightsOf savedId highlights) shown (divide text_.blocks (Array.toList text_.items) 0 []) [])


type alias Part =
    ( Int, Block, List Reader.Item )


{-| Items of a list that follow each other make one passage.
-}
passages : List Highlight -> Shown -> List Part -> List (Html Msg) -> List (Html Msg)
passages highlights shown parts done =
    case parts of
        [] ->
            List.reverse done

        (( _, block, _ ) as first) :: rest ->
            if block.kind == "li" || block.kind == "ol" then
                let
                    ( items, after ) =
                        sameKind block.kind parts []
                in
                passages highlights shown after (passage highlights shown items :: done)

            else
                passages highlights shown rest (passage highlights shown [ first ] :: done)


sameKind : String -> List Part -> List Part -> ( List Part, List Part )
sameKind kind parts taken =
    case parts of
        (( _, block, _ ) as first) :: rest ->
            if block.kind == kind then
                sameKind kind rest (first :: taken)

            else
                ( List.reverse taken, parts )

        [] ->
            ( List.reverse taken, [] )


passage : List Highlight -> Shown -> List Part -> Html Msg
passage highlights all parts =
    let
        numbers =
            List.map (\( number, _, _ ) -> number) parts

        marks =
            List.filter (\h -> List.member h.block numbers) highlights

        shown =
            { all | marks = marks }

        holds index =
            List.any (\( _, _, items ) -> List.any (\one -> one.index == index) items) parts

        hasPlace =
            case shown.jump of
                Just jump ->
                    List.any (\( number, _, _ ) -> number == jump.block) parts

                Nothing ->
                    holds shown.here

        inside ( number, block, items ) =
            sentencesOf shown number block items

        first inner =
            List.concatMap inner (List.take 1 parts)

        content =
            case List.head parts of
                Just ( _, block, _ ) ->
                    case block.kind of
                        "h" ->
                            h2 [] (first inside)

                        "quote" ->
                            blockquote [] (first inside)

                        "code" ->
                            pre
                                [ Attr.tabindex
                                    (if shown.pick.marking then
                                        -1

                                     else
                                        0
                                    )
                                ]
                                [ code [] (first inside) ]

                        "li" ->
                            ul [] (List.map (\part -> li [] (inside part)) parts)

                        "ol" ->
                            ol [] (List.map (\part -> li [] (inside part)) parts)

                        _ ->
                            p [] (first inside)

                Nothing ->
                    text ""

        remarks =
            marks |> List.filter (\h -> h.note /= "") |> List.sortBy (\h -> ( h.block, h.first ))
    in
    div [ classList [ ( "passage", True ), ( "has-place", hasPlace ) ] ]
        (content
            :: (if List.isEmpty remarks then
                    []

                else
                    [ div [ class "remarks" ]
                        (List.map (\h -> p [ class "remark" ] [ span [ class "sr" ] [ text "Your remark: " ], text h.note ]) remarks)
                    ]
               )
        )


{-| The sentences of a block. Those of one highlight stand in one mark.
-}
sentencesOf : Shown -> Int -> Block -> List Reader.Item -> List (Html Msg)
sentencesOf shown number block items =
    let
        whole =
            Reader.plain block

        markOf one =
            shown.marks
                |> List.filter (\h -> h.block == number && h.first <= one.number && one.number <= h.last)
                |> List.head

        all =
            List.map2 Tuple.pair (Reader.sentences block) items

        gap before after =
            text (String.slice before.end after.start whole)

        group list done =
            case list of
                (( _, one ) as first) :: _ ->
                    let
                        mark_ =
                            markOf one

                        ( same, rest ) =
                            case mark_ of
                                Just h ->
                                    split (\( _, other ) -> Maybe.map .id (markOf other) == Just h.id) list []

                                Nothing ->
                                    ( [ first ], List.drop 1 list )

                        inner =
                            join same

                        element =
                            case mark_ of
                                Just h ->
                                    wrapMark shown h one inner

                                Nothing ->
                                    inner

                        space =
                            case ( List.head (List.reverse same), List.head rest ) of
                                ( Just ( last, _ ), Just ( next, _ ) ) ->
                                    [ gap last next ]

                                _ ->
                                    []
                    in
                    group rest (List.reverse space ++ List.reverse element ++ done)

                [] ->
                    List.reverse done

        join list =
            case list of
                ( sentence, one ) :: rest ->
                    viewSentence shown block sentence one
                        :: (case rest of
                                ( next, _ ) :: _ ->
                                    gap sentence next :: join rest

                                [] ->
                                    []
                           )

                [] ->
                    []
    in
    group all []


split : (a -> Bool) -> List a -> List a -> ( List a, List a )
split right list taken =
    case list of
        first :: rest ->
            if right first then
                split right rest (first :: taken)

            else
                ( List.reverse taken, list )

        [] ->
            ( List.reverse taken, [] )


wrapMark : Shown -> Highlight -> Reader.Item -> List (Html Msg) -> List (Html Msg)
wrapMark shown h first inner =
    let
        jumped =
            Maybe.andThen .highlight shown.jump == Just h.id

        changing =
            Maybe.andThen .existing shown.pick.chosen == Just h.id
    in
    [ mark
        (classList [ ( "hl", True ), ( "is-new", shown.pick.brushed == h.id ), ( "is-changing", changing ) ]
            :: (if jumped && shown.arriving then
                    [ attribute "data-arrive" "scroll" ]

                else
                    []
               )
        )
        inner
    ]


viewSentence : Shown -> Block -> Reader.Sentence -> Reader.Item -> Html Msg
viewSentence shown block sentence one =
    let
        pick =
            shown.pick

        jumped =
            case shown.jump of
                Just jump ->
                    jump.block == one.block && jump.first <= one.number && one.number <= jump.last

                Nothing ->
                    False

        searched =
            jumped && Maybe.andThen .highlight shown.jump == Nothing

        isPlace =
            one.index == shown.here && shown.here > 0

        arrive =
            shown.arriving && (searched || (shown.jump == Nothing && isPlace))

        picked =
            case pick.chosen of
                Just chosen ->
                    chosen.existing == Nothing && chosen.block == one.block && chosen.first <= one.number && one.number <= chosen.last

                Nothing ->
                    False

        changing =
            Maybe.andThen .existing pick.chosen /= Nothing

        travels =
            Tuple.first shown.travels <= one.index && one.index <= Tuple.second shown.travels

        attributes =
            [ classList [ ( "s", True ), ( "is-here", one.index == shown.here ), ( "is-picked", picked ), ( "found", searched ) ]
            , attribute "data-s" (String.fromInt one.index)
            , id ("s-" ++ String.fromInt one.index)
            ]

        press =
            if pick.marking then
                [ attribute "role" "button"
                , Attr.tabindex
                    (if one.index == pick.cursor then
                        0

                     else
                        -1
                    )
                , attribute "aria-pressed" (Ui.bool picked)
                , Html.Events.onClick (Picked one.index)
                , preventDefaultOn "keydown" (keys one.index shown.count)
                ]

            else
                []

        arriving =
            if arrive then
                [ attribute "data-arrive" "scroll" ]

            else
                []

    in
    span (attributes ++ press ++ arriving)
        (if block.kind == "code" then
            -- Code stays whole: it has no words that travel.
            Ui.when (isPlace && not changing) Ui.caret :: pieces (not pick.marking) False False sentence 0 block.spans

         else
            pieces (not pick.marking) (travels || isPlace) (isPlace && not changing) sentence 0 block.spans
        )


keys : Int -> Int -> Decode.Decoder ( Msg, Bool )
keys index count =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                let
                    go to =
                        if to >= 0 && to < count then
                            Decode.succeed ( Moved to, True )

                        else
                            Decode.fail "no further"
                in
                case key of
                    "Enter" ->
                        Decode.succeed ( Picked index, True )

                    " " ->
                        Decode.succeed ( Picked index, True )

                    "ArrowRight" ->
                        go (index + 1)

                    "ArrowDown" ->
                        go (index + 1)

                    "ArrowLeft" ->
                        go (index - 1)

                    "ArrowUp" ->
                        go (index - 1)

                    _ ->
                        Decode.fail "for the browser"
            )


{-| The parts of the spans that lie in a sentence. `at` is where the first of the spans starts. With `caret`, the
caret stands before the first word.
-}
pieces : Bool -> Bool -> Bool -> Reader.Sentence -> Int -> List Span -> List (Html Msg)
pieces links travels caret sentence at spans =
    case spans of
        [] ->
            []

        first :: rest ->
            let
                end =
                    at + String.length first.text

                part =
                    String.slice (max 0 (sentence.start - at)) (max 0 (min end sentence.end - at)) first.text

                -- A part of nothing but spaces and line breaks has no word for the caret to stand before.
                marked =
                    caret && String.trim part /= ""

                after =
                    pieces links travels (caret && not marked) sentence end rest

                content =
                    if marked then
                        let
                            trimmed =
                                String.trimLeft part
                        in
                        text (String.dropRight (String.length trimmed) part)
                            :: (case eachWord trimmed of
                                    lead :: others ->
                                        -- No line breaks between the caret and the first word.
                                        span [ class "nb" ] [ Ui.caret, lead ] :: others

                                    [] ->
                                        []
                               )

                    else if travels then
                        eachWord part

                    else
                        [ text part ]
            in
            if part == "" then
                after

            else if first.href == "" then
                content ++ after

            else
                a
                    (href first.href
                        :: target "_blank"
                        :: rel "noopener noreferrer"
                        :: (if links then
                                []

                            else
                                [ Attr.tabindex -1, preventDefaultOn "click" (Decode.succeed ( Ignored, True )) ]
                           )
                    )
                    content
                    :: after



{-| Each word by itself, so that it can travel. A line break stays outside the words: they are boxes of their own.
-}
eachWord : String -> List (Html msg)
eachWord part =
    let
        word one =
            if one == "" then
                text ""

            else
                span [ class "w" ] [ text one ]
    in
    String.split "\n" part
        |> List.map (String.split " " >> List.map word >> List.intersperse (text " "))
        |> List.intersperse [ text "\n" ]
        |> List.concat



-- Marking


panel : Model -> Open -> Reader.Text -> Html Msg
panel model open text_ =
    if not open.pick.marking then
        text ""

    else
        case open.pick.chosen of
            Nothing ->
                div [ class "panel", attribute "role" "status" ]
                    [ p [ class "panel-how" ]
                        [ strong [] [ text "Press a sentence to mark it." ]
                        , text " Then press another one in the same paragraph to take everything between them."
                        ]
                    ]

            Just chosen ->
                let
                    old =
                        chosen.existing
                            |> Maybe.andThen (\id -> List.head (List.filter (\h -> h.id == id) model.highlights))

                    quote =
                        p [ class "panel-quote" ]
                            [ text
                                (Reader.itemsOf chosen.block text_
                                    |> List.filter (\one -> chosen.first <= one.number && one.number <= chosen.last)
                                    |> List.map (.words >> String.trim)
                                    |> String.join " "
                                )
                            ]

                    note =
                        case Dict.get (draftKey open.id chosen) model.remarkDrafts of
                            Just typed ->
                                typed

                            Nothing ->
                                Maybe.withDefault "" (Maybe.map .note old)
                in
                if chosen.asked then
                    div [ class "panel", attribute "role" "alertdialog", attribute "aria-labelledby" "ask" ]
                        [ p [ class "panel-ask", id "ask" ]
                            [ text
                                (if Maybe.map .note old == Just "" then
                                    "Remove this highlight?"

                                 else
                                    "Remove this highlight and its remark?"
                                )
                            ]
                        , quote
                        , div [ class "row" ]
                            [ Ui.press "btn btn-trouble" (Removed (Maybe.withDefault 0 chosen.existing)) [] [ text "Remove highlight" ]
                            , Ui.press "btn btn-quiet" (RemoveAsked False) [ id "keep" ] [ text "Keep it" ]
                            ]
                        ]

                else
                    Html.form [ class "panel", onSubmit SelectionSaved ]
                        [ quote
                        , label [ for "remark" ] [ text "Remark, if you like" ]
                        , textarea [ id "remark", Attr.rows 2, value note, onInput NoteTyped ] []
                        , div [ class "row" ]
                            [ button [ class "btn" ]
                                [ text
                                    (if chosen.existing == Nothing then
                                        "Save highlight"

                                     else
                                        "Save remark"
                                    )
                                ]
                            , Ui.press "btn btn-quiet" SelectionDropped [] [ text "Cancel" ]
                            , Ui.when (chosen.existing /= Nothing)
                                (Ui.press "link link-trouble" (RemoveAsked True) [] [ text "Remove highlight" ])
                            ]
                        ]



-- After the text


ending : Model -> Open -> Saved -> Html Msg
ending model open saved =
    let
        count =
            List.length (highlightsOf saved.id model.highlights)

        act classes flag on label other =
            Ui.press classes
                (Flagged saved.id flag (not on))
                []
                [ text
                    (if on then
                        other

                     else
                        label
                    )
                ]

        typed =
            Dict.get saved.id model.tagDrafts
    in
    footer [ class "end" ]
        [ p [ class "end-line" ]
            [ Ui.when (not (open.place.away && not open.place.done)) Ui.caret
            , text
                (if saved.read then
                    "Read to the end."

                 else
                    "You’ve reached the end."
                )
            ]
        , div [ class "end-acts" ]
            [ act
                (if saved.read then
                    "link"

                 else
                    "btn"
                )
                "read"
                saved.read
                "Mark as read"
                "Mark as unread"
            , act "link" "favourite" saved.favourite "Add to favourites" "Remove from favourites"
            , act "link" "archived" saved.archived "Archive" "Take out of the archive"
            , Ui.when (not open.asked)
                (Ui.press "link link-trouble" (DeleteAsked True) [ id "delete" ] [ text "Delete this page" ])
            ]
        , if open.asked then
            div [ class "ask", attribute "role" "alertdialog", attribute "aria-labelledby" "ask-delete" ]
                [ p [ id "ask-delete" ]
                    [ strong []
                        [ text
                            ("Delete this page"
                                ++ (case count of
                                        0 ->
                                            ""

                                        1 ->
                                            " and its highlight"

                                        _ ->
                                            " and its " ++ String.fromInt count ++ " highlights"
                                   )
                                ++ "?"
                            )
                        ]
                    , text " This can’t be undone."
                    ]
                , div [ class "row" ]
                    [ Ui.press "btn btn-trouble" (Deleted saved.id) [] [ text "Delete page" ]
                    , Ui.press "btn btn-quiet" (DeleteAsked False) [ id "keep" ] [ text "Keep it" ]
                    ]
                ]

          else
            text ""
        , Html.form [ class "tagging line", onSubmit TagsSubmitted ]
            [ label [ for "tags" ] [ text "Tags" ]
            , input
                [ id "tags"
                , Attr.autocomplete False
                , attribute "autocapitalize" "off"
                , Attr.placeholder "separated by commas"
                , value (Maybe.withDefault (String.join ", " saved.tags) typed)
                , onInput TagsTyped
                ]
                []
            , -- Only when there is something to save.
              Ui.when (open.tagsSaved || Maybe.withDefault False (Maybe.map ((/=) (String.join ", " saved.tags)) typed))
                (button [ class "btn btn-quiet" ]
                    [ text
                        (if open.tagsSaved then
                            "Saved"

                         else
                            "Save tags"
                        )
                    ]
                )
            ]
        , Ui.when (not open.asked) (waiting model saved)
        , Ui.account ""
        ]


{-| The sentence that waits in another text: the newest page that was started, else the newest one that wasn't.
-}
waiting : Model -> Saved -> Html Msg
waiting model current =
    let
        live =
            model.pages
                |> List.filter
                    (\other ->
                        (other.id /= current.id)
                            && not other.archived
                            && not other.read
                            && (other.progress < 1000)
                            && not (List.member other.id model.passed)
                    )
                |> List.sortBy (\other -> negate other.id)
                -- A percentage alone has no sentence to show.
                |> List.filterMap (\other -> Maybe.map (Tuple.pair other) other.around)
    in
    case List.filter (Tuple.first >> started) live ++ List.filter (\( other, _ ) -> other.progress == 0) live of
        ( other, around ) :: _ ->
            let
                begun =
                    other.progress > 0

                verb =
                    if begun then
                        "Read on"

                    else
                        "Start reading"

                way attributes =
                    Ui.link ("/?p=" ++ String.fromInt other.id) (NextPressed other.id) attributes

                travel target =
                    if around.cut || around.code then
                        []

                    else
                        [ attribute "data-travel" target ]
            in
            section [ class "next", attribute "aria-labelledby" "next-title" ]
                [ p [ classList [ ( "stopped-label", True ), ( "is-new", not begun ) ] ]
                    [ text
                        (if begun then
                            "You also stopped here"

                         else
                            "Not started yet"
                        )
                    ]
                , way
                    (classList [ ( "next-place", True ), ( "is-code", around.code ) ]
                        :: attribute "aria-label"
                            ((if begun then
                                "Read on from: "

                              else
                                "Start reading: "
                             )
                                ++ String.left 200 around.sentence
                            )
                        :: travel "self"
                    )
                    [ Ui.when begun Ui.caret, text around.sentence ]
                , p [ class "next-title", id "next-title" ] [ text other.title ]
                , p [ class "next-facts" ]
                    [ span []
                        [ text
                            (if begun then
                                String.fromInt (percent other.progress) ++ "% of " ++ minutes other

                             else
                                minutes other
                            )
                        ]
                    , text " "
                    , way (class "link" :: travel ".next-place") [ text verb ]
                    ]
                ]

        [] ->
            text ""
