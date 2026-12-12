local _, ns = ...
local IP = {}
ns.ItemPopup = IP
ns:RegisterModule(IP)
IP._tag = "itempopup"

----------------------------------------------------------------------
-- An item in your bags that starts a quest of your trip (the Dark Iron
-- Map): a window in the middle of the screen with the item as a big
-- button. Click it and the quest opens, as from a right-click in the bag.
-- Using an item needs a secure button: it cannot be shown, hidden or
-- changed in combat, so then it waits until the fight is over.
----------------------------------------------------------------------
local UI, C = ns.UI, ns.UI.C
local frame, btn
local current        -- { bag, slot, item, quest, icon, name }
local snoozed = {}   -- quest -> true: "Not now" (until the next reload)

local function GetQuestInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local info = C_Container.GetContainerItemQuestInfo(bag, slot)
        if type(info) == "table" then return info.questID, info.isActive end
        return
    end
    if GetContainerItemQuestInfo then
        local _, q, active = GetContainerItemQuestInfo(bag, slot)
        return q, active
    end
end

local function GetItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) == "table" then return info.itemID, info.iconFileID, info.hyperlink end
        return
    end
    if GetContainerItemInfo then
        local icon, _, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
        return id, icon, link
    end
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

-- a quest of a dungeon (or extra) you have picked, to be accepted
local function InTrip(q)
    for key in pairs(ns.cdb.selected or {}) do
        local d = ns.dungeons[key]
        for _, s in ipairs(d and d.steps or {}) do
            if s.quest == q and s.type == "accept" then return d end
        end
    end
end

local function Find()
    for bag = 0, 4 do
        for slot = 1, NumSlots(bag) do
            local ok, q, active = pcall(GetQuestInfo, bag, slot)
            if ok and type(q) == "number" and q > 0 and not active and not snoozed[q] then
                local item, icon, link = GetItem(bag, slot)
                local d = InTrip(q)
                if d and item and not (ns.db.itemNever or {})[item]
                    and ns.Quests.State(q, d) == 0 then
                    local name = link and link:match("%[(.-)%]") or (GetItemInfo and GetItemInfo(item)) or "?"
                    return { bag = bag, slot = slot, item = item, quest = q, icon = icon, name = name,
                        title = ns.QuestTitle(q, d) }
                end
            end
        end
    end
end

local function SavePos()
    local p, _, rp, x, y = frame:GetPoint()
    ns.db.itemPopupPos = { p, rp, x, y }
end

local function Place()
    frame:ClearAllPoints()
    local p = ns.db.itemPopupPos
    if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
end

local function Build()
    frame = CreateFrame("Frame", "DungeonReadyItemPopup", UIParent)
    frame:SetSize(300, 196)
    frame:SetFrameStrata("DIALOG")
    UI.Backdrop(frame)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    Place()

    -- top bar: drag to move
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
    bar:SetHeight(24)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePos() end)
    frame.head = UI.Text(bar, 11, C.gold)
    frame.head:SetPoint("LEFT", 10, -2)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        if current then snoozed[current.quest] = true end
        if not InCombatLockdown() then frame:Hide() end
    end)

    frame.title = UI.Text(frame, 15, C.goldL)
    frame.title:SetPoint("TOP", 0, -30)
    frame.title:SetJustifyH("CENTER")
    frame.title:SetText("This starts the next quest")

    -- the item: a secure button that uses it from your bag
    btn = CreateFrame("Button", "DungeonReadyItemPopupButton", frame, "SecureActionButtonTemplate")
    btn:SetSize(52, 52)
    btn:SetPoint("TOP", 0, -56)
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("type", "item")
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    ring:SetBlendMode("ADD")
    ring:SetPoint("CENTER")
    ring:SetSize(96, 96)
    ring:SetVertexColor(1, 0.82, 0.3)
    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local t = 0
    btn:SetScript("OnUpdate", function(_, el)
        t = t + el
        ring:SetAlpha(0.55 + math.sin(t * 4) * 0.35)
    end)
    btn:SetScript("OnEnter", function()
        if current and GameTooltip then
            GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetBagItem, GameTooltip, current.bag, current.slot)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    frame.name = UI.Text(frame, 13, C.text)
    frame.name:SetPoint("TOP", btn, "BOTTOM", 0, -8)
    frame.name:SetJustifyH("CENTER")
    frame.sub = UI.Text(frame, 11, C.dim)
    frame.sub:SetPoint("TOP", frame.name, "BOTTOM", 0, -4)
    frame.sub:SetWidth(270)
    frame.sub:SetJustifyH("CENTER")

    local function Link(text, x, onClick)
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(130, 16)
        b:SetPoint("BOTTOM", x, 10)
        local fs = UI.Text(b, 11, C.dim)
        fs:SetPoint("CENTER")
        fs:SetText(text)
        b:SetScript("OnEnter", function() fs:SetTextColor(C.goldL[1], C.goldL[2], C.goldL[3]) end)
        b:SetScript("OnLeave", function() fs:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end)
        b:SetScript("OnClick", onClick)
    end
    Link("Not now", -70, function()
        if current then snoozed[current.quest] = true end
        if not InCombatLockdown() then frame:Hide() end
    end)
    Link("Never for this item", 70, function()
        if current then
            ns.db.itemNever = ns.db.itemNever or {}
            ns.db.itemNever[current.item] = true
        end
        if not InCombatLockdown() then frame:Hide() end
    end)
    frame:Hide()
