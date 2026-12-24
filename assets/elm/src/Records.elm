module Records exposing (drop, put)

{-| Lists of records with an `id`, as the server sends them.
-}


{-| A new or changed record: in the place of the old one, or at the end.
-}
put : { a | id : comparable } -> List { a | id : comparable } -> List { a | id : comparable }
put new records =
    if List.any (\old -> old.id == new.id) records then
        List.map
            (\old ->
                if old.id == new.id then
                    new

                else
                    old
            )
            records

    else
        records ++ [ new ]


drop : comparable -> List { a | id : comparable } -> List { a | id : comparable }
drop id =
    List.filter (\record -> record.id /= id)
