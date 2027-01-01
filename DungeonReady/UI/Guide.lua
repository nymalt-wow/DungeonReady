local _, ns = ...
local GD = {}
ns.Guide = GD
ns:RegisterModule(GD)
GD._tag = "guide"
local UI, G, T, Q, PL = ns.UI, ns.Geo, ns.Travel, ns.Quests, ns.Planner
local C = UI.C

----------------------------------------------------------------------
-- Guide window: the current step, how to get there, what comes next.
----------------------------------------------------------------------
local W = 360
local TOP = 102      -- where the step content starts (below header, banner, tabs and bar)
local COLLAPSED = 38 -- height of the header bar alone
local frame, bar, prog
local cur = {}       -- widgets of the current step
local legRows, nextRows, warnRows, wayRows, grpRows, shopRows = {}, {}, {}, {}, {}, {}
GD._nextRows = nextRows
local current, legs, legsFrom, lastStepUid

-- a step's text: the short one from afar, the how-to when you are close
-- (nearText, within 300 yd: the climb up the wall); a tip only where it
-- matters (tipNear = { map, x, y, r }: leaving the dam)
local NEAR_TEXT = 300
local function Near(map, x, y, r)
    local me = G.PlayerPos()
    local p = map and G.Pos({ map = map, x = x, y = y })
    return me and p and p.cont == me.cont and G.Dist(me, p) <= r
end
local BRM_NEAR, BRM_REAL = 800, 600 -- yards: from the way in, from the real place
-- in Blackrock Mountain for a step put at the way in: where it really is
-- (inside, the game may say Searing Gorge or Burning Steppes - by distance)
local function BRMReal(e, me)
    local real = e and (e.brmReal or (e.npcKey and ns.NPCS[e.npcKey] and ns.NPCS[e.npcKey].brmReal))
    if not (real and me) then return end
    local at, rp = G.Pos(e), G.Pos(real)
    if (at and me.cont == at.cont and G.Dist(me, at) < BRM_NEAR) or (rp and me.cont == rp.cont and G.Dist(me, rp) < BRM_REAL) then
        return real, rp
    end
end
local function StepText(e)
    if e.nearText and e.map and Near(e.map, e.x, e.y, NEAR_TEXT) then return e.nearText end
    return e.text
