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
        -- (closed: you will ride - the plan without the hearthstone for a while)
        ns.Travel.hearthDeclined = GetTime()
        if ns.Guide and ns.Guide.ComputeLegs then ns.Guide:ComputeLegs(true); ns.Guide:Layout(); ns.Guide:SetWaypoint(false) end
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

-- you chose "then hearthstone home" for a side trip: the plan has left
-- that zone and you are still in it
local function ChosenHearth()
    local st = ns.cdb.sideTrip
    if not (st and st.mode == "hearth" and st.zone and not st.hearthDone) then return end
    local me = ns.Geo.PlayerPos()
    local m = ns.Planner.MainCurrent and ns.Planner.MainCurrent()
    if not me then return end
    if me.map ~= st.zone then
        -- (gone from there: by the hearthstone or otherwise)
        if st.hearthSeen then st.hearthDone = true end
        return
    end
    if m and m.place and m.place.map == st.zone then return end
    st.hearthSeen = true
    return true
end

function IP.CheckHearth()
    if InCombatLockdown() then return end
    local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
    local first = legs and legs[1]
    local chosen = ChosenHearth()
    local want = ns.db.hearthPopup ~= false and (chosen or (first and first.kind == "hearth"))
        and ns.Travel.HearthReady() and not UnitOnTaxi("player")
    local key = want and (chosen and "side" or ((first.to and first.to.name or "?") .. ">" .. tostring(legs[#legs] and legs[#legs].to and legs[#legs].to.name)))
    if not want or key == hearthDismissed then
        if hearth then hearth:Hide() end
        return
    end
    if not hearth then BuildHearth() end
    hearth.key = key
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(6948)) or (GetItemIcon and GetItemIcon(6948))
    hearth.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_Rune_01")
    if chosen then
        local b = ns.Travel.Bind()
        hearth.text:SetText(("Done here - hearth home as you chose (%s)"):format(b and b.name or "?"))
    else
        hearth.text:SetText(("Quicker: use your Hearthstone (%s)"):format(first.to and first.to.name or "?"))
    end
    hearth:Show()
end

----------------------------------------------------------------------
-- Quests of a dungeon you have not chosen that start right where you are
-- (Wailing Caverns in Ratchet): a box that offers them as a side trip -
-- picked up now and done as far as they go out in the world, so they
-- are done when you go to the dungeon later
----------------------------------------------------------------------
local side, sideRows = nil, {}
-- dungeon key -> where you said "Not now" (or closed it): kept over a
-- /reload, so the box does not come back at once
local function Snoozes()
    ns.cdb.sideSnooze = ns.cdb.sideSnooze or {}
    return ns.cdb.sideSnooze
end
local SIDE_W = 360
local SNOOZE_AWAY = 600 -- yards: leave the area and it may come again
local function BuildSide()
    side = CreateFrame("Frame", "DungeonReadySidePopup", UIParent)
    side:SetSize(SIDE_W, 150)
    side:SetFrameStrata("DIALOG")
    UI.Backdrop(side)
    side:SetMovable(true)
    side:SetClampedToScreen(true)
    local p = ns.db.sidePopupPos
    if p then side:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else side:SetPoint("TOP", UIParent, "TOP", 0, -200) end
    side:EnableMouse(true)
    side:RegisterForDrag("LeftButton")
    side:SetScript("OnDragStart", function() side:StartMoving() end)
    side:SetScript("OnDragStop", function()
        side:StopMovingOrSizing()
        local a, _, b, x, y = side:GetPoint()
        ns.db.sidePopupPos = { a, b, x, y }
    end)
    side.icon = side:CreateTexture(nil, "ARTWORK")
    side.icon:SetSize(28, 28)
    side.icon:SetPoint("TOPLEFT", 12, -10)
    side.head = UI.Text(side, 12, C.goldL)
    side.head:SetPoint("TOPLEFT", side.icon, "TOPRIGHT", 8, -1)
    side.head:SetPoint("RIGHT", -28, 0)
    side.text = UI.Text(side, 11, C.text)
    side.text:SetPoint("TOPLEFT", side.icon, "BOTTOMLEFT", 0, -6)
    side.text:SetWidth(SIDE_W - 24)
    local close = CreateFrame("Button", nil, side, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        if side.d then Snoozes()[side.d.key] = ns.Geo.PlayerPos() or true end
        side:Hide()
    end)
    -- Escape closes it (as "Not now")
    tinsert(UISpecialFrames, "DungeonReadySidePopup")
    side:SetScript("OnHide", function()
        if type(side.d) == "table" and not ns.cdb.sideTrip then Snoozes()[side.d.key] = ns.Geo.PlayerPos() or true end
    end)
    side.go = UI.Button(side, "Do them now", 110, 22, function()
        if not side.d then return end
        local qs = {}
        for _, it in ipairs(side.list or {}) do qs[it.s.quest] = true end
        ns.Planner.StartSide(side.d, qs)
        side:Hide()
        if ns.Guide and ns.Guide.Show then ns.Guide:Show() end
    end)
    side.go.tip = "Pick the quests up now, and the guide takes you through what can be done out here. Then back to your plan."
    side.later = UI.Button(side, "Not now", 90, 22, function()
        if side.d then Snoozes()[side.d.key] = ns.Geo.PlayerPos() or true end
        side:Hide()
    end)
    side.later.tip = "Hide this until you have left the area"
    side.never = UI.Button(side, "Never", 90, 22, function()
        if side.d then
            ns.cdb.sideNever = ns.cdb.sideNever or {}
            ns.cdb.sideNever[side.d.key] = true
            ns.Print("no more side-trip offers for %s on this character (|cffe8b04a/dr side reset|r to undo).", side.d.name)
        end
        side:Hide()
    end)
    side.go:SetPoint("BOTTOMLEFT", 14, 12)
    side.later:SetPoint("LEFT", side.go, "RIGHT", 8, 0)
    side.never:SetPoint("LEFT", side.later, "RIGHT", 8, 0)
    side:Hide()
end

local function SideRow(i)
    local r = sideRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, side)
    r:SetSize(SIDE_W - 24, 28)
    r.title = UI.Text(r, 11, C.goldL)
    r.title:SetPoint("TOPLEFT", 0, 0)
    r.title:SetWidth(SIDE_W - 90)
    r.title:SetWordWrap(false)
    r.dist = UI.Text(r, 10, C.dim)
    r.dist:SetPoint("TOPRIGHT", 0, 0)
    r.dist:SetJustifyH("RIGHT")
    r.sub = UI.Text(r, 10, C.dim)
    r.sub:SetPoint("TOPLEFT", 10, -13)
    r.sub:SetWidth(SIDE_W - 34)
    r.sub:SetWordWrap(false)
    sideRows[i] = r
    return r
end

function IP.CheckSide()
    if ns.db.sidePopup == false or UnitOnTaxi("player") or UnitAffectingCombat("player")
        or ns.cdb.sideTrip or not ns.Planner.SideOffer then
        if side then side:Hide() end
        return
    end
    local G = ns.Geo
    local me = G.PlayerPos()
    -- "Not now": until you have left the area
    local sideSnooze = Snoozes()
    for key, at in pairs(sideSnooze) do
        if type(at) ~= "table" or (me and (at.cont ~= me.cont or G.Dist(me, at) > SNOOZE_AWAY)) then sideSnooze[key] = nil end
    end
    local d, list = ns.Planner.SideOffer(me)
    if d and (sideSnooze[d.key] or (ns.cdb.sideNever and ns.cdb.sideNever[d.key])) then d = nil end
    if not d then
        if side then side:Hide() end
        return
    end
    if not side then BuildSide() end
    side.d, side.list = d, list
    side.icon:SetTexture(d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    side.head:SetText(("While you are here: %s"):format(d.name))
    side.text:SetText(("%d quest(s) for %s start here and suit your level. Do them now, and they are done when you go to the dungeon later."):format(#list, d.name))
    local y = -10 - 28 - 6 - side.text:GetStringHeight() - 8
    for _, r in ipairs(sideRows) do r:Hide() end
    for i, it in ipairs(list) do
        local r = SideRow(i)
        local npc = it.s.npcKey and ns.NPCS[it.s.npcKey]
        r.title:SetText(("%s%s"):format(ns.QuestTitle(it.s.quest, d), npc and ("  |cff9d9d9d- " .. npc.name .. "|r") or ""))
        r.dist:SetText(it.d < 20 and "here" or ("%d yd"):format(it.d))
        local sub = it.inside and "pick up now - the rest is in the dungeon" or "can be done out here, now"
        if it.after then sub = ("after %s - %s"):format(ns.QuestTitle(it.after, d), it.inside and "the rest is in the dungeon" or "done out here") end
        r.sub:SetText(sub)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, y)
        r:Show()
        y = y - 30
    end
    side:SetHeight(-y + 44)
    side:Show()
end

----------------------------------------------------------------------
-- An open hand-in of the side trip, and the plan leaves its zone (you
-- took Stepping Stones, the next step is in Stonetalon, Raptor Horns
-- waits in Ratchet): how do you want to get it done?
----------------------------------------------------------------------
local choice, choiceRows = nil, {}
local CHOICE_W = 360
local function Mins(sec)
    local m = math.floor((sec or 0) / 60 + 0.5)
    return m <= 0 and "0 min" or ("+%d min"):format(m)
end
local function BuildChoice()
    choice = CreateFrame("Frame", "DungeonReadyChoicePopup", UIParent)
    choice:SetSize(CHOICE_W, 220)
    choice:SetFrameStrata("DIALOG")
    UI.Backdrop(choice)
    choice:SetMovable(true)
    choice:SetClampedToScreen(true)
    local p = ns.db.choicePopupPos
    if p then choice:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else choice:SetPoint("TOP", UIParent, "TOP", 0, -200) end
    choice:EnableMouse(true)
    choice:RegisterForDrag("LeftButton")
    choice:SetScript("OnDragStart", function() choice:StartMoving() end)
    choice:SetScript("OnDragStop", function()
        choice:StopMovingOrSizing()
        local a, _, b, x, y = choice:GetPoint()
        ns.db.choicePopupPos = { a, b, x, y }
    end)
    choice.head = UI.Text(choice, 12, C.goldL)
    choice.head:SetPoint("TOPLEFT", 14, -12)
    choice.head:SetPoint("RIGHT", -28, 0)
    choice.head:SetText("Choose your way")
    choice.text = UI.Text(choice, 11, C.text)
    choice.text:SetPoint("TOPLEFT", 14, -32)
    choice.text:SetWidth(CHOICE_W - 28)
    local close = CreateFrame("Button", nil, choice, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        ns.Planner.ChooseSide("later")
        choice:Hide()
    end)
    -- Escape closes it (as "later"); a /reload does not bring it back
    tinsert(UISpecialFrames, "DungeonReadyChoicePopup")
    choice:SetScript("OnHide", function()
        local st = ns.cdb.sideTrip
        if st and not st.mode then ns.Planner.ChooseSide("later") end
    end)
    choice.go = UI.Button(choice, "Go", 100, 22, function()
        local pick
        for _, r in ipairs(choiceRows) do if r:IsShown() and r.cb:GetChecked() then pick = r.way end end
        if pick then ns.Planner.ChooseSide(pick.kind, pick) end
        choice:Hide()
    end)
    choice.go:SetPoint("BOTTOM", 0, 12)
    choice:Hide()
end
local function ChoiceRow(i)
    local r = choiceRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, choice)
    r:SetSize(CHOICE_W - 28, 44)
    r.cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.cb:SetSize(22, 22)
    r.cb:SetPoint("TOPLEFT", 0, 2)
    r.cb:SetScript("OnClick", function(self)
        for _, o in ipairs(choiceRows) do o.cb:SetChecked(o == r) end
    end)
    r.title = UI.Text(r, 11, C.goldL)
    r.title:SetPoint("TOPLEFT", 26, -2)
    r.title:SetWidth(CHOICE_W - 110)
    r.title:SetWordWrap(false)
    r.extra = UI.Text(r, 11, C.dim)
    r.extra:SetPoint("TOPRIGHT", 0, -2)
    r.extra:SetJustifyH("RIGHT")
    r.sub = UI.Text(r, 10, C.dim)
    r.sub:SetPoint("TOPLEFT", 26, -16)
    r.sub:SetWidth(CHOICE_W - 56)
    choiceRows[i] = r
    return r
end

function IP.CheckChoice()
    local PL = ns.Planner
    if not PL.SideChoice or InCombatLockdown() or UnitOnTaxi("player") then return end
    if choice and choice:IsShown() then
        -- (the side trip is over: nothing to choose)
        if not (ns.cdb.sideTrip and PL.side) then choice:Hide() end
        return
    end
    local open, m, ways, town = PL.SideChoice()
    if not open then return end
    if not choice then BuildChoice() end
    local d = PL.sideDungeon
    local first = open[1]
    local npc = first.npcKey and ns.NPCS[first.npcKey]
    local names = {}
    for _, e in ipairs(open) do
        local t = ns.QuestTitle(e.quest, d)
        local dup = false
        for _, n in ipairs(names) do if n == t then dup = true end end
        if not dup then names[#names + 1] = t end
    end
    town = town or ns.Geo.ZoneName(first.place.map) or "?"
    local zone = (m.place and ns.Geo.ZoneName(m.place.map)) or "the next zone"
    -- what comes with it: the follow-up quest there (Smart Drinks, done in
    -- the dungeon)
    local follow
    for _, e in ipairs(open) do
        if e.type == "accept" and e.quest ~= first.quest then
            for _, pre in ipairs(ns.Quests.Prereqs(e.quest)) do
                if pre == first.quest then follow = e end
            end
        end
    end
    local txt = ("%s is ready to hand in at %s%s."):format(ns.QuestTitle(first.quest, d), town,
        npc and (" (" .. npc.name .. ")") or "")
    if follow then
        txt = txt .. (" Then pick up the follow-up, %s%s|r%s."):format(UI.Hex(C.goldL), ns.QuestTitle(follow.quest, d),
            PL.SideInside(d, follow.quest) and (" - you do that one inside " .. d.name) or "")
    end
    choice.text:SetText(txt)
    for _, r in ipairs(choiceRows) do r:Hide() end
    local y = -32 - choice.text:GetStringHeight() - 10
    local best, bestX
    for i, w in ipairs(ways) do
        local r = ChoiceRow(i)
        r.way = w
        if w.kind == "now" then
            r.title:SetText(("Via %s now"):format(town))
            r.sub:SetText(("Hand in on the way, then on to %s."):format(zone))
        elseif w.kind == "fly" then
            r.title:SetText(("%s, then fly to %s"):format(zone, w.to or town))
            r.sub:SetText(("After the %s quests: learn the flight path at %s, fly to %s and hand in."):format(zone, w.fp.name, w.to or town))
        else
            r.title:SetText(("%s, then hearthstone home"):format(zone))
            r.sub:SetText(("After the %s quests: hearth home%s. Skip the flight path. Hand in next time you are in %s.%s"):format(
                zone, w.bind and (" (" .. w.bind .. ")") or "", town, w.ready and "" or " |cff9d9d9d(hearthstone on cooldown now)|r"))
        end
        r.extra:SetText(Mins(w.extra))
        if w.kind ~= "hearth" and (not bestX or w.extra < bestX) then best, bestX = r, w.extra end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, y)
        r:Show()
        y = y - 20 - math.max(14, r.sub:GetStringHeight()) - 8
    end
    -- (the quickest way that still hands in: chosen to start with)
    for _, r in ipairs(choiceRows) do r.cb:SetChecked(r == best) end
    choice:SetHeight(-y + 44)
    if ns.cdb.sideTrip then ns.cdb.sideTrip.asked = true end
    choice:Show()
end

-- "hearthstone home" was chosen: when the plan has left that zone, the
-- hearthstone button once; and when an open hand-in is near again, a line
-- in the chat
local function SideTick()
    local st = ns.cdb.sideTrip
    local PL = ns.Planner
    if not (st and PL.side) then return end
    -- near an open hand-in again (in Ratchet after all)
    local me = ns.Geo.PlayerPos()
    local near
    for _, e in ipairs(PL.side) do
        if e.type == "turnin" and not PL.EntryDone(e) then
            local p = e.place and ns.Geo.Pos(e.place)
            if me and p and p.cont == me.cont and ns.Geo.Dist(me, p) <= 300 then near = e end
        end
    end
    if near and st.asked and not st.reminded and st.mode ~= "now" then
        st.reminded = true
        local npc = near.npcKey and ns.NPCS[near.npcKey]
        ns.Print("|cffffd100%s|r is ready to hand in here%s - the guide takes you there.",
            ns.QuestTitle(near.quest, PL.sideDungeon), npc and (" (" .. npc.name .. ")") or "")
    elseif not near then
        st.reminded = nil
    end
end

----------------------------------------------------------------------
-- Two ways about as quick, each with a flight path of its own (the boat
-- from Menethil to Southshore, or on foot by Refuge Pointe): choose once
----------------------------------------------------------------------
local alt, altRows = nil, {}
local ALT_W = 360
local function WayTitle(L)
    for _, l in ipairs(L) do
        if l.kind == "boat" or l.kind == "zeppelin" or l.kind == "tram" then
            return ("%s to %s"):format(l.kind == "boat" and "Boat" or l.kind == "zeppelin" and "Zeppelin" or "Tram",
                ((l.to and l.to.name) or "?"):gsub(" dock$", ""):gsub(" tower$", ""))
        end
    end
    local via
    for _, l in ipairs(L) do if l.to and l.to.learn then via = l.to.name end end
    return via and ("On foot via %s"):format((via:match("^([^,]+)") or via)) or "On foot"
end
local function AltDone(pick)
    local o = alt and alt.offer
    if not o then return end
    alt.offer = nil
    ns.cdb.routeAsked = ns.cdb.routeAsked or {}
    ns.cdb.routeAsked[o.key] = true
    if pick == "alt" then
        ns.cdb.routeAvoid = ns.cdb.routeAvoid or {}
        ns.cdb.routeAvoid[o.key] = o.avoid
    end
    ns.Guide.altOffer = nil
    ns.Guide.dirtyLegs = true
    ns.RequestUpdate(0)
end
local function BuildAlt()
    alt = CreateFrame("Frame", "DungeonReadyAltPopup", UIParent)
    alt:SetSize(ALT_W, 170)
    alt:SetFrameStrata("DIALOG")
    UI.Backdrop(alt)
    alt:SetMovable(true)
    alt:SetClampedToScreen(true)
    local p = ns.db.choicePopupPos
    if p then alt:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else alt:SetPoint("TOP", UIParent, "TOP", 0, -200) end
    alt:EnableMouse(true)
    alt:RegisterForDrag("LeftButton")
    alt:SetScript("OnDragStart", function() alt:StartMoving() end)
    alt:SetScript("OnDragStop", function()
        alt:StopMovingOrSizing()
        local a, _, b, x, y = alt:GetPoint()
        ns.db.choicePopupPos = { a, b, x, y }
    end)
    alt.head = UI.Text(alt, 12, C.goldL)
    alt.head:SetPoint("TOPLEFT", 14, -12)
    alt.head:SetPoint("RIGHT", -28, 0)
    alt.head:SetText("Two ways, about as quick")
    alt.text = UI.Text(alt, 11, C.text)
    alt.text:SetPoint("TOPLEFT", 14, -32)
    alt.text:SetWidth(ALT_W - 28)
    local close = CreateFrame("Button", nil, alt, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() alt:Hide() end)
    tinsert(UISpecialFrames, "DungeonReadyAltPopup")
    -- (closed without Go: the quickest way, and do not ask again)
    alt:SetScript("OnHide", function() if not alt.going then AltDone("main") end end)
    alt.go = UI.Button(alt, "Go", 100, 22, function()
        local pick = "main"
        for _, r in ipairs(altRows) do if r:IsShown() and r.cb:GetChecked() then pick = r.pick end end
        alt.going = true
        AltDone(pick)
        alt:Hide()
        alt.going = nil
    end)
    alt.go:SetPoint("BOTTOM", 0, 12)
    alt:Hide()
end
local function AltRow(i)
    local r = altRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, alt)
    r:SetSize(ALT_W - 28, 40)
    r.cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.cb:SetSize(22, 22)
    r.cb:SetPoint("TOPLEFT", 0, 2)
    r.cb:SetScript("OnClick", function() for _, o in ipairs(altRows) do o.cb:SetChecked(o == r) end end)
    r.title = UI.Text(r, 11, C.goldL)
    r.title:SetPoint("TOPLEFT", 26, -2)
    r.title:SetWidth(ALT_W - 110)
    r.title:SetWordWrap(false)
    r.extra = UI.Text(r, 11, C.dim)
    r.extra:SetPoint("TOPRIGHT", 0, -2)
    r.extra:SetJustifyH("RIGHT")
    r.sub = UI.Text(r, 10, C.dim)
    r.sub:SetPoint("TOPLEFT", 26, -16)
    r.sub:SetWidth(ALT_W - 56)
    altRows[i] = r
    return r
end

function IP.CheckAlt()
    local o = ns.Guide and ns.Guide.altOffer
    if alt and alt:IsShown() then
        -- (gone on to another step: the question is old)
        local cur = ns.Planner.Current()
        if not (alt.offer and cur and cur.uid == alt.offer.key) then alt.going = true; alt:Hide(); alt.going = nil end
        return
    end
    if not o or ns.db.altPopup == false or InCombatLockdown() or UnitOnTaxi("player") then return end
    if not alt then BuildAlt() end
    alt.offer = o
    alt.text:SetText(("To %s - choose the way (and so the flight path you get):"):format(o.target or "the next step"))
    for _, r in ipairs(altRows) do r:Hide() end
    local y = -32 - alt.text:GetStringHeight() - 10
    local function Fps(list)
        local n = {}
        for _, f in ipairs(list) do n[#n + 1] = (f.name or "?"):match("^([^,]+)") or f.name end
        return #n > 0 and ("+ flight path " .. table.concat(n, ", ")) or "no new flight path"
    end
    for i, w in ipairs({ { o.main, "main" }, { o.alt, "alt" } }) do
        local way, pick = w[1], w[2]
        local r = AltRow(i)
        r.pick = pick
        r.title:SetText(WayTitle(way.legs))
        r.extra:SetText(("~%s"):format(ns.Mins(way.secs)))
        local boat = WayTitle(way.legs):find("^Boat") or WayTitle(way.legs):find("^Zeppelin")
        r.sub:SetText(Fps(way.learn) .. (boat and ". The time counts a wait at the dock." or "."))
        -- (the quicker of the two, to start with)
        local quick = (o.alt.secs < o.main.secs) and "alt" or "main"
        r.cb:SetChecked(pick == quick)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, y)
        r:Show()
        y = y - 20 - math.max(14, r.sub:GetStringHeight()) - 8
    end
    alt:SetHeight(-y + 44)
    -- (asked: not again after a /reload)
    ns.cdb.routeAsked = ns.cdb.routeAsked or {}
    ns.cdb.routeAsked[o.key] = true
    alt:Show()
end

----------------------------------------------------------------------
-- Quests another addon took for you (Zygor, Questie, Leatrix: "accept
-- quests automatically"). The game does not say who pressed Accept, but
-- an addon does it the moment the quest window opens - no one reads and
-- clicks that fast. While you follow Dungeon Ready: as soon as the quest
-- window is closed, a box lists the ones that are not part of your plan,
-- ready to drop (a quest of another dungeon is listed, but not ticked).
----------------------------------------------------------------------
local AUTO_FAST = 1.2  -- seconds from the quest window to Accept: an addon
local detailAt = -100
local autoTaken = {}   -- quest ID -> { at = where }
local autoBox, autoRows = nil, {}
IP._autoRows = autoRows
local AUTO_W = 340

local function Following()
    return ns.db.autoQuestPopup ~= false and (next(ns.cdb.selected) ~= nil or ns.cdb.sideTrip ~= nil)
end

-- part of your plan (a chosen dungeon or extra, or the side trip)?
local function InPlan(q, title)
    -- (a quest in more than one dungeon - The God Hakkar is in the Sunken
    -- Temple and in Lower Blackrock Spire: Owner names one you chose first)
    local d = ns.Quests.Owner(q, title)
    -- (a follow-up of a quest of a dungeon you chose: part of it too)
    if not d or not ns.cdb.selected[d.key] then
        for _, pre in ipairs(ns.Quests.Prereqs(q) or {}) do
            local pd = ns.Quests.Owner(pre)
            if pd and ns.cdb.selected[pd.key] then return true, pd end
        end
    end
    if not d then return false end
    if ns.cdb.selected[d.key] then return true, d end
    local st = ns.cdb.sideTrip
    if st and st.key == d.key then return true, d end
    return false, d
end

IP._InPlan = InPlan

local function BuildAuto()
    autoBox = CreateFrame("Frame", "DungeonReadyAutoQuestPopup", UIParent)
    autoBox:SetSize(AUTO_W, 120)
    autoBox:SetFrameStrata("DIALOG")
    UI.Backdrop(autoBox)
    autoBox:SetMovable(true)
    autoBox:SetClampedToScreen(true)
    local p = ns.db.autoQuestPopupPos
    if p then autoBox:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else autoBox:SetPoint("TOP", UIParent, "TOP", 0, -240) end
    autoBox:EnableMouse(true)
    autoBox:RegisterForDrag("LeftButton")
    autoBox:SetScript("OnDragStart", function() autoBox:StartMoving() end)
    autoBox:SetScript("OnDragStop", function()
        autoBox:StopMovingOrSizing()
        local a, _, b, x, y = autoBox:GetPoint()
        ns.db.autoQuestPopupPos = { a, b, x, y }
    end)
    autoBox.head = UI.Text(autoBox, 12, C.goldL)
    autoBox.head:SetPoint("TOPLEFT", 14, -12)
    autoBox.head:SetPoint("RIGHT", -28, 0)
    autoBox.head:SetText("Quests taken by another addon")
    autoBox.text = UI.Text(autoBox, 11, C.text)
    autoBox.text:SetPoint("TOPLEFT", 14, -32)
    autoBox.text:SetWidth(AUTO_W - 28)
    autoBox.text:SetText("These were accepted automatically and are not part of your plan:")
    local function Done()
        for _, r in ipairs(autoRows) do if r.q then autoTaken[r.q] = nil end end
        autoBox:Hide()
    end
    local close = CreateFrame("Button", nil, autoBox, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", Done)
    tinsert(UISpecialFrames, "DungeonReadyAutoQuestPopup")
    autoBox:SetScript("OnHide", function()
        for _, r in ipairs(autoRows) do if r.q then autoTaken[r.q] = nil end end
    end)
    autoBox.drop = UI.Button(autoBox, "Abandon checked", 130, 22, function()
        local n = 0
        for _, r in ipairs(autoRows) do
            if r:IsShown() and r.q and r.cb:GetChecked() then
                if ns.Quests.Abandon(r.q) then n = n + 1 end
            end
        end
        if n > 0 then ns.Print("abandoned %d quest(s).", n) end
        Done()
    end)
    autoBox.keep = UI.Button(autoBox, "Keep them", 100, 22, Done)
    autoBox.drop:SetPoint("BOTTOMLEFT", 14, 12)
    autoBox.keep:SetPoint("LEFT", autoBox.drop, "RIGHT", 8, 0)
    autoBox:Hide()
end

local function AutoRow(i)
    local r = autoRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, autoBox)
    r:SetSize(AUTO_W - 28, 22)
    r.cb = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.cb:SetSize(22, 22)
    r.cb:SetPoint("LEFT", 0, 0)
    r.title = UI.Text(r, 11, C.goldL)
    r.title:SetPoint("LEFT", r.cb, "RIGHT", 4, 0)
    r.title:SetWidth(AUTO_W - 60)
    r.title:SetWordWrap(false)
    autoRows[i] = r
    return r
end

function IP.AutoDebug()
    ns.Print("quests taken lately (seconds from the quest window to Accept; under %.1f = an addon):", AUTO_FAST)
    for _, it in ipairs(IP.autoLog or {}) do
        local e = ns.Quests.LogEntry(it.q)
        ns.Print("  %s (%d): %.2f s%s%s", e and e.title or "?", it.q, it.dt, it.follow and "" or " - not following a plan",
            autoTaken[it.q] and " - in the box" or "")
    end
    if not IP.autoLog then ns.Print("  none since the last /reload") end
end

function IP.CheckAuto()
    if not next(autoTaken) then return end
    if not Following() then wipe(autoTaken) return end
    -- (the guide closed - paused: quests taken now are your own business)
    if not ns.cdb.guideShown then wipe(autoTaken) return end
    if InCombatLockdown() or (QuestFrame and QuestFrame:IsShown()) or (GossipFrame and GossipFrame:IsShown()) then return end
    local G = ns.Geo
    local me = G.PlayerPos()
    local list = {}
    for q, it in pairs(autoTaken) do
        local e = ns.Quests.LogEntry(q)
        if not e then
            autoTaken[q] = nil -- gone from the log already
        else
            local plan, d = InPlan(q, e.title)
            -- (a quest of a dungeon's chain - To The Hinterlands for the Sunken
            -- Temple - is no quest to drop, chosen or not: the overview shows
            -- it under its dungeon)
            local chain = d ~= nil
            if not chain then
                for _, pre in ipairs(ns.Quests.Prereqs(q) or {}) do
                    if ns.Quests.Owner(pre) then chain = true break end
                end
            end
            if plan or chain then
                autoTaken[q] = nil
            else
                list[#list + 1] = { q = q, title = e.title, d = d }
            end
        end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return (a.d and 1 or 0) < (b.d and 1 or 0) end)
    -- (the same list already up: leave your ticks as they are)
    local ids = {}
    for _, it in ipairs(list) do ids[#ids + 1] = it.q end
    local key = table.concat(ids, ",")
    if autoBox and autoBox:IsShown() and autoBox.key == key then return end
    if not autoBox then BuildAuto() end
    autoBox.key = key
    for _, r in ipairs(autoRows) do r:Hide(); r.q = nil end
    local y = -32 - autoBox.text:GetStringHeight() - 6
    for i, it in ipairs(list) do
        local r = AutoRow(i)
        r.q = it.q
        r.title:SetText(it.d and ("%s  |cff9d9d9d(for %s)|r"):format(it.title, it.d.name) or it.title)
        r.cb:SetChecked(not it.d)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, y)
        r:Show()
        y = y - 24
    end
    autoBox:SetHeight(-y + 44)
    autoBox:Show()
end

----------------------------------------------------------------------
-- Fatigue on a swim we know (the coast to Booty Bay): a box under the
-- fatigue bar that says it is fine as long as you follow the arrow - or
-- warns when you drift out to sea, off the route
----------------------------------------------------------------------
local fat, fatTicker
local OFF_ROUTE = 60 -- yards from the swim's points: drifting off it
-- how far you are from the swim routes (the ways marked as swims)
local function SwimDist()
    local me = ns.Geo.PlayerPos()
    if not me then return end
    local best
    for key in pairs(ns.VIA_SWIM or {}) do
        local list = ns.VIAS[key] or {}
        for i = 2, #list do
            local a, b = ns.Geo.Pos(list[i - 1]), ns.Geo.Pos(list[i])
            if a and b and a.cont == me.cont then
                local dx, dy = b.wx - a.wx, b.wy - a.wy
                local len2 = dx * dx + dy * dy
                local t = len2 > 0 and math.max(0, math.min(1, ((me.wx - a.wx) * dx + (me.wy - a.wy) * dy) / len2)) or 0
                local px, py = a.wx + t * dx, a.wy + t * dy
                local d = math.sqrt((me.wx - px) ^ 2 + (me.wy - py) ^ 2)
                if not best or d < best then best = d end
            end
        end
    end
    return best
end

-- on (or near) a swim we know: its leg is next, or you swim close to it
local function OnSwim()
    local legs = ns.Guide and ns.Guide.Legs and ns.Guide.Legs()
    if legs and legs[1] and legs[1].kind == "swim" then return true end
    local d = SwimDist()
    return d and d < 400
end

local function OffRoute()
    local d = SwimDist()
    return d and d > OFF_ROUTE
end

local function ShowFatigue()
    if not fat then
        fat = CreateFrame("Frame", "DungeonReadyFatigueBox", UIParent)
        fat:SetSize(300, 62)
        fat:SetFrameStrata("HIGH")
        UI.Backdrop(fat)
        local anchor = _G.MirrorTimer1 or UIParent
        if anchor == UIParent then fat:SetPoint("TOP", UIParent, "TOP", 0, -120)
        else fat:SetPoint("TOP", anchor, "BOTTOM", 0, -6) end
        fat.title = UI.Text(fat, 13, C.goldL)
        fat.title:SetPoint("TOP", 0, -9)
        fat.text = UI.Text(fat, 11, C.text)
        fat.text:SetPoint("TOP", fat.title, "BOTTOM", 0, -4)
        fat.text:SetWidth(280)
        fat.text:SetJustifyH("CENTER")
    end
    if OffRoute() then
        fat.title:SetText("|cffff7a6aYou are off the swim route|r")
        fat.text:SetText("Turn toward the arrow (the shore) now.")
    else
        fat.title:SetText("|cff7fd17fFatigue is normal on this swim|r")
        fat.text:SetText("Keep swimming toward the arrow - it passes. You get it twice on the way, both safe.")
    end
    fat:Show()
end

local function HideFatigue()
    if fat then fat:Hide() end
    if fatTicker then fatTicker:Cancel(); fatTicker = nil end
end

function IP:Init()
    ns:On("MIRROR_TIMER_START", function(timer)
        if timer ~= "EXHAUSTION" or not OnSwim() then return end
        ShowFatigue()
        if not fatTicker and C_Timer and C_Timer.NewTicker then
            fatTicker = C_Timer.NewTicker(1, function() ns.Safe("fatigue box", ShowFatigue) end)
        end
    end)
    ns:On("MIRROR_TIMER_STOP", function(timer) if timer == "EXHAUSTION" then HideFatigue() end end)
    -- (after a /reload in the middle of it: the bar is already up)
    C_Timer.After(4, function()
        for i = 1, 3 do
            local ok, timer, _, _, _, paused = pcall(GetMirrorTimerInfo, i)
            if ok and timer == "EXHAUSTION" and OnSwim() then
                ns.Safe("fatigue box", ShowFatigue)
                if not fatTicker and C_Timer.NewTicker then
                    fatTicker = C_Timer.NewTicker(1, function()
                        local ok2, t2 = pcall(GetMirrorTimerInfo, i)
                        if not ok2 or t2 ~= "EXHAUSTION" then HideFatigue() else ns.Safe("fatigue box", ShowFatigue) end
                    end)
                end
            end
        end
    end)
    ns:On("UNIT_AURA", function(unit) if unit == "player" then IP.CheckAura() end end)
    ns:On("PLAYER_REGEN_ENABLED", function() IP.CheckAura() end)
    ns:On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) if unit == "player" then C_Timer.After(0.3, IP.CheckAura) end end)
    local function Soon() C_Timer.After(0.5, IP.Check) end
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_ENTERING_WORLD" }) do
        ns:On(e, Soon)
    end
    ns:On("PLAYER_REGEN_ENABLED", function() if IP.pending then Soon() end end)
    ns:On("QUEST_TURNED_IN", function(q, xp)
        -- (what it gave: the start gates count on it)
        if q and xp and xp > 0 and ns.db then ns.db.questXP = ns.db.questXP or {}; ns.db.questXP[q] = xp end
    end)
    ns:On("QUEST_TURNED_IN", function(q) C_Timer.After(1, function() ns.Safe("next level", function() IP.NextLevel(q) end) end) end)
    C_Timer.After(3, IP.Check)
    -- an open hand-in of the side trip: how to get it done
    if C_Timer.NewTicker then
        C_Timer.NewTicker(2, function()
            ns.Safe("side choice", IP.CheckChoice)
            ns.Safe("side tick", SideTick)
            ns.Safe("alt way", IP.CheckAlt)
            local st = ns.cdb.sideTrip
            if st and st.mode == "hearth" and not st.hearthDone then ns.Safe("side hearth", IP.CheckHearth) end
        end)
    end
    -- quests another addon took for you
    ns:On("QUEST_DETAIL", function() detailAt = GetTime() end)
    ns:On("QUEST_ACCEPTED", function(a, b)
        local q = (type(b) == "number" and b > 0) and b or a
        if type(q) ~= "number" then return end
        local dt = GetTime() - detailAt
        -- (the last few, for /dr autoq)
        IP.autoLog = IP.autoLog or {}
        table.insert(IP.autoLog, { q = q, dt = dt, follow = Following() })
        if #IP.autoLog > 6 then table.remove(IP.autoLog, 1) end
        if dt < AUTO_FAST and Following() then
            autoTaken[q] = { at = ns.Geo.PlayerPos() }
        end
    end)
    if C_Timer.NewTicker then
        C_Timer.NewTicker(1, function() if next(autoTaken) then ns.Safe("auto quest box", IP.CheckAuto) end end)
    end
    -- quests of a dungeon you have not chosen, right where you are
    if C_Timer.NewTicker then
        C_Timer.NewTicker(3, function() ns.Safe("side popup", IP.CheckSide) end)
        C_Timer.NewTicker(2, function() ns.Safe("wings", IP.WingTick) end)
        C_Timer.NewTicker(3, function() ns.Safe("rep window", IP.RepUpdate) end)
        C_Timer.NewTicker(3, function() ns.Safe("run ready", IP.RunTick) end)
        C_Timer.NewTicker(5, function() ns.Safe("same trip", IP.PairTick) end)
        C_Timer.NewTicker(3, function() ns.Safe("leave check", IP.LeaveTick) end)
        C_Timer.NewTicker(5, function() ns.Safe("inn check", IP.InnTick) end)
        C_Timer.NewTicker(2, function() ns.Safe("run way", IP.RunWayTick) end)
        C_Timer.NewTicker(1, function() ns.Safe("boss alert", IP.AlertWatch); ns.Safe("boss alert", IP.AlertTick) end)
        C_Timer.NewTicker(2, function() ns.Safe("overview", IP.OverviewUpdate) end)
    end
    ns:On("UPDATE_FACTION", function() ns.Safe("rep pace", IP.RepWatch); ns.Safe("rep window", IP.RepUpdate) end)
    -- things to buy for a quest, and where the auction houses really are
    if C_Timer.NewTicker then C_Timer.NewTicker(3, function() ns.Safe("buy ask", IP.BuyTick); ns.Safe("split ask", IP.SplitTick) end) end
    ns:On("AUCTION_HOUSE_SHOW", function() ns.Safe("learn ah", function() IP.LearnBuyPlace("ah") end) end)
    ns:On("MAIL_SHOW", function() ns.Safe("learn mail", function() IP.LearnBuyPlace("mail") end) end)
    C_Timer.After(2, function() ns.Safe("buy places", IP.ApplyBuyPlaces) end)
    ns:On("BAG_UPDATE_DELAYED", function() ns.Safe("rep pace", IP.RepWatch) end)
    ns:On("QUEST_TURNED_IN", function() IP.repTurnedAt = GetTime() end)
    C_Timer.After(5, function() ns.Safe("rep pace", IP.RepWatch) end)
    ns:On("BAG_UPDATE_DELAYED", function() ns.Safe("boss alert", IP.AlertBags) end)
    ns:On("GOSSIP_SHOW", function() ns.Safe("learn inn", ns.Travel.LearnInn) end)
    -- (the combat log is closed to addons on this client: a boss fight that
    -- ends won, or a dead boss in your target or the boss frames)
    ns:On("ENCOUNTER_END", function(_, name, _, _, success)
        if success == 1 and name then ns.Safe("boss alert", IP.AlertDiedName, name) end
    end)
    for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
        ns:On(ev, function() C_Timer.After(0.5, function() ns.Safe("wings", IP.WingTick) end) end)
    end
end


----------------------------------------------------------------------
-- Dungeons with more than one way in (Maraudon, ns.WINGS):
--   * all pre-quests done, close to it: what is the run for (the goal)
--   * gone in before the things in the caves: what you missed
--   * where the sides meet: the other side now, or next run
--   * the side you are on is followed by the subzone (a button in the
--     guide says otherwise)
----------------------------------------------------------------------
local ASK_W = 360
local ask, askRows = nil, {}
local function BuildAsk()
    ask = CreateFrame("Frame", "DungeonReadyWingPopup", UIParent)
    ask:SetSize(ASK_W, 200)
    ask:SetFrameStrata("DIALOG")
    UI.Backdrop(ask)
    ask:SetMovable(true)
    ask:SetClampedToScreen(true)
    local p = ns.db.choicePopupPos
    if p then ask:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else ask:SetPoint("TOP", UIParent, "TOP", 0, -200) end
    ask:EnableMouse(true)
    ask:RegisterForDrag("LeftButton")
    ask:SetScript("OnDragStart", function() ask:StartMoving() end)
    ask:SetScript("OnDragStop", function()
        ask:StopMovingOrSizing()
        local a, _, b, x, y = ask:GetPoint()
        ns.db.choicePopupPos = { a, b, x, y }
    end)
    ask.head = UI.Text(ask, 12, C.goldL)
    ask.head:SetPoint("TOPLEFT", 14, -12)
    ask.head:SetPoint("RIGHT", -28, 0)
    ask.text = UI.Text(ask, 11, C.text)
    ask.text:SetPoint("TOPLEFT", 14, -32)
    ask.text:SetWidth(ASK_W - 28)
    ask.foot = UI.Text(ask, 10, C.dim or C.text)
    local close = CreateFrame("Button", nil, ask, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() ask:Hide() end)
    tinsert(UISpecialFrames, "DungeonReadyWingPopup")
    ask.picked, ask.opts = false, false
    -- (closed: the first choice)
    ask:SetScript("OnHide", function()
        local o = ask.opts
        ask.opts = false
        -- (or the one marked close = true)
        local pick = o and o[1]
        for _, x in ipairs(o or {}) do if x.close then pick = x end end
        if o and not ask.picked and pick and pick.fn then ns.Safe("wing popup", pick.fn) end
        ask.picked = false
    end)
    ask:Hide()
end
local function AskRow(i)
    local r = askRows[i]
    if r then return r end
    r = UI.Button(ask, "", ASK_W - 28, 22, function(self)
        local o = ask.opts and ask.opts[self.i]
        ask.picked = true
        ask:Hide()
        if o and o.fn then ns.Safe("wing popup", o.fn) end
    end)
    r.i = i
    r.sub = UI.Text(ask, 10, C.text)
    r.sub:SetWidth(ASK_W - 36)
    askRows[i] = r
    return r
end
-- head, text, options { { title, sub, fn } }, foot
-- you handed in a quest and the next one in the chain needs a higher level
-- (Scholomance at 55 after the towers - Ashlam gives you something else):
-- say so, and where to come back to
function IP.NextLevel(q)
    if not q then return end
    local Q, me = ns.Quests, UnitLevel("player") or 0
    for _, d in ipairs(ns.Planner.Selected()) do
        for _, st in ipairs(d.steps or {}) do
            if st.type == "accept" and ns.StepVisible(st) and not Q.IsCompleted(st.quest) then
                local need = Q.RequiredLevel(st.quest)
                local pre = Q.Prereqs(st.quest) or {}
                local after = false
                for _, p in ipairs(pre) do if p == q then after = true end end
                if after and need and need > me then
                    local name = (d.titles and d.titles[st.quest]) or (ns.QUEST_NAMES and ns.QUEST_NAMES[st.quest]) or "The next quest"
                    local who = st.where or "the quest giver"
                    local msg = ("%s opens at level %d - come back to %s then."):format(name, need, who)
                    ns.Print(msg)
                    IP.Ask("Come back at level " .. need, msg .. "\n\n|cff9d9d9dThe guide keeps it under \"Locked for now\" until then.|r", {
                        { title = "OK", close = true, fn = function() end },
                    })
                    return msg
                end
            end
        end
    end
end

function IP.Ask(head, text, opts, foot)
    if not ask then BuildAsk() end
    if ask:IsShown() then return false end
    ask.head:SetText(head)
    ask.text:SetText(text or "")
    ask.opts = opts
    for _, r in ipairs(askRows) do r:Hide(); r.sub:Hide() end
    local y = -32 - ask.text:GetStringHeight() - 12
    for i, o in ipairs(opts) do
        local r = AskRow(i)
        r.text:SetText(o.title)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 14, y)
        r:Show()
        y = y - 24
        if o.sub then
            r.sub:SetText(o.sub)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", 18, y)
            r.sub:Show()
            y = y - r.sub:GetStringHeight() - 8
        else
            y = y - 4
        end
    end
    ask.foot:SetText(foot or "")
    ask.foot:ClearAllPoints()
    ask.foot:SetPoint("TOPLEFT", 14, y - 2)
    ask:SetHeight(-y + (foot and 30 or 14))
    ask:Show()
    return true
