module Page exposing (Model, Msg, init, opened, received, update, view)

import Article
import Browser.Dom as Dom
import Channel exposing (Event)
import File.Download
import Numbers
import Parts
import Reader
import Records
import Task
import Html exposing (..)
import Html.Attributes as Attr exposing (attribute, class, disabled, href, id, type_)
import Html.Events exposing (on, onClick, onSubmit, preventDefaultOn)
import Json.Decode as Decode exposing (Decoder, Value)
import Json.Encode as Encode
type alias Saved =
    { id : Int
    , url : String
    , title : String
    , site : String
    , published : String
    , words : Int
    , progress : Int
    , read : Bool
    , favourite : Bool
    , archived : Bool
    , tags : List String
    , savedOn : String
    }


type alias Highlight =
    { id : Int, savedId : Int, block : Int, first : Int, last : Int, quote : String, note : String }


type alias Prefs =
    { size : String, width : String }


type alias Part =
    { text : String, found : Bool }


type alias Result_ =
    { id : Int, title : List Part, sentences : List ( Int, List Part ) }


type alias Found =
    { query : String, total : Int, results : List Result_ }


type Tab
    = Library
    | Highlights


type Shelf
    = All
    | Unread
    | Favourites
    | Archive


type alias Selection =
    { block : Int, first : Int, last : Int, note : String, existing : Maybe Int, asked : Bool }


type alias Open =
    { id : Int
    , blocks : Maybe (List Article.Block)
    , target : Maybe Int
    , progress : Int
    , sent : Int

    -- Set after a jump to a passage: where the reader looks now, while `progress` stays their place.
    , peeking : Maybe Int
    , marking : Bool
    , selection : Maybe Selection
    , tags : String
    , asked : Bool
    }


type alias Model =
    { pages : List Saved
    , highlights : List Highlight
    , prefs : Prefs
    , tab : Tab
    , shelf : Shelf
    , tag : String
    , address : String
    , saving : Bool
    , pasting : Bool
    , title : String
    , body : String
    , query : String
    , results : Maybe Found
    , open : Maybe Open
    , problem : String
    }


empty : Model
empty =
    { pages = []
    , highlights = []
    , prefs = { size = "medium", width = "medium" }
    , tab = Library
    , shelf = All
    , tag = ""
    , address = ""
    , saving = False
    , pasting = False
    , title = ""
    , body = ""
    , query = ""
    , results = Nothing
    , open = Nothing
    , problem = ""
    }


