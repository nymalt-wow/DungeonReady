local ADDON, ns = ...
ns.VERSION = "0.10.12"
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
-- Key Bindings menu (Bindings.xml)
BINDING_HEADER_DUNGEONPREP = "Dungeon Prep"
_G["BINDING_NAME_CLICK DungeonPrepTargetButton:LeftButton"] = "Target and mark the quest NPC"

----------------------------------------------------------------------
-- Event bus
----------------------------------------------------------------------
local handlers, bus = {}, CreateFrame("Frame")
function ns:On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        pcall(bus.RegisterEvent, bus, event) -- unknown events on this client are ignored
    end
    table.insert(handlers[event], fn)
end
bus:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do
        local ok, err = pcall(fn, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    DEFAULT_CHAT_FRAME:AddMessage("|cffe8b04aDungeon Prep|r: " .. tostring(msg))
end

-- safe call: returns the first result, or nil when the API is missing/errors
function ns.Try(fn, ...)
    if not fn then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

----------------------------------------------------------------------
-- Saved variables
----------------------------------------------------------------------
local DB_DEFAULTS = {
    flights = {},      -- [faction] = { [nodeID] = { name, map, x, y } } all flight masters seen
    window = {},
    minimapAngle = 210,
    passes = {},       -- learned ways between zones: { a, b, map, x, y }
    caves = {},        -- [caveMapID] = { map, x, y }: learned cave entrances
    portals = {},      -- [dungeonKey] = { map, x, y }: where you really walk into the dungeon
    guildUsers = {},   -- [name] = { ver, seen }: guildies we have heard from with Dungeon Prep
    -- settings (Options > AddOns > Dungeon Prep)
    showMinimap = true,     -- minimap button
    reopen = true,          -- open the guide again after login / reload if it was open
    arrowMode = "dp",       -- "dp" (our arrow) | "tomtom" | "none"
    mapPin = true,          -- Dungeon Prep mark on the world map
    miniPin = true,         -- ... and on the minimap
    taxiHint = true,        -- arrow on the flight map
    arrowScale = 1,
    arrowLock = false,
    combatFold = true,      -- fold the guide up in combat, open it again after
    onTheWay = true,        -- the "On the way" box
    upNext = 4,             -- steps under "Up next"
    windowScale = 1,
    windowLock = false,
    dungeonMode = "fold",   -- guide inside a dungeon: "open" | "fold" | "hide"
    warnEnter = true,       -- warn when you go in with quests missing
    markNpc = true,         -- nameplate arrow on the NPC you look for
    raidMarker = 4,         -- set by the Target button (1 star ... 8 skull)
    alertSound = true,      -- sound + chat line when that NPC is close
    includeOptional = false,-- long chains and rare drops in the route too
    useHearth = true,       -- hearthstone in routes
    levelsAbove = 3,        -- a dungeon shows as "almost" up to this many levels early
    shareGroup = true,      -- share quest status and learned ways with your group
    shareGuild = true,      -- share learned ways with your guild (and hear about new versions)
    shareNotify = true,     -- a chat line when others gave you new ways
    updatePopup = true,     -- a window with the download link when a newer version is out
}
local CHAR_DEFAULTS = {
    known = {},        -- [nodeID] = true: flight paths this character has
    bind = nil,        -- { name, map, x, y } hearthstone location
    selected = {},     -- [dungeonKey] = true
    ignored = {},      -- [dungeonKey] = true: hidden in the picker (this character only)
    manual = {},       -- [stepUid] = true (done) | false (not done)
    skipQuest = {},    -- [questID] = true: quests the player chose to skip
    showPicker = true,
    pickerShown = false,
    guideShown = true,
    questAlias = {},
    includeQuest = {}, -- [questID] = true: a hard quest you chose to do anyway
}

local function Fill(t, defaults)
    for k, v in pairs(defaults) do
        if t[k] == nil then
            t[k] = type(v) == "table" and Fill({}, v) or v
        end
    end
    return t
end

----------------------------------------------------------------------
-- Modules: registered by every file, initialised after the saved
-- variables are loaded, refreshed by ns.Update()
----------------------------------------------------------------------
ns.modules = {}
function ns:RegisterModule(m) table.insert(self.modules, m) end

local pending
function ns.RequestUpdate(delay)
    if pending then return end
    pending = true
    C_Timer.After(delay or 0.3, function()
        pending = false
        ns.Update()
    end)
end

function ns.Update()
    for _, m in ipairs(ns.modules) do
        if m.Refresh then
            local ok, err = pcall(m.Refresh, m)
            if not ok then geterrorhandler()(err) end
        end
    end
end

ns:On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    DungeonPrepDB = Fill(DungeonPrepDB or {}, DB_DEFAULTS)
    DungeonPrepCharDB = Fill(DungeonPrepCharDB or {}, CHAR_DEFAULTS)
    ns.db, ns.cdb = DungeonPrepDB, DungeonPrepCharDB
    -- older versions numbered the steps and matched quests by title on other
    -- data: forget those ticks and links, they point at the wrong steps now
    if (DungeonPrepCharDB.dataFormat or 0) < 2 then
        DungeonPrepCharDB.manual, DungeonPrepCharDB.questAlias = {}, {}
        DungeonPrepCharDB.dataFormat = 2
    end
    -- "open the guide again after login": off = start closed
    if not DungeonPrepDB.reopen then
        DungeonPrepCharDB.guideShown, DungeonPrepCharDB.pickerShown = false, false
    end
    ns.BuildData()
    if not next(DungeonPrepCharDB.selected) then
        C_Timer.After(8, function() ns.Print("type |cffe8b04a/dp|r (or click the minimap button) to choose your dungeons.") end)
    end
    for _, m in ipairs(ns.modules) do
        if m.Init then
            local ok, err = pcall(m.Init, m)
            if not ok then geterrorhandler()(err) end
        end
    end
end)

