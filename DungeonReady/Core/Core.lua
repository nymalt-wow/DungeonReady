local ADDON, ns = ...
ns.VERSION = "0.11.287"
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

-- the developer's own tools (recording ways, flight map dumps, timings in
-- the chat): only with the Dungeon Ready (dev) addon on. Everyone else
-- gets the guide - and a way to send an error report.
function ns.IsDev()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return f and f("DungeonReadyDev") and true or false
end
local DEV_CMDS = { why = true, ["debug mark"] = true, nofly = true, taxi = true, autoq = true, here = true, rec = true,
    route = true, pin = true, pass = true, via = true }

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
            if ms > 250 and not warned[tag] and ns.IsDev() then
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
    sidePopup = true,
    altPopup = true,        -- ask when two ways are about as quick (each its own flight path)
    autoQuestPopup = true,  -- list quests another addon took that are not in your plan       -- offer quests of other dungeons that start where you are
    raidMarker = 4,         -- set by the Target button (1 star ... 8 skull)
    alertSound = true,      -- sound + chat line when that NPC is close
    includeOptional = false,-- long chains and rare drops in the route too
    useHearth = true,       -- hearthstone in routes
    preferFly = false,      -- fly Stormwind <> Ironforge, not the tram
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

-- a step's time from the step before (recorded on foot), and whether a
-- journey that depends on how you travel comes on top
function ns.StepEst(s)
    local v = s and s.est
    if type(v) == "table" then v = v[ns.PlayerFaction() or "?"] end
    if type(v) ~= "number" then return end
    return v, s.trip, s.estNote
end
function ns.Mins(sec)
    local m = math.floor((sec or 0) / 60 + 0.5)
    if m >= 60 then return ("%d h %d min"):format(math.floor(m / 60), m % 60) end
    return ("%d min"):format(math.max(1, m))
