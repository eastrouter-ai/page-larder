module Page exposing (Model, Msg, init, lostNotice, opened, received, update, view)

import Article
import Channel exposing (Event)
import Data exposing (..)
import Dict
import File.Download
import Go exposing (..)
import Html exposing (Html, div, p, strong, text)
import Html.Attributes exposing (attribute, class)
import Html.Keyed as Keyed
import Json.Decode as Decode exposing (Value)
import Json.Encode as Encode
import Library
import Place
import Process
import Reader
import ReaderPage
import Server exposing (changeChosen, changed, message)
import Records
import State exposing (..)
import Task


type alias Model =
    State.Model


type alias Msg =
    State.Msg


empty : Model
empty =
    { pages = []
    , highlights = []
    , prefs = { size = "medium", width = "medium" }
    , tab = Library
    , shelf = All
    , tag = ""
    , kept = []
    , big = Nothing
    , more = Nothing
    , address = ""
    , saving = Nothing
    , saveProblem = ""
    , pasteHelps = False
    , again = Nothing
    , fresh = Nothing
    , over = False
    , told = False
    , tool = NoTool
    , before = Nothing
    , passed = []
    , pasting = False
    , title = ""
    , body = ""
    , pasteProblem = ""
    , query = ""
    , results = Nothing
    , searchProblem = ""
    , open = Nothing
    , notice = ""
    , look = False
    , tagDrafts = Dict.empty
    , remarkDrafts = Dict.empty
    }