type Msg
    = Received Event
    | Show Tab
    | ShelfChosen Shelf
    | TagChosen String
    | AddressTyped String
    | AddressSubmitted
    | PasteToggled
    | TitleTyped String
    | BodyTyped String
    | PasteSubmitted
    | QueryTyped String
    | SearchSubmitted
    | SearchCleared
    | Opened Int (Maybe Int)
    | Closed
    | Scrolled Int
    | ReadOn
    | Flagged Int String Bool
    | TagsTyped String
    | TagsSubmitted
    | DeleteAsked Bool
    | Deleted Int
    | MarkingToggled
    | Picked Int Int
    | NoteTyped String
    | SelectionSaved
    | SelectionDropped
    | RemoveAsked Bool
    | Removed Int
    | SizeChosen String
    | WidthChosen String
    | Export
    | Nothing_


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Received event ->
            let
                next =
                    receive event model
            in
            ( next
            , case event.name of
                "page:open:ok" ->
                    restore next

                "export:ok" ->
                    Decode.decodeValue (Decode.field "text" Decode.string) event.payload
                        |> Result.map (File.Download.string "page-larder.md" "text/markdown")
                        |> Result.withDefault Cmd.none

                _ ->
                    Cmd.none
            )

        Show tab ->
            stay { model | tab = tab, problem = "" }

        ShelfChosen shelf ->
            stay { model | shelf = shelf }

        TagChosen tag ->
            stay { model | tag = tag }

        AddressTyped address ->
            stay { model | address = address }

        AddressSubmitted ->
            if model.saving then
                stay model

            else
                ( { model | saving = True, problem = "" }
                , Channel.push "page:save" (Encode.object [ ( "address", Encode.string model.address ) ])
                )

        PasteToggled ->
            stay { model | pasting = not model.pasting }

        TitleTyped title ->
            stay { model | title = title }

        BodyTyped body ->
            stay { model | body = body }

        PasteSubmitted ->
            ( { model | problem = "" }
            , Channel.push "page:paste" (Encode.object [ ( "title", Encode.string model.title ), ( "text", Encode.string model.body ) ])
            )

        QueryTyped query ->
            stay { model | query = query }

        SearchSubmitted ->
            if String.trim model.query == "" then
                stay { model | results = Nothing }

            else
                ( { model | problem = "" }, Channel.push "search" (Encode.object [ ( "query", Encode.string model.query ) ]) )

        SearchCleared ->
            stay { model | query = "", results = Nothing }

        Opened id target ->
            case find id model of
                Just saved ->
                    ( { model
                        | problem = ""
                        , open =
                            Just
                                { id = id
                                , blocks = Nothing
                                , target = target
                                , progress = saved.progress
                                , sent = saved.progress
                                , peeking = Maybe.map (\_ -> 0) target
                                , marking = False
                                , selection = Nothing
                                , tags = String.join ", " saved.tags
                                , asked = False
                                }
                      }
                    , Channel.push "page:open" (Encode.object [ ( "id", Encode.int id ) ])
                    )

                Nothing ->
                    stay model

        Closed ->
            ( { model | open = Nothing, problem = "" }
            , case model.open of
                Just open ->
                    if open.progress /= open.sent then
                        pushProgress open.id open.progress

                    else
                        Cmd.none

                Nothing ->
                    Cmd.none
            )

        Scrolled progress ->
            case model.open of
                Just open ->
                    if open.blocks == Nothing then
                        stay model

                    else if open.peeking /= Nothing then
                        stay { model | open = Just { open | peeking = Just progress } }

                    else if abs (progress - open.sent) >= 30 || (progress == 1000 && open.sent /= 1000) then
                        ( { model | open = Just { open | progress = progress, sent = progress } }, pushProgress open.id progress )

                    else
                        stay { model | open = Just { open | progress = progress } }

                Nothing ->
                    stay model

        ReadOn ->
            case model.open of
                Just open ->
                    case open.peeking of
                        Just here ->
                            ( { model | open = Just { open | progress = here, sent = here, peeking = Nothing } }
                            , pushProgress open.id here
                            )

                        Nothing ->
                            stay model

                Nothing ->
                    stay model

        Flagged id flag value ->
            ( model
            , Channel.push "page:flag"
                (Encode.object [ ( "id", Encode.int id ), ( "flag", Encode.string flag ), ( "value", Encode.bool value ) ])
            )

        TagsTyped tags ->
            inOpen (\open -> { open | tags = tags }) model

        TagsSubmitted ->
            ( { model | problem = "" }
            , case model.open of
                Just open ->
                    Channel.push "page:tags" (Encode.object [ ( "id", Encode.int open.id ), ( "tags", Encode.string open.tags ) ])

                Nothing ->
                    Cmd.none
            )

        DeleteAsked asked ->
            inOpen (\open -> { open | asked = asked }) model

        Deleted id ->
            ( { model | open = Nothing }, Channel.push "page:delete" (Encode.object [ ( "id", Encode.int id ) ]) )

        MarkingToggled ->
            inOpen (\open -> { open | marking = not open.marking, selection = Nothing }) model

        Picked block number ->
            inOpen (\open -> { open | selection = Just (pick model.highlights block number open) }) model

        NoteTyped note ->
            inSelection (\selection -> { selection | note = note }) model

        SelectionSaved ->
            ( { model | problem = "" }, saveSelection model )

        SelectionDropped ->
            inOpen (\open -> { open | selection = Nothing }) model

        RemoveAsked asked ->
            inSelection (\selection -> { selection | asked = asked }) model

        Removed id ->
            let
                ( next, _ ) =
                    inOpen (\open -> { open | selection = Nothing }) model
            in
            ( next, Channel.push "highlight:delete" (Encode.object [ ( "id", Encode.int id ) ]) )

        SizeChosen size ->
            setPrefs { size = size, width = model.prefs.width } model

        WidthChosen width ->
            setPrefs { size = model.prefs.size, width = width } model

        Export ->
            ( model, Channel.push "export" (Encode.object []) )

        Nothing_ ->
            stay model


