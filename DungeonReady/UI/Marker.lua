local _, ns = ...
local M = {}
ns.Marker = M
ns:RegisterModule(M)
M._tag = "marker"

----------------------------------------------------------------------
-- Finding the NPC of the current step in the world.
-- WoW lets an addon neither target an NPC nor put a raid marker on it by
-- itself (both need your key press or click - the guide's Target button /
-- key binding does that). What an addon may do:
--  * draw its own arrow over the NPC's nameplate as soon as it shows;
--  * tell you (sound + chat) that the NPC is right here.
-- Nameplates of friendly NPCs are off by default: /dr plates turns them on.
----------------------------------------------------------------------
local arrows = {}   -- [nameplate] = arrow frame
local alerted = {}  -- [guid] = true: one alert per NPC per step

local function Debug(...) if M.debug then ns.Print(...) end end

local function NpcIdOf(unit)
    local guid = UnitGUID(unit)
    if not guid or ns.Secret(guid) then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id), guid end
end

-- the NPC the guide wants now: quest giver / turn-in, or the mob to kill
function M.WantedNpc()
    local e = ns.Planner.Current()
    if not e then return end
    local n = e.npcKey and ns.NPCS[e.npcKey]
    if not n and e.targets then
        -- (the first one still needed: an objective "<name> slain 6/6" is done)
        local objs = e.quest and ns.Quests.Objectives and ns.Quests.Objectives(e.quest) or {}
        for _, key in ipairs(e.targets) do
            local t = ns.NPCS[key]
            local done = false
            if t and t.name then
                local want = t.name:lower()
                for _, o in ipairs(objs) do
                    if o.done and o.text and o.text:lower():find(want, 1, true) then done = true break end
                end
            end
            if t and not done then n = t break end
        end
        n = n or ns.NPCS[e.targets[1]]
    end
    -- (a step with only a name - "Speak with Ragged John in the cave": the
    -- NPC of that name)
    if not n then
        local name = e.where or (ns.Quests.TalkStep and ns.Quests.TalkStep(e))
        if type(name) == "string" and (e.type == "do" or e.type == "accept" or e.type == "turnin") then
            if not M.byName then
                M.byName = {}
                for _, x in pairs(ns.NPCS or {}) do
                    if x.name and x.id and x.id > 0 and not M.byName[x.name] then M.byName[x.name] = x end
                end
            end
            n = M.byName[name]
        end
    end
    if n and n.id and n.id > 0 then
        -- (one of many with the same name - Jaina's guard among the
        -- Theramore Guards: by its ID only)
        if e.idOnly then return setmetatable({ idOnly = true }, { __index = n }) end
        return n
    end
end

-- by ID, or by name: WoW Forever gave some NPCs new IDs
local function IsWantedRaw(unit)
    local want = ns.Guide.Active() and M.WantedNpc()
    if not want then return end
    local id, guid = NpcIdOf(unit)
    if not guid then return end
    local name = UnitName(unit)
    if ns.Secret(name) then name = nil end
    if id == want.id or (not want.idOnly and name and want.name and name:lower() == want.name:lower()) then
        -- someone else's mob (tagged by a player outside your group), or dead: no use to you
        if UnitIsTapDenied and UnitIsTapDenied(unit) then return end
        if UnitIsDead and UnitIsDead(unit) then return end
        return want, guid
    end
    Debug("find: %s (%s) is not %s (%s)", tostring(name), tostring(id), tostring(want.name), tostring(want.id))
end

-- never an error: what the game hides (secret values in dungeons and in
-- combat) just means "not found"
local function IsWanted(unit)
    local ok, want, guid = pcall(IsWantedRaw, unit)
    if ok then return want, guid end
end

