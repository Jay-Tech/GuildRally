local _, ns = ...

-- Every client keeps its own copy of the board. Copies are merged so that the order in which
-- messages arrive doesn't matter:
--   * a run is owned by the player who requested it; the higher revision wins
--   * a sign-up is one record per player and run; the newer timestamp wins
-- Cancelled runs and people who left stay as records until the run expires, so an old copy
-- can't bring them back.
local Store = {}
ns.Store = Store

local KEEP_SECONDS = 2 * 3600        -- a run disappears this long after its start
local MAX_AHEAD = 15 * 86400
local CLOCK_SLACK = 300
local MAX_RUNS = 100
local MAX_SIGNUPS = 200      -- per run, counting standby and people who left
Store.MAX_NOTE_BYTES = 80
Store.MAX_QUEST_BYTES = 60

function Store.CleanNote(note, limit)
	limit = limit or Store.MAX_NOTE_BYTES
	note = (note or ""):gsub("|", ""):gsub("%c", " ")
	note = strtrim(note)
	if #note > limit then
		note = note:sub(1, limit)
		-- don't leave half a UTF-8 character at the end
		note = note:gsub("[\192-\255][\128-\191]*$", function(tail)
			local lead = tail:byte()
			local want = lead >= 240 and 4 or lead >= 224 and 3 or 2
			return #tail == want and tail or ""
		end)
	end
	return note
end

function Store.CleanName(name)
	name = (name or ""):gsub("[|;,%s%c]", "")
	return name ~= "" and name:sub(1, 48) or "?"
end

function Store.NewID(guid, now)
	while ns.runs[guid .. "." .. ns.To36(now)] do
		now = now + 1
	end
	return guid .. "." .. ns.To36(now), now
end

-- The id carries the owner and the creation time.
function Store.ParseID(id)
	local leader, stamp = (id or ""):match("^(%d+%-%x+)%.(%w+)$")
	return leader, ns.From36(stamp)
end

function Store.StartsAt(run)
	return run.start > 0 and run.start or run.created
end

function Store.IsExpired(run, now)
	return Store.StartsAt(run) + KEEP_SECONDS <= (now or ns.Now())
end

function Store.Prune()
	local now, removed = ns.Now(), false
	for id, run in pairs(ns.runs) do
		if type(run) ~= "table" or not run.start or not run.created or not run.signups or not run.any or Store.IsExpired(run, now) then
			ns.runs[id] = nil
			removed = true
		end
	end
	if removed then
		ns.Changed()
	end
end

local function CountSlots(run)
	return run.tank + run.healer + run.dps + run.any
end
Store.CountSlots = CountSlots

-- Returns true if the incoming run is new or newer. "isNew" is true for a run not seen before.
function Store.MergeRun(incoming)
	local now = ns.Now()
	local leader, created = Store.ParseID(incoming.id)
	if not leader or not created or created > now + CLOCK_SLACK then
		return false
	end
	if incoming.status ~= "O" and incoming.status ~= "C" then
		return false
	end
	if incoming.start > 0 and (incoming.start > now + MAX_AHEAD or incoming.start < created - CLOCK_SLACK) then
		return false
	end
	if (incoming.dungeon == ns.QUEST or incoming.dungeon == ns.EVENT) and incoming.questName == "" then
		return false
	end
	local slots = CountSlots(incoming)
	if slots < 1 or slots > ns.MAX_GROUP then
		return false
	end
	incoming.leader, incoming.created = leader, created
	if Store.IsExpired(incoming, now) then
		return false
	end
	local known = ns.runs[incoming.id]
	if known and known.rev >= incoming.rev then
		return false
	end
	if not known then
		local count = 0
		for _ in pairs(ns.runs) do
			count = count + 1
		end
		if count >= MAX_RUNS then
			return false
		end
	end
	incoming.signups = known and known.signups or {}
	ns.runs[incoming.id] = incoming
	ns.Changed()
	return true, known == nil
end

local function Newer(a, b)
	if a.ts ~= b.ts then
		return a.ts > b.ts
	end
	return a.status .. a.role > b.status .. b.role
end

-- status: "Y" signed up, "L" left, "K" removed by the leader
-- Returns true and the previous record if the sign-up changed anything.
function Store.MergeSignup(run, guid, signup)
	if signup.ts > ns.Now() + CLOCK_SLACK then
		return false
	end
	local known = run.signups[guid]
	if known and not Newer(signup, known) then
		return false
	end
	if not known then
		local count = 0
		for _ in pairs(run.signups) do
			count = count + 1
		end
		if count >= MAX_SIGNUPS then
			return false
		end
	end
	run.signups[guid] = signup
	ns.Changed()
	return true, known
end

-- A number that is the same on two clients exactly when their sign-ups are the same.
local STATUS_VALUE = { Y = 1, L = 2, K = 3 }
local ROLE_VALUE = { T = 1, H = 2, D = 3, A = 4 }
function Store.Digest(run)
	local sum = 0
	for guid, s in pairs(run.signups) do
		local low = tonumber(guid:sub(-6), 16) or 0
		sum = (sum + low * 131 + (s.ts % 1000003) * 101 + STATUS_VALUE[s.status] * 7919 + ROLE_VALUE[s.role] * 104729) % 1000000007
	end
	return sum
end