stay : Model -> ( Model, Cmd Msg )
stay model =
    ( model, Cmd.none )


inOpen : (Open -> Open) -> Model -> ( Model, Cmd Msg )
inOpen change model =
    stay { model | open = Maybe.map change model.open }


inSelection : (Selection -> Selection) -> Model -> ( Model, Cmd Msg )
inSelection change =
    inOpen (\open -> { open | selection = Maybe.map change open.selection })


setPrefs : Prefs -> Model -> ( Model, Cmd Msg )
setPrefs prefs model =
    ( { model | prefs = prefs }
    , Channel.push "prefs:set" (Encode.object [ ( "size", Encode.string prefs.size ), ( "width", Encode.string prefs.width ) ])
    )


pushProgress : Int -> Int -> Cmd Msg
pushProgress id progress =
    Channel.push "page:progress" (Encode.object [ ( "id", Encode.int id ), ( "progress", Encode.int progress ) ])


find : Int -> Model -> Maybe Saved
find id model =
    List.head (List.filter (\saved -> saved.id == id) model.pages)


highlightsOf : Int -> List Highlight -> List Highlight
highlightsOf id =
    List.filter (\highlight -> highlight.savedId == id)


{-| A click on a marked sentence opens its highlight. Another one in the same block makes the passage longer.
-}
pick : List Highlight -> Int -> Int -> Open -> Selection
pick highlights block number open =
    let
        here highlight =
            highlight.block == block && highlight.first <= number && number <= highlight.last
    in
    case ( List.filter here (highlightsOf open.id highlights), open.selection ) of
        ( highlight :: _, _ ) ->
            Selection block highlight.first highlight.last highlight.note (Just highlight.id) False

        ( [], Just old ) ->
            if old.block == block && old.existing == Nothing then
                { old | first = min old.first number, last = max old.last number }

            else
                Selection block number number "" Nothing False

        ( [], Nothing ) ->
            Selection block number number "" Nothing False


passage : List Article.Block -> Selection -> String
passage blocks selection =
    case List.head (List.drop selection.block blocks) of
        Just block ->
            let
                chosen =
                    Reader.sentences block |> List.drop selection.first |> List.take (selection.last - selection.first + 1)
            in
            case ( List.head chosen, List.head (List.reverse chosen) ) of
                ( Just first, Just last ) ->
                    String.slice first.start last.end (Reader.plain block)

                _ ->
                    ""

        Nothing ->
            ""


saveSelection : Model -> Cmd Msg
saveSelection model =
    case model.open of
        Just { id, blocks, selection } ->
            case ( blocks, selection ) of
                ( Just text_, Just chosen ) ->
                    Channel.push "highlight:save"
                        (Encode.object
                            [ ( "saved_id", Encode.int id )
                            , ( "block", Encode.int chosen.block )
                            , ( "first", Encode.int chosen.first )
                            , ( "last", Encode.int chosen.last )
                            , ( "quote", Encode.string (passage text_ chosen) )
                            , ( "note", Encode.string chosen.note )
                            ]
                        )

                _ ->
                    Cmd.none

        Nothing ->
            Cmd.none


