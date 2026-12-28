local _, ns = ...

-- Hidden guild addon messages. The client allows about 10 in a burst and then one per second,
-- and none at all during dungeon fights, so everything goes through a small queue.
--   H  version  boarddigest                            "I just logged in, what did I miss?"
--   D  boarddigest                                     answer to H: "my board looks different"
--   R  id rev status dungeon start t h d any digest name questid questlevel questname note
--   S  id  guid,role,class,level,ts,status,name;...    sign-ups of one run
local Comm = {}
ns.Comm = Comm
Comm.PREFIX = "GuildRally1" -- change the number if the format ever becomes incompatible

local MAX_BYTES = 250
local BURST, PER_SECOND = 8, 0.9
local MAX_QUEUE = 200
local HELLO_COOLDOWN = 60
local LEADER_REPEAT = 600

local RESULT_THROTTLED, RESULT_CHANNEL_THROTTLED, RESULT_NOT_IN_GUILD, RESULT_LOCKDOWN = 3, 8, 10, 11

local queue, tokens, tokensAt = {}, BURST, 0
local pumping, active = false, false
local pending = {}     -- run id -> token of the scheduled full broadcast
local heardAt = {}     -- run id -> when someone last sent that run
local lastHello = -HELLO_COOLDOWN
local boardsDiffer = false     -- someone answered my last H
local pendingDigest = false
local newerSeen = false

-- Sending --------------------------------------------------------------------
local function InLockdown()
	return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end
Comm.InLockdown = InLockdown

local Pump
local function PumpIn(seconds)
	if not pumping then
		pumping = true
		C_Timer.After(seconds, function()
			pumping = false
			Pump()
		end)
	end
end

function Pump()
	if not queue[1] then
		return
	end
	if not active or not IsInGuild() then
		wipe(queue)
		return
	end
	if InLockdown() then
		return PumpIn(5)
	end
	local now = GetTime()
	tokens = math.min(BURST, tokens + (now - tokensAt) * PER_SECOND)
	tokensAt = now
	while queue[1] and tokens >= 1 do
		local ok, result = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, queue[1].text, "GUILD")
		if ok and (result == RESULT_THROTTLED or result == RESULT_CHANNEL_THROTTLED or result == RESULT_LOCKDOWN) then
			tokens = 0
			return PumpIn(3)
		elseif ok and result == RESULT_NOT_IN_GUILD then
			wipe(queue)
			return
		end
		table.remove(queue, 1)
		tokens = tokens - 1
	end
	if queue[1] then
		PumpIn(1.2)
	end
end

