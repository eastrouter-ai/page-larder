module MainTest exposing (suite)

import Expect
import Html.Attributes exposing (attribute)
import Json.Encode as Encode
import Main exposing (Model, Step(..))
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector


suite : Test
suite =
    describe "Main"
        [ connectionTests, stepTests ]


stepTests : Test
stepTests =
    describe "What an event means for the page"
        [ test "the first join starts it" <|
            \_ -> Main.step "connection:joined" Nothing |> Expect.equal Start
        , test "a later join does not start it over, so unsaved text stays" <|
            \_ -> Main.step "connection:joined" (Just "a page") |> Expect.equal Tell
        , test "other events go to a page that has started" <|
            \_ -> Main.step "anything" (Just "a page") |> Expect.equal Tell
        , test "other events before that are skipped" <|
            \_ -> Main.step "anything" Nothing |> Expect.equal Skip
        ]


connectionTests : Test
connectionTests =
    describe "The connection"
        [ test "is not open before the channel is joined, and nothing is said about it" <|
            \_ -> Expect.all [ connection "lost", notice "" ] Main.init
        , test "is reported when lost before the first join" <|
            \_ -> Main.init |> event "connection:lost" |> notice "Connection lost."
        , test "is open once joined" <|
            \_ -> Main.init |> event "connection:joined" |> Expect.all [ connection "open", notice "" ]
        , test "is reported when lost" <|
            \_ ->
                Main.init
                    |> event "connection:joined"
                    |> event "connection:lost"
                    |> Expect.all [ connection "lost", notice "Connection lost." ]
        , test "is open again after the next join" <|
            \_ ->
                Main.init
                    |> event "connection:joined"
                    |> event "connection:lost"
                    |> event "connection:joined"
                    |> Expect.all [ connection "open", notice "" ]
        ]


event : String -> Model -> Model
event name model =
    Tuple.first (Main.update (Main.Received { name = name, payload = Encode.object [] }) model)


connection : String -> Model -> Expect.Expectation
connection state model =
    Query.fromHtml (Main.view model)
        |> Query.has [ Selector.attribute (attribute "data-connection" state) ]


notice : String -> Model -> Expect.Expectation
notice message model =
    Query.fromHtml (Main.view model)
        |> Query.find [ Selector.class "connection", Selector.attribute (attribute "role" "status") ]
        |> (if message == "" then
                Query.children [] >> Query.count (Expect.equal 0)

            else
                Query.has [ Selector.text message ]
           )
