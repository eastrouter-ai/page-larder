module Library exposing (highlights, library)

{-| The two screens with the bar on top: all pages, and all highlights.
-}

import Data exposing (..)
import Html exposing (..)
import Html.Attributes as Attr exposing (attribute, class, classList, for, href, id, type_, value)
import Html.Events exposing (onInput, onSubmit)
import Html.Keyed as Keyed
import State exposing (..)
import Ui


top : Tab -> Html Msg
top here =
    let
        item tab url label =
            Ui.link url
                (Went tab)
                (if tab == here then
                    [ attribute "aria-current" "page" ]

                 else
                    []
                )
                [ text label ]
    in
    header [ class "top" ]
        [ Ui.link "/" (Went Library) [ class "name" ] [ text "page-larder" ]
        , nav [ class "nav", attribute "aria-label" "Main" ]
            [ item Library "/" "Library", item Highlights "/?view=highlights" "Highlights" ]
        , Ui.account "account-top"
        ]


library : Html Msg -> Model -> Html Msg
library lost model =
    if List.isEmpty model.pages then
        div [ class "library is-empty", attribute "data-screen" "library" ]
            [ top Library
            , lost
            , notice model
            , main_ [ class "begin" ]
                (h1 [ class "begin-line" ]
                    [ Ui.caret
                    , text
                        (if model.saving == Nothing then
                            "Your first page goes here."

                         else
                            "Your first page is on its way."
                        )
                    ]
                    :: p [ class "begin-how" ]
                        (case model.saving of
                            Just address ->
                                [ text ("Fetching " ++ address ++ " and keeping its text. This can take up to 8 seconds.") ]

                            Nothing ->
                                -- The name stays whole at the end of a line.
                                [ text "Copy the address of an article you want to keep, paste it below and press Save. "
                                , Ui.nameOfApp
                                , text " keeps the text, without menus and advertising, and remembers where you stopped."
                                ]
                        )
                    :: saveForm model
                    :: pasteForm model
                )
            , Ui.account "account-below"
            ]

    else
        let
            large =
                if model.results == Nothing then
                    model.big |> Maybe.andThen (\id -> find id model)

                else
                    Nothing
        in
        div [ class "library", attribute "data-screen" "library" ]
            [ top Library
            , lost
            , notice model
            , Ui.when (model.over && model.saveProblem /= "")
                (p [ class "notice notice-refused notice-over", attribute "role" "alert" ]
                    [ span [] (List.take 1 (Ui.said model.saveProblem))
                    , Ui.press "link" GoToAddress [] [ text "Go to the address" ]
                    ]
                )
            , main_ []
                (Maybe.withDefault (text "") (Maybe.map (stopped model) large)
                    :: div [ class "tools" ] (saveForm model :: pasteForm model ++ [ searchForm model ])
                    :: (case model.results of
                            Just found ->
                                results model found

                            Nothing ->
                                shelf model large
                       )
                )
            , Ui.account "account-below"
            ]


notice : Model -> Html Msg
notice model =
    Ui.when (model.notice /= "")
        (p [ class "notice notice-refused", attribute "role" "alert" ]
            [ span [] (Ui.said model.notice), Ui.press "link" ProblemClosed [] [ text "Close" ] ]
        )


