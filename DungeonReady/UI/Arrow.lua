local _, ns = ...
local A = {}
ns.Arrow = A
ns:RegisterModule(A)
A._tag = "arrow"
local G = ns.Geo

----------------------------------------------------------------------
-- Our own direction arrow. Map waypoints (and TomTom's arrow) stop
-- working in caves and other sub-maps, because you are no longer on the
-- zone map. This arrow works from world positions, so it keeps pointing
-- in caves too. Drag it to move it; /dr arrow shows or hides it.
----------------------------------------------------------------------
local frame, target
local ARRIVED = 8 -- yards

local function Build()
    frame = CreateFrame("Frame", "DungeonReadyArrow", UIParent)
    frame:SetSize(64, 84)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.arrowPos = { p, rp, x, y }
    end)
    local pos = ns.db.arrowPos
    if pos then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("TOP", 0, -120) end

    frame.tex = frame:CreateTexture(nil, "ARTWORK")
    frame.tex:SetTexture(ns.MEDIA .. "arrow_dp")
    frame.tex:SetSize(28, 56)
    frame.tex:SetPoint("TOP")
    frame.name = frame:CreateFontString(nil, "OVERLAY")
    frame.name:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    frame.name:SetTextColor(1, 0.87, 0.55)
    frame.name:SetPoint("TOP", frame.tex, "BOTTOM", 0, -2)
    frame.dist = frame:CreateFontString(nil, "OVERLAY")
    frame.dist:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    frame.dist:SetTextColor(0.85, 0.85, 0.85)
    frame.dist:SetPoint("TOP", frame.name, "BOTTOM", 0, -1)

    local acc = 0
    local check = 0
    frame:SetScript("OnUpdate", function(self, el)
        acc = acc + el
        if acc < 0.05 then return end
        check = check + acc
        acc = 0
        -- nothing left to point at (the last step done, the extra taken off
        -- the list): the arrow goes, whatever was left behind
        if check > 1 then
            check = 0
            if ns.Guide and ns.Guide.HasTarget and not ns.Guide.HasTarget() then A.Clear() return end
        end
        A.Update()
    end)
    frame:Hide()
end

-- where the target is from you: yards east, yards north, distance
local function Offset()
    if not (target and target.pos) then return end
    local me = G.PlayerPos()
    if not (me and me.cont == target.pos.cont) then return end
    local dx, dy = target.pos.wx - me.wx, target.pos.wy - me.wy
    local d = math.sqrt(dx * dx + dy * dy)
    -- which world axis is east and which is north: measured on the map you
    -- are on (one step east, one step north), so no axis order is assumed
    local _, ex, ey = G.World(me.map, me.x + 1, me.y)
    local _, nx, ny = G.World(me.map, me.x, me.y - 1)
    if not (ex and nx) then return end
    ex, ey, nx, ny = ex - me.wx, ey - me.wy, nx - me.wx, ny - me.wy
    local ue = math.sqrt(ex * ex + ey * ey)
    local un = math.sqrt(nx * nx + ny * ny)
    local east = (dx * ex + dy * ey) / (ue * ue) * ue
    local north = (dx * nx + dy * ny) / (un * un) * un
    return east, north, d
end

function A.Update()
    if not (frame and target) then return end
    local facing = GetPlayerFacing and GetPlayerFacing()
    local east, north, d = Offset()
    if not (facing and east) then
        frame.tex:SetAlpha(0.3)
        frame.dist:SetText(IsInInstance() and "" or "?")
        return
    end
    if d < (target.radius or ARRIVED) then
        frame.tex:SetAlpha(0.3)
        frame.dist:SetText("|cff73d973you are there|r")
        return
    end
    frame.tex:SetAlpha(1)
    -- facing: 0 = north, growing counter-clockwise (toward west)
    local bearing = math.atan2(-east, north)
    local rel = bearing - facing
    frame.tex:SetRotation(rel + math.pi) -- the art points down
    frame.dist:SetText(A.DistText(d))
end

