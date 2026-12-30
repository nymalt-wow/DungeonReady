local _, ns = ...
local P = {}
ns.Picker = P
ns:RegisterModule(P)
P._tag = "picker"
local UI = ns.UI
local C = UI.C

----------------------------------------------------------------------
-- Dungeon picker: dungeons sorted by what you can do at your level.
----------------------------------------------------------------------
local W, H = 430, 560
local SECTIONS = {
    { key = "ready",  title = "Ready now",                    color = C.ready },
    { key = "almost", title = "Almost - some quests need a higher level", color = C.almost },
    { key = "extras", title = "Extras - quest chains to do on the way", color = C.almost },
    { key = "later",  title = "Later - too low level",        color = C.later, collapsed = true },
    { key = "done",   title = "Done",                         color = C.done, collapsed = true },
    { key = "high",   title = "Outgrown",                     color = C.high, collapsed = true },
    { key = "ignored", title = "Ignored",                     color = C.high, collapsed = true },
}
local open = {}

local frame, scroll, child, footer, startBtn, selText
local cards, headers = {}, {}

local function Card(i)
    local c = cards[i]
    if c then return c end
    c = CreateFrame("Button", nil, child, BackdropTemplateMixin and "BackdropTemplate" or nil)
    UI.Backdrop(c, { 0, 0, 0, 0 }, { 1, 1, 1, 0 })
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetTexture(ns.MEDIA .. "card_bg")
    c.bg:SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(34, 34)
    c.icon:SetPoint("TOPLEFT", 40, -10)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.ring = c:CreateTexture(nil, "BORDER")
    c.ring:SetPoint("TOPLEFT", c.icon, -2, 2)
    c.ring:SetPoint("BOTTOMRIGHT", c.icon, 2, -2)
    c.ring:SetColorTexture(1, 1, 1, 1)
    c.name = UI.Text(c, 13, C.text)
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -1)
    c.levels = UI.Text(c, 11, C.dim)
    c.levels:SetPoint("LEFT", c.name, "RIGHT", 6, 0)
    c.new = UI.Text(c, 9, C.goldL)
    c.new:SetPoint("LEFT", c.levels, "RIGHT", 6, 0)
    c.info = UI.Text(c, 11, C.dim)
    c.info:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
    c.badges = UI.Text(c, 10, C.goldL)
    c.check = c:CreateTexture(nil, "OVERLAY")
    c.check:SetSize(22, 22)
    c.check:SetPoint("TOPLEFT", 10, -16)
    UI.SetIcon(c.check, "check")
    c.box = CreateFrame("Frame", nil, c, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c.box:SetSize(18, 18)
    c.box:SetPoint("CENTER", c.check)
    UI.Backdrop(c.box, { 0, 0, 0, 0.4 }, { C.gold[1], C.gold[2], C.gold[3], 0.5 })
    c.locks = {}
    c.ign = CreateFrame("Button", nil, c)
    c.ign:SetSize(52, 16)
    c.ign:SetPoint("TOPRIGHT", -10, -8)
    c.ign.t = UI.Text(c.ign, 10, C.dim)
    c.ign.t:SetPoint("RIGHT")
    c.ign.t:SetJustifyH("RIGHT")
    c.ign:SetScript("OnEnter", function(b)
        b.t:SetTextColor(C.goldL[1], C.goldL[2], C.goldL[3])
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        GameTooltip:SetText(ns.cdb.ignored[c.key] and "Show this dungeon in the list again"
            or "Hide this dungeon (only for this character)", 1, 1, 1)
        GameTooltip:Show()
    end)
    c.ign:SetScript("OnLeave", function(b) b.t:SetTextColor(C.dim[1], C.dim[2], C.dim[3]); GameTooltip:Hide() end)
    c.ign:SetScript("OnClick", function()
        local key = c.key
        if ns.cdb.ignored[key] then
            ns.cdb.ignored[key] = nil
        else
            ns.cdb.ignored[key] = true
            ns.cdb.selected[key] = nil
        end
        P:Refresh()
    end)
    c:SetScript("OnClick", function(self)
        local key = self.key
        if ns.cdb.ignored[key] then return end
        ns.cdb.selected[key] = not ns.cdb.selected[key] or nil
        P:Refresh()
        -- an optional part of this dungeon you have not been asked about
        local ask = ns.OPTION_ASK and ns.OPTION_ASK[key]
        if ns.cdb.selected[key] and ask then P.AskOption(key, ask) end
    end)
    c:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.6) end)
    c:SetScript("OnLeave", function(self) P.Paint(self) end)
    cards[i] = c
    return c
