local _, ns = ...
local O = {}
ns.Options = O
ns:RegisterModule(O)
O._tag = "options"

----------------------------------------------------------------------
-- Settings page: Options > AddOns > Dungeon Ready (also /dr options).
-- Account-wide, except "Forget my ticks", which is this character only.
----------------------------------------------------------------------
local panel, content, category
local controls = {}
local W = 560

local MARKERS = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local function MarkerLabel(i)
    return ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:14|t %s"):format(i, MARKERS[i] or "?")
end
local function Percent(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end

local ARROW_MODES = {
    { "dp", "Dungeon Ready arrow" },
    { "tomtom", "TomTom arrow" },
    { "none", "No arrow" },
}
local DUNGEON_MODES = {
    { "open", "Keep it open" },
    { "fold", "Fold it up" },
    { "hide", "Hide it" },
}

-- what each change needs done
local PLANNING = { includeOptional = true, useHearth = true, levelsAbove = true, preferFly = true }
local function Apply(key)
    if ns.MinimapButton and ns.MinimapButton.ApplySettings then ns.MinimapButton.ApplySettings() end
    if ns.Arrow and ns.Arrow.ApplySettings then ns.Arrow.ApplySettings() end
    if ns.Guide and ns.Guide.ApplySettings then ns.Guide:ApplySettings() end
    if key == "markNpc" and ns.Marker and ns.Marker.Rescan then ns.Marker.Rescan() end
    if key == "dungeonMode" and ns.Guide then ns.Guide:Refresh() end
    if PLANNING[key] and ns.Planner then
        ns.Planner.ResetAnalysis()
        ns.Planner:Replan()
        ns.RequestUpdate(0)
    end
end

----------------------------------------------------------------------
-- small widgets
----------------------------------------------------------------------
local y = 0
local function Gap(n) y = y + (n or 8) end

local function Heading(text)
    Gap(10)
    local t = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 0, -y)
    t:SetText(text)
    y = y + 24
    local line = content:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetSize(W - 20, 1)
    line:SetPoint("TOPLEFT", 0, -(y - 4))
    Gap(4)
end

