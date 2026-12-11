local _, ns = ...
local H = {}
ns.TaxiHint = H
ns:RegisterModule(H)
H._tag = "taxihint"

----------------------------------------------------------------------
-- On the flight map: a bouncing arrow and a glow on the flight master the
-- guide wants you to fly to.
----------------------------------------------------------------------
local hint

local function Build(parent)
    hint = CreateFrame("Frame", nil, parent)
    hint:SetSize(40, 40)
    hint:SetFrameStrata("HIGH")

    local glow = hint:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(ns.MEDIA .. "target_ring")
    glow:SetPoint("CENTER")
    glow:SetSize(46, 46)
    hint.glow = glow

    local arrow = hint:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture(ns.MEDIA .. "arrow_dp")
    arrow:SetSize(22, 44)
    hint.arrow = arrow

    local label = hint:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    label:SetTextColor(1, 0.87, 0.55)
    hint.label = label

    local t = 0
    hint:SetScript("OnUpdate", function(_, el)
        t = t + el
        local bob = math.sin(t * 5) * 4
        arrow:ClearAllPoints()
        arrow:SetPoint("BOTTOM", hint, "CENTER", 0, 10 + bob)
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", arrow, "TOP", 0, 2)
        local s = 40 + math.sin(t * 4) * 6
        glow:SetSize(s, s)
        glow:SetAlpha(0.75 + math.sin(t * 4) * 0.25)
    end)
    hint:Hide()
end

-- the flight master to fly to: first "fly" leg of the guide's trip
local function Destination()
    local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
    for _, l in ipairs(legs or {}) do
        if l.kind == "fly" then return l.to end
    end
end

function H.Hide() if hint then hint:Hide() end end

local function Show()
    if not ns.db.taxiHint or not (ns.Guide and ns.Guide.Active and ns.Guide.Active()) then H.Hide() return end
    local dest = Destination()
    if not (dest and dest.id) then if hint then hint:Hide() end return end
    local map = GetTaxiMapID and GetTaxiMapID()
    if not (map and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local slot
    for _, n in ipairs(ns.Try(C_TaxiMap.GetAllTaxiNodes, map) or {}) do
        if n.nodeID == dest.id then slot = n.slotIndex break end
    end
    if not slot then return end
    local parent = TaxiFrame or FlightMapFrame
    if not parent then return end
    if not hint then Build(parent) end
    hint:SetParent(parent)
    hint:SetFrameStrata("HIGH")
    hint:ClearAllPoints()
    local button = _G["TaxiButton" .. slot]
    if button and button:IsShown() then
        hint:SetPoint("CENTER", button, "CENTER")
    else
        -- no button to hang on: place it from the node position on the map
        local area = TaxiRouteMap or TaxiMap or parent
        local x, y = TaxiNodePosition and TaxiNodePosition(slot)
        if not x then return end
        hint:SetPoint("CENTER", area, "BOTTOMLEFT", x * area:GetWidth(), y * area:GetHeight())
    end
    hint.label:SetText("Fly here: " .. (dest.name or ""))
    hint:Show()
    ns.Print("fly to |cffffd100%s|r (marked on the flight map).", dest.name or "?")
end

function H:Init()
    ns:On("TAXIMAP_OPENED", function()
        -- the guide re-plans with the flight paths read from this map first
        C_Timer.After(0.4, function()
            if ns.Guide and ns.Guide.ComputeLegs then ns.Guide:ComputeLegs(true) end
            Show()
        end)
    end)
    ns:On("TAXIMAP_CLOSED", function() if hint then hint:Hide() end end)
end
