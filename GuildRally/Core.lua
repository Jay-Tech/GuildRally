local ADDON, ns = ...

ns.version = "0.1.2"
ns.ICON = "Interface\\AddOns\\GuildRally\\Icon.tga"

-- Events ---------------------------------------------------------------------
local frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		fn(...)
	end
end)

-- Internal "something changed" signal for the windows. Coalesced to one refresh per frame.
local listeners, refreshQueued = {}, false
function ns.OnChanged(fn)
	table.insert(listeners, fn)
end
function ns.Changed()
	if refreshQueued then
		return
	end
	refreshQueued = true
	C_Timer.After(0, function()
		refreshQueued = false
		for _, fn in ipairs(listeners) do
			fn()
		end
	end)
end

-- Small helpers --------------------------------------------------------------
function ns.Now()
	return GetServerTime()
end

-- During restricted fights the client hands addons "secret" values that can't be compared.
function ns.Usable(value)
	return value ~= nil and not (issecretvalue and issecretvalue(value))
end

function ns.Print(text)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33bbffGuild Rally:|r " .. text)
end

function ns.Atlas(atlas, size)
	return ("|A:%s:%d:%d|a"):format(atlas, size or 16, size or 16)
end

function ns.ClassColored(name, class)
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class or ""]
	if color and color.colorStr then
		return ("|c%s%s|r"):format(color.colorStr, name)
	end
	return name
end

function ns.ShortGUID(guid)
	return ns.Usable(guid) and guid:match("^Player%-(%d+%-%x+)$") or nil
end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function ns.To36(n)
	n = math.floor(n)
	local out = ""
	repeat
		local d = n % 36
		out = DIGITS:sub(d + 1, d + 1) .. out
		n = (n - d) / 36
	until n == 0
	return out
end
function ns.From36(s)
	return s and s:match("^%w+$") and #s <= 8 and tonumber(s, 36) or nil
end

-- Player and guild roster ----------------------------------------------------
ns.me = {}        -- guid, name, class, level
ns.roster = {}    -- short guid -> { full, name, class, level, online }

function ns.UpdateMe()
	local me = ns.me
	me.guid = me.guid or ns.ShortGUID(UnitGUID("player"))
	if not me.name then
		local name = UnitName("player")
		me.name = ns.Usable(name) and name or nil
	end
	me.class = me.class or select(2, UnitClass("player"))
	local level = UnitLevel("player")
	if ns.Usable(level) then
		me.level = level
	end
end

local function ReadRoster()
	if not IsInGuild() then
		wipe(ns.roster)
		return
	end
	local fresh, count = {}, 0
	for i = 1, (GetNumGuildMembers()) or 0 do
		local full, _, _, level, _, _, _, _, online, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
		local short = ns.ShortGUID(guid)
		if short and ns.Usable(full) then
			fresh[short] = {
				guid = short, full = full, name = full:match("^[^%-]+") or full,
				class = class, level = level, online = online and true or false,
			}
			count = count + 1
		end
	end
	if count > 0 then
		ns.roster = fresh
	end
end

function ns.IsOnline(guid)
	return guid == ns.me.guid or (ns.roster[guid] and ns.roster[guid].online) or false
end

-- Is this addon-message sender the player on this client?
function ns.IsMe(sender)
	local own = ns.roster[ns.me.guid]
	if own and sender:find("-", 1, true) and own.full:find("-", 1, true) then
		return sender == own.full
	end
	return (sender:match("^[^%-]+")) == ns.me.name
end

-- Start-up -------------------------------------------------------------------
local DEFAULTS = { notify = true, onlyMyLevel = false, sound = true, remind = true, minimap = true, angle = 205 }

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON then
		return
	end
	GuildRallyDB = type(GuildRallyDB) == "table" and GuildRallyDB or {}
	local db = GuildRallyDB
	db.guilds = type(db.guilds) == "table" and db.guilds or {}
	db.settings = type(db.settings) == "table" and db.settings or {}
	for key, value in pairs(DEFAULTS) do
		if db.settings[key] == nil then
			db.settings[key] = value
		end
	end
	ns.db = db
	ns.settings = db.settings
end)

ns.runs = {}      -- run id -> run, for the current guild

local function SelectGuild()
	local guild = IsInGuild() and GetGuildInfo("player") or nil
	if IsInGuild() and not ns.Usable(guild) then
		return -- not known yet; the next roster update tries again
	end
	local key = guild and (guild .. "-" .. (GetNormalizedRealmName() or "")) or nil
	if key == ns.guildKey then
		return
	end
	ns.guildKey, ns.guildName = key, guild
	if key then
		ns.db.guilds[key] = ns.db.guilds[key] or { runs = {} }
		ns.runs = ns.db.guilds[key].runs
		ns.Store.Prune()
		ns.Comm.Start()
	else
		ns.runs = {}
		ns.Comm.Stop()
	end
	ns.Changed()
end

ns.On("PLAYER_LOGIN", function()
	ns.UpdateMe()
	C_ChatInfo.RegisterAddonMessagePrefix(ns.Comm.PREFIX)
	ns.Minimap.Create()
	if IsInGuild() then
		C_GuildInfo.GuildRoster()
	end
	SelectGuild()
	C_Timer.NewTicker(30, function()
		ns.Store.Prune()
		ns.Actions.Remind()
		ns.Changed() -- keeps "in 25 min" texts current
	end)
end)

ns.On("GUILD_ROSTER_UPDATE", function()
	ns.UpdateMe()
	ReadRoster()
	SelectGuild()
	ns.Changed()
end)
ns.On("PLAYER_GUILD_UPDATE", function(unit)
	if unit == nil or unit == "player" then
		ReadRoster()
		SelectGuild()
	end
end)
ns.On("PLAYER_LEVEL_UP", function(level)
	ns.me.level = level
	ns.Changed()
end)
