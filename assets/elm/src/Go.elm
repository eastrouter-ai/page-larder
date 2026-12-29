module Go exposing (Route, after, dom, focus, keep, openPage, pageStep, popped, readerRoute, routeDecoder, search, settle, show, step, tabStep, textCame)

{-| Going from screen to screen, and what that asks of the browser and the server.
-}

import Channel
import Data exposing (..)
import Json.Decode as Decode exposing (Value)
import Json.Encode as Encode
import Place
import Process
import Reader
import State exposing (..)
import Task


-- What the program asks of the browser. app.js does these itself, see reading.js.


dom : String -> List ( String, Value ) -> Cmd Msg
dom name fields =
    Channel.push ("dom:" ++ name) (Encode.object fields)


focus : String -> Cmd Msg
focus selector =
    dom "focus" [ ( "selector", Encode.string selector ) ]


{-| A step of the browser's history, with its own address.
-}
step : List ( String, Value ) -> String -> Cmd Msg
step route url =
    dom "push" [ ( "url", Encode.string url ), ( "route", Encode.object route ) ]


tabStep : Tab -> String -> Cmd Msg
tabStep tab query =
    case tab of
        Highlights ->
            step [ ( "view", Encode.string "highlights" ) ] "/?view=highlights"

        Library ->
            if query == "" then
                step [ ( "view", Encode.string "library" ) ] "/"

            else
                step [ ( "view", Encode.string "library" ), ( "q", Encode.string query ) ] "/?q="


pageStep : Tab -> Int -> Maybe Jump -> Cmd Msg
pageStep from id jump =
    let
        number =
            String.fromInt

        ( fields, address ) =
            case jump of
                Just j ->
                    ( [ ( "b", Encode.int j.block ), ( "s", Encode.int j.first ), ( "last", Encode.int j.last ), ( "h", Encode.int (Maybe.withDefault 0 j.highlight) ) ]
                    , "&b=" ++ number j.block ++ "&s=" ++ number j.first
                    )

                Nothing ->
                    ( [], "" )
    in
    step (readerRoute from id ++ fields) ("/?p=" ++ number id ++ address)


{-| What the history keeps of a page that is read. `from` is the screen that "Back" leads to, also after a reload.
-}
readerRoute : Tab -> Int -> List ( String, Value )
readerRoute from id =
    [ ( "view", Encode.string "reader" )
    , ( "p", Encode.int id )
    , ( "from"
      , Encode.string
            (case from of
                Highlights ->
                    "highlights"

                Library ->
                    "library"
            )
      )
    ]


after : Float -> Msg -> Cmd Msg
after milliseconds msg =
    Task.perform (\_ -> msg) (Process.sleep milliseconds)


pushProgress : Reader.Text -> Int -> Int -> Cmd Msg
pushProgress text_ id here =
    Channel.push "page:progress"
        (Encode.object
            (( "id", Encode.int id )
                :: ( "progress", Encode.int (Reader.progressOf here text_) )
                :: (case Reader.item here text_ of
                        Just one ->
                            [ ( "block", Encode.int one.block ), ( "sentence", Encode.int one.number ) ]

                        Nothing ->
                            []
                   )
            )
        )


{-| Keeps the place: tells the server, and changes the page here at once, so that the library shows it without a wait.
-}
keep : Model -> ( Model, Cmd Msg )
keep model =
    case model.open of
        Just open ->
            case ( open.text, find open.id model ) of
                ( Just text_, Just saved ) ->
                    if open.jump == Nothing && not open.place.done && open.place.here /= open.sent then
                        let
                            here =
                                open.place.here

                            place =
                                Reader.item here text_
                        in
                        ( changePage
                            { saved
                                | progress = Reader.progressOf here text_
                                , placeBlock = Maybe.map .block place
                                , placeSentence = Maybe.map .number place
                                
                                -- At the end there is no sentence: the last one stays, as on the server.
                                , around =
                                    case Reader.around here text_ of
                                        Nothing ->
                                            saved.around

                                        found ->
                                            found
                            }
                            { model | open = Just { open | sent = here } }
                        , pushProgress text_ open.id here
                        )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Nothing ->
            ( model, Cmd.none )


{-| Leaves the reader, or does nothing if it isn't open.
-}
close : Model -> ( Model, Cmd Msg )
close model =
    let
        ( kept, cmd ) =
            keep model
    in
    ( { kept | open = Nothing, look = False, big = Nothing }, cmd )


{-| Another screen: what belonged to the one before is over.
-}
show : Tab -> String -> Model -> ( Model, Cmd Msg )
show tab query model =
    let
        ( closed, saved ) =
            close model

        results =
            case closed.results of
                Just found ->
                    if found.query == query && tab == Library then
                        Just found

                    else
                        Nothing

                Nothing ->
                    Nothing

        -- What was typed into the search and not searched for is kept.
        typed =
            if query == "" && closed.results == Nothing then
                closed.query

            else
                query

        next =
            { closed | tab = tab, query = typed, results = results, searchProblem = "", notice = "", over = False, more = Nothing, again = Nothing, fresh = Nothing, passed = [], before = Nothing }
    in
    ( settle next
    , Cmd.batch
        [ saved
        , if tab == Library && query /= "" && results == Nothing then
            search query

          else
            Cmd.none

        -- A refused address may be said again, if its field is out of sight.
        , dom "gone" []
        ]
    )


search : String -> Cmd Msg
search query =
    Channel.push "search" (Encode.object [ ( "query", Encode.string query ) ])