local function Clock(sec)
    sec = math.floor(sec + 0.5)
    if sec >= 3600 then return ("%d:%02d:%02d"):format(sec / 3600, (sec % 3600) / 60, sec % 60) end
    return ("%d:%02d"):format(sec / 60, sec % 60)
end
A.Clock = Clock

-- "1.4 km  ~2:05": the time at the speed you go (on a mount, in travel
-- form...); in the air: when you land
function A.DistText(d)
    local text = d >= 1000 and ("%.1f km"):format(d / 1000) or ("%d yd"):format(d)
    -- on a way: the time is for all of it, to its end (Pocket Litter), not
    -- just to the next point
    local rest = target and ns.Guide and ns.Guide.RestFor and ns.Guide.RestFor(target.map, target.x, target.y)
    local T = ns.Travel
    local left, where, guess = T.FlightLeft()
    if left then
        local when = (guess and left < 5) and "landing soon" or ("lands in " .. (guess and "~" or "") .. Clock(left))
        return ("%s  |cff9d9d9d·|r  |cffffd100%s|r"):format(text, when)
    end
    local sp = T.SpeedNow()
    if sp and sp > 0 and rest and rest > 0 then
        text = text .. ("  |cff9d9d9d~%s in all|r"):format(Clock((d + rest) / sp))
    elseif sp and sp > 0 and d >= 30 then
        text = text .. ("  |cff9d9d9d~%s|r"):format(Clock(d / sp))
    end
    -- a long way on foot with a mount in the bags
    if (d + (rest or 0)) >= 300 and T.HasMount() and IsOutdoors and IsOutdoors() and not (IsMounted and IsMounted())
        and not (IsInInstance and IsInInstance()) and not (UnitOnTaxi and UnitOnTaxi("player"))
        and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        text = text .. "  |cffff9040mount up|r"
    end
    return text
end

-- called by the waypoint code: where the guide sends you now
function A.Set(map, x, y, title, radius)
    if not frame then return end
    local pos = G.Pos({ map = map, x = x, y = y })
    if not pos then A.Clear() return end
    target = { pos = pos, title = title, map = map, x = x, y = y, radius = radius }
    -- keep it short over the arrow: cut at a word, at most about 48 letters
    -- (colour codes and the grey part in brackets are not counted)
    local t = title or ""
    local plain = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if #plain > 52 then
        plain = plain:gsub("%s*%(.-%)%s*$", "")
        if #plain > 52 then plain = plain:sub(1, 48):gsub("%s+%S*$", "") .. "..." end
        t = plain
    end
    frame.name:SetText(t)
    if A.Wanted() then frame:Show() else frame:Hide() end
    A.Update()
    A.UpdatePins()
end

-- our arrow on screen? (Options: arrow to use; /dr arrow hides it too)
function A.Wanted()
    return (ns.db.arrowMode or "dp") == "dp" and ns.db.arrowShown ~= false
end

function A.ApplySettings()
    if not frame then return end
    frame:SetScale(ns.db.arrowScale or 1)
    frame:SetMovable(not ns.db.arrowLock)
    if ns.db.arrowLock then frame:RegisterForDrag() else frame:RegisterForDrag("LeftButton") end
    frame:SetShown(target ~= nil and A.Wanted())
    A.UpdatePins()
end

function A.ResetPosition()
    ns.db.arrowPos = nil
    if frame then frame:ClearAllPoints(); frame:SetPoint("TOP", 0, -120) end
end

function A.TargetForTest() return target and target.title end
function A.Clear()
    target = nil
    if frame then frame:Hide() end
    A.UpdatePins()
end

----------------------------------------------------------------------
-- Map marks: the arrow's target as a Dungeon Ready mark on the world map
-- and on the minimap. They go away when you get there.
----------------------------------------------------------------------
local mapPin, miniPin
local OUTDOOR = { 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 } -- minimap width in yards per zoom
local INDOOR = { 300, 240, 180, 120, 80, 50 }