end

local PL = function() return ns.Planner end
local function RW(d)
    ns.cdb.runWing = ns.cdb.runWing or {}
    ns.cdb.runWing[d.key] = ns.cdb.runWing[d.key] or {}
    return ns.cdb.runWing[d.key]
end
local function Replan() ns.Planner:Replan(); ns.RequestUpdate(0) end
-- open steps of the dungeon, by a test (left out by the goal: not)
local function OpenSteps(d, test)
    local out = {}
    for _, s in ipairs(d.steps) do
        if test(s) and ns.StepVisible(s) and not PL().GoalSkip(s) and not ns.Quests.StepDone(s)
            and (s.type == "accept" or ns.Quests.State(s.quest, d) ~= 0) then
            out[#out + 1] = s
        end
    end
    return out
end
local function Line(s, w)
    local t = s.where or (s.type == "accept" and ("take " .. (ns.QuestTitle(s.quest, s.dungeon) or "?"))) or (s.text or "?")
    t = t:match("^([^:-]+)") or t
    local at = s.cave and w.caves[s.cave]
    return "- " .. t:gsub("%s+$", "") .. (at and ("  |cff9d9d9d(" .. at .. ")|r") or "")
end

function IP.ChooseGoal(d, g)
    ns.cdb.runGoal = ns.cdb.runGoal or {}
    ns.cdb.runGoal[d.key] = g
    d._skipSet = nil
    Replan()
end

local function AskGoal(d, w)
    local opts = {}
    local order = { w.goalDefault }
    for k in pairs(w.goals) do if k ~= w.goalDefault then order[#order + 1] = k end end
    for i, k in ipairs(order) do
        local g = w.goals[k]
        opts[#opts + 1] = { title = g.name .. (i == 1 and " (recommended)" or ""), sub = g.text,
            fn = function() IP.ChooseGoal(d, k) end }
    end
    IP.Ask(d.name .. ": what is this run for?", w.goalAsk, opts, "Change it later: /dr goal")
end

local function Entered(d, w, wing)
    local g = PL().Goal(d)
    local missed = OpenSteps(d, function(s) return s.cave ~= nil end)
    local lines = {}
    if wing ~= w.goals[g].first then
        lines[#lines + 1] = ("You came in by %s - the order inside is turned round for it."):format(w.sides[wing])
    end
    if #missed > 0 then
        lines[#lines + 1] = "Not done in the caves yet - better done before you go in:"
        for i, s in ipairs(missed) do if i <= 6 then lines[#lines + 1] = Line(s, w) end end
        lines[#lines + 1] = "|cff9d9d9dWhat needs them waits: out again and do them, or do them on the next visit.|r"
    end
    if #lines == 0 then return end
    IP.Ask(("Inside %s: %s"):format(d.name, w.sides[wing]), table.concat(lines, "\n"), { { title = "OK" } })
end

local function AskBack(d, w, rw)
    local other = rw.entered == "orange" and "purple" or "orange"
    local left = OpenSteps(d, function(s) return s.wing == other end)
    if #left == 0 then rw.back = "now" return end
    local lines = { ("Still to do on %s:"):format(w.sides[other]) }
    for i, s in ipairs(left) do if i <= 5 then lines[#lines + 1] = Line(s, w) end end
    lines[#lines + 1] = "Going back through it works, but takes time."
    IP.Ask(("%s is left"):format(w.sides[other]:gsub("^the ", ""):gsub("^%l", string.upper)), table.concat(lines, "\n"), {
        { title = "Next run", sub = "Go on to the falls and Princess now.", fn = function() rw.back = "later"; Replan() end },
        { title = "Go back now", sub = ("Back into %s first."):format(w.sides[other]), fn = function() rw.back = "now"; Replan() end },
    })
end

function IP.WingTick()
    if not ns.WINGS or InCombatLockdown() then return end
    local inside = PL().CurrentInstance()
    for key, w in pairs(ns.WINGS) do
        local d = ns.dungeons[key]
        if d and ns.cdb.selected[key] then
            if inside == d then
                local rw = RW(d)
                local wing = PL().CurrentWing(d)
                local changed = false
                -- (a part of it we do not know as a side: say so once, so the
                -- names can be added)
                local sub = GetSubZoneText and GetSubZoneText() or ""
                IP.unknownSub = IP.unknownSub or {}
                if not wing and sub ~= "" and not IP.unknownSub[sub] and ns.IsDev() then
                    IP.unknownSub[sub] = true
                    ns.Print("in %s at \"%s\" - not known as a side yet. Which side is it?", d.name, sub)
                end
                if wing and wing ~= "falls" and not rw.entered then
                    rw.entered = wing; changed = true
                    C_Timer.After(1, function() ns.Safe("wing entered", Entered, d, w, wing) end)
                end
                if wing ~= rw.now then rw.now = wing; changed = true end
                if wing == "falls" and rw.entered and not rw.back and not (ask and ask:IsShown()) then AskBack(d, w, rw) end
                if changed then Replan() end
            else
                -- (out again: the next time in starts afresh)
                if ns.cdb.runWing and ns.cdb.runWing[key] and ns.cdb.runWing[key].entered then
                    ns.cdb.runWing[key] = nil
                    Replan()
                end
                -- the goal: when all pre-quests are done and you are close
                if not (ns.cdb.runGoal and ns.cdb.runGoal[key]) and not (ask and ask:IsShown()) then
                    local e = PL().Current()
                    local me = ns.Geo.PlayerPos()
                    local ent = d.entrance and ns.Geo.Pos(d.entrance)
                    if e and e.dungeon == d and (e.cave or e.type == "enter") and me and ent and me.cont == ent.cont
                        and ns.Geo.Dist(me, ent) <= 1500 then
                        AskGoal(d, w)
                    end
                end
            end
        end
    end
end


----------------------------------------------------------------------
-- Reputation window: where you stand with a faction and how far it is to
-- the next standings (ns.REP_TRACK). Up by itself while you do the quests
-- for it; /dr rep shows or hides it any time.
----------------------------------------------------------------------
local REP_AT = { [1] = -42000, [2] = -6000, [3] = -3000, [4] = 0, [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
local REP_COLOR = { { 0.8, 0.13, 0.13 }, { 1, 0, 0 }, { 0.93, 0.4, 0.13 }, { 1, 1, 0 }, { 0, 0.7, 0.1 }, { 0, 0.7, 0.1 }, { 0, 0.7, 0.1 }, { 0, 0.7, 0.1 } }
local rep, repRows
local function RepTrack()
    -- (the one for the step you are on, or the one you asked for)
    local e = ns.Planner.Current()
    local key = e and e.dungeon and ns.REP_TRACK and ns.REP_TRACK[e.dungeon.key] and e.dungeon.key
    if key then return ns.REP_TRACK[key], true end
    for k, t in pairs(ns.REP_TRACK or {}) do
        if ns.cdb.selected[k] or ns.cdb.repShown then return t, false end
    end
end
-- Pace: the rep you earn farming (kills, and drops counted at what they
-- hand in for), timed with pauses taken out - a gap over REP_IDLE is not
-- farming (flights, town, AFK). Over the last REP_WINDOW seconds of farming.
local REP_IDLE, REP_WINDOW, REP_MIN_KILLS = 120, 600, 3
IP.repLog = {}
local repLast, bagLast = {}, {}
local function RepEarn(fac, n, kill, items)
    local log = IP.repLog[fac] or {}
    IP.repLog[fac] = log
    log[#log + 1] = { t = GetTime(), rep = n, kill = kill, items = items }
    if #log > 500 then table.remove(log, 1) end
end
function IP.RepWatch()
    for _, t in pairs(ns.REP_TRACK or {}) do
        local _, _, _, value = ns.Quests.RepInfo(t.faction)
        if value then
            local was = repLast[t.faction]
            repLast[t.faction] = value
            -- (small steps that are not a quest hand-in: a kill)
            if was and value > was and value - was <= 30 and GetTime() - (IP.repTurnedAt or -100) > 3 then
                RepEarn(t.faction, value - was, true)
            end
        end
        for _, ti in ipairs(t.turnIn or {}) do
            local n = GetItemCount and (ns.Try(GetItemCount, ti.item, true) or 0) or 0
            local was = bagLast[ti.item]
            bagLast[ti.item] = n
            if was and n > was then RepEarn(t.faction, (n - was) * ti.rep / ti.per, false, n - was) end
        end
    end
end
-- rep per second, seconds per kill, rep per kill (drops in), kills counted
function IP.RepPace(fac)
    local log = IP.repLog[fac]
    local stored = ns.db.repPace and ns.db.repPace[fac]
    if log and #log > 0 then
        local sum, active, kills = 0, 0, 0
        local paused = GetTime() - log[#log].t > REP_IDLE
        for j = #log, 2, -1 do
            local e, prev = log[j], log[j - 1]
            -- (after a pause - a flight, town: not farming time, and the
            -- first kill after it is left out with it)
            if e.t - prev.t <= REP_IDLE then
                sum = sum + e.rep
                if e.kill then kills = kills + 1 end
                active = active + (e.t - prev.t)
            end
            if active >= REP_WINDOW then break end
        end
        if kills >= REP_MIN_KILLS and active > 0 then
            local p = { rate = sum / active, perKill = active / kills, repKill = sum / kills, kills = kills, paused = paused }
            ns.db.repPace = ns.db.repPace or {}
            ns.db.repPace[fac] = { rate = p.rate, perKill = p.perKill, repKill = p.repKill }
            return p
        end
    end
    if stored then return { rate = stored.rate, perKill = stored.perKill, repKill = stored.repKill, old = true } end
end
-- this session: rep earned, kills, items looted
function IP.RepSession(fac)
    local rep0, kills, items = 0, 0, 0
    for _, e in ipairs(IP.repLog[fac] or {}) do
        rep0 = rep0 + e.rep
        if e.kill then kills = kills + 1 end
        items = items + (e.items or 0)
    end
    return rep0, kills, items
end
local function Clock(sec)
    if sec < 60 then return "<1 min" end
    local m = math.floor(sec / 60 + 0.5)
    if m < 60 then return ("~%d min"):format(m) end
    return ("~%d h %d min"):format(math.floor(m / 60), m % 60)
end
IP.RepClock = Clock

local function BuildRep()
    rep = UI.Window("DungeonReadyRep", 320, 150, "Reputation", true)
    rep.close:SetScript("OnClick", function() ns.cdb.repShown = false; rep:Hide() end)
    rep.stand = UI.Text(rep, 12, C.text)
    rep.stand:SetPoint("TOPLEFT", 16, -42)
    rep.num = UI.Text(rep, 11, C.dim or C.text)
    rep.num:SetPoint("TOPRIGHT", -16, -42)
    rep.bar = UI.Bar(rep, 8)
    rep.bar:SetPoint("TOPLEFT", 16, -60)
    rep.bar:SetPoint("TOPRIGHT", -16, -60)
    -- (where you get to with what you can hand in: a light bar over it)
    rep.after = UI.Bar(rep, 8)
    rep.after:SetAllPoints(rep.bar)
    rep.after:SetFrameLevel(rep.bar:GetFrameLevel() + 1)
    rep.after:SetAlpha(0.35)
    for _, r in ipairs({ rep.after:GetRegions() }) do
        if r.GetDrawLayer and r:GetDrawLayer() == "BACKGROUND" then r:SetColorTexture(0, 0, 0, 0) end
    end
    rep.lines = {}
    -- (Shift-click the top: your standing into the chat)
    rep.shareHit = CreateFrame("Button", nil, rep)
    rep.shareHit:SetPoint("TOPLEFT", 12, -38); rep.shareHit:SetPoint("TOPRIGHT", -12, -38); rep.shareHit:SetHeight(32)
    rep.shareHit:SetScript("OnClick", function() if IsShiftKeyDown() then IP.RepShare() end end)
    rep.shareHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Shift-click: your standing into the chat", 1, 1, 1); GameTooltip:Show()
    end)
    rep.shareHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rep.sum = UI.Text(rep, 10, C.text)
    rep.sum:SetPoint("TOPLEFT", 16, -73)
    rep.sum:SetWidth(288)
    rep.safeTag = UI.Text(rep, 10, C.text)
    repRows = {}
    for i = 1, 3 do
        local r = {}
        r.name = UI.Text(rep, 11, C.goldL)
        r.left = UI.Text(rep, 11, C.text)
        r.kills = UI.Text(rep, 10, C.dim or C.text)
        r.note = UI.Text(rep, 10, C.dim or C.text)
        repRows[i] = r
    end
    rep.safe = UI.Text(rep, 11, C.text)
    rep.foot = UI.Text(rep, 10, C.text)
    rep.foot:SetWidth(288)
    rep.foot:SetJustifyH("LEFT")
    rep:Hide()
end
-- one line in the lower part: text on the left, a number on the right,
-- and a Go button that points the arrow there
local function RepLine(i)
    local l = rep.lines[i]
    if l then return l end
    l = {}
    l.text = UI.Text(rep, 10, C.text)
    l.text:SetWidth(210)
    l.right = UI.Text(rep, 10, C.text)
    l.right:SetJustifyH("RIGHT")
    l.go = UI.Button(rep, "Go", 28, 15, function(self)
        local g = self.place
        if g then ns.Waypoint.Set(g[2], g[3], g[4], g[1], true, 10) end
    end)
    l.go.tip = "Point the arrow there"
    l.hit = CreateFrame("Button", nil, rep)
    l.hit:SetHeight(15)
    l.hit:SetScript("OnClick", function(self)
        if not self.key then return end
        ns.cdb.repOpen = ns.cdb.repOpen or {}
        ns.cdb.repOpen[self.key] = not ns.cdb.repOpen[self.key]
        IP.RepUpdate()
    end)
    l.hit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(ns.cdb.repOpen and ns.cdb.repOpen[self.key] and "Click to fold" or "Click to open", 1, 1, 1); GameTooltip:Show()
    end)
    l.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    l.hit:Hide()
    rep.lines[i] = l
    return l
end

----------------------------------------------------------------------
-- Things to buy for a quest (2 Thorium Bars for Fire Plume Forged): once
-- you have the quest before it, and do not have them, ask how you get them
-- - the auction house on the way, a bigger one first, an alt's mail, or
-- you have them. The choice puts that stop in the route.
----------------------------------------------------------------------
local function BuyReplan()
    for _, d in pairs(ns.dungeons) do d._analysed = nil end
    ns.Planner:Replan(); ns.RequestUpdate(0)
end
function IP.BuyChoose(q, opt)
    ns.cdb.buyChoice = ns.cdb.buyChoice or {}
    ns.cdb.buyChoice[q] = opt
    BuyReplan()
end
function IP.BuyTick()
    if InCombatLockdown() or not IP.Ask then return end
    ns.cdb.buyChoice = ns.cdb.buyChoice or {}
    local Q = ns.Quests
    for q, b in pairs(ns.BUY_NEEDS or {}) do
        if (not b.faction or b.faction == ns.PlayerFaction()) and ns.cdb.buyChoice[q] == nil
            and Q.State(b.after) >= 1 and not Q.IsCompleted(q) and Q.State(q) < 2 then
            local n = GetItemCount and (ns.Try(GetItemCount, b.item, true) or 0) or 0
            if n >= b.count then return end
            -- (the detour: from here to that auction house, then to the
            -- next step - against going straight on)
            local me = ns.Geo.PlayerPos()
            local nextStep = ns.Planner.Current and ns.Planner.Current()
            local tgt = nextStep and nextStep.map and ns.Geo.Pos({ map = nextStep.map, x = nextStep.x, y = nextStep.y })
            local opts = {}
            for _, o in ipairs(b.options) do
                local sub = o[4]
                if o[2] and me and tgt and ns.Travel.Estimate and o[1] ~= "gadgetzan" and o[1] ~= "mail" then
                    local ah = ns.Geo.Pos(o[2])
                    local via = ah and (ns.Travel.Estimate(me, ah) or 0) + (ns.Travel.Estimate(ah, tgt) or 0)
                    local straight = ns.Travel.Estimate(me, tgt)
                    if via and straight and via > 0 then
                        sub = sub .. (" (+~%d min)"):format(math.max(0, math.floor((via - straight) / 60 + 0.5)))
                    end
                end
                local opt = o[1]
                opts[#opts + 1] = { title = o[3], sub = sub, fn = function() IP.BuyChoose(q, opt) end }
            end
            local shown = IP.Ask(("%s needs %d %ss"):format(b.forName, b.count, b.name),
                ("You have %d. How do you get them?"):format(n), opts, "Change it any time: /dr buy")
            if shown then return end
        end
    end
end
-- the real place of an auction house / mailbox: where you stand when you
-- open it, near one of the rough places in the data
function IP.LearnBuyPlace(kind)
    local me = ns.Geo.PlayerPos()
    local map, x, y = ns.Geo.Player()
    if not (me and map and x) then return end
    for _, d in pairs(ns.dungeons) do
        for _, st in ipairs(d.steps or {}) do
            if st.buyOpt and ((kind == "mail") == (st.buyOpt == "mail")) and st.map then
                local p = ns.Geo.Pos({ map = st.map, x = st.x, y = st.y })
                if p and me.cont == p.cont and ns.Geo.Dist(me, p) < 400 then
                    ns.db.buyPlaces = ns.db.buyPlaces or {}
                    ns.db.buyPlaces[st.buyOpt] = { map = map, x = math.floor(x * 10 + 0.5) / 10, y = math.floor(y * 10 + 0.5) / 10 }
                    IP.ApplyBuyPlaces()
                    return
                end
            end
        end
    end
end
function IP.ApplyBuyPlaces()
    local bp = ns.db and ns.db.buyPlaces
    if not bp then return end
    for _, d in pairs(ns.dungeons) do
        for _, st in ipairs(d.steps or {}) do
            local p = st.buyOpt and bp[st.buyOpt]
            if p and (st.map ~= p.map or st.x ~= p.x or st.y ~= p.y) then
                st.map, st.x, st.y, st.rough = p.map, p.x, p.y, nil
                d._analysed = nil
            end
        end
    end
end

-- a run that goes now and leaves some quests for a second run: ask once
-- (per dungeon and level) - go now, or wait for one run for all
function IP.SplitTick()
    if InCombatLockdown() or not IP.Ask or not ns.cdb.guideShown then return end
    ns.cdb.splitAsked = ns.cdb.splitAsked or {}
    for _, d in ipairs(ns.Planner.Selected()) do
        local key = d._laterLevel and (d.key .. ":" .. d._laterLevel)
        if key and not ns.cdb.splitAsked[key] then
            local lvl = d._laterLevel
            local shown = IP.Ask(("%s: %d quests ready now, %d open at level %d"):format(d.name, d._readyCount or 0, d._laterCount, lvl),
                "Going in now leaves those for a second run later.", {
                { title = "Go now", sub = ("the rest in a second run at %d"):format(lvl), close = true, fn = function() end },
                { title = ("Wait for level %d"):format(lvl), sub = "one run for all", fn = function()
                    ns.cdb.runWait = ns.cdb.runWait or {}
                    ns.cdb.runWait[d.key] = lvl
                    ns.Planner:Replan(); ns.RequestUpdate(0)
                end },
            })
            if shown then ns.cdb.splitAsked[key] = true return end
        end
    end
end

-- your standing as a line of chat: Shift-click the rep button (or the top
-- of the rep window, or its Overview line) - into the chat you have open
function IP.RepShareText(t)
    t = t or select(1, RepTrack())
    if not t then
        for _, x in pairs(ns.REP_TRACK or {}) do t = x break end
    end
    if not t then return end
    local Q = ns.Quests
    local standing, barMin, barMax, value = Q.RepInfo(t.faction)
    if not standing then return end
    local txt = ("%s: %s %d/%d"):format(t.name, Q.STANDING[standing] or "?", value - barMin, barMax - barMin)
    local nextAt = REP_AT[standing + 1]
    if nextAt then
        local left = nextAt - value
        local pace = IP.RepPace(t.faction)
        local extra = {}
        if pace and pace.rate > 0 then extra[#extra + 1] = IP.RepClock(left / pace.rate) end
        local perKill = (pace and pace.repKill and pace.repKill > 0) and pace.repKill or t.perKill
        if perKill then extra[#extra + 1] = ("~%d kills"):format(math.ceil(left / perKill)) end
        txt = txt .. (" - %d to %s"):format(left, Q.STANDING[standing + 1] or "?")
        if #extra > 0 then txt = txt .. " (" .. table.concat(extra, ", ") .. ")" end
    end
    return txt
end
function IP.RepShare(t)
    local txt = IP.RepShareText(t)
    if not txt then return end
    local eb = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if eb then eb:Insert(txt)
    elseif ChatFrame_OpenChat then ChatFrame_OpenChat(txt) end
end

-- what you carry takes you to the next standing: hand it in now (once per
-- standing)
function IP.RepLevelAsk(t, endAt, total)
    ns.cdb.repLevelAsked = ns.cdb.repLevelAsked or {}
    local key = t.faction .. ":" .. endAt
    if ns.cdb.repLevelAsked[key] or not IP.Ask then return end
    local me = ns.Geo.PlayerPos()
    local best, bd
    local function Try(pl)
        local p = pl and ns.Geo.Pos({ map = pl[2], x = pl[3], y = pl[4] })
        local dd = me and p and me.cont == p.cont and ns.Geo.Dist(me, p)
        if pl and (not best or (dd and (not bd or dd < bd))) then best, bd = pl, dd end
    end
    for _, ti in ipairs(t.turnIn or {}) do
        local n = GetItemCount and (ns.Try(GetItemCount, ti.item, true) or 0) or 0
        if n >= ti.per then for _, pl in ipairs(ti.places or {}) do Try(pl) end end
    end
    local name = ns.Quests.STANDING[endAt] or "the next standing"
    local opts = {}
    if best then opts[#opts + 1] = { title = "Show me the nearest hand-in", sub = best[1], fn = function() ns.Waypoint.Set(best[2], best[3], best[4], best[1], true, 10) end } end
    opts[#opts + 1] = { title = "Later", close = true, fn = function() end }
    local shown = IP.Ask(t.name .. ": hand in now - you reach " .. name,
        ("What you carry and have ready gives |cff33dd33+%d|r - enough for %s with %s.%s"):format(total, name, t.name,
            (t.notes and t.notes[endAt]) and ("\n\n|cff9d9d9d" .. name .. ": " .. t.notes[endAt] .. "|r") or ""), opts)
    if shown then ns.cdb.repLevelAsked[key] = true end
end
-- a ritual totem in your bags and Kernda talks to you now
function IP.RepTotemAsk(t)
    ns.cdb.repTotemAsked = ns.cdb.repTotemAsked or {}
    if ns.cdb.repTotemAsked[t.faction] or not IP.Ask then return end
    local pl = t.totemPlace
    local shown = IP.Ask(t.name .. ": your ritual totem",
        "Kernda takes ritual totems now - |cff33dd33+150|r each, once. She is in the middle of the tunnel.", {
        { title = "Show me Kernda", sub = pl[1], fn = function() ns.Waypoint.Set(pl[2], pl[3], pl[4], "Kernda", true, 10) end },
        { title = "Later", close = true, fn = function() end },
    })
    if shown then ns.cdb.repTotemAsked[t.faction] = true end
end

-- reached what you came for (Unfriendly with Timbermaw): go on, or more?
local function RepReached(t)
    local key = t.dungeonKey
    local d = key and ns.dungeons[key]
    ns.cdb.repAsked = ns.cdb.repAsked or {}
    if not d or ns.cdb.repAsked[key] or not ns.cdb.selected[key] then return end
    if not IP.Ask then return end
    local laterNames = {}
    for _, q in ipairs(d.later or {}) do laterNames[#laterNames + 1] = ns.QuestTitle(q, d) end
    local shown = IP.Ask(t.name .. ": " .. (ns.Quests.STANDING[t.safeAt] or "") .. " - safe through",
        "The furbolgs in the tunnel leave you be now. Go on, or grow more reputation first?", {
        { title = "On to Moonglade (recommended)",
          sub = "Hand in what is ready, learn the flight paths on the way, through the tunnel. Left for later: " .. table.concat(laterNames, ", ") .. ".",
          fn = function()
              ns.cdb.later = ns.cdb.later or {}
              for _, q in ipairs(d.later or {}) do if not ns.Quests.IsCompleted(q) and ns.Quests.State(q) == 0 then ns.cdb.later[q] = true end end
              ns.Planner:Replan(); ns.RequestUpdate(0)
          end },
        { title = "Grow reputation first",
          sub = "Deadwood of the North in Felpaw Village (level 55), feathers, Speak to Salfa and Winterfall Activity in Winterspring - towards Neutral.",
          fn = function() end },
    }, "Take them back any time: /dr later")
    if shown then ns.cdb.repAsked[key] = true end
end

function IP.RepUpdate()
    local t, auto = RepTrack()
    -- (closed during the quests: away until you come back to them)
    if not auto and ns.cdb.repShown == false then ns.cdb.repShown = nil end
    local want = t and ((auto and ns.cdb.repShown ~= false) or ns.cdb.repShown)
    if not want then if rep then rep:Hide() end return end
    local standing, barMin, barMax, value = ns.Quests.RepInfo(t.faction)
    if not standing then
        if ns.cdb.repShown and not IP.repWarned then
            IP.repWarned = true
            ns.Print("%s is not in your reputation list yet - kill one of their enemies or take one of their quests first.", t.name)
        end
        return
    end
    if not rep then BuildRep() end
    local Q = ns.Quests
    if t.safeAt and standing >= t.safeAt then RepReached(t) end
    rep.title:SetText(t.name)
    local col = REP_COLOR[standing] or { 1, 1, 1 }
    rep.stand:SetText(UI.Hex(col) .. (Q.STANDING[standing] or "?") .. "|r")
    rep.num:SetText(("%d / %d"):format(value - barMin, barMax - barMin))
    rep.bar:SetValue((value - barMin) / math.max(1, barMax - barMin))
    -- ready to hand in: complete quests in the log, and items you carry
    local ready, readyParts = 0, {}
    for _, qv in ipairs(t.quests or {}) do
        if Q.State(qv[1]) == 2 then
            ready = ready + qv[2]
            readyParts[#readyParts + 1] = ("%s +%d"):format(ns.QuestTitle(qv[1], t.dungeonKey and ns.dungeons[t.dungeonKey]) or "?", qv[2])
        end
    end
    for _, ti in ipairs(t.turnIn or {}) do
        local n = GetItemCount and (ns.Try(GetItemCount, ti.item, true) or 0) or 0
        local times = math.floor(n / ti.per)
        if times > 0 then
            ready = ready + times * ti.rep
            readyParts[#readyParts + 1] = ("%d %s +%d (%s)"):format(times * ti.per, ti.name, times * ti.rep, ti.at)
        end
    end
    -- ritual totems: count once you are (or get to) the standing Kernda
    -- talks at
    local totemRep, totemN = 0, 0
    for _, tt in ipairs(t.totems or {}) do
        local n = GetItemCount and (ns.Try(GetItemCount, tt.item, true) or 0) or 0
        if n > 0 and not Q.IsCompleted(tt.quest) then totemRep, totemN = totemRep + tt.rep, totemN + 1 end
    end
    local function StandingAt(v)
        local s0 = 1
        for k = 1, 8 do if REP_AT[k] and v >= REP_AT[k] then s0 = k end end
        return s0
    end
    local total = ready
    if totemRep > 0 and t.totemAt and StandingAt(value + ready) >= t.totemAt then total = total + totemRep end
    rep.after:SetValue((value + total - barMin) / math.max(1, barMax - barMin))
    rep.after:SetShown(total > 0)
    local y, i = -76, 0
    if total > 0 then
        local endAt = StandingAt(value + total)
        local txt
        if endAt > standing then
            txt = ("Hand in all: |cff33dd33+%d|r  ->  |cff33dd33%s|r %d / %d"):format(total, Q.STANDING[endAt] or "?",
                value + total - REP_AT[endAt], (REP_AT[endAt + 1] or REP_AT[endAt]) - REP_AT[endAt])
        else
            txt = ("Hand in all: |cff33dd33+%d|r  ->  %d / %d"):format(total, value + total - barMin, barMax - barMin)
        end
        rep.sum:SetText(txt); rep.sum:Show()
        y = y - 14
        -- enough to reach the next standing: say so, once for it
        if endAt > standing then IP.RepLevelAsk(t, endAt, total) end
    else rep.sum:SetText(""); rep.sum:Hide() end
    -- (safe through the tunnel: a small green mark, not a line of its own)
    rep.safeTag:ClearAllPoints(); rep.safeTag:SetPoint("TOPRIGHT", -16, -73)
    rep.safeTag:SetText((t.safeAt and standing >= t.safeAt) and ("|cff33dd33" .. (t.safeTag or "Safe in the tunnel") .. "|r") or "")
    if t.safeAt and standing >= t.safeAt and total == 0 then y = y - 14 end
    if totemN > 0 and t.totemAt and standing >= t.totemAt then IP.RepTotemAsk(t) end
    local pace = IP.RepPace(t.faction)
    -- (reached the standing that is what you came for)
    if false then
        y = y - 18
    else rep.safe:Hide() end
    for _, target in ipairs(t.show) do
        if target > standing and REP_AT[target] then
            i = i + 1
            local r = repRows[i]
            if not r then break end
            local left = REP_AT[target] - value
            r.name:SetText(Q.STANDING[target])
            r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 16, y)
            -- (what is left after what you can hand in now)
            local after = left - ready
            r.left:SetText(ready > 0 and (after <= 0 and "|cff33dd33ready|r" or tostring(after)) or tostring(left))
            r.left:ClearAllPoints(); r.left:SetPoint("TOPRIGHT", -80, y)
            local need = math.max(0, left - ready)
            -- (time at your pace; kills with the drops counted - else the
            -- plain rep per kill)
            local perKill = (pace and pace.repKill and pace.repKill > 0) and pace.repKill or t.perKill
            local txt = ""
            if need > 0 and perKill then
                txt = ("%d kills"):format(math.ceil(need / perKill))
                if pace and pace.rate > 0 then txt = IP.RepClock(need / pace.rate) .. "  |cff9d9d9d-|r  " .. txt end
            end
            r.kills:SetText(txt)
            r.left:ClearAllPoints(); r.left:SetPoint("TOPRIGHT", (pace and pace.rate > 0) and -150 or -80, y)
            r.kills:ClearAllPoints(); r.kills:SetPoint("TOPRIGHT", -16, y)
            r.note:SetText("")
            -- (what the standing gives: a tooltip on the row)
            r.hit = r.hit or CreateFrame("Frame", nil, rep)
            r.hit:ClearAllPoints(); r.hit:SetPoint("TOPLEFT", 16, y + 2); r.hit:SetPoint("TOPRIGHT", -16, y + 2); r.hit:SetHeight(15)
            r.hit:EnableMouse(true)
            r.hit.tipText = t.notes[target] and (Q.STANDING[target] .. ": " .. t.notes[target]) or nil
            r.hit:SetScript("OnEnter", function(self)
                if not self.tipText then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.tipText, 1, 1, 1, 1, true); GameTooltip:Show()
            end)
            r.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
            for _, f in pairs(r) do f:Show() end
            y = y - 16
        end
    end
    for j = i + 1, #repRows do for _, f in pairs(repRows[j]) do f:Hide() end end
    for j = i + 1, #repRows do for _, f in pairs(repRows[j]) do f:Hide() end end
    -- below: one heading per part, one line per thing (the same for any
    -- faction followed this way)
    local GOLD, DIM, GREEN = "|cffe8b04a", "|cff9d9d9d", "|cff33dd33"
    local me = ns.Geo.PlayerPos()
    local function Nearest(places)
        local best, bd
        for _, pl in ipairs(places or {}) do
            local p = ns.Geo.Pos({ map = pl[2], x = pl[3], y = pl[4] })
            local dd = me and p and me.cont == p.cont and ns.Geo.Dist(me, p)
            if not best or (dd and (not bd or dd < bd)) then best, bd = pl, dd end
        end
        return best
    end
    -- four parts, each folded to one line (what it holds, the rep in it, a
    -- Go to the nearest place) - click to open it (remembered)
    ns.cdb.repOpen = ns.cdb.repOpen or {}
    local open = ns.cdb.repOpen
    local rows = {}
    local cur
    local function Head(key, title, summary, right, place)
        cur = key
        rows[#rows + 1] = { head = key, text = ("%s%s %s|r  %s%s|r"):format(GOLD, open[key] and "-" or "+", title, DIM, summary or ""), right = right, place = place }
    end
    local function Row(txt, right, place, dim)
        if not open[cur] then return end
        rows[#rows + 1] = { text = (dim and DIM or "") .. txt .. (dim and "|r" or ""), right = right, place = place, sub = true }
    end
    local d0 = t.dungeonKey and ns.dungeons[t.dungeonKey]
    local function StepPlace(q, kind)
        for _, st in ipairs(d0 and d0.steps or {}) do
            if st.quest == q and st.type == kind and st.map then return { st.where or ns.QuestTitle(q, d0) or "?", st.map, st.x, st.y } end
        end
    end
    -- in your bags
    if t.turnIn and #t.turnIn > 0 then
        local parts, bagRep, places = {}, 0, {}
        for _, ti in ipairs(t.turnIn) do
            local n = GetItemCount and (ns.Try(GetItemCount, ti.item, true) or 0) or 0
            if n > 0 then parts[#parts + 1] = ("%d %s"):format(n, (ti.short or ti.name):lower()) end
            if n >= ti.per then
                bagRep = bagRep + math.floor(n / ti.per) * ti.rep
                for _, pl in ipairs(ti.places or {}) do places[#places + 1] = pl end
            end
        end
        local totems = 0
        for _, tt in ipairs(t.totems or {}) do
            local n = GetItemCount and (ns.Try(GetItemCount, tt.item, true) or 0) or 0
            if n > 0 and not Q.IsCompleted(tt.quest) then
                totems = totems + 1
                if standing >= (t.totemAt or 0) then bagRep = bagRep + tt.rep; places[#places + 1] = t.totemPlace end
            end
        end
        if totems > 0 then parts[#parts + 1] = totems .. (totems > 1 and " totems" or " totem") end
        Head("bags", "In your bags", #parts > 0 and table.concat(parts, ", ") or "nothing yet",
            bagRep > 0 and (GREEN .. "+" .. bagRep .. "|r") or nil, Nearest(places))
        for _, ti in ipairs(t.turnIn) do
            local n = GetItemCount and (ns.Try(GetItemCount, ti.item, true) or 0) or 0
            local times = math.floor(n / ti.per)
            Row(("%s:  %s%d|r"):format(ti.name, n > 0 and "|cffffffff" or DIM, n), nil, times > 0 and Nearest(ti.places) or nil)
            local more = ti.per - n % ti.per
            Row(("  %s%d more for the next +%d - %s"):format(
                times > 0 and (GREEN .. ("%d hand-in%s = +%d|r%s  -  "):format(times, times > 1 and "s" or "", times * ti.rep, DIM)) or "",
                more, ti.rep, ti.at), nil, nil, true)
        end
        for _, tt in ipairs(t.totems or {}) do
            local n = GetItemCount and (ns.Try(GetItemCount, tt.item, true) or 0) or 0
            if n > 0 and not Q.IsCompleted(tt.quest) then
                local can = standing >= (t.totemAt or 0)
                Row(("%s:  |cffffffff1|r"):format(tt.name), nil, can and t.totemPlace or nil)
                Row(can and ("  %s+%d|r%s - Kernda, in the middle of the tunnel"):format(GREEN, tt.rep, DIM)
                    or ("  +%d at Kernda in the tunnel - once you are %s"):format(tt.rep, Q.STANDING[t.totemAt] or "?"), nil, nil, true)
            end
        end
    end
    -- quests ready, and still to take
    local readyQ, take = {}, {}
    for _, qv in ipairs(t.quests or {}) do
        if Q.State(qv[1]) == 2 then readyQ[#readyQ + 1] = qv
        elseif not Q.IsCompleted(qv[1]) then take[#take + 1] = qv end
    end
    if #readyQ + #take > 0 then
        local qRep, qPlace = 0, nil
        for _, qv in ipairs(readyQ) do qRep = qRep + qv[2]; qPlace = qPlace or StepPlace(qv[1], "turnin") end
        local sum = {}
        if #readyQ > 0 then sum[#sum + 1] = #readyQ .. " ready" end
        if #take > 0 then sum[#sum + 1] = #take .. " to take" end
        Head("quests", "Quests", table.concat(sum, ", "), qRep > 0 and (GREEN .. "+" .. qRep .. "|r") or nil, qPlace)
        for _, qv in ipairs(readyQ) do Row(ns.QuestTitle(qv[1], d0) or "?", GREEN .. "+" .. qv[2] .. "|r", StepPlace(qv[1], "turnin")) end
        for _, qv in ipairs(take) do
            local later = ns.cdb.later and ns.cdb.later[qv[1]]
            Row(("%s +%d"):format(ns.QuestTitle(qv[1], d0) or "?", qv[2]),
                later and (DIM .. "later|r") or (Q.State(qv[1]) == 1 and (DIM .. "in your log|r") or nil),
                Q.State(qv[1]) == 0 and StepPlace(qv[1], "accept") or nil)
        end
    end
    -- this session and the pace
    local got, kills, items = IP.RepSession(t.faction)
    do
        local sum = ("+%d rep, %d kills"):format(got, kills)
        if pace and pace.rate > 0 then sum = sum .. (", %d rep/min"):format(pace.rate * 60 + 0.5) end
        Head("session", "This session", sum)
        Row(("+%d rep   %d kills   %d %s"):format(got, kills, items, (t.turnIn and t.turnIn[1] and t.turnIn[1].short or "items"):lower()))
        if pace and pace.rate > 0 then
            Row(("%d rep/min - %d s per kill - %.1f rep per kill with drops"):format(pace.rate * 60 + 0.5, pace.perKill + 0.5, pace.repKill), nil, nil, true)
            if pace.old then Row("(from last time - kill a few to measure now)", nil, nil, true)
            elseif pace.paused then Row("(paused - the clock starts again at the next kill)", nil, nil, true) end
        else
            Row("Kill a few to measure your pace", nil, nil, true)
        end
        if t.killCapNote and standing >= t.killCapNote.at then Row(t.killCapNote.text, nil, nil, true) end
    end
    -- where to farm
    if t.farm and #t.farm > 0 and i > 0 then
        Head("farm", "Where to farm", #t.farm .. " places", nil, Nearest(t.farm))
        for _, f in ipairs(t.farm) do Row(f[1], nil, f) end
    end
    -- lay them out
    local yy = y - 6
    local n = 0
    for _, r in ipairs(rows) do
        n = n + 1
        local l = RepLine(n)
        if r.head and n > 1 then yy = yy - 4 end
        l.text:SetText(r.text)
        l.text:ClearAllPoints(); l.text:SetPoint("TOPLEFT", r.sub and 24 or 16, yy)
        l.text:SetWidth(r.sub and 196 or 188)
        l.text:SetWordWrap(r.sub and true or false)
        l.right:SetText(r.right or "")
        l.right:ClearAllPoints(); l.right:SetPoint("TOPRIGHT", -52, yy)
        l.go.place = r.place
        l.go:ClearAllPoints(); l.go:SetPoint("TOPRIGHT", -18, yy + 2)
        l.text:Show(); l.right:SetShown(r.right ~= nil); l.go:SetShown(r.place ~= nil)
        -- (a part's line: click it to open or fold it)
        l.hit.key = r.head
        l.hit:ClearAllPoints(); l.hit:SetPoint("TOPLEFT", 12, yy + 2); l.hit:SetPoint("TOPRIGHT", -50, yy + 2)
        l.hit:SetShown(r.head ~= nil)
        yy = yy - math.max(15, (l.text:GetStringHeight() or 12) + 3)
    end
    for j = n + 1, #rep.lines do
        local l = rep.lines[j]
        l.text:Hide(); l.right:Hide(); l.go:Hide(); l.hit:Hide()
    end
    rep.foot:SetText(i == 0 and "Everything here is reached." or "")
    rep.foot:ClearAllPoints(); rep.foot:SetPoint("TOPLEFT", 16, yy)
    rep:SetHeight(-yy + (i == 0 and 32 or 20))
    rep:Show()
end


----------------------------------------------------------------------
-- A dungeon ready to run (everything for it out in the world done):
-- run it now, or keep collecting - asked when it gets ready and again
-- when you come close to it. And an overview over the guide: your
-- dungeons and how they stand, and hand-ins left from others.
----------------------------------------------------------------------
local RUN_NEAR = 600 -- seconds of travel to the entrance: "close"
local function RunNow(d)
    ns.cdb.runNow = d.key
    ns.Planner:Replan(); ns.RequestUpdate(0)
end
IP.RunNow = RunNow
local function AskRun(d, near)
    local est
    local me = ns.Geo.PlayerPos()
    local ent = d.entrance and ns.Geo.Pos(d.entrance)
    if me and ent and me.cont == ent.cont then est = ns.Travel.Estimate(me, ent) end
    local where = ent and ("Entrance: %s - about %s from here."):format(ns.Geo.ZoneName(ent.map), est and ns.Mins(est) or "?") or ""
    IP.Ask(("%s is ready"):format(d.name),
        (near and "You are close to it, and every quest for it is collected.\n" or "Every quest for it is collected.\n") .. "|cff9d9d9d" .. where .. "|r", {
        { title = "Keep collecting", sub = "On with the pre-quests for the others. It stays ready in the overview.",
          fn = function() end },
        { title = "Run it now", sub = "The way to " .. d.name .. " next - the rest of the trip after the run.",
          fn = function() RunNow(d) end },
        { title = "Show the Overview", sub = "What each of your dungeons still needs - then you choose.",
          fn = function() ns.cdb.guideTab = "over"; if ns.Guide and ns.Guide.Layout then ns.Guide:Layout() end; IP.OverviewUpdate() end },
    })
end
-- Same trip: a dungeon you did not choose, whose chain stops at an NPC
-- your trip goes to (Talonaxe) - asked once per chain
-- the same mobs, another dungeon's quest (Broodling Essence with Dragonkin
-- Menace): asked once
function IP.AreaPairTick()
    local o = ns.Planner.AreaPairOffer()
    if not o then return end
    local key = "area:" .. o.d.key .. ":" .. o.with
    ns.cdb.pairAsked = ns.cdb.pairAsked or {}
    if ns.cdb.pairAsked[key] then return end
    ns.cdb.pairAsked[key] = true
    local names = {}
    for q in pairs(o.quests) do names[#names + 1] = ns.QuestTitle(q, o.d) or "?" end
    local with = ns.QuestTitle(o.with) or "?"
    IP.Ask("Same mobs: " .. table.concat(names, ", "), ("%s\n\n|cff9d9d9dIt is for %s, which you do later - done now, it is one trip less then.|r"):format(o.text or "", o.d.name), {
        { title = "Add to this trip", sub = "Done along with " .. with .. " - " .. o.d.name .. " stays not chosen.",
          fn = function() ns.cdb.sideTrip = { key = o.d.key, quests = o.quests }; Replan() end },
        { title = "No thanks", sub = "Not asked again for this.", close = true, fn = function() end },
    })
end

function IP.PairTick()
    if InCombatLockdown() or ns.Planner.CurrentInstance() or (ask and ask:IsShown()) then return end
    if UnitOnTaxi and UnitOnTaxi("player") then return end
    local o = ns.Planner.PairOffer()
    if not o then return IP.AreaPairTick() end
    local key = o.d.key .. ":" .. o.npc -- (one question per dungeon and NPC)
    ns.cdb.pairAsked = ns.cdb.pairAsked or {}
    if ns.cdb.pairAsked[key] then return end
    ns.cdb.pairAsked[key] = true
    local npc = ns.NPCS[o.npc]
    local who = npc and npc.name or "an NPC"
    local where = o.at and o.at._pos and ns.Geo.ZoneName(o.at._pos.map) or ""
    -- the quests, in their order in the data
    local lines, seen = {}, {}
    for _, s in ipairs(o.d.steps) do
        if s.quest and o.quests[s.quest] and not seen[s.quest] then
            seen[s.quest] = true
            lines[#lines + 1] = ("%d. %s"):format(#lines + 1, ns.QuestTitle(s.quest, o.d) or "?")
        end
    end
    local text = ("You are going to %s (%s). The %s chain stops there too - do it first and you go there once, not twice.\n\n%s\n\n|cff9d9d9dAbout %s more now, saves about %s later.|r"):format(
        who, where, o.d.name, table.concat(lines, "\n"), ns.Mins(o.now), ns.Mins(o.later))
    IP.Ask("Same trip: " .. o.d.name, text, {
        { title = "Add to this trip", sub = "Only these quests, first - " .. o.d.name .. " stays not chosen.",
          fn = function() ns.cdb.sideTrip = { key = o.d.key, quests = o.quests }; Replan() end },
        { title = "Choose " .. o.d.name, sub = "The whole dungeon in your plan.",
          fn = function() ns.cdb.selected[o.d.key] = true; Replan() end },
        { title = "No thanks", sub = "Not asked again for this.", close = true,
          fn = function() ns.cdb.pairNo = ns.cdb.pairNo or {}; ns.cdb.pairNo[key] = true end },
    })
end

-- Before you leave the dungeon: hand-ins and quests to take that are only
-- in there - asked once per run
function IP.LeaveTick()
    if InCombatLockdown() or (ask and ask:IsShown()) then return end
    local d, left = ns.Planner.LeaveCheck()
    if not d then IP._leaveSaid = nil return end
    local key = d.key .. ":" .. #left
    if IP._leaveSaid == key then return end
    IP._leaveSaid = key
    local lines = {}
    for _, n in ipairs(left) do
        local npc = n.npcKey and ns.NPCS[n.npcKey]
        lines[#lines + 1] = ("%s %s%s"):format(n.type == "turnin" and "Hand in" or "Take", ns.QuestTitle(n.quest, n.dungeon) or "?",
            npc and npc.name and (" - " .. npc.name) or "")
            .. (n.tip and ("\n|cff9d9d9d   " .. n.tip .. "|r") or "")
    end
    IP.Ask("Before you leave " .. d.name, "Only this is left in here:\n\n" .. table.concat(lines, "\n")
        .. "\n\n|cff9d9d9dOnce you are out, it takes a new run.|r", {
        { title = "OK", sub = "The guide shows the way to them.", close = true, fn = function() end },
    })
    local short = {}
    for _, l in ipairs(lines) do short[#short + 1] = l:gsub("\n.*$", "") end
    ns.Print("|cffff8040Before you leave %s:|r %s.", d.name, table.concat(short, ", "))
end

-- a warning right after a boss dies (or an item comes into your bags) for
-- a step people forget in there: shown once, out of combat
-- { npc = boss id | item = item id, quest, state = the quest state it is
--   for (0 not taken, 1 in log, not done), head, text }
IP.ALERTS = {
    -- the Shade of Eranikus drops the Essence of Eranikus: it starts the quest
    { item = 10454, npc = 5709, boss = "Shade of Eranikus", quest = 3373, state = 0, head = "The Essence of Eranikus",
      text = "The Shade of Eranikus dropped the |cffffd200Essence of Eranikus|r.\n\n1. Right-click it in your bags - it starts the quest.\n2. Hand it in at the |cffffd200Essence Font|r, in the corner just behind where he fell. It ends there (the reward is the Chained Essence of Eranikus).\n\n|cff9d9d9dDo it before you leave - it is in here.|r" },
    -- the Avatar of Hakkar is dead: fill the egg now (The God Hakkar)
    { npc = 8443, boss = "Avatar of Hakkar", quest = 3528, state = 1, head = "Fill the Egg of Hakkar",
      text = "The Avatar of Hakkar is dead. |cffffd200Use the Egg of Hakkar|r now (and on the Essence of Hakkar he left) until it is the |cffffd200Filled Egg of Hakkar|r.\n\n|cff9d9d9dOnce you leave the temple it cannot be filled - it takes a new run.|r" },
}
local alertDue, alertSaid = {}, {}
local function AlertDue(a)
    if alertSaid[a] then return end
    if ns.Quests.State(a.quest) ~= a.state then return end
    alertDue[a] = true
end
function IP.AlertTick()
    if not next(alertDue) or InCombatLockdown() or (ask and ask:IsShown()) then return end
    for a in pairs(alertDue) do
        alertDue[a] = nil
        if ns.Quests.State(a.quest) == a.state and not alertSaid[a] then
            alertSaid[a] = true
            IP.Ask(a.head, a.text, { { title = "OK", close = true, fn = function() end } })
            ns.Print("|cffff8040%s:|r %s", a.head, (a.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\n+", " ")))
            return
        end
    end
end
function IP.AlertDied(npcID)
    for _, a in ipairs(IP.ALERTS) do if a.npc == npcID then AlertDue(a) end end
    IP.AlertTick()
end
function IP.AlertDiedName(name)
    for _, a in ipairs(IP.ALERTS) do if a.boss == name then AlertDue(a) end end
    IP.AlertTick()
end
local deadSeen = {}
function IP.AlertWatch()
    if not (UnitGUID and UnitIsDead) or not (ns.Planner.CurrentInstance and ns.Planner.CurrentInstance()) then return end
    for _, u in ipairs({ "target", "boss1", "boss2", "boss3", "focus" }) do
        local g = UnitGUID(u)
        if type(g) == "string" and not ns.Secret(g) and UnitIsDead(u) and not deadSeen[g] then
            deadSeen[g] = true
            local id = tonumber(g:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
            if id then IP.AlertDied(id) end
        end
    end
end
function IP.AlertBags()
    if not GetItemCount then return end
    for _, a in ipairs(IP.ALERTS) do
        if a.item and (ns.Try(GetItemCount, a.item) or 0) > 0 then AlertDue(a) end
    end
    IP.AlertTick()
end

-- Near an inn on the way (landed in a town, riding through): would your
-- hearthstone be better set here? The trip ahead is worked out with the
-- hearthstone where it is and with it here - used when it saves the most,
-- again when it is ready. Asked when it saves 3 minutes or more; once an
-- hour per inn.
local INN_NEAR, INN_SAVE, INN_AGAIN = 250, 180, 3600
function IP.InnTick()
    -- (housekeeping for the route: not while the guide is closed)
    if not ns.cdb.guideShown then return end
    if InCombatLockdown() or (ask and ask:IsShown()) then return end
    if UnitOnTaxi and UnitOnTaxi("player") then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if ns.Planner.CurrentInstance() or not ns.db.useHearth then return end
    local T, G = ns.Travel, ns.Geo
    local me = G.PlayerPos and G.PlayerPos()
    if not me then return end
    local inn, innD
    for _, x in ipairs(T.Inns()) do
        local p = G.Pos(x)
        local d = p and p.cont == me.cont and G.Dist(me, p)
        if d and d < INN_NEAR and (not innD or d < innD) then inn, innD = x, d end
    end
    if not inn then return end
    ns.cdb.innAsked = ns.cdb.innAsked or {}
    local now0 = (time and time()) or (GetServerTime and GetServerTime()) or GetTime()
    local last = ns.cdb.innAsked[inn.name]
    if last and now0 - last < INN_AGAIN then return end
    ns.cdb.innAsked[inn.name] = now0
    local bind = T.Bind()
    local here = G.Pos(inn)
    if bind and G.Pos(bind) and G.Dist(G.Pos(bind), here) < 200 then return end -- your home already
    -- the stops ahead
    local stops = {}
    local P = ns.Planner
    for _, list in ipairs({ P.side or {}, P.route or {} }) do
        for _, n in ipairs(list) do
            if not P.EntryDone(n) and not n.inside and n._pos then
                local q = n._pos
                q.name = q.name or ns.QuestTitle(n.quest) or n.where
                stops[#stops + 1] = q
            end
        end
    end
    if #stops < 2 then return end
    local now = T.TripWithBind(bind, stops)
    local new = { name = inn.town, map = inn.map, x = inn.x, y = inn.y }
    local with, used = T.TripWithBind(new, stops)
    if not (now and with) then return end
    local detour = 2 * innD / 7 + 20 -- to the innkeeper and back, and the talk
    local save = now - with - detour
    if save < INN_SAVE or not used or #used == 0 then return end
    local names = {}
    for i, u in ipairs(used) do if i <= 2 then names[#names + 1] = u end end
    IP.Ask(("Make %s your home?"):format(inn.town or inn.name),
        ("Your hearthstone set at %s here saves about |cffffd200%d min|r on the trip ahead - you hearth back here (for %s) instead of riding or flying.\n\n|cff9d9d9dWorked out with the hearthstone's cooldown. Your home now: %s.|r"):format(
            inn.name, math.floor(save / 60 + 0.5), table.concat(names, ", "), bind and bind.name or "not known"), {
        { title = "Show me the innkeeper", sub = inn.name .. (inn.learned and "" or " - about here"),
          fn = function() ns.Waypoint.Set(inn.map, inn.x, inn.y, inn.name, true, 10) end },
        { title = "No thanks", sub = "Not asked again for this inn for an hour.", close = true, fn = function() end },
    })
end

-- the way through a dungeon, once when you come in (ns.RUN_WAY)
local wayShown = {}
function IP.RunWayTick()
    local d = ns.Planner.CurrentInstance and ns.Planner.CurrentInstance()
    if not d then wipe(wayShown) return end
    local way = ns.RUN_WAY and ns.RUN_WAY[d.key]
    if not way or wayShown[d.key] or InCombatLockdown() or (ask and ask:IsShown()) then return end
    wayShown[d.key] = true
    IP.ShowWay(d, true)
end
-- the way through a dungeon again (the Overview, /dr way)
function IP.ShowWay(d, toChat)
    d = d or (ns.Planner.CurrentInstance and ns.Planner.CurrentInstance())
    local way = d and ns.RUN_WAY and ns.RUN_WAY[d.key]
    if not way then ns.Print("no written way through %s yet.", d and d.name or "this place") return end
    local lines = {}
    for i, w in ipairs(way) do
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = ("|cffffd200%d   %s|r"):format(i, w[1])
        for _, l in ipairs(w[2]) do
            lines[#lines + 1] = (w.warn and "     |cffff8040! " or "     |cffdddddd") .. l .. "|r"
        end
    end
    IP.Ask("The way through " .. d.name, table.concat(lines, "\n") .. "\n\n|cff9d9d9dAgain: the \"The way\" button in the guide, or /dr way|r", {
        { title = "OK", close = true, fn = function() end },
    })
    if toChat then
        for i, w in ipairs(way) do ns.Print("%d %s: %s", i, w[1], table.concat(w[2], " ")) end
    end
end

function IP.RunTick()
    if InCombatLockdown() or ns.Planner.CurrentInstance() or (ask and ask:IsShown()) then return end
    ns.cdb.runAsk = ns.cdb.runAsk or {}
    local me = ns.Geo.PlayerPos()
    for _, r in ipairs(ns.Planner.RunStatus()) do
        local key = r.d.key
        local was = ns.cdb.runAsk[key]
        if r.state ~= "ready" then
            ns.cdb.runAsk[key] = nil
        elseif ns.cdb.runNow ~= key and not r.d.extra then
            local ent = r.d.entrance and ns.Geo.Pos(r.d.entrance)
            local near = me and ent and me.cont == ent.cont and ns.Travel.Estimate(me, ent) <= RUN_NEAR
            if not was then
                ns.cdb.runAsk[key] = near and "near" or "asked"
                AskRun(r.d, near)
                return
            elseif was == "asked" and near then
                ns.cdb.runAsk[key] = "near"
                AskRun(r.d, true)
                return
            end
        end
    end
end

-- the overview: one line, opened with a click
local ov, ovRows = nil, {}
-- a row of the overview: a name, and three numbers in columns on the right
-- (to pick up · for the run · runs) - or one text on the right
local COL = { 34, 86, 146 } -- right edges, from the right: runs, in the run, to pick up
local function OvRow(i)
    local r = ovRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ov)
    r:SetHeight(15)
    r.c = {}
    for k = 1, 3 do
        r.c[k] = UI.Text(r, 11, C.text)
        r.c[k]:SetPoint("RIGHT", -(k == 1 and 2 or COL[k - 1] + 4), 0)
        r.c[k]:SetWidth(COL[k] - (k == 1 and 2 or COL[k - 1] + 4))
        r.c[k]:SetJustifyH("RIGHT")
        r.c[k]:SetWordWrap(false)
    end
    r.right = UI.Text(r, 11, C.dim or C.text)
    r.right:SetPoint("RIGHT", -2, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    -- (the left text stops where the right part starts: no overlap, a long
    -- name ends in "...")
    r.left = UI.Text(r, 11, C.text)
    r.left:SetPoint("LEFT", 2, 0)
    r.left:SetJustifyH("LEFT")
    r.left:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
        if self.rep then if IsShiftKeyDown() then IP.RepShare() else ns.Guide.ToggleRep() end
        elseif self.way then IP.ShowWay(self.way)
        elseif self.help then
            local q, d = self.help.q, self.help.d
            local title = ns.QuestTitle(q, d) or "?"
            IP.Ask("Do " .. title .. " now?", ("%s is for a higher level than you. With help - a group - you can do it now.\n\n|cff9d9d9dThe rest of its chain comes along. The level the game asks for still counts.|r"):format(title), {
                { title = "Do it now - I have help", fn = function()
                    ns.Planner.WithHelp(q, d, true)
                    ns.Planner:Replan(); ns.RequestUpdate(0)
                    ns.Print("%s and what follows: in the plan now (with help).", title)
                end },
                { title = "Wait for the level", close = true, fn = function() end },
            })
        elseif self.run then RunNow(self.run)
        elseif self.choose then
            ns.cdb.selected[self.choose.key] = true
            if ns.cdb.sideTrip and ns.cdb.sideTrip.key == self.choose.key then ns.cdb.sideTrip = nil end
            ns.Planner:Replan(); ns.RequestUpdate(0)
            ns.Print("%s chosen.", self.choose.name)
        elseif self.open then
            ns.cdb.ovOpenD = ns.cdb.ovOpenD or {}
            local cur = ns.Planner.Current and ns.Planner.Current()
            local now = ns.cdb.ovOpenD[self.open]
            if now == nil then now = cur and cur.dungeon and cur.dungeon.key == self.open or false end
            ns.cdb.ovOpenD[self.open] = not now
            IP.OverviewUpdate()
        end
    end)
    -- (the header row explains the columns)
    r:SetScript("OnEnter", function(self)
        if not self.tip or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        for k, t in ipairs(self.tip) do
            if k == 1 then GameTooltip:SetText(t, 1, 1, 1, 1, true) else GameTooltip:AddLine(t, 0.8, 0.8, 0.8, true) end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ovRows[i] = r
    return r
end
local function BuildOverview(guide)
    -- (inside the guide, on its Overview tab: no frame of its own)
    ov = CreateFrame("Frame", "DungeonReadyOverview", guide)
    ov.line = UI.Text(ov, 11, C.goldL)
    ov.line:SetPoint("TOPLEFT", 10, -6)
    ov.toggle = UI.Text(ov, 12, C.dim or C.text)
    ov.toggle:SetPoint("TOPRIGHT", -10, -5)
end
local GREEN, GOLD, YELLOW, GREY = "|cff33dd33", "|cffe8b04a", "|cffffd100", "|cff9d9d9d"
local function Titles(list, d, max)
    local t = {}
    for k = 1, math.min(#list, max) do t[#t + 1] = ns.QuestTitle(list[k], d) or "?" end
    local s = table.concat(t, ", ")
    if #list > max then s = s .. (" %s+%d|r"):format(GREY, #list - max) end
    return s
end
-- "Next:" in words - what you do and where ("hand in Rhapsody's Kalimdor
-- Kocktail (The Hinterlands)")
function IP.NextText(x, d)
    local n = x.what == "chain" and x.now
    if n then
        local verb = n.type == "accept" and "take" or n.type == "turnin" and "hand in" or "do"
        local p = n._pos or (n.map and ns.Geo.Pos(n))
        local zone = p and ns.Geo.ZoneName(ns.Geo.ZoneAt(p) or p.map)
        return ("%s %s%s"):format(verb, ns.QuestTitle(n.quest, d) or "?", zone and (" (" .. zone .. ")") or "")
    end
    local q = x.q or (x.quests and x.quests[1])
    return (ns.QuestTitle(q, d) or "?") .. (x.zone and (" (" .. x.zone .. ")") or "")
end

-- The overview lives in the guide now, on its Overview tab
local ovTop = 102
function IP.OverviewHide() if ov then ov:Hide() end end
function IP.OverviewInGuide(guide, top)
    ovTop = top or ovTop
    IP.OverviewUpdate()
    return ov and ov:IsShown() and ov:GetHeight() or 0
end
-- a short status for the tab: "1 dungeon ready", "2 hand-ins"
function IP.OverviewShort()
    local ready, hands = 0, #ns.Planner.LooseHandIns()
    for _, e in ipairs(ns.Planner.Overview()) do
        if not e.unchosen then
            if e.state == "ready" then ready = ready + 1 end
            hands = hands + (e.state == "handin" and e.hand or 0)
        end
    end
    local t = {}
    if ready > 0 then t[#t + 1] = ("|cff33dd33%d dungeon%s ready|r"):format(ready, ready == 1 and "" or "s") end
    if hands > 0 then t[#t + 1] = ("|cffe8b04a%d hand-in%s|r"):format(hands, hands == 1 and "" or "s") end
    return table.concat(t, " ")
end
function IP.OverviewUpdate()
    local guide = DungeonReadyGuide
    if not guide then return end
    if not ov then BuildOverview(guide) end
    -- (only on the Overview tab, inside the guide)
    if ns.cdb.guideTab ~= "over" or ns.cdb.collapsed or not guide:IsShown() then ov:Hide() return end
    ov:ClearAllPoints()
    ov:SetPoint("TOPLEFT", guide, "TOPLEFT", 6, -ovTop)
    ov:SetPoint("TOPRIGHT", guide, "TOPRIGHT", -6, -ovTop)
    ov.toggle:SetText("")
    local list = ns.Planner.Overview()
    local loose = ns.Planner.LooseHandIns()
    local chosen = 0
    for _, e in ipairs(list) do if not e.unchosen then chosen = chosen + 1 end end

    local ready, hands = 0, #loose
    for _, e in ipairs(list) do
        if e.state == "ready" then ready = ready + 1 end
        hands = hands + (e.state == "handin" and e.hand or 0)
    end
    local W = guide:GetWidth() - 20
    ov.line:SetText(("Your dungeons: %d of %d ready to go in%s"):format(ready, chosen,
        hands > 0 and (" · %d hand-in%s"):format(hands, hands == 1 and "" or "s") or ""))
    ov.toggle:SetText(ns.cdb.overviewOpen and "-" or "+")
    for _, r in ipairs(ovRows) do r:Hide() end
    local y, i = -22, 0
    do
        -- cols: { a, b, c } numbers in the columns; right: one text instead
        local function Row(left, cols, right, opts)
            i = i + 1
            local r = OvRow(i)
            opts = opts or {}
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 10 + (opts.indent or 0), y)
            r:SetWidth(W - (opts.indent or 0))
            for k = 1, 3 do r.c[k]:SetText(cols and cols[4 - k] or ""); r.c[k]:SetShown(cols ~= nil) end
            r.right:SetWidth(0); r.right:SetText(right or "")
            local rw = 1
            if cols then rw = COL[3] + 4
            elseif right and right ~= "" then
                local sw = r.right:GetStringWidth()
                rw = math.min((type(sw) == "number" and sw or 0) + 2, W * 0.5)
                r.right:SetWidth(rw)
            end
            r.right:SetShown(not cols)
            r.left:ClearAllPoints()
            r.left:SetPoint("LEFT", 2, 0)
            r.left:SetPoint("RIGHT", r, "RIGHT", -(rw + 8), 0)
            r.left:SetText(left)
            r.run, r.open, r.choose, r.tip = opts.run, opts.open, opts.choose, opts.tip
            r.help, r.way, r.rep = opts.help, opts.way, opts.rep
            if opts.help then r.tip = { "Do it now?", "Click if you have help (a group) for it - it comes into the plan now, with the rest of its chain." } end
            r:Show()
            y = y - 15
        end
        ns.cdb.ovOpenD = ns.cdb.ovOpenD or {}
        -- (the dungeon you are working on now is open from the start)
        local cur = ns.Planner.Current and ns.Planner.Current()
        local curD = cur and cur.dungeon
        local WHAT = {
            log = GREY .. "in your log|r", inside = GREY .. "you get it inside|r",
        }
        for _, e in ipairs(list) do
            if not e.unchosen then
                local d = e.d
                local open = ns.cdb.ovOpenD[d.key]
                if open == nil then open = (d == curD) end
                local ql = ns.Planner.QuestList(d)
                local get, inside, log, lvl, after, firstGet = 0, 0, 0, 0, 0, nil
                local chainsN = 0
                for _, x in ipairs(ql) do
                    if x.what == "chain" then get = get + 1; chainsN = chainsN + 1; firstGet = firstGet or x
                    elseif x.what == "get" then get = get + 1; firstGet = firstGet or x
                    elseif x.what == "inside" then inside = inside + 1
                    elseif x.what == "log" then log = log + 1
                    elseif x.what == "level" then lvl = lvl + 1
                    elseif x.what == "after" then after = after + 1 end
                end
                local begun, leftIn = ns.Planner.RunBegun(d)
                -- one status in words, and a line under it
                local status, sub
                local inNow = ns.Planner.CurrentInstance and ns.Planner.CurrentInstance() == d
                local leftHere = 0
                if inNow then
                    for _, n in ipairs(ns.Planner.route or {}) do
                        if n.dungeon == d and n.inside and not ns.Planner.EntryDone(n) then leftHere = leftHere + 1 end
                    end
                end
                if inNow then
                    status = GOLD .. "in the run|r"
                    sub = leftHere > 0 and ("%d step%s left in here."):format(leftHere, leftHere == 1 and "" or "s") or "Nothing left in here."
                elseif e.state == "waitlevel" then
                    status = ("%swaits for level %d|r"):format(YELLOW, e.level or 0)
                    sub = ("%d quest%s open%s then."):format(lvl, lvl == 1 and "" or "s", lvl == 1 and "s" or "")
                elseif get > 0 then
                    -- (a chain counts once: "1 chain to finish first")
                    if chainsN == get then
                        status = ("%s%d chain%s to finish first|r"):format(YELLOW, get, get == 1 and "" or "s")
                    else
                        status = ("%s%d to do first|r"):format(YELLOW, get)
                    end
                    sub = "Next: " .. IP.NextText(firstGet, d)
                elseif begun then
                    status = GOLD .. "go back in|r"
                    sub = ("You left before the end - %d step%s left inside."):format(leftIn, leftIn == 1 and "" or "s")
                elseif log + inside > 0 then
                    status = ns.cdb.runNow == d.key and (GREEN .. "running now|r") or (GREEN .. "ready to go in|r")
                    sub = "All picked up." .. (inside > 0 and (" %d more you get inside."):format(inside) or "")
                elseif after > 0 then
                    status = ("%s%d to hand in|r"):format(GOLD, after)
                    sub = "The run is done - hand them in."
                elseif lvl > 0 then
                    status = GREY .. "later|r"
                    sub = ("%d quest%s open at a higher level."):format(lvl, lvl == 1 and "" or "s")
                else
                    status = GREY .. "nothing to do now|r"
                end
                if lvl > 0 and e.state ~= "waitlevel" and sub then sub = sub .. (" %d later (level)."):format(lvl) end
                Row((open and "- " or "+ ") .. d.name, nil, status, { open = d.key })
                if sub then Row(GREY .. sub .. "|r", nil, nil, { indent = 12 }) end
                if open then
                    for _, x in ipairs(ql) do
                        local right
                        if x.what == "chain" then
                            local n = x.now
                            local p = n and (n._pos or (n.map and ns.Geo.Pos(n)))
                            local zone = p and ns.Geo.ZoneName(ns.Geo.ZoneAt(p) or p.map)
                            Row(("%s> %s|r %s(%d of %d left)|r"):format(YELLOW, ns.QuestTitle(x.quests[1], d) or "?", GREY, x.left, x.total), nil,
                                YELLOW .. "now" .. (zone and (": " .. zone) or "") .. "|r", { indent = 12 })
                            local t = {}
                            for k, q in ipairs(x.quests) do if k > 1 then t[#t + 1] = ns.QuestTitle(q, d) or "?" end end
                            if #t > 0 then Row(GREY .. "then " .. table.concat(t, " > ") .. "|r", nil, nil, { indent = 24 }) end
                        elseif x.what == "get" then right = YELLOW .. "still to get" .. (x.zone and (" - " .. x.zone) or "") .. "|r"
                        elseif x.what == "level" then
                            local inLog = ns.Quests.State(x.q, d) >= 1
                            right = ("%s%s level %d|r"):format(YELLOW, inLog and "in log - do at" or "at", x.level)
                        elseif x.what == "after" then right = GOLD .. "hand in" .. (x.zone and (" - " .. x.zone) or "") .. "|r"
                        elseif x.what == "inrun" then
                            local rd = ns.dungeons[x.run]
                            right = GREY .. "on the " .. (rd and rd.name or x.run) .. " run|r"
                        else right = WHAT[x.what] end
                        if x.what ~= "chain" then
                            local mark = (x.what == "log") and (GREEN .. "+|r ") or "  "
                            local title = ns.QuestTitle(x.q, d) or "?"
                            -- (parts of one chain with the same name: one row -
                            -- The True Masters x6)
                            if x.parts and x.parts > 1 then title = ("%s %s(%d parts)|r"):format(title, GREY, x.parts) end
                            Row(mark .. title, nil, right, { indent = 12, help = x.what == "level" and { q = x.q, d = d } or nil })
                            -- (in your log already: say plainly that it can be done now)
                            if x.what == "level" and ns.Quests.State(x.q, d) >= 1 then
                                Row(GOLD .. "> Do it now|r" .. GREY .. " - if you have help|r", nil, nil,
                                    { indent = 24, help = { q = x.q, d = d } })
                            end
                        end
                    end
                    -- (quests that open later, for a second run)
                    if d._laterLevel then
                        Row(("%sLater, at level %d: %d quest%s - a second run|r"):format(GREY, d._laterLevel, d._laterCount, d._laterCount == 1 and "" or "s"),
                            nil, nil, { indent = 12 })
                    end
                    if ns.RUN_WAY and ns.RUN_WAY[d.key] then
                        Row(GOLD .. "> The way through|r" .. GREY .. " - the order to take it in|r", nil, nil, { indent = 12, way = d })
                    end
                    if (e.state == "ready" or e.state == "waitlevel" or begun) and not d.extra and ns.cdb.runNow ~= d.key then
                        Row(GOLD .. "> Go in now|r" .. (e.state == "waitlevel" and (GREY .. " (leaves the later ones out)|r") or ""), nil, nil,
                            { indent = 12, run = d })
                    end
                end
                y = y - 3
            end
        end
        -- dungeons you did not choose, with quests in your log that are
        -- still to be done inside (click: choose it)
        local first = true
        for _, e in ipairs(list) do
            if e.unchosen then
                if first then y = y - 4; Row(GREY .. "Not chosen - with quests for inside in your log:|r", nil, ""); first = false end
                local side = ns.cdb.sideTrip and ns.cdb.sideTrip.key == e.d.key
                Row("  " .. e.d.name .. (side and (" " .. GOLD .. "(side trip now)|r") or ""), nil,
                    ("%s%d - click to choose it|r"):format(GREY, e.inLog), { choose = e.d })
            end
        end
        -- reputation you farm (Timbermaw): a line that opens the rep window
        for _, rt in pairs(ns.REP_TRACK or {}) do
            local st = ns.Quests.RepInfo(rt.faction)
            if st and st < 8 then
                y = y - 4
                Row(GOLD .. "> " .. rt.name .. " rep|r", nil, GREY .. (ns.Quests.STANDING[st] or "") .. " - click|r",
                    { rep = true, tip = { rt.name, "Where you stand, what you can hand in, and the time to the next standing. Shift-click: your standing into the chat." } })
            end
        end
        if #loose > 0 then
            y = y - 4
            Row(GOLD .. "Hand-ins left|r", nil, "")
            local lvl = UnitLevel("player") or 1
            for _, n in ipairs(loose) do
                local g = ns.Planner.GreyAt(n.quest)
                local grey = g and (lvl >= g and (" " .. GREY .. "(grey)|r") or (g - lvl <= 2 and (" " .. YELLOW .. "(grey at %d)|r"):format(g) or "")) or ""
                local zone = n.insideOnly and (YELLOW .. "inside - choose it|r") or (n._pos and ns.Geo.ZoneName(n._pos.map) or "")
                Row("  " .. (ns.QuestTitle(n.quest, n.dungeon) or "?") .. grey, nil, zone)
            end
        end
    end
    ov:SetHeight(-y + 6)
    ov:Show()
    -- (the guide grows with it)
    local h = ovTop + ov:GetHeight() + 10
    if math.abs((guide:GetHeight() or 0) - h) > 1 then guide:SetHeight(h) end
end

-- when the trip changes (a dungeon picked): look again
function IP:Refresh()
    if not InCombatLockdown() then IP.Check(); IP.CheckHearth() end
end
