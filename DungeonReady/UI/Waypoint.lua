local _, ns = ...
local WP = {}
ns.Waypoint = WP

----------------------------------------------------------------------
-- Waypoint: where to go next. Our own arrow (and map marks) always know
-- the target; with "Arrow to use: TomTom" in the options, TomTom's arrow
-- gets it too, and ours stays hidden. Only the waypoint Dungeon Ready made
-- is ever removed from TomTom.
----------------------------------------------------------------------
local tomtomUid

local function TomTomOn()
    return ns.db.arrowMode == "tomtom" and TomTom and TomTom.AddWaypoint
end

local function ClearTomTom()
    if tomtomUid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
    tomtomUid = nil
end

function WP.Set(map, x, y, title, announce, radius)
    if not (map and x and y) then return end
    if ns.Arrow then ns.Arrow.Set(map, x, y, title, radius) end
    ClearTomTom()
    if TomTomOn() then
        local plain = (title or "Dungeon Ready"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local ok, uid = pcall(TomTom.AddWaypoint, TomTom, map, x / 100, y / 100,
            { title = plain, persistent = false, minimap = true, world = true, crazy = true, from = "Dungeon Ready" })
        if ok then tomtomUid = uid end
    end
    if announce then ns.Print("waypoint: %s (%s %.1f, %.1f)", title or "?", ns.Geo.ZoneName(map), x, y) end
end

-- remove our waypoint (guide closed)
function WP.Clear()
    if ns.Arrow then ns.Arrow.Clear() end
    ClearTomTom()
end

function WP.HasTomTom() return TomTom ~= nil and TomTom.AddWaypoint ~= nil end
