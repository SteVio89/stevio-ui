local _, ns = ...

-- The realm you play on. Since build 71037 GetRealmName() answers "" (#93);
-- GetNormalizedRealmName() is read first and may break the same way. Taken as
-- a realm, "" would make every player of your own realm someone else. So an
-- empty answer counts as none, and the realm comes from what was seen before:
--   1. the realm this character was last seen on,
--   2. the realm of the server in the character's GUID ("Player-<server>-<id>"),
--      learned from any character on it, yours or another player's.
-- Nil when none of that knows it; callers then leave names as they come.
-- Kept account wide in StevioUIRealms = { characters = { [guid] = realm },
-- servers = { [serverID] = realm } }.

-- "Die Aldor" -> "DieAldor", as GetNormalizedRealmName() and the player
-- database (Store.NormalizeName) spell it. Nil for no answer.
local function Normalize(realm)
	if type(realm) ~= "string" or issecretvalue(realm) then
		return nil
	end
	realm = realm:gsub("[%s%-%(%)]", "")
	return realm ~= "" and realm or nil
end
ns.NormalizeRealm = Normalize

-- "Player-1234-0ABCDEF0" -> "1234"; nil for other or secret GUIDs.
function ns.ServerID(guid)
	if type(guid) ~= "string" or issecretvalue(guid) then
		return nil
	end
	return guid:match("^Player%-(%d+)%-")
end

local function Saved()
	local saved = StevioUIRealms
	if type(saved) ~= "table" then
		saved = {}
		StevioUIRealms = saved
	end
	saved.characters = saved.characters or {}
	saved.servers = saved.servers or {}
	return saved
end

-- Remembers `realm` for the server in `guid` (any player's), and for the
-- character itself when `own` is set.
function ns.LearnRealm(guid, realm, own)
	realm = Normalize(realm)
	local server = ns.ServerID(guid)
	if not realm or not server then
		return
	end
	local saved = Saved()
	saved.servers[server] = realm
	if own then
		saved.characters[guid] = realm
	end
end

function ns.OwnRealm()
	local guid = UnitGUID("player")
	local realm = Normalize(GetNormalizedRealmName()) or Normalize(GetRealmName())
	if realm then
		ns.LearnRealm(guid, realm, true)
		return realm
	end
	local server = ns.ServerID(guid)
	if not server then
		return nil
	end
	local saved = Saved()
	return saved.characters[guid] or saved.servers[server]
end
