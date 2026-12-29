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
                    :: saveForm True model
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

            said =
                if model.saveProblem /= "" then
                    List.take 1 (Ui.said model.saveProblem)

                -- With the form open, its own reason is in sight.
                else if model.pasteProblem /= "" && opened model /= SaveTool then
                    List.take 1 (Ui.said model.pasteProblem)

                else if model.again /= Nothing then
                    [ strong [] [ text "You have this page already." ] ]

                else
                    []

            over =
                Ui.when (model.over && not model.told && not (List.isEmpty said))
                    (p [ class "notice notice-refused notice-over", attribute "role" "alert" ]
                        [ span [] said
                        , text " "
                        , span [ class "notice-ways" ]
                            [ Ui.press "link" GoToAddress [] [ text "Go to the address" ]
                            , text " "
                            , Ui.press "link" OverClosed [] [ text "Close" ]
                            ]
                        ]
                    )
        in
        div [ class "library", attribute "data-screen" "library" ]
            [ top Library
            , lost
            , notice model
            , main_ []
                (case model.results of
                    Just found ->
                        -- In the same places as below, or the search field would be made anew and lose the keyboard.
                        text "" :: text "" :: tools model :: over :: results model found

                    Nothing ->
                        Maybe.withDefault (text "") (Maybe.map (stopped model) large)
                            :: sort model
                            :: tools model
                            :: over
                            :: shelf model large
                )
            , Ui.account "account-below"
            ]


{-| What is open below the shelves. While results are shown there is only the search field.
-}
opened : Model -> Tool
opened model =
    if model.results /= Nothing then
        SearchTool

    else
        model.tool


tools : Model -> Html Msg
tools model =
    case opened model of
        NoTool ->
            text ""

        SaveTool ->
            div [ class "tools" ] (saveForm False model :: pasteForm model)

        SearchTool ->
            div [ class "tools" ] [ searchForm model ]

        TagsTool ->
            div [ class "tools" ]
                [ div [ class "tags", attribute "role" "group", attribute "aria-label" "Tags" ]
                    (List.map
                        (\tag -> Ui.press "" (TagChosen tag) [ attribute "aria-pressed" (Ui.bool (model.tag == tag)) ] [ text tag ])
                        (tagsInUse model)
                    )
                ]


tagsInUse : Model -> List String
tagsInUse model =
    model.pages |> List.concatMap .tags |> List.sort |> unique


door : Model -> Tool -> String -> Bool -> String -> Html Msg
door model tool name on words =
    Ui.press
        (name
            ++ (if on then
                    " is-on"

                else
                    ""
               )
        )
        (ToolPressed tool)
        [ attribute "aria-expanded" (Ui.bool (opened model == tool)) ]
        [ text words ]


{-| The one row above the list: the shelves, and the ways to the tags, the search and saving.
-}
sort : Model -> Html Msg
sort model =
    let
        unread =
            List.length (List.filter (onShelf Unread) model.pages)

        choose which label more =
            Ui.press ""
                (ShelfChosen which)
                (attribute "aria-pressed" (Ui.bool (model.shelf == which)) :: List.map Tuple.first more)
                (text label :: List.map Tuple.second more)

        -- The button is named by its shelf alone. The number is its description.
        number =
            if unread == 0 then
                []

            else
                [ ( attribute "aria-description"
                        (Data.counted unread
                            ++ (if unread == 1 then
                                    " page"

                                else
                                    " pages"
                               )
                        )
                  , span [ class "count", attribute "aria-hidden" "true" ] [ text (" " ++ Data.counted unread) ]
                  )
                ]
    in
    div [ class "sort" ]
        [ div [ class "shelves", attribute "role" "group", attribute "aria-label" "Shelves" ]
            [ choose All "All" []
            , choose Unread "Unread" number
            , choose Favourites "Favourites" []
            , choose Archive "Archive" []
            , Ui.when (not (List.isEmpty (tagsInUse model)))
                (door model
                    TagsTool
                    "door-tags"
                    (model.tag /= "")
                    (if model.tag == "" then
                        "Tags"

                     else
                        "Tag: " ++ model.tag
                    )
                )
            ]
        , div [ class "doors" ]
            [ door model SearchTool "door-search" False "Search"
            , door model SaveTool "door-save" False "Save a page"
            ]
        ]


notice : Model -> Html Msg
notice model =
    Ui.when (model.notice /= "")
        (p [ class "notice notice-refused", attribute "role" "alert" ]
            [ span [] (Ui.said model.notice), Ui.press "link" ProblemClosed [] [ text "Close" ] ]
        )