ns:On("PLAYER_ENTERING_WORLD", function() ns.RequestUpdate(1) end)
-- the game hides every frame on /reload and logout: that is not the player closing them
ns:On("PLAYER_LOGOUT", function() ns.loggingOut = true end)

----------------------------------------------------------------------
-- Data: ns.DUNGEON_LIST (Data\Generated.lua) -> ns.dungeons[key]
-- Every step gets a stable uid: "<dungeon>:<quest>:<type>:<n>"
----------------------------------------------------------------------
ns.dungeons, ns.dungeonOrder = {}, {}
function ns.BuildData()
    for _, d in ipairs(ns.DUNGEON_LIST or {}) do
        local nth = {}
        for i, s in ipairs(d.steps) do
            -- by quest and step type, so a data rebuild keeps your ticks
            local base = d.key .. ":" .. (s.quest or 0) .. ":" .. (s.type or "?")
            nth[base] = (nth[base] or 0) + 1
            s.uid = base .. ":" .. nth[base]
            s.dungeon = d
            s.index = i
        end
        ns.dungeons[d.key] = d
        table.insert(ns.dungeonOrder, d.key)
    end
    if ns.ApplyOverrides then ns.ApplyOverrides() end
end

-- where you walk into a dungeon: the learned portal, else the written entrance
-- (often the mouth of the cave the portal is in)
function ns.Entrance(d)
    local seed = d and ns.PORTALS and ns.PORTALS[d.key]
    local p = d and ns.db and ns.db.portals and ns.db.portals[d.key]
    if p and p.map and p.x then
        -- learned before we knew it was under ground: take that from the written one
        if p.cave == nil and seed and seed.cave and p.map == seed.map
            and math.abs(p.x - seed.x) < 3 and math.abs(p.y - seed.y) < 3 then
            return { map = p.map, x = p.x, y = p.y, cave = seed.cave }
        end
        return p
    end
    if seed then return seed end
    return d and d.entrance