{-| The place of one page, large, in its own text.
-}
stopped : Model -> Saved -> Html Msg
stopped model saved =
    let
        readOnLink =
            Ui.link ("/?p=" ++ String.fromInt saved.id) (Opened saved.id Nothing)

        travel =
            case saved.around of
                Just around ->
                    if around.cut then
                        []

                    else
                        [ attribute "data-travel" ".stopped .lens-place" ]

                Nothing ->
                    []

        begun =
            saved.progress > 0

        lens around =
            let
                length =
                    String.length around.sentence
            in
            readOnLink
                (class
                    ("lens "
                        ++ (if length > 220 then
                                "is-long"

                            else if length > 100 then
                                "is-medium"

                            else
                                "is-short"
                           )
                        ++ (if List.isEmpty around.after && List.isEmpty around.next then
                                " is-alone"

                            else
                                ""
                           )
                    )
                    :: attribute "aria-label"
                        ((if begun then
                            "Read on"

                          else
                            "Start reading"
                         )
                            ++ " from this sentence: "
                            ++ around.sentence
                        )
                    :: travel
                )
                [ Ui.when (around.before /= "") (span [ class "lens-before" ] [ text around.before ])
                , span [ class "lens-line" ]
                    (span [ class "lens-place", attribute "data-arrive" "" ] (Ui.caret :: Ui.words around.sentence)
                        :: (if List.isEmpty around.after then
                                []

                            else
                                [ text " ", span [ class "lens-after" ] (run around.after) ]
                           )
                    )
                , Ui.when (not (List.isEmpty around.next)) (span [ class "lens-next" ] (run around.next))
                ]

        marks =
            highlightsOf saved.id model.highlights

        markOf ( block, number, _ ) =
            marks
                |> List.filter (\h -> h.block == block && h.first <= number && number <= h.last)
                |> List.head
                |> Maybe.map .id

        run sentences =
            case sentences of
                first :: _ ->
                    let
                        ( same, rest ) =
                            while (\one -> markOf one == markOf first) sentences

                        words =
                            text (String.join " " (List.map (\( _, _, w ) -> w) same))
                    in
                    (if markOf first == Nothing then
                        words

                     else
                        mark [ class "hl" ] [ words ]
                    )
                        :: (if List.isEmpty rest then
                                []

                            else
                                text " " :: run rest
                           )

                [] ->
                    []
    in
    section [ class "stopped", attribute "aria-labelledby" "stopped-title" ]
        [ p [ class "stopped-label" ]
            [ text
                (if begun then
                    "You stopped here"

                 else
                    "Not started yet"
                )
            ]
        , Maybe.withDefault (text "") (Maybe.map lens saved.around)
        , div [ class "stopped-facts" ]
            [ h1 [ class "stopped-title", id "stopped-title" ] [ text saved.title ]
            , p [] [ text (siteName saved) ]
            , p []
                [ text
                    (if begun then
                        String.fromInt (percent saved.progress) ++ "% of " ++ minutes saved

                     else
                        minutes saved
                    )
                ]
            , readOnLink (class "btn btn-you" :: travel)
                [ text
                    (if begun then
                        "Read on"

                     else
                        "Start reading"
                    )
                ]
            ]
        ]


while : (a -> Bool) -> List a -> ( List a, List a )
while right list =
    case list of
        first :: rest ->
            if right first then
                Tuple.mapFirst ((::) first) (while right rest)

            else
                ( [], list )

        [] ->
            ( [], [] )


saveForm : Model -> Html Msg
saveForm model =
    let
        busy =
            model.saving /= Nothing
    in
    Html.form [ class "save", onSubmit AddressSubmitted, Attr.novalidate True ]
        [ div [ class "save-head" ]
            [ label [ for "address" ] [ text "Save a page" ]
            , Ui.when (not model.pasting) (Ui.press "link" PasteOpened [] [ text "Paste a text instead" ])
            ]
        , div [ class "field" ]
            [ input
                ([ id "address"
                 , type_ "url"
                 , attribute "inputmode" "url"
                 , Attr.autocomplete False
                 , attribute "autocapitalize" "off"
                 , Attr.spellcheck False
                 , Attr.placeholder "https://"
                 , value model.address
                 , Attr.readonly busy
                 , onInput AddressTyped
                 ]
                    ++ Ui.invalid "save" model.saveProblem
                )
                []
            , button [ class "btn", Attr.disabled busy ]
                [ text
                    (if busy then
                        "Saving"

                     else
                        "Save"
                    )
                ]
            ]
        , Ui.refused "save" model.saveProblem
        , case model.again of
            Just id ->
                p [ class "again", attribute "role" "status" ]
                    [ text "You have this page already. "
                    , Ui.link ("/?p=" ++ String.fromInt id) (Opened id Nothing) [ class "link" ] [ text "Open it" ]
                    ]

            Nothing ->
                text ""
        ]


pasteForm : Model -> List (Html Msg)
pasteForm model =
    if not model.pasting then
        []

    else
        let
            aboutTitle =
                String.startsWith "The title" model.pasteProblem

            titleProblem =
                if aboutTitle then
                    model.pasteProblem

                else
                    ""

            textProblem =
                if aboutTitle then
                    ""

                else
                    model.pasteProblem
        in
        [ Html.form [ class "paste", onSubmit PasteSubmitted, Attr.novalidate True ]
            [ label [ for "paste-title" ] [ text "Title" ]
            , input
                ([ id "paste-title", type_ "text", Attr.autocomplete False, value model.title, onInput TitleTyped ]
                    ++ Ui.invalid "paste" titleProblem
                )
                []
            , label [ for "paste-text" ] [ text "Text" ]
            , textarea ([ id "paste-text", Attr.rows 5, value model.body, onInput BodyTyped ] ++ Ui.invalid "paste" textProblem) []
            , Ui.refused "paste" model.pasteProblem
            , div [ class "row" ]
                [ button [ class "btn" ] [ text "Save text" ]
                , Ui.press "btn btn-quiet" PasteClosed [] [ text "Close" ]
                ]
            ]
        ]