openPage : Int -> Maybe Jump -> Model -> ( Model, Cmd Msg )
openPage id jump model =
    let
        ( closed, saved_ ) =
            close model
    in
    case find id closed of
        Just saved ->
            ( { closed
                | notice = ""
                , again = Nothing
                , before =
                    case model.open of
                        Just old ->
                            if old.text /= Nothing && old.id /= id then
                                Just old

                            else
                                Nothing

                        Nothing ->
                            Nothing
                , open =
                    Just
                        { id = id
                        , text = Nothing
                        , slow = False
                        , jump = jump
                        , place = Place.open 0 (saved.progress >= 1000)
                        , sent = 0
                        , pick = { marking = False, cursor = 0, chosen = Nothing, brushed = 0 }
                        , travels = ( -1, -1 )
                        , arriving = True
                        , asked = False
                        , tagsSaved = False
                        , problem = ""
                        , rests = 0
                        }
              }
            , Cmd.batch
                [ saved_
                , Channel.push "page:open" (Encode.object [ ( "id", Encode.int id ), ( "jump", Encode.bool (jump /= Nothing) ) ])
                , after 200 (Slow id)
                ]
            )

        Nothing ->
            ( { closed | notice = "This page is gone. It was deleted, perhaps in another window." }, saved_ )


{-| The text is here: finds the place in it.
-}
textCame : Int -> Reader.Text -> Model -> ( Model, Cmd Msg )
textCame id text_ model =
    case ( model.open, find id model ) of
        ( Just open, Just saved ) ->
            if open.id /= id || open.text /= Nothing then
                ( model, Cmd.none )

            else
                let
                    done =
                        saved.progress >= 1000

                    stored =
                        Maybe.map2 (\b s -> Reader.indexOf b s text_) saved.placeBlock saved.placeSentence
                            |> Maybe.andThen identity

                    here =
                        if done then
                            Reader.size text_

                        else
                            case stored of
                                Just index ->
                                    index

                                Nothing ->
                                    if saved.progress > 0 then
                                        Reader.indexAt saved.progress text_

                                    else
                                        0

                    travels =
                        case open.jump of
                            Just jump ->
                                ( Maybe.withDefault -1 (Reader.indexOf jump.block jump.first text_)
                                , Maybe.withDefault -1 (Reader.indexOf jump.block jump.last text_)
                                )

                            Nothing ->
                                ( here, here )

                    pick =
                        open.pick

                    place =
                        Place.open here done
                in
                ( { model
                    | open =
                        Just
                            { open
                                | text = Just text_
                                , place = place
                                , sent = here
                                , travels = travels
                                , pick = { pick | cursor = min here (Reader.size text_ - 1) }
                            }
                  }
                , Cmd.batch
                    [ after 1500 (Arrived id)

                    -- A place from before, kept as a number: now the library can have its words.
                    , if stored == Nothing && saved.progress > 0 && not done then
                        Channel.push "page:progress"
                            (Encode.object
                                (( "id", Encode.int id )
                                    :: ( "progress", Encode.int saved.progress )
                                    :: (case Reader.item here text_ of
                                            Just one ->
                                                [ ( "block", Encode.int one.block ), ( "sentence", Encode.int one.number ) ]

                                            Nothing ->
                                                []
                                       )
                                )
                            )

                      else
                        Cmd.none
                    ]
                )

        _ ->
            ( model, Cmd.none )



{-| Chooses the page to show large, if none is. That is the one read last, else the newest one that was started, else the
newest one that wasn't; never one that is read or archived.
-}
settle : Model -> Model
settle model =
    let
        live =
            model.pages
                |> List.filter (\saved -> not saved.read && not saved.archived && saved.progress < 1000)
                |> List.sortBy (\saved -> negate saved.id)

        last =
            model.pages
                |> List.filter (\saved -> saved.openedAt /= Nothing)
                |> List.sortBy (\saved -> Maybe.withDefault "" saved.openedAt)
                |> List.reverse
                |> List.head

        pick =
            [ Maybe.andThen (\page -> List.head (List.filter (\saved -> saved.id == page.id) live)) last
            , List.head (List.filter started live)
            , List.head live
            ]
                |> List.filterMap identity
                |> List.head
    in
    case model.big |> Maybe.andThen (\id -> find id model) of
        Just _ ->
            model

        Nothing ->
            { model | big = Maybe.map .id pick }



type alias Route =
    { view : String, p : Int, q : String, b : Int, s : Int, last : Int, h : Int, from : String }


routeDecoder : Decode.Decoder Route
routeDecoder =
    let
        field name decoder fallback =
            Decode.oneOf [ Decode.field name decoder, Decode.succeed fallback ]
    in
    Decode.map8 Route
        (field "view" Decode.string "library")
        (field "p" Decode.int 0)
        (field "q" Decode.string "")
        (field "b" Decode.int -1)
        (field "s" Decode.int -1)
        (field "last" Decode.int -1)
        (field "h" Decode.int 0)
        (field "from" Decode.string "")


{-| The browser's back and forward, or an address that was opened.
-}
popped : Route -> Model -> ( Model, Cmd Msg )
popped route model =
    case route.view of
        "reader" ->
            let
                jump =
                    if route.b < 0 || route.s < 0 then
                        Nothing

                    else
                        Just
                            (Jump route.b
                                route.s
                                (max route.s route.last)
                                (if route.h > 0 then
                                    Just route.h

                                 else
                                    Nothing
                                )
                            )
            in
            openPage route.p
                jump
                { model
                    | tab =
                        case route.from of
                            "highlights" ->
                                Highlights

                            "library" ->
                                Library

                            _ ->
                                model.tab
                }

        "highlights" ->
            show Highlights "" model

        _ ->
            show Library route.q model
