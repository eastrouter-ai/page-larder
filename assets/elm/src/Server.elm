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
                    Decode.decodeValue (Decode.field "again" Decode.bool) payload == Ok True
            in
            { model
                | saving = Nothing
                , address = ""
                , saveProblem = ""
                , over = False
                , fresh = id
                , again =
                    if again then
                        id

                    else
                        Nothing
            }

        "page:save:error" ->
            let
                helps =
                    Decode.decodeValue (Decode.field "paste" Decode.bool) payload == Ok True
            in
            { model | saving = Nothing, saveProblem = problem, pasteHelps = helps, pasting = model.pasting || helps }

        "page:paste:ok" ->
            let
                id =
                    Decode.decodeValue (Decode.field "id" Decode.int) payload |> Result.toMaybe

                again =
                    Decode.decodeValue (Decode.field "again" Decode.bool) payload == Ok True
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
                    , fresh = id
                    , again =
                        if again then
                            id

                        else
                            Nothing
                }

            else
                model

        "page:paste:error" ->
            { model | pasteProblem = problem }

        "search:error" ->
            { model | results = Nothing, searchProblem = problem }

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