searchForm : Model -> Html Msg
searchForm model =
    Html.form [ class "search", onSubmit SearchSubmitted, attribute "role" "search", Attr.novalidate True ]
        [ label [ for "find" ] [ text "Search every text" ]
        , div [ class "field" ]
            [ input
                ([ id "find", type_ "search", Attr.autocomplete False, value model.query, onInput QueryTyped ]
                    ++ Ui.invalid "search" model.searchProblem
                )
                []
            , button [ class "btn btn-quiet" ] [ text "Search" ]
            ]
        , Ui.refused "search" model.searchProblem
        ]


onShelf : Shelf -> Saved -> Bool
onShelf which saved =
    case which of
        All ->
            not saved.archived

        Unread ->
            not saved.archived && not saved.read

        Favourites ->
            saved.favourite

        Archive ->
            saved.archived


shelf : Model -> Maybe Saved -> List (Html Msg)
shelf model large =
    let
        tags =
            model.pages |> List.concatMap .tags |> List.sort |> unique

        shown =
            model.pages
                |> List.filter
                    (\saved ->
                        List.member saved.id model.kept
                            || (onShelf model.shelf saved && (model.tag == "" || List.member model.tag saved.tags))
                    )
                |> List.sortBy (\saved -> negate saved.id)

        choose which label =
            let
                count =
                    List.length (List.filter (onShelf which) model.pages)
            in
            -- The button is named by its shelf alone. The number is its description.
            Ui.press ""
                (ShelfChosen which)
                [ attribute "aria-pressed" (Ui.bool (model.shelf == which))
                , attribute "aria-description"
                    (String.fromInt count
                        ++ (if count == 1 then
                                " page"

                            else
                                " pages"
                           )
                    )
                ]
                [ text label
                , span [ class "count", attribute "aria-hidden" "true" ] [ text (" " ++ String.fromInt count) ]
                ]
    in
    [ div [ class "sort" ]
        [ div [ class "shelves", attribute "role" "group", attribute "aria-label" "Shelves" ]
            [ choose All "All", choose Unread "Unread", choose Favourites "Favourites", choose Archive "Archive" ]
        , Ui.when (not (List.isEmpty tags))
            (div [ class "tags", attribute "role" "group", attribute "aria-labelledby" "tags-label" ]
                (span [ class "tags-label", id "tags-label" ] [ text "Tags" ]
                    :: List.map
                        (\tag -> Ui.press "" (TagChosen tag) [ attribute "aria-pressed" (Ui.bool (model.tag == tag)) ] [ text tag ])
                        tags
                )
            )
        ]
    , Keyed.ul [ class "pages" ] (savingRow model ++ List.map (\saved -> ( String.fromInt saved.id, row model large saved )) shown)
    , Ui.when (List.isEmpty shown && model.saving == Nothing) (none model)
    , p [ class "foot" ] [ Ui.press "link" Export [] [ text "Download everything as Markdown" ] ]
    ]


unique : List String -> List String
unique sorted =
    case sorted of
        a :: b :: rest ->
            if a == b then
                unique (b :: rest)

            else
                a :: unique (b :: rest)

        _ ->
            sorted


none : Model -> Html Msg
none model =
    let
        tag =
            if model.tag == "" then
                ""

            else
                " with the tag “" ++ model.tag ++ "”"

        pick without withTag how =
            if model.tag == "" then
                ( without, how )

            else
                ( withTag ++ tag ++ ".", "" )

        ( what, advice ) =
            case model.shelf of
                -- There is a page, and one with a chosen tag, so what is not here is archived.
                All ->
                    ( "Every page" ++ tag ++ " is in the archive.", "" )

                Unread ->
                    if
                        List.any
                            (\saved -> saved.archived && not saved.read && (model.tag == "" || List.member model.tag saved.tags))
                            model.pages
                    then
                        ( "No unread pages" ++ tag ++ " outside the archive.", "" )

                    else
                        pick "Everything here is read." "No unread pages" "New pages are unread until you mark them as read."

                Favourites ->
                    pick "No favourites yet." "No favourites" "Add a page to your favourites here in the list, or at the end of its text."

                Archive ->
                    pick "The archive is empty." "Nothing in the archive" "Archive a page to take it out of the list and still find it by searching."
    in
    div [ class "none" ]
        [ p [ class "none-what" ] [ text what ]
        , Ui.when (advice /= "") (p [] [ text advice ])
        , if model.shelf == All then
            Ui.press "btn btn-quiet" (ShelfChosen Archive) [] [ text "Show the archive" ]

          else
            Ui.press "btn btn-quiet" ShowAll [] [ text "Show all pages" ]
        ]