-- A waiting message with the same key is replaced: only the latest state matters.
local function Send(key, text)
	if not active then
		return
	end
	for _, entry in ipairs(queue) do
		if entry.key == key then
			entry.text = text
			return PumpIn(0.05)
		end
	end
	if #queue >= MAX_QUEUE then
		table.remove(queue, 1)
	end
	queue[#queue + 1] = { key = key, text = text }
	PumpIn(0.05)
end

function Comm.QueueLength()
	return #queue
end

local function PackSignup(guid, s)
	return table.concat({ guid, s.role, ns.CLASS_CODE[s.class] or 0, s.level or 0, ns.To36(s.ts), s.status, s.name }, ",")
end

function Comm.SendRun(run)
	Send("R" .. run.id, table.concat({
		"R", run.id, run.rev, run.status, run.dungeon, ns.To36(run.start),
		run.tank, run.healer, run.dps, run.any, ns.Store.Digest(run), run.leaderName,
		run.questID, run.questLevel, run.questName, run.note,
	}, "\t"))
end

function Comm.SendSignup(run, guid)
	Send("S" .. run.id .. guid, "S\t" .. run.id .. "\t" .. PackSignup(guid, run.signups[guid]))
end

local function SendAll(run)
	Comm.SendRun(run)
	local head = "S\t" .. run.id .. "\t"
	local text, part = nil, 0
	local function Flush()
		if text then
			part = part + 1
			Send("A" .. part .. run.id, head .. text)
			text = nil
		end
	end
	for guid, s in pairs(run.signups) do
		local record = PackSignup(guid, s)
		if text and #head + #text + 1 + #record > MAX_BYTES then
			Flush()
		end
		text = text and (text .. ";" .. record) or record
	end
	Flush()
end
Comm.SendAll = SendAll

-- Catching up ----------------------------------------------------------------
-- Many clients can answer; each waits a random moment and stays quiet if someone else already
-- sent the same state. The run's leader goes first.
local function ScheduleAll(run)
	if pending[run.id] then
		return
	end
	local token = {}
	pending[run.id] = token
	local delay = run.leader == ns.me.guid and (0.5 + math.random()) or (3 + math.random() * 7)
	C_Timer.After(delay, function()
		if pending[run.id] == token then
			pending[run.id] = nil
			if ns.runs[run.id] and not ns.Store.IsExpired(ns.runs[run.id]) then
				SendAll(ns.runs[run.id])
			end
		end
	end)
end

function Comm.Hello(force)
	if not active then
		return false
	end
	local now = GetTime()
	if not force and now - lastHello < HELLO_COOLDOWN then
		return false
	end
	lastHello = now
	boardsDiffer = false
	Send("H", "H\t" .. ns.version .. "\t" .. ns.Store.BoardDigest())
	-- Afterwards, send whatever nobody else seems to know about.
	C_Timer.After(15, function()
		if not boardsDiffer then
			return
		end
		for id, run in pairs(ns.runs) do
			if (heardAt[id] or -1) < now and not ns.Store.IsExpired(run) then
				ScheduleAll(run)
			end
		end
	end)
	return true
end

local function VersionNumber(text)
	local a, b, c = tostring(text):match("^(%d+)%.(%d+)%.(%d+)")
	return a and a * 1000000 + b * 1000 + c or 0
end

local function OnHello(version, digest)
	if not newerSeen and VersionNumber(version) > VersionNumber(ns.version) then
		newerSeen = true
		ns.Print("A guild member has a newer version (" .. version:sub(1, 12) .. "). Update when you get a chance.")
	end
	if digest ~= ns.Store.BoardDigest() then
		for _, run in pairs(ns.runs) do
			if not ns.Store.IsExpired(run) then
				ScheduleAll(run)
			end
		end
		if not pendingDigest then
			pendingDigest = true
			C_Timer.After(1 + math.random() * 8, function()
				if pendingDigest then
					pendingDigest = false
					Send("D", "D\t" .. ns.Store.BoardDigest())
				end
			end)
		end
	end
end

local function OnDigest(digest)
	pendingDigest = false -- one answer is enough
	if digest ~= ns.Store.BoardDigest() then
		boardsDiffer = true
	end
end

-- Receiving ------------------------------------------------------------------
local function Whole(text, low, high)
	local n = tonumber(text)
	return n and n == math.floor(n) and n >= low and n <= high and n or nil
end

local function OnRun(id, rev, status, dungeon, start, tank, healer, dps, any, digest, leaderName, questID, questLevel, questName, note)
	local run = {
		id = id, status = status, dungeon = (dungeon or ""):match("^%w+$"),
		rev = Whole(rev, 1, 100000), start = ns.From36(start),
		tank = Whole(tank, 0, ns.MAX_GROUP), healer = Whole(healer, 0, ns.MAX_GROUP), dps = Whole(dps, 0, ns.MAX_GROUP),
		any = Whole(any, 0, ns.MAX_GROUP), questID = Whole(questID, 0, 10000000), questLevel = Whole(questLevel, 0, 99),
		questName = ns.Store.CleanNote(questName, ns.Store.MAX_QUEST_BYTES),
		leaderName = ns.Store.CleanName(leaderName), note = ns.Store.CleanNote(note),
	}
	digest = tonumber(digest)
	if not (run.dungeon and #run.dungeon <= 8 and run.rev and run.start and run.tank and run.healer and run.dps and run.any and run.questID and run.questLevel and digest) then
		return
	end
	local before = ns.runs[id]
	local changed, isNew = ns.Store.MergeRun(run)
	local mine = ns.runs[id]
	if not mine then
		return
	end
	heardAt[id] = GetTime()
	if changed then
		ns.Actions.OnRunChanged(mine, before, isNew)
	end
	if run.rev >= mine.rev and digest == ns.Store.Digest(mine) then
		pending[id] = nil -- someone just sent exactly what I was going to send
		return
	end
	-- The sign-ups that belong to this message are still arriving. If we still differ after
	-- that, one of us is missing something: send mine, and the other side does the same.
	C_Timer.After(5, function()
		local now = ns.runs[id]
		if now and (run.rev < now.rev or digest ~= ns.Store.Digest(now)) then
			ScheduleAll(now)
		end
	end)
end

local function OnSignups(id, records)
	local run = ns.runs[id]
	if not run then
		if ns.Store.ParseID(id) then
			Comm.Hello() -- missed the run itself (has its own cooldown)
		end
		return
	end
	for record in (records or ""):gmatch("[^;]+") do
		local guid, role, class, level, ts, status, name = record:match("^(%d+%-%x+),([THDA]),(%d+),(%d+),(%w+),([YLK]),([^,;]+)$")
		ts = ns.From36(ts)
		if guid and ts then
			local signup = {
				role = role, class = ns.CLASSES[tonumber(class)], level = math.min(tonumber(level), 99),
				ts = ts, status = status, name = ns.Store.CleanName(name),
			}
			local lineup = ns.Store.Lineup(run)
			local changed, before = ns.Store.MergeSignup(run, guid, signup)
			if changed then
				ns.Actions.OnSignupChanged(run, guid, before, lineup)
			end
		end
	end
end

ns.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
	if not ns.Usable(prefix) or prefix ~= Comm.PREFIX or not active then
		return
	end
	if not ns.Usable(text) or not ns.Usable(channel) or not ns.Usable(sender) or channel ~= "GUILD" or ns.IsMe(sender) then
		return
	end
	local kind, rest = text:match("^(%u)\t(.*)$")
	if kind == "H" then
		OnHello(strsplit("\t", rest))
	elseif kind == "D" then
		OnDigest(rest)
	elseif kind == "R" then
		OnRun(strsplit("\t", rest))
	elseif kind == "S" then
		OnSignups(strsplit("\t", rest))
	end
end)

-- Life cycle -----------------------------------------------------------------
local generation = 0
function Comm.Start()
	active = true
	generation = generation + 1
	local mine = generation
	wipe(pending)
	wipe(heardAt)
	C_Timer.After(4, function()
		if mine == generation then
			Comm.Hello(true)
		end
	end)
	-- Leaders repeat their runs now and then, which repairs anything that got lost.
	local function Repeat()
		if mine ~= generation then
			return
		end
		for _, run in pairs(ns.runs) do
			if run.leader == ns.me.guid and run.status == "O" and not ns.Store.IsExpired(run) then
				Comm.SendRun(run)
			end
		end
		C_Timer.After(LEADER_REPEAT, Repeat)
	end
	C_Timer.After(LEADER_REPEAT, Repeat)
end

function Comm.Stop()
	active = false
	generation = generation + 1
	wipe(queue)
end

-- Coming out of a dungeon we may have missed messages.
ns.On("PLAYER_ENTERING_WORLD", function(isLogin)
	if not isLogin then
		C_Timer.After(8, function()
			Comm.Hello()
		end)
	end
end)
