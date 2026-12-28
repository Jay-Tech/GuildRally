local _, ns = ...

local UI = {}
ns.UI = UI
local Store, Actions, Comm = ns.Store, ns.Actions, ns.Comm

local WIDTH, HEIGHT = 780, 520
local LEFT_WIDTH = 330
local ROW_HEIGHT = 62
local SLOT_HEIGHT = 26

local main                  -- the window
local selected              -- run id shown on the right
local form                  -- values being entered in the request form, or nil
local rows, slots = {}, {}

-- Building blocks ------------------------------------------------------------
local function Text(parent, font, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function Button(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 24)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function Tooltip(widget, title, body)
	widget:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1)
		local line = type(body) == "function" and body() or body
		if line then
			GameTooltip:AddLine(line, nil, nil, nil, true)
		end
		GameTooltip:Show()
	end)
	widget:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function Check(parent, label, get, set)
	local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	c:SetSize(24, 24)
	c.label = Text(c, "GameFontHighlightSmall")
	c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
	c.label:SetText(label)
	c:SetScript("OnClick", function(self)
		set(self:GetChecked() and true or false)
	end)
	c.Sync = function()
		c:SetChecked(get())
	end
	return c
end

local function HideIdleScrollBar(scroll)
	if scroll.ScrollBar then
		scroll.ScrollBar:SetHideIfUnscrollable(true)
		scroll.ScrollBar:Update()
	end
end

local function Panel(parent)
	local p = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
	return p
end

local function Counts(run, lineup)
	local parts = {}
	for _, role in ipairs(ns.SLOT_ROLES) do
		local info = ns.ROLE[role]
		local want = run[info.field]
		if want > 0 then
			local color = lineup.need[role] > 0 and "ffffd100" or "ff40c040"
			parts[#parts + 1] = ("%s |c%s%d/%d|r"):format(ns.Atlas(info.atlas, 16), color, #lineup[role], want)
		end
	end
	return table.concat(parts, "   ")
end

local function LevelText(run)
	local color = Store.FitsLevel(run) and "ffffffff" or "ffff6060"
	if Store.IsQuest(run) then
		return run.questLevel > 0 and ("|c%sLevel %d quest|r"):format(color, run.questLevel) or "Quest"
	end
	if Store.IsEvent(run) then
		return "Guild event"
	end
	local low, high = Store.Levels(run)
	return low and ("|c%sLevel %d-%d|r"):format(color, low, high) or "Dungeon"
end

-- Left: list of runs ---------------------------------------------------------
local function CreateRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(ROW_HEIGHT - 2)
	row.back = row:CreateTexture(nil, "BACKGROUND")
	row.back:SetAllPoints()
	row.back:SetColorTexture(1, 1, 1, 0.04)
	row.selected = row:CreateTexture(nil, "BORDER")
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 0.82, 0, 0.16)
	local glow = row:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetColorTexture(1, 1, 1, 0.07)

	row.when = Text(row, "GameFontHighlightSmall", "RIGHT")
	row.when:SetPoint("TOPRIGHT", -8, -8)
	row.name = Text(row, "GameFontNormal")
	row.name:SetPoint("TOPLEFT", 8, -7)
	row.name:SetPoint("RIGHT", row.when, "LEFT", -6, 0)
	row.mine = Text(row, "GameFontGreenSmall", "RIGHT")
	row.mine:SetPoint("TOPRIGHT", -8, -24)
	row.info = Text(row, "GameFontHighlightSmall")
	row.info:SetPoint("TOPLEFT", 8, -24)
	row.info:SetPoint("RIGHT", row.mine, "LEFT", -6, 0)
	row.counts = Text(row, "GameFontHighlightSmall")
	row.counts:SetPoint("BOTTOMLEFT", 8, 6)
	row.full = Text(row, "GameFontGreenSmall", "RIGHT")
	row.full:SetPoint("BOTTOMRIGHT", -8, 8)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		selected, form = self.id, nil
		UI.Refresh()
	end)
	return row
end

