-- Keep membership history when guests leave and another guest takes the slot.
ALTER TABLE match_players DROP CONSTRAINT match_players_match_id_role_key;