-- Is the minimap showing the indoor scale? IsIndoors() does not say (in
-- Ironforge it answers "outdoors" while the minimap uses the indoor scale).
-- The minimap keeps one zoom setting for outdoors and one for indoors: nudge
-- the zoom and see which of the two follows - the way HereBeDragons does it.
local minimapIndoors = false
local checking = false -- our own zoom nudge fires the zoom event too: not again then
local function CheckMinimapIndoors()
    if checking or not (Minimap and Minimap.GetZoom and Minimap.SetZoom and GetCVar) then return end
    checking = true
    local zoom = Minimap:GetZoom()
    if GetCVar("minimapZoom") == GetCVar("minimapInsideZoom") then
        Minimap:SetZoom(zoom < 2 and zoom + 1 or zoom - 1)
    end
    minimapIndoors = tonumber(GetCVar("minimapZoom")) ~= Minimap:GetZoom()
    Minimap:SetZoom(zoom)
    checking = false
end
A.CheckMinimapIndoors = CheckMinimapIndoors

local function MakePin(parent, size, name)
    local f = CreateFrame("Frame", name, parent)
    f:SetSize(size, size)
    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetTexture(ns.MEDIA .. "target_ring")
    f.ring:SetAllPoints()
    f.logo = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.logo:SetTexture(ns.MEDIA .. "logo")
    f.logo:SetPoint("CENTER")
    f.logo:SetSize(size * 0.62, size * 0.62)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Dungeon Ready", 1, 0.82, 0)
        GameTooltip:AddLine(target.title or "", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:Hide()
    return f
end

local function WorldPin()
    local wm = WorldMapFrame
    local child = wm and wm.ScrollContainer and wm.ScrollContainer.Child
    if not (child and wm:IsShown() and target and not target.arrived and target.pos and ns.db.mapPin) then
        if mapPin then mapPin:Hide() end
        return
    end
    mapPin = mapPin or MakePin(child, 26, "DungeonReadyMapPin")
    local m = wm.GetMapID and wm:GetMapID()
    local x, y
    if m == target.map then
        x, y = target.x / 100, target.y / 100
    elseif m and C_Map.GetMapPosFromWorldPos then
        local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, target.pos.cont, CreateVector2D(target.pos.wx, target.pos.wy), m)
        if ok and pos then x, y = pos.x, pos.y end
    end
    if not x or x < 0 or x > 1 or y < 0 or y > 1 then mapPin:Hide() return end
    local w, h = child:GetSize()
    local scale = wm.ScrollContainer.GetCanvasScale and wm.ScrollContainer:GetCanvasScale() or 1
    local size = 26 / (scale > 0 and scale or 1)
    mapPin:SetSize(size, size)
    mapPin.logo:SetSize(size * 0.62, size * 0.62)
    mapPin:ClearAllPoints()
    mapPin:SetPoint("CENTER", child, "TOPLEFT", x * w, -y * h)
    mapPin:SetFrameLevel(child:GetFrameLevel() + 2000)
    mapPin:Show()
end

local function MiniPin()
    if not (Minimap and target and not target.arrived and ns.db.miniPin) then
        if miniPin then miniPin:Hide() end
        return
    end
    local east, north = Offset()
    if not east then if miniPin then miniPin:Hide() end return end
    miniPin = miniPin or MakePin(Minimap, 18, "DungeonReadyMiniPin")
    -- how many yards the minimap shows: asked from the minimap itself where the
    -- game can tell (the modern minimap), else the classic table
    local yards
    if Minimap.GetViewRadius then
        local ok, rad = pcall(Minimap.GetViewRadius, Minimap)
        if ok and rad and rad > 0 then yards = rad * 2 end
    end
    if not yards then
        local zoom = (Minimap:GetZoom() or 0) + 1
        yards = (minimapIndoors and INDOOR or OUTDOOR)[zoom] or 466
    end
    local r = Minimap:GetWidth() / 2
    local px, py = east / (yards / 2) * r, north / (yards / 2) * r
    if GetCVar and GetCVar("rotateMinimap") == "1" then
        local a = -(GetPlayerFacing and GetPlayerFacing() or 0)
        px, py = px * math.cos(a) - py * math.sin(a), px * math.sin(a) + py * math.cos(a)
    end
    local dist = math.sqrt(px * px + py * py)
    local edge = r - 8
    if dist > edge then
        -- outside what the minimap shows: only on the rim if you want that (the
        -- arrow on screen shows the way); a mark that keeps the same distance
        -- from you looks like a place, and misleads
        if not ns.db.miniPinEdge then miniPin:Hide() return end
        px, py = px / dist * edge, py / dist * edge
        miniPin:SetAlpha(0.5)
        miniPin:SetScale(0.7)
    else
        miniPin:SetAlpha(1)
        miniPin:SetScale(1)
    end
    miniPin:ClearAllPoints()
    miniPin:SetPoint("CENTER", Minimap, "CENTER", px, py)
    miniPin:SetFrameLevel(Minimap:GetFrameLevel() + 20)
    miniPin:Show()
