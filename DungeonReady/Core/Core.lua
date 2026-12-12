local ADDON, ns = ...
ns.VERSION = "0.11.80"
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
-- Key Bindings menu (Bindings.xml)
BINDING_HEADER_DUNGEONREADY = "Dungeon Ready"
_G["BINDING_NAME_CLICK DungeonReadyTargetButton:LeftButton"] = "Target and mark the quest NPC"

----------------------------------------------------------------------
-- Errors and slow work: kept in the saved settings (db.errors, db.slow)
-- so they can be read after a reload. Each error is shown once; one that
-- keeps coming back turns that part off until the next reload, so the
-- game never chokes on a flood of the same error.
----------------------------------------------------------------------
local errCount, broken, warned = {}, {}, {}
local MAX_REPEAT = 25
local SLOW_MS = 40
local function LogError(tag, err)
    err = tostring(err)
    local key = tag .. ": " .. err
    errCount[key] = (errCount[key] or 0) + 1
    local db = ns.db
    if db then
        db.errors = db.errors or {}
        local e = db.errors[key]
        if not e then
            local n = 0; for _ in pairs(db.errors) do n = n + 1 end
            if n < 30 then
                e = { first = date and date("%Y-%m-%d %H:%M:%S") or "", version = ns.VERSION, count = 0,
                      stack = debugstack and debugstack(3, 12, 0) or nil }
                db.errors[key] = e
            end
        end
        if e then e.count = e.count + 1; e.last = date and date("%Y-%m-%d %H:%M:%S") or "" end
    end
    if errCount[key] == 1 then geterrorhandler()(err) end
    if errCount[key] >= MAX_REPEAT and not broken[tag] then
        broken[tag] = true
        ns.Print("|cffff6060a part of the addon (%s) kept failing and is off until /reload.|r", tag)
    end
end
ns.LogError = LogError

-- call fn safely: errors logged (see above), slow calls noted
function ns.Safe(tag, fn, ...)
    if broken[tag] then return end
    local t0 = debugprofilestop and debugprofilestop()
    local ok, err = pcall(fn, ...)
    if not ok then LogError(tag, err) end
    if t0 then
        local ms = debugprofilestop() - t0
        if ms > SLOW_MS and ns.db then
            ns.db.slow = ns.db.slow or {}
            local sl = ns.db.slow[tag] or { count = 0, max = 0 }
            sl.count, sl.max, sl.version = sl.count + 1, math.max(sl.max, ms), ns.VERSION
            ns.db.slow[tag] = sl
            if ms > 250 and not warned[tag] then
                warned[tag] = true
                ns.Print("|cffff9050%s took %d ms (noted for the developer).|r", tag, ms)
            end
        end
    end
    return ok, err
end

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
    for i, fn in ipairs(handlers[event]) do
        ns.Safe(event .. "#" .. i, fn, ...)
    end
end)