end

function P.Paint(c)
    if ns.cdb.selected[c.key] then
        c:SetBackdropBorderColor(1, 0.85, 0.45, 1)
        c.bg:SetVertexColor(1.1, 1.0, 0.85)
    else
        c:SetBackdropBorderColor(1, 1, 1, 0)
        c.bg:SetVertexColor(0.8, 0.8, 0.8)
    end
    c.check:SetShown(ns.cdb.selected[c.key] and true or false)
end

local function LockLine(c, i)
    local l = c.locks[i]
    if l then return l end
    l = CreateFrame("Frame", nil, c)
    l:SetSize(W - 130, 14)
    l.icon = UI.Icon(l, 13, "lock")
    l.icon:SetPoint("LEFT")
    l.text = UI.Text(l, 11, C.almost)
    l.text:SetPoint("LEFT", l.icon, "RIGHT", 4, 0)
    l.text:SetWidth(W - 150)
    l.text:SetWordWrap(false)
    c.locks[i] = l
    return l
end

-- a hard quest on a card: "Power Stones - very hard, left out   [Include]"
local toughLines = setmetatable({}, { __mode = "k" }) -- [card] = { line, ... }
local function ToughLine(c, i)
    toughLines[c] = toughLines[c] or {}
    local l = toughLines[c][i]
    if l then return l end
    l = CreateFrame("Frame", nil, c)
    l:SetSize(W - 130, 14)
    l.icon = UI.Icon(l, 13, "warn")
    l.icon:SetPoint("LEFT")
    l.text = UI.Text(l, 11, C.almost)
    l.text:SetPoint("LEFT", l.icon, "RIGHT", 4, 0)
    l.text:SetWidth(W - 230)
    l.text:SetWordWrap(false)
    l.btn = CreateFrame("Button", nil, l)
    l.btn:SetSize(60, 14)
    l.btn:SetPoint("LEFT", l.text, "RIGHT", 4, 0)
    l.btn.t = UI.Text(l.btn, 11, C.ready)
    l.btn.t:SetPoint("LEFT")
    l.btn:SetScript("OnClick", function(self)
        local q = self.quest
        ns.cdb.includeQuest[q] = not ns.cdb.includeQuest[q] or nil
        ns.Planner:Replan()
        P:Refresh()
    end)
    l.btn:SetScript("OnEnter", function(self)
        local note = ns.QUEST_NOTES[self.quest]
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.title or "", 1, 0.82, 0)
        if note then GameTooltip:AddLine(note.text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    l.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    toughLines[c][i] = l
    return l
end

local function Header(i)
    local h = headers[i]
    if h then return h end
    h = CreateFrame("Button", nil, child)
    h:SetHeight(22)
    h.text = UI.Text(h, 12, C.gold, "")
    h.text:SetPoint("LEFT", 2, 0)
    h.line = UI.Divider(h)
    h.line:SetPoint("BOTTOMLEFT", 0, -2)
    h.line:SetPoint("BOTTOMRIGHT", 0, -2)
    h:SetScript("OnClick", function(self)
        open[self.key] = not open[self.key]
        P:Refresh()
    end)
    headers[i] = h
    return h
end

local function Build()
    frame = UI.Window("DungeonReadyPicker", W, H, "Dungeon Ready")
    frame:Hide()
    frame:SetScript("OnShow", function() ns.cdb.pickerShown = true; P:Refresh() end)
    frame:HookScript("OnHide", function()
        if not ns.loggingOut then ns.cdb.pickerShown = false end
        if ns.Guide and ns.Guide.PickerClosed then ns.Guide.PickerClosed() end
    end)
    frame.min = UI.HeadButton(frame, "-", "Minimize / expand", function()
        ns.cdb.pickerCollapsed = not ns.cdb.pickerCollapsed
        P:Refresh()
    end)
    frame.min:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
    frame.gear = UI.GearButton(frame)
    frame.gear:SetPoint("RIGHT", frame.min, "LEFT", -6, 0)

    local intro = UI.Text(frame, 11, C.dim)
    intro:SetPoint("TOPLEFT", 14, -40)
    intro:SetWidth(W - 28)
    intro:SetText("Pick one or more dungeons. Dungeon Ready plans one trip to collect every quest and pre-quest before you go in.")
    frame.intro = intro

    scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 10, -70)
    scroll:SetPoint("BOTTOMRIGHT", -28, 52)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(W - 38, 10)
    scroll:SetScrollChild(child)
    frame.sbar = UI.ScrollBar(frame, scroll, child)
    frame.sbar:SetPoint("TOPRIGHT", -9, -70)
    frame.sbar:SetPoint("BOTTOMRIGHT", -9, 52)
    scroll:EnableMouseWheel(true)

    footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", 10, 10)
    footer:SetPoint("BOTTOMRIGHT", -10, 10)
    footer:SetHeight(34)
    local line = UI.Divider(footer)
    line:SetPoint("TOPLEFT", 0, 4)
    line:SetPoint("TOPRIGHT", 0, 4)
    selText = UI.Text(footer, 11, C.text)
    selText:SetPoint("LEFT", 4, -2)
    selText:SetWidth(W - 170)
    selText:SetWordWrap(true)
    startBtn = UI.Button(footer, "Plan my route  >", 136, 26, function()
        ns.cdb.lastFinished = nil
        ns.Planner:Replan()
        ns.cdb.guideShown = true
        if ns.Guide then ns.Guide:Show() end
        frame:Hide()
    end)
    startBtn:SetPoint("RIGHT", 0, -2)
    for _, s in ipairs(SECTIONS) do if open[s.key] == nil then open[s.key] = not s.collapsed end end