-- What happens


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Received event ->
            receive event model

        Went tab ->
            let
                ( next, cmd ) =
                    show tab "" model
            in
            ( next, Cmd.batch [ tabStep tab "", cmd, dom "top" [] ] )

        ShelfChosen shelf ->
            stay { model | shelf = shelf, kept = [], fresh = Nothing, more = Nothing }

        TagChosen tag ->
            stay
                { model
                    | tag =
                        if model.tag == tag then
                            ""

                        else
                            tag
                    , kept = []
                    , fresh = Nothing
                }

        ShowAll ->
            stay { model | shelf = All, tag = "", kept = [] }

        MoreToggled id ->
            stay
                { model
                    | more =
                        if model.more == Just id then
                            Nothing

                        else
                            Just id
                }

        AddressTyped address ->
            -- What was wrong with the address is no longer said once it is being corrected.
            stay { model | address = address, again = Nothing, saveProblem = "" }

        AddressSubmitted ->
            if model.saving /= Nothing then
                stay model

            else if String.trim model.address == "" then
                ( { model | again = Nothing, told = False }, Channel.push "page:save" (Encode.object [ ( "address", Encode.string "" ) ]) )

            else
                ( { model
                    | saving = Just model.address
                    , saveProblem = ""
                    , again = Nothing
                    , fresh = Nothing
                    , over = False
                    , told = False
                    , shelf = All
                    , tag = ""
                    , kept = []
                  }
                , Channel.push "page:save" (Encode.object [ ( "address", Encode.string model.address ) ])
                )

        GoToAddress ->
            -- Words that were typed and not searched for are kept.
            ( { model
                | query =
                    if model.results == Nothing then
                        model.query

                    else
                        ""
                , results = Nothing
                , tool = SaveTool
                , over = False
              }
            , Cmd.batch
                [ if model.results /= Nothing then
                    tabStep Library ""

                  else
                    Cmd.none
                , dom "reveal" [ ( "selector", Encode.string "#address" ) ]
                ]
            )

        AddressNamed ->
            ( model, focus "#address" )

        -- The reason stays below the field, only the line goes.
        OverClosed ->
            ( { model | told = True }
            , focus
                (if model.results /= Nothing || model.tool == SaveTool || model.tool == SearchTool then
                    ".tools input"

                 else
                    ".door-save"
                )
            )

        ToolPressed tool ->
            pressTool tool model

        NextPressed id ->
            let
                from =
                    Maybe.map .id model.open

                ( next, cmd ) =
                    openPage id Nothing { model | passed = List.filterMap identity [ from ] ++ model.passed }
            in
            -- It takes the step of the finished text, so that "Back" still leads to the library.
            ( next
            , Cmd.batch
                [ dom "replace" [ ( "url", Encode.string ("/?p=" ++ String.fromInt id) ), ( "route", Encode.object (readerRoute model.tab id) ) ]
                , cmd
                ]
            )

        PasteOpened ->
            ( { model | pasting = True }, Cmd.batch [ focus "#paste-title", dom "paste" [] ] )

        PasteClosed ->
            ( { model | pasting = False, pasteProblem = "", saveProblem = "", over = False }
            -- "or paste a text" is hidden while an address stands in the field of a library with pages.
            , focus
                (if model.address /= "" && model.saving == Nothing && not (List.isEmpty model.pages) then
                    "#address"

                 else
                    ".save > .link"
                )
            )

        TitleTyped title ->
            stay
                { model
                    | title = title
                    , pasteProblem =
                        if String.startsWith "The title" model.pasteProblem then
                            ""

                        else
                            model.pasteProblem
                }

        BodyTyped body ->
            stay
                { model
                    | body = body
                    , pasteProblem =
                        if String.startsWith "The text" model.pasteProblem then
                            ""

                        else
                            model.pasteProblem
                }

        PasteSubmitted ->
            ( { model | pasteProblem = "", again = Nothing }
            , Channel.push "page:paste" (Encode.object [ ( "title", Encode.string model.title ), ( "text", Encode.string model.body ) ])
            )

        QueryTyped query ->
            let
                typed =
                    { model | query = query, searchProblem = "" }
            in
            if query == "" && model.results /= Nothing then
                ( { typed | results = Nothing }, tabStep Library "" )

            else
                stay typed

        SearchSubmitted ->
            if String.trim model.query == "" then
                stay { model | results = Nothing }

            else
                ( { model | searchProblem = "", fresh = Nothing, tool = SearchTool }, search model.query )

        SearchCleared ->
            ( { model | query = "", results = Nothing, big = Nothing, tool = NoTool } |> settle
            , Cmd.batch [ tabStep Library "", focus ".door-search" ]
            )

        Opened id jump ->
            let
                ( next, cmd ) =
                    openPage id jump model
            in
            ( next, Cmd.batch [ pageStep model.tab id jump, cmd ] )

        Slow id ->
            inOpen id (\open -> { open | slow = True }) { model | before = Nothing }

        Arrived id ->
            inOpen id (\open -> { open | arriving = False }) model

        Rested id number ->
            case ( model.open, Maybe.andThen .text model.open ) of
                ( Just open, Just text_ ) ->
                    if open.id == id && open.rests == number then
                        keep { model | open = Just { open | place = Place.rested text_ open.place } }

                    else
                        stay model

                _ ->
                    stay model

        LookAgain ->
            ( model, dom "measure" [] )

        BackPressed ->
            ( model, dom "back" [] )

        ReadOn ->
            case ( model.open, Maybe.andThen .text model.open ) of
                ( Just open, Just text_ ) ->
                    let
                        sentence =
                            case open.jump of
                                Just _ ->
                                    if open.place.moved then
                                        open.place.at

                                    else
                                        Tuple.first open.travels

                                Nothing ->
                                    open.place.at

                        here =
                            clamp 0 (Reader.size text_) sentence

                        ( next, cmd ) =
                            keep
                                { model
                                    | open =
                                        Just { open | jump = Nothing, place = Place.readOn here open.place, sent = -1 }
                                }
                    in
                    ( next, Cmd.batch [ cmd, Channel.push "page:read" (Encode.object [ ( "id", Encode.int open.id ) ]), dom "still" [], dom "replace" [ ( "url", Encode.string ("/?p=" ++ String.fromInt open.id) ), ( "route", Encode.object (readerRoute model.tab open.id) ) ] ] )

                _ ->
                    stay model

        GoToPlace ->
            case model.open of
                Just open ->
                    ( { model | open = Just { open | jump = Nothing, place = Place.open open.place.here open.place.done } }
                    , Cmd.batch
                        [ dom "goto" [ ( "s", Encode.int open.place.here ) ]

                        -- Back from a passage that was opened to one's own place: from here on this page is being read.
                        , if open.jump == Nothing then
                            Cmd.none

                          else
                            Channel.push "page:read" (Encode.object [ ( "id", Encode.int open.id ) ])
                        ]
                    )

                Nothing ->
                    stay model

        LookToggled ->
            stay { model | look = not model.look }

        Flagged id flag value ->
            -- A page that leaves the shelf by this press stays in its row, so that the same press takes it back.
            ( { model
                | kept =
                    if model.open == Nothing then
                        id :: model.kept

                    else
                        model.kept
              }
            , Channel.push "page:flag"
                (Encode.object [ ( "id", Encode.int id ), ( "flag", Encode.string flag ), ( "value", Encode.bool value ) ])
            )

        TagsTyped tags ->
            case model.open of
                Just open ->
                    stay
                        { model
                            | tagDrafts = Dict.insert open.id tags model.tagDrafts
                            , open = Just { open | tagsSaved = False, problem = "" }
                        }

                Nothing ->
                    stay model

        TagsSubmitted ->
            case model.open of
                Just open ->
                    case ( Dict.get open.id model.tagDrafts, find open.id model ) of
                        ( tags, Just saved ) ->
                            ( { model | open = Just { open | problem = "" } }
                            , Channel.push "page:tags"
                                (Encode.object
                                    [ ( "id", Encode.int open.id )
                                    , ( "tags", Encode.string (Maybe.withDefault (String.join ", " saved.tags) tags) )
                                    ]
                                )
                            )

                        _ ->
                            stay model

                Nothing ->
                    stay model

        DeleteAsked asked ->
            ( { model | open = Maybe.map (\open -> { open | asked = asked }) model.open }
            , focus
                (if asked then
                    "#keep"

                 else
                    "#delete"
                )
            )

        Deleted id ->
            ( { model | open = Nothing, big = Nothing }
            , Cmd.batch [ Channel.push "page:delete" (Encode.object [ ( "id", Encode.int id ) ]), dom "back" [] ]
            )

        ProblemClosed ->
            stay { model | notice = "", open = Maybe.map (\open -> { open | problem = "" }) model.open }

        MarkingToggled fromKeyboard ->
            case model.open of
                Just open ->
                    let
                        pick =
                            open.pick

                        cursor =
                            clamp 0 (Maybe.withDefault 0 (Maybe.map (\t -> Reader.size t - 1) open.text)) open.place.at

                        marking =
                            not pick.marking
                    in
                    ( { model | open = Just { open | pick = { pick | marking = marking, cursor = cursor, chosen = Nothing, brushed = 0 } } }
                    , if marking && fromKeyboard then
                        focus ("#s-" ++ String.fromInt cursor)

                      else
                        Cmd.none
                    )

                Nothing ->
                    stay model

        Picked index ->
            case ( model.open, Maybe.andThen .text model.open ) of
                ( Just open, Just text_ ) ->
                    case Reader.item index text_ of
                        Just one ->
                            let
                                pick =
                                    open.pick
                            in
                            ( { model | open = Just { open | pick = { pick | cursor = index, chosen = Just (choose (highlightsOf open.id model.highlights) one pick.chosen) } } }
                            , dom "clear" [ ( "s", Encode.int index ) ]
                            )

                        Nothing ->
                            stay model

                _ ->
                    stay model

        Moved index ->
            case model.open of
                Just open ->
                    let
                        pick =
                            open.pick
                    in
                    ( { model | open = Just { open | pick = { pick | cursor = index } } }, focus ("#s-" ++ String.fromInt index) )

                Nothing ->
                    stay model

        NoteTyped note ->
            case ( model.open, Maybe.andThen (.pick >> .chosen) model.open ) of
                ( Just open, Just chosen ) ->
                    stay
                        { model
                            | remarkDrafts = Dict.insert (draftKey open.id chosen) note model.remarkDrafts
                            , open = Just { open | problem = "" }
                        }

                _ ->
                    stay model

        SelectionSaved ->
            ( { model | open = Maybe.map (\open -> { open | problem = "" }) model.open }, saveSelection model )

        SelectionDropped ->
            case ( model.open, Maybe.andThen (.pick >> .chosen) model.open ) of
                ( Just open, Just chosen ) ->
                    unpick { model | remarkDrafts = Dict.remove (draftKey open.id chosen) model.remarkDrafts }

                _ ->
                    stay model

        RemoveAsked asked ->
            ( changeChosen (\chosen -> { chosen | asked = asked }) model
            , focus
                (if asked then
                    "#keep"

                 else
                    "#remark"
                )
            )

        Removed id ->
            let
                ( next, cmd ) =
                    unpick { model | remarkDrafts = Dict.remove (String.fromInt id) model.remarkDrafts }
            in
            ( next, Cmd.batch [ cmd, Channel.push "highlight:delete" (Encode.object [ ( "id", Encode.int id ) ]) ] )

        SizeChosen size ->
            setPrefs { size = size, width = model.prefs.width } model

        WidthChosen width ->
            setPrefs { size = model.prefs.size, width = width } model

        Export ->
            ( model, Channel.push "export" (Encode.object []) )

        Ignored ->
            stay model


