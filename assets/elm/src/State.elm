module State exposing (..)

{-| What the page holds, and what can happen to it. `Page` changes it, `Library` and `ReaderPage` draw it.
-}

import Channel exposing (Event)
import Data exposing (..)
import Dict exposing (Dict)
import Place exposing (Place)
import Reader
import Records


type Tab
    = Library
    | Highlights


type Shelf
    = All
    | Unread
    | Favourites
    | Archive


{-| What is open below the shelves.
-}
type Tool
    = NoTool
    | SaveTool
    | SearchTool
    | TagsTool


{-| Chosen sentences of one block: `first` to `last`, as numbers in the block. `anchor` was pressed first. `existing` is
the highlight that is being changed.
-}
type alias Selection =
    { block : Int, first : Int, last : Int, anchor : Int, existing : Maybe Int, asked : Bool }


{-| What marking looks like in the text. `cursor` is the sentence that Tab reaches.
-}
type alias Pick =
    { marking : Bool, cursor : Int, chosen : Maybe Selection, brushed : Int }


{-| A found sentence or a highlight that was opened.
-}
type alias Jump =
    { block : Int, first : Int, last : Int, highlight : Maybe Int }


type alias Open =
    { id : Int
    , text : Maybe Reader.Text

    -- The text takes a while: show the sentence that is here already.
    , slow : Bool
    , jump : Maybe Jump
    , place : Place

    -- The place as the server has it.
    , sent : Int
    , pick : Pick

    -- The sentences whose words are apart, because they travel.
    , travels : ( Int, Int )
    , arriving : Bool
    , asked : Bool
    , tagsSaved : Bool
    , problem : String
    , rests : Int
    }


type alias Model =
    { pages : List Saved
    , highlights : List Highlight
    , prefs : Prefs
    , tab : Tab
    , shelf : Shelf
    , tag : String

    -- Pages that left the shelf by a press. They stay until another shelf or tag is chosen.
    , kept : List Int

    -- The page whose place is shown large. It stays while the library is open.
    , big : Maybe Int
    , more : Maybe Int
    , address : String
    , saving : Maybe String
    , saveProblem : String
    , pasteHelps : Bool
    -- The page whose address was saved again, and whether it was in the archive.
    , again : Maybe ( Int, Bool )
    , fresh : Maybe Int
    -- The address field is out of sight, and the line that says so was closed.
    , over : Bool
    , told : Bool
    , tool : Tool
    , pasting : Bool
    , title : String
    , body : String
    , pasteProblem : String
    , query : String
    , results : Maybe Found
    , searchProblem : String
    , open : Maybe Open

    -- The text that stays in sight until the next one is here.
    , before : Maybe Open

    -- Texts that were left through the sentence at their end, until the library is seen again.
    , passed : List Int
    , notice : String
    , look : Bool
    , tagDrafts : Dict Int String
    , remarkDrafts : Dict String String
    }


type Msg
    = Received Event
    | Went Tab
    | ShelfChosen Shelf
    | TagChosen String
    | ShowAll
    | MoreToggled Int
    | AddressTyped String
    | AddressSubmitted
    | GoToAddress
    | AddressNamed
    | OverClosed
    | ToolPressed Tool
    | NextPressed Int
    | PasteOpened
    | PasteClosed
    | TitleTyped String
    | BodyTyped String
    | PasteSubmitted
    | QueryTyped String
    | SearchSubmitted
    | SearchCleared
    | Opened Int (Maybe Jump)
    | Slow Int
    | Arrived Int
    | Rested Int Int
    | LookAgain
    | BackPressed
    | ReadOn
    | GoToPlace
    | LookToggled
    | Flagged Int String Bool
    | TagsTyped String
    | TagsSubmitted
    | DeleteAsked Bool
    | Deleted Int
    | ProblemClosed
    | MarkingToggled Bool
    | Picked Int
    | Moved Int
    | NoteTyped String
    | SelectionSaved
    | SelectionDropped
    | RemoveAsked Bool
    | Removed Int
    | SizeChosen String
    | WidthChosen String
    | Export
    | Ignored


find : Int -> Model -> Maybe Saved
find id model =
    List.head (List.filter (\saved -> saved.id == id) model.pages)


highlightsOf : Int -> List Highlight -> List Highlight
highlightsOf id highlights =
    highlights
        |> List.filter (\highlight -> highlight.savedId == id)
        |> List.sortBy (\highlight -> ( highlight.block, highlight.first ))


changePage : Saved -> Model -> Model
changePage saved model =
    { model | pages = Records.put saved model.pages }


{-| What a remark that is being typed belongs to. A new highlight is told by the sentence chosen first.
-}
draftKey : Int -> Selection -> String
draftKey page selection =
    case selection.existing of
        Just id ->
            String.fromInt id

        Nothing ->
            String.join "-" (List.map String.fromInt [ page, selection.block, selection.anchor ])