savingRow : Model -> List ( String, Html Msg )
savingRow model =
    case model.saving of
        Just address ->
            [ ( "saving"
              , li [ class "page is-saving", attribute "role" "status" ]
                    [ p [ class "page-title is-long" ] [ Ui.caret, text address ]
                    , p [ class "page-facts" ] [ span [] [ text "Fetching the page and keeping its text. This can take up to 8 seconds." ] ]
                    ]
              )
            ]

        Nothing ->
            []


facts : Saved -> List (Html Msg)
facts saved =
    List.intersperse (text " ")
        ([ span [] [ text (siteName saved) ]
         , span [] [ text (dated saved) ]
         , span [] [ text (minutes saved) ]
         ]
            ++ (if saved.openedAt /= Nothing || saved.progress > 0 then
                    [ span [] [ text (String.fromInt (percent saved.progress) ++ "% read") ] ]

                else
                    []
               )
            ++ List.filterMap
                (\( on, word ) ->
                    if on then
                        Just (span [ class "page-is" ] [ text word ])

                    else
                        Nothing
                )
                [ ( saved.read, "Read" ), ( saved.favourite, "Favourite" ), ( saved.archived, "Archived" ) ]
        )


{-| The saved original, for quoting.
-}
original : Saved -> List (Html msg)
original saved =
    if saved.url == "" then
        []

    else
        [ text " ", a [ class "original", href saved.url, Attr.target "_blank", Attr.rel "noopener noreferrer" ] [ text "Original" ] ]


row : Model -> Maybe Saved -> Saved -> Html Msg
row model large saved =
    let
        address =
            "/?p=" ++ String.fromInt saved.id

        open =
            model.more == Just saved.id

        more =
            if open then
                "Less"

            else
                "More"

        place =
            case saved.around of
                Just around ->
                    Ui.when (started saved && Maybe.map .id large /= Just saved.id)
                        (Ui.link address
                            (Opened saved.id Nothing)
                            (class "page-place"
                                :: attribute "aria-label" ("Read on from: " ++ around.sentence)
                                :: (if around.cut then
                                        []

                                    else
                                        [ attribute "data-travel" "self" ]
                                   )
                            )
                            [ Ui.caret, text around.sentence ]
                        )

                Nothing ->
                    text ""

        act flag on label other =
            Ui.press "" (Flagged saved.id flag (not on)) []
                [ text
                    (if on then
                        other

                     else
                        label
                    )
                ]
    in
    li [ classList [ ( "page", True ), ( "is-read", saved.read ), ( "is-fresh", model.fresh == Just saved.id ), ( "is-open", open ) ] ]
        [ h2 [ class "page-title", Ui.longTitle saved.title ] [ Ui.link address (Opened saved.id Nothing) [] [ text saved.title ] ]
        , place
        , p [ class "page-facts" ]
            (facts saved
                ++ (if List.isEmpty saved.tags then
                        []

                    else
                        [ text " ", span [ class "page-tags" ] [ text (String.join ", " saved.tags) ] ]
                   )
            )
        , Ui.press "page-more"
            (MoreToggled saved.id)
            [ attribute "aria-expanded" (Ui.bool open), attribute "aria-label" (more ++ " for " ++ saved.title) ]
            [ text more ]
        , div [ class "page-acts" ]
            [ act "read" saved.read "Mark as read" "Mark as unread"
            , act "favourite" saved.favourite "Add to favourites" "Remove from favourites"
            , act "archived" saved.archived "Archive" "Take out of the archive"
            ]
        ]


