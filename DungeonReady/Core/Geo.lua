local _, ns = ...
local G = {}
ns.Geo = G

-- Map coordinates in the data are 0-100. World positions are in yards,
-- with a continent (instance) id: two points are only comparable on the
-- same continent.
local cache = {}
function G.World(map, x, y)
    if not (map and x and y) then return end
    local key = map .. ":" .. x .. ":" .. y
    local c = cache[key]
    if c == nil then
        c = false
        if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
            local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
            if ok and cont and pos then c = { cont, pos.x, pos.y } end
        end
        cache[key] = c
    end
    if c then return c[1], c[2], c[3] end
end

function G.Player()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not map then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not x or x == 0 then return end
    return map, x * 100, y * 100
end

-- { cont, wx, wy } for a place { map, x, y }
function G.Pos(p)
    if not p then return end
    local c, wx, wy = G.World(p.map, p.x, p.y)
    if c then return { cont = c, wx = wx, wy = wy, map = p.map, x = p.x, y = p.y, cave = p.cave } end
end

function G.PlayerPos()
    local map, x, y = G.Player()
    if map then return G.Pos({ map = map, x = x, y = y }) end
end

-- the zone a map belongs to (a cave or sub-map -> its zone)
local zoneCache = {}
function G.ZoneOf(map)
    if not map then return end
    local z = zoneCache[map]
    if z == nil then
        z = map
        local info = C_Map and C_Map.GetMapInfo and ns.Try(C_Map.GetMapInfo, map)
        local guard = 0
        while info and info.mapType and info.mapType > 3 and info.parentMapID and info.parentMapID > 0 and guard < 6 do
            z = info.parentMapID
            info = ns.Try(C_Map.GetMapInfo, z)
            guard = guard + 1
        end
        zoneCache[map] = z
    end
    return z
end

-- a real zone (not a continent or the world map)?
function G.IsZone(map)
    local info = map and C_Map and C_Map.GetMapInfo and ns.Try(C_Map.GetMapInfo, map)
    return info and info.mapType == 3 or false
end

-- the zone you stand in. A cave right under a continent (the outer halls of
-- Uldaman, say) has no zone above it: then ask the continent what is there.
function G.ZoneAt(pos, map)
    local z = G.ZoneOf(map or (pos and pos.map))
    if not z or G.IsZone(z) or not pos then return z end
    local x, y = G.MapPos(pos, z)
    if x and C_Map.GetMapInfoAtPosition then
        local info = ns.Try(C_Map.GetMapInfoAtPosition, z, x / 100, y / 100)
        local guard = 0
        while info and info.mapType and info.mapType > 3 and info.parentMapID and guard < 6 do
            info = ns.Try(C_Map.GetMapInfo, info.parentMapID)
            guard = guard + 1
        end
        if info and info.mapType == 3 then return info.mapID end
    end
    return z
end

-- a zone of a continent by its name ("Loch Modan", "Elwynn" for Elwynn Forest)
local byName = {}
function G.ZoneByName(cont, name)
    if not (cont and name and C_Map and C_Map.GetMapChildrenInfo) then return end
    local list = byName[cont]
    if not list then
        list = ns.Try(C_Map.GetMapChildrenInfo, cont, 3, true) or {}
        if #list == 0 and ns.Travel and ns.Travel.ZoneIds then
            -- (the flight map is not the parent of the zones: ask each zone
            -- we know for its name)
            for _, id in ipairs(ns.Travel.ZoneIds()) do
                local info = C_Map.GetMapInfo and ns.Try(C_Map.GetMapInfo, id)
                if info and info.name then list[#list + 1] = { mapID = id, name = info.name } end
            end
        end
        byName[cont] = list
    end
    local want = name:lower()
    for _, m in ipairs(list) do
        local n = (m.name or ""):lower()
        if n == want then return m.mapID end
    end
    for _, m in ipairs(list) do
        local n = (m.name or ""):lower()
        if n:sub(1, #want) == want or want:sub(1, #n) == n then return m.mapID end
    end
end

-- a world position back to map coordinates on a given map
function G.MapPos(pos, map)
    if not (pos and map and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
    local ok, _, mp = pcall(C_Map.GetMapPosFromWorldPos, pos.cont, CreateVector2D(pos.wx, pos.wy), map)
    if ok and mp then return mp.x * 100, mp.y * 100 end
end

function G.Dist(a, b)
    if not (a and b) or a.cont ~= b.cont then return math.huge end
    return math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2)
end

function G.ZoneName(map)
    local info = map and ns.Try(C_Map.GetMapInfo, map)
    return info and info.name or "?"
end

-- continent uiMapID that contains a map (for the taxi API)
function G.ContinentMap(map)
    local continentType = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
    local info = map and ns.Try(C_Map.GetMapInfo, map)
    while info and info.mapType ~= continentType and info.parentMapID and info.parentMapID > 0 do
        info = ns.Try(C_Map.GetMapInfo, info.parentMapID)
    end
    return info and info.mapType == continentType and info.mapID
end

function G.Coords(p)
    if not (p and p.x) then return "" end
    return ("%.1f, %.1f"):format(p.x, p.y)
end