stay : Model -> ( Model, Cmd Msg )
stay model =
    ( model, Cmd.none )


inOpen : Int -> (Open -> Open) -> Model -> ( Model, Cmd Msg )
inOpen id change model =
    case model.open of
        Just open ->
            if open.id == id then
                stay { model | open = Just (change open) }

            else
                stay model

        Nothing ->
            stay model


{-| Closes the panel. The keyboard goes back to the sentence it was about.
-}
unpick : Model -> ( Model, Cmd Msg )
unpick model =
    case model.open of
        Just open ->
            let
                pick =
                    open.pick

                anchor =
                    Maybe.map2 (\chosen text_ -> Reader.indexOf chosen.block chosen.anchor text_) pick.chosen open.text
                        |> Maybe.andThen identity
                        |> Maybe.withDefault pick.cursor
            in
            ( { model | open = Just { open | problem = "", pick = { pick | chosen = Nothing, cursor = anchor } } }
            , focus ("#s-" ++ String.fromInt anchor)
            )

        Nothing ->
            stay model


{-| A press on a marked sentence opens its highlight. A second one in the same paragraph takes everything between.
-}
choose : List Highlight -> Reader.Item -> Maybe Selection -> Selection
choose highlights one old =
    let
        over first last h =
            h.block == one.block && h.first <= last && first <= h.last

        fresh =
            Selection one.block one.number one.number one.number Nothing False
    in
    case List.filter (over one.number one.number) highlights of
        h :: _ ->
            Selection h.block h.first h.last h.first (Just h.id) False

        [] ->
            case old of
                Just chosen ->
                    let
                        first =
                            min chosen.anchor one.number

                        last =
                            max chosen.anchor one.number
                    in
                    if
                        (chosen.existing == Nothing)
                            && (chosen.first == chosen.last)
                            && (chosen.block == one.block)
                            && (chosen.anchor /= one.number)
                            && not (List.any (over first last) highlights)
                    then
                        { chosen | first = first, last = last }

                    else
                        fresh

                Nothing ->
                    fresh