end

function IP.Check()
    if ns.db.itemPopup == false then
        if frame and frame:IsShown() and not InCombatLockdown() then frame:Hide() end
        return
    end
    if InCombatLockdown() then IP.pending = true return end
    IP.pending = nil
    local found = Find()
    if not found then
        current = nil
        if frame then frame:Hide() end
        return
    end
    if not frame then Build() end
    current = found
    btn:SetAttribute("item", ("%d %d"):format(found.bag, found.slot))
    btn.icon:SetTexture(found.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    local d = InTrip(found.quest)
    frame.head:SetText("Dungeon Ready" .. (d and ("  ·  " .. d.name) or ""))
    frame.name:SetText(found.name)
    frame.sub:SetText(found.title and found.title ~= "?"
        and ("Click it to read it and accept |cffffd100%s|r"):format(found.title)
        or "Click it to read it and accept the quest")
    frame:Show()
end

function IP.ResetPosition()
    ns.db.itemPopupPos = nil
    if frame and not InCombatLockdown() then Place() end
end

----------------------------------------------------------------------
-- A quest buff that holds you still (Farsen's Far Sight): a button that
-- ends it - right-clicking the buff, in one click. Also a secure button
-- (the game lets only a click end a buff), so not in combat.
----------------------------------------------------------------------
local aura, auraBtn
-- (newer clients have C_UnitAuras, older ones UnitBuff)
local function BuffAt(i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if ok and type(a) == "table" then return a.name, a.icon end
        if ok then return end
    end
    if UnitBuff then
        local ok, name, icon = pcall(UnitBuff, "player", i)
        if ok then return name, icon end
    end
end

local function FindAura()
    for i = 1, 40 do
        local name, icon = BuffAt(i)
        if not name then break end
        if not ns.Secret(name) and ns.CANCEL_AURAS and ns.CANCEL_AURAS[name] then return name, icon end
    end
end

local function BuildAura()
    aura = CreateFrame("Frame", "DungeonReadyAuraPopup", UIParent)
    aura:SetSize(280, 74)
    aura:SetFrameStrata("DIALOG")
    UI.Backdrop(aura)
    aura:SetPoint("TOP", UIParent, "TOP", 0, -160)
    aura.icon = aura:CreateTexture(nil, "ARTWORK")
    aura.icon:SetSize(28, 28)
    aura.icon:SetPoint("TOPLEFT", 12, -10)
    aura.text = UI.Text(aura, 12, C.goldL)
    aura.text:SetPoint("LEFT", aura.icon, "RIGHT", 8, 0)
    aura.text:SetPoint("RIGHT", -12, 0)
    -- a plain game button that runs /cancelaura (and /stopcasting for a
    -- channel): the game only lets a click do this
    auraBtn = CreateFrame("Button", "DungeonReadyAuraPopupButton", aura, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    auraBtn:SetSize(150, 22)
    auraBtn:SetPoint("BOTTOM", 0, 10)
    auraBtn:RegisterForClicks("AnyUp", "AnyDown")
    auraBtn:SetAttribute("type", "macro")
    auraBtn:SetText("End the vision")
    aura:Hide()
end

function IP.CheckAura()
    if InCombatLockdown() then return end
    local name, icon = FindAura()
    if not name then
        if aura then aura:Hide() end
        return
    end
    if not aura then BuildAura() end
    auraBtn:SetAttribute("macrotext", "/stopcasting\n/cancelaura " .. name)
    aura.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    aura.text:SetText(ns.CANCEL_AURAS[name] or "Seen enough?")
    aura:Show()
end

----------------------------------------------------------------------
-- The way on starts with your hearthstone: a button for it on the screen
-- (also a secure button: a click uses the item). X hides it for this trip.
----------------------------------------------------------------------
local hearth, hearthBtn, hearthDismissed
local function BuildHearth()
    hearth = CreateFrame("Frame", "DungeonReadyHearthPopup", UIParent)
    hearth:SetSize(280, 74)
    hearth:SetFrameStrata("DIALOG")
    UI.Backdrop(hearth)
    hearth:SetMovable(true)
    hearth:SetClampedToScreen(true)
    local p = ns.db.hearthPopupPos
    if p then hearth:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else hearth:SetPoint("TOP", UIParent, "TOP", 0, -160) end
    hearth:EnableMouse(true)
    hearth:RegisterForDrag("LeftButton")
    hearth:SetScript("OnDragStart", function() hearth:StartMoving() end)
    hearth:SetScript("OnDragStop", function()
        hearth:StopMovingOrSizing()
        local a, _, b, x, y = hearth:GetPoint()
        ns.db.hearthPopupPos = { a, b, x, y }
    end)
    hearth.icon = hearth:CreateTexture(nil, "ARTWORK")
    hearth.icon:SetSize(28, 28)
    hearth.icon:SetPoint("TOPLEFT", 12, -10)
    hearth.text = UI.Text(hearth, 12, C.goldL)
    hearth.text:SetPoint("LEFT", hearth.icon, "RIGHT", 8, 0)
    hearth.text:SetPoint("RIGHT", -28, 0)
    local close = CreateFrame("Button", nil, hearth, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        hearthDismissed = hearth.key
        if not InCombatLockdown() then hearth:Hide() end
    end)
    hearthBtn = CreateFrame("Button", "DungeonReadyHearthPopupButton", hearth, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    hearthBtn:SetSize(150, 22)
    hearthBtn:SetPoint("BOTTOM", 0, 10)
    hearthBtn:RegisterForClicks("AnyUp", "AnyDown")
    hearthBtn:SetAttribute("type", "item")
    hearthBtn:SetAttribute("item", "item:6948")
    hearthBtn:SetText("Use Hearthstone")
    hearth:Hide()
end

function IP.CheckHearth()
    if InCombatLockdown() then return end
    local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
    local first = legs and legs[1]
    local want = ns.db.hearthPopup ~= false and first and first.kind == "hearth"
        and ns.Travel.HearthReady() and not UnitOnTaxi("player")
    local key = want and ((first.to and first.to.name or "?") .. ">" .. tostring(legs[#legs] and legs[#legs].to and legs[#legs].to.name))
    if not want or key == hearthDismissed then
        if hearth then hearth:Hide() end
        return
    end
    if not hearth then BuildHearth() end
    hearth.key = key
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(6948)) or (GetItemIcon and GetItemIcon(6948))
    hearth.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_Rune_01")
    hearth.text:SetText(("Quicker: use your Hearthstone (%s)"):format(first.to and first.to.name or "?"))
    hearth:Show()
end

function IP:Init()
    ns:On("UNIT_AURA", function(unit) if unit == "player" then IP.CheckAura() end end)
    ns:On("PLAYER_REGEN_ENABLED", function() IP.CheckAura() end)
    ns:On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) if unit == "player" then C_Timer.After(0.3, IP.CheckAura) end end)
    local function Soon() C_Timer.After(0.5, IP.Check) end
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_ENTERING_WORLD" }) do
        ns:On(e, Soon)
    end
    ns:On("PLAYER_REGEN_ENABLED", function() if IP.pending then Soon() end end)
    C_Timer.After(3, IP.Check)
end

-- when the trip changes (a dungeon picked): look again
function IP:Refresh()
    if not InCombatLockdown() then IP.Check(); IP.CheckHearth() end
end
