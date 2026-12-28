local _, ns = ...

-- Level ranges are the in-game Looking for Group ranges in WoW Forever 1.60.1.
-- "key" is what gets sent between players: never change or reuse one.
-- To add a dungeon, add a line. tank/healer/dps default to 1/1/3.
ns.DUNGEONS = {
	{ key = "RFC",  name = "Ragefire Chasm",               min = 13, max = 18 },
	{ key = "HOT",  name = "Hall of Thanes",               min = 13, max = 20 },
	{ key = "ROL",  name = "Ruins of Lordaeron",           min = 15, max = 22 },
	{ key = "WC",   name = "Wailing Caverns",              min = 15, max = 24 },
	{ key = "DM",   name = "The Deadmines",                min = 17, max = 26 },
	{ key = "SFK",  name = "Shadowfang Keep",              min = 20, max = 30 },
	{ key = "BFD",  name = "Blackfathom Deeps",            min = 24, max = 32 },
	{ key = "STK",  name = "The Stockade",                 min = 25, max = 29 },
	{ key = "EXC",  name = "Excavation Site: Wetlands",    min = 26, max = 33 },
	{ key = "DAL",  name = "City of Dalaran",              min = 28, max = 35 },
	{ key = "RFK",  name = "Razorfen Kraul",               min = 29, max = 38 },
	{ key = "GNO",  name = "Gnomeregan",                   min = 29, max = 38 },
	{ key = "SMG",  name = "Scarlet Monastery: Graveyard", min = 30, max = 38 },
	{ key = "SML",  name = "Scarlet Monastery: Library",   min = 33, max = 41 },
	{ key = "TDC",  name = "The Drowned City",             min = 35, max = 42 },
	{ key = "SMA",  name = "Scarlet Monastery: Armory",    min = 36, max = 44 },
	{ key = "RFD",  name = "Razorfen Downs",               min = 37, max = 46 },
	{ key = "SMC",  name = "Scarlet Monastery: Cathedral", min = 38, max = 46 },
	{ key = "KRO",  name = "Krol'dok Stronghold",          min = 40, max = 47 },
	{ key = "ULD",  name = "Uldaman",                      min = 41, max = 51 },
	{ key = "ZF",   name = "Zul'Farrak",                   min = 44, max = 54 },
	{ key = "MAR",  name = "Maraudon",                     min = 46, max = 55 },
	{ key = "ALC",  name = "Alcaz Prison",                 min = 48, max = 55 },
	{ key = "ST",   name = "Sunken Temple",                min = 50, max = 60 },
	{ key = "BRD",  name = "Blackrock Depths",             min = 52, max = 60 },
	{ key = "DME",  name = "Dire Maul: East",              min = 54, max = 60 },
	{ key = "LBRS", name = "Lower Blackrock Spire",        min = 55, max = 60 },
	{ key = "BMH",  name = "Blackmaw Hold",                min = 55, max = 60 },
	{ key = "DMW",  name = "Dire Maul: West",              min = 56, max = 60 },
	{ key = "DMN",  name = "Dire Maul: North",             min = 56, max = 60 },
	{ key = "SHT",  name = "The Shaper's Terrace",         min = 58, max = 60 },
	{ key = "STM",  name = "Stratholme: Main Gate",        min = 58, max = 60 },
	{ key = "STS",  name = "Stratholme: Service Gate",     min = 58, max = 60 },
	{ key = "SCH",  name = "Scholomance",                  min = 58, max = 60 },
	{ key = "UBRS", name = "Upper Blackrock Spire",        min = 59, max = 60, tank = 2, healer = 3, dps = 5 },
}

ns.QUEST = "QUEST" -- the "dungeon" of a quest group; the quest itself is in questID/questLevel/questName
ns.EVENT = "EVENT" -- the "dungeon" of a guild event; its name is in questName

ns.DUNGEON = {}
for _, d in ipairs(ns.DUNGEONS) do
	ns.DUNGEON[d.key] = d
end

ns.BRACKETS = {
	{ "Levels 13-29", 13, 29 },
	{ "Levels 30-45", 30, 45 },
	{ "Levels 46-60", 46, 60 },
}

-- Wire codes: one letter, never change them.
-- "A" (any role) is used by quest groups that don't care who does what.
ns.ROLES = { "T", "H", "D" }
ns.SLOT_ROLES = { "T", "H", "D", "A" }
ns.ROLE = {
	T = { name = "Tank",   plural = "tanks",   field = "tank",   atlas = "groupfinder-icon-role-micro-tank", big = "groupfinder-icon-role-large-tank" },
	H = { name = "Healer", plural = "healers", field = "healer", atlas = "groupfinder-icon-role-micro-heal", big = "groupfinder-icon-role-large-heal" },
	D = { name = "DPS",    plural = "DPS",     field = "dps",    atlas = "groupfinder-icon-role-micro-dps",  big = "groupfinder-icon-role-large-dps" },
	A = { name = "any role", plural = "players", field = "any", atlas = "socialqueuing-icon-group" },
}
ns.MAX_GROUP = 40 -- the largest raid the game allows

ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ns.CLASS_CODE = {}
for i, class in ipairs(ns.CLASSES) do
	ns.CLASS_CODE[class] = i
end

-- Which roles each class can sign up for. If your guild runs, say, shaman tanks, edit this.
ns.CLASS_ROLES = {
	WARRIOR = { T = true, D = true },
	PALADIN = { T = true, H = true, D = true },
	DRUID   = { T = true, H = true, D = true },
	PRIEST  = { H = true, D = true },
	SHAMAN  = { H = true, D = true },
	HUNTER  = { D = true },
	ROGUE   = { D = true },
	MAGE    = { D = true },
	WARLOCK = { D = true },
}

function ns.CanPlay(class, role)
	local roles = ns.CLASS_ROLES[class or ""]
	return role == "A" or not roles or roles[role] == true
end