end

function ns.QuestTitle(q, d)
    if not q or q == 0 then return end
    local t = ns.Try(C_QuestLog and C_QuestLog.GetTitleForQuestID, q)
    if t and t ~= "" then return t end
    if d and d.titles and d.titles[q] then return d.titles[q] end
    if ns.QUEST_NAMES and ns.QUEST_NAMES[q] then return ns.QUEST_NAMES[q] end
    if ns.Questie and ns.Questie.QuestName then
        local n = ns.Questie.QuestName(q)
        if n then return n end
    end
    return "Quest #" .. q
end

function ns.PlayerFaction() return UnitFactionGroup("player") end
function ns.PlayerClass() return select(2, UnitClass("player")) end

-- A step this character can do at all (faction, class)
function ns.StepVisible(s)
    if s.faction and s.faction ~= ns.PlayerFaction() then return false end
    if s.class and s.class ~= ns.PlayerClass() then return false end
    if s.classes then
        local me = ns.PlayerClass()
        for _, c in ipairs(s.classes) do if c == me then return true end end
        return false
    end
    return true
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_DUNGEONPREP1, SLASH_DUNGEONPREP2 = "/dp", "/dungeonprep"
SlashCmdList.DUNGEONPREP = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then
        if #ns.Planner.Selected() > 0 then ns.Guide:Show() else ns.Picker:Toggle() end
    elseif msg == "pick" or msg == "dungeons" then
        if ns.Picker then ns.Picker:Toggle() end
    elseif msg == "guide" then
        if ns.Guide then ns.Guide:Toggle() end
    elseif msg == "next" then
        if ns.Guide then ns.Guide:MarkCurrent(true) end
    elseif msg == "replan" then
        if ns.Planner then ns.Planner:Replan() end
    elseif msg == "flights" then
        local n = 0
        for id in pairs(ns.cdb.known) do
            n = n + 1
            local f = ns.Travel and ns.Travel.FlightInfo(id)
            ns.Print("  %s", f and f.name or ("#" .. id))
        end
        ns.Print("%d known flight paths. Open the flight map at any flight master to update.", n)
    elseif msg == "debug mark" then
        ns.Marker.debug = not ns.Marker.debug
        ns.Print("marker debug %s", ns.Marker.debug and "on" or "off")
    elseif msg == "arrow" then
        ns.Arrow.Toggle()
    elseif msg == "plates" then
        ns.Marker.TogglePlates()
    elseif msg == "here" then
        ns.Travel.PrintHere()
    elseif msg == "group" then
        ns.Comm.PrintGroup()
    elseif msg == "guild" then
        ns.Comm.PrintGuild()
    elseif msg == "pass" then
        ns.Travel.MarkPass()
    elseif msg == "options" or msg == "config" or msg == "settings" then
        if ns.Options then ns.Options.Open() end
    elseif msg == "reset" then
        wipe(ns.cdb.manual); wipe(ns.cdb.skipQuest)
        ns.Print("Manual checks and skipped quests reset.")
        ns.Planner:Replan()
    else
        ns.Print("version %s", ns.VERSION)
        ns.Print("/dp - open guide (or dungeons)   /dp pick - choose dungeons   /dp guide - show/hide guide   /dp next - mark step done")
        ns.Print("/dp arrow - show/hide the direction arrow")
        ns.Print("/dp plates - arrow over the quest NPC (friendly nameplates on/off)")
        ns.Print("/dp replan - rebuild route   /dp flights - known flight paths   /dp reset - clear manual checks")
        ns.Print("/dp options - settings (also in Options > AddOns > Dungeon Prep)")
        ns.Print("/dp pass - mark the pass (or cave entrance) you stand in; saved when you ride through")
        ns.Print("/dp group - who in your group uses Dungeon Prep   /dp guild - who in your guild does")
    end
end