{-| Scrolls to the passage that was asked for, else to where the reader was.
-}
restore : Model -> Cmd Msg
restore model =
    case model.open of
        Just open ->
            let
                toPassage block =
                    Task.map3
                        (\view_ element reader -> view_.viewport.y + element.element.y - reader.element.y - 100)
                        (Dom.getViewportOf "reader")
                        (Dom.getElement ("b-" ++ String.fromInt block))
                        (Dom.getElement "reader")

                toProgress =
                    Dom.getViewportOf "reader"
                        |> Task.map (\v -> toFloat open.progress / 1000 * (v.scene.height - v.viewport.height))
            in
            Dom.getViewportOf "reader"
                |> Task.andThen
                    (\v ->
                        -- A page that fits on the screen never scrolls: all of it has been seen.
                        if v.scene.height - v.viewport.height < 1 then
                            Task.succeed (Scrolled 1000)

                        else
                            Maybe.map toPassage open.target
                                |> Maybe.withDefault toProgress
                                |> Task.andThen (\y -> Dom.setViewportOf "reader" 0 y)
                                |> Task.map (\_ -> Nothing_)
                    )
                |> Task.attempt (Result.withDefault Nothing_)

        Nothing ->
            Cmd.none



-- From the server


receive : Event -> Model -> Model
receive { name, payload } model =
    let
        get decoder apply =
            Decode.decodeValue decoder payload |> Result.map apply |> Result.withDefault model

        sent field decoder =
            Decode.decodeValue (Decode.at [ "connection:sent", field ] decoder) payload
    in
    case name of
        "connection:joined" ->
            get
                (Decode.map3 (\a b c -> ( a, b, c ))
                    (Decode.field "pages" (Decode.list savedDecoder))
                    (Decode.field "highlights" (Decode.list highlightDecoder))
                    (Decode.field "prefs" prefsDecoder)
                )
                (\( pages, highlights, prefs ) ->
                    closeGone (dropGoneTag { model | pages = pages, highlights = highlights, prefs = prefs, saving = False })
                )

        "page:saved" ->
            get savedDecoder (\new -> dropGoneTag { model | pages = Records.put new model.pages })

        "page:deleted" ->
            get (Decode.field "id" Decode.int)
                (\id ->
                    { model
                        | pages = Records.drop id model.pages
                        , highlights = List.filter (\h -> h.savedId /= id) model.highlights
                        , results = Maybe.map (dropResult id) model.results
                    }
                        |> dropGoneTag
                        |> closeGone
                )

        "highlight:saved" ->
            get highlightDecoder (\new -> { model | highlights = Records.put new model.highlights })

        "highlight:deleted" ->
            get (Decode.field "id" Decode.int) (\id -> { model | highlights = Records.drop id model.highlights })

        "prefs:saved" ->
            get prefsDecoder (\prefs -> { model | prefs = prefs })

        "page:save:ok" ->
            { model | saving = False, address = "" }

        "page:save:error" ->
            { model | saving = False, problem = message payload, pasting = True }

        "page:paste:ok" ->
            if sent "text" Decode.string == Ok model.body then
                { model | title = "", body = "", pasting = False }

            else
                model

        "page:open:ok" ->
            get (Decode.map2 Tuple.pair (Decode.field "id" Decode.int) (Decode.field "blocks" Article.decoder))
                (\( id, blocks ) ->
                    { model
                        | open =
                            Maybe.map
                                (\open ->
                                    if open.id == id then
                                        { open | blocks = Just blocks }

                                    else
                                        open
                                )
                                model.open
                    }
                )

        "highlight:save:ok" ->
            { model | open = Maybe.map (\open -> { open | selection = Nothing }) model.open }

        "search:ok" ->
            case sent "query" Decode.string of
                Ok query ->
                    get
                        (Decode.map2 (Found query) (Decode.field "total" Decode.int) (Decode.field "results" (Decode.list resultDecoder)))
                        (\found -> { model | results = Just found })

                Err _ ->
                    model

        "search:error" ->
            { model | results = Nothing, problem = message payload }

        "page:progress:error" ->
            model

        _ ->
            if String.endsWith ":error" name then
                { model | problem = message payload }

            else
                model


dropResult : Int -> Found -> Found
dropResult id found =
    let
        kept =
            Records.drop id found.results
    in
    { found | results = kept, total = found.total - (List.length found.results - List.length kept) }