{-| The place of one page, large, in its own words.
-}
stopped : Model -> Saved -> Html Msg
stopped _ saved =
    let
        readOnLink =
            Ui.link ("/?p=" ++ String.fromInt saved.id) (Opened saved.id Nothing)

        travel =
            case saved.around of
                Just around ->
                    if around.cut || around.code then
                        []

                    else
                        [ attribute "data-travel" ".stopped .lens-place" ]

                Nothing ->
                    []

        begun =
            saved.progress > 0

        verb =
            if begun then
                "Read on"

            else
                "Start reading"

        facts_ title button =
            div [ class "stopped-facts" ]
                (title
                    ++ [ p [] [ text (siteName saved) ]
                       , p [] [ text (farText (begun && not saved.read) saved) ]
                       , readOnLink (class "btn btn-you" :: button) [ text verb ]
                       ]
                )

        size long medium length =
            if length > long then
                "is-long"

            else if length > medium then
                "is-medium"

            else
                "is-short"

        heading =
            h1 [ class "stopped-title", id "stopped-title" ] [ text saved.title ]

        label words =
            p [ classList [ ( "stopped-label", True ), ( "is-new", not begun ) ] ] [ text words ]
    in
    section [ class "stopped", attribute "aria-labelledby" "stopped-title" ]
        (case saved.around of
            Just around ->
                [ label
                    (if begun then
                        "You stopped here"

                     else
                        "Not started yet"
                    )
                , readOnLink
                    (class
                        ("lens "
                            ++ (if around.code then
                                    "is-code"

                                else
                                    size 220 100 (String.length around.sentence)
                               )
                        )
                        :: attribute "aria-label" (verb ++ " from this sentence: " ++ brief around.sentence)
                        :: travel
                    )
                    [ span [ class "lens-place", attribute "data-arrive" "" ]
                        (Ui.when begun Ui.caret
                            :: (if around.code then
                                    [ text around.sentence ]

                                else
                                    Ui.words around.sentence
                               )
                        )
                    ]
                , facts_ [ heading ] travel
                ]

            -- Only a percentage is known, from before: the title stands in the place of the sentence.
            Nothing ->
                if begun then
                    [ label ("You stopped at " ++ String.fromInt (percent saved.progress) ++ "%")
                    , readOnLink [ class ("lens is-title " ++ size 90 45 (String.length saved.title)) ]
                        [ h1 [ class "lens-place", id "stopped-title" ] [ text saved.title ] ]
                    , facts_ [] []
                    ]

                else
                    [ label "Not started yet", facts_ [ heading ] [] ]
        )


{-| A very long sentence, short enough to be a name.
-}
brief : String -> String
brief sentence =
    if String.length sentence > 200 then
        String.left 200 sentence ++ "…"

    else
        sentence


farText : Bool -> Saved -> String
farText begun saved =
    if begun then
        String.fromInt (percent saved.progress) ++ "% of " ++ minutes saved

    else
        minutes saved


far : Saved -> Html msg
far saved =
    p [ class "page-far" ] [ text (farText (saved.progress > 0 && not saved.read) saved) ]


{-| The field for an address. `first` is the empty library, where its name stands above it.
-}
saveForm : Bool -> Model -> Html Msg
saveForm first model =
    let
        busy =
            model.saving /= Nothing
    in
    Html.form [ class "save line", onSubmit AddressSubmitted, Attr.novalidate True ]
        ((if first then
            -- The name of the field is pressed like the button of the same name in a library with pages.
            [ Ui.press "line-name" AddressNamed [] [ text "Save a page" ]
            , label [ for "address", class "sr" ] [ text "Save a page" ]
            ]

          else
            [ label [ for "address" ] [ text "Save a page" ] ]
         )
            ++ [ input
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
               , Ui.when (not model.pasting) (Ui.press "link" PasteOpened [] [ text "or paste a text" ])
               , button [ classList [ ( "btn", True ), ( "btn-quiet", model.pasting ) ], Attr.disabled busy ]
                    [ text
                        (if busy then
                            "Saving"

                         else
                            "Save"
                        )
                    ]
               , Ui.refused "save" model.saveProblem
               , told model
               ]
        )