saveSelection : Model -> Cmd Msg
saveSelection model =
    case model.open of
        Just open ->
            case ( open.text, open.pick.chosen ) of
                ( Just text_, Just chosen ) ->
                    let
                        block =
                            List.head (List.drop chosen.block text_.blocks)

                        quote =
                            case block of
                                Just content ->
                                    let
                                        taken =
                                            Reader.sentences content |> List.drop chosen.first |> List.take (chosen.last - chosen.first + 1)
                                    in
                                    case ( List.head taken, List.head (List.reverse taken) ) of
                                        ( Just first, Just last ) ->
                                            String.slice first.start last.end (Reader.plain content)

                                        _ ->
                                            ""

                                Nothing ->
                                    ""

                        old =
                            chosen.existing
                                |> Maybe.andThen (\id -> List.head (List.filter (\h -> h.id == id) model.highlights))

                        note =
                            case Dict.get (draftKey open.id chosen) model.remarkDrafts of
                                Just typed ->
                                    typed

                                Nothing ->
                                    Maybe.withDefault "" (Maybe.map .note old)
                    in
                    Channel.push "highlight:save"
                        (Encode.object
                            [ ( "saved_id", Encode.int open.id )
                            , ( "block", Encode.int chosen.block )
                            , ( "first", Encode.int chosen.first )
                            , ( "last", Encode.int chosen.last )
                            , ( "quote", Encode.string quote )
                            , ( "note", Encode.string note )

                            -- For the answer: the field the remark was typed in.
                            , ( "draft", Encode.string (draftKey open.id chosen) )
                            ]
                        )

                _ ->
                    Cmd.none

        Nothing ->
            Cmd.none


