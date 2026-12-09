local _, ns = ...
local GD = {}
ns.Guide = GD
ns:RegisterModule(GD)
local UI, G, T, Q, PL = ns.UI, ns.Geo, ns.Travel, ns.Quests, ns.Planner
local C = UI.C

----------------------------------------------------------------------
-- Guide window: the current step, how to get there, what comes next.
----------------------------------------------------------------------
local W = 360
local TOP = 76       -- where the step content starts (below header, banner and bar)
local COLLAPSED = 38 -- height of the header bar alone
local frame, bar, prog
local cur = {}       -- widgets of the current step
local legRows, nextRows, warnRows, wayRows, grpRows, shopRows = {}, {}, {}, {}, {}, {}
local current, legs, legsFrom, lastStepUid

local function StepParts(e)
    local d = e.dungeon
    local title = e.quest and e.quest > 0 and ns.QuestTitle(e.quest, d) or nil
    local npc = e.npcKey and ns.NPCS[e.npcKey]
    local npcName = npc and npc.name
    if e.type == "enter" then
        if e.run == 2 then
            return ("Enter %s%s|r again"):format(UI.Hex(C.goldL), d.name), "A quest you got after the first run sends you back in."
        end
        return ("Enter %s%s|r"):format(UI.Hex(C.goldL), d.name), "Every quest you can take is collected - time to run it!"
    elseif e.type == "accept" then
        local note = e.quest and ns.QUEST_NOTES and ns.QUEST_NOTES[e.quest]
        return ("Accept %s%s|r"):format(UI.Hex(C.goldL), title or "?"),
            (e.text or (npcName and ("from " .. npcName)) or "") .. (note and ("\n|cffffb84d! " .. note.text .. "|r") or "")
    elseif e.type == "turnin" then
        return ("Turn in %s%s|r"):format(UI.Hex(C.goldL), title or "?"),
            e.text or (npcName and ("to " .. npcName)) or ""
    elseif e.type == "talk" then
        return ("Talk to %s%s|r"):format(UI.Hex(C.goldL), npcName or "?"), e.text or title or ""
    else
        local sub = e.text or ""
        local note = e.quest and ns.QUEST_NOTES and ns.QUEST_NOTES[e.quest]
        if note then sub = sub .. "\n|cffffb84d! " .. note.text .. "|r" end
        if e.spots then
            sub = sub .. ("\n|cff9d9d9dSpread over %d spots: the arrow takes you to the nearest one you have not checked%s.|r")
                :format(#e.spots, QuestieLoader and " (Questie shows them on the minimap)" or "")
        end
        return ("%s%s|r"):format(UI.Hex(C.goldL), title or "Objective"), sub
    end
end

local TargetPos, Progress -- defined below

local function Where(e)
    if e.trade then return nil end -- bought: no place to go to
    if e.place then return e.place end
    if e.inside then return nil end
end

-- open objectives (quest in your log, not done yet, out in the world) that
-- are near you or near the way to the current step
local WAY_NEAR, WAY_PATH = 300, 200 -- yards
local function SegDist(p, a, b)
    local vx, vy = b.wx - a.wx, b.wy - a.wy
    local len2 = vx * vx + vy * vy
    if len2 == 0 then return G.Dist(p, a) end
    local t = ((p.wx - a.wx) * vx + (p.wy - a.wy) * vy) / len2
    if t < 0 or t > 1 then return math.huge end
    local cx, cy = a.wx + t * vx, a.wy + t * vy
    return math.sqrt((p.wx - cx) ^ 2 + (p.wy - cy) ^ 2)
end
local function OnTheWay(e, target)
    local me = G.PlayerPos()
    if not (me and e) then return {} end
    local out, seen = {}, {}
    for _, n in ipairs(PL.route or {}) do
        if n ~= e and n.type == "do" and not n.inside and n.quest and not seen[n.uid]
            and Q.State(n.quest, n.dungeon) == 1 and not PL.EntryDone(n) then
            local pts = {}
            if n.map then
                for _, sp in ipairs(n.area or n.spots or {}) do pts[#pts + 1] = G.Pos({ map = n.map, x = sp[1], y = sp[2] }) end
            end
            local w = Where(n)
            if w then pts[#pts + 1] = G.Pos(w) end
            local best
            for _, p in pairs(pts) do
                if p and p.cont == me.cont then
                    local d = G.Dist(me, p)
                    local near = d <= WAY_NEAR or (target and target.cont == me.cont and SegDist(p, me, target) <= WAY_PATH)
                    if near and (not best or d < best) then best = d end
                end
            end
            local _, finished = GD.Progress and GD.Progress(n)
            if best and not finished then
                seen[n.uid] = true
                out[#out + 1] = { e = n, d = best }
            end
        elseif n ~= e and n.type == "turnin" and not n.inside and n.quest and not seen[n.uid]
            and Q.State(n.quest, n.dungeon) == 2 then
            -- ready to turn in, and the NPC is right here: hand it in now
            local w = Where(n)
            local p = w and G.Pos(w)
            local d = p and p.cont == me.cont and G.Dist(me, p)
            if d and d <= WAY_NEAR then
                seen[n.uid] = true
                out[#out + 1] = { e = n, d = d, turnin = true }
            end
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    while #out > 3 do table.remove(out) end
    return out
end

local function Row(pool, parent, i, iconSize)
    local r = pool[i]
    if r then return r end
    r = CreateFrame("Frame", nil, parent)
    r:SetSize(W - 28, 16)
    r.icon = UI.Icon(r, iconSize or 13)
    r.icon:SetPoint("TOPLEFT", 0, -1)
    r.text = UI.Text(r, 11, C.text)
    r.text:SetPoint("TOPLEFT", (iconSize or 13) + 6, 0)
    r.text:SetWidth(W - 28 - (iconSize or 13) - 50)
    r.right = UI.Text(r, 10, C.dim)
    r.right:SetPoint("TOPRIGHT", 0, 0)
    r.right:SetJustifyH("RIGHT")
    pool[i] = r
    return r
end

local function Build()
    frame = UI.Window("DungeonReadyGuide", W, 300, "Dungeon Ready", true)
    frame:SetFrameStrata("LOW")
    frame.close:SetScript("OnClick", function() GD:Close() end)
    -- closed any other way (Escape): same as the close button
    frame:HookScript("OnHide", function()
        if GD.ready and not GD.softHide and not ns.loggingOut and ns.cdb.guideShown then GD:Close() end
    end)

    -- header: the dungeon(s) you are preparing, big; controls on the right
    frame.title:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
    frame.title:SetWidth(W - 40 - 150)
    frame.title:SetWordWrap(false)

    local function HeadButton(text, w, tip, onClick)
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(w, 18)
        b.t = UI.Text(b, text:len() > 1 and 11 or 15, C.dim)
        b.t:SetPoint("CENTER", 0, text:len() > 1 and 0 or 1)
        b.t:SetJustifyH("CENTER")
        b.t:SetText(text)
        b:SetScript("OnEnter", function(self)
            self.t:SetTextColor(C.goldL[1], C.goldL[2], C.goldL[3])
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(tip, 1, 1, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            self.t:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick", onClick)
        return b
    end
    frame.min = UI.HeadButton(frame, "-", "Minimize / expand", function() GD:SetCollapsed(not ns.cdb.collapsed) end)
    frame.min:SetPoint("RIGHT", frame.close, "LEFT", -6, 0)
    frame.pick = UI.Button(frame, "Dungeons", 70, 18, function() ns.Picker:Show() end)
    frame.pick.tip = "Choose other dungeons"
    frame.gear = UI.GearButton(frame)
    frame.gear:SetPoint("RIGHT", frame.min, "LEFT", -6, 0)
    frame.pick:SetPoint("RIGHT", frame.gear, "LEFT", -6, 0)

    -- banner under the header: what we are collecting for, and how far
    frame.dIcon = frame:CreateTexture(nil, "ARTWORK")
    frame.dIcon:SetSize(22, 22)
    frame.dIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.dIcon:SetPoint("TOPLEFT", 14, -42)
    frame.banner = UI.Text(frame, 11, C.text)
    frame.banner:SetPoint("LEFT", frame.dIcon, "RIGHT", 8, 0)
    frame.banner:SetWidth(W - 130)
    frame.banner:SetWordWrap(false)

    prog = UI.Text(frame, 12, C.goldL)
    prog:SetPoint("TOPRIGHT", -14, -47)
    prog:SetJustifyH("RIGHT")

    bar = UI.Bar(frame, 6)
    bar:SetPoint("TOPLEFT", 12, -(TOP - 10))
    bar:SetPoint("TOPRIGHT", -12, -(TOP - 10))

    -- current step
    cur.icon = UI.Icon(frame, 34)
    cur.icon:SetPoint("TOPLEFT", 14, -(TOP + 4))
    cur.title = UI.Text(frame, 13, C.text)
    cur.title:SetPoint("TOPLEFT", cur.icon, "TOPRIGHT", 10, 2)
    cur.title:SetWidth(W - 70)
    cur.sub = UI.Text(frame, 11, C.dim)
    cur.sub:SetPoint("TOPLEFT", cur.title, "BOTTOMLEFT", 0, -3)
    cur.sub:SetWidth(W - 70)
    cur.where = UI.Text(frame, 10, C.dim)
    cur.where:SetPoint("TOPLEFT", cur.sub, "BOTTOMLEFT", 0, -3)
    cur.where:SetWidth(W - 70)
    cur.obj = UI.Text(frame, 11, C.text)
    cur.obj:SetPoint("TOPLEFT", cur.where, "BOTTOMLEFT", 0, -4)
    cur.obj:SetWidth(W - 70)

    -- buttons
    local btns = CreateFrame("Frame", nil, frame)
    btns:SetSize(W - 24, 22)
    frame.btns = btns
    local b1 = UI.Button(btns, "<", 26, 20, function() GD:Back() end)
    b1.tip = "Go back one step"
    b1:SetPoint("LEFT")
    -- "Target": a secure macro button (/targetexact <NPC>), the only way an
    -- addon may target something - it needs your click. Parented to UIParent
    -- so hiding the guide in combat never touches a protected frame.
    local tb = CreateFrame("Button", "DungeonReadyTargetButton", UIParent, "SecureActionButtonTemplate")
    tb:SetSize(W - 24, 22)
    tb:SetFrameStrata("MEDIUM")
    tb:RegisterForClicks("AnyUp", "AnyDown")
    tb:SetAttribute("type", "macro")
    tb:SetAttribute("macrotext", "")
    tb.face = tb:CreateTexture(nil, "BACKGROUND")
    tb.face:SetTexture(ns.MEDIA .. "button")
    tb.face:SetAllPoints()
    tb.face:SetVertexColor(0.85, 0.85, 0.85)
    tb.icon = tb:CreateTexture(nil, "ARTWORK")
    tb.icon:SetTexture(ns.MEDIA .. "target_ring")
    tb.icon:SetSize(16, 16)
    tb.text = UI.Text(tb, 12, C.ready)
    tb.text:SetPoint("CENTER", 9, 0)
    tb.text:SetJustifyH("CENTER")
    tb.text:SetText("Target")
    tb.icon:SetPoint("RIGHT", tb.text, "LEFT", -6, 0)
    tb:SetScript("OnEnter", function(self)
        self.face:SetVertexColor(1.15, 1.1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.npcName and ("Target " .. self.npcName .. " and mark it with the green triangle (when close by)") or "No NPC for this step", 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tb:SetScript("OnLeave", function(self) self.face:SetVertexColor(0.85, 0.85, 0.85); GameTooltip:Hide() end)
    tb:Hide()
    frame.targetBtn = tb

    local b2 = UI.Button(btns, "Waypoint", 78, 20, function() GD:SetWaypoint(true) end)
    b2.tip = "Point the Dungeon Ready arrow at the next place to go"
    b2:SetPoint("LEFT", b1, "RIGHT", 4, 0)
    local b3 = UI.Button(btns, "Done", 60, 20, function() GD:MarkCurrent(true) end)
    b3.tip = "Mark this step as done (normally automatic)"
    b3:SetPoint("LEFT", b2, "RIGHT", 4, 0)
    local b4 = UI.Button(btns, "Skip quest", 78, 20, function() GD:SkipQuest() end)
    b4.tip = "Leave this whole quest out of the route"
    b4:SetPoint("LEFT", b3, "RIGHT", 4, 0)
    frame.b1 = b1

    -- sections
    frame.shopHead = UI.Text(frame, 11, C.goldL)
    frame.shopLine = UI.Divider(frame)
    frame.grpHead = UI.Text(frame, 11, C.gold)
    frame.grpHead:SetText("Your group")
    frame.grpLine = UI.Divider(frame)
    frame.travelHead = UI.Text(frame, 11, C.gold)
    frame.travelHead:SetText("Getting there")
    frame.travelLine = UI.Divider(frame)
    frame.tip = UI.Text(frame, 10, C.ready)
    frame.tip:SetWidth(W - 28)
    -- "On the way": open objectives you pass on the way to the current step
    frame.wayBg = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    frame.wayBg:SetColorTexture(0.18, 0.42, 0.18, 0.28)
    frame.wayEdge = frame:CreateTexture(nil, "BORDER")
    frame.wayEdge:SetColorTexture(0.45, 0.85, 0.45, 0.8)
    frame.wayEdge:SetWidth(2)
    frame.wayHead = UI.Text(frame, 11, C.ready)
    frame.wayHead:SetText("On the way - do these as you pass:")
    frame.nextHead = UI.Text(frame, 11, C.gold)
    frame.nextHead:SetText("Up next")
    frame.nextLine = UI.Divider(frame)
    frame.warnHead = UI.Text(frame, 11, C.almost)
    frame.warnLine = UI.Divider(frame)

    frame.kit = frame:CreateTexture(nil, "ARTWORK")
    frame.kit:SetTexture(ns.MEDIA .. "kit")
    frame.kit:SetSize(72, 72)
    frame.kit:SetPoint("TOPLEFT", 12, -(TOP - 2))
    frame.empty = UI.Text(frame, 12, C.dim)
    frame.empty:SetPoint("TOPLEFT", 92, -(TOP + 6))
    frame.empty:SetWidth(W - 108)

    -- live distance / leg progress
    local acc = 0
    frame:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 1 then return end
        acc = 0
        GD:Tick()
    end)
end

-- position of the anchor y (top-down layout helper)
local function Place(widget, y, x)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x or 12, -y)
end

-- the capital cities, where the auction houses are
local CITIES = { [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1458] = true, [1456] = true }
function GD.InCity()
    local me = G.PlayerPos()
    return me and CITIES[G.ZoneAt(me)] or false
end

-- things to buy for the quests in the route, not done yet
function GD.ShoppingList()
    local out, seen = {}, {}
    for _, e in ipairs(PL.route or {}) do
        if e.trade and not seen[e.uid] and not PL.EntryDone(e) then
            seen[e.uid] = true
            local what = (e.text or ""):match("^(.-):") or e.text or "?"
            local prog = GD.Progress and GD.Progress(e)
            local have = prog and prog:match("(%d+/%d+)")
            out[#out + 1] = { text = ("%s  |cff9d9d9d(%s)|r"):format(what, ns.QuestTitle(e.quest, e.dungeon)), right = have }
        end
    end
    return out
end

-- lines for "Your group": each member with Dungeon Ready, and what they need
function GD.GroupLines(e)
    local out = {}
    if not (ns.Comm and e) then return out end
    local with, without = ns.Comm.Members()
    if #with == 0 then return out end
    local green, orange, grey = "|cff73d973", "|cffffa040", "|cff9d9d9d"
    for _, w in ipairs(with) do
        local text, right
        if e.type == "enter" then
            local miss = {}
            for _, c in ipairs(PL.Checklist(e.dungeon)) do
                if not c.insideStart and ns.Comm.MemberState(w.m, c.quest) == 0 then
                    miss[#miss + 1] = ns.QuestTitle(c.quest, e.dungeon)
                end
            end
            if #miss == 0 then
                text, right = w.name, green .. "has every quest|r"
            else
                text = ("%s  %smissing: %s|r"):format(w.name, orange, table.concat(miss, ", "))
                right = orange .. #miss .. " missing|r"
            end
        elseif e.quest and e.quest > 0 then
            local st = ns.Comm.MemberState(w.m, e.quest)
            local mine = Q.State(e.quest, e.dungeon)
            if st == 3 then text, right = w.name, grey .. "has done it|r"
            elseif st == 2 then text, right = w.name, green .. "ready to turn in|r"
            elseif st == 1 then text, right = w.name, green .. "has it|r"
            elseif st == 0 and (mine == 1 or mine == 2) then
                text, right = w.name .. "  " .. grey .. "share it: quest log > Share|r", orange .. "needs it|r"
            elseif st == 0 then text, right = w.name, orange .. "needs it too|r"
            end
        end
        if text then out[#out + 1] = { text = text, right = right, icon = "do" } end
    end
    if #out > 0 and #without > 0 then
        out[#out + 1] = { text = grey .. table.concat(without, ", ") .. ": no Dungeon Ready|r", icon = "lock" }
    end
    return out
end

function GD:Layout()
    if not frame then return end
    local e, idx = PL.Current()
    current = e
    GD.NoteCurrent(e)
    local done, total = PL.Progress()
    prog:SetText(total > 0 and ("%d / %d"):format(done, total) or "")
    bar:SetValue(total > 0 and done / total or 0)

    -- header: the chosen dungeon(s)
    local sel = PL.Selected()
    local names = {}
    for _, d in ipairs(sel) do names[#names + 1] = d.name end
    local active = (e and e.dungeon) or sel[1]
    frame.title:SetText(#names > 0 and table.concat(names, " + ") or "Dungeon Ready")
    if active then
        frame.dIcon:SetTexture(active.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local what = e and e.inside and "In the dungeon" or (e and e.type == "enter" and "Ready to go in")
            or (e and e.phase == PL.AFTER and "Turning in") or "Collecting quests"
        frame.banner:SetText(("%s for %s%s|r  |cff9d9d9d(lvl %s)|r"):format(what, UI.Hex(C.goldL), active.name, active.levels or "?"))
    else
        frame.dIcon:SetTexture(nil)
        frame.banner:SetText("")
    end
    frame.min.t:SetText(ns.cdb.collapsed and "+" or "-")
    if ns.cdb.collapsed then
        if total > 0 then
            frame.title:SetText(frame.title:GetText() .. ("  |cff9d9d9d%d/%d|r"):format(done, total))
        end
        GD:ShowContent(false)
        frame:SetHeight(COLLAPSED)
        GD:UpdateTargetButton()
        return
    end
    GD:ShowContent(true)

    for _, r in ipairs(legRows) do r:Hide() end
    for _, r in ipairs(nextRows) do r:Hide() end
    for _, r in ipairs(warnRows) do r:Hide() end
    for _, r in ipairs(wayRows) do r:Hide() end
    for _, r in ipairs(grpRows) do r:Hide() end
    for _, r in ipairs(shopRows) do r:Hide() end
    frame.grpHead:Hide(); frame.grpLine:Hide()
    frame.shopHead:Hide(); frame.shopLine:Hide()
    frame.wayBg:Hide(); frame.wayEdge:Hide(); frame.wayHead:Hide()
    local showCur = e ~= nil
    for _, w in pairs(cur) do w:SetShown(showCur) end
    frame.btns:SetShown(showCur)
    frame.travelHead:Hide(); frame.travelLine:Hide(); frame.tip:Hide()
    frame.nextHead:Hide(); frame.nextLine:Hide()
    frame.warnHead:Hide(); frame.warnLine:Hide()

    local y
    frame.kit:SetShown(not e)
    if not e then
        frame.empty:Show()
        if #PL.Selected() == 0 then
            frame.empty:SetText("No dungeon chosen.\nType |cffe8b04a/dr|r or click the minimap button to pick one.")
        elseif total > 0 then
            frame.empty:SetText("|cff73d973All done!|r Every quest for your dungeons is finished.\nPick new dungeons with |cffe8b04a/dr|r.")
        else
            frame.empty:SetText("Nothing to do for the chosen dungeons at your level.")
        end
        y = TOP - 4 + math.max(76, frame.empty:GetStringHeight() + 12)
    else
        frame.empty:Hide()
        local kind = e.type == "enter" and "enter" or e.type
        UI.SetIcon(cur.icon, kind)
        local title, sub = StepParts(e)
        cur.title:SetText(title)
        cur.sub:SetText(sub or "")
        local p = Where(e)
        local tag = (#sel > 1 and e.dungeon) and ("|cff9d9d9d[" .. e.dungeon.name .. "]|r  ") or ""
        if e.trade then
            cur.where:SetText(tag .. "Any city: auction house, or a friend")
        elseif p then
            cur.where:SetText(tag .. ("%s  %s"):format(G.ZoneName(p.map), G.Coords(p)))
        elseif e.inside then
            cur.where:SetText(tag .. "Inside the dungeon")
        else
            cur.where:SetText(tag)
        end
        -- quest objectives from the log
        local objText = ""
        if e.type == "do" and e.quest then
            local objs = Q.Objectives(e.quest)
            if objs and #objs > 0 then
                local lines = {}
                for _, o in ipairs(objs) do
                    lines[#lines + 1] = (o.done and "|cff73d973" or "|cffd9d9d9") .. "• " .. o.text .. "|r"
                end
                objText = table.concat(lines, "\n")
            end
        end
        -- going in: what you carry and what is still missing
        if e.type == "enter" then
            local lines = {}
            for _, c in ipairs(PL.Checklist(e.dungeon)) do
                if c.have then
                    lines[#lines + 1] = "|cff73d973+ " .. ns.QuestTitle(c.quest, e.dungeon) .. "|r"
                elseif c.insideStart then
                    lines[#lines + 1] = "|cff9d9d9d  " .. ns.QuestTitle(c.quest, e.dungeon) .. " (starts inside)|r"
                else
                    lines[#lines + 1] = ("|cffff6060- %s|r |cff9d9d9d(%s)|r"):format(ns.QuestTitle(c.quest, e.dungeon), c.npc or "?")
                end
            end
            objText = table.concat(lines, "\n")
        end
        cur.obj:SetText(objText)
        y = TOP + 2 + math.max(34, cur.title:GetStringHeight() + cur.sub:GetStringHeight() + cur.where:GetStringHeight()
            + (objText ~= "" and cur.obj:GetStringHeight() + 4 or 0) + 8)
        -- its own wide "Target <NPC>" line, then the buttons
        frame.targetY = y
        y = y + 28
        Place(frame.btns, y)
        y = y + 32

        -- your group: who has this quest, who still needs it
        local lines = GD.GroupLines(e)
        if #lines > 0 then
            Place(frame.grpHead, y)
            frame.grpHead:Show()
            frame.grpLine:ClearAllPoints()
            frame.grpLine:SetPoint("TOPLEFT", 12, -(y + 14))
            frame.grpLine:SetPoint("TOPRIGHT", -12, -(y + 14))
            frame.grpLine:Show()
            y = y + 22
            for i, l in ipairs(lines) do
                local r = Row(grpRows, frame, i, 12)
                UI.SetIcon(r.icon, l.icon or "do")
                r.text:SetText(l.text)
                r.right:SetText(l.right or "")
                r.text:SetWidth(W - 36 - 18 - 70)
                local h = math.max(16, r.text:GetStringHeight())
                r:SetHeight(h)
                Place(r, y)
                r:Show()
                y = y + h + 1
            end
            y = y + 6
        end

        -- shopping list: things you buy, while you are in a city
        local shop = GD.ShoppingList()
        if #shop > 0 and (GD.InCity() or e.trade) then
            Place(frame.shopHead, y)
            frame.shopHead:SetText("Shopping list - buy before you leave town")
            frame.shopHead:Show()
            frame.shopLine:ClearAllPoints()
            frame.shopLine:SetPoint("TOPLEFT", 12, -(y + 14))
            frame.shopLine:SetPoint("TOPRIGHT", -12, -(y + 14))
            frame.shopLine:Show()
            y = y + 22
            for i, it in ipairs(shop) do
                local r = Row(shopRows, frame, i, 12)
                UI.SetIcon(r.icon, "do")
                r.text:SetText(it.text)
                r.right:SetText(it.right or "")
                r.text:SetWidth(W - 36 - 18 - 60)
                local h = math.max(16, r.text:GetStringHeight())
                r:SetHeight(h)
                Place(r, y)
                r:Show()
                y = y + h + 1
            end
            y = y + 6
        end

        -- on the way
        if not e.inside and ns.db.onTheWay then
            local tpos = TargetPos(e)
            local way = OnTheWay(e, tpos)
            GD.wayFrom = G.PlayerPos()
            if #way > 0 then
                local top = y
                frame.wayHead:ClearAllPoints()
                frame.wayHead:SetPoint("TOPLEFT", 20, -(y + 4))
                frame.wayHead:Show()
                y = y + 20
                for i, w in ipairs(way) do
                    local r = Row(wayRows, frame, i, 12)
                    UI.SetIcon(r.icon, "do")
                    local prog = GD.Progress and GD.Progress(w.e)
                    if w.turnin then
                        UI.SetIcon(r.icon, "turnin")
                        local npc = w.e.npcKey and ns.NPCS[w.e.npcKey]
                        r.text:SetText(("Turn in %s|cff9d9d9d: %s|r"):format(ns.QuestTitle(w.e.quest, w.e.dungeon), npc and npc.name or "ready"))
                    else
                        r.text:SetText(("%s|cff9d9d9d: %s|r"):format(ns.QuestTitle(w.e.quest, w.e.dungeon), prog or w.e.text or ""))
                    end
                    r.right:SetText(w.d < 60 and "|cff73d973here|r" or ("%d yd"):format(w.d))
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", 20, -y)
                    r:SetWidth(W - 36)
                    r.text:SetWidth(W - 36 - 18 - 50)
                    local h = math.max(16, r.text:GetStringHeight())
                    r:SetHeight(h)
                    r:Show()
                    y = y + h + 3
                end
                y = y + 6
                frame.wayBg:ClearAllPoints()
                frame.wayBg:SetPoint("TOPLEFT", 12, -top)
                frame.wayBg:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -12, -y)
                frame.wayBg:Show()
                frame.wayEdge:ClearAllPoints()
                frame.wayEdge:SetPoint("TOPLEFT", 12, -top)
                frame.wayEdge:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 12, -y)
                frame.wayEdge:Show()
                y = y + 8
            end
        end

        -- travel
        if legs and #legs > 0 then
            Place(frame.travelHead, y)
            frame.travelHead:Show()
            local total = 0
            for _, l in ipairs(legs) do total = total + l.seconds end
            frame.travelHead:SetText(("Getting there  |cff9d9d9d~%s|r"):format(T.Duration(total)))
            frame.travelLine:ClearAllPoints()
            frame.travelLine:SetPoint("TOPLEFT", 12, -(y + 14))
            frame.travelLine:SetPoint("TOPRIGHT", -12, -(y + 14))
            frame.travelLine:Show()
            y = y + 22
            for i, l in ipairs(legs) do
                local r = Row(legRows, frame, i, 14)
                UI.SetIcon(r.icon, l.kind == "walk" and "walk" or l.kind)
                r.text:SetText(T.LegText(l))
                r.right:SetText(T.Duration(l.seconds))
                r:SetHeight(math.max(16, r.text:GetStringHeight() + 3))
                Place(r, y)
                r:Show()
                y = y + r:GetHeight() + 2
            end
            if frame.tipText then
                Place(frame.tip, y + 2)
                frame.tip:SetText(frame.tipText)
                frame.tip:Show()
                y = y + frame.tip:GetStringHeight() + 6
            end
            y = y + 6
        elseif e.inside then
            -- nothing to travel: inside the dungeon
        end

        -- next steps
        local shown = 0
        for i = idx + 1, #PL.route do
            if shown >= (ns.db.upNext or 4) then break end
            local n = PL.route[i]
            if not PL.EntryDone(n) then
                if shown == 0 then
                    Place(frame.nextHead, y)
                    frame.nextHead:Show()
                    frame.nextLine:ClearAllPoints()
                    frame.nextLine:SetPoint("TOPLEFT", 12, -(y + 14))
                    frame.nextLine:SetPoint("TOPRIGHT", -12, -(y + 14))
                    frame.nextLine:Show()
                    y = y + 22
                end
                shown = shown + 1
                local r = Row(nextRows, frame, shown, 12)
                UI.SetIcon(r.icon, n.type == "enter" and "enter" or n.type)
                local t = StepParts(n)
                r.text:SetText(t)
                local np = Where(n)
                r.right:SetText(np and G.ZoneName(np.map) or (n.inside and "dungeon" or ""))
                local h = math.max(16, r.text:GetStringHeight())
                r:SetHeight(h)
                Place(r, y)
                r:Show()
                y = y + h + 1
            end
        end
        y = y + 4
    end

    -- level warnings
    local warns = PL.warnings or {}
    if #warns > 0 then
        Place(frame.warnHead, y + 2)
        frame.warnHead:SetText(("Locked for now (%d)"):format(#warns))
        frame.warnHead:Show()
        frame.warnLine:ClearAllPoints()
        frame.warnLine:SetPoint("TOPLEFT", 12, -(y + 16))
        frame.warnLine:SetPoint("TOPRIGHT", -12, -(y + 16))
        frame.warnLine:Show()
        y = y + 24
        local level = UnitLevel("player") or 0
        for i, w in ipairs(warns) do
            if i > 4 then break end
            local r = Row(warnRows, frame, i, 12)
            UI.SetIcon(r.icon, "lock")
            r.text:SetText(("%s |cff9d9d9d(%s)|r"):format(ns.QuestTitle(w.quest, w.dungeon), w.dungeon.name))
            if w.run then
                r.right:SetText(("run %s first"):format(w.run.name))
            else
                r.right:SetText(("lvl %d |cff9d9d9d+%d|r"):format(w.level, math.max(0, w.level - level)))
            end
            local h = math.max(16, r.text:GetStringHeight())
            r:SetHeight(h)
            Place(r, y)
            r:Show()
            y = y + h + 1
        end
        y = y + 4
    end
    frame:SetHeight(y + 10)
    GD:UpdateTargetButton()
end

----------------------------------------------------------------------
-- Travel legs: recomputed when the step changes or you moved a lot
----------------------------------------------------------------------
-- Way points on the way to a place you cannot walk straight to: a quest
-- giver down in a tunnel under a city, say. Set with /dr via, in order;
-- the arrow takes you through them one by one.
local VIA_REACH = 5    -- yards: a way point is reached (small: tunnels, floors on top of each other)
local VIA_RESET = 500  -- yards: far from all of it again, start over
local VIA_SHARE = 40   -- yards: ways set for one target serve others this close (the same tunnel)
local VIA_JOIN = 12    -- yards: standing this close to a point half way along, you join the way there
local viaStep = {}     -- [route key] = how many way points are behind you
local viaActive = {}   -- [target key] = the route key you are following

-- A target can have several ways to it, each from its own start (from the top
-- of the city, from the quest giver next door...). Keys: "map:x:y" for the
-- first, "map:x:y#2", "#3"... for the others. You follow the one that starts
-- nearest to you.
function GD.ViaKey(p) return p and p.map and p.x and ("%d:%.1f:%.1f"):format(p.map, p.x, p.y) end
local function BaseKey(key) return key and key:match("^([^#]+)") end
local function KeyPos(key)
    local m, x, y = (key or ""):match("^(%d+):([%d%.]+):([%d%.]+)")
    return m and G.Pos({ map = tonumber(m), x = tonumber(x), y = tonumber(y) })
end
local function RoutesOf(base, src)
    local out = {}
    for k, l in pairs(src or {}) do
        if BaseKey(k) == base and #l > 0 then out[#out + 1] = { key = k, list = l } end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

-- the ways to a place: its own (yours, else the built-in ones), else a
-- neighbour's in the same tunnel
function GD.Routes(p)
    local base = GD.ViaKey(p)
    if not base then return {} end
    local db = ns.db.vias or {}
    local mine = RoutesOf(base, db)
    if #mine > 0 then return mine end
    if db[base] and #db[base] == 0 then return {} end -- cleared on purpose: no borrowed way
    local seed = RoutesOf(base, ns.VIAS)
    if #seed > 0 then return seed end
    local pos = G.Pos(p)
    if not pos then return {} end
    local bestBase, bd
    for _, src in ipairs({ db, ns.VIAS or {} }) do
        for k, l in pairs(src) do
            local kp = #l > 0 and KeyPos(k)
            local d = kp and G.Dist(kp, pos)
            if d and d <= VIA_SHARE and (not bd or d < bd) then bestBase, bd = BaseKey(k), d end
        end
    end
    if not bestBase then return {} end
    local r = RoutesOf(bestBase, db)
    return #r > 0 and r or RoutesOf(bestBase, ns.VIAS)
end
function GD.Vias(p) local r = GD.Routes(p)[1]; if r then return r.list, r.key end end

local function ViaTarget(p)
    local routes = GD.Routes(p)
    if #routes == 0 then return end
    local me = G.PlayerPos()
    if not me then return end
    local base = GD.ViaKey(p)
    local goal = G.Pos(p)
    -- keep following the way you are on, unless you have left it all behind
    local route
    for _, r in ipairs(routes) do if r.key == viaActive[base] then route = r end end
    if route then
        local first = G.Pos(route.list[1])
        local n = viaStep[route.key] or 0
        if first and goal and G.Dist(me, first) > VIA_RESET and G.Dist(me, goal) > VIA_RESET then route = nil end
        if route and n == 0 then route = nil end -- not started: pick again below
    end
    if not route then
        -- the way that starts nearest to you...
        local bd
        for _, r in ipairs(routes) do
            local f = G.Pos(r.list[1])
            local d = f and G.Dist(me, f)
            if d and (not bd or d < bd) then route, bd = r, d end
        end
        if not route then return end
        -- ...unless you stand right at a point further along one: join it there
        -- (coming from the quest giver half way down, say)
        local jd, jr, ji
        for _, r in ipairs(routes) do
            for i = 2, #r.list do
                local v = G.Pos(r.list[i])
                local d = v and G.Dist(me, v)
                if d and d <= VIA_JOIN and d < bd and (not jd or d < jd) then jd, jr, ji = d, r, i end
            end
        end
        if jr then
            route = jr
            viaStep[jr.key] = ji - 1
        end
        viaActive[base] = route.key
    end
    local list, key = route.list, route.key
    local n = viaStep[key] or 0
    while n < #list do
        local v = G.Pos(list[n + 1])
        if v and G.Dist(me, v) <= VIA_REACH then n = n + 1 else break end
    end
    if n ~= (viaStep[key] or 0) then
        viaStep[key] = n
        GD.dirtyLegs = true
        ns.RequestUpdate(0)
    end
    if n >= #list then return end
    local v = list[n + 1]
    return G.Pos(v), { map = v.map, x = v.x, y = v.y, via = true,
        name = ("Way to %s (%d/%d)"):format(p.name or "the target", n + 1, #list) }
end

function GD.TargetPosForTest(e) return TargetPos(e) end
function GD.ResetVias() wipe(viaStep); wipe(viaActive) end

-- /dr via        save where you stand as the next way point
-- /dr via new    start another way to the same target (from somewhere else)
-- /dr via undo   drop the last way point     /dr via clear   drop every way
function GD.MarkVia(arg)
    local p = current and Where(current)
    local base = GD.ViaKey(p)
    if not base then ns.Print("this step has no place to find a way to.") return end
    ns.db.vias = ns.db.vias or {}
    ns.db.viaEdit = ns.db.viaEdit or {}
    local name = p.name or "the target"
    if arg == "clear" then
        for k in pairs(ns.db.vias) do if BaseKey(k) == base then ns.db.vias[k] = nil end end
        ns.db.vias[base] = {}
        ns.db.viaEdit[base] = nil
        viaActive[base] = nil
        ns.Print("all ways to %s removed.", name)
        GD.dirtyLegs = true; ns.RequestUpdate(0)
        return
    end
    if arg == "new" then
        local key = base
        if ns.db.vias[base] and #ns.db.vias[base] > 0 then
            local i = 2
            while ns.db.vias[base .. "#" .. i] and #ns.db.vias[base .. "#" .. i] > 0 do i = i + 1 end
            key = base .. "#" .. i
        end
        ns.db.vias[key] = {}
        ns.db.viaEdit[base] = key
        local count = 0
        for k, l in pairs(ns.db.vias) do if BaseKey(k) == base and #l > 0 then count = count + 1 end end
        ns.Print("way %d to %s: go to where it starts and type /dr via, then again at every turn.", count + 1, name)
        return
    end
    local key = ns.db.viaEdit[base] or base
    local list = ns.db.vias[key]
    if not list then
        -- a first way: start from the one this target already uses (built in,
        -- or a neighbour's in the same tunnel, or the nearest you have set), so
        -- yours carries on from there
        list = {}
        local r = GD.Routes(p)[1]
        local src = r and r.list
        local pp = G.Pos(p)
        if not src and pp then
            local bd
            for k, l in pairs(ns.db.vias) do
                local kp = #l > 0 and KeyPos(k)
                local d = kp and G.Dist(kp, pp)
                if d and d <= 250 and (not bd or d < bd) then src, bd = l, d end
            end
        end
        for _, v in ipairs(src or {}) do list[#list + 1] = { map = v.map, x = v.x, y = v.y } end
        ns.db.vias[key] = list
    end
    if arg == "undo" then
        table.remove(list)
        ns.Print("last way point to %s removed (%d left).", name, #list)
    else
        local me = G.PlayerPos()
        local zone = me and G.ZoneAt(me)
        local x, y
        if zone then x, y = G.MapPos(me, zone) end
        if not (x and y) then ns.Print("could not read where you are.") return end
        list[#list + 1] = { map = zone, x = x, y = y }
        viaStep[key] = #list -- you stand on it
        viaActive[base] = key
        ns.Print("way point %d to %s saved (%s %.1f, %.1f). Walk on and type /dr via again where the way turns.",
            #list, name, G.ZoneName(zone) or "?", x, y)
        if ns.Comm then ns.Comm.ShareNew("via", list, key) end
    end
    GD.dirtyLegs = true
    ns.RequestUpdate(0)
end

function TargetPos(e)
    local p = Where(e)
    if p then
        local vp, vplace = ViaTarget(p)
        if vp then return vp, vplace end
        return G.Pos(p), p
    end
    if e.inside and ns.Entrance(e.dungeon) and not PL.CurrentInstance() then
        local en = ns.Entrance(e.dungeon)
        return G.Pos(en), { map = en.map, x = en.x, y = en.y, cave = en.cave, name = e.dungeon.name .. " entrance" }
    end
end

-- Target button: macro text and visibility (out of combat only; in combat
-- it is only faded, protected frames cannot be hidden then)
local pendingTarget
function GD:UpdateTargetButton()
    local tb = frame and frame.targetBtn
    if not tb then return end
    local show = frame:IsShown() and not ns.cdb.collapsed and current ~= nil and frame.btns:IsShown()
    -- the macro follows the step even when the button is hidden (key binding)
    local npc = current and ns.Marker and ns.Marker.WantedNpc()
    if InCombatLockdown() then
        tb:SetAlpha(show and 1 or 0)
        pendingTarget = true
        return
    end
    pendingTarget = nil
    -- placed on the screen where the guide's line is, but not anchored to the
    -- guide: a secure button anchored to it would make the guide itself
    -- protected, and then it could not be shown or hidden in combat
    tb:ClearAllPoints()
    tb:SetScale(frame:GetScale())
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        tb:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + 12, top - (frame.targetY or TOP))
    end
    tb:SetAlpha(1)
    tb.npcName = npc and npc.name or nil
    -- target, then the green triangle: the game only takes a raid marker from
    -- a real click, so it is set by this macro (/tm), not by the addon code
    tb:SetAttribute("macrotext", npc and ("/targetexact " .. npc.name .. "\n/tm " .. (ns.db.raidMarker or 4) .. "\n/run UIErrorsFrame:Clear()") or "")
    tb.npc = npc
    GD:TargetRange()
    tb:SetShown(show and true or false)
end

-- Target button text: green when the NPC should be in reach, else how far
local REACH = 35 -- yards
local AREA_REACH = 250 -- yards: in the area where these mobs live
function GD:TargetRange()
    local tb = frame and frame.targetBtn
    if not tb then return end
    local npc = tb.npc
    if type(npc) ~= "table" then
        tb.text:SetText("No NPC to target for this step")
        tb.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
        tb.icon:SetDesaturated(true)
        return
    end
    local me = G.PlayerPos()
    local p = npc.map and npc.x and G.Pos(npc)
    local reach = REACH
    if not p and current then
        -- mobs found in many places: how far is the area of this step?
        p = TargetPos(current)
        reach = AREA_REACH
    end
    local d = me and p and G.Dist(me, p)
    if not d and PL.CurrentInstance() then d = 0 end -- in the dungeon: it is in here
    if not d or d == math.huge or d > reach then
        local away = d and d ~= math.huge and ("  |cff9d9d9d(%d yd away)|r"):format(d) or ""
        tb.text:SetText(("Target %s%s"):format(npc.name, away))
        tb.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
        tb.icon:SetDesaturated(true)
    else
        tb.text:SetText("Target " .. npc.name)
        tb.text:SetTextColor(C.ready[1], C.ready[2], C.ready[3])
        tb.icon:SetDesaturated(false)
    end
end

function GD.Legs() return legs end

function GD:ComputeLegs(force)
    local e = current
    if not e then legs = nil return end
    local me = G.PlayerPos()
    local target, place = TargetPos(e)
    if not (me and target) then legs = nil; frame.tipText = nil; return end
    -- on a flight: the flight master is behind you. Keep the plan from the
    -- flight on, and point at what comes after landing
    local onTaxi = UnitOnTaxi and UnitOnTaxi("player") or false
    if onTaxi ~= GD.wasOnTaxi then GD.wasOnTaxi = onTaxi; GD.dirtyLegs = true end
    if onTaxi then
        if not GD.dirtyLegs then return end
        GD.dirtyLegs = nil
        local kept
        for i, l in ipairs(legs or {}) do
            if l.kind == "fly" then
                kept = {}
                for k = i, #legs do kept[#kept + 1] = legs[k] end
                kept[1].onBoard = true
                break
            end
        end
        legs = kept -- no flight in the plan (another flight): the target itself
        legsFrom, lastStepUid = nil, e.uid
        return
    end
    -- recompute after 150 yards, on another map (a cave, a zone), or at the end of the first leg
    local l1 = legs and legs[1] and legs[1].to
    local atLeg = l1 and G.Dist(me, l1) < ((l1.isPass and 60) or (l1.isCave and 40) or 30)
    if not force and not GD.dirtyLegs and legsFrom and lastStepUid == e.uid and G.Dist(me, legsFrom) < 150
        and me.map == legsFrom.map and not atLeg then return end
    GD.dirtyLegs = nil
    legsFrom, lastStepUid = me, e.uid
    local npc = e.npcKey and ns.NPCS[e.npcKey]
    local name = place.name or (npc and npc.name) or (e.type == "enter" and e.dungeon.name) or "the objective"
    legs = T.Route(me, target, name)
    -- a flight master near the target that you do not have yet
    frame.tipText = nil
    local fp, dist = T.FlightsLearned() and T.UnknownFlightNear(target, 500)
    if not T.FlightsLearned() then
        frame.tipText = "Tip: talk to any flight master and open the flight map once, so Dungeon Ready knows which flight paths you have."
    elseif fp then
        frame.tipText = ("Tip: pick up the flight path at |cffffd100%s|r while you are there."):format(fp.name)
    end
    if T.lastCave then
        frame.tipText = ("This is inside a cave (|cffffd100%s|r). Find its entrance - Dungeon Ready remembers it once you walk in (or type /dr pass at the entrance)."):format(G.ZoneName(T.lastCave))
    end
end

function GD:Tick()
    if not frame:IsShown() then return end
    GD:TargetRange()
    local e = PL.Current()
    if e ~= current then
        GD:Refresh()
        return
    end
    local me = G.PlayerPos()
    if me and GD.wayFrom and G.Dist(me, GD.wayFrom) > 60 and not ns.cdb.collapsed then GD:Layout() end
    local before = legs and #legs
    GD:ComputeLegs(false)
    -- the first leg goes somewhere else now (or you crossed into another
    -- zone): the arrow and its text follow
    local l1 = legs and legs[1] and legs[1].to
    local me2 = G.PlayerPos()
    local legKey = l1 and (("%s:%.1f:%.1f:%s"):format(tostring(l1.map), l1.x or 0, l1.y or 0, tostring(G.ZoneOf(me2 and me2.map)))) or nil
    if legs and before ~= #legs then GD:Layout(); GD:SetWaypoint(false)
    elseif legKey ~= GD.legKey and not (current and current.spots) then GD:Layout(); GD:SetWaypoint(false) end
    GD.legKey = legKey
    -- spread-out objective: move the arrow on to the next spot; and keep the
    -- count under the arrow up to date ("Carved Stone Urn: 2/4")
    if current and current.type == "do" then
        local i, _, ent = nil, nil, nil
        if current.spots then i, _, ent = GD:SpotTarget(current) end
        local prog = Progress(current) or ""
        local key = (ent and (current.uid .. ":cave:" .. prog)) or i and (current.uid .. ":" .. i .. ":" .. prog) or (spotKey and spotKey:find("::", 1, true) and (current.uid .. "::" .. prog)) or nil
        if key ~= spotKey then GD:SetWaypoint(false) end
    end
end

----------------------------------------------------------------------
-- Spots: an objective spread over an area (urns, chests, a mob camp).
-- Close to the area, the arrow takes you to the nearest spot you have not
-- been to yet, and moves on when you get there. All checked: start again
-- (things respawn).
----------------------------------------------------------------------
local SPOT_REACHED, SPOT_NEAR = 12, 400 -- yards
local visited, spotKey = {}, nil

local function SpotName(e)
    local t = (e.text or ""):match("^(.-)%s+%-%s") or e.text or "Objective"
    t = t:gsub("^Pick up ", ""):gsub("^Kill ", ""):gsub("^Talk to ", ""):gsub("^%d+ x ", ""):gsub("^%d+ ", "")
    return t
end

-- how far you are with this objective, from the quest log: "Carved Stone Urn: 1/4"
function Progress(e)
    return Q.ObjectiveFor(e)
end
GD.Progress = Progress

local function ArrowLabel(e, spot, checked)
    local text, done = Progress(e)
    local label = text and ((done and "|cff73d973%s|r" or "%s"):format(text)) or SpotName(e)
    if spot then label = label .. ("  |cff9d9d9d(spot %d of %d)|r"):format(checked + 1, #e.spots) end
    return label
end

local sticky = {}   -- [uid] = the spot the arrow is on now (it stays until you get there)
local caveOf = {}   -- [uid] = { [i] = caveMap or false }

-- the cave map you are in (nil: out in the open)
local function PlayerCave()
    local map = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if map and G.ZoneOf(map) ~= map then return map end
end

-- returns: spot index, how many checked, and - when the spots left are in a
-- cave you are not in - the cave's entrance (or true if it is not known yet)
function GD:SpotTarget(e)
    if not (e and e.spots and e.map) then return end
    local me = G.PlayerPos()
    local center = me and G.Pos({ map = e.map, x = e.x, y = e.y })
    if not (center and me.cont == center.cont) or G.Dist(me, center) > SPOT_NEAR then return end
    local v = visited[e.uid] or {}
    visited[e.uid] = v
    -- which spots are underground (in a cave)
    local co = caveOf[e.uid]
    if not co then
        co = {}
        for i, sp in ipairs(e.spots) do co[i] = T.CaveAt({ map = e.map, x = sp[1], y = sp[2] }) or false end
        caveOf[e.uid] = co
    end
    local here = PlayerCave() or false
    local pos = {}
    for i, sp in ipairs(e.spots) do
        pos[i] = G.Pos({ map = e.map, x = sp[1], y = sp[2] })
        if pos[i] and co[i] == here and G.Dist(me, pos[i]) < SPOT_REACHED then v[i] = true end
    end
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    if n >= #e.spots then wipe(v); n = 0 end
    -- spots on your level first (open ground, or the cave you are in)
    local best, bd, otherCave
    for i, p in pairs(pos) do
        if not v[i] then
            if co[i] == here then
                local d = G.Dist(me, p)
                if d and (not bd or d < bd) then best, bd = i, d end
            elseif co[i] then
                otherCave = otherCave or co[i]
            end
        end
    end
    if not best and otherCave then
        -- the rest is in a cave: its entrance first
        return nil, n, T.CaveEntrance(otherCave, center) or true, otherCave
    end
    -- stay on the spot you are heading for, unless another is much closer
    local cur = sticky[e.uid]
    if cur and not v[cur] and pos[cur] and co[cur] == here and best ~= cur then
        local dc = G.Dist(me, pos[cur])
        if dc and bd and bd > dc * 0.6 then best = cur end
    end
    sticky[e.uid] = best
    return best, n
end

----------------------------------------------------------------------
-- Waypoint: the next place to go (first leg), not the final target
----------------------------------------------------------------------
function GD:SetWaypoint(announce)
    if current and current.spots then
        local i, n, ent, cave = GD:SpotTarget(current)
        if ent then
            spotKey = current.uid .. ":cave:" .. (Progress(current) or "")
            if type(ent) == "table" then
                ns.Waypoint.Set(ent.map, ent.x, ent.y, "Cave entrance - the rest is inside", announce, 40)
                return
            end
            -- entrance not known yet: say so, and point at the spots
            frame.tipText = ("The spots left are inside a cave (|cffffd100%s|r). Walk in once and Dungeon Ready remembers the entrance."):format(G.ZoneName(cave))
        end
        if i then
            spotKey = current.uid .. ":" .. i .. ":" .. (Progress(current) or "")
            local sp = current.spots[i]
            ns.Waypoint.Set(current.map, sp[1], sp[2], ArrowLabel(current, i, n), announce)
            return
        end
    end
    spotKey = nil
    local p, pl
    for _, l in ipairs(legs or {}) do
        -- walk: where you walk to; fly / boat: the flight master or dock to go to
        local dest = l.kind == "walk" and l.to or (l.kind ~= "hearth" and not l.onBoard and l.from) or nil
        if dest and dest.map and not dest.approx and dest.name ~= "your position" then p, pl = dest, l break end
    end
    local final = not p
    if not p and current then p = Where(current) end
    if not p then
        if current and current.trade then ns.Waypoint.Clear() end -- a thing to buy: no place to point at
        return
    end
    local name = p.name or "Dungeon Ready"
    local radius
    if p.isPass then
        -- a pass or a cave mouth is an area, not a point: "there" from further away
        local into, out = pl and pl.into, pl and pl.out
        if not into then
            local me = G.PlayerPos()
            local fromZone = G.ZoneOf(me and me.map)
            into = (p.zA == fromZone) and p.zB or p.zA
            out = (into == p.zA) and p.zB or p.zA
        end
        name = ("Pass from %s to %s"):format(G.ZoneName(out), G.ZoneName(into))
        radius = 60
    elseif p.isCave then
        name, radius = "Cave entrance", 40
    end
    -- at the objective itself: show how many you still need
    if final and current and current.type == "do" then
        spotKey = current.uid .. "::" .. (Progress(current) or "")
        name = ArrowLabel(current)
    end
    ns.Waypoint.Set(p.map, p.x, p.y, name, announce, radius)
end

function GD:MarkCurrent(done)
    local e = PL.Current()
    if not e then return end
    ns.cdb.manual[e.uid] = done
    ns.RequestUpdate(0)
end

-- the steps you have seen, newest last: "<" goes back through them, also to
-- steps that are done or left out of the route by now
GD.history = {}
function GD.NoteCurrent(e)
    if not e then return end
    local h = GD.history
    if h[#h] ~= e.uid then
        for i = #h, 1, -1 do if h[i] == e.uid then table.remove(h, i) end end
        h[#h + 1] = e.uid
        if #h > 40 then table.remove(h, 1) end
    end
end

function GD:Back()
    local e = PL.Current()
    local h = GD.history
    if e and h[#h] == e.uid then table.remove(h) end
    local uid = table.remove(h)
    if not uid then
        ns.Print("nothing to go back to. Skipped quests come back with |cffe8b04a/dr reset|r.")
        return
    end
    ns.cdb.manual[uid] = false
    -- a step of a skipped quest: you want it back
    local q = tonumber(uid:match("^[^:]+:(%d+):"))
    if q and ns.cdb.skipQuest[q] then
        ns.cdb.skipQuest[q] = nil
        PL.ResetDropped()
    end
    PL:Replan()
end

function GD:SkipQuest()
    local e = PL.Current()
    if not e then return end
    if e.quest and e.quest > 0 then
        -- remember how far you were: taking it later brings it back
        ns.cdb.skipQuest[e.quest] = Q.State(e.quest, e.dungeon)
        ns.Print("skipped %s. Take it later and it comes back by itself (or /dr reset).", ns.QuestTitle(e.quest, e.dungeon))
        -- and the quests that needed it
        PL.ResetDropped()
        local also, seen = {}, {}
        for _, d in ipairs(PL.Selected()) do
            for _, s in ipairs(d.steps) do
                local q = s.quest
                if q and q > 0 and not seen[q] and not ns.cdb.skipQuest[q] and ns.StepVisible(s) and PL.Dropped(q, d) then
                    seen[q] = true
                    also[#also + 1] = ns.QuestTitle(q, d)
                end
            end
        end
        if #also > 0 then ns.Print("  also left out (they need it): %s", table.concat(also, ", ")) end
    else
        ns.cdb.manual[e.uid] = true
    end
    PL:Replan()
end

-- closed: no waypoint and no flight-map arrow left behind
local function Cleanup()
    ns.Waypoint.Clear()
    if frame and frame.targetBtn then
        if InCombatLockdown() then frame.targetBtn:SetAlpha(0); pendingTarget = true else frame.targetBtn:Hide() end
    end
    if ns.TaxiHint then ns.TaxiHint.Hide() end
    current = nil
end

function GD:Close()
    ns.cdb.guideShown = false
    if frame then frame:Hide() end
    Cleanup()
end

-- hidden by the code (no dungeon chosen): keep the "shown" choice
local function SoftHide()
    GD.softHide = true
    frame:Hide()
    GD.softHide = nil
    Cleanup()
end

function GD.Active() return frame and frame:IsShown() and ns.cdb.guideShown end

function GD:Refresh()
    if not frame then return end
    if not ns.cdb.guideShown or #PL.Selected() == 0 then
        if frame:IsShown() or current then SoftHide() end
        return
    end
    -- inside a dungeon: what the settings say
    local inInst = IsInInstance()
    if inInst ~= GD.wasInInstance then
        GD.wasInInstance = inInst
        if inInst and ns.db.dungeonMode == "fold" and not ns.cdb.collapsed then
            GD.instanceFolded = true
            ns.cdb.collapsed = true
        elseif not inInst and GD.instanceFolded then
            GD.instanceFolded = nil
            ns.cdb.collapsed = false
        end
    end
    if inInst and ns.db.dungeonMode == "hide" then
        if frame:IsShown() and not InCombatLockdown() then SoftHide() end
        return
    end
    if not frame:IsShown() then
        if InCombatLockdown() then GD.pendingShow = true return end
        frame:Show()
    end
    local e = PL.Current()
    local changed = e ~= current
    current = e
    GD:ComputeLegs(changed)
    GD:Layout()
    if changed and e then GD:SetWaypoint(false) end
end

-- header-only mode: hide everything below the header bar
local content = { "dIcon", "banner", "btns", "shopHead", "shopLine", "grpHead", "grpLine", "travelHead", "travelLine", "tip", "nextHead", "nextLine",
    "wayBg", "wayEdge", "wayHead",
    "warnHead", "warnLine", "kit", "empty" }
function GD:ShowContent(show)
    for _, k in ipairs(content) do
        if frame[k] and not show then frame[k]:Hide() end
    end
    if show then frame.dIcon:Show(); frame.banner:Show() end
    prog:SetShown(show)
    bar:SetShown(show)
    if not show then
        for _, w in pairs(cur) do w:Hide() end
        for _, r in ipairs(legRows) do r:Hide() end
        for _, r in ipairs(nextRows) do r:Hide() end
        for _, r in ipairs(warnRows) do r:Hide() end
        for _, r in ipairs(wayRows) do r:Hide() end
        for _, r in ipairs(grpRows) do r:Hide() end
        for _, r in ipairs(shopRows) do r:Hide() end
    end
end

function GD:SetCollapsed(v)
    ns.cdb.collapsed = v and true or false
    GD:Layout()
end

function GD:Toggle()
    if frame:IsShown() then GD:Close() else GD:Show() end
end

function GD:Show()
    ns.cdb.guideShown = true
    GD:Refresh()
end

-- settings that change the window itself
function GD:ApplySettings()
    if not frame then return end
    frame:SetScale(ns.db.windowScale or 1)
    frame:SetMovable(not ns.db.windowLock)
    if ns.db.windowLock then frame:RegisterForDrag() else frame:RegisterForDrag("LeftButton") end
    if not InCombatLockdown() then GD:UpdateTargetButton() end
    if current then GD:SetWaypoint(false) end
    GD:Layout()
end

function GD:Init()
    Build()
    frame:Hide()
    frame:HookScript("OnDragStop", function() GD:UpdateTargetButton() end)
    frame:SetScale(ns.db.windowScale or 1)
    if ns.db.windowLock then frame:SetMovable(false); frame:RegisterForDrag() end
    GD.ready = true -- from here on, a hide by the player closes the guide
    ns:On("ZONE_CHANGED_NEW_AREA", function() ns.RequestUpdate(1) end)
    -- combat: fold to the header bar, unfold afterwards if it was open
    ns:On("PLAYER_REGEN_DISABLED", function()
        if ns.db.combatFold and not ns.cdb.collapsed then
            GD.combatFolded = true
            GD:SetCollapsed(true)
        end
    end)
    ns:On("PLAYER_REGEN_ENABLED", function()
        if pendingTarget then C_Timer.After(0.1, function() GD:UpdateTargetButton() end) end
        if GD.pendingShow then GD.pendingShow = nil; C_Timer.After(0.1, function() GD:Refresh() end) end
        if GD.combatFolded then
            GD.combatFolded = nil
            GD:SetCollapsed(false)
        end
    end)
end