function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    DEFAULT_CHAT_FRAME:AddMessage("|cffe8b04aDungeon Ready|r: " .. tostring(msg))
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
    vias = {},         -- [target key(#n)] = { {map,x,y}, ... }: ways to a target (/dr via)
    viaEdit = {},      -- [target key] = the way /dr via adds to now
    flightNpc = {},    -- [nodeID] = name of the flight master there
    flightTimes = {},  -- ["from>to" nodeIDs] = seconds the flight took
    guildUsers = {},   -- [name] = { ver, seen }: guildies we have heard from with Dungeon Ready
    -- settings (Options > AddOns > Dungeon Ready)
    showMinimap = true,     -- minimap button
    reopen = true,          -- open the guide again after login / reload if it was open
    arrowMode = "dp",       -- "dp" (our arrow) | "tomtom" | "none"
    mapPin = true,          -- Dungeon Ready mark on the world map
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
    autoGossip = true,      -- choose the talk option a quest step needs
    hearthPopup = true,     -- a hearthstone button when it is the quickest way
    raidMarker = 4,         -- set by the Target button (1 star ... 8 skull)
    alertSound = true,      -- sound + chat line when that NPC is close
    includeOptional = false,-- long chains and rare drops in the route too
    useHearth = true,       -- hearthstone in routes
    levelsAbove = 3,        -- a dungeon shows as "almost" up to this many levels early
    shareGroup = true,      -- share quest status and learned ways with your group
    shareGuild = true,      -- share learned ways with your guild (and hear about new versions)
    shareNotify = true,     -- a chat line when others gave you new ways
    updatePopup = true,     -- a window with the download link when a newer version is out
    miniPinEdge = false,    -- far targets as a small mark on the rim of the minimap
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
    for i, m in ipairs(ns.modules) do
        if m.Refresh then ns.Safe("refresh " .. (m._tag or ("module " .. i)), m.Refresh, m) end
    end
end

----------------------------------------------------------------------
-- The addon was called Dungeon Prep (0.10 and older, folder DungeonPrep).
-- Take its settings over once, and turn the old one off. Only ours: another
-- addon of the same name exists, made by someone else.
----------------------------------------------------------------------
local OLD = "DungeonPrep"
local function Meta(addon, field)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not get then return end
    local ok, v = pcall(get, addon, field)
    return ok and v or nil
end
local function OldIsOurs() return Meta(OLD, "Author") == "Nymalt Produksjon" end
local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

local function TakeOverOld()
    if not OldIsOurs() then return false end
    local moved = false
    if DungeonReadyDB == nil and type(_G.DungeonPrepDB) == "table" then
        DungeonReadyDB = Copy(_G.DungeonPrepDB); moved = true
    end
    if DungeonReadyCharDB == nil and type(_G.DungeonPrepCharDB) == "table" then
        DungeonReadyCharDB = Copy(_G.DungeonPrepCharDB); moved = true
    end
    return moved
end

local function TurnOffOld()
    if not OldIsOurs() then return end
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded)(OLD)
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    if disable then pcall(disable, OLD) end
    if not loaded then return end
    -- it runs this session too: hide it, and ask for a reload
    for _, n in ipairs({ "DungeonPrepGuide", "DungeonPrepPicker", "DungeonPrepArrow", "DungeonPrepMinimapButton",
                         "DungeonPrepTargetButton", "DungeonPrepMapPin", "DungeonPrepMiniPin" }) do
        local f = _G[n]
        if f and f.Hide and not (InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected()) then f:Hide() end
    end
    if StaticPopupDialogs and StaticPopup_Show then
        StaticPopupDialogs.DUNGEONREADY_RENAMED = {
            text = "|cffe8b04aDungeon Prep|r is now called |cffe8b04aDungeon Ready|r.\n\n"
                .. "Your settings have come along, and the old addon is turned off. Reload to finish.\n\n"
                .. "|cff9d9d9dYou can delete the folder AddOns\\DungeonPrep afterwards.|r",
            button1 = "Reload", button2 = "Later",
            OnAccept = function() ReloadUI() end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        C_Timer.After(4, function() StaticPopup_Show("DUNGEONREADY_RENAMED") end)
    end
end

ns:On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    local moved = TakeOverOld()
    DungeonReadyDB = Fill(DungeonReadyDB or {}, DB_DEFAULTS)
    DungeonReadyCharDB = Fill(DungeonReadyCharDB or {}, CHAR_DEFAULTS)
    ns.db, ns.cdb = DungeonReadyDB, DungeonReadyCharDB
    -- older versions numbered the steps and matched quests by title on other
    -- data: forget those ticks and links, they point at the wrong steps now
    if (DungeonReadyCharDB.dataFormat or 0) < 2 then
        DungeonReadyCharDB.manual, DungeonReadyCharDB.questAlias = {}, {}
        DungeonReadyCharDB.dataFormat = 2
    end
    -- "open the guide again after login": off = start closed
    if not DungeonReadyDB.reopen then
        DungeonReadyCharDB.guideShown, DungeonReadyCharDB.pickerShown = false, false
    end
    ns.BuildData()
    -- ways you made that are now built in (same target, ending at the same
    -- spot): the built-in one is used, with any fixes made to it
    for k, l in pairs(DungeonReadyDB.vias or {}) do
        local seed = ns.VIAS and ns.VIAS[k]
        local a, b = l[#l], seed and seed[#seed]
        if a and b and a.map == b.map and math.abs(a.x - b.x) < 0.2 and math.abs(a.y - b.y) < 0.2 then
            DungeonReadyDB.vias[k] = nil
        end
    end
    TurnOffOld()
    if moved then
        C_Timer.After(6, function() ns.Print("Dungeon Prep is now |cffe8b04aDungeon Ready|r - your settings came along. The command is now |cffe8b04a/dr|r.") end)
    elseif not next(DungeonReadyCharDB.selected) then
        C_Timer.After(8, function() ns.Print("type |cffe8b04a/dr|r (or click the minimap button) to choose your dungeons.") end)
    end
    for _, m in ipairs(ns.modules) do
        if m.Init then ns.Safe("init " .. (m._tag or "module"), m.Init, m) end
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
    if ns.AddExtraSteps then ns.AddExtraSteps() end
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

-- The modern client hides some unit facts (names, GUIDs) as "secret values"
-- inside dungeons and in combat: an addon may pass them on, but not read them.
-- True for such a value: then leave it alone.
function ns.Secret(v)
    return v ~= nil and issecretvalue ~= nil and issecretvalue(v) == true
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
SLASH_DUNGEONREADY1, SLASH_DUNGEONREADY2 = "/dr", "/dungeonready"
SlashCmdList.DUNGEONREADY = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then
        -- the guide while there is something to do; else the dungeon list
        if #ns.Planner.Selected() > 0 and ns.Planner.Current() then ns.Guide:Show() else ns.Picker:Toggle() end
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
    elseif msg == "errors" then
        local n = 0
        for k, e in pairs(ns.db.errors or {}) do n = n + 1; ns.Print("%dx %s", e.count or 0, k) end
        for k, sl in pairs(ns.db.slow or {}) do ns.Print("slow: %s %dx, max %d ms", k, sl.count, sl.max) end
        if n == 0 then ns.Print("no errors noted.") end
    elseif msg == "errors clear" then
        ns.db.errors, ns.db.slow = nil, nil
        ns.Print("error notes cleared.")
    elseif msg == "popup reset" then
        ns.ItemPopup.ResetPosition()
        ns.Print("the quest item window is back in the middle of the screen.")
    elseif msg == "popup" then
        ns.db.itemPopup = ns.db.itemPopup == false
        ns.Print("window for items that start a quest: %s", ns.db.itemPopup and "on" or "off")
        ns.ItemPopup.Check()
    elseif msg == "here" then
        ns.Travel.PrintHere()
    elseif msg == "group" then
        ns.Comm.PrintGroup()
    elseif msg == "guild" then
        ns.Comm.PrintGuild()
    elseif msg == "rec" or msg:match("^rec ") then
        if ns.Travel then ns.Travel.Record(msg:match("^rec%s*(.*)$")) end
    elseif msg == "route" then
        if ns.Travel then ns.Travel.DebugRoute() end
    elseif msg == "pin" then
        ns.Arrow.DebugPin()
    elseif msg == "pass" then
        ns.Travel.MarkPass()
    elseif msg == "via" or msg:match("^via ") then
        ns.Guide.MarkVia(msg:match("^via%s+(%S+)"))
    elseif msg == "options" or msg == "config" or msg == "settings" then
        if ns.Options then ns.Options.Open() end
    elseif msg == "reset" then
        wipe(ns.cdb.manual); wipe(ns.cdb.skipQuest)
        ns.Print("Manual checks and skipped quests reset.")
        ns.Planner:Replan()
    else
        ns.Print("version %s", ns.VERSION)
        ns.Print("/dr - open guide (or dungeons)   /dr pick - choose dungeons   /dr guide - show/hide guide   /dr next - mark step done")
        ns.Print("/dr arrow - show/hide the direction arrow")
        ns.Print("/dr plates - arrow over the quest NPC (friendly nameplates on/off)")
        ns.Print("/dr replan - rebuild route   /dr flights - known flight paths   /dr reset - clear manual checks")
        ns.Print("/dr options - settings (also in Options > AddOns > Dungeon Ready)")
        ns.Print("/dr pass - mark the pass (or cave entrance) you stand in; saved when you ride through")
        ns.Print("/dr group - who in your group uses Dungeon Ready   /dr guild - who in your guild does")
        ns.Print("/dr via - save a way point on the way to the current target (tunnels, stairs); /dr via new | undo | clear")
    end
end