type alias Sent =
    { savedId : Int, block : Int, first : Int, last : Int, note : String, draft : String }


sentDecoder : Decode.Decoder Sent
sentDecoder =
    Decode.map6 Sent
        (Decode.field "saved_id" Decode.int)
        (Decode.field "block" Decode.int)
        (Decode.field "first" Decode.int)
        (Decode.field "last" Decode.int)
        (Decode.field "note" Decode.string)
        (Decode.field "draft" Decode.string)


{-| A highlight was saved. What was typed while the answer was on its way is not lost: it stays as the draft of that
highlight, and the panel stays open with it. Another sentence that was chosen meanwhile is left alone.
-}
remarkSaved : Int -> Sent -> Model -> ( Model, Cmd Msg )
remarkSaved id sent model =
    let
        here =
            case model.open of
                Just open ->
                    if open.id == sent.savedId then
                        open.pick.chosen
                            |> Maybe.andThen
                                (\chosen ->
                                    if chosen.block == sent.block && chosen.first <= sent.last && sent.first <= chosen.last then
                                        Just (draftKey open.id chosen)

                                    else
                                        Nothing
                                )

                    else
                        Nothing

                Nothing ->
                    Nothing

        keys =
            sent.draft :: List.filterMap identity [ here ]

        typed =
            keys
                |> List.filterMap (\key -> Dict.get key model.remarkDrafts)
                |> List.filter (\text_ -> String.trim text_ /= String.trim sent.note)
                |> List.head

        without =
            List.foldl Dict.remove model.remarkDrafts keys

        drafts =
            case typed of
                Just text_ ->
                    Dict.insert (String.fromInt id) text_ without

                Nothing ->
                    without

        -- A new highlight gets its blue by the brush.
        brush open =
            let
                pick =
                    open.pick
            in
            { open
                | pick =
                    { pick
                        | brushed =
                            if String.contains "-" sent.draft && open.id == sent.savedId then
                                id

                            else
                                0
                    }
            }

        next =
            { model | remarkDrafts = drafts, open = Maybe.map brush model.open }
    in
    case ( here, typed ) of
        ( Just _, Nothing ) ->
            unpick next

        ( Just _, Just _ ) ->
            stay (changeChosen (\_ -> Selection sent.block sent.first sent.last sent.first (Just id) False) next)

        ( Nothing, _ ) ->
            stay next


{-| A second press on the button of what is open, or another one of them.
-}
pressTool : Tool -> Model -> ( Model, Cmd Msg )
pressTool tool model =
    let
        other =
            model.tool /= tool

        shut =
            { model
                | tool = NoTool
                , searchProblem = ""

                -- What was said in a line below the search or the tags is said below the address field next.
                , again =
                    if model.tool == SaveTool then
                        Nothing

                    else
                        model.again
            }

        -- Closing "Save a page" takes the reason of a refusal with it. Going on to another one does not.
        left =
            if model.tool == SaveTool && not other then
                { shut | pasting = False, pasteProblem = "", saveProblem = "" }

            else if model.tool == SaveTool && (model.saveProblem /= "" || model.pasteProblem /= "") then
                { shut | told = True }

            else
                shut
    in
    if other then
        ( { left
            | tool = tool
            , over =
                if tool == SaveTool then
                    False

                else
                    left.over
          }
        , Cmd.batch
            [ case tool of
                SaveTool ->
                    focus "#address"

                SearchTool ->
                    focus "#find"

                _ ->
                    Cmd.none
            , dom "gone" []
            ]
        )

    else
        ( left, dom "gone" [] )