local function RefreshList(list)
	local child = main.list.child
	for i, run in ipairs(list) do
		local row = rows[i]
		if not row then
			row = CreateRow(child)
			row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
			row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
			rows[i] = row
		end
		local lineup = Store.Lineup(run)
		row.id = run.id
		row.name:SetText(Store.Title(run))
		row.when:SetText(Store.WhenText(run))
		row.info:SetText(LevelText(run) .. "  |cff909090by|r " .. run.leaderName)
		row.counts:SetText(Counts(run, lineup))
		row.full:SetText(lineup.missing == 0 and "Full" or "")
		row.mine:SetText(Actions.MySignup(run) and "Signed up" or "")
		row.selected:SetShown(run.id == selected and not form)
		row:Show()
	end
	for i = #list + 1, #rows do
		rows[i]:Hide()
	end
	child:SetHeight(math.max(1, #list * ROW_HEIGHT))
	main.empty:SetShown(#list == 0)
	if not ns.guildKey then
		main.empty:SetText(IsInGuild() and "Loading your guild..." or "You're not in a guild.\nGuild Rally works between members of the same guild.")
	elseif #Store.List(false) > 0 then
		main.empty:SetText("Nothing matches the filters above.")
	else
		main.empty:SetText("No requests yet.\nClick \"New request\" to start one.")
	end
end

-- Right: one run -------------------------------------------------------------
local function AddMemberMenu(owner, role)
	local run = ns.runs[selected]
	if not run then
		return
	end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:SetScrollMode(400)
		root:CreateTitle("Add online guild member" .. (role == "A" and "" or " as " .. ns.ROLE[role].name))
		local members = {}
		for guid, m in pairs(ns.roster) do
			local s = run.signups[guid]
			if m.online and not (s and s.status == "Y") and ns.CanPlay(m.class, role) then
				members[#members + 1] = m
			end
		end
		table.sort(members, function(a, b)
			return a.name < b.name
		end)
		for _, m in ipairs(members) do
			root:CreateButton(("%s |cff909090%s|r"):format(ns.ClassColored(m.name, m.class), tostring(m.level or "")), function()
				Actions.Add(run, m.guid, role)
			end)
		end
		if #members == 0 then
			root:CreateTitle("|cff909090Nobody available|r")
		end
	end)
end

local function CreateSlot(parent, i)
	local slot = CreateFrame("Frame", nil, parent)
	slot:SetHeight(SLOT_HEIGHT - 2)
	slot:SetPoint("TOPLEFT", 0, -(i - 1) * SLOT_HEIGHT)
	slot:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	local back = slot:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.04)
	slot.icon = slot:CreateTexture(nil, "ARTWORK")
	slot.icon:SetSize(18, 18)
	slot.icon:SetPoint("LEFT", 6, 0)
	slot.button = Button(slot, "", 70, function(self)
		if self.guid then
			Actions.Remove(ns.runs[selected], self.guid)
		else
			AddMemberMenu(self, self.role)
		end
	end)
	slot.button:SetHeight(20)
	slot.button:SetPoint("RIGHT", -4, 0)
	slot.extra = Text(slot, "GameFontHighlightSmall", "RIGHT")
	slot.extra:SetPoint("RIGHT", -82, 0)
	slot.name = Text(slot, "GameFontHighlight")
	slot.name:SetPoint("LEFT", 30, 0)
	slot.name:SetPoint("RIGHT", slot.extra, "LEFT", -6, 0)
	return slot
end

local function RefreshSlots(run, lineup)
	local child = main.detail.scroll.child
	local isLeader = run.leader == ns.me.guid
	local n = 0
	local function Next(role)
		n = n + 1
		slots[n] = slots[n] or CreateSlot(child, n)
		local slot = slots[n]
		slot.icon:SetAtlas(ns.ROLE[role].atlas)
		slot.button:Hide()
		slot.extra:SetText("")
		slot:Show()
		return slot
	end
	local function Member(s, standby)
		local slot = Next(s.role)
		local member = ns.roster[s.guid]
		local online = ns.IsOnline(s.guid)
		slot.name:SetText(ns.ClassColored(s.name, s.class) .. "  |cff909090" .. tostring(member and member.level or s.level or "") .. "|r")
		slot.extra:SetText((not online and "|cff909090offline|r  " or "") .. (s.guid == run.leader and "|cffffd100Leader|r" or standby and "Standby" or ""))
		slot:SetAlpha(online and 1 or 0.65)
		if isLeader and s.guid ~= run.leader then
			slot.button.guid, slot.button.role = s.guid, nil
			slot.button:SetText("Remove")
			slot.button:Show()
		end
	end
	for _, role in ipairs(ns.SLOT_ROLES) do
		for _, s in ipairs(lineup[role]) do
			Member(s)
		end
		for _ = 1, lineup.need[role] do
			local slot = Next(role)
			slot.name:SetText("|cffffd100Open|r |cff909090- " .. (role == "A" and "any class" or "needs a " .. (role == "D" and "DPS" or ns.ROLE[role].name:lower())) .. "|r")
			slot:SetAlpha(1)
			if isLeader then
				slot.button.guid, slot.button.role = nil, role
				slot.button:SetText("Add...")
				slot.button:Show()
			end
		end
	end
	for _, s in ipairs(lineup.standby) do
		Member(s, true)
	end
	for i = n + 1, #slots do
		slots[i]:Hide()
	end
	child:SetHeight(math.max(1, n * SLOT_HEIGHT))
end

local function RefreshDetail()
	local d = main.detail
	local run = selected and ns.runs[selected]
	d:SetShown(not form)
	if form then
		return
	end
	local shown = run ~= nil and run.status == "O"
	d.body:SetShown(shown)
	d.hint:SetShown(not shown)
	if not shown then
		return
	end
	local lineup = Store.Lineup(run)
	local need = Store.NeedText(lineup)
	local mine = Actions.MySignup(run)
	local isLeader = run.leader == ns.me.guid
	d.title:SetText(Store.Title(run))
	d.info:SetText(("%s   |cff909090-|r   %s   |cff909090-|r   Led by %s"):format(Store.WhenText(run), LevelText(run), run.leaderName))
	local note = run.note ~= "" and ("\"" .. run.note .. "\"") or ""
	if Store.IsQuest(run) and run.questID > 0 then
		local state = C_QuestLog.IsOnQuest(run.questID) and "|cff40c040You have this quest|r"
			or C_QuestLog.IsQuestFlaggedCompleted(run.questID) and "|cff909090You've done this quest|r"
			or "|cffff9040You don't have this quest yet|r"
		note = state .. (note ~= "" and "   " .. note or "")
	end
	d.note:SetText(note)
	d.need:SetText(need and Store.IsEvent(run) and run.any > 0 and ("|cffffd100Open spots:|r " .. lineup.missing) or need and ("|cffffd100Still needed:|r " .. need) or "|cff40c040Group is full|r")
	RefreshSlots(run, lineup)
	local anyRole = run.any > 0
	d.joinAny:SetShown(anyRole and not mine)
	for _, role in ipairs(ns.ROLES) do
		local b = d.join[role]
		b:SetShown(not anyRole)
		b:SetEnabled(ns.CanPlay(ns.me.class, role) and not (mine and mine.role == role))
	end
	d.joinLabel:SetText(anyRole and (mine and "|cff40c040You're signed up|r" or "Any class or role is welcome") or mine and ("Signed up: |cffffd100" .. (ns.ROLE[mine.role] or ns.ROLE.D).name .. "|r") or "Sign up as:")
	d.leave:SetShown(mine ~= nil and not isLeader)
	for _, b in ipairs(d.leaderButtons) do
		b:SetShown(isLeader)
	end
end

local function BuildDetail()
	local d = Panel(main)
	main.detail = d
	d:SetPoint("TOPLEFT", LEFT_WIDTH + 14, -62)
	d:SetPoint("BOTTOMRIGHT", -8, 28)
	d.hint = Text(d, "GameFontDisable", "CENTER")
	d.hint:SetPoint("CENTER")
	d.hint:SetText("Pick a request on the left to see who's in it.")

	local b = CreateFrame("Frame", nil, d)
	d.body = b
	b:SetAllPoints()
	d.title = Text(b, "GameFontNormalLarge")
	d.title:SetPoint("TOPLEFT", 14, -12)
	d.title:SetPoint("RIGHT", -14, 0)
	d.info = Text(b, "GameFontHighlight")
	d.info:SetPoint("TOPLEFT", 14, -36)
	d.info:SetPoint("RIGHT", -14, 0)
	d.note = Text(b, "GameFontHighlightSmall")
	d.note:SetPoint("TOPLEFT", 14, -56)
	d.note:SetPoint("RIGHT", -14, 0)
	d.need = Text(b, "GameFontHighlight")
	d.need:SetPoint("TOPLEFT", 14, -78)
	d.need:SetPoint("RIGHT", -14, 0)

	local scroll = CreateFrame("ScrollFrame", nil, b, "ScrollFrameTemplate")
	d.scroll = scroll
	scroll:SetPoint("TOPLEFT", 10, -100)
	scroll:SetPoint("BOTTOMRIGHT", -28, 76)
	scroll.child = CreateFrame("Frame", nil, scroll)
	scroll.child:SetSize(WIDTH - LEFT_WIDTH - 60, 1)
	scroll:SetScrollChild(scroll.child)

	HideIdleScrollBar(scroll)

	d.joinLabel = Text(b, "GameFontHighlight")
	d.joinLabel:SetPoint("BOTTOMLEFT", 14, 48)
	d.join = {}
	d.leave = Button(b, "Leave", 60, function()
		Actions.Leave(ns.runs[selected])
	end)
	d.leave:SetPoint("BOTTOMRIGHT", -10, 42)
	local x = -72
	for i = #ns.ROLES, 1, -1 do
		local role = ns.ROLES[i]
		local info = ns.ROLE[role]
		local j = Button(b, info.name, 64, function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Actions.Join(ns.runs[selected], role)
		end)
		j:SetPoint("BOTTOMRIGHT", x, 42)
		x = x - 66
		d.join[role] = j
	end

	d.joinAny = Button(b, "Sign up", 100, function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Actions.Join(ns.runs[selected], "A")
	end)
	d.joinAny:SetPoint("BOTTOMRIGHT", -10, 42)

	local invite = Button(b, "Invite group", 104, function()
		Actions.InviteAll(ns.runs[selected])
	end)
	Tooltip(invite, "Invite group", "Invites everyone who has a spot and is online.")
	local announce = Button(b, "Announce", 92, function()
		Actions.Announce(ns.runs[selected])
	end)
	Tooltip(announce, "Announce in guild chat", function()
		return ns.runs[selected] and Actions.AnnounceText(ns.runs[selected])
	end)
	local edit = Button(b, "Edit", 70, function()
		UI.OpenForm(ns.runs[selected])
	end)
	local cancel = Button(b, "Cancel", 80, function()
		StaticPopup_Show("GUILDRALLY_CANCEL", Store.Title(ns.runs[selected]), nil, selected)
	end)
	d.leaderButtons = { invite, announce, edit, cancel }
	invite:SetPoint("BOTTOMLEFT", 10, 10)
	announce:SetPoint("LEFT", invite, "RIGHT", 4, 0)
	edit:SetPoint("LEFT", announce, "RIGHT", 4, 0)
	cancel:SetPoint("BOTTOMRIGHT", -10, 10)
end

StaticPopupDialogs["GUILDRALLY_CANCEL"] = {
	text = "Cancel your request for %s? Everyone who signed up is told.",
	button1 = YES,
	button2 = NO,
	OnAccept = function(_, id)
		if ns.runs[id] then
			Actions.Cancel(ns.runs[id])
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

-- Values for a fresh request of one kind.
local function AnySize()
	return form.dungeon == ns.EVENT and ns.MAX_GROUP or 5
end

local function SetKind(kind)
	form.dungeon = kind == "quest" and ns.QUEST or kind == "event" and ns.EVENT or nil
	form.questID, form.questLevel, form.questName = 0, 0, ""
	form.tank, form.healer, form.dps, form.any = 1, 1, 3, 0
	if form.dungeon then
		form.tank, form.healer, form.dps, form.any = 0, 0, 0, AnySize()
	end
end

local function SetByRole(on)
	if on then
		form.tank, form.healer, form.dps, form.any = 1, 1, 3, 0
	else
		form.tank, form.healer, form.dps, form.any = 0, 0, 0, AnySize()
	end
end

-- Right: request form --------------------------------------------------------
local function FormTotal()
	return form.tank + form.healer + form.dps + form.any
end

local function DungeonMenu(_, root)
	local function Entry(parent, d)
		parent:CreateRadio(("%s |cff909090(%d-%d)|r"):format(d.name, d.min, d.max), function()
			return form and form.dungeon == d.key
		end, function()
			if form.dungeon ~= d.key then
				form.dungeon = d.key
				form.tank, form.healer, form.dps = d.tank or 1, d.healer or 1, d.dps or 3
			end
			UI.Refresh()
		end)
	end
	local level = ns.me.level or 0
	local fitting = {}
	for _, d in ipairs(ns.DUNGEONS) do
		if level >= d.min and level <= d.max then
			fitting[#fitting + 1] = d
		end
	end
	if #fitting > 0 then
		root:CreateTitle("For your level")
		for _, d in ipairs(fitting) do
			Entry(root, d)
		end
		root:CreateDivider()
	end
	root:CreateTitle("All dungeons")
	for _, bracket in ipairs(ns.BRACKETS) do
		local sub = root:CreateButton(bracket[1])
		for _, d in ipairs(ns.DUNGEONS) do
			if d.min >= bracket[2] and d.min <= bracket[3] then
				Entry(sub, d)
			end
		end
	end
end

local function QuestMenu(_, root)
	root:SetScrollMode(420)
	local found = false
	for i = 1, (C_QuestLog.GetNumQuestLogEntries()) or 0 do
		local q = C_QuestLog.GetInfo(i)
		if q and q.isHeader then
			root:CreateTitle(q.title)
		elseif q and not q.isHidden and not q.isInternalOnly then
			found = true
			local level = q.level and q.level > 0 and q.level or 0
			local size = q.suggestedGroup and q.suggestedGroup > 1 and (" - group of %d"):format(q.suggestedGroup) or ""
			root:CreateRadio(("%s |cff909090(%d%s)|r"):format(q.title, level, size), function()
				return form and form.questID == q.questID
			end, function()
				form.questID, form.questLevel, form.questName = q.questID, level, q.title
				if form.any > 0 and size ~= "" then
					form.any = math.min(q.suggestedGroup, ns.MAX_GROUP)
				end
				main.form.quest:SetText(q.title)
				main.form.quest:SetCursorPosition(0)
				UI.Refresh()
			end)
		end
	end
	if not found then
		root:CreateTitle("|cff909090Your quest log is empty. Type a name instead.|r")
	end
end

local function WhenMenu(_, root)
	local function Entry(parent, label, stamp)
		parent:CreateRadio(label, function()
			return form and form.start == stamp
		end, function()
			form.start = stamp
			UI.Refresh()
		end)
	end
	local now = ns.Now()
	Entry(root, "Now", 0)
	root:CreateDivider()
	local today = date("*t", now)
	for offset = 0, 6 do
		local noon = time({ year = today.year, month = today.month, day = today.day + offset, hour = 12 })
		local label = offset == 0 and "Today" or offset == 1 and "Tomorrow" or (date("%A, %b ", noon) .. tonumber(date("%d", noon)))
		local sub
		for half = 0, 47 do
			local stamp = time({ year = today.year, month = today.month, day = today.day + offset, hour = math.floor(half / 2), min = half % 2 * 30, sec = 0 })
			if stamp > now + 60 then
				if not sub then
					sub = root:CreateButton(label)
					sub:SetScrollMode(360)
				end
				Entry(sub, ns.ClockText(stamp), stamp)
			end
		end
	end
end

local function Step()
	return IsShiftKeyDown() and 5 or 1
end

local function Counter(parent, role, x)
	local info = ns.ROLE[role]
	local c = CreateFrame("Frame", nil, parent)
	c:SetSize(98, 24)
	c:SetPoint("TOPLEFT", x, -226)
	local icon = c:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("LEFT", 0, 0)
	icon:SetAtlas(info.atlas)
	c.minus = Button(c, "-", 24, function()
		local n = form[info.field]
		form[info.field] = n - math.min(Step(), n, FormTotal() - 2)
		UI.Refresh()
	end)
	c.minus:SetPoint("LEFT", 23, 0)
	c.value = Text(c, "GameFontNormalLarge", "CENTER")
	c.value:SetWidth(28)
	c.value:SetPoint("LEFT", 46, 0)
	c.plus = Button(c, "+", 24, function()
		form[info.field] = form[info.field] + math.min(Step(), ns.MAX_GROUP - FormTotal())
		UI.Refresh()
	end)
	c.plus:SetPoint("LEFT", 73, 0)
	c.Sync = function()
		c:SetShown((role == "A") == (form.any > 0))
		local n = form[info.field]
		c.value:SetText(n)
		c.minus:SetEnabled(n > 0 and FormTotal() > 2)
		c.plus:SetEnabled(FormTotal() < ns.MAX_GROUP)
	end
	Tooltip(c.plus, "More " .. info.plural, "Shift-click for 5 at a time.")
	Tooltip(c.minus, "Fewer " .. info.plural, "Shift-click for 5 at a time.")
	return c
end

local function Values()
	local copy = {}
	for key, value in pairs(form) do
		copy[key] = value
	end
	copy.role = form.any > 0 and "A" or form.role
	return copy
end

local function Submit()
	local f = main.form
	form.note = f.note:GetText()
	f.note:ClearFocus()
	f.quest:ClearFocus()
	local run
	if form.editing then
		run = ns.runs[form.editing]
		if run then
			Actions.Edit(run, Values())
		end
	else
		local problem
		run, problem = Actions.Create(Values())
		if not run then
			ns.Print(problem)
			return
		end
		if form.announce then
			Actions.Announce(run)
		end
	end
	selected, form = run and run.id, nil
	UI.Refresh()
end

local function BuildForm()
	local f = Panel(main)
	main.form = f
	f:SetPoint("TOPLEFT", LEFT_WIDTH + 14, -62)
	f:SetPoint("BOTTOMRIGHT", -8, 28)
	f.title = Text(f, "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 14, -12)

	local function Label(text, y)
		local l = Text(f, "GameFontNormal")
		l:SetPoint("TOPLEFT", 14, y)
		l:SetText(text)
		return l
	end

	Label("Type", -48)
	f.kind = {}
	for i, entry in ipairs({ { "dungeon", "Dungeon" }, { "quest", "Quest" }, { "event", "Guild Event" } }) do
		local kind = entry[1]
		local b = Button(f, entry[2], 92, function()
			if kind ~= Store.Kind(form) then
				SetKind(kind)
				f.quest:SetText("")
				UI.Refresh()
			end
		end)
		b:SetPoint("TOPLEFT", 110 + (i - 1) * 98, -42)
		b.label = entry[2]
		f.kind[kind] = b
	end

	f.what = Label("Dungeon", -86)
	f.dungeon = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	f.dungeon:SetPoint("TOPLEFT", 110, -80)
	f.dungeon:SetWidth(290)
	f.dungeon:SetupMenu(DungeonMenu)
	f.quest = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
	f.quest:SetSize(184, 24)
	f.quest:SetPoint("TOPLEFT", 116, -80)
	f.quest:SetAutoFocus(false)
	f.quest:SetMaxBytes(Store.MAX_QUEST_BYTES + 1)
	f.quest:SetScript("OnEscapePressed", f.quest.ClearFocus)
	f.quest:SetScript("OnEnterPressed", f.quest.ClearFocus)
	f.quest:SetScript("OnTextChanged", function(self, byUser)
		if byUser and form then -- typed by hand, so it's no longer the quest picked from the log
			form.questID, form.questLevel, form.questName = 0, 0, self:GetText()
			UI.Refresh()
		end
	end)
	Tooltip(f.quest, "Name", function()
		return form and form.dungeon == ns.EVENT and "Anything you like: a raid, a world boss, a fishing contest..."
			or "Type a name, or pick one from your quest log. Picking it also shows guildmates whether they have the quest."
	end)
	f.log = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	f.log:SetPoint("TOPLEFT", 308, -80)
	f.log:SetWidth(94)
	f.log:SetupMenu(QuestMenu)
	f.log:OverrideText("Quest log")

	Label("When", -124)
	f.when = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	f.when:SetPoint("TOPLEFT", 110, -118)
	f.when:SetWidth(290)
	f.when:SetupMenu(WhenMenu)

	f.byRole = Check(f, "I need specific roles", function()
		return form.any == 0
	end, function(on)
		SetByRole(on)
		UI.Refresh()
	end)
	f.byRole:SetPoint("TOPLEFT", 108, -152)

	f.roleLabel = Label("My role", -190)
	f.role = {}
	for i, role in ipairs(ns.ROLES) do
		local b = Button(f, ns.ROLE[role].name, 92, function()
			form.role = role
			UI.Refresh()
		end)
		b:SetPoint("TOPLEFT", 110 + (i - 1) * 98, -184)
		f.role[role] = b
	end

	Label("Group", -232)
	f.counters = { Counter(f, "T", 110), Counter(f, "H", 212), Counter(f, "D", 314), Counter(f, "A", 110) }
	f.total = Text(f, "GameFontHighlightSmall")
	f.total:SetPoint("TOPLEFT", 110, -256)

	Label("Note", -286)
	f.note = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
	f.note:SetSize(284, 24)
	f.note:SetPoint("TOPLEFT", 116, -280)
	f.note:SetAutoFocus(false)
	f.note:SetMaxBytes(Store.MAX_NOTE_BYTES + 1)
	f.note:SetScript("OnEscapePressed", f.note.ClearFocus)
	f.note:SetScript("OnEnterPressed", f.note.ClearFocus)
	Tooltip(f.note, "Note (optional)", "Quests, attunements, how long you have...")

	f.announce = Check(f, "Also post it in guild chat", function()
		return form.announce
	end, function(on)
		form.announce = on
	end)
	f.announce:SetPoint("TOPLEFT", 108, -314)
	Tooltip(f.announce, "Post in guild chat", "So members without the addon see it too.")

	f.submit = Button(f, "", 140, Submit)
	f.submit:SetPoint("BOTTOMRIGHT", -10, 10)
	f.back = Button(f, "Back", 90, function()
		form = nil
		UI.Refresh()
	end)
	f.back:SetPoint("BOTTOMLEFT", 10, 10)
	f:Hide()
end

local function WhenLabel()
	return form.start == 0 and "Now" or Store.WhenText(form)
end

local function RefreshForm()
	local f = main.form
	f:SetShown(form ~= nil)
	if not form then
		return
	end
	f.title:SetText(form.editing and "Edit your request" or "New request")
	local d = ns.DUNGEON[form.dungeon or ""]
	local quest = form.dungeon == ns.QUEST
	local event = form.dungeon == ns.EVENT
	local byName = quest or event
	local named = byName and Store.CleanNote(form.questName) ~= ""
	for kind, b in pairs(f.kind) do
		local on = kind == Store.Kind(form)
		b:SetText(on and ("|cff40ff40" .. b.label .. "|r") or b.label)
		b:SetEnabled(on or not form.editing)
	end
	f.what:SetText(quest and "Quest" or event and "Event" or "Dungeon")
	f.dungeon:SetShown(not byName)
	f.quest:SetShown(byName)
	f.quest:SetWidth(event and 284 or 184)
	f.log:SetShown(quest)
	-- People already signed up by role (or not), so that can't change while editing.
	f.byRole:SetShown(byName and not form.editing)
	f.byRole.Sync()
	f.roleLabel:SetShown(form.any == 0)
	f.dungeon:OverrideText(d and ("%s (%d-%d)"):format(d.name, d.min, d.max) or "Choose a dungeon")
	f.when:OverrideText(WhenLabel())
	for _, role in ipairs(ns.ROLES) do
		local b = f.role[role]
		b:SetShown(form.any == 0)
		b:SetEnabled(ns.CanPlay(ns.me.class, role))
		if form.role == role then
			b:LockHighlight()
			b:SetText("|cff40ff40" .. ns.ROLE[role].name .. "|r")
		else
			b:UnlockHighlight()
			b:SetText(ns.ROLE[role].name)
		end
	end
	for _, c in ipairs(f.counters) do
		c.Sync()
	end
	local roleFits = form.any > 0 or (form.role and form[ns.ROLE[form.role].field] > 0)
	f.total:SetText(("%d players including you"):format(FormTotal())
		.. (form.role and not roleFits and "  |cffff6060No spot for your own role|r" or ""))
	f.announce:SetShown(not form.editing)
	f.announce.Sync()
	f.submit:SetText(form.editing and "Save changes" or "Post request")
	f.submit:SetEnabled((d ~= nil or named) and roleFits and true or false)
end

-- run: the request to edit, or nil for a new one of the given kind
function UI.OpenForm(run, kind)
	if not ns.guildKey then
		ns.Print(IsInGuild() and "Your guild hasn't loaded yet. Try again in a few seconds." or "You need to be in a guild.")
		return
	end
	ns.UpdateMe()
	if run then
		local mine = Actions.MySignup(run)
		form = { editing = run.id, dungeon = run.dungeon, start = run.start, tank = run.tank, healer = run.healer, dps = run.dps, any = run.any,
			questID = run.questID, questLevel = run.questLevel, questName = run.questName, role = mine and mine.role, note = run.note }
	else
		local role
		for _, r in ipairs({ "D", "H", "T" }) do
			local roles = ns.CLASS_ROLES[ns.me.class or ""]
			if roles and roles[r] then
				role = r
				break
			end
		end
		form = { start = 0, role = role, note = "", announce = false }
		SetKind(kind or ns.settings.kind)
	end
	UI.Show()
	main.form.note:SetText(form.note)
	main.form.note:SetCursorPosition(0)
	main.form.quest:SetText(form.questName)
	main.form.quest:SetCursorPosition(0)
	UI.Refresh()
end

-- Window ---------------------------------------------------------------------
local function Build()
	main = CreateFrame("Frame", "GuildRallyFrame", UIParent, "ButtonFrameTemplate")
	main:SetSize(WIDTH, HEIGHT)
	main:SetPoint("CENTER")
	main:SetFrameStrata("HIGH")
	main:SetToplevel(true)
	main:SetClampedToScreen(true)
	main:SetMovable(true)
	main:EnableMouse(true)
	main:RegisterForDrag("LeftButton")
	main:SetScript("OnDragStart", main.StartMoving)
	main:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint(1)
		ns.settings.position = { point, relative, x, y }
	end)
	local position = ns.settings.position
	if type(position) == "table" and position[1] and position[4] then
		main:ClearAllPoints()
		main:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	end
	main:SetTitle("Guild Rally")
	main:SetPortraitToAsset(ns.ICON)
	main.Inset:Hide()
	main:Hide()
	main:SetScript("OnShow", function()
		PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
		if IsInGuild() then
			C_GuildInfo.GuildRoster()
		end
		UI.Refresh()
	end)
	main:SetScript("OnHide", function()
		PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
	end)
	table.insert(UISpecialFrames, "GuildRallyFrame") -- Escape closes it

	main.level = Check(main, "Only for my level", function()
		return ns.settings.onlyMyLevel
	end, function(on)
		ns.settings.onlyMyLevel = on
		UI.Refresh()
	end)
	main.level:SetPoint("TOPLEFT", 70, -30)

	main.kind = CreateFrame("DropdownButton", nil, main, "WowStyle1DropdownTemplate")
	main.kind:SetPoint("TOPLEFT", 216, -30)
	main.kind:SetWidth(122)
	main.kind:SetupMenu(function(_, root)
		for _, entry in ipairs({ { "Everything" }, { "Dungeons", "dungeon" }, { "Quests", "quest" }, { "Guild events", "event" } }) do
			root:CreateRadio(entry[1], function()
				return ns.settings.kind == entry[2]
			end, function()
				ns.settings.kind = entry[2]
				UI.Refresh()
			end)
		end
	end)

	main.new = Button(main, "New request", 130, function()
		UI.OpenForm()
	end)
	main.new:SetPoint("TOPRIGHT", -10, -31)

	local left = Panel(main)
	left:SetPoint("TOPLEFT", 8, -62)
	left:SetPoint("BOTTOMLEFT", 8, 28)
	left:SetWidth(LEFT_WIDTH)
	local scroll = CreateFrame("ScrollFrame", nil, left, "ScrollFrameTemplate")
	main.list = scroll
	scroll:SetPoint("TOPLEFT", 6, -6)
	scroll:SetPoint("BOTTOMRIGHT", -26, 6)
	scroll.child = CreateFrame("Frame", nil, scroll)
	scroll.child:SetSize(LEFT_WIDTH - 32, 1)
	scroll:SetScrollChild(scroll.child)
	HideIdleScrollBar(scroll)
	main.empty = Text(left, "GameFontDisable", "CENTER")
	main.empty:SetWordWrap(true)
	main.empty:SetWidth(LEFT_WIDTH - 50)
	main.empty:SetPoint("CENTER")

	main.status = Text(main, "GameFontDisableSmall")
	main.status:SetPoint("BOTTOMLEFT", 12, 9)

	BuildDetail()
	BuildForm()
end

function UI.Refresh()
	if not main or not main:IsShown() then
		return
	end
	if form and form.editing and not (ns.runs[form.editing] and ns.runs[form.editing].status == "O") then
		form = nil
	end
	local list = Store.List(ns.settings.onlyMyLevel, ns.settings.kind)
	local current = selected and ns.runs[selected]
	if not current or current.status ~= "O" then
		selected = list[1] and list[1].id or nil
	end
	main.level.Sync()
	main.new:SetEnabled(ns.guildKey ~= nil)
	RefreshList(list)
	RefreshDetail()
	RefreshForm()
	if Comm.InLockdown() then
		main.status:SetText("The game pauses addon messages during dungeon fights. Changes are sent afterwards.")
	elseif Comm.QueueLength() > 0 then
		main.status:SetText("Sending...")
	else
		main.status:SetText(ns.guildName and ("%s - %d open request%s"):format(ns.guildName, #Store.List(false), #Store.List(false) == 1 and "" or "s") or "")
	end
end

function UI.Show()
	if not main then
		Build()
	end
	main:Show()
end

function UI.Open(id)
	local run = ns.runs[id]
	if not run or run.status ~= "O" then
		ns.Print("That run is no longer open.")
		return
	end
	selected, form = id, nil
	UI.Show()
	UI.Refresh()
end

function UI.Toggle()
	if main and main:IsShown() then
		main:Hide()
	else
		UI.Show()
	end
end

ns.OnChanged(function()
	UI.Refresh()
end)