----------------------------------------------------------------------
-- Arrow over the nameplate
----------------------------------------------------------------------
local function Arrow(plate)
    local a = arrows[plate]
    if a then return a end
    a = CreateFrame("Frame", nil, plate)
    a:SetSize(24, 48)
    a:SetFrameStrata("HIGH")
    a.tex = a:CreateTexture(nil, "OVERLAY")
    a.tex:SetTexture(ns.MEDIA .. "arrow_dp")
    a.tex:SetAllPoints()
    local t = 0
    a:SetScript("OnUpdate", function(self, el)
        t = t + el
        self:ClearAllPoints()
        self:SetPoint("BOTTOM", plate, "TOP", 0, 6 + math.sin(t * 5) * 5)
    end)
    arrows[plate] = a
    return a
end

local function PlateOf(unit)
    return C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
end

local function Alert(want, guid)
    if alerted[guid] then return end
    alerted[guid] = true
    if not ns.db.alertSound then return end
    PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175, "Master")
    local key = GetBindingKey("CLICK DungeonReadyTargetButton:LeftButton")
    ns.Print("|cff73d973%s|r is right here - %s to target and mark.", want.name,
        key and ("press |cffffd100" .. key .. "|r") or "click Target in the guide")
end

local function OnPlateAdded(unit)
    local plate = PlateOf(unit)
    if not plate then return end
    if not ns.db.markNpc then
        if arrows[plate] then arrows[plate]:Hide() end
        return
    end
    local want, guid = IsWanted(unit)
    if want then
        Arrow(plate):Show()
        Alert(want, guid)
    elseif arrows[plate] then
        arrows[plate]:Hide()
    end
end

local function OnPlateRemoved(unit)
    local plate = PlateOf(unit)
    if plate and arrows[plate] then arrows[plate]:Hide() end
end

-- check every nameplate on screen again (the step changed)
local function Rescan()
    for _, a in pairs(arrows) do a:Hide() end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then OnPlateAdded(unit) end
    end
end
M.Rescan = Rescan

function M:Refresh()
    local want = M.WantedNpc()
    local key = want and want.id
    local active = ns.Guide.Active()
    if key ~= M.lastWanted or active ~= M.lastActive then
        M.lastWanted, M.lastActive = key, active
        wipe(alerted)
        Rescan()
    end
end

----------------------------------------------------------------------
-- /dr plates: friendly NPC nameplates on/off (your old setting is kept)
----------------------------------------------------------------------
local CVARS = { "nameplateShowFriends", "nameplateShowFriendlyNPCs" }
function M.TogglePlates()
    if InCombatLockdown() then ns.Print("not in combat.") return end
    local on = not ns.db.platesOn
    if on then
        ns.db.platesBefore = {}
        for _, c in ipairs(CVARS) do
            local v = GetCVar(c)
            if v ~= nil then ns.db.platesBefore[c] = v; pcall(SetCVar, c, 1) end
        end
        ns.Print("friendly nameplates |cff73d973on|r: the quest NPC gets the DP arrow as soon as you see it.")
    else
        for c, v in pairs(ns.db.platesBefore or {}) do pcall(SetCVar, c, v) end
        ns.Print("friendly nameplates back to your old setting.")
    end
    ns.db.platesOn = on
    C_Timer.After(0.5, Rescan)
end

function M:Init()
    -- a mob can be tagged by someone else (or die) while its plate is up: check again
    if C_Timer.NewTicker then C_Timer.NewTicker(1, function() if ns.db.markNpc then pcall(Rescan) end end) end
    ns:On("NAME_PLATE_UNIT_ADDED", OnPlateAdded)
    ns:On("NAME_PLATE_UNIT_REMOVED", OnPlateRemoved)
    -- hovering or targeting the NPC also counts as "found it"
    ns:On("UPDATE_MOUSEOVER_UNIT", function()
        local want, guid = IsWanted("mouseover")
        if want then Alert(want, guid) end
    end)
    if not ns.db.platesHint then
        ns.db.platesHint = true
        C_Timer.After(12, function()
            ns.Print("tip: type |cffe8b04a/dr plates|r to show an arrow over the quest NPC as soon as it is in sight.")
        end)
    end
end