{-| Esc closes what is open below the shelves; inside the form for pasting only that form.
-}
escapeLibrary : Bool -> Model -> ( Model, Cmd Msg )
escapeLibrary inPaste model =
    if model.tab /= Library || model.results /= Nothing || model.tool == NoTool then
        stay model

    else if inPaste then
        update PasteClosed model

    else
        let
            ( next, cmd ) =
                pressTool model.tool model

            door =
                case model.tool of
                    SaveTool ->
                        ".door-save"

                    SearchTool ->
                        ".door-search"

                    _ ->
                        ".door-tags"
        in
        ( next, Cmd.batch [ cmd, focus door ] )


setPrefs : Prefs -> Model -> ( Model, Cmd Msg )
setPrefs prefs model =
    ( { model | prefs = prefs }
    , Channel.push "prefs:set" (Encode.object [ ( "size", Encode.string prefs.size ), ( "width", Encode.string prefs.width ) ])
    )


-- From the browser


reading : Value -> Model -> ( Model, Cmd Msg )
reading payload model =
    let
        decoder =
            Decode.map6 (\a b c d e f -> ( Place.Reading a b c d e, f ))
                (Decode.field "at" Decode.int)
                (Decode.field "end" Decode.bool)
                (Decode.field "y" Decode.float)
                (Decode.field "h" Decode.float)
                (Decode.field "time" Decode.float)
                (Decode.field "reset" Decode.bool)
    in
    case ( model.open, Maybe.andThen .text model.open, Decode.decodeValue decoder payload ) of
        ( Just open, Just _, Ok ( measured, True ) ) ->
            stay { model | open = Just { open | place = Place.reset measured open.place } }

        ( Just open, Just text_, Ok ( measured, False ) ) ->
            if open.jump /= Nothing then
                stay { model | open = Just { open | place = Place.look text_ measured open.place } }

            else
            let
                ( place, again ) =
                    Place.scrolled text_ measured open.place

                number =
                    open.rests + 1
            in
            ( { model | open = Just { open | place = place, rests = number } }
            , Cmd.batch
                [ after Place.restAfter (Rested open.id number)
                , case again of
                    Just wait ->
                        after wait LookAgain

                    Nothing ->
                        Cmd.none
                ]
            )

        _ ->
            stay model


{-| Esc goes one step back, and at last ends marking.
-}
escape : Model -> ( Model, Cmd Msg )
escape model =
    case model.open of
        Just open ->
            let
                pick =
                    open.pick
            in
            if model.look then
                stay { model | look = False }

            else if Maybe.map .asked pick.chosen == Just True then
                update (RemoveAsked False) model

            else if pick.chosen /= Nothing then
                -- What was typed is still there when the sentence is pressed again.
                unpick model

            else if pick.marking then
                ( { model | open = Just { open | pick = { pick | marking = False } } }, focus ".marker" )

            else if open.asked then
                update (DeleteAsked False) model

            else
                stay model

        Nothing ->
            stay model



-- From the server