results : Model -> Found -> List (Html Msg)
results model found =
    let
        quoted =
            "“" ++ String.trim found.query ++ "”"

        head what =
            header [ class "results-head" ]
                [ h1 [ class "results-what", attribute "role" "status" ] [ text what ]
                , Ui.press "btn btn-quiet" SearchCleared [] [ text "Clear search" ]
                ]

        above =
            savingRow model
                ++ (model.pages
                        |> List.filter (\saved -> model.fresh == Just saved.id)
                        |> List.map (\saved -> ( String.fromInt saved.id, row model Nothing saved ))
                   )

        body =
            if found.total == 0 then
                [ head ("Nothing found for " ++ quoted)
                , p [ class "results-how" ]
                    [ Ui.nameOfApp
                    , text " looks for exactly these letters in titles and texts, also in the archive. Try fewer words, or only the beginning of one."
                    ]
                ]

            else
                [ head
                    (Data.counted found.total
                        ++ (if found.total == 1 then
                                " page with "

                            else
                                " pages with "
                           )
                        ++ quoted
                    )
                , Ui.when (found.total > List.length found.results)
                    (p [ class "results-how" ]
                        [ text ("These are the newest " ++ Data.counted (List.length found.results) ++ ". Another word makes the list shorter.") ]
                    )
                , ul [ class "pages" ] (List.filterMap (result model) found.results)
                ]
    in
    [ Ui.when (not (List.isEmpty above)) (Keyed.ul [ class "pages pages-new" ] above)
    , section [ class "results" ] body
    ]


parts : List Part -> List (Html msg)
parts =
    List.map
        (\part ->
            if part.found then
                Ui.marked part.text

            else
                text part.text
        )


result : Model -> Result_ -> Maybe (Html Msg)
result model found =
    let
        hit saved one =
            li []
                [ Ui.link
                    ("/?p=" ++ String.fromInt saved.id ++ "&b=" ++ String.fromInt one.block ++ "&s=" ++ String.fromInt one.sentence)
                    (Opened saved.id (Just (Jump one.block one.sentence one.sentence Nothing)))
                    (class "hit"
                        :: (if one.cut then
                                []

                            else
                                [ attribute "data-travel" "self" ]
                           )
                    )
                    (parts one.parts)
                ]
    in
    find found.id model
        |> Maybe.map
            (\saved ->
                li [ class "result" ]
                    [ h2 [ class "page-title", Ui.longTitle saved.title ]
                        [ Ui.link ("/?p=" ++ String.fromInt saved.id) (Opened saved.id Nothing) [] (parts found.title) ]
                    , p [ class "page-facts" ] (facts saved ++ original saved)
                    , Ui.when (not (List.isEmpty found.sentences)) (ul [ class "hits" ] (List.map (hit saved) found.sentences))
                    , Ui.when (found.more > 0)
                        (p [ class "hits-more" ]
                            [ text
                                ("and "
                                    ++ Data.counted found.more
                                    ++ (if found.more == 1 then
                                            " more sentence in this text"

                                        else
                                            " more sentences in this text"
                                       )
                                )
                            ]
                        )
                    ]
            )


highlights : Html Msg -> Model -> Html Msg
highlights lost model =
    let
        group saved =
            case highlightsOf saved.id model.highlights of
                [] ->
                    Nothing

                marks ->
                    Just
                        ( String.fromInt saved.id
                        , section [ class "group" ]
                            [ header [ class "group-head" ]
                                [ h2 [ class "page-title", Ui.longTitle saved.title ] [ text saved.title ]
                                , p [ class "page-facts" ]
                                    ([ span [] [ text (siteName saved) ], text " ", span [] [ text (dated saved) ] ] ++ original saved)
                                ]
                            , ul [ class "quotes" ] (List.map (quote saved) marks)
                            ]
                        )

        quote saved h =
            li [ class "quote" ]
                [ Ui.link
                    ("/?p=" ++ String.fromInt saved.id ++ "&b=" ++ String.fromInt h.block ++ "&s=" ++ String.fromInt h.first ++ "&h=" ++ String.fromInt h.id)
                    (Opened saved.id (Just (Jump h.block h.first h.last (Just h.id))))
                    [ class "quote-text", attribute "data-travel" "self" ]
                    [ mark [ class "hl" ] [ text h.quote ] ]
                , Ui.when (h.note /= "") (p [ class "remark" ] [ text h.note ])
                ]

        groups =
            model.pages |> List.sortBy (\saved -> negate saved.id) |> List.filterMap group
    in
    div [ class "library highlights", attribute "data-screen" "highlights" ]
        [ top Highlights
        , lost
        , notice model
        , main_ []
            (if List.isEmpty groups then
                [ div [ class "begin" ]
                    [ h1 [ class "begin-line" ] [ text "No highlights yet." ]
                    , p [ class "begin-how" ]
                        [ text "Open a page and press “Mark passages”. Then press the sentence you want to keep, and add a remark if you like. It will be listed here, with the way back to its place in the text." ]
                    , Ui.link "/" (Went Library) [ class "btn" ] [ text "Go to the library" ]
                    ]
                ]

             else
                [ h1 [ class "sr" ] [ text "Highlights" ], Keyed.node "div" [] groups ]
            )
        , Ui.account "account-below"
        ]
