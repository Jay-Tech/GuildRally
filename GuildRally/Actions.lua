local _, ns = ...

-- What players do, and what they get told about.
local Actions = {}
ns.Actions = Actions
local Store, Comm = ns.Store, ns.Comm

local MAX_OWN_RUNS = 5
local FRESH_SECONDS = 600       -- older news arrives silently (catching up after login)
local ANNOUNCE_COOLDOWN = 60
local REMIND_SECONDS = 900

local function Link(run)
	return ("|cff33bbff|Haddon:GuildRally:%s|h[%s]|h|r"):format(run.id, Store.Title(run))
end

local function Alert(text, sound)
	ns.Print(text)
	if sound and ns.settings.sound then
		PlaySound(SOUNDKIT.READY_CHECK)
	end
end

local function IsMine(run)
	return run.leader == ns.me.guid
end

function Actions.MySignup(run)
	local s = run.signups[ns.me.guid]
	return s and s.status == "Y" and s or nil
end

local function SetSignup(run, guid, fields)
	local known = run.signups[guid]
	fields.ts = math.max(ns.Now(), known and known.ts + 1 or 0)
	if Store.MergeSignup(run, guid, fields) then
		Comm.SendSignup(run, guid)
		return true
	end
	return false
end

local function Me(role, status)
	ns.UpdateMe()
	return { name = ns.me.name, class = ns.me.class, level = ns.me.level or 0, role = role, status = status }
end

local FIELDS = { "dungeon", "start", "tank", "healer", "dps", "any", "questID", "questLevel", "questName" }
local function Apply(run, form)
	for _, field in ipairs(FIELDS) do
		run[field] = form[field]
	end
	run.questName = Store.CleanNote(run.questName, Store.MAX_QUEST_BYTES)
	run.note = Store.CleanNote(form.note)
end

-- form: everything in FIELDS, plus role and note
function Actions.Create(form)
	ns.UpdateMe()
	if not ns.guildKey or not ns.me.guid or not ns.me.name then
		return nil, "Your guild hasn't loaded yet. Try again in a few seconds."
	end
	local own = 0
	for _, run in pairs(ns.runs) do
		if IsMine(run) and run.status == "O" and not Store.IsExpired(run) then
			own = own + 1
		end
	end
	if own >= MAX_OWN_RUNS then
		return nil, ("You already have %d open runs."):format(own)
	end
	local id, created = Store.NewID(ns.me.guid, ns.Now())
	local run = {
		id = id, leader = ns.me.guid, created = created, leaderName = ns.me.name, rev = 1, status = "O",
		signups = {},
	}
	Apply(run, form)
	ns.runs[id] = run
	Comm.SendRun(run)
	SetSignup(run, ns.me.guid, Me(form.role, "Y"))
	ns.Changed()
	return run
end

function Actions.Edit(run, form)
	if not IsMine(run) or run.status ~= "O" then
		return
	end
	Apply(run, form)
	run.rev = run.rev + 1
	run.reminded = nil
	Comm.SendRun(run)
	local mine = Actions.MySignup(run)
	if not mine or mine.role ~= form.role then
		SetSignup(run, ns.me.guid, Me(form.role, "Y"))
	end
	ns.Changed()
end

function Actions.Cancel(run)
	if not IsMine(run) or run.status ~= "O" then
		return
	end
	run.status = "C"
	run.rev = run.rev + 1
	Comm.SendRun(run)
	ns.Changed()
end

function Actions.Join(run, role)
	local known = run.signups[ns.me.guid]
	if run.status ~= "O" or (role == "A") ~= (run.any > 0) then
		return
	end
	if known and known.status == "K" then
		ns.Print(run.leaderName .. " removed you from this run. Ask them to add you back.")
		return
	end
	if not ns.CanPlay(ns.me.class, role) or (known and known.status == "Y" and known.role == role) then
		return
	end
	SetSignup(run, ns.me.guid, Me(role, "Y"))
	local lineup = Store.Lineup(run)
	for _, s in ipairs(lineup.standby) do
		if s.guid == ns.me.guid then
			ns.Print((role == "A" and "The group" or "That role") .. " is full, so you're on standby. You move up if someone leaves.")
		end
	end
end