receive : Event -> Model -> ( Model, Cmd Msg )
receive ({ name, payload } as event) model =
    let
        sent field decoder =
            Decode.decodeValue (Decode.at [ "connection:sent", field ] decoder) payload

        get decoder apply =
            case Decode.decodeValue decoder payload of
                Ok value ->
                    apply value

                Err _ ->
                    stay model

        problem =
            message payload
    in
    case name of
        "dom:reading" ->
            reading payload model

        "dom:popped" ->
            get routeDecoder (\route -> popped route model)

        "dom:over" ->
            get (Decode.field "over" Decode.bool) (\over -> stay { model | over = over })

        "dom:escape" ->
            if model.open == Nothing then
                escapeLibrary (Decode.decodeValue (Decode.field "paste" Decode.bool) payload == Ok True) model

            else
                escape model

        "dom:lookaway" ->
            stay { model | look = False }

        "page:open:ok" ->
            get (Decode.map2 Tuple.pair (Decode.field "id" Decode.int) (Decode.field "blocks" Article.decoder))
                (\( id, blocks ) -> textCame id (Reader.text blocks) { model | before = Nothing })

        "page:open:error" ->
            stay { model | open = Nothing, notice = problem }

        "export:ok" ->
            get (Decode.field "text" Decode.string)
                (\file -> ( model, File.Download.string "page-larder.md" "text/markdown" file ))

        "search:ok" ->
            case sent "query" Decode.string of
                Ok query ->
                    -- Who has gone on to another screen is not taken back to the results.
                    if model.open /= Nothing || model.tab /= Library then
                        stay model

                    else
                    get (foundDecoder query)
                        (\found ->
                            ( { model | results = Just found, searchProblem = "", tool = SearchTool }
                            , if Maybe.map .query model.results == Just query then
                                Cmd.none

                              else
                                step [ ( "view", Encode.string "library" ), ( "q", Encode.string query ) ] "/?q="
                            )
                        )

                Err _ ->
                    stay model

        "highlight:save:ok" ->
            get (Decode.map2 Tuple.pair (Decode.field "id" Decode.int) (Decode.field "connection:sent" sentDecoder))
                (\( id, sent_ ) -> remarkSaved id sent_ model)

        _ ->
            let
                next =
                    settle (changed event model)
            in
            ( next
            , Cmd.batch
                [ -- The line that leads back to the address belongs there also without a scroll.
                  if List.member name [ "page:save:error", "page:save:ok", "page:paste:error" ] then
                    dom "gone" []

                  else
                    Cmd.none
                , if next.pasting && not model.pasting then
                    dom "paste" []

                  else
                    Cmd.none
                ]
            )


-- The page


view : Bool -> Model -> Html Msg
view lost model =
    let
        line =
            div [ class "connection", attribute "role" "status" ]
                (if lost then
                    [ lostNotice " Trying again by itself. What you typed is still here." ]

                 else
                    []
                )

        -- Until the next text is here, the one before stays.
        current =
            case ( model.open, model.before ) of
                ( Just open, Just old ) ->
                    if open.text == Nothing && not open.slow then
                        Just old

                    else
                        Just open

                _ ->
                    model.open

        reader =
            current
                |> Maybe.andThen
                    (\open ->
                        if open.text == Nothing && not open.slow then
                            Nothing

                        else
                            Maybe.map (Tuple.pair open) (find open.id model)
                    )

        ( key, screen ) =
            case reader of
                Just ( open, saved ) ->
                    ( "reader-" ++ String.fromInt saved.id, ReaderPage.view line model open saved )

                Nothing ->
                    case model.tab of
                        Library ->
                            ( "library", Library.library line model )

                        Highlights ->
                            ( "highlights", Library.highlights line model )
    in
    -- Keyed, so that another screen is made anew: motion.js looks for that.
    Keyed.node "div" [] [ ( key, screen ) ]


lostNotice : String -> Html msg
lostNotice more =
    p [ class "notice notice-lost" ] [ strong [] [ text "Connection lost." ], text more ]


{-| Everything the server sends: answers to `Channel.push`, changes from `App.Changes`, "connection:joined" with what
`join/3` of the channel returned, when the page starts and after every reconnect, and "dom:…" from reading.js.
-}
received : Event -> Msg
received =
    Received


{-| Opens a page, at a passage if one is named.
-}
opened : Int -> Maybe Jump -> Msg
opened =
    Opened


init : Value -> ( Model, Cmd Msg )
init payload =
    ( settle (changed { name = "connection:joined", payload = payload } empty), Cmd.none )