end
local function StepTip(e)
    local t = e.tipNear
    -- (a tip only for some classes: stealth)
    local tip = e.tip
    -- (a tip for when you do not have something: the Mallet of Zul'Farrak)
    if e.tipNoItem and not ns.Quests.HasItem(e.tipNoItem.items)
        and not (e.tipNoItem.unlessDone and ns.Quests.IsCompleted(e.tipNoItem.unlessDone)) then
        tip = tip and (tip .. "\n" .. e.tipNoItem.text) or e.tipNoItem.text
    end
    -- a story told in pages (Story of Thaurissan): say so - taking the
    -- quest is not the end of the talk
    if not e.gossip and ns.Quests.TalkStep(e) and ns.db.autoGossip ~= false then
        local talk = "Go through the whole talk (talk again after taking a quest) - the guide picks the answers for you (hold Shift to choose yourself)."
        tip = tip and (tip .. "\n" .. talk) or talk
    end
    -- money the hand-in takes (15 gold for Krinkle): short of it, in red
    if e.gold and GetMoney then
        local have = math.floor((GetMoney() or 0) / 10000)
        local w = have < e.gold and ("|cffff4040You need %d gold for this (you have %d).|r"):format(e.gold, have)
            or ("You need %d gold for this - you have it."):format(e.gold)
        tip = tip and (tip .. "\n" .. w) or w
    end
    -- an item the step uses (2 Thorium Bars at the lava): short of it, in red
    if e.needItem and GetItemCount then
        local n = ns.Try(GetItemCount, e.needItem.id, true) or 0
        if n < e.needItem.n then
            local w = ("|cffff4040You have %d of %d %s - get them first.|r"):format(n, e.needItem.n, (GetItemInfo and GetItemInfo(e.needItem.id)) or "of the items")
            tip = tip and (tip .. "\n" .. w) or w
        end
    end
    -- an NPC that is hard to find (Mathias Shaw upstairs)
    if e.npcKey and ns.NPC_TIPS and ns.NPC_TIPS[e.npcKey] then
        local w = ns.NPC_TIPS[e.npcKey]
        if not (tip and tip:find(w, 1, true)) then tip = tip and (tip .. "\n" .. w) or w end
    end
    -- the way from the door to the portal (the Temple of Atal'Hakkar)
    if e.type == "enter" and e.dungeon and ns.ENTER_WAY and ns.ENTER_WAY[e.dungeon.key] then
        local w = ns.ENTER_WAY[e.dungeon.key]
        tip = tip and (tip .. "\n" .. w) or w
    end
    if e.factionTip then
        local ft = e.factionTip[ns.PlayerFaction() or ""]
        if ft then tip = tip and (tip .. "\n" .. ft) or ft end
    end
    if e.classTip then
        local _, cls = UnitClass("player")
        local ct = e.classTip[cls or ""]
        if ct then tip = tip and (tip .. "\n" .. ct) or ct end
    end
    if not tip then return nil end
    if t == true then t = { e.map, e.x, e.y, 100 } end -- (by the step itself)
    if t and not Near(t[1], t[2], t[3], t[4] or 400) then return nil end
    return tip
end

local function StepPartsRaw(e)
    local d = e.dungeon
    -- the quest giver is busy: wait for him, with a rough countdown
    local left = ns.Quests.WaitLeft(e)
    if left then
        local npc = e.npcKey and ns.NPCS[e.npcKey]
        local clock = left > 0 and ("about %d:%02d left"):format(math.floor(left / 60), math.floor(left % 60))
            or "any moment now"
        return ("Wait for %s%s|r"):format(UI.Hex(C.goldL), npc and npc.name or e.wait.npc or "the quest giver"),
            (e.wait.text or "") .. "\n|cffffb84d" .. clock .. "|r"
    end
    local title = e.quest and e.quest > 0 and ns.QuestTitle(e.quest, d) or nil
    local npc = e.npcKey and ns.NPCS[e.npcKey]
    local npcName = npc and npc.name
    if e.type == "enter" then
        if e.run == 2 then
            return ("Enter %s%s|r again"):format(UI.Hex(C.goldL), d.name), "A quest you got after the first run sends you back in."
        end
        -- (more than one way in: which portal)
        local w = ns.WINGS and ns.WINGS[d.key]
        if w then
            local order = PL.WingOrder(d)
            local first = order and (order.orange == 1 and "orange" or "purple")
            if first and w.portal[first] then
                return ("Enter %s%s|r - %s"):format(UI.Hex(C.goldL), d.name, first),
                    "Take " .. w.portal[first] .. "."
            end
        end
        -- (been in already and left before the end: go on from there)
        local begun, left = PL.RunBegun(d)
        if begun then
            return ("Go back into %s%s|r"):format(UI.Hex(C.goldL), d.name),
                ("You left before the end - %d step%s left inside. Go on where you stopped."):format(left, left == 1 and "" or "s")
        end
        return ("Enter %s%s|r"):format(UI.Hex(C.goldL), d.name), "Every quest you can take is collected - time to run it!"
    elseif e.type == "accept" then
        local note = e.quest and ns.QUEST_NOTES and ns.QUEST_NOTES[e.quest]
        return ("Accept %s%s|r"):format(UI.Hex(C.goldL), title or "?"),
            (e.text or (npcName and ("from " .. npcName)) or "") .. (note and ("\n|cffffb84d! " .. note.text .. "|r") or "")
    elseif e.type == "turnin" then
        local sub = (StepText(e) or (npcName and ("to " .. npcName)) or "") .. (StepTip(e) and ("\n|cff9d9d9d" .. StepTip(e) .. "|r") or "")
        if e.inside then
            -- the quest giver is only in the dungeon: walk out and it is a second run
            sub = sub .. "\n|cffffb84d! Hand it in before you leave - " .. (npcName or "the quest giver") .. " is only in here.|r"
        end
        return ("Turn in %s%s|r"):format(UI.Hex(C.goldL), title or "?"), sub
    elseif e.type == "talk" then
        return ("Talk to %s%s|r"):format(UI.Hex(C.goldL), npcName or "?"), e.text or title or ""
    else
        local sub = e.text or ""
        local note = e.quest and ns.QUEST_NOTES and ns.QUEST_NOTES[e.quest]
        local tip = StepTip(e)
        if note then sub = sub .. "\n|cffffb84d! " .. note.text .. "|r" end
        if e.spots then
            sub = sub .. ("\n|cff9d9d9dSpread over %d spots: the arrow takes you to the nearest one you have not checked%s.|r")
                :format(#e.spots, QuestieLoader and " (Questie shows them on the minimap)" or "")
        end
        if tip then sub = sub .. "\n|cff9d9d9d" .. tip .. "|r" end
        return ("%s%s|r"):format(UI.Hex(C.goldL), title or "Objective"), sub
    end
end

-- a step in the caves outside a dungeon with more than one way in: say
-- so, and on which path; inside: the side you are on
local function StepParts(e)
    local title, sub = StepPartsRaw(e)
    local w = e and e.dungeon and ns.WINGS and ns.WINGS[e.dungeon.key]
    -- (a hand-in that turns grey soon, or has: say so)
    if e and e.type == "turnin" and e.quest and PL.GreyAt then
        local g = PL.GreyAt(e.quest)
        local lvl = UnitLevel("player") or 1
        if g and lvl >= g then
            sub = (sub or "") .. "\n|cff9d9d9dGrey now - little XP, but the reward is still yours.|r"
        elseif g and g - lvl <= 2 then
            sub = (sub or "") .. ("\n|cffffd100Hand in soon - turns grey at level %d.|r"):format(g)
        end
    end
    -- (quests of a dungeon you did not choose, to pick up right here)
    if e and e._alsoHere then
        local t = {}
        for k, a in ipairs(e._alsoHere) do
            if k <= 2 then t[#t + 1] = ("%s |cff9d9d9d(%s)|r"):format(ns.QuestTitle(a.q, a.d) or "?", a.d.name) end
        end
        if #e._alsoHere > 2 then t[#t + 1] = ("+%d"):format(#e._alsoHere - 2) end
        sub = (sub or "") .. "\n|cffe8b04aAlso here:|r " .. table.concat(t, ", ")
    end
    -- (a hand-in or a quest to take inside the dungeon: before you leave)
    -- (only while you are in it - ported out, it is simply the next run)
    if e and e.inside and (e.type == "turnin" or e.type == "accept") and not ns.Quests.StepDone(e)
        and PL.CurrentInstance and PL.CurrentInstance() == e.dungeon then
        sub = (sub or "") .. "\n|cffff8040Before you leave the dungeon|r |cff9d9d9d- once you are out, it takes a new run.|r"
    end
    -- (a step only the dead can do)
    if e and e.ghost and not ns.Quests.StepDone(e) then
        if UnitIsGhost and UnitIsGhost("player") then
            sub = (sub or "") .. "\n|cff9d9d9dAs a spirit: run back to his tomb - he is only there for the dead. Then rise on the platform beside the lava, not in it.|r"
        elseif e.dieAt then
            sub = (sub or "") .. "\n|cffffd100Only the dead see him:|r |cff9d9d9djump into the lava at the end of the chain (the arrow shows where), release, and run back as a spirit - the quest and the next one are both taken from him as a spirit.|r"
        end
    end
    -- (an elite out in the world)
    if e and e.type == "do" and e.quest and ns.ELITE_WORLD and ns.ELITE_WORLD[e.quest] then
        sub = (sub or "") .. "\n|cffff8040Elite - bring a group.|r"
    end
    -- (well above your level: picked up now, done later)
    if e and e.type == "accept" and e._earlyAccept then
        if ns.ELITE_WORLD and ns.ELITE_WORLD[e.quest] then
            -- (an elite: worth doing now with help - Overmaster Pyron: you
            -- would have to come back up here to hand it in)
            sub = (sub or "") .. ("\n|cffff8040Elite, for level %d.|r |cff9d9d9dWith a group you can do it now and save a trip back here - look for help in the chat. Alone: it waits till level %d.|r"):format(e._earlyAccept, e._earlyAccept)
        else
            sub = (sub or "") .. ("\n|cff9d9d9dPick it up now, while you are here - the rest waits till level %d.|r"):format(e._earlyAccept)
        end
    end
    -- (a standing to reach: where you are now)
    if e and e.needRep and not ns.Quests.StepDone(e) then
        local st, left = ns.Quests.RepStanding(e.needRep.id)
        local name = ns.Quests.STANDING[st] or "?"
        sub = (sub or "") .. ("\n|cff9d9d9dNow: %s%s|r"):format(name,
            (left and st == e.needRep.standing - 1) and (" - %d to %s (about %d kills)"):format(left, ns.Quests.STANDING[e.needRep.standing], math.ceil(left / 5)) or "")
    end
    if w and e.cave and w.caves[e.cave] then
        sub = "|cff66bbffOutside the dungeon, in the caves - " .. w.caves[e.cave] .. "|r\n" .. (sub or "")
    elseif w and e.inside and PL.CurrentInstance() == e.dungeon then
        local wing = PL.CurrentWing(e.dungeon)
        if wing and w.sides[wing] then
            sub = (sub or "") .. "\n|cff9d9d9dYou are on " .. w.sides[wing] .. ".|r"
        end
    end
    return title, sub
end

local TargetPos, Progress -- defined below

-- one line of the "Also in here" list: what to do, and how far you are
-- ("Pick up Dwarven Heirloom" .. "3/8"; "Talk to Ghostly Attendant - accept ...")
local function InsideLine(e)
    local title = e.quest and e.quest > 0 and ns.QuestTitle(e.quest, e.dungeon) or "?"
    local npc = e.npcKey and ns.NPCS[e.npcKey]
    local gold = UI.Hex(C.goldL)
    if e.type == "accept" then
        if e.from and not npc then
            return ("Click %s%s|r: accept %s  |cffffb84d(before you leave)|r"):format(gold, e.from, title), ""
        end
        return npc and ("Talk to %s%s|r: accept %s"):format(gold, npc.name, title) or ("Accept %s%s|r"):format(gold, title), ""
    elseif e.type == "turnin" then
        return (npc and ("Back to %s%s|r: turn in %s"):format(gold, npc.name, title) or ("Turn in %s%s|r"):format(gold, title))
            .. "  |cffffb84d(before you leave)|r", ""
    end
    local what = (e.text or title):match("^(.-)%s+%-%s") or e.text or title
    -- where it comes from, short: "Grimlok", "in Shadowforge Cache"
    local from = (e.text or ""):match("%s%-%s(.+)$")
    if from then
        from = from:gsub("^drops from ", ""):gsub("^dropped by ", "")
        if #from > 70 then from = from:sub(1, 68) .. "..." end
    end
    local prog, done = Progress(e)
    local count = prog and prog:match("(%d+%s*/%s*%d+)")
    if count then what = what:gsub(" %d+ x ", " ", 1):gsub("^(%a+) %d+ ", "%1 ", 1) end -- the count is on the right
    if done then return ("|cff73d973%s|r"):format(what), "|cff73d973done|r" end
    if from then what = ("%s  |cff9d9d9d(%s)|r"):format(what, from) end
    return what, count and count:gsub("%s", "") or "dungeon"
end
GD.InsideLine = InsideLine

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
-- steps of dungeons you have not chosen, close to you (looked up every few
-- seconds: it goes through every dungeon for your level)
local OTHER_NEAR = 150
local otherCache, otherAt = {}, 0
local function OtherSteps()
    local now = GetTime()
    if now - otherAt < 5 then return otherCache end
    otherAt, otherCache = now, {}
    local level = UnitLevel("player") or 1
    for _, key in ipairs(ns.dungeonOrder) do
        local d = ns.dungeons[key]
        if d and not d.extra and not ns.cdb.selected[key] and not ns.cdb.ignored[key] then
            local a = PL.Assess(d)
            if a.status == "ready" or a.status == "almost" then
                for _, s in ipairs(d.steps) do
                    local q = s.quest
                    if q and q > 0 and not s.inside and s.place and ns.StepVisible(s) and not Q.StepDone(s)
                        and not (a.locked and a.locked[q]) then
                        local st = Q.State(q, d)
                        if (s.type == "accept" and st == 0) or (s.type == "turnin" and st == 2) or (s.type == "do" and st == 1) then
                            otherCache[#otherCache + 1] = { s = s, d = d }
                        end
                    end
                end
            end
        end
    end
    return otherCache
end
function GD.NearbyOther(me)
    local out, seen = {}, {}
    for _, o in ipairs(OtherSteps()) do
        local p = G.Pos(o.s.place)
        local d = p and p.cont == me.cont and G.Dist(me, p)
        if d and d <= OTHER_NEAR and not seen[o.s.quest .. o.s.type] then
            seen[o.s.quest .. o.s.type] = true
            out[#out + 1] = { e = o.s, d = d, extra = o.d, other = true }
        end
    end
    return out
end

-- (a step whose earlier steps are not done is not for now: the tree by
-- Woodwyrd before you have the water from inside)
local function DepsDone(n)
    for _, dep in ipairs(n.deps or {}) do
        if dep.type ~= "enter" and dep.quest == n.quest and not PL.EntryDone(dep) then return false end
    end
    return true
end

local function OnTheWay(e, target)
    local me = G.PlayerPos()
    if not (me and e) then return {} end
    local out, seen = {}, {}
    for _, n in ipairs(PL.route or {}) do
        if n ~= e and n.type == "do" and not n.inside and n.quest and not seen[n.uid]
            and Q.State(n.quest, n.dungeon) == 1 and not PL.EntryDone(n) and DepsDone(n) then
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
            -- (on foot: a quest giver a level up or down in a tunnel is not "here")
            local d = p and p.cont == me.cont and GD.WalkDist(me, w)
            if d and d <= WAY_NEAR then
                seen[n.uid] = true
                out[#out + 1] = { e = n, d = d, turnin = true }
            end
        end
    end
    -- extras you have not chosen: their next step, when you pass it
    for _, key in ipairs(ns.dungeonOrder) do
        local d = ns.dungeons[key]
        local s = d and d.extra and PL.ExtraNext(d)
        local p = s and s.place and G.Pos(s.place)
        if p and p.cont == me.cont then
            local d2 = G.Dist(me, p)
            if d2 <= WAY_NEAR or (target and target.cont == me.cont and SegDist(p, me, target) <= WAY_PATH) then
                out[#out + 1] = { e = s, d = d2, extra = d }
            end
        end
    end
    -- (dungeons you have not chosen: not here - the side trip popup offers
    -- their quests, with a guide to them)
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
    frame.title:SetWidth(W - 40 - 130)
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
    -- the dungeon list takes the guide's place; closing it brings the guide back
    frame.pick = UI.IconHeadButton(frame, "Interface\\Icons\\INV_Misc_Book_09", "Dungeons - choose other dungeons", function()
        if not InCombatLockdown() then GD.HideForPicker() end
        ns.Picker:Show()
    end)
    frame.gear = UI.GearButton(frame)
    frame.gear:SetPoint("RIGHT", frame.min, "LEFT", -6, 0)
    -- reputation (Timbermaw): the rep window on or off - up here, so it is
    -- there also when there is no step (All done)
    frame.repHead = UI.IconHeadButton(frame, "Interface\\Icons\\INV_Misc_Head_Centaur_01", "Reputation - where you stand, what you can hand in, time to the next standing.\nShift-click: your standing into the chat.", function()
        if IsShiftKeyDown() then ns.ItemPopup.RepShare() else GD.ToggleRep() end
    end)
    frame.repHead:SetPoint("RIGHT", frame.gear, "LEFT", -6, 0)
    frame.repHead:Hide()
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
    -- on a side trip (quests of a dungeon you have not chosen): stop it
    frame.sideStop = UI.Button(frame, "Stop", 42, 16, function()
        PL.EndSide(true)
        ns.Print("side trip stopped - back to your plan.")
    end)
    frame.sideStop:SetPoint("RIGHT", prog, "LEFT", -6, 0)
    frame.sideStop.tip = "Stop the side trip and go back to your plan"
    frame.sideStop:Hide()
    -- inside a dungeon with more than one side: "not on this side?"
    frame.wingBtn = UI.Button(frame, "Other side?", 78, 16, function() GD.OtherSide() end)
    frame.wingBtn:SetPoint("RIGHT", prog, "LEFT", -6, 0)
    frame.wingBtn.tip = "The guide follows the side you are on by itself. Wrong? Click to say you are on the other side."
    frame.wingBtn:Hide()
    prog:SetJustifyH("RIGHT")

    -- two tabs: Now (the step) and Overview (your dungeons) - one window
    local function Tab(which)
        ns.cdb.guideTab = which
        GD:Layout()
        if ns.ItemPopup and ns.ItemPopup.OverviewUpdate then ns.ItemPopup.OverviewUpdate() end
    end
    frame.tabNow = UI.Button(frame, "Now", 60, 18, function() Tab("now") end)
    frame.tabNow:SetPoint("TOPLEFT", 12, -64)
    frame.tabOv = UI.Button(frame, "Overview", 150, 18, function() Tab("over") end)
    frame.tabOv:SetPoint("LEFT", frame.tabNow, "RIGHT", 4, 0)
    frame.tabOv.tip = "Your dungeons: what is left before each run, what comes inside, hand-ins"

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
    GD._cur = cur -- (for the tests)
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
    -- while you drag the guide, the button (not anchored to it, see
    -- UpdateTargetButton) follows every frame instead of jumping on release
    local follow = CreateFrame("Frame")
    follow:Hide()
    follow:SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        local left, top = frame:GetLeft(), frame:GetTop()
        if left and top then
            tb:ClearAllPoints()
            tb:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + 12, top - (frame.targetY or TOP))
        end
    end)
    frame:HookScript("OnDragStart", function() follow:Show() end)
    frame:HookScript("OnDragStop", function() follow:Hide(); GD:UpdateTargetButton() end)

    local b2 = UI.Button(btns, "Waypoint", 78, 20, function() GD:SetWaypoint(true) end)
    b2.tip = "Point the Dungeon Ready arrow at the next place to go"
    b2:SetPoint("LEFT", b1, "RIGHT", 4, 0)
    local b3 = UI.Button(btns, "Done", 60, 20, function() GD:MarkCurrent(true) end)
    b3.tip = "Mark this step as done (normally automatic)"
    b3:SetPoint("LEFT", b2, "RIGHT", 4, 0)
    local b4 = UI.Button(btns, "Skip quest", 78, 20, function() GD:SkipQuest() end)
    b4.tip = "Leave this whole quest out of the route"
    b4:SetPoint("LEFT", b3, "RIGHT", 4, 0)
    -- the way through the dungeon (inside it, and on the step going in)
    local b5 = UI.Button(btns, "The way", 64, 20, function() ns.ItemPopup.ShowWay(GD.WayDungeon()) end)
    b5.tip = "The way through this dungeon, in the order that works"
    b5:SetPoint("LEFT", b4, "RIGHT", 4, 0)
    b5:Hide()
    -- reputation (Timbermaw): the rep window on or off
    frame.b1, frame.wayBtn = b1, b5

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
    -- a tip you can act on (add a flight path to the trip): click it
    frame.tipBtn = CreateFrame("Button", nil, frame)
    frame.tipBtn:SetAllPoints(frame.tip)
    frame.tipBtn:Hide()
    frame.tipBtn:SetScript("OnClick", function()
        if frame.tipAction then
            GD.fpDetour = frame.tipAction
            frame.tipAction = nil
            GD.dirtyLegs = true
            GD:ComputeLegs(true)
            GD:SetWaypoint(true)
            GD:Layout()
        end
    end)
    -- "Before Archaedas": what has to be done before a boss you cannot undo
    frame.lock = CreateFrame("Frame", nil, frame)
    frame.lock:SetWidth(W - 24)
    frame.lock.bg = frame.lock:CreateTexture(nil, "BACKGROUND")
    frame.lock.bg:SetAllPoints()
    frame.lock.bg:SetColorTexture(0.55, 0.08, 0.08, 0.35)
    frame.lock.bar = frame.lock:CreateTexture(nil, "ARTWORK")
    frame.lock.bar:SetPoint("TOPLEFT"); frame.lock.bar:SetPoint("BOTTOMLEFT"); frame.lock.bar:SetWidth(2)
    frame.lock.bar:SetColorTexture(0.9, 0.25, 0.25, 1)
    frame.lock.text = UI.Text(frame.lock, 10, { 1, 0.85, 0.85 })
    frame.lock.text:SetPoint("TOPLEFT", 8, -5)
    frame.lock.text:SetWidth(W - 40)
    frame.lock.text:SetJustifyH("LEFT")
    frame.lock:Hide()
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
        ns.Safe("guide tick", GD.Tick, GD)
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
    local leaving -- the dungeon you are still in, when all of it is done
    current = e
    GD.NoteCurrent(e)
    local done, total = PL.Progress()
    local sDone, sTotal = PL.SideProgress()
    local onSide = e and sTotal and PL.side and e.dungeon == PL.sideDungeon
    if onSide then done, total = sDone, sTotal end
    frame.sideStop:SetShown(onSide and true or false)
    do
        local inst = PL.CurrentInstance()
        local w = inst and ns.WINGS and ns.WINGS[inst.key]
        frame.wingBtn:SetShown((w and not onSide and ns.cdb.selected[inst.key]) and true or false)
    end
    prog:SetText(total > 0 and ("%d / %d"):format(done, total) or "")
    bar:SetValue(total > 0 and done / total or 0)

    -- header: the chosen dungeon(s)
    local sel = PL.Selected()
    local names = {}
    for _, d in ipairs(sel) do names[#names + 1] = d.name end
    local active = (e and e.dungeon) or sel[1]
    -- (the title stays short: the dungeon is named on the line below)
    frame.title:SetText("Dungeon Ready")
    if active then
        frame.dIcon:SetTexture(active.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local inst = PL.CurrentInstance()
        local what = e and inst and e.type ~= "enter" and not e.inside and "Leaving the dungeon"
            or e and e.inside and inst == e.dungeon and "In the dungeon"
            or e and e.inside and "Going in" or (e and e.type == "enter" and "Ready to go in")
            or (e and e.phase == PL.AFTER and "Turning in") or "Collecting quests"
        if onSide then
            frame.banner:SetText(("Side trip: %s%s|r quests  |cff9d9d9d(lvl %s)|r"):format(UI.Hex(C.goldL), active.name, active.levels or "?"))
        elseif active.extra then
            -- about how long the rest takes: the recorded times of the steps
            -- left (a journey on top shows as "+ trip")
            local left, trip, any = 0, false, false
            for _, n in ipairs(PL.route or {}) do
                if n.dungeon == active and not PL.EntryDone(n) then
                    local est, tr = ns.StepEst(n)
                    if est then left, any = left + est, true end
                    if tr then trip = true end
                end
            end
            if any then
                frame.banner:SetText(("Extra: %s%s|r  |cff9d9d9d~%s left%s|r"):format(UI.Hex(C.goldL), active.name,
                    ns.Mins(left), trip and " + trip" or ""))
            else
                frame.banner:SetText(("Extra: %s%s|r  |cff9d9d9d(lvl %s)|r"):format(UI.Hex(C.goldL), active.name, active.levels or "?"))
            end
        else
            frame.banner:SetText(("%s for %s%s|r  |cff9d9d9d(lvl %s)|r"):format(what, UI.Hex(C.goldL), active.name, active.levels or "?"))
        end
    else
        frame.dIcon:SetTexture(nil)
        frame.banner:SetText("")
    end
    -- (too long for the line: the level / time in brackets goes)
    do
        local bw, sw = frame.banner:GetWidth(), frame.banner:GetStringWidth()
        if type(bw) == "number" and type(sw) == "number" and bw > 0 and sw > bw then
            frame.banner:SetText((frame.banner:GetText() or ""):gsub("  |cff9d9d9d[^|]*|r$", ""))
        end
    end
    frame.min.t:SetText(ns.cdb.collapsed and "+" or "-")
    if ns.cdb.collapsed then
        -- (folded: no line below, so the title names what you collect for)
        frame.title:SetText(#names > 0 and table.concat(names, " + ") or "Dungeon Ready")
        if total > 0 then
            frame.title:SetText(frame.title:GetText() .. ("  |cff9d9d9d%d/%d|r"):format(done, total))
        end
        GD:ShowContent(false)
        if frame.tabNow then frame.tabNow:Hide(); frame.tabOv:Hide() end
        if ns.ItemPopup and ns.ItemPopup.OverviewHide then ns.ItemPopup.OverviewHide() end
        frame:SetHeight(COLLAPSED)
        GD:UpdateTargetButton()
        return
    end
    -- the tabs: which one, and a short status on Overview ("1 ready")
    local tab = ns.cdb.guideTab == "over" and "over" or "now"
    frame.tabNow:Show(); frame.tabOv:Show()
    frame.tabNow.text:SetTextColor(tab == "now" and 1 or 0.6, tab == "now" and 0.82 or 0.6, tab == "now" and 0 or 0.6)
    frame.tabOv.text:SetTextColor(tab == "over" and 1 or 0.6, tab == "over" and 0.82 or 0.6, tab == "over" and 0 or 0.6)
    local short = ns.ItemPopup and ns.ItemPopup.OverviewShort and ns.ItemPopup.OverviewShort() or ""
    frame.tabOv.text:SetText("Overview" .. (short ~= "" and ("  " .. short) or ""))
    -- (as wide as its text: "Overview  1 ready 2 hand-ins" does not spill out)
    local tw = frame.tabOv.text:GetStringWidth()
    if type(tw) == "number" and tw > 0 then frame.tabOv:SetWidth(math.min(tw + 30, W - 90)) end
    if tab == "over" then
        GD:ShowContent(false)
        frame.dIcon:Show(); frame.banner:Show(); prog:Show(); bar:Show()
        frame.tabNow:Show(); frame.tabOv:Show()
        local h = ns.ItemPopup and ns.ItemPopup.OverviewInGuide and ns.ItemPopup.OverviewInGuide(frame, TOP) or 0
        frame:SetHeight(TOP + h + 10)
        GD:UpdateTargetButton()
        return
    end
    if ns.ItemPopup and ns.ItemPopup.OverviewHide then ns.ItemPopup.OverviewHide() end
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
    frame.travelHead:Hide(); frame.travelLine:Hide(); frame.tip:Hide(); frame.tipBtn:Hide(); frame.lock:Hide()
    frame.nextHead:Hide(); frame.nextLine:Hide()
    frame.warnHead:Hide(); frame.warnLine:Hide()

    local y
    frame.kit:SetShown(not e)
    if not e then
        frame.empty:Show()
        if #PL.Selected() == 0 and ns.cdb.lastFinished then
            frame.empty:SetText(("|cff73d973All done!|r Every quest for %s is finished.\nPick new dungeons with the |cffe8b04aDungeons|r button above (or |cffe8b04a/dr pick|r)."):format(ns.cdb.lastFinished))
        elseif #PL.Selected() == 0 then
            frame.empty:SetText("No dungeon chosen.\nClick the |cffe8b04aDungeons|r button above (or type |cffe8b04a/dr pick|r) to pick one.")
        elseif total > 0 then
            frame.empty:SetText("|cff73d973All done!|r Every quest for your dungeons is finished.\nPick new dungeons with the |cffe8b04aDungeons|r button above (or |cffe8b04a/dr pick|r).")
        else
            -- (a run waiting for pre-quests that open at a higher level)
            local w
            for _, d in ipairs(PL.Selected()) do
                if d._waitLevel and (not w or d._waitLevel < w._waitLevel) then w = d end
            end
            if w then
                frame.empty:SetText(("|cffffd100%s waits for level %d|r - %d quest%s for it open%s then. Going in now leaves %s.\nOr open the Overview tab and click Go in now."):format(
                    w.name, w._waitLevel, w._waitCount, w._waitCount == 1 and "" or "s", w._waitCount == 1 and "s" or "",
                    w._waitCount == 1 and "it out" or "them out"))
            else
                frame.empty:SetText("Nothing to do for the chosen dungeons at your level.")
            end
        end
        y = TOP - 4 + math.max(76, frame.empty:GetStringHeight() + 12)
    else
        frame.empty:Hide()
        local kind = e.type == "enter" and "enter" or e.type
        UI.SetIcon(cur.icon, kind)
        local title, sub = StepParts(e)
        -- still in a dungeon with nothing left to do in there: first get out
        local inst = PL.CurrentInstance()
        leaving = inst and not (e.inside and e.dungeon == inst) and e.type ~= "enter" and inst or nil
        if leaving then
            UI.SetIcon(cur.icon, "enter")
            local nextTitle = title
            title = ("Leave %s%s|r"):format(UI.Hex(C.goldL), leaving.name)
            sub = "Everything in here is done. Walk out the way you came in - the guide picks up at the entrance, nearest first.\n|cff9d9d9dThen:|r " .. nextTitle
        end
        cur.title:SetText(title)
        cur.sub:SetText(sub or "")
        local p = Where(e)
        local tag = (#sel > 1 and e.dungeon) and ("|cff9d9d9d[" .. e.dungeon.name .. "]|r  ") or ""
        if leaving then
            cur.where:SetText(tag .. "Inside the dungeon")
        elseif e.trade then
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
                    -- (where each one is: the zone, and what drops it - Ironfur
                    -- Liver in Feralas from Ironfur Bears, Roc Gizzard in Tanaris)
                    local where = ""
                    local item = o.text and (o.text:match("^%d+/%d+%s+(.+)$") or o.text:match("^(.-):%s*%d+/%d+$"))
                    if item and not o.done and e.dungeon then
                        local low = item:lower()
                        for _, st in ipairs(e.dungeon.steps) do
                            if st.quest == e.quest and st.type == "do" and st.text and st.text:lower():find(low, 1, true) then
                                local zone = st.map and G.ZoneName(st.map)
                                local mob = st.text:match("drops from ([^,]+)") or st.text:match("[Kk]ill ([^,%-]+)")
                                where = ("  |cff9d9d9d- %s%s|r"):format(zone or "", mob and (" (" .. mob:gsub("%s+or%s.*$", ""):gsub("%s+$", "") .. ")") or "")
                                break
                            end
                        end
                    end
                    lines[#lines + 1] = (o.done and "|cff73d973" or "|cffd9d9d9") .. "• " .. o.text .. "|r" .. where
                end
                objText = table.concat(lines, "\n")
            end
        end
        -- going in: what you carry and what is still missing
        if e.type == "enter" then
            -- (short: the list is on the Overview tab) - only what is missing
            -- by name
            local have, inside, lines = 0, 0, {}
            for _, c in ipairs(PL.Checklist(e.dungeon)) do
                if c.have then have = have + 1
                elseif c.insideStart then inside = inside + 1
                else
                    lines[#lines + 1] = ("|cffff6060- %s|r |cff9d9d9d(%s)|r"):format(ns.QuestTitle(c.quest, e.dungeon), c.npc or "?")
                end
            end
            table.insert(lines, 1, ("|cff73d973%d in your log|r%s  |cff9d9d9d(the list: Overview)|r"):format(have,
                inside > 0 and (", %d more come inside"):format(inside) or ""))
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
                    r:EnableMouse(w.extra and true or false)
                    r.extra = w.extra and { d = w.extra, s = w.e } or nil
                    if w.extra then
                        UI.SetIcon(r.icon, w.e.type == "turnin" and "turnin" or (w.e.type == "do" and "do" or "accept"))
                        if w.other then
                            local npc = w.e.npcKey and ns.NPCS[w.e.npcKey]
                            local verb = w.e.type == "turnin" and "Turn in" or (w.e.type == "accept" and "Accept" or "")
                            r.text:SetText(("|cffe8b04a[%s]|r %s %s|cff9d9d9d%s|r"):format(w.extra.name, verb,
                                ns.QuestTitle(w.e.quest, w.extra), npc and (": " .. npc.name) or ""))
                        else
                            r.text:SetText(("|cffe8b04a[Extra]|r %s|cff9d9d9d: %s|r"):format(w.extra.name, w.e.where or w.e.text or ""))
                        end
                        if not r.extraHooked then
                            r.extraHooked = true
                            -- left click: into the trip; right click: not now
                            r:SetScript("OnMouseUp", function(self, button)
                                local x = self.extra
                                if not x then return end
                                if button == "RightButton" then
                                    ns.cdb.extraSnooze = ns.cdb.extraSnooze or {}
                                    ns.cdb.extraSnooze[x.s.uid] = true
                                else
                                    ns.cdb.selected[x.d.key] = true
                                    PL:Replan()
                                end
                                ns.RequestUpdate(0)
                            end)
                            r:SetScript("OnEnter", function(self)
                                if not self.extra then return end
                                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                                GameTooltip:AddLine(self.extra.d.name)
                                GameTooltip:AddLine(self.extra.s.text or "", 1, 1, 1, true)
                                GameTooltip:AddLine("Left-click: add it to the trip", 0.45, 0.85, 0.45)
                                GameTooltip:AddLine("Right-click: not now", 0.6, 0.6, 0.6)
                                GameTooltip:Show()
                            end)
                            r:SetScript("OnLeave", function() GameTooltip:Hide() end)
                        end
                    elseif w.turnin then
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
            for _, l in ipairs(legs) do
                if l.onBoard then l.seconds = T.FlightLeft() or l.seconds end -- in the air: what is left
                total = total + l.seconds
            end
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
                if frame.tipAction then frame.tipBtn:Show() else frame.tipBtn:Hide() end
                y = y + frame.tip:GetStringHeight() + 6
            end
            y = y + 6
        elseif e.inside then
            -- nothing to travel: inside the dungeon
        end

        -- next steps; inside the dungeon: everything else to do in here,
        -- all at once (you meet it in the order the dungeon has, not ours)
        local here = PL.CurrentInstance()
        local inHere = here and e.dungeon == here
        frame.lock:Hide()
        GD.locks = nil
        if inHere then
            local locks = PL.BossLocks(here)
            GD.locks = locks
            if #locks > 0 then
                local lines = {}
                for _, k in ipairs(locks) do
                    local item = (k.boss.text or ""):match("^(.-)%s+%-%s") or "The drop"
                    local q = ns.QuestTitle(k.boss.quest, here)
                    lines[#lines + 1] = ("|cffff6060Before %s|r\n%s only drops if you have %s. Kill %s too early and it is a whole new run.\n|cffffd0d0First:|r"):format(
                        k.name, item, q, k.name)
                    for _, m in ipairs(k.missing) do
                        local t = InsideLine(m)
                        lines[#lines + 1] = "  - " .. (t or "?"):gsub("%s+|cffffb84d%(before you leave%)|r", "")
                    end
                end
                frame.lock.text:SetText(table.concat(lines, "\n"))
                frame.lock:SetHeight(frame.lock.text:GetStringHeight() + 10)
                Place(frame.lock, y + 2)
                frame.lock:Show()
                y = y + frame.lock:GetHeight() + 8
            end
        end
        frame.nextHead:SetText(inHere and "Also in here" or "Up next")
        local shown = 0
        for i = (leaving and idx or idx + 1), #PL.route do
            if shown >= (inHere and 8 or (ns.db.upNext or 4)) then break end
            local n = PL.route[i]
            if not PL.EntryDone(n) and (not inHere or (n.inside and n.dungeon == here)) then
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
                local right
                if inHere then
                    t, right = InsideLine(n)
                    local locked
                    for _, k in ipairs(GD.locks or {}) do
                        if k.boss == n then
                            locked = true
                            GD.hadLock = GD.hadLock or {}
                            GD.hadLock[n.uid] = k.name
                            t = ("|cffff6060%s - not yet: %d thing%s first|r"):format(k.name, #k.missing, #k.missing == 1 and "" or "s")
                            right = "|cffff6060locked|r"
                        end
                    end
                    if not locked and GD.hadLock and GD.hadLock[n.uid] then
                        t = ("|cff73d973Ready for %s|r  %s"):format(GD.hadLock[n.uid], t)
                    end
                end
                if n.dungeon and n.dungeon.extra then t = "|cffe8b04a[Extra]|r " .. t end
                -- about how long to get there (recorded), + a journey
                local est, trip = ns.StepEst(n)
                if est then t = t .. ("  |cff9d9d9d~%s%s|r"):format(ns.Mins(est), trip and " + trip" or "") end
                r.text:SetText(t)
                local np = Where(n)
                r.right:SetText(right or (np and G.ZoneName(np.map)) or (n.inside and "dungeon" or ""))
                local h = math.max(16, r.text:GetStringHeight())
                r:SetHeight(h)
                Place(r, y)
                r:Show()
                y = y + h + 1
            end
        end
        y = y + 4
    end

    -- level warnings (and quests you left for later: /dr later takes them back)
    local warns = {}
    for _, w in ipairs(PL.warnings or {}) do warns[#warns + 1] = w end
    for q in pairs(ns.cdb.later or {}) do
        for _, d in ipairs(PL.Selected()) do
            if d.titles and d.titles[q] and not ns.Quests.IsCompleted(q) then warns[#warns + 1] = { quest = q, dungeon = d, later = true } end
        end
    end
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
            if w.later then
                r.right:SetText("|cff9d9d9dlater (/dr later)|r")
            elseif w.incomplete then
                r.right:SetText("|cff9d9d9dnot complete yet|r")
            elseif w.after then
                r.right:SetText(("|cff9d9d9dafter %s|r"):format(ns.QuestTitle(w.after, w.dungeon)))
            elseif w.early then
                r.right:SetText(("at lvl %d |cff9d9d9d+%d|r"):format(w.level, math.max(0, w.level - level)))
            elseif w.run then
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

-- how far you really walk from a spot to a target: along its way points
-- when it has them (a tunnel under a city: close on the map can be a level
-- above or below you), else straight
function GD.WalkDist(from, p)
    local straight = G.Dist(from, G.Pos(p) or {})
    GD.netPathProbe = true -- (not you walking: leave the deep-way track alone)
    local ok, _, viaNet = pcall(GD.NetPath, from, G.Pos(p))
    GD.netPathProbe = nil
    if ok and viaNet then return viaNet end
    local best
    for _, r in ipairs(GD.Routes(p)) do
        local pts = {}
        for _, v in ipairs(r.list or {}) do pts[#pts + 1] = G.Pos(v) end
        if #pts > 0 then
            local tail = G.Dist(pts[#pts], G.Pos(p) or {})
            -- from the start, or joining half way when you stand on the way
            for i = #pts, 1, -1 do
                local d = G.Dist(from, pts[i])
                if i == 1 or d <= VIA_JOIN then
                    local c = d + tail
                    for k = i, #pts - 1 do c = c + G.Dist(pts[k], pts[k + 1]) end
                    if not best or c < best then best = c end
                end
            end
        end
    end
    return best or straight
end

----------------------------------------------------------------------
-- The way points of all targets as one net of paths you can walk both
-- ways: standing on any of them (coming out of a dungeon, say), the arrow
-- follows them to whichever target, also one that has no way of its own
-- from there. Close on the map is not close on foot in a tunnel under a
-- city: a quest giver a level up is reached by the way the ways go.
----------------------------------------------------------------------
local NET_ON = 15     -- yards: this close to a path, you are on it
local NET_LINK = 12   -- yards: points (and targets) this close are one place
local OPEN_ON = 40    -- yards: on a way in open country (you never walk it exactly)
local OPEN_ENTRY = 160 -- yards: further off such a way: still walk over to it
local OPEN_JOIN = 80  -- yards: off a way in open country: walk to the best point ahead
-- a way across open land with nothing to go round (no label like "Around
-- Gol'Bolar Quarry"): gone off it far (mining, a fight), still back to
-- the best point ahead - never all the way back to where it starts
local OPEN_FAR = 1200
local WIDE_SKIP = 30   -- yards out of your way for a point: it is behind you
-- ways deep below where you walk (the tunnel under Ironforge): walking
-- over them up in the city must not count as being on them
local function DeepKey(k)
    for _, prefix in ipairs(ns.VIA_DEEP or {}) do
        if k:sub(1, #prefix) == prefix then return true end
    end
end

local netCache, netSig
local function NetSig(db)
    local n, sig = 0, 0
    for k, list in pairs(db) do n = n + 1; sig = sig + #list + #k end
    return n .. ":" .. sig
end
local BuildWayNet
local function WayNet()
    -- (some ways are only for a level and up: a new level, a new net)
    local sig = NetSig(ns.db.vias or {}) .. ":" .. (UnitLevel("player") or 0)
    if not netCache or netSig ~= sig then
        netCache, netSig = { BuildWayNet() }, sig
        GD.toGoal = {}
    end
    return netCache[1], netCache[2], netCache[3]
end

function BuildWayNet()
    local db, seed = ns.db.vias or {}, ns.VIAS or {}
    local keys = {}
    for k in pairs(seed) do keys[k] = true end
    for k in pairs(db) do keys[k] = true end
    local nodes, edges = {}, {}
    local rid, starts, inFrom = 0, {}, {}
    local open, label, deep, alt
    local function Node(v, kind)
        local pos = G.Pos(v)
        if not pos then return end
        nodes[#nodes + 1] = { pos = pos, v = { map = v.map, x = v.x, y = v.y, note = v.note }, kind = kind,
            route = rid, open = open, label = label, deep = deep, wide = open and not label and not deep, alt = alt }
        return #nodes
    end
    local function Edge(a, b, both)
        if not (a and b) or a == b then return end
        edges[#edges + 1] = { a, b, G.Dist(nodes[a].pos, nodes[b].pos), both }
    end
    for k in pairs(keys) do
        local list = db[k]
        if list == nil then list = seed[k] end
        -- (a way for higher levels only: the left side of Thoradin's Wall)
        local minLevel = (ns.VIA_MINLEVEL or {})[k]
        if minLevel and (UnitLevel("player") or 1) < minLevel then list = nil end
        if list and #list > 0 then
            rid = rid + 1
            starts[rid] = BaseKey(k)
            open = (ns.VIA_OPEN or {})[BaseKey(k)] or (ns.VIA_OPEN or {})[k] or nil
            label = (ns.VIA_LABEL or {})[k] or (ns.VIA_LABEL or {})[BaseKey(k)]
            deep = DeepKey(k)
            alt = (ns.VIA_ALT or {})[k] or nil
            local prev
            local both = (ns.VIA_BOTH or {})[k] or nil
            for j, v in ipairs(list) do
                local i = Node(v, j == 1 and "start" or "mid"); Edge(prev, i, both); prev = i
            end
            local m, x, y = (BaseKey(k) or ""):match("^(%d+):([%d%.]+):([%d%.]+)")
            -- (a branch that "joins" another way ends on it, not at the target)
            if m and not list.joins then Edge(prev, Node({ map = tonumber(m), x = tonumber(x), y = tonumber(y) }, "goal"), both) end
        end
    end
    -- a way in from outside: a start that is not at another way's target
    -- (the top of a tunnel, not a quest giver half way down it)
    for _, n in ipairs(nodes) do
        if n.kind == "start" then
            n.entry = true
            for _, o in ipairs(nodes) do
                if o.kind == "goal" and G.Dist(n.pos, o.pos) <= NET_LINK then n.entry = false break end
            end
            -- (a way that is one choice of several - from Southshore, when
            -- you may come by Refuge Pointe as well - never sends you to its start)
            if n.entry and not n.alt then inFrom[starts[n.route]] = true end
        end
    end
    for a = 1, #nodes do
        for b = a + 1, #nodes do
            if G.Dist(nodes[a].pos, nodes[b].pos) <= NET_LINK then Edge(a, b, true) end
        end
    end
    return nodes, edges, inFrom -- inFrom[target key]: it has a way in from outside
end

-- how far it is from every point of the net to the goal (walking the ways
-- forward; backward ten times dearer), worked out once per goal
local function ToGoal(goal)
    local nodes, edges = WayNet()
    GD.toGoal = GD.toGoal or {}
    local key = ("%d:%.1f:%.1f"):format(goal.cont or 0, goal.wx or 0, goal.wy or 0)
    if GD.toGoal[key] then return GD.toGoal[key] end
    local radj = {}
    local function R(to, from, c) radj[to] = radj[to] or {}; radj[to][#radj[to] + 1] = { from, c } end
    for _, e in ipairs(edges) do
        R(e[2], e[1], e[3])                      -- walk a -> b
        R(e[1], e[2], e[3] * (e[4] and 1 or 10)) -- walk b -> a
    end
    local dist, done = {}, {}
    for i, n in ipairs(nodes) do
        local d = G.Dist(n.pos, goal)
        if d <= NET_LINK then dist[i] = d end
    end
    while true do
        local u, best
        for k, d in pairs(dist) do if not done[k] and (not best or d < best) then u, best = k, d end end
        if not u then break end
        done[u] = true
        for _, l in ipairs(radj[u] or {}) do
            local v, c = l[1], l[2]
            if not done[v] and (not dist[v] or best + c < dist[v]) then dist[v] = best + c end
        end
    end
    GD.toGoal[key] = dist
    return dist
end

-- the way through the net from you to the goal: list of points, and how far
local function NetPath(me, goal)
    if not (me and goal) then return end
    local nodes, edges = WayNet()
    if #nodes == 0 then return end
    -- a way is made in one direction: walked backwards it may be a drop you
    -- cannot climb, so that costs ten times as much (used when it is all
    -- there is, like the bridge out of the dungeon)
    local BACK = 10
    -- (the links of the net: built once per net, copied per search - the
    -- search adds you and the goal to it)
    if GD.adjFor ~= edges then
        local base = {}
        local function L(a, b, c, back)
            base[a] = base[a] or {}; base[a][#base[a] + 1] = { b, c, c }
            base[b] = base[b] or {}; base[b][#base[b] + 1] = { a, c * (back or 1), c }
        end
        for _, e in ipairs(edges) do L(e[1], e[2], e[3], not e[4] and BACK or 1) end
        GD.adjFor, GD.adjBase = edges, base
    end
    local base = GD.adjBase
    local adj = setmetatable({}, { __index = function(_, k) return base[k] end })
    local function Own(k) -- (a copy before adding to it: the base stays as it is)
        local t = rawget(adj, k)
        if not t then
            t = {}
            for i, v in ipairs(base[k] or {}) do t[i] = v end
            rawset(adj, k, t)
        end
        return t
    end
    local function Link(a, b, c, back)
        local ta, tb = Own(a), Own(b)
        ta[#ta + 1] = { b, c, c }
        tb[#tb + 1] = { a, c * (back or 1), c }
    end
    local START, GOAL = 0, -1
    -- you: on a path when you stand by a stretch of it. A stretch deep below
    -- counts only when you came along the way to it (from its top, or from
    -- the stretch you were on a moment ago) - not when you walk over it
    local on = false
    local track = GD.deepTrack
    if track and GetTime() - track.t > 15 then track = nil end
    local nowDeep = {}
    local function DeepOK(e)
        local a, b = nodes[e[1]], nodes[e[2]]
        if not (a.deep or b.deep) then return true end
        if (a.kind == "start" and a.entry) or (b.kind == "start" and b.entry) then return true end
        return track and (track.nodes[e[1]] or track.nodes[e[2]]) and true or false
    end
    for _, e in ipairs(edges) do
        local A, B = nodes[e[1]].pos, nodes[e[2]].pos
        if A.cont == me.cont and B.cont == me.cont and DeepOK(e) then
            local ax, ay, bx, by = A.wx, A.wy, B.wx, B.wy
            local dx, dy = bx - ax, by - ay
            local L2 = dx * dx + dy * dy
            local t = L2 > 0 and math.max(0, math.min(1, ((me.wx - ax) * dx + (me.wy - ay) * dy) / L2)) or 0
            local px, py = ax + t * dx, ay + t * dy
            local off = math.sqrt((me.wx - px) ^ 2 + (me.wy - py) ^ 2)
            local openEdge = nodes[e[1]].open and nodes[e[2]].open
            if off <= (openEdge and OPEN_ON or NET_ON) then
                on = true
                nowDeep[e[1]] = true; nowDeep[e[2]] = true
                -- back toward the start of a one-way stretch costs more too
                adj[START] = adj[START] or {}
                local toA, toB = off + t * e[3], off + (1 - t) * e[3]
                table.insert(adj[START], { e[1], off + t * e[3] * (e[4] and 1 or BACK), toA })
                table.insert(adj[START], { e[2], toB, toB })
            end
        end
    end
    -- near a way in open country (on it or not): straight to any point of it
    -- close by. The search then takes the one with the least left to walk:
    -- always one ahead, never one you have passed - and once you are past
    -- what the way goes round, a shortcut on (not along its edge)
    for i, n in ipairs(nodes) do
        if n.open and n.kind ~= "goal" and n.pos.cont == me.cont then
            local d = G.Dist(me, n.pos)
            if d <= OPEN_JOIN then
                on = true
                adj[START] = adj[START] or {}
                table.insert(adj[START], { i, d, d })
            end
        end
    end
    -- remember where in the deep ways you are (and the points next to it)
    if next(nowDeep) and not GD.netPathProbe then
        -- (the stretches you are on, and points on the same spot: where one
        -- way ends and the next begins - the swim and the way up from it)
        local near = {}
        for i in pairs(nowDeep) do near[i] = true end
        for _, e in ipairs(edges) do
            if e[3] <= NET_LINK then
                if nowDeep[e[1]] then near[e[2]] = true end
                if nowDeep[e[2]] then near[e[1]] = true end
            end
        end
        GD.deepTrack = { t = GetTime(), nodes = near }
    end
    if not on then return end
    local reach = false
    for i, n in ipairs(nodes) do
        local d = G.Dist(n.pos, goal)
        if d <= NET_LINK then Link(i, GOAL, d); reach = true end
    end
    if not reach then return end
    -- Dijkstra (a few dozen points)
    local dist, real, prev, done = { [START] = 0 }, { [START] = 0 }, {}, {}
    while true do
        local u, best
        for k, d in pairs(dist) do if not done[k] and (not best or d < best) then u, best = k, d end end
        if not u or u == GOAL then break end
        done[u] = true
        for _, l in ipairs(adj[u] or {}) do
            local v, c, len = l[1], l[2], l[3]
            if not done[v] and (not dist[v] or best + c < dist[v]) then
                dist[v], real[v], prev[v] = best + c, real[u] + len, u
            end
        end
    end
    if not dist[GOAL] then return end
    local path, k = {}, prev[GOAL]
    while k and k ~= START do table.insert(path, 1, nodes[k]); k = prev[k] end
    return path, real[GOAL]
end
GD.NetPath = NetPath

-- off the net (back from a hearthstone or the graveyard): the way in that
-- gets you there soonest, and the first point to walk to
local function NetEntry(me, goal)
    local nodes = WayNet()
    local best, bestCost
    local toGoal = ToGoal(goal)
    for i, n in ipairs(nodes) do
        if n.entry and n.pos.cont == me.cont then
            local d = toGoal[i]
            if d then
                local c = G.Dist(me, n.pos) + d
                if not bestCost or c < bestCost then best, bestCost = n, c end
            end
        end
    end
    return best, bestCost
end
GD.NetEntry = NetEntry

-- what the arrow says on a way with a name ("Around Gol'Bolar Quarry to
-- Earthseer Farsen"); a name with %s puts the target there itself
local function LabelText(label, target)
    if label:find("%s", 1, true) then return label:format(target) end
    return ("%s to %s"):format(label, target)
end

-- "Way to X (3/12)": which point of the whole way you are heading for, out
-- of all of them - counting up as you go (the total is the most points
-- left seen on the way to this target, so it holds still)
local wayCount = {}
local function WayStep(target, i, left)
    local key = ("%s:%.1f:%.1f"):format(tostring(target.map), target.x or 0, target.y or 0)
    local c = wayCount[key]
    if not c or left - i + 1 > c then c = left - i + 1 end
    wayCount[key] = c
    return c - (left - i), c
end

-- how far it is from a point of a way on to the end of it (the target):
-- the arrow and "Getting there" give the time for all of it, not just to
-- the next point
local viaRest = {}
local function RestKey(map, x, y) return ("%s:%.2f:%.2f"):format(tostring(map), x or 0, y or 0) end
function GD.RestFor(map, x, y) return viaRest[RestKey(map, x, y)] end
local function PathRest(path, i, goalPos)
    local rest = 0
    for k = i, #path - 1 do rest = rest + G.Dist(path[k].pos, path[k + 1].pos) end
    local last = path[#path]
    if last and goalPos and last.pos.cont == goalPos.cont then rest = rest + G.Dist(last.pos, goalPos) end
    return rest
end

local VIA_CLOSE = 20 -- yards: right by the target - no way to follow
local function ViaTarget(p)
    local routes = GD.Routes(p)
    local me = G.PlayerPos()
    if not me then return end
    local here = G.Pos(p)
    if here and here.cont == me.cont and G.Dist(me, here) < VIA_CLOSE then return end
    -- on the net of ways already: follow it, whatever way it was made for
    local goalPos = G.Pos(p)
    local path = goalPos and G.Dist(me, goalPos) > VIA_REACH and NetPath(me, goalPos)
    if path then
        -- on a wide way in open land: a point you would have to turn back
        -- for (you went round mobs, it is beside or behind you) is passed -
        -- the next one is about as quick to walk to from here
        local first = 1
        while path[first + 1] and path[first].wide and path[first + 1].wide do
            local a, b = path[first].pos, path[first + 1].pos
            local detour = G.Dist(me, a) + G.Dist(a, b) - G.Dist(me, b)
            if detour <= WIDE_SKIP then break end
            first = first + 1
        end
        for i, n in ipairs(path) do
            -- in open country a point is passed a bit sooner (you rarely hit it)
            if i >= first and G.Dist(me, n.pos) > (n.open and 12 or VIA_REACH) then
                local name = n.label and LabelText(n.label, p.name or "the target")
                    or ("Way to %s (%d/%d)"):format(p.name or "the target", WayStep(p, i, #path))
                if n.v.note then name = n.v.note .. "  |cff9d9d9d(" .. name .. ")|r" end
                viaRest[RestKey(n.v.map, n.v.x, n.v.y)] = PathRest(path, i, goalPos)
                return n.pos, { map = n.v.map, x = n.v.x, y = n.v.y, via = true, name = name }
            end
        end
        return -- at the last point: the target itself
    end
    -- a bit off a way in open country (more than OPEN_JOIN): walk to the
    -- nearest good point of it - not across what it goes around (only
    -- points close by count, so never one on the far side of a quarry)
    if goalPos then
        local best, bestCost
        local toGoal = ToGoal(goalPos)
        -- (far off a wide way: back to it near where you left it - a bit
        -- ahead is fine, but no short cut over to a point far along it,
        -- the way may go round a ridge in between)
        local nearW
        for i, n in ipairs((WayNet())) do
            if n.wide and n.kind ~= "goal" and n.pos.cont == me.cont and toGoal[i] then
                local d = G.Dist(me, n.pos)
                if not nearW or d < nearW then nearW = d end
            end
        end
        for i, n in ipairs((WayNet())) do
            if n.open and n.kind ~= "goal" and n.pos.cont == me.cont then
                local d = G.Dist(me, n.pos)
                if d <= OPEN_ENTRY or (n.wide and d <= OPEN_FAR and nearW and d <= nearW + 150) then
                    local rest = toGoal[i]
                    if rest and (not bestCost or d + rest < bestCost) then best, bestCost = n, d + rest end
                end
            end
        end
        if best and bestCost < G.Dist(me, goalPos) * 3 then
            local name = best.label and LabelText(best.label, p.name or "the target")
                or ("Way to %s"):format(p.name or "the target")
            if best.v.note then name = best.v.note .. "  |cff9d9d9d(" .. name .. ")|r" end
            viaRest[RestKey(best.v.map, best.v.x, best.v.y)] = bestCost - G.Dist(me, best.pos)
            return best.pos, { map = best.v.map, x = best.v.x, y = best.v.y, via = true, name = name }
        end
    end
    if #routes == 0 then return end
    -- not on the net: in by the nearest way in (not down to where one of
    -- the ways starts deep inside), or straight when that is no detour
    -- (only for a target down in there: one with a way in from outside; a
    -- target that only has a way out to it - the king - is walked to straight)
    local _, _, inFrom = WayNet()
    local down = false
    for _, r in ipairs(routes) do if inFrom[BaseKey(r.key)] then down = true end end
    if goalPos and down then
        local entry, cost = NetEntry(me, goalPos)
        -- (a target deep below: always by the way in, never straight down)
        local deepGoal = false
        for _, r in ipairs(routes) do if DeepKey(r.key) then deepGoal = true end end
        if entry and (deepGoal or cost < G.Dist(me, goalPos) * 3) then
            viaRest[RestKey(entry.v.map, entry.v.x, entry.v.y)] = math.max(0, cost - G.Dist(me, entry.pos))
            return entry.pos, { map = entry.v.map, x = entry.v.x, y = entry.v.y, via = true,
                name = ("Way to %s (the way in)"):format(p.name or "the target") }
        end
    end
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
    if not down then return end -- off the net, and no way in from outside: straight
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
GD.ViaTarget = ViaTarget

function GD.TargetPosForTest(e) return TargetPos(e) end
function GD.StepPartsForTest(e) return StepParts(e) end
-- the button: you are on the other side than the guide thinks
function GD.OtherSide()
    local d = PL.CurrentInstance()
    local w = d and ns.WINGS and ns.WINGS[d.key]
    if not w then return end
    ns.cdb.runWing = ns.cdb.runWing or {}
    local rw = ns.cdb.runWing[d.key] or {}
    ns.cdb.runWing[d.key] = rw
    local now = PL.CurrentWing(d) or rw.entered or "orange"
    local other = now == "orange" and "purple" or "orange"
    rw.manual, rw.manualAt = other, nil
    rw.manualAt = (function()
        local w2 = ns.WINGS[d.key]
        local sub = (((GetSubZoneText and GetSubZoneText()) or "") .. " " .. ((GetMinimapZoneText and GetMinimapZoneText()) or "")):lower()
        for k, side in pairs(w2.subzones) do if sub:find(k, 1, true) then return side end end
    end)()
    if not rw.entered or rw.entered == now then rw.entered = other end
    ns.Print("you are on %s - the order inside is changed for it.", w.sides[other])
    PL:Replan(); ns.RequestUpdate(0)
end
function GD._OnTheWayForTest() return OnTheWay(PL.Current and PL.Current(), nil) end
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
local FM_NEAR = 400 -- yards: the flight master is the one to target
function GD.FlightTargetNpc()
    local l = legs and legs[1]
    if not l then return end
    -- (walking up to him, or standing by him with the flight next)
    local f = (l.kind == "walk" and l.to and l.to.isFlight and l.to)
        or (l.kind == "fly" and not l.onBoard and l.from and l.from.isFlight and l.from)
    if not (f and f.npc) then return end
    local me = G.PlayerPos()
    if not (me and G.Dist(me, f) <= FM_NEAR) then return end
    -- (his place as the route has it: the distance from that, not from map
    -- numbers worked out again - Guthrum at Aerie Peak came out 2364 yd off)
    return { name = f.npc, map = f.map, x = f.x, y = f.y, pos = f }
end

-- the dungeon whose way through to offer: the one you are in, or the one
-- the step takes you into
function GD.WayDungeon()
    local d = PL.CurrentInstance and PL.CurrentInstance()
    if not d and current and current.type == "enter" then d = current.dungeon end
    if d and ns.RUN_WAY and ns.RUN_WAY[d.key] then return d end
end
-- a faction followed in the rep window that you farm now: in your list,
-- below Exalted (looked up every 10 s at most)
local repSeen, repSeenAt = false, -100
function GD.RepFaction()
    if GetTime() - repSeenAt < 10 then return repSeen end
    repSeenAt, repSeen = GetTime(), false
    for _, t in pairs(ns.REP_TRACK or {}) do
        local st = Q.RepInfo(t.faction)
        if (st and st < 8) or (t.dungeonKey and ns.cdb.selected[t.dungeonKey]) then repSeen = true break end
    end
    return repSeen
end
function GD.ToggleRep()
    local shown = DungeonReadyRep and DungeonReadyRep:IsShown()
    ns.cdb.repShown = not shown
    if shown and DungeonReadyRep then DungeonReadyRep:Hide() end
    ns.ItemPopup.RepUpdate()
end
function GD:UpdateTargetButton()
    if frame and frame.wayBtn then frame.wayBtn:SetShown(GD.WayDungeon() ~= nil) end
    if frame and frame.repHead then
        local on = GD.RepFaction() and true or false
        frame.repHead:SetShown(on)
        frame.pick:ClearAllPoints()
        frame.pick:SetPoint("RIGHT", on and frame.repHead or frame.gear, "LEFT", -6, 0)
    end
    local tb = frame and frame.targetBtn
    if not tb then return end
    local show = frame:IsShown() and not ns.cdb.collapsed and current ~= nil and frame.btns:IsShown()
    -- the macro follows the step even when the button is hidden (key binding)
    local npc = current and ns.Marker and ns.Marker.WantedNpc()
    -- (on the way to a flight master, close by: him, not the quest NPC far
    -- away at the end - Lanie Reed at Thorium Point, not Talonaxe)
    local fm = GD.FlightTargetNpc()
    tb.fmName = fm and fm.name or nil
    if fm then npc = fm end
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
    local p = npc.pos or (npc.map and npc.x and G.Pos(npc))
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

local ALT_CLOSE = 300 -- seconds: two ways this close are "about as quick"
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
    -- (in Blackrock Mountain already: straight there, no way round by a pass)
    local real, rp = BRMReal(e, me)
    if real and rp then
        legs = { { kind = "walk", from = me, to = rp, seconds = G.Dist(me, rp) / 7 } }
        rp.name = rp.name or name
        return
    end
    legs = T.Route(me, target, name)
    -- two ways about as quick, each with a flight path of its own (the boat
    -- to Southshore, or on foot by Refuge Pointe): you choose, once
    local pickKey = e.uid
    local avoid = ns.cdb.routeAvoid and ns.cdb.routeAvoid[pickKey]
    if avoid then legs = T.Route(me, target, name, avoid) or legs end
    GD.altOffer = nil
    if not avoid and legs and not (ns.cdb.routeAsked and ns.cdb.routeAsked[pickKey]) then
        local ports
        for _, l in ipairs(legs) do
            if (l.kind == "boat" or l.kind == "zeppelin") and l.from and l.from.portKey then
                ports = ports or {}
                ports[l.from.portKey] = true
            end
        end
        local alt = ports and T.Route(me, target, name, { ports = ports })
        if alt then
            local function Sum(L) local t = 0 for _, l in ipairs(L) do t = t + (l.seconds or 0) end return t end
            local function Learns(L)
                local o, ids = {}, {}
                for _, l in ipairs(L) do
                    if l.to and l.to.learn and l.to.id and not ids[l.to.id] then ids[l.to.id] = true; o[#o + 1] = l.to end
                end
                return o, ids
            end
            local a, b = Sum(legs), Sum(alt)
            local la, ia = Learns(legs)
            local lb, ib = Learns(alt)
            local differ = #la ~= #lb
            for id in pairs(ia) do if not ib[id] then differ = true end end
            if differ and math.abs(b - a) <= ALT_CLOSE then
                GD.altOffer = { key = pickKey, target = name,
                    main = { legs = legs, secs = a, learn = la }, alt = { legs = alt, secs = b, learn = lb },
                    avoid = { ports = ports } }
            end
        end
    end
    -- to a point of a way: the rest of the way to the end counts too
    if place and place.via and legs and legs[#legs] then
        local rest = GD.RestFor(place.map, place.x, place.y)
        local sp = T.SpeedNow and T.SpeedNow() or 7
        if rest and sp > 0 then legs[#legs].seconds = (legs[#legs].seconds or 0) + rest / sp end
    end
    -- a flight path you are on your way to learn stays the next stop until
    -- you have it - also when you get so close to it that the route no
    -- longer thinks it worth a stop (Gyll, up above the docks)
    -- (kept per character, so a /reload on the way does not lose it)
    ns.cdb.learnStop = ns.cdb.learnStop or {}
    local stops = ns.cdb.learnStop
    for _, l in ipairs(legs or {}) do
        local t = l.to
        if t and t.isFlight and t.learn and t.id and not stops[t.id] then
            stops[t.id] = { map = t.map, x = t.x, y = t.y, name = t.name, npc = t.npc, full = t.full,
                id = t.id, isFlight = true, learn = true }
        end
    end
    -- and one you are right by (300 yd) that you do not have: learn it first,
    -- whatever the route thought of it
    if T.FlightsLearned() and ns.db.learnFlights ~= false and T.TaxiSeen(me.cont) then
        local nf, _, nid = T.UnknownFlightNear(me, 300)
        local np = nf and G.Pos(nf)
        if np and np.cont == me.cont and not stops[nid] then
            stops[nid] = { map = np.map, x = np.x, y = np.y, name = nf.name, npc = T.FlightNpc(nid),
                full = nf.full, id = nid, isFlight = true, learn = true }
        end
    end
    -- the side trip back by air (you chose "learn the flight path there and
    -- fly back"): now that it is time, that flight path first, however far
    local st = ns.cdb.sideTrip
    if st and st.mode == "fly" and st.flyFp and PL.side and e.dungeon == PL.sideDungeon
        and not ns.cdb.known[st.flyFp.id] and not stops[st.flyFp.id] then
        local f = st.flyFp
        stops[f.id] = { map = f.map, x = f.x, y = f.y, name = f.name, npc = T.FlightNpc(f.id),
            id = f.id, isFlight = true, learn = true, keep = true }
    end
    for id, fp in pairs(stops) do
        local fpPos = G.Pos(fp)
        if ns.cdb.known[id] or not T.HasFlight(id) or not fpPos or fpPos.cont ~= me.cont
            or (G.Dist(me, fpPos) > 1500 and not fp.keep) then
            stops[id] = nil
        elseif legs and legs[1] then
            local there = false
            for _, l in ipairs(legs) do if l.to and l.to.id == id then there = true end end
            if not there then
                for _, k in ipairs({ "name", "npc", "full", "id", "isFlight", "learn" }) do fpPos[k] = fp[k] end
                table.insert(legs, 1, { kind = "walk", from = me, to = fpPos, seconds = G.Dist(me, fpPos) / 7 })
                legs[2].from = fpPos
            end
        end
    end
    -- a flight path just past the target (Moonglade: Remulos is on the way
    -- to it): the target first - the flight path when you leave
    local tp = G.Pos(target)
    if legs and tp and tp.cont == me.cont and #legs > 1 then
        local keep, dropped = {}, false
        for i, l in ipairs(legs) do
            local t = l.to
            local fpp = t and t.learn and t.isFlight and G.Pos(t)
            if fpp and i < #legs and G.Dist(me, tp) < G.Dist(me, fpp) and G.Dist(tp, fpp) < 800 then
                stops[t.id] = nil
                dropped = true
            else
                -- (only after a leg taken out: a flight's start is the flight
                -- master, not "your position" - the arrow needs him)
                if dropped then l.from = (#keep > 0) and keep[#keep].to or me end
                dropped = false
                keep[#keep + 1] = l
            end
        end
        legs = keep
    end
    -- a flight master near the target that you do not have yet
    frame.tipText = nil
    local fp, dist = T.FlightsLearned() and T.UnknownFlightNear(target, 500)
    if not T.FlightsLearned() then
        frame.tipText = "Tip: talk to any flight master and open the flight map once, so Dungeon Ready knows which flight paths you have."
    elseif fp then
        -- (a stop of the trip already when it is on the way: no tip then)
        local inTrip = false
        for _, l in ipairs(legs or {}) do if l.to and l.to.learn and l.to.name == fp.name then inTrip = true end end
        if not inTrip then
            frame.tipText = ("|cffffd100Get the flight path at %s|r (you do not have it) - it saves a long way back."):format(fp.name)
        end
    end
    -- leaving for somewhere far: a flight master here you do not have yet
    frame.tipAction = nil
    local fpd = GD.fpDetour
    if fpd and (ns.cdb.known[fpd.id] or fpd.step ~= e.uid) then GD.fpDetour, fpd = nil, nil end
    if fpd then
        -- added to the trip: up to the flight master first, on from there
        local after = T.Route(G.Pos(fpd), target, name) or {}
        legs = { { kind = "walk", from = me, to = fpd, seconds = fpd.seconds } }
        for _, l in ipairs(after) do
            if not (l.kind == "walk" and l.to and l.to.id == fpd.id) then legs[#legs + 1] = l end
        end
    elseif not frame.tipText then
        local lf = T.LeaveFlightTip(me, target, legs)
        if lf then
            frame.tipText = ("|cffffd100Before you leave %s: get the %s flight path|r - you do not have it. "
                .. "About %s %s from here%s.  |cffe8b04aClick to add it to your trip.|r"):format(
                G.ZoneName(G.ZoneAt(me)), lf.name or "?", T.Duration(lf.seconds),
                T.HasMount() and "riding" or "running",
                lf.hearth and ", and you can use your hearthstone from up there" or ", and fly on from there")
            lf.step = e.uid
            frame.tipAction = lf
        end
    end
    if T.lastCave then
        frame.tipText = ("This is inside a cave (|cffffd100%s|r). Find its entrance - Dungeon Ready remembers it once you walk in (or type /dr pass at the entrance)."):format(G.ZoneName(T.lastCave))
    end
end

function GD:Tick()
    if not frame:IsShown() then return end
    -- (came near the flight master, or left him: the button follows)
    local fm = GD.FlightTargetNpc()
    local tb = frame.targetBtn
    if tb and (fm and fm.name or nil) ~= tb.fmName and not InCombatLockdown() then GD:UpdateTargetButton() end
    GD:TargetRange()
    -- walked into a dungeon (or out): the arrow goes (or comes back) at once
    local inside = PL.CurrentInstance() and true or false
    if inside ~= GD.wasInside then
        GD.wasInside = inside
        GD.dirtyLegs = true
        GD:SetWaypoint(false)
    end
    -- released (or alive again): the arrow to your corpse, or back
    local ghost = GD.CorpsePos() and true or false
    if ghost ~= (GD.atCorpse or false) then GD:SetWaypoint(false) end
    if ghost then return end
    local e = PL.Current()
    -- a step text that changes when you come close (the climb up the wall)
    if e and e == current and (e.nearText or e.tipNear) then
        local k = tostring((StepText(e))) .. tostring((StepTip(e)))
        if k ~= GD.textKey then
            GD.textKey = k
            GD:Layout()
            if e.arrowTip then GD:SetWaypoint(false) end
        end
    end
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
    -- (on board or not is part of it: the arrow leaves the flight master the
    -- moment you take off)
    local legKey = l1 and (("%s:%.1f:%.1f:%s:%s"):format(tostring(l1.map), l1.x or 0, l1.y or 0,
        tostring(G.ZoneOf(me2 and me2.map)), tostring(GD.wasOnTaxi))) or nil
    -- (the kind of the first leg changed - the hearthstone used, a flight
    -- taken: the arrow follows, also on a step with spots)
    local kind1 = legs and legs[1] and legs[1].kind or nil
    local kindChanged = kind1 ~= GD.wpKind1
    GD.wpKind1 = kind1
    -- (at the way into Blackrock Mountain or not: the arrow goes on inside)
    local brmNear = BRMReal(current, me2) and true or false
    if brmNear ~= GD.brmNear then kindChanged = true end
    GD.brmNear = brmNear
    if kindChanged or GD.wpHearth and kind1 ~= "hearth" then GD:Layout(); GD:SetWaypoint(false)
    elseif legs and before ~= #legs then GD:Layout(); GD:SetWaypoint(false)
    elseif legKey ~= GD.legKey and not (current and current.spots) then GD:Layout(); GD:SetWaypoint(false)
    elseif GD.followVia then GD:SetWaypoint(false) end -- along a swim / a way up to a flight master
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
    t = t:gsub("^Go to:%s*", ""):gsub("^Pick up ", ""):gsub("^Kill ", ""):gsub("^Talk to ", ""):gsub("^%d+ x ", ""):gsub("^%d+ ", "")
    return t
end

-- how far you are with this objective, from the quest log: "Carved Stone Urn: 1/4"
function Progress(e)
    return Q.ObjectiveFor(e)
end
GD.Progress = Progress

local function ArrowLabel(e, spot, checked)
    local text, done = Progress(e)
    -- (a spot tied to one objective - the towers: that one's own line)
    local sp = spot and e.spots and e.spots[spot]
    if sp and sp.obj then
        local o = (Q.Objectives(e.quest) or {})[sp.obj]
        if o then text, done = o.text, o.done end
    end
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
    if not (center and me.cont == center.cont) then return end
    -- (close to any of the spots, not just the first: Chillwind Chimaeras
    -- all over Winterspring - the step's own place is only one of them)
    local near = G.Dist(me, center) <= SPOT_NEAR
    if not near then
        for _, sp in ipairs(e.spots) do
            local p = G.Pos({ map = e.map, x = sp[1], y = sp[2] })
            if p and G.Dist(me, p) <= SPOT_NEAR then near = true break end
        end
    end
    if not near then return end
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
    -- spots tied to an objective that is done: never again
    local objs = Q.Objectives(e.quest) or {}
    local gone = {}
    for i, sp in ipairs(e.spots) do
        if sp.obj and objs[sp.obj] and objs[sp.obj].done then gone[i] = true; v[i] = true end
    end
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    if n >= #e.spots then
        wipe(v); n = 0
        for i in pairs(gone) do v[i] = true; n = n + 1 end
        if n >= #e.spots then return end
    end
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
-- dead and released: the arrow goes to your corpse first (as other
-- addons do); back to the plan when you are alive again
function GD.CorpsePos()
    if not (UnitIsGhost and UnitIsGhost("player")) then return end
    local map = G.Player()
    if map and C_DeathInfo and C_DeathInfo.GetCorpseMapPosition then
        local ok, v = pcall(C_DeathInfo.GetCorpseMapPosition, map)
        if ok and v then
            local x, y = v.x, v.y
            if v.GetXY then x, y = v:GetXY() end
            if x and y and (x > 0 or y > 0) then return { map = map, x = x * 100, y = y * 100 } end
        end
    end
    local d = ns.cdb.deathPos
    if d and d.map then return d end
end

function GD:SetWaypoint(announce)
    local corpse = GD.CorpsePos()
    -- (a step only the dead can do - Franclorn: go there as a spirit; and
    -- remember where to rise afterwards)
    if corpse and current and current.ghost and not ns.Quests.StepDone(current) then
        if current.rise then ns.cdb.riseAt = current.rise end
        corpse = nil
    end
    if corpse and ns.cdb.riseAt then
        local r = ns.cdb.riseAt
        GD.followVia = nil
        GD.atCorpse = true
        ns.Waypoint.Set(r.map, r.x, r.y, r.text, announce, 5)
        return
    end
    -- (alive, and the step wants you dead first: where to die)
    if not corpse and current and current.dieAt and not ns.Quests.StepDone(current)
        and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then
        local d = current.dieAt
        GD.followVia = nil
        GD.atCorpse = nil
        ns.Waypoint.Set(d.map, d.x, d.y, d.text, announce, 4)
        return
    end
    if corpse then
        GD.followVia = nil
        GD.atCorpse = true
        ns.Waypoint.Set(corpse.map, corpse.x, corpse.y, "Your corpse", announce, 10)
        return
    end
    GD.atCorpse = nil
    GD.followVia = nil
    -- inside a dungeon there is no map to point on: no arrow, no marks
    if PL.CurrentInstance() then
        spotKey = nil
        ns.Waypoint.Clear()
        return
    end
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
    -- (in Blackrock Mountain: the step is put at the way in from Burning
    -- Steppes - once there, the arrow goes on to where it really is)
    local real = BRMReal(current, G.PlayerPos and G.PlayerPos())
    if real then
        ns.Waypoint.Set(real.map, real.x, real.y, StepText(current) or "Here", announce, 15)
        return
    end
    -- (the hearthstone first: not the flight master at the other end yet -
    -- in Booty Bay, "Flight master: Gadgetzan" made no sense)
    local h = legs and legs[1]
    GD.wpHearth = nil
    if h and h.kind == "hearth" and h.to and h.to.map then
        GD.wpHearth = true
        GD.followVia = nil
        local where = h.to.name or "your inn"
        ns.Waypoint.Set(h.to.map, h.to.x, h.to.y, ("Use your Hearthstone first (%s)"):format(where), announce)
        return
    end
    local p, pl
    for _, l in ipairs(legs or {}) do
        -- walk: where you walk to; fly / boat: the flight master or dock to go to
        -- (a swim you do yourself: once at the water, on to where you land)
        local dest = (l.kind == "walk" or l.kind == "swim") and l.to
            or (l.kind ~= "hearth" and not l.onBoard and l.from) or nil
        -- (a flight master's place may be only roughly known - still the one
        -- to go to, not the quest NPC after the flight)
        if dest and dest.map and (not dest.approx or dest.isFlight) and dest.name ~= "your position" then p, pl = dest, l break end
    end
    local final = not p
    if not p and current then p = Where(current) end
    if not p then
        if current and current.trade then ns.Waypoint.Clear() end -- a thing to buy: no place to point at
        return
    end
    -- a flight master you walk up to by a recorded way (up a mountain), or a
    -- swim along a coast: along its recorded points
    if (p.isFlight or (pl and pl.kind == "swim")) and not final then
        local me, fpPos = G.PlayerPos(), G.Pos(p)
        local path = me and fpPos and G.Dist(me, fpPos) > 30 and NetPath(me, fpPos)
        for i, n in ipairs(path or {}) do
            if G.Dist(me, n.pos) > (n.open and 12 or VIA_REACH) then
                local short = (p.name or "?"):match("^([^,]+)") or p.name
                local k, tot = WayStep(p, i, #path)
                local nm
                if pl and pl.kind == "swim" then
                    nm = ("Swim to %s (%d/%d)"):format(short, k, tot)
                else
                    -- (say it is the flight master, and which one)
                    nm = ("%s %s%s (%d/%d)"):format(p.learn and "Learn flight path:" or "Flight master:", short,
                        p.npc and (" - " .. p.npc) or "", k, tot)
                end
                if n.v.note then nm = n.v.note .. "  |cff9d9d9d(" .. nm .. ")|r" end
                viaRest[RestKey(n.v.map, n.v.x, n.v.y)] = PathRest(path, i, G.Pos(p))
                ns.Waypoint.Set(n.v.map, n.v.x, n.v.y, nm, announce)
                GD.followVia = true -- (Tick moves the arrow on along the way)
                return
            end
        end
    end
    GD.followVia = nil
    local name = p.name or "Dungeon Ready"
    local radius
    if p.isFlight then
        -- the flight master, by place and (once seen) by name
        local short = (p.name or "?"):match("^([^,]+)") or p.name
        name = (p.learn and "Learn flight path: " or "Flight master: ") .. short
            .. (p.npc and (" (" .. p.npc .. ")") or "")
        -- (not sure you lack it: no flight map seen on this continent yet)
        local fpp = G.Pos(p)
        if p.learn and fpp and not T.TaxiSeen(fpp.cont) then name = "Flight master: " .. short .. " - open the map once" end
    elseif p.isPass then
        -- a pass or a cave mouth is an area, not a point: "there" from further away
        local into, out = pl and pl.into, pl and pl.out
        if not into then
            local me = G.PlayerPos()
            local fromZone = G.ZoneOf(me and me.map)
            into = (p.zA == fromZone) and p.zB or p.zA
            out = (into == p.zA) and p.zB or p.zA
        end
        name = p.gate and ("Gates of %s"):format(p.gate) or ("Pass from %s to %s"):format(G.ZoneName(out), G.ZoneName(into))
        radius = 60
    elseif p.isCave then
        name, radius = "Cave entrance", 40
    end
    -- at the objective itself: show how many you still need
    if final and current and current.type == "do" then
        spotKey = current.uid .. "::" .. (Progress(current) or "")
        name = ArrowLabel(current)
        -- (and the short tip, when you are there)
        if current.arrowTip and StepTip(current) then name = current.arrowTip end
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
-- something for the arrow to point at: a step of the plan (or your corpse)
function GD.HasTarget()
    if GD.CorpsePos and GD.CorpsePos() then return true end
    return PL.Current() ~= nil and #PL.Selected() + (ns.cdb.sideTrip and 1 or 0) > 0
end

-- targeting (or mousing over) a boss that is locked: a big warning, once
local warned = {}
local function NpcIdOf(unit)
    local guid = UnitGUID and UnitGUID(unit)
    if not guid or ns.Secret(guid) then return end
    local id = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    return tonumber(id)
end
function GD.CheckLockedBoss(unit)
    -- (worked out here too: the guide may be folded up, with no layout)
    local inst = PL.CurrentInstance()
    if not inst then return end
    local id = NpcIdOf(unit)
    if not id then return end
    local locks = PL.BossLocks(inst)
    for _, k in ipairs(locks) do
        if k.npc == id and not warned[k.boss.uid] then
            warned[k.boss.uid] = true
            local first = k.missing[1] and InsideLine(k.missing[1]) or ""
            local msg = ("Wait - %s! You do not have %s yet. Kill him now and it will not drop. Still missing: %s"):format(
                k.name, ns.QuestTitle(k.boss.quest, k.boss.dungeon), first:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            if RaidNotice_AddMessage and RaidWarningFrame then
                RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.3, b = 0.3 })
            end
            if PlaySound then pcall(PlaySound, 8959) end
            ns.Print("|cffff6060%s|r", msg)
        end
    end
end

function GD.HideForPicker()
    if not (frame and frame:IsShown()) then return end
    GD.forPicker = true
    SoftHide()
end
function GD.PickerClosed()
    if not GD.forPicker then return end
    GD.forPicker = nil
    if frame and not frame:IsShown() and ns.cdb.guideShown then GD:Show() end
end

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
    -- nothing left to do: no arrow, no marks on the map
    if not e and ns.Waypoint then ns.Waypoint.Clear() end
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
    -- where you died (when the game does not say where your corpse is)
    ns:On("PLAYER_DEAD", function()
        local map, x, y = G.Player()
        ns.cdb.deathPos = map and { map = map, x = x, y = y } or nil
    end)
    ns:On("PLAYER_UNGHOST", function() ns.cdb.deathPos = nil; ns.cdb.riseAt = nil; if frame then GD:SetWaypoint(false) end end)
    ns:On("PLAYER_ALIVE", function()
        if not (UnitIsGhost and UnitIsGhost("player")) then ns.cdb.deathPos = nil; ns.cdb.riseAt = nil end
        if frame then GD:SetWaypoint(false) end
    end)
    Build()
    frame:Hide()
    frame:HookScript("OnDragStop", function() GD:UpdateTargetButton() end)
    frame:SetScale(ns.db.windowScale or 1)
    if ns.db.windowLock then frame:SetMovable(false); frame:RegisterForDrag() end
    GD.ready = true -- from here on, a hide by the player closes the guide
    ns:On("ZONE_CHANGED_NEW_AREA", function() ns.RequestUpdate(1) end)
    ns:On("PLAYER_TARGET_CHANGED", function() pcall(GD.CheckLockedBoss, "target") end)
    ns:On("UPDATE_MOUSEOVER_UNIT", function() pcall(GD.CheckLockedBoss, "mouseover") end)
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