{-| A tag that no page has any more can't stay chosen: there would be no button to leave it.
-}
dropGoneTag : Model -> Model
dropGoneTag model =
    if List.any (\saved -> List.member model.tag saved.tags) model.pages then
        model

    else
        { model | tag = "" }


closeGone : Model -> Model
closeGone model =
    case model.open of
        Just open ->
            if find open.id model == Nothing then
                { model | open = Nothing }

            else
                model

        Nothing ->
            model


savedDecoder : Decoder Saved
savedDecoder =
    Decode.succeed Saved
        |> with "id" Decode.int
        |> with "url" Decode.string
        |> with "title" Decode.string
        |> with "site" Decode.string
        |> with "published" Decode.string
        |> with "words" Decode.int
        |> with "progress" Decode.int
        |> with "read" Decode.bool
        |> with "favourite" Decode.bool
        |> with "archived" Decode.bool
        |> with "tags" (Decode.list Decode.string)
        |> with "saved_on" Decode.string


highlightDecoder : Decoder Highlight
highlightDecoder =
    Decode.succeed Highlight
        |> with "id" Decode.int
        |> with "saved_id" Decode.int
        |> with "block" Decode.int
        |> with "first" Decode.int
        |> with "last" Decode.int
        |> with "quote" Decode.string
        |> with "note" Decode.string


prefsDecoder : Decoder Prefs
prefsDecoder =
    Decode.map2 Prefs (Decode.field "size" Decode.string) (Decode.field "width" Decode.string)


resultDecoder : Decoder Result_
resultDecoder =
    let
        parts =
            Decode.list (Decode.map2 Part (Decode.field "text" Decode.string) (Decode.field "found" Decode.bool))
    in
    Decode.map3 Result_
        (Decode.field "id" Decode.int)
        (Decode.field "title" parts)
        (Decode.field "sentences" (Decode.list (Decode.map2 Tuple.pair (Decode.field "block" Decode.int) (Decode.field "parts" parts))))



-- The page


view : Model -> Html Msg
view model =
    case Maybe.andThen (\open -> Maybe.map (Tuple.pair open) (find open.id model)) model.open of
        Just ( open, saved ) ->
            viewReader model open saved

        Nothing ->
            main_ [ class "layout" ]
                [ header [ class "top" ]
                    [ h1 [] [ text "page-larder" ]
                    , nav [ class "tabs" ]
                        [ toggle (model.tab == Library) (Show Library) "Library"
                        , toggle (model.tab == Highlights) (Show Highlights) "Highlights"
                        ]
                    ]
                , Parts.problem model.problem
                , if model.tab == Library then
                    viewLibrary model

                  else
                    viewHighlights model
                ]


toggle : Bool -> Msg -> String -> Html Msg
toggle on_ msg label =
    button
        [ type_ "button"
        , class "toggle"
        , attribute "aria-pressed"
            (if on_ then
                "true"

             else
                "false"
            )
        , onClick msg
        ]
        [ text label ]


link : Msg -> List (Html.Attribute Msg) -> List (Html Msg) -> Html Msg
link msg attributes =
    a (href "#" :: preventDefaultOn "click" (Decode.succeed ( msg, True )) :: attributes)


viewLibrary : Model -> Html Msg
viewLibrary model =
    div [ class "stack" ]
        [ section [ class "save" ]
            [ form [ class "line", onSubmit AddressSubmitted ]
                [ Parts.field [ Attr.placeholder "https://…", attribute "inputmode" "url" ]
                    { id = "address", label = "Web address", value = model.address, onInput = AddressTyped }
                , button [ disabled model.saving ]
                    [ text
                        (if model.saving then
                            "Saving…"

                         else
                            "Save page"
                        )
                    ]
                ]
            , button [ type_ "button", class "quiet", onClick PasteToggled ]
                [ text
                    (if model.pasting then
                        "Close pasting"

                     else
                        "Paste a text instead"
                    )
                ]
            , if model.pasting then
                form [ class "stack", onSubmit PasteSubmitted ]
                    [ Parts.field [] { id = "title", label = "Title", value = model.title, onInput = TitleTyped }
                    , Parts.longField [ Attr.rows 8 ] { id = "body", label = "Text", value = model.body, onInput = BodyTyped }
                    , button [] [ text "Save text" ]
                    ]

              else
                text ""
            ]
        , if List.isEmpty model.pages then
            p [ class "muted" ] [ text "Your larder is empty. Save a page by its address, or paste a text." ]

          else
            form [ class "line", onSubmit SearchSubmitted ]
                [ Parts.field [] { id = "query", label = "Search your pages", value = model.query, onInput = QueryTyped }
                , button [] [ text "Search" ]
                ]
        , case model.results of
            Just found ->
                viewResults found

            Nothing ->
                viewShelf model
        ]


