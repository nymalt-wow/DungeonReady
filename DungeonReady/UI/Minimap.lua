local _, ns = ...
local M = {}
ns.MinimapButton = M
ns:RegisterModule(M)
M._tag = "minimap"

----------------------------------------------------------------------
-- Minimap button: left click = dungeons, right click = guide. Drag it.
----------------------------------------------------------------------
function M:Init()
    local b = CreateFrame("Button", "DungeonReadyMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.MEDIA .. "logo")
    icon:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(ns.MEDIA .. "logo")
    hl:SetAllPoints()
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)

    local function Place()
        local a = math.rad(ns.db.minimapAngle or 210)
        local r = (Minimap:GetWidth() / 2) + 6
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    Place()
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local s = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            ns.db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            Place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, btn)
        -- left: the guide when a plan is running (else the picker); right: the picker
        if btn == "RightButton" or #ns.Planner.Selected() == 0 then ns.Picker:Toggle() else ns.Guide:Toggle() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddDoubleLine("Dungeon Ready", "v" .. ns.VERSION, 0.91, 0.69, 0.29, 0.6, 0.6, 0.6)
        local done, total = ns.Planner.Progress()
        if total > 0 then GameTooltip:AddLine(("%d / %d steps"):format(done, total), 1, 1, 1) end
        GameTooltip:AddLine("Left click: show/hide guide", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right click: choose dungeons", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    M.button = b
    b:SetShown(ns.db.showMinimap ~= false)
end

function M.ApplySettings()
    if M.button then M.button:SetShown(ns.db.showMinimap ~= false) end
end
