local _, ns = ...
local T = {}
ns.Travel = T
ns:RegisterModule(T)
T._tag = "travel"
local G = ns.Geo

----------------------------------------------------------------------
-- Travel: how to get from where you are to the next step.
--  * flight paths: the game only tells an addon which flight paths a
--    character has while the flight map is open, so every visit to a
--    flight master is remembered (DungeonReadyCharDB.known).
--  * hearthstone: its location is remembered when you bind it, or the
--    first time you hearth there.
--  * boats/zeppelins/tram: Data\Travel.lua
-- The route is a shortest path (Dijkstra) over: you, the target, your
-- known flight masters, the docks and your hearthstone.
----------------------------------------------------------------------
local RUN = 7            -- yards / second on foot
local MOUNT = 11.2       -- with a mount (60%)
local FLY = 30           -- flight speed (yards / s)
local FLY_DETOUR = 1.3   -- flight paths are not straight lines
local FLY_OVERHEAD = 20  -- talking to the flight master, landing
local HEARTH_CAST = 12
local HEARTH_MARGIN = 120 -- seconds the hearthstone must save to be used
local HEARTH_NO_FOR = 900 -- after you close the hearthstone box: 15 minutes without it
local HEARTHSTONE = 6948
local NEAR = 40          -- "you are there" (yards)

-- How fast this character really travels: the run speed it keeps for a
-- while (a mount, travel form, ghost wolf, aspect of the cheetah). A short
-- burst (sprint) does not count.
local KEEP = 10 -- seconds a speed must hold before it is believed
local cand, candSince
function T.NoteSpeed()
    if not GetUnitSpeed then return end
    if IsInInstance and IsInInstance() then cand = nil return end -- speeds are secret in there
    if (UnitOnTaxi and UnitOnTaxi("player")) or (IsSwimming and IsSwimming())
        or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then cand = nil return end
    -- (on a gryphon the game says mounted too: only after the taxi check)
    if IsMounted and IsMounted() then ns.cdb.seenMounted = true end
    local _, run = GetUnitSpeed("player")
    if not run or ns.Secret(run) or run <= 0 then return end
    local now = GetTime()
    if not cand or math.abs(run - cand) > 0.05 then cand, candSince = run, now return end
    if now - candSince >= KEEP and run > (ns.cdb.travelSpeed or 0) then
        ns.cdb.travelSpeed = run
        if ns.Guide then ns.Guide.dirtyLegs = true end
    end
end

-- yards / second you travel at: the best kept speed, else a guess by level
local function Speed()
    local learned = ns.cdb and ns.cdb.travelSpeed
    if learned and learned > 0 then return learned end
    if (UnitLevel("player") or 1) >= 40 then return MOUNT end
    return RUN
end
T.Speed = Speed

-- a mount (or a travel form): seen going faster than running for a while,
-- or one in the mount list
-- (not the mount list: it counts every mount in the game, also the ones you
-- do not have)
local function RidingSkill()
    if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
    for i = 1, (ns.Try(GetNumSkillLines) or 0) do
        local name, header, _, rank = GetSkillLineInfo(i)
        if name and not header and name:find("Riding") and (rank or 0) > 0 then return true end
    end
    return false