end

-- /dr pin: what the minimap mark is based on (to find out why it floats)
function A.DebugPin()
    local east, north, d = Offset()
    local rad, src
    if Minimap.GetViewRadius then
        local ok, r = pcall(Minimap.GetViewRadius, Minimap)
        if ok then rad, src = r, "GetViewRadius" end
    end
    local zoom = (Minimap:GetZoom() or 0) + 1
    local indoors = minimapIndoors
    local tab = (indoors and INDOOR or OUTDOOR)[zoom]
    ns.Print("pin: target %s, %s yd away (east %s, north %s)", target and (target.title or "?") or "none",
        d and ("%.0f"):format(d) or "?", east and ("%.0f"):format(east) or "?", north and ("%.0f"):format(north) or "?")
    ns.Print("pin: minimap %s px wide, zoom %d, %s; view radius %s (%s), table %s yd wide",
        ("%.0f"):format(Minimap:GetWidth() or 0), zoom, indoors and "indoors" or "outdoors",
        rad and ("%.1f"):format(rad) or "none", src or "-", tab or "?")
    local pt = miniPin and miniPin:IsShown() and { miniPin:GetPoint(1) }
    ns.Print("pin: shown %s at %s, %s; rotate minimap %s", miniPin and miniPin:IsShown() and "yes" or "no",
        pt and ("%.0f"):format(pt[4] or 0) or "-", pt and ("%.0f"):format(pt[5] or 0) or "-",
        GetCVar and GetCVar("rotateMinimap") or "?")
end

function A.UpdatePins()
    if target and not target.arrived then
        local _, _, d = Offset()
        if d and d < (target.radius or ARRIVED) then target.arrived = true end -- there: the marks go away
    end
    WorldPin()
    MiniPin()
end

function A.Toggle()
    ns.db.arrowShown = ns.db.arrowShown == false
    if A.Wanted() and target then frame:Show() else frame:Hide() end
    ns.Print("direction arrow %s.", ns.db.arrowShown and "on" or "off")
end

function A:Init()
    Build()
    frame:SetScale(ns.db.arrowScale or 1)
    if ns.db.arrowLock then frame:SetMovable(false); frame:RegisterForDrag() end
    -- the marks move with you (minimap) and with the map you look at
    local driver, acc = CreateFrame("Frame"), 0
    driver:SetScript("OnUpdate", function(_, el)
        -- the minimap mark every frame, so it sticks to the ground as you move
        if target or (miniPin and miniPin:IsShown()) then ns.Safe("minimap pin", MiniPin) end
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        if target or (mapPin and mapPin:IsShown()) or (miniPin and miniPin:IsShown()) then ns.Safe("map pins", A.UpdatePins) end
    end)
    for _, ev in ipairs({ "MINIMAP_UPDATE_ZOOM", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        ns:On(ev, function() if not checking then pcall(CheckMinimapIndoors) end; checking = false end)
    end
    pcall(CheckMinimapIndoors)
    if WorldMapFrame then
        WorldMapFrame:HookScript("OnShow", function() A.UpdatePins() end)
        if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() A.UpdatePins() end) end
    end
end
