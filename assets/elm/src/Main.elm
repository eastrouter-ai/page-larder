module Main exposing (Model, Msg(..), Step(..), init, main, step, update, view)

{-| Keeps the connection and says when it is lost. What the page shows and does is in `Page`.
-}

import Browser
import Channel exposing (Event)
import Html exposing (Html, div)
import Html.Attributes exposing (attribute, class)
import Page


type alias Model =
    { connection : Connection
    , page : Maybe Page.Model
    }


type Connection
    = Connecting
    | Open
    | Lost


type Msg
    = Received Event
    | PageMsg Page.Msg


init : Model
init =
    { connection = Connecting, page = Nothing }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Received event ->
            let
                connected =
                    { model | connection = connectionAfter event.name model.connection }
            in
            case step event.name model.page of
                Start ->
                    Page.init event.payload |> withPage connected

                Tell ->
                    toPage (Page.received event) connected

                Skip ->
                    ( connected, Cmd.none )

        PageMsg pageMsg ->
            toPage pageMsg model


connectionAfter : String -> Connection -> Connection
connectionAfter name connection =
    case name of
        "connection:joined" ->
            Open

        "connection:lost" ->
            Lost

        _ ->
            connection


type Step
    = Start
    | Tell
    | Skip


{-| What an event means for the page. Only the first join starts it: starting it over would throw away unsaved text.
-}
step : String -> Maybe page -> Step
step name page =
    case ( page, name ) of
        ( Just _, _ ) ->
            Tell

        ( Nothing, "connection:joined" ) ->
            Start

        ( Nothing, _ ) ->
            Skip


toPage : Page.Msg -> Model -> ( Model, Cmd Msg )
toPage msg model =
    case model.page of
        Just page ->
            Page.update msg page |> withPage model

        Nothing ->
            ( model, Cmd.none )


withPage : Model -> ( Page.Model, Cmd Page.Msg ) -> ( Model, Cmd Msg )
withPage model ( page, cmd ) =
    ( { model | page = Just page }, Cmd.map PageMsg cmd )


view : Model -> Html Msg
view model =
    div
        [ attribute "data-connection"
            (if model.connection == Open then
                "open"

             else
                "lost"
            )
        ]
        [ case model.page of
            Just page ->
                Html.map PageMsg (Page.view (model.connection == Lost) page)

            Nothing ->
                -- Before the first join nothing can have been typed.
                div [ class "connection", attribute "role" "status" ]
                    (if model.connection == Lost then
                        [ Page.lostNotice " Trying again by itself." ]

                     else
                        []
                    )
        ]


main : Program () Model Msg
main =
    Browser.element
        { init = \_ -> ( init, Cmd.none )
        , update = update
        , view = view
        , subscriptions = \_ -> Channel.events Received
        }