end
-- a mount you own and can use here (nil: the game does not say)
local function OwnMount()
    if not (C_MountJournal and C_MountJournal.GetMountIDs and C_MountJournal.GetMountInfoByID) then return nil end
    for _, id in ipairs(ns.Try(C_MountJournal.GetMountIDs) or {}) do
        local info = { pcall(C_MountJournal.GetMountInfoByID, id) }
        local usable, collected = info[1] and info[6], info[1] and info[12] -- (pcall's ok comes first)
        if collected and usable then return true end
    end
    return false
end
-- riding skill and a mount (or seen riding, or a travel form)
function T.HasMount()
    if not ns.cdb then return false end
    if (ns.cdb.travelSpeed or 0) > 9 then return true end
    local skill = RidingSkill()
    -- seen on a mount: believed unless the game says there is no riding
    -- skill (older versions also counted a flight on a gryphon)
    -- (when the game does not tell the skill, an owned, usable mount must back it up)
    if skill == nil then
        if OwnMount() == true then return true end
        ns.cdb.seenMounted = nil -- an old mark from a gryphon flight
        return false
    end
    if ns.cdb.seenMounted == true and skill then return true end
    if not skill then ns.cdb.seenMounted = nil return false end
    return OwnMount() ~= false
end
-- a way that needs a standing with a faction (Timbermaw Hold, the tunnel
-- to Moonglade): safe or not, and how far it is
function T.RepNote(r)
    if not r then return "" end
    local st, _, barMax, value = ns.Quests.RepInfo(r.id)
    st = st or 0
    local S = ns.Quests.STANDING
    if st >= r.need then
        return ("\n|cff33dd33%s: %s - safe through, do not attack them|r"):format(r.name, S[st] or "?")
    end
    local left = (barMax and value and st == r.need - 1) and (barMax - value) or nil
    return ("\n|cffff6060%s: %s - they attack you in the tunnel%s. %s|r"):format(r.name, S[st] or "not met yet",
        left and (" (%d to %s)"):format(left, S[r.need]) or "", r.advice or "")
end

function T.Verb() return T.HasMount() and "Ride" or "Run" end

-- right now: how fast you move (standing still: how fast you usually go)
function T.SpeedNow()
    local cur = GetUnitSpeed and GetUnitSpeed("player")
    if cur and not ns.Secret(cur) and cur > 0.5 then return cur end
    return Speed()
end

----------------------------------------------------------------------
-- Flight masters
----------------------------------------------------------------------
-- left-over flight masters in the game data that you can never learn
-- ("zzOLDPowderfuse Port", at Ratchet): not real ones
local function Unused(name) return type(name) == "string" and (name:find("^zz") or name:find("^ZZ")) end
-- flight masters only one class can use (the druids' at Nighthaven)
local CLASS_ONLY = { [62] = "DRUID", [63] = "DRUID" }
-- a flight master the other faction has (Flame Crest for the Horde), in our
-- list of flight masters: not yours, whatever the game data says
local function OtherSide(name)
    if type(name) ~= "string" then return false end
    local me = (ns.PlayerFaction() or ""):sub(1, 1)
    local nm = name:gsub(",.*$", "")
    local theirs = false
    for _, e in ipairs(ns.FLIGHT_NPCS or {}) do
        if e[3] == nm then
            if not e[1] or e[1] == me then return false end
            theirs = true
        end
    end
    return theirs
end
local function NotForMe(id)
    local need = CLASS_ONLY[id]
    if not need then return false end
    local _, cls = UnitClass("player")
    return cls ~= need
end
local purged = setmetatable({}, { __mode = "k" })
local function FactionTable()
    local f = ns.PlayerFaction() or "?"
    ns.db.flights[f] = ns.db.flights[f] or {}
    local t = ns.db.flights[f]
    if not purged[t] then
        purged[t] = true
        for id, n in pairs(t) do
            if Unused(n.name) or Unused(n.full) or NotForMe(id) or OtherSide(n.name) then t[id] = nil end
        end
    end
    return t
end

-- a flight master of your faction we know of (not a left-over one)
function T.HasFlight(id) return FactionTable()[id] ~= nil end

local STATE_CURRENT = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
local STATE_REACHABLE = Enum and Enum.FlightPathState and Enum.FlightPathState.Reachable or 1
local STATE_UNREACHABLE = Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2

local hereNode -- the flight master whose flight map is open (node ID)

local function SaveNode(map, node)
    if not (node and node.nodeID and node.position) then return end
    local x, y = node.position.x * 100, node.position.y * 100
    local c = G.World(map, x, y)
    if not c then return end
    if Unused(node.name) or NotForMe(node.nodeID) or OtherSide(node.name) then return end
    local name = (node.name or ""):gsub(",.*$", "") -- "Sentinel Hill, Westfall" -> "Sentinel Hill"
    FactionTable()[node.nodeID] = { name = name, full = node.name, map = map, x = x, y = y }
end

local function FactionOK(node)
    local fac = node.faction
    if not fac or not (Enum and Enum.FlightPathFaction) then return true end
    if fac == Enum.FlightPathFaction.Neutral then return true end
    local mine = ns.PlayerFaction() == "Horde" and Enum.FlightPathFaction.Horde or Enum.FlightPathFaction.Alliance
    return fac == mine
end

-- every flight master of both continents (positions only)
local function SeedAll()
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return end
    for _, cont in ipairs({ 1414, 1415 }) do -- Kalimdor, Eastern Kingdoms
        for _, n in ipairs(ns.Try(C_TaxiMap.GetTaxiNodesForMap, cont) or {}) do
            if FactionOK(n) and not FactionTable()[n.nodeID] then SaveNode(cont, n) end
        end
    end
end

-- the name of the flight master at a node: learned when you open the flight
-- map there (none in the quest data), or built in
local NPC_NEAR = 150 -- yd: a written flight master this close to a node is its NPC
local npcCache = {}
local function Squash(s) return ((s or ""):lower():gsub("[^%a]", "")) end
local function BuiltInNpc(id)
    local f = FactionTable()[id]
    if not f then return end
    local me = (ns.PlayerFaction() or ""):sub(1, 1)
    local fp, best, bestD = G.Pos(f), nil, NPC_NEAR
    local fname = Squash(f.name)
    local byName
    for _, e in ipairs(ns.FLIGHT_NPCS or {}) do
        if not e[1] or e[1] == me then
            local ep = fp and G.Pos({ map = e[4], x = e[5], y = e[6] })
            local d = ep and ep.cont == fp.cont and G.Dist(fp, ep)
            if d and d < bestD then best, bestD = e[2], d end
            local en = Squash(e[3])
            if not byName and #en >= 4 and #fname >= 4
                and (fname:sub(1, #en) == en or en:sub(1, #fname) == fname) then
                byName = e[2]
            end
        end
    end
    return best or byName
end

function T.FlightNpc(id)
    if not id then return end
    local learned = ns.db.flightNpc and ns.db.flightNpc[id]
    if learned then return learned end
    if npcCache[id] == nil then npcCache[id] = BuiltInNpc(id) or false end
    return npcCache[id] or nil
end

-- "There is no direct path to that destination!": two flight paths you
-- have that are not joined (yet) by ones you have - Stonetalon Peak and
-- Ratchet for an Alliance character. Kept per character until it learns
-- another flight path (that may join them).
function T.NoPath(a, b)
    local np = ns.cdb.flightNoPath
    return np and a and b and np[a .. ">" .. b] or false
end
local lastTry -- the flight you just clicked: { from, to }

local function OnTaxiMap()
    local map = GetTaxiMapID and GetTaxiMapID()
    if not (map and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local known, new = ns.cdb.known, 0
    local npc = UnitName and UnitName("npc")
    if ns.Secret(npc) then npc = nil end
    for _, n in ipairs(ns.Try(C_TaxiMap.GetAllTaxiNodes, map) or {}) do
        SaveNode(map, n)
        if n.state == STATE_CURRENT then
            hereNode = n.nodeID
            -- (the flight map shows the flight paths of this continent only:
            -- now we know yours here)
            local f = FactionTable()[n.nodeID]
            local p = f and G.Pos(f)
            if p and p.cont then
                ns.cdb.taxiSeen = ns.cdb.taxiSeen or {}
                ns.cdb.taxiSeen[p.cont] = true
            end
        end
        if n.state == STATE_CURRENT and npc then
            ns.db.flightNpc = ns.db.flightNpc or {}
            ns.db.flightNpc[n.nodeID] = npc
        end
        if n.state == STATE_CURRENT or n.state == STATE_REACHABLE then
            if not known[n.nodeID] then new = new + 1 end
            known[n.nodeID] = true
        end
    end
    -- one you have that the map shows as out of reach from here (red): not
    -- joined by flight paths you have - no flight there from here
    local here
    for _, n in ipairs(ns.Try(C_TaxiMap.GetAllTaxiNodes, map) or {}) do
        if n.state == STATE_CURRENT then here = n.nodeID end
    end
    if here then
        for _, n in ipairs(ns.Try(C_TaxiMap.GetAllTaxiNodes, map) or {}) do
            local k = here .. ">" .. n.nodeID
            if n.state == STATE_UNREACHABLE and known[n.nodeID] then
                ns.cdb.flightNoPath = ns.cdb.flightNoPath or {}
                if not ns.cdb.flightNoPath[k] then
                    ns.cdb.flightNoPath[k] = true
                    local st = ns.cdb.sideTrip
                    if st and st.mode == "fly" then st.mode = "later" end
                end
            elseif n.state == STATE_REACHABLE and ns.cdb.flightNoPath then
                ns.cdb.flightNoPath[k] = nil
            end
        end
    end
    if ns.Guide then ns.Guide.dirtyLegs = true end -- plan the trip again with these flights
    if new > 0 then
        ns.Print("learned %d flight path(s) for this character.", new)
        ns.cdb.flightNoPath = nil -- (a new one may join them)
    end
    ns.RequestUpdate(0.5)
end

----------------------------------------------------------------------
-- Flight times: measured on every flight you take (from node -> to node),
-- kept for all characters. Until a flight has been timed: a guess from the
-- distance.
----------------------------------------------------------------------
local flight            -- { from, to, start, guess } while on a taxi

function T.FlightTime(a, b)
    if not (a and b) then return end
    local k = a .. ">" .. b
    return (ns.db.flightTimes and ns.db.flightTimes[k]) or (ns.FLIGHT_TIMES and ns.FLIGHT_TIMES[k])
end
-- for planning: timed this way, else timed the other way (about the same -
-- much closer than a guess from the distance: Stormwind > Ironforge is
-- guessed at 2 min, flown in 3.5)
function T.FlightPlan(a, b)
    return T.FlightTime(a, b) or T.FlightTime(b, a)
end

local function GuessFlight(a, b)
    local fa, fb = FactionTable()[a], FactionTable()[b]
    local pa, pb = fa and G.Pos(fa), fb and G.Pos(fb)
    if pa and pb then return G.Dist(pa, pb) * FLY_DETOUR / FLY end
end

-- seconds until you land (nil when not flying or not known), and where
function T.FlightLeft()
    if not (flight and UnitOnTaxi and UnitOnTaxi("player")) then return end
    local total = T.FlightTime(flight.from, flight.to) or flight.guess
    if not total then return end
    local f = FactionTable()[flight.to]
    return math.max(0, total - (GetTime() - flight.start)), f and f.name, not T.FlightTime(flight.from, flight.to)
end

local function OnTakeTaxi(slot)
    if not (hereNode and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local map = GetTaxiMapID and GetTaxiMapID()
    for _, n in ipairs(ns.Try(C_TaxiMap.GetAllTaxiNodes, map) or {}) do
        if n.slotIndex == slot then
            flight = { from = hereNode, to = n.nodeID, start = GetTime(), guess = GuessFlight(hereNode, n.nodeID) }
            return
        end
    end
end

-- off the taxi: write down how long it took (only a whole flight, landed
-- where it was going)
local wasOnTaxi
function T.WatchTaxi()
    local on = UnitOnTaxi and UnitOnTaxi("player") or false
    if on == wasOnTaxi then return end
    wasOnTaxi = on
    if on then
        if flight then flight.start = GetTime() end -- the timer starts when you lift off
        return
    end
    local f = flight
    flight = nil
    if not f then return end
    local took = GetTime() - f.start
    local dest = FactionTable()[f.to]
    local me, there = G.PlayerPos(), dest and G.Pos(dest)
    if took > 10 and me and there and G.Dist(me, there) < 150 then
        ns.db.flightTimes = ns.db.flightTimes or {}
        ns.db.flightTimes[f.from .. ">" .. f.to] = math.floor(took + 0.5)
    end
end

function T.FlightInfo(id) return FactionTable()[id] end

-- known flight masters as positions
-- Until the flight map has been opened once on this character we do not
-- know which flight paths it has: then every flight master of the faction
-- is used, and the legs say "if you have it".
function T.FlightsLearned() return next(ns.cdb.known) ~= nil end

local function KnownFlights()
    local out = {}
    local learned = T.FlightsLearned()
    for id, f in pairs(FactionTable()) do
        if not learned or ns.cdb.known[id] then
            local p = G.Pos(f)
            if p then
                p.name, p.id, p.guess, p.full = f.name, id, not learned, f.full
                p.npc = T.FlightNpc(id)
                out[#out + 1] = p
            end
        end
    end
    return out
end
T.KnownFlights = KnownFlights

-- a flight master near a place that this character does not have yet
-- a flight master you do not have in a zone (by where it stands, or by
-- its full name: "Stonetalon Peak, Stonetalon Mountains"), the one
-- closest to pos
-- have we seen your flight paths on this continent? (only a flight map
-- opened here tells - a character that came by boat and never talked to a
-- flight master here may have them all already)
function T.TaxiSeen(cont)
    if ns.cdb.taxiSeen and ns.cdb.taxiSeen[cont] then return true end
    -- (one you have here means the map was open here once)
    for id, f in pairs(FactionTable()) do
        if ns.cdb.known[id] then
            local p = G.Pos(f)
            if p and p.cont == cont then return true end
        end
    end
    return false
end

function T.UnknownFlightIn(zone, pos)
    local zname = G.ZoneName(zone)
    local best, bestD, bestId
    for id, f in pairs(FactionTable()) do
        if not ns.cdb.known[id] then
            local p = G.Pos(f)
            local inZone = p and (f.map == zone or G.ZoneAt(p) == zone
                or (zname and type(f.full) == "string" and f.full:find(zname, 1, true)))
            if inZone then
                local d = pos and p.cont == pos.cont and G.Dist(pos, p) or 1e6
                if not bestD or d < bestD then best, bestD, bestId = f, d, id end
            end
        end
    end
    return best, bestD, bestId
end

function T.UnknownFlightNear(pos, maxYards)
    local best, bestD, bestId
    for id, f in pairs(FactionTable()) do
        if not ns.cdb.known[id] then
            local p = G.Pos(f)
            local d = G.Dist(pos, p)
            if d < (maxYards or 600) and (not bestD or d < bestD) then best, bestD, bestId = f, d, id end
        end
    end
    return best, bestD, bestId
end

----------------------------------------------------------------------
-- Hearthstone
----------------------------------------------------------------------
local function BindName() return GetBindLocation and GetBindLocation() end

local function SaveBindHere()
    local map, x, y = G.Player()
    if map then ns.cdb.bind = { name = BindName(), map = map, x = x, y = y } end
end

function T.Bind()
    local b = ns.cdb.bind
    local name = BindName()
    if b and b.map and (not name or b.name == name) then return b end
end

function T.HearthReady()
    if not ns.db.useHearth then return false end -- Options: no hearthstone in routes
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(count, HEARTHSTONE)
    if not ok or not n or n == 0 then return false end
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local ok2, start, duration = pcall(cd, HEARTHSTONE)
    if not ok2 or not start then return true end
    return start == 0 or (start + duration - GetTime()) <= 30
end

-- seconds until the hearthstone is ready (0: ready; nil: none in your bags)
function T.HearthLeft()
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(count, HEARTHSTONE)
    if not ok or not n or n == 0 then return end
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local ok2, start, duration = pcall(cd, HEARTHSTONE)
    if not ok2 or not start or start == 0 then return 0 end
    if duration and duration > 60 then ns.db.hearthCd = duration end
    return math.max(0, start + duration - GetTime())
end

-- Inns: the list (Data/Travel.lua) and the places learned when you talk to
-- an innkeeper. { name, town, map, x, y }
function T.Inns()
    local fac = ns.PlayerFaction and ns.PlayerFaction()
    local me = fac == "Horde" and "H" or "A"
    local out, seen = {}, {}
    for name, p in pairs(ns.db.inns or {}) do
        out[#out + 1] = { name = name, town = p.town, map = p.map, x = p.x, y = p.y, learned = true }
        seen[name] = true
    end
    for _, r in ipairs(ns.INNS or {}) do
        if (r[1] == me or r[1] == "N") and not seen[r[2]] then
            out[#out + 1] = { name = r[2], town = r[3], map = r[4], x = r[5], y = r[6] }
        end
    end
    return out
end

-- an innkeeper you talk to: remember where (the list is only about right)
function T.LearnInn()
    local name = UnitName and UnitName("npc")
    if not name or ns.Secret(name) then return end
    local isInn = false
    for _, r in ipairs(ns.INNS or {}) do if r[2] == name then isInn = true end end
    if not isInn and not (C_GossipInfo and C_GossipInfo.GetOptions) then return end
    if not isInn then
        for _, o in ipairs(C_GossipInfo.GetOptions() or {}) do
            if o.icon == 132052 or (o.type and tostring(o.type):lower() == "binder") then isInn = true end
        end
    end
    if not isInn then return end
    local map, x, y = G.Player()
    if not map then return end
    ns.db.inns = ns.db.inns or {}
    local town = G.ZoneName(map)
    for _, r in ipairs(ns.INNS or {}) do if r[2] == name then town = r[3] end end
    ns.db.inns[name] = { town = town, map = map, x = x, y = y }
end

-- how long the next part of the trip takes with this hearthstone place (the
-- hearthstone used where it saves the most, again when it is ready) - to
-- see whether binding somewhere else pays
local SIM_STEPS = 12
function T.TripWithBind(bind, stops)
    local left = T.HearthLeft()
    if not left then return end
    local cd = ns.db.hearthCd or 3600
    local me = G.PlayerPos and G.PlayerPos()
    if not me then return end
    local t, at, used = 0, me, {}
    T._simBind = bind
    local ok, err = pcall(function()
        local n = 0
        for _, p in ipairs(stops) do
            if n >= SIM_STEPS then break end
            if G.Dist(at, p) > 60 or p.cont ~= at.cont then
                n = n + 1
                T._simHearth = t >= left
                local legs, total = T.Route(at, p, p.name)
                if not total then break end
                for _, l in ipairs(legs or {}) do
                    if l.kind == "hearth" then left = t + cd; used[#used + 1] = p.name or "?" end
                end
                t = t + total
                at = p
            end
        end
    end)
    T._simBind, T._simHearth = nil, nil
    if not ok then error(err) end
    return t, used
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
-- the flight you just tried (or the one the guide gave you) has no way
-- there: remember it
function T.NoPathNow()
    if not (lastTry and GetTime() - lastTry.at < 5) then
        -- (the click was not caught: the flight the guide told you to take)
        lastTry = nil
        local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
        for _, l in ipairs(legs or {}) do
            if l.kind == "fly" and l.from and l.to and l.from.id and l.to.id then
                lastTry = { from = l.from.id, to = l.to.id, at = GetTime() }
                break
            end
        end
        if not lastTry then return end
    end
    ns.cdb.flightNoPath = ns.cdb.flightNoPath or {}
    ns.cdb.flightNoPath[lastTry.from .. ">" .. lastTry.to] = true
    local f = FactionTable()
    local a, b = f[lastTry.from], f[lastTry.to]
    ns.Print("no flight from %s to %s for you yet - the guide plans without it.",
        a and a.name or "here", b and b.name or "there")
    lastTry = nil
    -- a side trip that was to fly back that way: it waits until you are there
    local st = ns.cdb.sideTrip
    if st and st.mode == "fly" then
        st.mode = "later"
        ns.Print("the hand-in of your side trip waits until you are there again.")
    end
    if ns.Guide then ns.Guide.dirtyLegs = true end
    ns.RequestUpdate(0)
end

function T:Init()
    ns:On("TAXIMAP_OPENED", function() C_Timer.After(0.2, OnTaxiMap); C_Timer.After(1.5, OnTaxiMap) end)
    -- which flight you clicked, and the game saying there is no way there
    if hooksecurefunc and TakeTaxiNode then
        hooksecurefunc("TakeTaxiNode", function(slot)
            local map = GetTaxiMapID and GetTaxiMapID()
            lastTry = nil
            if not hereNode then return end
            for _, n in ipairs((map and C_TaxiMap and ns.Try(C_TaxiMap.GetAllTaxiNodes, map)) or {}) do
                if n.slotIndex == slot then lastTry = { from = hereNode, to = n.nodeID, at = GetTime() } end
            end
            -- (no slot numbers on this client: by the name of the flight path)
            if not lastTry and TaxiNodeName then
                local name = ns.Try(TaxiNodeName, slot)
                if type(name) == "string" and not ns.Secret(name) then
                    for id, f in pairs(FactionTable()) do
                        if f.full == name or f.name == name or name:find(f.name or "\0", 1, true) == 1 then
                            lastTry = { from = hereNode, to = id, at = GetTime() }
                        end
                    end
                end
            end
        end)
    end
    -- (the message can come as an error event, straight onto the red/yellow
    -- text in the middle of the screen, or as a system line: all of them)
    local lastNoPath = 0
    local function NoPathMsg(msg)
        if type(msg) ~= "string" or ns.Secret(msg) then return end
        local low = msg:lower()
        local hit = msg == ERR_TAXINOPATHS or msg == ERR_TAXINOSUCHPATH
            or low:find("no direct path", 1, true) or low:find("no path", 1, true)
        if not hit or GetTime() - lastNoPath < 2 then return end
        lastNoPath = GetTime()
        T.NoPathNow()
    end
    ns:On("UI_ERROR_MESSAGE", function(a, b) NoPathMsg(type(b) == "string" and b or a) end)
    ns:On("CHAT_MSG_SYSTEM", function(msg) NoPathMsg(msg) end)
    if hooksecurefunc and UIErrorsFrame then
        hooksecurefunc(UIErrorsFrame, "AddMessage", function(_, msg) NoPathMsg(msg) end)
    end
    -- "New flight path discovered!": also when the flight map does not open
    -- (or opens before the game counts the new one): the flight master by you
    ns:On("UI_INFO_MESSAGE", function(_, msg)
        local want = ERR_NEWTAXIPATH or "New flight path discovered!"
        if type(msg) ~= "string" or ns.Secret(msg) or msg ~= want then return end
        local me = G.PlayerPos()
        if not me then return end
        local best, bd
        for id, f in pairs(FactionTable()) do
            local p = G.Pos(f)
            local d = p and p.cont == me.cont and G.Dist(me, p)
            if d and d < 80 and (not bd or d < bd) then best, bd = id, d end
        end
        if best and not ns.cdb.known[best] then
            ns.cdb.known[best] = true
            ns.Print("learned the flight path at %s.", FactionTable()[best].name or "?")
            if ns.Guide then ns.Guide.dirtyLegs = true end
            ns.RequestUpdate(0.2)
        end
    end)
    -- speed and flight timer: once a second, also with the guide closed
    if CreateFrame then
        local watch, acc = CreateFrame("Frame"), 0
        watch:SetScript("OnUpdate", function(_, el)
            acc = acc + el
            if acc < 1 then return end
            acc = 0
            pcall(T.NoteSpeed)
            pcall(T.WatchTaxi)
            pcall(T.RecordTick)
        end)
    end
    if hooksecurefunc and TakeTaxiNode then
        hooksecurefunc("TakeTaxiNode", function(slot) pcall(OnTakeTaxi, slot) end)
    end
    ns:On("HEARTHSTONE_BOUND", function() C_Timer.After(0.5, SaveBindHere) end)
    ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
        if unit == "player" and spellID == 8690 then
            -- learn the hearthstone place when we land there
            C_Timer.After(3, function()
                local b = ns.cdb.bind
                if not (b and b.map and b.name == BindName()) then SaveBindHere() end
            end)
        end
    end)
    C_Timer.After(3, SeedAll)
    -- passes learned with a continent for a zone (older versions)
    local keep = {}
    -- (and passes learned by falling off a cliff)
    for _, p in ipairs(ns.db.passes or {}) do
        if G.IsZone(p.a) and G.IsZone(p.b) and not (not p.name and T.BadPass(p.a, p.b, G.Pos(p))) then
            keep[#keep + 1] = p
        end
    end
    ns.db.passes = keep
    if C_Timer.NewTicker then
        C_Timer.NewTicker(1, function()
            local ok, err = pcall(T.Sample)
            if not ok and not T.sampleWarned then T.sampleWarned = true; ns.Print("pass learning stopped: %s", tostring(err)) end
        end)
    end
end

----------------------------------------------------------------------
-- Passes and cave entrances. The arrow points straight at its target, so
-- between zones it runs into the mountains, and a quest NPC in a cave is
-- straight down through the rock. So the way in is learned as you travel:
--  * riding from one zone into another: the spot where you crossed
--  * walking into a cave: its mouth
-- /dr pass marks the spot you stand on (used at the next crossing / cave).
----------------------------------------------------------------------
local PASS_MERGE = 300 -- yards: the same pass learned again
local CROSS_ZONE = 1.75 -- walking into another zone where no pass is known
local NOT_NEXT = 10     -- walking straight to a zone that is not next to yours

-- which zones share a border you can walk over (uiMap IDs). Two zones of
-- this list that are not neighbours: the way goes through the ones between
-- (Ironforge to the Wetlands is Dun Morogh, Loch Modan, then Dun Algaz),
-- not over the mountains. Zones not in the list: any border counts.
local NEXT = {
    -- Eastern Kingdoms
    { 1455, 1426 }, { 1426, 1432 }, { 1432, 1437 }, { 1432, 1418 }, { 1437, 1417 },
    { 1417, 1424 }, { 1417, 1425 }, { 1424, 1425 }, { 1424, 1416 }, { 1424, 1421 },
    { 1424, 1422 }, { 1416, 1422 }, { 1421, 1420 }, { 1420, 1422 }, { 1422, 1423 },
    { 1418, 1427 }, { 1427, 1428 }, { 1428, 1433 }, { 1433, 1429 }, { 1433, 1431 },
    { 1433, 1435 }, { 1429, 1453 }, { 1429, 1431 }, { 1429, 1436 }, { 1436, 1431 },
    { 1431, 1434 }, { 1431, 1430 }, { 1430, 1435 }, { 1435, 1419 }, { 1420, 1458 },
    -- Kalimdor
    { 1439, 1440 }, { 1440, 1442 }, { 1440, 1413 }, { 1440, 1448 }, { 1440, 1447 },
    { 1448, 1452 }, { 1448, 1450 }, { 1452, 1450 }, { 1442, 1413 }, { 1442, 1443 },
    { 1443, 1444 }, { 1444, 1441 }, { 1413, 1411 }, { 1413, 1412 }, { 1413, 1445 },
    { 1413, 1441 }, { 1441, 1446 }, { 1446, 1449 }, { 1449, 1451 }, { 1411, 1454 },
    { 1412, 1456 }, { 1438, 1457 },
}
local nextOf, listed = {}, {}
for _, p in ipairs(NEXT) do
    local a, b = p[1], p[2]
    nextOf[a .. ":" .. b], nextOf[b .. ":" .. a] = true, true
    listed[a], listed[b] = true, true
end
-- the level a zone starts at: riding through a zone far above your level
-- means dying on the way, so the route goes round it (or over it)
-- the level you can walk through a zone at fairly safely: the middle of its
-- level range, not the bottom (Duskwood starts at 18, but its roads are
-- full of level 20-30 worgen and undead)
local ZONE_LEVEL = {
    [1434] = 37, [1431] = 24, [1437] = 25, [1424] = 25, [1417] = 35, [1418] = 40,
    [1427] = 47, [1428] = 52, [1435] = 39, [1419] = 50, [1430] = 58, [1425] = 45,
    [1422] = 55, [1423] = 57, [1416] = 35, [1433] = 20, [1421] = 15,
    [1442] = 20, [1443] = 35, [1444] = 45, [1441] = 30, [1446] = 45, [1449] = 52,
    [1451] = 57, [1448] = 51, [1452] = 57, [1447] = 52, [1440] = 24, [1445] = 40,
}
local DANGER = 8   -- how much worse a dangerous zone is to cross
local DANGER_GAP = 4 -- levels below the zone you can still get through
function T.Dangerous(zone)
    local l = zone and ZONE_LEVEL[zone]
    return l and (UnitLevel("player") or 1) + DANGER_GAP < l
end

-- every zone and city we know by number (to find one by its name)
local EXTRA_ZONES = { 1453, 1455, 1454, 1456, 1457, 1458, 2548 }
function T.ZoneIds()
    local out, seen = {}, {}
    for id in pairs(listed) do out[#out + 1] = id; seen[id] = true end
    for _, id in ipairs(EXTRA_ZONES) do if not seen[id] then out[#out + 1] = id end end
    table.sort(out)
    return out
end

-- true: neighbours; false: both known, not neighbours; nil: not known
function T.Neighbours(a, b)
    if not (listed[a] and listed[b]) then return nil end
    return nextOf[a .. ":" .. b] or false
end
local LEARN_TALK = 15   -- seconds: talking to a new flight master to learn the path
local MARK_RANGE = 600 -- yards: /dr pass belongs to a crossing this close
local pending          -- /dr pass: { pos, at }
local lastCross        -- the last zone crossing / cave entry: { zA, zB, cave, zone, pos, at }

local function PairKey(a, b)
    if a > b then a, b = b, a end
    return a .. ":" .. b
end

-- all passes as positions: learned ones replace a written one close by
function T.Passes()
    local out, learned = {}, ns.db.passes or {}
    for _, p in ipairs(learned) do
        local pos = G.Pos(p)
        if pos then
            pos.isPass, pos.zA, pos.zB, pos.name, pos.gate = true, p.a, p.b, p.name, p.gate
            out[#out + 1] = pos
        end
    end
    for _, p in ipairs(ns.PASSES or {}) do
        local pos = G.Pos(p)
        if pos then
            local replaced = false
            for _, l in ipairs(out) do
                if PairKey(l.zA, l.zB) == PairKey(p.a, p.b) and G.Dist(l, pos) < 600 then
                    replaced = true
                    -- (the ways in stay: the learned one is the same pass)
                    if l.zA == p.a then l.mouthA, l.mouthB = p.mouthA, p.mouthB else l.mouthA, l.mouthB = p.mouthB, p.mouthA end
                    l.mouthName = p.mouthName
                    break
                end
            end
            if not replaced then
                pos.isPass, pos.zA, pos.zB, pos.name, pos.gate, pos.rep = true, p.a, p.b, p.name, p.gate, p.rep
                pos.mouthA, pos.mouthB, pos.mouthName = p.mouthA, p.mouthB, p.mouthName
                out[#out + 1] = pos
            end
        end
    end
    return out
end

-- a known non-pass (a cliff you fell down) near here?
local function BadPass(a, b, pos)
    for _, q in ipairs(ns.PASS_BAD or {}) do
        local qp = G.Pos(q)
        if PairKey(q.a, q.b) == PairKey(a, b) and qp and pos and G.Dist(qp, pos) < (q.r or 200) then return true end
    end
end
T.BadPass = BadPass

local function LearnPass(zA, zB, pos, name)
    if not (G.IsZone(zA) and G.IsZone(zB)) then return end -- a continent is no zone
    if not name and BadPass(zA, zB, pos) then return end
    local x, y = G.MapPos(pos, zA)
    if not x then return end
    ns.db.passes = ns.db.passes or {}
    for _, p in ipairs(ns.db.passes) do
        local pp = G.Pos(p)
        if PairKey(p.a, p.b) == PairKey(zA, zB) and pp and G.Dist(pp, pos) < PASS_MERGE then
            if name then -- marked by hand: take it
                p.x, p.y, p.name, p.a, p.b, p.map, p.from = x, y, name, zA, zB, zA, nil
                if ns.Comm then ns.Comm.ShareNew("pass", p) end
            end
            return
        end
    end
    local p = { a = zA, b = zB, map = zA, x = x, y = y, name = name }
    table.insert(ns.db.passes, p)
    ns.Print("learned the way from %s into %s.", G.ZoneName(zA), G.ZoneName(zB))
    if ns.Comm then ns.Comm.ShareNew("pass", p) end
end

-- a pass someone else learned (group / guild): true when it is new to us
function T.AddPass(a, b, x, y, marked, from)
    if not (a and b and x and y) then return end
    if not (G.IsZone(a) and G.IsZone(b)) then return end
    local pos = G.Pos({ map = a, x = x, y = y })
    if not pos then return end
    ns.db.passes = ns.db.passes or {}
    for _, p in ipairs(ns.db.passes) do
        local pp = G.Pos(p)
        if PairKey(p.a, p.b) == PairKey(a, b) and pp and G.Dist(pp, pos) < PASS_MERGE then
            if marked and not p.name then
                p.x, p.y, p.map, p.a, p.b, p.name, p.from = x, y, a, a, b, "marked pass", from
                return true
            end
            return false
        end
    end
    table.insert(ns.db.passes, { a = a, b = b, map = a, x = x, y = y, name = marked and "marked pass" or nil, from = from })
    return true
end

-- the cave map a place lies in (when the game has one there)
function T.CaveAt(place)
    if not (place and place.map and C_Map and C_Map.GetMapInfoAtPosition) then return end
    local zone = G.ZoneOf(place.map)
    local ok, info = pcall(C_Map.GetMapInfoAtPosition, zone, place.x / 100, place.y / 100)
    if ok and info and info.mapID ~= zone and info.mapType and info.mapType > 3 then return info.mapID, info.name end
end

function T.CaveEntrance(cave, near)
    local c = cave and ns.db.caves and ns.db.caves[cave]
    if not c and near then
        -- a written entrance close to where the cave is
        local bd
        for _, w in ipairs(ns.CAVES or {}) do
            local wp = G.Pos(w)
            local d = wp and G.Dist(wp, near)
            if d and d < 800 and (not bd or d < bd) then c, bd = w, d end
        end
    end
    local pos = c and G.Pos(c)
    if pos then pos.isCave, pos.caveMap, pos.name = true, cave, c.name end
    return pos
end

local function LearnCave(cave, zone, pos, name)
    local x, y = G.MapPos(pos, zone)
    if not x then return end
    ns.db.caves = ns.db.caves or {}
    local old = ns.db.caves[cave]
    if old and not name then return end -- keep the first (or the one marked by hand)
    local c = { map = zone, x = x, y = y, name = (G.ZoneName(cave) or "the cave") .. " (entrance)", marked = name and true or nil }
    ns.db.caves[cave] = c
    ns.Print("learned the entrance of %s.", G.ZoneName(cave))
    if ns.Comm then ns.Comm.ShareNew("cave", c, cave) end
end

-- a cave entrance someone else learned: true when it is new to us
function T.AddCave(cave, zone, x, y, marked, from)
    if not (cave and zone and x and y) then return end
    ns.db.caves = ns.db.caves or {}
    local old = ns.db.caves[cave]
    if old and (old.marked or not marked) then return false end
    ns.db.caves[cave] = { map = zone, x = x, y = y, name = (G.ZoneName(cave) or "the cave") .. " (entrance)",
        marked = marked or nil, from = from }
    return true
end

function T.MarkPass()
    local pos = G.PlayerPos()
    if not pos then ns.Print("no position here.") return end
    -- just came through? then this spot is that crossing's pass
    if lastCross and GetTime() - lastCross.at < 180 and G.Dist(lastCross.pos, pos) < MARK_RANGE then
        if lastCross.cave then LearnCave(lastCross.cave, lastCross.zone, pos, true)
        else LearnPass(lastCross.zA, lastCross.zB, pos, "marked pass") end
        ns.Print("saved this spot as the way between %s and %s.", G.ZoneName(lastCross.zA or lastCross.zone),
            G.ZoneName(lastCross.zB or lastCross.cave))
        lastCross = nil
        return
    end
    pending = { pos = pos, at = GetTime() }
    ns.Print("marked this spot. Now ride through the pass into the next zone, or walk into the cave - it is saved when you get there.")
end

-- the dungeon portal: the last spot outside before you went in. Written
-- entrances are often the mouth of the cave the portal is in.
local PORTAL_NEAR = 600 -- yards from the written entrance
function T.AddPortal(key, map, x, y, from, cave)
    local d = ns.dungeons[key]
    if not (d and map and x and y) then return end
    ns.db.portals = ns.db.portals or {}
    local old = ns.db.portals[key]
    local pos = G.Pos({ map = map, x = x, y = y })
    if not pos then return end
    if old then
        local op = G.Pos(old)
        if op and G.Dist(op, pos) < 15 then return false end -- the same place
        if from and not old.from then return false end -- your own beats someone else's
    end
    ns.db.portals[key] = { map = map, x = x, y = y, from = from, cave = cave }
    if ns.Planner then ns.Planner:Replan() end
    return true
end

local function LearnPortal(pos)
    local best, bd
    for key, d in pairs(ns.dungeons) do
        local en = d.entrance and G.Pos(d.entrance)
        local dist = en and en.cont == pos.cont and G.Dist(en, pos)
        if dist and dist < PORTAL_NEAR and (not bd or dist < bd) then best, bd = d, dist end
    end
    if not best then return end
    local zone = G.ZoneAt(pos)
    local x, y = G.MapPos(pos, zone)
    if not x then return end
    -- you stood in a cave or hall, not out in the zone: the way in is underground
    local under = pos.map and pos.map ~= zone and not G.IsZone(pos.map)
    local cave = under and (G.ZoneOf(pos.map) == zone and pos.map or true) or nil
    local old = ns.db.portals and ns.db.portals[best.key]
    if T.AddPortal(best.key, zone, x, y, nil, cave) then
        if not old then ns.Print("learned where you walk into %s.", best.name) end
        if ns.Comm then ns.Comm.ShareNew("portal", ns.db.portals[best.key], best.key) end
    end
end

-- every second: did you just cross into another zone, or walk into a cave?
local last, outside
function T.Sample()
    if IsInInstance() then
        -- just went in: where you stood a moment ago is the portal
        if outside and GetTime() - outside.at < 20 then LearnPortal(outside.pos) end
        outside, last = nil, nil
        return
    end
    if UnitOnTaxi and UnitOnTaxi("player") then last, outside = nil, nil return end
    -- falling (off a dam) or dead: no way you can walk
    -- falling (off a dam), swimming (along a coast) or dead: no way you walk
    if (IsFalling and IsFalling()) or (IsSwimming and IsSwimming())
        or (UnitIsDead and UnitIsDead("player")) then last = nil return end
    local map = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = G.PlayerPos()
    if not (map and pos) then return end
    local zone = G.ZoneAt(pos, map)
    if not G.IsZone(zone) then last = nil return end
    if last and last.pos.cont == pos.cont and G.Dist(last.pos, pos) < 80 then
        local mark = pending and GetTime() - pending.at < 900 and G.Dist(pending.pos, pos) < MARK_RANGE and pending.pos
        if zone ~= last.zone and last.zone and zone then
            LearnPass(last.zone, zone, mark or last.pos, mark and "marked pass" or nil)
            lastCross = { zA = last.zone, zB = zone, pos = last.pos, at = GetTime() }
            if mark then pending = nil end
        elseif zone == last.zone and map ~= zone and last.map == last.zone then
            LearnCave(map, zone, mark or last.pos, mark and true or nil)
            lastCross = { cave = map, zone = zone, pos = last.pos, at = GetTime() }
            if mark then pending = nil end
        end
    end
    last = { pos = pos, map = map, zone = zone }
    pos.map = pos.map or map
    outside = { pos = pos, at = GetTime() }
end

----------------------------------------------------------------------
-- Cheap travel estimate (seconds) between two positions, used to sort
-- many steps. Each position may carry .fp = nearest known flight master.
----------------------------------------------------------------------
local CROSS_CONTINENT = 900
function T.AttachNearestFlight(pos, flights)
    if not pos then return end
    local best, bestD
    for _, f in ipairs(flights) do
        local d = G.Dist(pos, f)
        if not bestD or d < bestD then best, bestD = f, d end
    end
    pos.fp, pos.fpDist = best, bestD
end

-- same continent: on foot, or via the nearest flight masters
local function SameCont(a, b)
    local sp = Speed()
    local walk = G.Dist(a, b) / sp
    if a.fp and b.fp and a.fp ~= b.fp then
        local fly = a.fpDist / sp + G.Dist(a.fp, b.fp) * FLY_DETOUR / FLY + FLY_OVERHEAD + b.fpDist / sp
        if fly < walk then return fly end
    end
    return walk
end

-- Docks as positions (with their nearest flight master), built once per
-- plan by T.PrepareEstimates(); used to price a change of continent.
local estPorts
function T.PrepareEstimates(flights)
    estPorts = {}
    local faction = ns.PlayerFaction()
    local pos = {}
    for key, p in pairs(ns.PORTS) do
        local q = p.map and p.x and G.Pos(p)
        if q then T.AttachNearestFlight(q, flights); pos[key] = q end
    end
    for _, t in ipairs(ns.TRANSPORTS) do
        local a, b = pos[t.a], pos[t.b]
        if a and b and (not t.faction or t.faction == faction) then
            local c = T.TransportCost(t)
            table.insert(estPorts, { a, b, c })
            if not t.oneway then table.insert(estPorts, { b, a, c }) end
        end
    end
end

function T.Estimate(a, b)
    if not (a and b) then return 300 end
    if a.cont == b.cont then return SameCont(a, b) end
    -- another continent: best single boat/zeppelin crossing
    local best
    for _, e in ipairs(estPorts or {}) do
        local pa, pb = e[1], e[2]
        if pa.cont == a.cont and pb.cont == b.cont then
            local c = SameCont(a, pa) + e[3] + SameCont(pb, b)
            if not best or c < best then best = c end
        end
    end
    return best or CROSS_CONTINENT
end

-- With the hearthstone (once): cast, then from the inn
function T.EstimateHearth(b, bindPos)
    if not (b and bindPos) then return end
    return HEARTH_CAST + T.Estimate(bindPos, b)
end

----------------------------------------------------------------------
-- Full route for one trip: list of legs
--   { kind = "walk"|"fly"|"boat"|"zeppelin"|"tram"|"airship"|"hearth",
--     to = place (map,x,y,name), from = place, seconds }
----------------------------------------------------------------------
-- waiting for a boat or a zeppelin: on average half a round (you rarely
-- come just as it docks); the tram runs all the time
local BOAT_WAIT, TRAM_WAIT = 150, 30
local SWITCH_AFTER_FLY = 180 -- see Route
function T.TransportWait(t)
    if t.wait then return t.wait end
    return t.kind == "tram" and TRAM_WAIT or BOAT_WAIT
end
local TRAM_LOADS = 30 -- two loading screens (in and out of the tunnel)
local AT_FM, AT_FM_MIN, AT_FM_SLACK = 300, 75, 60 -- yards (in the same town); seconds (see T.Route)
local PREFER_FLY_TRAM, PREFER_FLY_MONEY = 600, 10000 -- Options "prefer flying": 1 gold
-- seconds for a boat, zeppelin or the tram, waiting included
function T.TransportCost(t)
    local c = t.minutes * 60 + T.TransportWait(t) + (t.kind == "tram" and TRAM_LOADS or 0)
    -- Options: fly, not the tram - when you have both flight paths and the
    -- money for the flight
    if t.kind == "tram" and ns.db.preferFly and ns.cdb.known[2] and ns.cdb.known[6]
        and (not GetMoney or (GetMoney() or 0) >= PREFER_FLY_MONEY) then
        c = c + PREFER_FLY_TRAM
    end
    return c
end

local function PortsAsNodes()
    local nodes, byKey = {}, {}
    for key, p in pairs(ns.PORTS) do
        local pos = p.map and p.x and G.Pos(p)
        if pos then
            pos.name, pos.portKey, pos.approx, pos.short = p.name, key, p.approx, p.short
            nodes[#nodes + 1] = pos
            byKey[key] = pos
        end
    end
    return nodes, byKey
end

local CLOSE = 150 -- yards: this near the target, just walk there (over a zone line too)
-- avoid = { ports = { [portKey] = true } }: plan without those (the other
-- of two ways about as quick)
local function RouteCore(from, to, toName, avoid)
    if not (from and to) then return end
    local sp = Speed()
    -- right by it (on a wall or a bridge on the border of two zones): no pass
    if from.cont == to.cont and not to.cave and not to.isCave and G.Dist(from, to) < CLOSE then
        from.name = from.name or "your position"
        to.name = toName or to.name
        return { { kind = "walk", from = from, to = to, seconds = G.Dist(from, to) / sp } }
    end
    local nodes = { from, to }
    from.name = from.name or "your position"
    to.name = toName or to.name
    local flights = KnownFlights()
    -- flight masters you do not have yet: walk there, talk to it, and fly on
    -- to one you know - often much quicker than walking all the way. You can
    -- fly from such a one, never to it.
    if T.FlightsLearned() then
        for id, f in pairs(FactionTable()) do
            if not ns.cdb.known[id] then
                local p = G.Pos(f)
                if p and (p.cont == from.cont or p.cont == to.cont) then
                    p.name, p.learn, p.id, p.npc, p.full = f.name, true, id, T.FlightNpc(id), f.full
                    flights[#flights + 1] = p
                end
            end
        end
    end
    for _, f in ipairs(flights) do f.isFlight = true; nodes[#nodes + 1] = f end
    local ports, portByKey = PortsAsNodes()
    for _, p in ipairs(ports) do nodes[#nodes + 1] = p end
    local bind = T._simBind or T.Bind()
    -- (not when you said no to it a little while ago: you ride instead)
    local declined = T.hearthDeclined and (GetTime() - T.hearthDeclined) < HEARTH_NO_FOR
    local ready
    if T._simHearth ~= nil then ready = T._simHearth else ready = T.HearthReady() end
    local bindPos = bind and ready and not declined and G.Pos(bind)
    if bindPos then bindPos.name = bind.name; nodes[#nodes + 1] = bindPos end
    -- passes between zones, and the cave mouth when the target is in a cave
    local passPairs = {}
    for _, p in ipairs(T.Passes()) do
        if p.cont == from.cont or p.cont == to.cont then
            nodes[#nodes + 1] = p
            passPairs[PairKey(p.zA, p.zB)] = true
            passPairs[p.zA], passPairs[p.zB] = true, true -- zones whose borders we know
        end
    end
    local cave = T.CaveAt(to)
    if not cave and to.cave then cave = to.cave end -- a portal learned under ground
    local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local inside = here == cave
    if cave == true then
        -- some cave or hall without a zone above it: inside when you stand in one close by
        inside = here and not G.IsZone(here) and G.Dist(from, to) < 800
    end
    local caveEnt
    if cave and not inside then
        caveEnt = T.CaveEntrance(type(cave) == "number" and cave or nil, to)
        if caveEnt then nodes[#nodes + 1] = caveEnt end
    end
    T.lastCave = cave and type(cave) == "number" and not inside and not caveEnt and cave or nil
    local function Zones(n)
        if n.isPass then return n.zA, n.zB end
        if not n._zone then
            local z = G.ZoneAt(n)
            -- a flight master is stored on the continent's flight map, and the
            -- game does not always tell the zone of a spot there: its name
            -- does ("Thelsamar, Loch Modan")
            -- (also when the game gives no zone at all for the spot - Booty
            -- Bay at the edge of the map: then by name only)
            if n.full and (not z or not G.IsZone(z) or not (listed[z] or z == 1453 or z == 1455)) then
                local cont = z or n.map
                -- the place itself when it is a zone (Ironforge, Stormwind City), else its zone
                z = G.ZoneByName(cont, n.full:match("^([^,]+)")) or G.ZoneByName(cont, n.full:match(",%s*(.+)$")) or z
            end
            n._zone = z
        end
        return n._zone
    end
    -- on foot: across a zone border with known passes, go through a pass;
    -- into a cave with a known mouth, go through the mouth
    T._zones = Zones
    local function WalkCost(a, b)
        local c = T.KnownRide(a, b, sp) or G.Dist(a, b) / sp
        -- a zone far above your level at either end: go round it
        do
            local a1, a2 = Zones(a)
            local b1, b2 = Zones(b)
            local bad = 0
            -- (the zone you are going to anyway is no detour to avoid: in it,
            -- the way there is the way there - Yuka in Burning Steppes at 49)
            local t1, t2 = Zones(to)
            for _, z in ipairs({ a1, a2, b1, b2 }) do
                if T.Dangerous(z) and z ~= t1 and z ~= t2 then bad = 1 end
            end
            -- (only a few steps in a town to its flight master are let off -
            -- not a long walk through the zone to it: Booty Bay at level 16)
            local short = G.Dist(a, b) < 300
            if bad > 0 and not (short and (b.isFlight or a.isFlight)) then c = c * DANGER end
        end
        if b == to and caveEnt and a ~= caveEnt then return c * 4 end
        local a1, a2 = Zones(a)
        local b1, b2 = Zones(b)
        if not (a1 and b1) then return c end
        if a1 == b1 or a1 == b2 or (a2 and (a2 == b1 or a2 == b2)) then return c end
        -- (a pass belongs to both its zones: any pair of them counts)
        local best
        for _, za in ipairs({ a1, a2 }) do
            for _, zb in ipairs({ b1, b2 }) do
                if za and zb then
                    local near, f = T.Neighbours(za, zb), CROSS_ZONE
                    if near == false then f = NOT_NEXT -- others between them: go through those
                    elseif passPairs[PairKey(za, zb)] then f = 4 -- over the border, not through the pass
                    elseif near == nil and (passPairs[za] or passPairs[zb]) then f = 4 end
                    -- (next to each other on the map, but no way over the
                    -- border on foot: Arathi - the Hinterlands)
                    if ns.NO_WALK and ns.NO_WALK[PairKey(za, zb)] then f = NOT_NEXT end
                    if not best or f < best then best = f end
                end
            end
        end
        return c * best -- borders are often mountains: rather fly to the zone itself
    end

    -- extra edges: transports and hearth
    local special = {} -- [fromNode] = { {node, cost, kind}, ... }
    local function Add(a, b, cost, kind)
        special[a] = special[a] or {}
        table.insert(special[a], { b, cost, kind })
    end
    local faction = ns.PlayerFaction()
    local skip = avoid and avoid.ports or {}
    for _, t in ipairs(ns.TRANSPORTS) do
        local a, b = portByKey[t.a], portByKey[t.b]
        if a and b and (not t.faction or t.faction == faction) and not skip[t.a] and not skip[t.b] then
            local c = T.TransportCost(t)
            Add(a, b, c, t.kind)
            if not t.oneway then Add(b, a, c, t.kind) end
        end
    end
    -- (the hearthstone has an hour's cooldown: worth it only when it saves
    -- real time - not to skip a ride of a minute and a half)
    if bindPos then Add(from, bindPos, HEARTH_CAST + HEARTH_MARGIN, "hearth") end

    local onlyTo = avoid and avoid.startAt -- (from where you stand: only to this flight master)
    local function Edges(a)
        local out = {}
        for _, b in ipairs(nodes) do
            if b ~= a and b.cont == a.cont and not (onlyTo and a == from and not (b.isFlight and b.id == onlyTo)) then
                out[#out + 1] = { b, WalkCost(a, b), "walk" }
                if a.isFlight and b.isFlight and not b.learn and not T.NoPath(a.id, b.id) then
                    out[#out + 1] = { b, (T.FlightPlan(a.id, b.id) or G.Dist(a, b) * FLY_DETOUR / FLY) + FLY_OVERHEAD + (a.learn and LEARN_TALK or 0), "fly" }
                end
            end
        end
        for _, e in ipairs(special[a] or {}) do out[#out + 1] = e end
        return out
    end

    -- Dijkstra (few dozen nodes: the simple O(n^2) version is enough)
    local dist, prev, how, done = { [from] = 0 }, {}, {}, {}
    local flown = {}
    while true do
        local u, best
        for _, n in ipairs(nodes) do
            if not done[n] and dist[n] and (not best or dist[n] < best) then u, best = n, dist[n] end
        end
        if not u or u == to then break end
        done[u] = true
        for _, e in ipairs(Edges(u)) do
            local v, c = e[1], e[2]
            -- after a flight: landing to take a tram or boat on is worth it
            -- only if it saves a lot - flying on is one click and no work
            -- (not "fly to Ironforge, then the tram" when the flight goes on)
            -- (a boat over the sea to another continent is no such choice:
            -- no flight goes on there - Stormwind harbour to Auberdine)
            if flown[u] and e[3] ~= "fly" and e[3] ~= "walk" and e[3] ~= "hearth"
                and u.cont and v.cont and u.cont == v.cont then c = c + SWITCH_AFTER_FLY end
            local nd = best + c
            if not dist[v] or nd < dist[v] - 0.01 then
                dist[v], prev[v], how[v] = nd, u, e[3]
                flown[v] = flown[u] or e[3] == "fly"
            end
        end
    end
    if not dist[to] then return nil end

    local legs, n = {}, to
    while prev[n] do
        table.insert(legs, 1, { kind = how[n], from = prev[n], to = n, seconds = 0 })
        n = prev[n]
    end
    -- merge walk legs, drop tiny walks
    local merged = {}
    for _, l in ipairs(legs) do
        local last = merged[#merged]
        if l.kind == "walk" and last and last.kind == "walk" and not last.to.isPass and not last.to.isCave then
            last.to = l.to
        elseif l.kind == "fly" and last and last.kind == "fly" and last.to == l.from and not l.from.learn then
            -- (one flight: the game flies on over the stops by itself - not
            -- "fly to Menethil Harbor, then fly to Aerie Peak")
            local function Hop(a, b) return T.FlightPlan(a.id, b.id) or G.Dist(a, b) * FLY_DETOUR / FLY end
            last.via = last.via or {}
            last.via[#last.via + 1] = last.to.name
            last.hops = (last.hops or (Hop(last.from, last.to) + FLY_OVERHEAD)) + Hop(l.from, l.to)
            last.to = l.to
        elseif not (l.kind == "walk" and G.Dist(l.from, l.to) < (l.to.isPass and 60 or NEAR) and l.to ~= to) then
            merged[#merged + 1] = l
        end
    end
    -- which way through each pass: towards the zone the route goes on in
    for i, l in ipairs(merged) do
        if l.to.isPass then
            local nxt = merged[i + 1] and merged[i + 1].to or to
            local nz = Zones(nxt)
            local fz = Zones(l.from)
            local zA, zB = l.to.zA, l.to.zB
            if nz == zA or nz == zB then l.into = nz
            elseif fz == zA then l.into = zB
            elseif fz == zB then l.into = zA
            else l.into = zB end
            l.out = (l.into == zA) and zB or zA
        end
    end
    -- a pass inside a mountain (Blackrock Mountain): in by its way in on
    -- the side you come from, out by the one on the other side - unless
    -- you are inside already, or not going far past it
    do
        local out = {}
        local function Mouth(p, zone)
            local m = (zone == p.zA) and p.mouthA or (zone == p.zB) and p.mouthB
            local pos = m and G.Pos(m)
            if pos then pos.isCave, pos.mouth, pos.name = true, true, p.mouthName end
            return pos
        end
        for i, l in ipairs(merged) do
            local prevPass = merged[i - 1] and merged[i - 1].to.isPass and merged[i - 1].to
            if l.kind == "walk" and l.to.isPass and l.out then
                local m = Mouth(l.to, l.out)
                if m and G.Dist(l.from, l.to) > G.Dist(m, l.to) + 50 then
                    out[#out + 1] = { kind = "walk", from = l.from, to = m, seconds = 0 }
                    l = { kind = l.kind, from = m, to = l.to, into = l.into, out = l.out, seconds = 0 }
                end
            elseif l.kind == "walk" and prevPass and merged[i - 1].into then
                local m = Mouth(prevPass, merged[i - 1].into)
                if m and G.Dist(l.from, l.to) > G.Dist(l.from, m) + 50 then
                    m.mouthOut = true
                    out[#out + 1] = { kind = "walk", from = l.from, to = m, seconds = 0 }
                    l = { kind = l.kind, from = m, to = l.to, seconds = 0 }
                end
            end
            out[#out + 1] = l
        end
        merged = out
    end
    T._walkCost = WalkCost
    -- a pass you do not cross (you are in the same zone before and after it,
    -- the pass just lies on the way): no "ride through the pass" for it
    do
        local out, i = {}, 1
        while i <= #merged do
            local l, nx = merged[i], merged[i + 1]
            if l.kind == "walk" and l.to.isPass and nx and nx.kind == "walk" then
                local a1, a2 = Zones(l.from)
                local b1, b2 = Zones(nx.to)
                local same = (a1 and (a1 == b1 or a1 == b2)) or (a2 and (a2 == b1 or a2 == b2))
                if same then
                    out[#out + 1] = { kind = "walk", from = l.from, to = nx.to }
                    i = i + 2
                else
                    out[#out + 1] = l
                    i = i + 1
                end
            else
                out[#out + 1] = l
                i = i + 1
            end
        end
        merged = out
    end
    merged = T.PickUpFlights(merged, Zones)
    -- already in the water by where a swim starts (or past it): no walking
    -- back to its start - the swim starts here
    local w, sw = merged[1], merged[2]
    if w and sw and w.kind == "walk" and sw.kind == "swim" and from.wx
        and ((IsSwimming and IsSwimming()) or G.Dist(from, w.to) < 60) and G.Dist(from, w.to) < 400 then
        table.remove(merged, 1)
        sw.from = from
    end
    for _, l in ipairs(merged) do
        if l.kind == "walk" then l.seconds = G.Dist(l.from, l.to) / sp
        elseif l.kind == "fly" then
            l.seconds = (T.FlightPlan(l.from.id, l.to.id) or G.Dist(l.from, l.to) * FLY_DETOUR / FLY) + FLY_OVERHEAD
            if l.hops and l.hops > l.seconds then l.seconds = l.hops end
        elseif l.kind == "hearth" then l.seconds = HEARTH_CAST
        else
            -- a boat, a zeppelin, a swim: its own time
            l.seconds = 180
            for _, t in ipairs(ns.TRANSPORTS) do
                local ka, kb = l.from.portKey, l.to.portKey
                if (t.a == ka and t.b == kb) or (t.a == kb and t.b == ka) then l.seconds = t.minutes * 60 + T.TransportWait(t) end
            end
        end
    end
    return merged, dist[to]
end

-- The way there. A tram or a boat ridden only to catch a flight that you
-- could take where you are ("the tram to Ironforge, then fly to Refuge
-- Pointe" from Stormwind) is worth it only if it saves a lot: flying from
-- here is one flight, no loading screens, no work.
local function WalkTime(a, b) return (T._walkCost and T._walkCost(a, b)) or G.Dist(a, b) / 7 end
-- a ride timed in game (ns.RIDE_TIMES) between about these two places:
-- its seconds at your speed
local RIDE_NEAR = 250
function T.KnownRide(a, b, sp)
    if not (a and b and ns.RIDE_TIMES) then return end
    sp = sp or Speed()
    for _, r in ipairs(ns.RIDE_TIMES) do
        r._a = r._a or G.Pos(r.a)
        r._b = r._b or G.Pos(r.b)
        local pa, pb = r._a, r._b
        if pa and pb and a.cont == pa.cont then
            local fwd = G.Dist(a, pa) < RIDE_NEAR and G.Dist(b, pb) < RIDE_NEAR
            local back = G.Dist(a, pb) < RIDE_NEAR and G.Dist(b, pa) < RIDE_NEAR
            if fwd or back then return r.sec * (r.speed or MOUNT) / math.max(1, sp) end
        end
    end
end

function T.Route(from, to, toName, avoid)
    local legs, total = RouteCore(from, to, toName, avoid)
    if not legs then return legs, total end
    -- standing at a flight master, and the way is a ride: the flight from
    -- here, if it is about as quick - flying is one click, no work
    -- (Morgan's Vigil to Lakeshire: not the ride through the pass)
    if not (avoid and avoid.startAt) and total and total > AT_FM_MIN then
        local flies = false
        for _, l in ipairs(legs) do if l.kind ~= "walk" then flies = true break end end
        if not flies then
            local fm, fmD
            for _, f in ipairs(T.KnownFlights()) do
                local fp = G.Pos(f)
                local dd = fp and fp.cont == from.cont and G.Dist(from, fp)
                if dd and dd < AT_FM and (not fmD or dd < fmD) then fm, fmD = f, dd end
            end
            if fm then
                -- fly from here to each flight master you have, then on
                local fmp = G.Pos(fm)
                local bestL, bestT
                for _, f in ipairs(T.KnownFlights()) do
                    local fp = f.id ~= fm.id and G.Pos(f)
                    if fp and fp.cont == from.cont and not T.NoPath(fm.id, f.id) then
                        local fly = (T.FlightPlan(fm.id, f.id) or G.Dist(fmp, fp) * FLY_DETOUR / FLY) + FLY_OVERHEAD
                        local rest, rt = RouteCore(fp, to, toName, avoid)
                        if rest and rt and (not bestT or fly + rt < bestT) then
                            local A = { id = fm.id, name = fm.name, isFlight = true }
                            for k, v in pairs(fmp) do if A[k] == nil then A[k] = v end end
                            local B = { id = f.id, name = f.name, isFlight = true }
                            for k, v in pairs(fp) do if B[k] == nil then B[k] = v end end
                            local l2 = {}
                            local walkIn = G.Dist(from, fmp) > 5 and WalkTime(from, fmp) or 0
                            if walkIn > 0 then l2[1] = { kind = "walk", from = from, to = A, seconds = walkIn } end
                            l2[#l2 + 1] = { kind = "fly", from = A, to = B, seconds = fly - FLY_OVERHEAD }
                            fly = fly + walkIn
                            for _, l in ipairs(rest) do
                                if not (l.kind == "walk" and l.to and G.Dist(l.to, fp) < 5) then l2[#l2 + 1] = l end
                            end
                            bestL, bestT = l2, fly + rt
                        end
                    end
                end
                if bestL and bestT <= total + AT_FM_SLACK then legs, total = bestL, bestT end
            end
        end
    end
    local ride
    for i, l in ipairs(legs) do
        if l.kind ~= "walk" and l.kind ~= "fly" and l.kind ~= "hearth" then ride = ride or l
        elseif l.kind == "fly" and ride then
            local skip = {}
            for k, v in pairs(avoid and avoid.ports or {}) do skip[k] = v end
            if ride.from.portKey then skip[ride.from.portKey] = true end
            if ride.to.portKey then skip[ride.to.portKey] = true end
            local a2 = {}
            for k, v in pairs(avoid or {}) do a2[k] = v end
            a2.ports = skip
            local l2, t2 = RouteCore(from, to, toName, a2)
            local flies = false
            for _, x in ipairs(l2 or {}) do if x.kind == "fly" then flies = true end end
            if l2 and flies and t2 and total and t2 <= total + SWITCH_AFTER_FLY then return l2, t2 end
            break
        end
    end
    return legs, total
end

-- a flight master you do not have, close to a walk of the trip (in the
-- same zone): stop by and learn it - it saves the long ride next time
local FP_DETOUR = 900 -- yards off the way you still go for a flight path
local FP_EXTRA = 1500 -- yards more to walk in all: still worth it for a flight path
local FP_TOWN = 250   -- the same in a zone above your level (a town by the way)
local function SegOff(p, a, b)
    if not (p and a and b) or p.cont ~= a.cont or a.cont ~= b.cont then return math.huge end
    local vx, vy = b.wx - a.wx, b.wy - a.wy
    local len2 = vx * vx + vy * vy
    local t = len2 > 0 and math.max(0, math.min(1, ((p.wx - a.wx) * vx + (p.wy - a.wy) * vy) / len2)) or 0
    local cx, cy = a.wx + t * vx, a.wy + t * vy
    return math.sqrt((p.wx - cx) ^ 2 + (p.wy - cy) ^ 2)
end
function T.PickUpFlights(legs, Zones)
    if ns.db.learnFlights == false then return legs end
    -- only when we know which flight paths this character has (else every
    -- flight master looks new)
    if not T.FlightsLearned() then return legs end
    -- and never one the trip already flies from or to
    local flown = {}
    for _, l in ipairs(legs) do
        if l.kind == "fly" or (l.to and l.to.isFlight) or (l.from and l.from.isFlight) then
            if l.from and l.from.id then flown[l.from.id] = true end
            if l.to and l.to.id then flown[l.to.id] = true end
        end
    end
    local open = {}
    for id, f in pairs(FactionTable()) do
        if not ns.cdb.known[id] and not flown[id] then
            local p = G.Pos(f)
            if p then
                p.name, p.learn, p.id, p.npc, p.full, p.isFlight = f.name, true, id, T.FlightNpc(id), f.full, true
                open[#open + 1] = p
            end
        end
    end
    if #open == 0 then return legs end
    local out, used = {}, {}
    for _, l in ipairs(legs) do
        local pick
        if l.kind == "walk" and not (l.to.isFlight and l.to.learn) then
            -- the zone the walk is in: the one both ends share (a pass is in
            -- two), else both
            local fa, fb = Zones(l.from)
            local ta, tb = Zones(l.to)
            local zs = {}
            for _, z in ipairs({ fa, fb }) do if z and (z == ta or z == tb) then zs[z] = true end end
            if not next(zs) then
                if fa then zs[fa] = true end
                if ta then zs[ta] = true end
            end
            local best
            for _, f in ipairs(open) do
                local fz = Zones(f)
                local off = SegOff(f, l.from, l.to)
                -- (in a zone above your level only a town's own flight
                -- master, right by the way: Booty Bay, not across Stranglethorn)
                local okZone = not T.Dangerous(fz) or off < FP_TOWN
                -- or not far out of your way in all (a town's flight master
                -- is safe also in a zone above your level: Refuge Pointe)
                local extra = G.Dist(l.from, f) + G.Dist(f, l.to) - G.Dist(l.from, l.to)
                local ok = (okZone and off < FP_DETOUR) or extra < FP_EXTRA
                if not used[f.id] and fz and zs[fz] and ok and (not best or extra < best) then
                    pick, best = f, extra
                end
            end
        end
        if pick then
            used[pick.id] = true
            out[#out + 1] = { kind = "walk", from = l.from, to = pick }
            out[#out + 1] = { kind = "walk", from = pick, to = l.to }
        else
            out[#out + 1] = l
        end
    end
    return out
end

-- Leaving an area for somewhere far, with a flight master of your faction
-- in it that you do not have: worth the walk up first? Returns the flight
-- master, about how long the walk is, and whether to hearth from there.
local LEAVE_FAR = 3000   -- yards: the next place is this far (or on another continent)
local LEAVE_FP = 4000    -- yards: the flight master is at most this far from you
function T.LeaveFlightTip(me, target, legs)
    if not (me and target and T.FlightsLearned()) or ns.db.learnFlights == false then return end
    if target.cont == me.cont and G.Dist(me, target) < LEAVE_FAR then return end
    local zone = G.ZoneAt(me)
    if not zone then return end
    local best, bd
    for id, f in pairs(FactionTable()) do
        if not ns.cdb.known[id] then
            local p = G.Pos(f)
            local d = p and p.cont == me.cont and G.Dist(me, p)
            if d and d < LEAVE_FP and G.ZoneAt(p) == zone and not T.Dangerous(zone) and (not bd or d < bd) then
                best, bd = { id = id, map = p.map, x = p.x, y = p.y, name = f.name, npc = T.FlightNpc(id),
                    learn = true, isFlight = true }, d
            end
        end
    end
    if not best then return end
    for _, l in ipairs(legs or {}) do
        if (l.to and l.to.id == best.id) or (l.from and l.from.id == best.id) then return end
    end
    -- how long: a recorded way up there (from about here), else a guess
    local secs
    local fpPos = G.Pos(best)
    for key, s in pairs(ns.VIA_SECS or {}) do
        local m, x, y = key:match("^(%d+):([%d%.]+):([%d%.]+)")
        local kp = m and G.Pos({ map = tonumber(m), x = tonumber(x), y = tonumber(y) })
        local first = ns.VIAS[key] and ns.VIAS[key][1]
        local fp1 = first and G.Pos(first)
        if kp and fp1 and G.Dist(kp, fpPos) < 60 and G.Dist(me, fp1) < 250 then
            secs = s * 7 / math.max(7, Speed()) + G.Dist(me, fp1) / Speed()
        end
    end
    secs = secs or bd * 1.4 / Speed()
    best.seconds = secs
    best.hearth = T.HearthReady()
    return best
end

function T.Duration(sec)
    if not sec or sec == math.huge then return "?" end
    if sec < 60 then return "<1 min" end
    return ("%d min"):format(math.floor(sec / 60 + 0.5))
end

local KIND_TEXT = {
    boat = "Take the boat", zeppelin = "Take the zeppelin", tram = "Take the Deeprun Tram", airship = "Take the airship",
    swim = "Swim along the coast (keep close to the shore)",
    portal = "Step into the portal",
}
-- where a place is, as the zone map shows it (a flight master is kept on
-- the continent's map: "Searing Gorge 37.8, 30.6", not "Eastern Kingdoms")
local function Where(p)
    local z = p and G.ZoneAt(p)
    if z and z ~= p.map and G.IsZone(z) then
        local x, y = G.MapPos(p, z)
        if x then return G.ZoneName(z), ("%.1f, %.1f"):format(x, y) end
    end
    return G.ZoneName(p.map), G.Coords(p)
end
T.Where = Where

-- one line of text per leg
function T.LegText(l)
    if l.kind == "walk" and l.to.isFlight and l.to.learn then
        local tp = G.Pos(l.to)
        local what = (tp and not T.TaxiSeen(tp.cont)) and "and open the flight map (learn it if you lack it)" or "and learn the flight path"
        local zn, xy = Where(l.to)
        return ("Go to the flight master in |cffffd100%s|r%s " .. what .. "  |cff9d9d9d(%s %s)|r"):format(
            l.to.name or "?", l.to.npc and (" (" .. l.to.npc .. ")") or "", zn, xy)
    elseif l.kind == "walk" and l.to.isFlight then
        local zn, xy = Where(l.to)
        return ("Go to the flight master in |cffffd100%s|r  |cff9d9d9d(%s %s)|r"):format(l.to.name or "?", zn, xy)
    elseif l.kind == "walk" and l.to.isPass and l.to.gate then
        -- a city gate is no pass: in or out of the city
        local inCity = G.ZoneOf(l.from.map) == l.to.zA
        return ("%s %s the gates of |cffffd100%s|r  |cff9d9d9d(%s %s)|r"):format(T.Verb(), inCity and "out through" or "to",
            l.to.gate, G.ZoneName(l.to.map), G.Coords(l.to))
    elseif l.kind == "walk" and l.to.isPass then
        local into, out = l.into, l.out
        if not into then
            local fromZone = G.ZoneOf(l.from.map)
            into = (l.to.zA == fromZone) and l.to.zB or l.to.zA
            out = (into == l.to.zA) and l.to.zB or l.to.zA
        end
        return ("%s through the pass from %s to |cffffd100%s|r  |cff9d9d9d(%s %s)|r"):format(T.Verb(),
            G.ZoneName(out), G.ZoneName(into), G.ZoneName(l.to.map), G.Coords(l.to)) .. T.RepNote(l.to.rep)
    elseif l.kind == "walk" and l.to.isCave and l.to.mouth then
        return ("%s %s |cffffd100%s|r  |cff9d9d9d(%s %s)|r"):format(T.Verb(), l.to.mouthOut and "out of" or "into",
            l.to.name or "the mountain", G.ZoneName(l.to.map), G.Coords(l.to))
    elseif l.kind == "walk" and l.to.isCave then
        return ("Go to the cave entrance  |cff9d9d9d(%s %s)|r"):format(G.ZoneName(l.to.map), G.Coords(l.to))
    elseif l.kind == "walk" and l.to.portKey then
        return ("Go to %s  |cff9d9d9d(%s %s)|r"):format(l.to.name or "?", G.ZoneName(l.to.map), G.Coords(l.to))
    elseif l.kind == "walk" then
        local zone = G.ZoneName(l.to.map)
        if l.to.approx then return ("Go to %s  |cff9d9d9d(%s)|r"):format(l.to.name or "?", zone) end
        return ("Go to %s  |cff9d9d9d(%s %s)|r"):format(l.to.name or "?", zone, G.Coords(l.to))
    elseif l.kind == "fly" and l.onBoard then
        return ("Flying to |cffffd100%s|r"):format(l.to.name or "?")
    elseif l.kind == "fly" and l.from.learn then
        return ("Learn the flight path here, then fly to |cffffd100%s|r"):format(l.to.name or "?")
    elseif l.kind == "fly" then
        return ("Fly to |cffffd100%s|r%s%s"):format(l.to.name or "?",
            l.via and ("  |cff9d9d9d(over %s - one flight)|r"):format(table.concat(l.via, ", ")) or "",
            l.to.guess and "  |cff9d9d9d(if you have this flight path)|r" or "")
    elseif l.kind == "hearth" then
        return ("Use your Hearthstone (%s)"):format(l.to.name or "?")
    else
        if l.kind == "portal" then
            return ("Step into the portal to |cffffd100%s|r"):format(l.from.short or l.to.name or "?")
        end
        return ("%s: %s to |cffffd100%s|r"):format(KIND_TEXT[l.kind] or "Travel", l.from.name or "?", l.to.name or "?")
    end
end

-- /dr here: prints the current position (for fixing data)
function T.PrintHere()
    local map, x, y = G.Player()
    if map then ns.Print("map = %d, x = %.1f, y = %.1f  (%s)", map, x, y, G.ZoneName(map)) end
end

-- /dr route: how the trip to the current step was worked out (for fixing)
function T.DebugRoute()
    ns.Print("mount: riding skill %s, own mount %s, seen mounted %s, speed %.1f -> %s",
        tostring(RidingSkill()), tostring(OwnMount()), tostring(ns.cdb.seenMounted),
        ns.cdb.travelSpeed or 0, T.HasMount() and "has a mount" or "on foot")
    local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
    if not legs or #legs == 0 then ns.Print("route: no legs.") return end
    local Z, W = T._zones, T._walkCost
    local function zn(n)
        if not (Z and n) then return "?" end
        local a, b = Z(n)
        return tostring(a) .. (b and ("/" .. tostring(b)) or "")
    end
    ns.Print("route: speed %.1f yd/s, flights known: %s", Speed(), T.FlightsLearned() and "yes" or "no (all)")
    for i, l in ipairs(legs) do
        local extra = ""
        if l.kind == "walk" and W then
            local raw = G.Dist(l.from, l.to) / Speed()
            local w = W(l.from, l.to)
            extra = raw < math.huge and (" cost x%.2f"):format(w / math.max(raw, 0.01)) or ""
        end
        local d = G.Dist(l.from, l.to)
        ns.Print("%d %s %s [%s] -> %s [%s] %s%s", i, l.kind, l.from.name or "you", zn(l.from),
            l.to.name or "?", zn(l.to), d < math.huge and (math.floor(d) .. "yd") or "other continent", extra)
    end
    local me = G.PlayerPos()
    if me then
        local n = 0
        for id, f in pairs(FactionTable()) do
            if ns.cdb.known[id] then
                local p = G.Pos(f)
                if p then p.full = f.full end
                n = n + 1
                local d = p and G.Dist(me, p)
                if p then ns.Print("  flight %s [%s] %s", f.name or id, zn(p), d < math.huge and (math.floor(d) .. "yd") or "other continent") end
            end
        end
        ns.Print("  you [%s]", zn(me))
    end
end

----------------------------------------------------------------------
-- /dr rec: record a trip you make (a swim, a way over a mountain) as
-- points across maps, with the time it takes - to be built in for all.
--   /dr rec start <name>   start (a point where you stand)
--   /dr rec [note]         a point here, with a note ("in the water")
--   /dr rec stop           last point, and the time it took
-- While recording, a point is also kept every 15 s when you have moved.
----------------------------------------------------------------------
local REC_EVERY, REC_MOVE = 15, 40
local recLast, recAcc = nil, 0
local function RecPoint(note)
    local r = ns.db.recording
    if not r then return end
    local map, x, y = G.Player()
    local me = G.PlayerPos()
    local pt = { t = math.floor(GetTime() - r.start), note = note }
    if map and x then pt.map, pt.x, pt.y = map, math.floor(x * 100 + 0.5) / 100, math.floor(y * 100 + 0.5) / 100 end
    if me then pt.cont, pt.wx, pt.wy = me.cont, math.floor(me.wx), math.floor(me.wy) end
    if IsSwimming and IsSwimming() then pt.swim = true end
    table.insert(r.points, pt)
    recLast = me
    return pt
end

function T.Record(arg)
    arg = arg or ""
    local cmd, rest = arg:match("^(%S*)%s*(.-)$")
    if cmd == "start" then
        ns.db.recordings = ns.db.recordings or {}
        ns.db.recording = { name = rest ~= "" and rest or ("trip " .. (#ns.db.recordings + 1)), start = GetTime(),
            when = time and time() or 0, points = {} }
        RecPoint("start")
        ns.Print("recording |cffffd100%s|r: type |cffe8b04a/dr rec|r at every turn (|cffe8b04a/dr rec in the water|r adds a note), |cffe8b04a/dr rec stop|r at the end. A point is also kept every 15 s.", ns.db.recording.name)
    elseif cmd == "stop" then
        local r = ns.db.recording
        if not r then ns.Print("not recording.") return end
        RecPoint("end")
        r.seconds = math.floor(GetTime() - r.start)
        table.insert(ns.db.recordings, r)
        ns.db.recording = nil
        ns.Print("recorded |cffffd100%s|r: %d points, %d:%02d. Do a /reload so it is saved to the file.", r.name, #r.points, r.seconds / 60, r.seconds % 60)
    else
        if not ns.db.recording then ns.Print("start with |cffe8b04a/dr rec start <name>|r.") return end
        local pt = RecPoint(arg ~= "" and arg or nil)
        ns.Print("point %d%s (%s)", #ns.db.recording.points, arg ~= "" and (": " .. arg) or "",
            pt.map and ("%s %.1f, %.1f"):format(G.ZoneName(pt.map), pt.x, pt.y) or "no map here")
    end
end

-- the 15 s points (called once a second)
function T.RecordTick()
    local r = ns.db.recording
    if not r then return end
    recAcc = recAcc + 1
    if recAcc < REC_EVERY then return end
    recAcc = 0
    local me = G.PlayerPos()
    if not recLast or not me or G.Dist(me, recLast) >= REC_MOVE then RecPoint() end
end