viewShelf : Model -> Html Msg
viewShelf model =
    let
        onShelf saved =
            case model.shelf of
                All ->
                    not saved.archived

                Unread ->
                    not saved.archived && not saved.read

                Favourites ->
                    saved.favourite

                Archive ->
                    saved.archived

        tags =
            model.pages |> List.concatMap .tags |> List.sort |> unique

        shown =
            model.pages
                |> List.filter (\saved -> onShelf saved && (model.tag == "" || List.member model.tag saved.tags))
                |> List.sortBy (\saved -> negate saved.id)

        shelf which label =
            toggle (model.shelf == which) (ShelfChosen which) label
    in
    if List.isEmpty model.pages then
        text ""

    else
        div [ class "stack" ]
            [ div [ class "actions" ] [ shelf All "All", shelf Unread "Unread", shelf Favourites "Favourites", shelf Archive "Archive" ]
            , if List.isEmpty tags then
                text ""

              else
                div [ class "actions tags" ]
                    (toggle (model.tag == "") (TagChosen "") "Every tag"
                        :: List.map (\tag -> toggle (model.tag == tag) (TagChosen tag) ("#" ++ tag)) tags
                    )
            , if List.isEmpty shown then
                p [ class "muted" ] [ text "Nothing here." ]

              else
                ul [ class "pages" ] (List.map viewItem shown)
            , div [ class "actions" ] [ button [ type_ "button", class "quiet", onClick Export ] [ text "Download everything (Markdown)" ] ]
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


minutes : Saved -> String
minutes saved =
    String.fromInt (max 1 ((saved.words + 229) // 230)) ++ " min read"


percent : Int -> String
percent progress =
    String.fromInt (progress // 10) ++ "%"


facts : Saved -> String
facts saved =
    [ saved.site
    , if saved.published == "" then
        "saved " ++ saved.savedOn

      else
        saved.published
    , minutes saved
    ]
        |> String.join " · "


viewItem : Saved -> Html Msg
viewItem saved =
    li []
        [ h2 [] [ link (Opened saved.id Nothing) [] [ text saved.title ] ]
        , p [ class "muted small" ] [ text (facts saved) ]
        , if saved.progress > 0 then
            div [ class "progress" ]
                [ span [ class "track" ] [ span [ Attr.style "width" (percent saved.progress) ] [] ]
                , span [ class "muted small" ] [ text (percent saved.progress ++ " read") ]
                ]

          else
            text ""
        , div [ class "actions" ]
            (flags saved
                ++ List.map (\tag -> span [ class "tag" ] [ text ("#" ++ tag) ]) saved.tags
            )
        ]


flags : Saved -> List (Html Msg)
flags saved =
    let
        flag name value label =
            button [ type_ "button", class "quiet small", onClick (Flagged saved.id name value) ] [ text label ]
    in
    [ flag "read"
        (not saved.read)
        (if saved.read then
            "✓ Read"

         else
            "Mark as read"
        )
    , flag "favourite"
        (not saved.favourite)
        (if saved.favourite then
            "★ Favourite"

         else
            "☆ Favourite"
        )
    , flag "archived"
        (not saved.archived)
        (if saved.archived then
            "Unarchive"

         else
            "Archive it"
        )
    ]


viewParts : List Part -> List (Html msg)
viewParts =
    List.map
        (\part ->
            if part.found then
                mark [] [ text part.text ]

            else
                text part.text
        )


viewResults : Found -> Html Msg
viewResults { query, total, results } =
    div [ class "stack" ]
        [ div [ class "actions" ]
            [ p [] [ text (Numbers.count total ++ " found for “" ++ query ++ "”") ]
            , button [ type_ "button", class "quiet", onClick SearchCleared ] [ text "Clear search" ]
            ]
        , if total > List.length results then
            p [ class "muted" ]
                [ text ("Only the newest " ++ Numbers.count (List.length results) ++ " are shown. Add a word to narrow the search.") ]

          else
            text ""
        , ul [ class "pages" ]
            (List.map
                (\result ->
                    li []
                        (h2 [] [ link (Opened result.id Nothing) [] (viewParts result.title) ]
                            :: List.map
                                (\( block, parts ) -> p [] [ link (Opened result.id (Just block)) [ class "found" ] (viewParts parts) ])
                                result.sentences
                        )
                )
                results
            )
        ]


viewHighlights : Model -> Html Msg
viewHighlights model =
    let
        group saved =
            case highlightsOf saved.id model.highlights of
                [] ->
                    Nothing

                found ->
                    Just
                        (section [ class "stack" ]
                            (h2 [] [ text saved.title ]
                                :: List.map
                                    (\h ->
                                        div [ class "highlight" ]
                                            [ blockquote [] [ text h.quote ]
                                            , if h.note == "" then
                                                text ""

                                              else
                                                p [] [ text h.note ]
                                            , link (Opened saved.id (Just h.block)) [ class "small" ] [ text "Go to passage" ]
                                            ]
                                    )
                                    (List.sortBy (\h -> h.block * 10000 + h.first) found)
                            )
                        )

        groups =
            model.pages |> List.sortBy (\saved -> negate saved.id) |> List.filterMap group
    in
    div [ class "stack" ]
        (if List.isEmpty groups then
            [ p [ class "muted" ] [ text "No highlights yet. Open a page and choose “Mark passages”." ] ]

         else
            groups
        )


scrolled : Decoder Msg
scrolled =
    Decode.map3
        (\top height visible ->
            if height - visible < 1 then
                Scrolled 1000

            else
                Scrolled (clamp 0 1000 (round (1000 * top / (height - visible))))
        )
        (Decode.at [ "target", "scrollTop" ] Decode.float)
        (Decode.at [ "target", "scrollHeight" ] Decode.float)
        (Decode.at [ "target", "clientHeight" ] Decode.float)


viewReader : Model -> Open -> Saved -> Html Msg
viewReader model open saved =
    let
        mine =
            highlightsOf saved.id model.highlights

        within block number h =
            h.block == block && h.first <= number && number <= h.last

        options =
            { marking = open.marking
            , marked = \block number -> List.any (within block number) mine
            , chosen =
                \block number ->
                    case open.selection of
                        Just s ->
                            s.block == block && s.first <= number && number <= s.last

                        Nothing ->
                            False
            , pick = Picked
            , remarks =
                \block -> mine |> List.filter (\h -> h.block == block && h.note /= "") |> List.map .note
            }
    in
    div [ class "reader", id "reader", on "scroll" scrolled ]
        [ div [ class "bar-top" ]
            [ button [ type_ "button", class "quiet", onClick Closed ] [ text "Back to the list" ]
            , span [ class "muted small" ] [ text (percent open.progress ++ " · " ++ minutes saved) ]
            , toggle open.marking
                MarkingToggled
                (if open.marking then
                    "Done marking"

                 else
                    "Mark passages"
                )
            ]
        , if open.peeking == Nothing then
            text ""

          else
            div [ class "peeking" ]
                [ span [ class "muted small" ] [ text "You jumped to a passage. Your reading place is kept." ]
                , button [ type_ "button", class "quiet small", onClick ReadOn ] [ text "Read on from here" ]
                ]
        , article [ class ("text size-" ++ model.prefs.size ++ " width-" ++ model.prefs.width) ]
            ([ h1 [] [ text saved.title ]
             , p [ class "muted small" ]
                (text (facts saved)
                    :: (if saved.url == "" then
                            []

                        else
                            [ text " · ", a [ href saved.url, Attr.target "_blank", Attr.rel "noopener noreferrer" ] [ text "Original" ] ]
                       )
                )
             , div [ class "settings" ]
                [ Parts.choice
                    { id = "size"
                    , label = "Text size"
                    , value = model.prefs.size
                    , options = [ ( "small", "Small" ), ( "medium", "Medium" ), ( "large", "Large" ) ]
                    , onInput = SizeChosen
                    }
                , Parts.choice
                    { id = "width"
                    , label = "Width"
                    , value = model.prefs.width
                    , options = [ ( "narrow", "Narrow" ), ( "medium", "Medium" ), ( "wide", "Wide" ) ]
                    , onInput = WidthChosen
                    }
                ]
             , if open.marking then
                p [ class "hint" ] [ text "Choose a sentence. Choose another in the same paragraph to take everything between." ]

               else
                text ""
             ]
                ++ (case open.blocks of
                        Just blocks ->
                            Reader.view options blocks

                        Nothing ->
                            [ p [ class "muted" ] [ text "Opening…" ] ]
                   )
            )
        , footer [ class "after" ]
            [ div [ class "actions" ] (flags saved)
            , form [ class "line", onSubmit TagsSubmitted ]
                [ Parts.field [] { id = "tags", label = "Tags, separated by commas", value = open.tags, onInput = TagsTyped }
                , button [] [ text "Save tags" ]
                ]
            , p [ class "muted small" ] [ text (String.join " " (List.map (\t -> "#" ++ t) saved.tags)) ]
            , Parts.confirm
                { asked = open.asked
                , label = "Delete page"
                , question = "Delete this page and its highlights?"
                , yes = "Delete"
                , onAsk = DeleteAsked True
                , onYes = Deleted saved.id
                , onNo = DeleteAsked False
                }
            ]
        , div [ class "dock" ]
            [ Parts.problem model.problem
            , case ( open.selection, open.blocks ) of
                ( Just selection, Just blocks ) ->
                    form [ class "stack selection", onSubmit SelectionSaved ]
                        [ blockquote [] [ text (passage blocks selection) ]
                        , Parts.longField [ Attr.rows 2 ] { id = "note", label = "Remark", value = selection.note, onInput = NoteTyped }
                        , div [ class "actions" ]
                            [ button [] [ text "Save highlight" ]
                            , button [ type_ "button", class "quiet", onClick SelectionDropped ] [ text "Cancel" ]
                            , case selection.existing of
                                Just id ->
                                    Parts.confirm
                                        { asked = selection.asked
                                        , label = "Remove highlight"
                                        , question = "Remove it?"
                                        , yes = "Remove"
                                        , onAsk = RemoveAsked True
                                        , onYes = Removed id
                                        , onNo = RemoveAsked False
                                        }

                                Nothing ->
                                    text ""
                            ]
                        ]

                _ ->
                    text ""
            ]
        ]




{-| Everything the server sends: answers to `Channel.push`, changes from `App.Changes`, and "connection:joined" with
what `join/3` of the channel returned, when the page starts and after every reconnect.
-}
received : Event -> Msg
received =
    Received


{-| Opens a page, at the block of a passage if one is named.
-}
opened : Int -> Maybe Int -> Msg
opened =
    Opened


init : Value -> ( Model, Cmd Msg )
init payload =
    ( receive { name = "connection:joined", payload = payload } empty, Cmd.none )


{-| Why something was refused, from the payload of an event "<name>:error".
-}
message : Value -> String
message payload =
    Decode.decodeValue (Decode.field "message" Decode.string) payload
        |> Result.withDefault "Something went wrong."


{-| The next field of a record, in the order of its type.
-}
with : String -> Decoder a -> Decoder (a -> b) -> Decoder b
with name decoder =
    Decode.map2 (|>) (Decode.field name decoder)