local function Note(text, size)
    local t = content:CreateFontString(nil, "ARTWORK", size or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", 16, -y)
    t:SetWidth(W - 40)
    t:SetJustifyH("LEFT")
    t:SetText(text)
    y = y + t:GetStringHeight() + 6
    return t
end

local function Check(key, label, sub)
    local cb = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 10, -y)
    local t = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    t:SetText(label)
    cb:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        Apply(key)
    end)
    controls[#controls + 1] = function() cb:SetChecked(ns.db[key] and true or false) end
    y = y + 26
    if sub then
        local s = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        s:SetPoint("TOPLEFT", 42, -(y - 4))
        s:SetWidth(W - 80)
        s:SetJustifyH("LEFT")
        s:SetText(sub)
        y = y + s:GetStringHeight() + 4
    end
end

-- "label    < value >": steps through a list of values
local function Stepper(key, label, values, show, sub)
    local t = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("TOPLEFT", 16, -(y + 4))
    t:SetText(label)
    local right = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    right:SetSize(24, 20)
    right:SetText(">")
    right:SetPoint("TOPLEFT", W - 60, -y)
    local val = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    val:SetWidth(150)
    val:SetPoint("RIGHT", right, "LEFT", -4, 0)
    local left = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    left:SetSize(24, 20)
    left:SetText("<")
    left:SetPoint("RIGHT", val, "LEFT", -4, 0)
    local function List() return type(values) == "function" and values() or values end
    local function Index()
        local list = List()
        for i, v in ipairs(list) do if v == ns.db[key] then return i end end
        return 1
    end
    local function Refresh() val:SetText(show(ns.db[key])) end
    local function Step(d)
        local list = List()
        local i = Index() + d
        if i < 1 then i = #list elseif i > #list then i = 1 end
        ns.db[key] = list[i]
        Refresh()
        Apply(key)
    end
    left:SetScript("OnClick", function() Step(-1) end)
    right:SetScript("OnClick", function() Step(1) end)
    controls[#controls + 1] = Refresh
    y = y + 26
    if sub then
        local s = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        s:SetPoint("TOPLEFT", 16, -(y - 4))
        s:SetWidth(W - 220)
        s:SetJustifyH("LEFT")
        s:SetText(sub)
        y = y + s:GetStringHeight() + 4
    end
end

local function Buttons(list)
    local x = 16
    for _, b in ipairs(list) do
        local btn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        btn:SetText(b[1])
        local fs = btn:GetFontString()
        btn:SetSize(math.max(120, (fs and fs:GetStringWidth() or 136) + 24), 22)
        btn:SetPoint("TOPLEFT", x, -y)
        btn:SetScript("OnClick", b[2])
        x = x + btn:GetWidth() + 8
        if x > W - 120 then x = 16; y = y + 26 end
    end
    y = y + 30
end

local function Range(from, to, step)
    local t = {}
    for v = from, to + step / 2, step do t[#t + 1] = math.floor(v * 100 + 0.5) / 100 end
    return t
end

----------------------------------------------------------------------
-- the page
----------------------------------------------------------------------
local function Build()
    panel = CreateFrame("Frame", "DungeonReadyOptions")
    panel.name = "Dungeon Ready"
    panel:Hide()

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("|cffe8b04aDungeon|r Ready")
    local ver = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    ver:SetPoint("LEFT", title, "RIGHT", 10, -2)
    ver:SetText("v" .. ns.VERSION)
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.MEDIA .. "logo")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPRIGHT", -36, -6)

    local scroll = CreateFrame("ScrollFrame", "DungeonReadyOptionsScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -52)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W, 1000)
    scroll:SetScrollChild(content)

    Heading("General")
    Note("|cffe8b04a/dr|r  open the guide (the dungeon list when all is done)\n|cffe8b04a/dr pick|r  choose dungeons\n|cffe8b04a/dr next|r  mark the step done\n|cffe8b04a/dr replan|r  plan the route again\n|cffe8b04a/dr arrow|r  show or hide the arrow\n|cffe8b04a/dr pass|r  mark a pass or cave entrance where you stand\n|cffe8b04a/dr group|r  who in your group uses Dungeon Ready\n|cffe8b04a/dr options|r  this page", "GameFontHighlight")
    Check("showMinimap", "Show minimap button")
    Check("reopen", "Open the guide again after login or reload", "If it was open when you left.")

    Heading("Navigation")
    Stepper("arrowMode", "Arrow to use", function()
        local t = {}
        for _, m in ipairs(ARROW_MODES) do
            if m[1] ~= "tomtom" or (ns.Waypoint and ns.Waypoint.HasTomTom()) or ns.db.arrowMode == "tomtom" then t[#t + 1] = m[1] end
        end
        return t
    end, function(v)
        for _, m in ipairs(ARROW_MODES) do if m[1] == v then return m[2] end end
        return v
    end, (ns.Waypoint and ns.Waypoint.HasTomTom()) and "TomTom: stepping between spots and the count under the arrow only show on the Dungeon Ready arrow."
        or "TomTom is not installed, so it is not in the list.")
    Check("mapPin", "Mark on the world map")
    Check("miniPin", "Mark on the minimap", "Where the arrow points, when it is within what the minimap shows.")
    Check("miniPinEdge", "  ...and on the rim when it is further away", "A small, faint mark on the edge, in the direction to go.")
    Check("taxiHint", "Arrow on the flight map", "Points at the flight path to pick.")
    Stepper("arrowScale", "Arrow size", Range(0.6, 1.6, 0.1), Percent)
    Check("arrowLock", "Lock arrow position")

    Heading("Guide window")
    Check("combatFold", "Fold up in combat, open again after")
    Check("onTheWay", "Show the \"On the way\" box", "Open objectives you pass on the way to the next step.")
    Stepper("upNext", "Steps shown under \"Up next\"", Range(2, 8, 1), tostring)
    Stepper("windowScale", "Window size", Range(0.7, 1.5, 0.1), Percent)
    Check("windowLock", "Lock window position")

    Heading("Inside a dungeon")
    Stepper("dungeonMode", "Guide window in a dungeon", { "open", "fold", "hide" }, function(v)
        for _, m in ipairs(DUNGEON_MODES) do if m[1] == v then return m[2] end end
        return v
    end)
    Check("warnEnter", "Warn when you go in with quests missing")

    Heading("Targeting")
    Check("markNpc", "Mark the NPC you're looking for", "An arrow over its nameplate when it's close.")
    Stepper("raidMarker", "Raid marker from the Target button", Range(1, 8, 1), MarkerLabel)
    Check("alertSound", "Sound and chat message when it's close")
    Check("autoGossip", "Choose quest talk options for me", "When a step says what to choose in a talk (hold Shift to choose yourself).")
    Check("hearthPopup", "Hearthstone button when it is the quickest way", "A button on the screen when the way on starts with your hearthstone.")
    Check("altPopup", "Ask when two ways are about as quick", "The boat or on foot, say - when each gives you a flight path of its own.")
    Check("autoQuestPopup", "Show quests another addon took for me", "While you follow Dungeon Ready: a list of quests accepted automatically (Zygor, Questie...) that are not in your plan, ready to abandon.")
    Check("sidePopup", "Offer quests of other dungeons where you are", "A box when quests for a dungeon you have not chosen start right where you are - do them now as a side trip.")

    Heading("Planning")
    Check("includeOptional", "Include optional quests", "Long attunement chains and rare book drops.")
    Check("useHearth", "Use the hearthstone in routes")
    Check("preferFly", "Fly between Stormwind and Ironforge, not the tram", "When you have both flight paths and the gold. A bit slower, but no loading screens - and you can sit back on the way.")
    Stepper("levelsAbove", "Show a dungeon as \"almost\" this many levels early", Range(0, 6, 1), tostring)

    Heading("Sharing")
    Note("Other players with Dungeon Ready get what your addon has learned, without any chat messages.", "GameFontDisableSmall")
    Check("shareGroup", "Share with my group", "Which dungeon quests each of you has, and passes and cave entrances.")
    Check("shareGuild", "Share with my guild", "Passes and cave entrances, and a note when a new version is out.")
    Check("shareNotify", "Tell me when I get something new", "One line in the chat.")
    Check("updatePopup", "Show a window when a newer version is out", "With the download link to copy. Once per version.")
    -- guildies with Dungeon Ready: filled in when the page is shown
    local who = Note("", "GameFontHighlightSmall")
    local whoY = y
    local function FillWho()
        if not (ns.Comm and ns.Comm.GuildUsers) then return end
        if not (IsInGuild and IsInGuild()) then who:SetText("|cff9d9d9dNot in a guild.|r") return end
        local list, on, names = ns.Comm.GuildUsers(), 0, {}
        for _, u in ipairs(list) do
            if u.online then
                on = on + 1
                if on <= 12 then names[#names + 1] = ("|cff73d973%s|r |cff9d9d9d%s|r"):format(u.name, u.ver or "") end
            end
        end
        if on > 12 then names[#names + 1] = ("and %d more"):format(on - 12) end
        if #list == 0 then
            who:SetText("Guildies with Dungeon Ready: |cff9d9d9dnone heard from yet (they show up when they log in).|r")
        else
            who:SetText(("Characters in your guild with Dungeon Ready: |cffe8b04a%d|r, %d online now  |cff9d9d9d(/dr guild lists them all)|r\n%s")
                :format(#list, on, table.concat(names, ",  ")))
        end
    end
    controls[#controls + 1] = function() if ns.Comm then ns.Comm.AskRoster() end; FillWho() end
    y = whoY + 40 -- room for the list (three lines)

    Heading("Reset")
    Buttons({
        { "Reset window and arrow positions", function()
            wipe(ns.db.window)
            for _, n in ipairs({ "DungeonReadyGuide", "DungeonReadyPicker" }) do
                local f = _G[n]
                if f then f:ClearAllPoints(); f:SetPoint("CENTER") end
            end
            if ns.Arrow then ns.Arrow.ResetPosition() end
            if ns.Guide and not InCombatLockdown() then ns.Guide:UpdateTargetButton() end
            ns.Print("windows and arrow moved back.")
        end },
        { "Forget my ticks (this character)", function()
            wipe(ns.cdb.manual); wipe(ns.cdb.skipQuest)
            ns.Planner:Replan()
            ns.Print("ticks and skipped quests forgotten for this character.")
        end },
        { "Forget learned flight paths", function()
            wipe(ns.cdb.known)
            ns.Planner:Replan()
            ns.Print("flight paths forgotten. Open the flight map at a flight master to learn them again.")
        end },
    })

    Heading("About")
    Note("Dungeon Ready is made by |cffe8b04aNymalt Produksjon|r.", "GameFontHighlight")
    Note("Quest data: QuestieDB (GPLv3, the Questie team) and Wowhead.")
    local link = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    link:SetSize(320, 20)
    link:SetPoint("TOPLEFT", 22, -y)
    link:SetAutoFocus(false)
    link:SetText("https://nymalt.no/en/addons/dungeon-ready/")
    link:SetCursorPosition(0)
    link:SetScript("OnTextChanged", function(self, user) if user then self:SetText("https://nymalt.no/en/addons/dungeon-ready/") end end)
    link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local hint = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetPoint("LEFT", link, "RIGHT", 10, 0)
    hint:SetText("Click and press Ctrl+C to copy")
    y = y + 30

    Heading("About the maker")
    Note("|cffe8b04aBartur|r - once the Night Elf priest of |cffff6060The Flaming Ruby|r, Argent Dawn.", "GameFontHighlight")
    Note("Playing since the launch of Vanilla: raiding with Whispering Shadows and Suicidal Noobs (server-first Ragnaros), "
        .. "The Flaming Ruby from The Burning Crusade on, server-first Naxxramas and |cffa335eeConqueror of Naxxramas|r in Wrath, "
        .. "and raiding on until Cataclysm. Then Mythic+ on Retail, every Alliance class to 60 in Season of Discovery, "
        .. "and Bartur to 60 in Hardcore - still alive. On Argent Dawn also known as Heldina, Lily and Knurr.")
    Note("Now at home in Forever as |cffe8b04aBartur Duskwhisper|r, playing because it's fun. Say hi if you meet him!")

    content:SetHeight(y + 20)
    panel:SetScript("OnShow", function()
        for _, f in ipairs(controls) do f() end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "Dungeon Ready")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function O.Open()
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel) -- twice: the first call only opens the frame
    end
end

function O:Init()
    local ok, err = pcall(Build)
    if not ok then ns.Print("settings page could not be made: %s", tostring(err)) end
end