{-| The address is in the library already: what is true for that page, and the way to it.
-}
told : Model -> Html Msg
told model =
    case model.again |> Maybe.andThen (\( id, archived ) -> Maybe.map (Tuple.pair archived) (find id model)) of
        Just ( archived, saved ) ->
            let
                -- It may have been archived again since.
                back =
                    archived && not saved.archived

                how =
                    if back then
                        " It is out of the archive again."

                    else if started saved then
                        " Your place at " ++ String.fromInt (percent saved.progress) ++ "% is kept."

                    else
                        ""

                verb =
                    if started saved && not back then
                        "Read on"

                    else
                        "Open it"
            in
            p [ class "told", attribute "role" "status" ]
                [ strong [] [ text "You have this page already." ]
                , text (how ++ " ")
                , Ui.link ("/?p=" ++ String.fromInt saved.id)
                    (Opened saved.id Nothing)
                    [ class "link", attribute "aria-label" (verb ++ ": " ++ saved.title) ]
                    [ text verb ]
                ]

        Nothing ->
            text ""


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
    Html.form [ class "search line", onSubmit SearchSubmitted, attribute "role" "search", Attr.novalidate True ]
        [ label [ for "find" ] [ text "Search" ]
        , input
            ([ id "find"
             , type_ "search"
             , Attr.autocomplete False
             , Attr.placeholder "every text"
             , value model.query
             , onInput QueryTyped
             ]
                ++ Ui.invalid "search" model.searchProblem
            )
            []
        , button [ class "btn btn-quiet" ] [ text "Search" ]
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
        shown =
            model.pages
                |> List.filter
                    (\saved ->
                        List.member saved.id model.kept
                            || (onShelf model.shelf saved && (model.tag == "" || List.member model.tag saved.tags))
                    )
                |> List.sortBy (\saved -> negate saved.id)
    in
    [ Keyed.ul [ class "pages" ] (savingRow model ++ List.map (\saved -> ( String.fromInt saved.id, row model large saved )) shown)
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


{-| The site, the date and what is on.
-}
facts : Html Msg -> Saved -> List (Html Msg)
facts site saved =
    List.intersperse (text " ")
        ([ site, span [ class "page-date" ] [ text (dated saved) ] ]
            ++ List.filterMap
                (\( on, word ) ->
                    if on then
                        Just (span [ class "page-is" ] [ text word ])

                    else
                        Nothing
                )
                [ ( saved.read, "Read" ), ( saved.favourite, "Favourite" ), ( saved.archived, "Archived" ) ]
        )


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
                            (classList [ ( "page-place", True ), ( "is-code", around.code ) ]
                                :: attribute "aria-label" ("Read on from: " ++ brief around.sentence)
                                :: (if around.cut || around.code then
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
        , far saved
        , place
        , p [ class "page-facts" ]
            (facts (span [] [ text (siteName saved) ]) saved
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
                , Ui.press "link" SearchCleared [] [ text "Clear search" ]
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
                    (classList [ ( "hit", True ), ( "is-code", one.code ) ]
                        :: (if one.cut || one.code then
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
                    , far saved
                    , p [ class "page-facts" ] (facts (Ui.siteLink saved) saved)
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
                                [ h2 [ class "page-title", Ui.longTitle saved.title ]
                                    [ Ui.link ("/?p=" ++ String.fromInt saved.id) (Opened saved.id Nothing) [] [ text saved.title ] ]
                                , p [ class "page-facts" ]
                                    [ Ui.siteLink saved, text " ", span [ class "page-date" ] [ text (dated saved) ] ]
                                ]
                            , ul [ class "quotes" ] (List.map (quote saved) marks)
                            ]
                        )

        quote saved h =
            let
                key =
                    "h" ++ String.fromInt h.id

                jumpLink attributes =
                    Ui.link
                        ("/?p=" ++ String.fromInt saved.id ++ "&b=" ++ String.fromInt h.block ++ "&s=" ++ String.fromInt h.first ++ "&h=" ++ String.fromInt h.id)
                        (Opened saved.id (Just (Jump h.block h.first h.last (Just h.id))))
                        attributes
            in
            li [ class "quote", attribute "data-key" key ]
                [ jumpLink [ class "quote-text", attribute "data-travel" "self" ] [ mark [ class "hl" ] [ text h.quote ] ]
                , div [ class "quote-foot" ]
                    [ jumpLink [ class "quote-at", attribute "data-travel" ("[data-key='" ++ key ++ "'] .quote-text") ]
                        [ text ("At " ++ String.fromInt (percent h.at) ++ "%") ]
                    , text " "
                    , Ui.when (h.note /= "") (p [ class "remark" ] [ text h.note ])
                    ]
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