function Actions.Leave(run)
	local mine = Actions.MySignup(run)
	if mine and not IsMine(run) then
		SetSignup(run, ns.me.guid, Me(mine.role, "L"))
	end
end

-- For guild members who don't have the addon, or who asked in chat.
function Actions.Add(run, guid, role)
	local member = ns.roster[guid]
	if IsMine(run) and member then
		SetSignup(run, guid, { name = Store.CleanName(member.name), class = member.class, level = member.level, role = role, status = "Y" })
	end
end

function Actions.Remove(run, guid)
	local s = run.signups[guid]
	if IsMine(run) and s and s.status == "Y" and guid ~= run.leader then
		SetSignup(run, guid, { name = s.name, class = s.class, level = s.level, role = s.role, status = "K" })
	end
end

-- Group invites --------------------------------------------------------------
local function GroupGUIDs()
	local inGroup, count = {}, 0
	if IsInGroup() then
		count = GetNumGroupMembers()
		local unit = IsInRaid() and "raid" or "party"
		for i = 1, count do
			local short = ns.ShortGUID(UnitGUID(unit .. i))
			if short then
				inGroup[short] = true
			end
		end
	end
	inGroup[ns.me.guid] = true
	return inGroup, math.max(count, 1)
end

function Actions.InviteAll(run)
	if not IsMine(run) then
		return
	end
	if IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
		ns.Print("You're in a group you don't lead, so you can't invite. Leave it first.")
		return
	end
	local lineup = Store.Lineup(run)
	local inGroup, size = GroupGUIDs()
	if lineup.filled > 5 and IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") then
		C_PartyInfo.ConvertToRaid()
		size = -30 -- raid limit applies from here
	end
	local free = (IsInRaid() and 40 or 5) - size
	local invited, offline, waiting = 0, {}, 0
	for _, role in ipairs(ns.SLOT_ROLES) do
		for _, s in ipairs(lineup[role]) do
			if not inGroup[s.guid] then
				local member = ns.roster[s.guid]
				if not member or not member.online then
					offline[#offline + 1] = s.name
				elseif free > 0 then
					C_PartyInfo.InviteUnit(Ambiguate(member.full, "none"))
					free = free - 1
					invited = invited + 1
				else
					waiting = waiting + 1
				end
			end
		end
	end
	if invited > 0 then
		ns.Print(("Invited %d player%s."):format(invited, invited == 1 and "" or "s"))
	elseif #offline == 0 and waiting == 0 then
		ns.Print("Everyone with a spot is already in your group.")
	end
	if #offline > 0 then
		ns.Print("Not online: " .. table.concat(offline, ", "))
	end
	if waiting > 0 then
		ns.Print(("%d more to invite. Click again once the first players have joined."):format(waiting))
	end
end

-- Guild chat -----------------------------------------------------------------
local lastAnnounce = -ANNOUNCE_COOLDOWN
function Actions.AnnounceText(run)
	local levels = ""
	if Store.IsQuest(run) then
		levels = run.questLevel > 0 and (" (level %d quest)"):format(run.questLevel) or " (quest)"
	elseif ns.DUNGEON[run.dungeon] then
		levels = (" (%d-%d)"):format(Store.Levels(run))
	end
	local need = Store.NeedText(Store.Lineup(run))
	local when = Store.WhenText(run)
	-- Everyone's clock differs, so guild chat gets a duration instead of a time.
	if run.start > ns.Now() then
		local minutes = math.ceil((run.start - ns.Now()) / 60)
		if minutes < 60 then
			when = ("in %d min"):format(minutes)
		elseif minutes < 1440 then
			when = ("in %d h %02d min"):format(math.floor(minutes / 60), minutes % 60)
		else
			when = ("in %d d %d h"):format(math.floor(minutes / 1440), math.floor(minutes % 1440 / 60))
		end
	else
		when = when:lower()
	end
	return ("[Guild Rally] %s%s, %s. %s"):format(Store.Title(run), levels, when,
		need and ("Need " .. need .. ". Whisper me or sign up with /rally.") or "Group is full.")
end

function Actions.Announce(run)
	if GetTime() - lastAnnounce < ANNOUNCE_COOLDOWN then
		ns.Print(("You can announce again in %d seconds."):format(math.ceil(ANNOUNCE_COOLDOWN - (GetTime() - lastAnnounce))))
		return
	end
	if Comm.InLockdown() then
		ns.Print("The game blocks addon chat during dungeon fights. Try again after the fight.")
		return
	end
	lastAnnounce = GetTime()
	C_ChatInfo.SendChatMessage(Actions.AnnounceText(run), "GUILD")
end

-- News -----------------------------------------------------------------------
function Actions.OnRunChanged(run, before, isNew)
	local now = ns.Now()
	if isNew then
		if run.status == "O" and now - run.created < FRESH_SECONDS and ns.settings.notify and Store.FitsLevel(run) then
			local need = Store.NeedText(Store.Lineup(run))
			-- the leader's own sign-up arrives a moment later, so name the role counts from then
			C_Timer.After(2, function()
				local current = ns.runs[run.id]
				if current and current.status == "O" then
					need = Store.NeedText(Store.Lineup(current))
					Alert(("%s %s %s (%s). %s"):format(current.leaderName,
						Store.IsQuest(current) and "wants a group for the quest" or "wants to run", Link(current), Store.WhenText(current):lower(),
						need and ("Needs " .. need .. ".") or "Full."), true)
				end
			end)
		end
	elseif Actions.MySignup(run) and not IsMine(run) then
		if run.status == "C" and before.status == "O" then
			Alert(("%s cancelled %s."):format(run.leaderName, Store.Title(run)), true)
		elseif run.start ~= before.start or run.dungeon ~= before.dungeon or run.questName ~= before.questName then
			run.reminded = nil
			Alert(("%s changed a run you signed up for: %s, %s."):format(run.leaderName, Link(run), Store.WhenText(run):lower()), true)
		end
	end
end

local function HasSpot(lineup, guid)
	for _, role in ipairs(ns.SLOT_ROLES) do
		for _, s in ipairs(lineup[role]) do
			if s.guid == guid then
				return true
			end
		end
	end
	return false
end

local function AsRole(role)
	return role == "A" and "" or " as " .. ns.ROLE[role].name
end

function Actions.OnSignupChanged(run, guid, before, lineupBefore)
	local s, me = run.signups[guid], ns.me.guid
	if run.status ~= "O" or ns.Now() - s.ts > FRESH_SECONDS then
		return
	end
	local lineup = Store.Lineup(run)
	local was = before and before.status == "Y"
	local dungeon = Link(run)
	if guid == me then
		if s.status == "K" and was then
			Alert(("%s removed you from %s."):format(run.leaderName, dungeon), true)
		elseif s.status == "Y" and not was then
			Alert(("%s added you to %s%s."):format(run.leaderName, dungeon, AsRole(s.role)), true)
		end
		return
	end
	if IsMine(run) then
		local name = ns.ClassColored(s.name, s.class)
		if s.status == "Y" and not was then
			Alert(("%s signed up for %s%s."):format(name, dungeon, AsRole(s.role)), true)
		elseif s.status == "L" and was then
			Alert(("%s left %s."):format(name, dungeon), true)
		elseif s.status == "Y" and before.role ~= s.role then
			Alert(("%s switched to %s for %s."):format(name, ns.ROLE[s.role].name, dungeon))
		end
	end
	if Actions.MySignup(run) then
		if not HasSpot(lineupBefore, me) and HasSpot(lineup, me) then
			Alert("A spot opened up: you're now in the group for " .. dungeon .. ".", true)
		end
		if lineupBefore.missing > 0 and lineup.missing == 0 then
			Alert(dungeon .. (IsMine(run) and " is full. Open /rally and click Invite group when you're ready." or " is full."), true)
		end
	end
end

function Actions.Remind()
	if not ns.settings.remind then
		return
	end
	local now = ns.Now()
	for _, run in pairs(ns.runs) do
		local left = run.start - now
		if run.status == "O" and not run.reminded and left > 0 and left <= REMIND_SECONDS and now - run.created > REMIND_SECONDS and Actions.MySignup(run) then
			run.reminded = true
			Alert(("%s starts in %d min."):format(Link(run), math.ceil(left / 60)), true)
		end
	end
end

-- Clicking [Dungeon] in one of our chat lines opens that run.
hooksecurefunc("SetItemRef", function(link)
	local id = ns.Usable(link) and link:match("^addon:GuildRally:(.+)$")
	if id then
		ns.UI.Open(id)
	end
end)
