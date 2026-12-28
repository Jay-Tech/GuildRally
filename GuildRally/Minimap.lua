local _, ns = ...

local Map = {}
ns.Minimap = Map
local button

local function ShowTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:SetText("Guild Rally", 1, 1, 1)
	local list = ns.Store.List(false)
	for i = 1, math.min(#list, 6) do
		local run = list[i]
		local need = ns.Store.NeedText(ns.Store.Lineup(run))
		GameTooltip:AddDoubleLine(ns.Store.Title(run) .. "  |cff909090" .. ns.Store.WhenText(run) .. "|r", need or "|cff40c040Full|r")
	end
	if #list == 0 then
		GameTooltip:AddLine("No open runs", 0.6, 0.6, 0.6)
	elseif #list > 6 then
		GameTooltip:AddLine(("and %d more"):format(#list - 6), 0.6, 0.6, 0.6)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Left-click: open   Right-click: options   Drag: move", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function OptionsMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Guild Rally")
		root:CreateButton("Request a dungeon run", function()
			ns.UI.OpenForm()
		end)
		root:CreateButton("Request a quest group", function()
			ns.UI.OpenForm(nil, "quest")
		end)
		root:CreateButton("Create a guild event", function()
			ns.UI.OpenForm(nil, "event")
		end)
		root:CreateDivider()
		local function Option(label, key, apply)
			root:CreateCheckbox(label, function()
				return ns.settings[key]
			end, function()
				ns.settings[key] = not ns.settings[key]
				if apply then
					apply()
				end
			end)
		end
		Option("Tell me about new runs for my level", "notify")
		Option("Remind me 15 minutes before a run", "remind")
		Option("Play sounds", "sound")
		Option("Show minimap button", "minimap", Map.Update)
	end)
end

local function Click(owner, mouseButton)
	if mouseButton == "RightButton" then
		OptionsMenu(owner)
	else
		ns.UI.Toggle()
	end
end

local function Place()
	local angle = math.rad(ns.settings.angle)
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER",
		math.cos(angle) * (Minimap:GetWidth() / 2 + 5), math.sin(angle) * (Minimap:GetHeight() / 2 + 5))
end

local function Drag()
	local mx, my = Minimap:GetCenter()
	local x, y = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	ns.settings.angle = math.deg(math.atan2(y / scale - my, x / scale - mx)) % 360
	Place()
end

function Map.Create()
	button = CreateFrame("Button", "GuildRallyMinimapButton", Minimap)
	button:SetSize(31, 31)
	-- Fixed, because Forever otherwise lifts the minimap over its own buttons.
	button:SetFrameStrata("MEDIUM")
	button:SetFixedFrameStrata(true)
	button:SetFrameLevel(8)
	button:SetFixedFrameLevel(true)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetSize(24, 24)
	back:SetPoint("CENTER")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER")
	icon:SetTexture(ns.ICON)
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	button.count:SetPoint("BOTTOMRIGHT", -2, 2)
	button:SetScript("OnClick", Click)
	button:SetScript("OnEnter", ShowTooltip)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", Drag)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	Place()
	Map.Update()
end

function Map.Update()
	if button then
		button:SetShown(ns.settings.minimap)
		local n = #ns.Store.List(false)
		button.count:SetText(n > 0 and n or "")
	end
end
ns.OnChanged(Map.Update)

-- The client looks this name up from the .toc, so it has to be global.
function GuildRally_OnAddonCompartmentClick(_, mouseButton)
	Click(UIParent, mouseButton)
end

SLASH_GUILDRALLY1 = "/rally"
SLASH_GUILDRALLY2 = "/guildrally"
SlashCmdList["GUILDRALLY"] = function(text)
	local command = strtrim(text or ""):lower()
	if command == "" then
		ns.UI.Toggle()
	elseif command == "new" then
		ns.UI.OpenForm()
	elseif command == "quest" or command == "event" then
		ns.UI.OpenForm(nil, command)
	elseif command == "minimap" then
		ns.settings.minimap = not ns.settings.minimap
		Map.Update()
		ns.Print(ns.settings.minimap and "Minimap button shown." or "Minimap button hidden. Type /rally minimap to bring it back.")
	elseif command == "sync" then
		ns.Print(ns.Comm.Hello(false) and "Asked your guild for the latest runs." or "Synced less than a minute ago, or your guild hasn't loaded yet.")
	else
		ns.Print("/rally opens the window. Also: /rally new, /rally quest, /rally event, /rally minimap, /rally sync")
	end
end
