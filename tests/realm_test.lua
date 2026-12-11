-- Run with: lua tests/realm_test.lua  (from the repo root)
-- stevio-ui/Core/Realm.lua: the own realm when the client answers GetRealmName() with
-- "" (#93, since build 71037).
local check, loadAddonFile, fake = dofile("tests/helpers.lua")

local SECRET = fake.Secret("Die Aldor")
local realmName, normalizedName, playerGUID = "Die Aldor", "DieAldor", "Player-1234-0ABC"
_G.issecretvalue = fake.IsSecret
_G.GetRealmName = function()
	return realmName
end
_G.GetNormalizedRealmName = function()
	return normalizedName
end
_G.UnitGUID = function(unit)
	return unit == "player" and playerGUID or nil
end
_G.StevioUIRealms = nil
local ns = loadAddonFile("stevio-ui/Core/Realm.lua")

check(ns.ServerID("Player-1234-0ABC") == "1234", "server from a GUID")
check(ns.ServerID("Creature-0-1-2-3-4") == nil and ns.ServerID(nil) == nil, "no server")
check(ns.ServerID(SECRET) == nil, "secret GUID")
check(ns.NormalizeRealm(" Die Aldor ") == "DieAldor" and ns.NormalizeRealm("") == nil, "normalized")

-- Before build 71037 the client answers, and that is remembered.
check(ns.OwnRealm() == "DieAldor", "realm from the client")
check(StevioUIRealms.characters["Player-1234-0ABC"] == "DieAldor", "character remembered")
check(StevioUIRealms.servers["1234"] == "DieAldor", "server remembered")

-- The normalized name alone failing falls back to GetRealmName().
normalizedName = ""
check(ns.OwnRealm() == "DieAldor", "GetRealmName() when the normalized name is empty")

-- An empty realm is no answer, never a realm.
realmName = ""
check(ns.OwnRealm() == "DieAldor", "last seen realm of this character")
realmName, normalizedName = SECRET, SECRET
check(ns.OwnRealm() == "DieAldor", "secret answers count as none")
realmName, normalizedName = "", ""

-- A new character on a known server takes the server's realm.
playerGUID = "Player-1234-0DEF"
check(ns.OwnRealm() == "DieAldor", "realm from the server ID")

-- A server learned from another player's GUID.
ns.LearnRealm("Player-55-0AAA", "Blackhand")
check(
	StevioUIRealms.servers["55"] == "Blackhand" and StevioUIRealms.characters["Player-55-0AAA"] == nil,
	"other players teach servers only"
)
playerGUID = "Player-55-0BBB"
check(ns.OwnRealm() == "Blackhand", "server learned from someone else")
ns.LearnRealm("Player-56-0AAA", "")
check(StevioUIRealms.servers["56"] == nil, "empty realms aren't learned")

-- Nothing known: no realm.
playerGUID = "Player-99-0CCC"
check(ns.OwnRealm() == nil, "unknown realm")
playerGUID = nil
check(ns.OwnRealm() == nil, "no GUID yet")

-- The client answering again wins over what was remembered.
playerGUID, realmName, normalizedName = "Player-1234-0ABC", "Thrall", "Thrall"
check(ns.OwnRealm() == "Thrall", "a moved character")
check(StevioUIRealms.characters["Player-1234-0ABC"] == "Thrall", "move remembered")

print("realm tests passed")