end

local STATUS_TEXT = { ready = "ready", almost = "almost", later = "later", done = "done", high = "outgrown" }

function P:Refresh()
    if not frame or not frame:IsShown() then return end
    local level = UnitLevel("player")
    frame.sub:SetText(("Level %d %s"):format(level or 0, ns.PlayerFaction() or ""))
    -- header-only mode
    local folded = ns.cdb.pickerCollapsed
    frame.min.t:SetText(folded and "+" or "-")
    frame.intro:SetShown(not folded)
    scroll:SetShown(not folded)
    footer:SetShown(not folded)
    if folded then
        frame.sbar:Hide()
        frame:SetHeight(38)
        return
    end
    frame:SetHeight(H)

    -- assess and group
    local groups = {}
    for _, key in ipairs(ns.dungeonOrder) do
        local d = ns.dungeons[key]
        local a = ns.Planner.Assess(d)
        if a.main > 0 or a.pre > 0 then
            local group = ns.cdb.ignored[d.key] and "ignored" or a.status
            -- extras have their own section (until done, or too low level)
            if d.extra and (a.status == "ready" or a.status == "almost" or a.status == "high") then group = "extras" end
            groups[group] = groups[group] or {}
            table.insert(groups[group], { d = d, a = a })
        end
    end

    for _, c in ipairs(cards) do c:Hide() end
    for _, h in ipairs(headers) do h:Hide() end
    local y, ci, hi = 0, 0, 0
    for _, sec in ipairs(SECTIONS) do
        local list = groups[sec.key]
        if list and #list > 0 then
            hi = hi + 1
            local h = Header(hi)
            h.key = sec.key
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -y)
            h:SetPoint("TOPRIGHT", 0, -y)
            h.text:SetText(("%s %s  |cff9d9d9d(%d)|r"):format(open[sec.key] and "-" or "+", sec.title, #list))
            h.text:SetTextColor(sec.color[1], sec.color[2], sec.color[3])
            h:Show()
            y = y + 28
            if open[sec.key] then
                for _, e in ipairs(list) do
                    ci = ci + 1
                    local c = Card(ci)
                    local d, a = e.d, e.a
                    c.key = d.key
                    c.ign.t:SetText(ns.cdb.ignored[d.key] and "Restore" or "Ignore")
                    c.check:SetAlpha(ns.cdb.ignored[d.key] and 0 or 1)
                    c.box:SetShown(not ns.cdb.ignored[d.key])
                    c.icon:SetTexture(d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                    local col = C[a.status] or C.text
                    c.ring:SetVertexColor(col[1], col[2], col[3], 0.9)
                    c.name:SetText(d.name)
                    c.levels:SetText(d.levels and (d.extra and ("lvl " .. d.levels) or d.levels) or "")
                    c.new:SetText(d.new and "NEW" or "")
                    -- (an extra: the level kept to the right, the name cut short
                    -- before it; marks under the name; the reward wraps)
                    c.levels:ClearAllPoints(); c.name:ClearAllPoints(); c.info:ClearAllPoints()
                    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -1)
                    local textW = W - 38 - 84 - 14
                    if d.extra then
                        c.levels:SetPoint("TOPRIGHT", c, "TOPRIGHT", -66, -11)
                        c.name:SetWidth(textW - 100)
                        c.name:SetWordWrap(false)
                        local marks = {}
                        if d.dev then marks[#marks + 1] = "|cffe8b04a[In development]|r" end
                        local rt = ns.REP_TRACK and ns.REP_TRACK[d.key]
                        if rt and rt.safeAt then
                            local st = ns.Quests.RepStanding(rt.faction)
                            if st >= rt.safeAt then
                                marks[#marks + 1] = ("|cff33dd33[%s - %s]|r"):format(ns.Quests.STANDING[st] or "", (rt.safeText or ""):lower())
                            end
                        end
                        c.badges:SetText(table.concat(marks, " "))
                        c.badges:ClearAllPoints()
                        c.badges:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
                        c.badges:SetShown(#marks > 0)
                        c.info:SetPoint("TOPLEFT", #marks > 0 and c.badges or c.name, "BOTTOMLEFT", 0, -3)
                        c.info:SetWidth(textW)
                        c.info:SetWordWrap(true)
                        c.info:SetJustifyH("LEFT")
                    else
                        c.levels:SetPoint("LEFT", c.name, "RIGHT", 6, 0)
                        c.name:SetWidth(0)
                        c.badges:Hide()
                        c.info:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
                        c.info:SetWidth(0)
                    end
                    local info
                    if d.extra and a.status ~= "done" then
                        local later = 0
                        for q in pairs(ns.cdb.later or {}) do if d.titles and d.titles[q] and not ns.Quests.IsCompleted(q) then later = later + 1 end end
                        local left = a.steps
                        info = ("%d of %d quests done · %d step%s left"):format(a.mainDone, a.main, left, left == 1 and "" or "s")
                            .. (later > 0 and (" · %d left for later"):format(later) or "")
                            .. (d.reward and ("\n|cff9d9d9dReward: " .. d.reward .. "|r") or "")
                    elseif a.main > 0 and a.mainDone == a.main and (a.handIns or 0) > 0 then
                        info = ("All %d dungeon quests done · |cff33dd33%d hand-in%s left|r"):format(a.main, a.handIns, a.handIns == 1 and "" or "s")
                    elseif a.status == "done" then
                        info = ("All %d %squests done"):format(a.main, d.extra and "" or "dungeon ")
                    else
                        info = ("%s%d|r of %d dungeon quests"):format(UI.Hex(col), math.max(0, a.available), a.main - a.mainDone)
                        if a.pre > 0 then info = info .. (" · %d pre-quests"):format(a.pre) end
                        info = info .. (" · %d steps"):format(a.steps)
                    end
                    c.info:SetText(info)
                    for _, l in ipairs(c.locks) do l:Hide() end
                    local shown = 0
                    if d.extra and #a.locks > 0 then
                        -- (one line: the lowest level that opens more, and what)
                        local low
                        for _, lk in ipairs(a.locks) do if lk.level and (not low or lk.level < low) then low = lk.level end end
                        local names = {}
                        for _, lk in ipairs(a.locks) do if lk.level == low then names[#names + 1] = lk.title end end
                        local more = #a.locks - math.min(2, #names)
                        local l = LockLine(c, 1)
                        l:ClearAllPoints()
                        l:SetPoint("TOPLEFT", c.info, "BOTTOMLEFT", 0, -3)
                        l.text:SetText(low and ("Next at level %d: %s%s"):format(low, table.concat(names, ", ", 1, math.min(2, #names)),
                            more > 0 and (" |cff9d9d9d+%d more|r"):format(more) or "") or ("%d locked quests"):format(#a.locks))
                        l:Show()
                        shown = 1
                    else
                    shown = math.min(#a.locks, 4)
                    for i = 1, shown do
                        local lk = a.locks[i]
                        local l = LockLine(c, i)
                        l:ClearAllPoints()
                        l:SetPoint("TOPLEFT", c.info, "BOTTOMLEFT", 0, -3 - (i - 1) * 14)
                        if lk.run then
                            l.text:SetText(("%s - needs a run of %s first"):format(lk.title, lk.run.name))
                        else
                            local diff = lk.level - (level or 0)
                            l.text:SetText(((lk.early and "%s - at level %d %s") or "%s - needs level %d %s"):format(lk.title, lk.level,
                                diff > 0 and ("|cff9d9d9d(%d more)|r"):format(diff) or ""))
                        end
                        l:Show()
                    end
                    if #a.locks > shown then
                        local l = LockLine(c, shown + 1)
                        l:ClearAllPoints()
                        l:SetPoint("TOPLEFT", c.info, "BOTTOMLEFT", 0, -3 - shown * 14)
                        l.text:SetText(("+%d more locked quests"):format(#a.locks - shown))
                        l:Show()
                        shown = shown + 1
                    end
                    end
                    for _, l in ipairs(toughLines[c] or {}) do l:Hide() end
                    if a.status ~= "done" then
                        for i, tq in ipairs(a.tough or {}) do
                            local l = ToughLine(c, i)
                            l:ClearAllPoints()
                            l:SetPoint("TOPLEFT", c.info, "BOTTOMLEFT", 0, -3 - shown * 14)
                            l.text:SetText(tq.included and ("%s - very hard, included"):format(tq.title)
                                or ("%s - very hard, left out"):format(tq.title))
                            l.btn.quest, l.btn.title = tq.quest, tq.title
                            l.btn.t:SetText(tq.included and "Leave out" or "Include")
                            l:Show()
                            shown = shown + 1
                        end
                    end
                    -- (an extra's card has more lines of info: reward, how long)
                    local more = math.max(0, (c.info:GetStringHeight() or 14) - 28)
                        + ((d.extra and c.badges:IsShown()) and 14 or 0)
                    local hgt = 56 + more + shown * 14
                    c:SetSize(W - 38, hgt)
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", 0, -y)
                    P.Paint(c)
                    c:Show()
                    y = y + hgt + 6
                end
            end
            y = y + 4
        end
    end
    child:SetHeight(math.max(10, y))
    frame.sbar.Update()

    -- footer
    local names = {}
    for _, d in ipairs(ns.Planner.Selected()) do names[#names + 1] = d.name end
    if #names == 0 then
        selText:SetText("|cff9d9d9dNo dungeon selected.|r")
        startBtn:Disable(); startBtn:SetAlpha(0.4)
    else
        selText:SetText("Selected: " .. UI.Hex(C.goldL) .. table.concat(names, ", ") .. "|r")
        startBtn:Enable(); startBtn:SetAlpha(1)
    end
end

function P._cardsForTest() return cards end

function P:Toggle()
    if not frame then Build() end
    frame:SetShown(not frame:IsShown())
end

function P:Show()
    if not frame then Build() end
    frame:Show()
end

function P:Init()
    Build()
    -- open again after /reload or login if it was open
    if ns.cdb.pickerShown then C_Timer.After(1, function() frame:Show() end) end
end

-- "Zul'Farrak: also get the Mallet of Zul'Farrak?" - once per character
function P.AskOption(key, ask)
    ns.cdb.optionAsked = ns.cdb.optionAsked or {}
    if ns.cdb.optionAsked[key] or not StaticPopupDialogs or not StaticPopup_Show then return end
    -- (you have it already: nothing to ask)
    if ask.haveItem and ns.Quests.HasItem(ask.haveItem) then ns.cdb.optionAsked[key] = true return end
    StaticPopupDialogs.DUNGEONREADY_OPTION = {
        text = "%s", button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(_, data)
            ns.cdb.includeQuest[data.quest] = true
            ns.Planner:Replan(); ns.RequestUpdate(0)
        end,
        OnCancel = function(_, data) ns.cdb.includeQuest[data.quest] = nil end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    ns.cdb.optionAsked[key] = true
    StaticPopup_Show("DUNGEONREADY_OPTION", ask.text, nil, { quest = ask.quest })
end

-- a dungeon chosen before its question existed (or before a /reload): ask
-- once, a moment after you log in, out of combat
function P.AskPending()
    if InCombatLockdown and InCombatLockdown() then return end
    ns.cdb.optionAsked = ns.cdb.optionAsked or {}
    for key, ask in pairs(ns.OPTION_ASK or {}) do
        if ns.cdb.selected[key] and not ns.cdb.optionAsked[key] then P.AskOption(key, ask) return end
    end
end