end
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
    -- (a written door wins: the place learned deep under it is not one the
    -- arrow can take you to - the Temple of Atal'Hakkar)
    if seed and seed.door then return seed end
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
    -- (a stop to buy or fetch something: only the way you chose to get it)
    if s.buyOpt then
        local ch = ns.cdb and ns.cdb.buyChoice and ns.cdb.buyChoice[s.buyFor]
        if ch ~= s.buyOpt then return false end
    end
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
    -- (developer tools: only with the dev addon on)
    local first = (msg or ""):lower():match("^(%S+)") or ""
    if (DEV_CMDS[first] or DEV_CMDS[(msg or ""):lower()]) and not ns.IsDev() then
        ns.Print("that is a developer tool (it needs the Dungeon Ready dev addon). Found a problem? |cffe8b04a/dr report|r")
        return
    end
    if msg == "" then
        -- the guide while there is something to do; else the dungeon list
        if #ns.Planner.Selected() > 0 and ns.Planner.Current() then ns.Guide:Show() else ns.Picker:Toggle() end
    elseif msg == "pick" or msg == "dungeons" then
        if ns.Picker then ns.Picker:Toggle() end
    elseif msg == "guide" then
        if ns.Guide then ns.Guide:Toggle() end
    elseif msg == "way" then
        -- the way through the dungeon you are in (or the first chosen one)
        local d = ns.Planner.CurrentInstance and ns.Planner.CurrentInstance()
        if not d then
            for _, x in ipairs(ns.Planner.Selected()) do if ns.RUN_WAY and ns.RUN_WAY[x.key] then d = x break end end
        end
        ns.ItemPopup.ShowWay(d)
    elseif msg == "next" then
        if ns.Guide then ns.Guide:MarkCurrent(true) end
    elseif msg:match("^why %d+") then
        -- why a quest is (not) in the plan
        local q = tonumber(msg:match("^why (%d+)"))
        local pre = ns.Quests.Prereqs(q)
        ns.Print("quest %d %s - needs first: %s%s", q, ns.QuestTitle(q) or "?",
            #pre > 0 and table.concat(pre, ", ") or "nothing", ns.QUEST_PREREQS[q] and "" or " (from Questie)")
        local qz = ns.Questie and ns.Questie.Prereqs(q) or {}
        ns.Print("  Questie says it needs first: %s", #qz > 0 and table.concat(qz, ", ") or "nothing")
        for _, d in pairs(ns.dungeons) do
            for _, st in ipairs(d.steps) do
                if st.quest == q then
                    local w = ns.Planner.WhyStep(st)
                    ns.Print("  %s %s: visible=%s done=%s state=%s locked=%s dropped=%s optional=%s skip=%s route=%s",
                        d.key, st.type, tostring(w.visible), tostring(w.done), tostring(w.state), tostring(w.locked),
                        tostring(w.dropped), tostring(w.optional), tostring(w.goalSkip), tostring(w.route))
                end
            end
        end
    elseif msg == "later" then
        -- quests you left for later: back in the plan
        local n = 0
        for _ in pairs(ns.cdb.later or {}) do n = n + 1 end
        ns.cdb.later = nil
        ns.Planner:Replan(); ns.RequestUpdate(0)
        ns.Print(n > 0 and "%d quest(s) left for later are back in the plan." or "nothing was left for later.", n)
    elseif msg == "buy" then
        -- how you get the things a quest needs (Thorium Bars): ask again
        ns.cdb.buyChoice = {}
        for _, d in pairs(ns.dungeons) do d._analysed = nil end
        ns.Planner:Replan(); ns.RequestUpdate(0)
        if ns.ItemPopup.BuyTick then ns.ItemPopup.BuyTick() end
        ns.Print("asked again how you get what quests need to buy.")
    elseif msg == "rep" then
        -- the reputation window: on or off (on by itself during the quests),
        -- and a line saying what it found
        local shown = DungeonReadyRep and DungeonReadyRep:IsShown()
        ns.cdb.repShown = not shown
        ns.ItemPopup.repWarned = true -- (the line below says it)
        local ok, err = pcall(ns.ItemPopup.RepUpdate)
        if not ok then ns.Print("reputation window: error - %s", tostring(err)) return end
        if not ns.cdb.repShown then ns.Print("reputation window hidden (/dr rep shows it).") return end
        for key, t in pairs(ns.REP_TRACK or {}) do
            local standing, barMin, barMax, value, name = ns.Quests.RepInfo(t.faction)
            if standing then
                ns.Print("%s: %s %d / %d.", name or t.name, ns.Quests.STANDING[standing] or "?", value - barMin, barMax - barMin)
            else
                ns.Print("%s: not found in your reputation list (by ID: %s, list: %s factions).", t.name,
                    (GetFactionInfoByID or (C_Reputation and C_Reputation.GetFactionDataByID)) and "asked" or "not in this client",
                    (C_Reputation and C_Reputation.GetNumFactions and tostring(C_Reputation.GetNumFactions()))
                    or (GetNumFactions and tostring(GetNumFactions())) or "?")
            end
        end
    elseif msg:match("^goal") then
        -- what the run is for, in a dungeon with more than one way in
        local arg = msg:match("^goal%s+(%S+)")
        local any = false
        for key, w in pairs(ns.WINGS or {}) do
            local d = ns.dungeons[key]
            if d and ns.cdb.selected[key] then
                any = true
                if arg and w.goals[arg] then
                    ns.ItemPopup.ChooseGoal(d, arg)
                    ns.Print("%s: %s.", d.name, w.goals[arg].name)
                else
                    local list = {}
                    for k, g in pairs(w.goals) do list[#list + 1] = ("|cffe8b04a/dr goal %s|r = %s"):format(k, g.name) end
                    table.sort(list)
                    ns.Print("%s now: %s. %s", d.name, w.goals[ns.Planner.Goal(d)].name, table.concat(list, ", "))
                end
            end
        end
        if not any then ns.Print("no dungeon in your plan has a choice of ways in.") end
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
    elseif msg == "report" then
        -- a report to copy and send: version, errors, slow parts
        if ns.Report then ns.Report() end
    elseif msg == "errors clear" then
        ns.db.errors, ns.db.slow = nil, nil
        ns.Print("error notes cleared.")
    elseif msg == "nofly" then
        -- the flight the guide gives you does not go (no direct path): plan without it
        ns.Travel.NoPathNow()
    elseif msg == "taxi" then
        -- what the flight map says (for "no direct path")
        local map = GetTaxiMapID and GetTaxiMapID()
        ns.Print("flight map %s:", tostring(map))
        for _, n in ipairs((map and C_TaxiMap and ns.Try(C_TaxiMap.GetAllTaxiNodes, map)) or {}) do
            ns.Print("  %s (%s): state %s, slot %s", tostring(n.name), tostring(n.nodeID), tostring(n.state), tostring(n.slotIndex))
        end
        for k in pairs(ns.cdb.flightNoPath or {}) do ns.Print("  no path: %s", k) end
    elseif msg == "autoq" then
        ns.ItemPopup.AutoDebug()
    elseif msg == "side stop" then
        if ns.cdb.sideTrip then ns.Planner.EndSide(true); ns.Print("side trip stopped - back to your plan.")
        else ns.Print("no side trip going on.") end
    elseif msg == "side reset" then
        ns.cdb.sideNever = nil
        ns.Print("side-trip offers come again for every dungeon.")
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
        ns.Print("/dr group - who in your group uses Dungeon Ready   /dr guild - who in your guild does")
        ns.Print("/dr report - an error report to copy and send to the developer")
        if ns.IsDev() then
            ns.Print("dev: /dr rec, /dr via, /dr pass, /dr taxi, /dr autoq, /dr route, /dr here, /dr pin, /dr nofly, /dr debug mark")
        end
    end
end

----------------------------------------------------------------------
-- /dr report: a window with the error report, ready to copy (Ctrl+C)
----------------------------------------------------------------------
local reportFrame
function ns.Report()
    local lines = { ("Dungeon Ready %s - %s %s, level %s"):format(ns.VERSION, tostring(ns.PlayerFaction()),
        tostring(ns.PlayerClass and ns.PlayerClass()), tostring(UnitLevel("player"))) }
    local n = 0
    for k, e in pairs(ns.db.errors or {}) do
        n = n + 1
        lines[#lines + 1] = ("%dx %s (%s)"):format(e.count or 0, k, tostring(e.version or "?"))
        if e.stack then lines[#lines + 1] = "   " .. tostring(e.stack):gsub("\n", "\n   ") end
    end
    for k, sl in pairs(ns.db.slow or {}) do
        lines[#lines + 1] = ("slow: %s %dx, max %d ms (%s)"):format(k, sl.count, sl.max, tostring(sl.version or "?"))
    end
    if n == 0 and not next(ns.db.slow or {}) then lines[#lines + 1] = "no errors noted" end
    local text = table.concat(lines, "\n")
    if not reportFrame then
        local f = CreateFrame("Frame", "DungeonReadyReport", UIParent, "BackdropTemplate")
        f:SetSize(560, 320)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        if ns.UI and ns.UI.Backdrop then ns.UI.Backdrop(f) end
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("Dungeon Ready - error report: Ctrl+C to copy, then send it to the developer")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 14, -34)
        sf:SetPoint("BOTTOMRIGHT", -32, 14)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(500)
        eb:SetAutoFocus(true)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.eb = eb
        tinsert(UISpecialFrames, "DungeonReadyReport")
        reportFrame = f
    end
    reportFrame.eb:SetText(text)
    reportFrame:Show()
    reportFrame.eb:SetFocus()
    reportFrame.eb:HighlightText()
end
