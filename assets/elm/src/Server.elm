module Server exposing (changeChosen, changed, message)

{-| What the server's news changes in the page.
-}

import Channel exposing (Event)
import Data exposing (..)
import Dict
import Json.Decode as Decode exposing (Value)
import Records
import State exposing (..)


{-| What the server sends that asks nothing of the browser.
-}
changed : Event -> Model -> Model
changed { name, payload } model =
    let
        get decoder apply =
            Decode.decodeValue decoder payload |> Result.map apply |> Result.withDefault model

        sent field decoder =
            Decode.decodeValue (Decode.at [ "connection:sent", field ] decoder) payload

        inReader change =
            { model | open = Maybe.map change model.open }

        problem =
            message payload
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
                    closeGone (dropGoneTag { model | pages = pages, highlights = highlights, prefs = prefs, saving = Nothing })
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
            get (Decode.field "id" Decode.int)
                (\id ->
                    let
                        without =
                            { model | highlights = Records.drop id model.highlights }
                    in
                    -- The one that is being changed here was removed elsewhere. What was typed stays.
                    if Maybe.andThen (.pick >> .chosen) model.open |> Maybe.andThen .existing |> (==) (Just id) then
                        let
                            next =
                                changeChosen (\chosen -> { chosen | existing = Nothing, asked = False }) without
                        in
                        { next
                            | open = Maybe.map (\o -> { o | problem = "This highlight is gone. It was removed, perhaps in another window." }) next.open
                            , remarkDrafts =
                                case ( model.open, Maybe.andThen (.pick >> .chosen) next.open, Dict.get (String.fromInt id) model.remarkDrafts ) of
                                    ( Just open, Just chosen, Just typed ) ->
                                        Dict.insert (draftKey open.id chosen) typed model.remarkDrafts

                                    _ ->
                                        model.remarkDrafts
                        }

                    else
                        without
                )

        "prefs:saved" ->
            get prefsDecoder (\prefs -> { model | prefs = prefs })

        "page:save:ok" ->
            let
                id =
                    Decode.decodeValue (Decode.field "id" Decode.int) payload |> Result.toMaybe

                again =
                    againFrom payload
            in
            { model
                | saving = Nothing
                , address = ""
                , saveProblem = ""
                , told = False
                , fresh =
                    if again == Nothing then
                        id

                    else
                        Nothing
                , again = again
            }
                |> speak (again /= Nothing)

        "page:save:error" ->
            let
                helps =
                    Decode.decodeValue (Decode.field "paste" Decode.bool) payload == Ok True
            in
            speak True { model | saving = Nothing, saveProblem = problem, told = False, pasteHelps = helps, pasting = model.pasting || helps }

        "page:paste:ok" ->
            let
                id =
                    Decode.decodeValue (Decode.field "id" Decode.int) payload |> Result.toMaybe

                again =
                    againFrom payload
            in
            if sent "text" Decode.string == Ok model.body then
                { model
                    | title = ""
                    , body = ""
                    , pasting = False
                    , pasteProblem = ""
                    , saveProblem = ""
                    , shelf = All
                    , tag = ""
                    , fresh =
                        if again == Nothing then
                            id

                        else
                            Nothing
                    , again = again
                    , told = False
                }

            else
                model

        -- The form opens again with the reason, also if it was closed before the answer came.
        "page:paste:error" ->
            speak True { model | pasteProblem = problem, pasting = True, told = False }

        "search:error" ->
            -- The reason stands below the search field, which may not be open: after loading a search's address.
            { model | results = Nothing, searchProblem = problem, tool = SearchTool }

        "page:tags:ok" ->
            case sent "id" Decode.int of
                Ok id ->
                    let
                        typedSince =
                            Maybe.map2 (/=) (Dict.get id model.tagDrafts) (Result.toMaybe (sent "tags" Decode.string))
                                == Just True
                    in
                    if typedSince then
                        model

                    else
                        { model
                            | tagDrafts = Dict.remove id model.tagDrafts
                            , open = Maybe.map (\o -> { o | tagsSaved = o.id == id }) model.open
                        }

                Err _ ->
                    model

        "page:progress:error" ->
            model

        _ ->
            if String.endsWith ":error" name then
                case model.open of
                    Just _ ->
                        inReader (\open -> { open | problem = problem })

                    Nothing ->
                        { model | notice = problem }

            else
                model


dropResult : Int -> Found -> Found
dropResult id found =
    let
        kept =
            Records.drop id found.results
    in
    { found | results = kept, total = found.total - (List.length found.results - List.length kept) }


{-| The page that was there already, and whether it was in the archive.
-}
againFrom : Value -> Maybe ( Int, Bool )
againFrom payload =
    Decode.decodeValue
        (Decode.map3 (\a b c -> ( a, b, c ))
            (Decode.field "again" Decode.bool)
            (Decode.field "id" Decode.int)
            (Decode.oneOf [ Decode.field "archived" Decode.bool, Decode.succeed False ])
        )
        payload
        |> Result.toMaybe
        |> Maybe.andThen
            (\( again, id, archived ) ->
                if again then
                    Just ( id, archived )

                else
                    Nothing
            )


{-| "Save a page" opens by itself when there is something to say, unless something else is open.
-}
speak : Bool -> Model -> Model
speak something model =
    -- The empty library has the field open anyway, and it is closed again once the first page is there.
    if something && not (List.isEmpty model.pages) && model.tool == NoTool && model.results == Nothing then
        { model | tool = SaveTool }

    else
        model


{-| A tag that no page has any more can't stay chosen: there would be no button to leave it.
-}
dropGoneTag : Model -> Model
dropGoneTag model =
    let
        next =
            if model.tool == TagsTool && List.all (.tags >> List.isEmpty) model.pages then
                { model | tool = NoTool }

            else
                model
    in
    if List.any (\saved -> List.member model.tag saved.tags) model.pages then
        next

    else
        { next | tag = "" }


closeGone : Model -> Model
closeGone model =
    case model.open of
        Just open ->
            if find open.id model == Nothing then
                { model | open = Nothing, notice = "This page is gone. It was deleted, perhaps in another window." }

            else
                model

        Nothing ->
            model



changeChosen : (Selection -> Selection) -> Model -> Model
changeChosen change model =
    let
        inPick pick =
            { pick | chosen = Maybe.map change pick.chosen }
    in
    { model | open = Maybe.map (\open -> { open | pick = inPick open.pick }) model.open }


{-| Why something was refused, from the payload of an event "<name>:error".
-}
message : Value -> String
message payload =
    Decode.decodeValue (Decode.field "message" Decode.string) payload
        |> Result.withDefault "That did not work. Try again."