function Store.BoardDigest()
	local sum, count = 0, 0
	for id, run in pairs(ns.runs) do
		if not Store.IsExpired(run) then
			local leader, created = Store.ParseID(id)
			sum = (sum + (tonumber(leader:sub(-6), 16) or 0) * 31 + (created % 1000003) * 57 + run.rev * 7907 + Store.Digest(run)) % 1000000007
			count = count + 1
		end
	end
	return count .. "/" .. sum
end

-- Who has a spot, who is on standby, what is missing. Spots go in sign-up order per role;
-- the leader always has one. When someone leaves, the next on standby moves up by itself.
function Store.Lineup(run)
	local signed = {}
	for guid, s in pairs(run.signups) do
		if s.status == "Y" then
			signed[#signed + 1] = { guid = guid, name = s.name, class = s.class, level = s.level, role = s.role, ts = s.ts }
		end
	end
	table.sort(signed, function(a, b)
		local la, lb = a.guid == run.leader, b.guid == run.leader
		if la ~= lb then
			return la
		end
		if a.ts ~= b.ts then
			return a.ts < b.ts
		end
		return a.guid < b.guid
	end)
	local out = { T = {}, H = {}, D = {}, A = {}, standby = {}, need = {}, filled = 0, total = CountSlots(run), missing = 0 }
	for _, s in ipairs(signed) do
		s.role = run.any > 0 and "A" or s.role
		if #out[s.role] < run[ns.ROLE[s.role].field] then
			table.insert(out[s.role], s)
			out.filled = out.filled + 1
		else
			table.insert(out.standby, s)
		end
	end
	for _, role in ipairs(ns.SLOT_ROLES) do
		out.need[role] = run[ns.ROLE[role].field] - #out[role]
		out.missing = out.missing + out.need[role]
	end
	return out
end

-- "1 tank, 2 DPS" or nil when full
function Store.NeedText(lineup)
	local parts = {}
	for _, role in ipairs(ns.SLOT_ROLES) do
		local n = lineup.need[role]
		if n > 0 then
			local info = ns.ROLE[role]
			if role == "A" then
				return n == 1 and "1 more player" or n .. " more players"
			end
			parts[#parts + 1] = ("%d %s"):format(n, n == 1 and (role == "D" and "DPS" or info.name:lower()) or info.plural)
		end
	end
	return #parts > 0 and table.concat(parts, ", ") or nil
end

function Store.IsQuest(run)
	return run.dungeon == ns.QUEST
end

function Store.IsEvent(run)
	return run.dungeon == ns.EVENT
end

function Store.Kind(run)
	return Store.IsQuest(run) and "quest" or Store.IsEvent(run) and "event" or "dungeon"
end

-- One sentence for chat. verb is "Need" or "Needs".
function Store.NeedSentence(run, verb)
	local lineup = Store.Lineup(run)
	if lineup.missing == 0 then
		return nil
	elseif Store.IsEvent(run) and run.any > 0 then
		return ("%d %s open."):format(lineup.missing, lineup.missing == 1 and "spot" or "spots")
	end
	return verb .. " " .. Store.NeedText(lineup) .. "."
end

function Store.Title(run)
	if Store.IsQuest(run) or Store.IsEvent(run) then
		return run.questName
	end
	local d = ns.DUNGEON[run.dungeon]
	return d and d.name or ("Unknown dungeon (" .. run.dungeon .. ")")
end

-- Lowest and highest sensible level, or nil if unknown.
function Store.Levels(run)
	if Store.IsQuest(run) then
		if run.questLevel > 0 then
			return math.max(1, run.questLevel - 4), run.questLevel + 8
		end
		return nil
	end
	local d = ns.DUNGEON[run.dungeon]
	if d then
		return d.min, d.max
	end
end

function Store.FitsLevel(run)
	if Store.IsQuest(run) and run.questID > 0 and C_QuestLog.IsOnQuest(run.questID) then
		return true
	end
	local low, high = Store.Levels(run)
	local level = ns.me.level
	return not low or not level or (level >= low and level <= high)
end

function Store.WhenText(run)
	local start, now = run.start, ns.Now()
	if start == 0 then
		return "Now"
	end
	local left = start - now
	if left <= 0 then
		return "Started"
	elseif left < 3600 then
		return ("In %d min"):format(math.ceil(left / 60))
	end
	local clock = ns.ClockText(start)
	if date("%Y%m%d", start) == date("%Y%m%d", now) then
		return "Today " .. clock
	end
	return date("%a %b ", start) .. tonumber(date("%d", start)) .. ", " .. clock
end

function ns.ClockText(stamp)
	if C_CVar.GetCVarBool("timeMgrUseMilitaryTime") then
		return date("%H:%M", stamp)
	end
	return (date("%I:%M %p", stamp):gsub("^0", ""))
end

-- Open runs, soonest first.
-- kind: nil for everything, "dungeon", "quest" or "event"
function Store.List(onlyMyLevel, kind)
	local list = {}
	for _, run in pairs(ns.runs) do
		if run.status == "O" and not Store.IsExpired(run) and (not kind or kind == Store.Kind(run)) then
			local mine = run.signups[ns.me.guid]
			if not onlyMyLevel or Store.FitsLevel(run) or (mine and mine.status == "Y") then
				list[#list + 1] = run
			end
		end
	end
	table.sort(list, function(a, b)
		local sa, sb = Store.StartsAt(a), Store.StartsAt(b)
		if sa ~= sb then
			return sa < sb
		end
		return a.id < b.id
	end)
	return list
end
