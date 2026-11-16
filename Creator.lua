-- Freewood-Creator: eigene Quests.
--
-- Eine eigene Quest hat einen Namen, Text, Stufe, Belohnungstext, einen Start- und Abgabeort und bis zu 6 Ziele:
--   kill    Kreatur toeten (Name oder ID, Anzahl)
--   collect Item sammeln (Item-ID, Anzahl)
--   goto    Ort erreichen (Karte, x, y)
--   talk    mit einem NPC sprechen (Name oder ID)
--   cast    Zauber wirken (ID oder Name), optional auf ein bestimmtes Ziel
--   mail    Brief an einen Empfaenger senden (Item-ID, Anzahl, optional Nachnahme)
-- Dazu optional "kommt vor" / "kommt nach" (Quest-IDs) und Wegpunkte.
--
-- Die Quests liegen nur bei dir (nie geteilt) und werden mit IDs ab Codex.LOCAL_BASE in die Datenbank eingeblendet,
-- damit der Levelplan sie wie normale Quests behandelt. Den Stand (angenommen/erledigt, Zaehler) fuehrt dieses Modul selbst,
-- das Questlog des Spiels kennt sie nicht.
--
-- db.quests[id]    = { id, name, text, lvl, reward, start = Ort, turn = Ort, objs = { ... }, bf = {..}, af = {..}, way = { {m,x,y} } }
-- chardb.state[id] = { st = "active" | "done", prog = { [i] = Anzahl/true }, t = Zeit }
-- Ort = { k = "npc"|"pos", id, n, m, x, y }

local ADDON, NS = ...

local FW = _G.Freewood
if not FW or not FW:RequireAPI(1, ADDON) then
    return
end

local L = FW.L
local function Codex() return FW.Codex end

local MAX_QUESTS = 100
local MAX_OBJS = 6
local MAX_WAY = 10
local NEAR = 0.008          -- Kartenabstand (Normal), ab dem man "da" ist
local PREC = { tight = 0.004, normal = 0.008, wide = 0.016 }   -- eng / normal / weit
local TICK = 1.5

local function GetMeta(field)
    local fn = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if fn then
        local ok, v = pcall(fn, ADDON, field)
        if ok then return v end
    end
end

local Creator = FW:NewModule("Creator", {
    version = GetMeta("Version") or "dev",
    title = L.CREATOR_TITLE,
    description = L.CREATOR_DESC,
    defaults = { quests = {}, nextId = 1 },
    charDefaults = { state = {} },
})
NS.Creator = Creator
FW.Creator = Creator

Creator.TYPES = { "kill", "collect", "goto", "talk", "cast", "mail" }
Creator.CATEGORIES = { "general", "beasts", "craft", "explore", "delivery", "other" }
Creator.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
Creator.FACTIONS = { "Horde", "Alliance" }
Creator.MAX_WAY = MAX_WAY
Creator.PREC = PREC
Creator.PREC_ORDER = { "tight", "normal", "wide" }

local function Num(v) v = tonumber(v) return v and v == v and v or nil end
local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function Clean(s, max) return (Trim(s):gsub("%c", " "):sub(1, max or 100)) end

------------------------------------------------------------------------
-- Ort des Spielers
------------------------------------------------------------------------

function Creator.PlayerPoint()
    local CM = _G.C_Map
    if not (CM and CM.GetBestMapForUnit and CM.GetPlayerMapPosition) then return nil end
    local ok, m = pcall(CM.GetBestMapForUnit, "player")
    if not ok or not m then return nil end
    local ok2, pos = pcall(CM.GetPlayerMapPosition, m, "player")
    if not ok2 or not pos then return nil end
    local x, y
    if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    x, y = Num(x), Num(y)
    if not x or not y or (x == 0 and y == 0) then return nil end
    return m, x, y
end

local function Near(m, x, y, r)
    local pm, px, py = Creator.PlayerPoint()
    if not pm or pm ~= m or not x or not y then return false end
    local dx, dy = px - x, py - y
    return math.sqrt(dx * dx + dy * dy) <= (r or NEAR)
end

local function NpcId(guid)
    if type(guid) ~= "string" then return nil end
    return tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")) or tonumber(guid:match("^Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end
Creator.NpcId = NpcId

-- Ziel des Spielers als Ort: NPC (mit ID) an der eigenen Position; ohne NPC-Ziel nil
function Creator.PlaceFromTarget()
    local m, x, y = Creator.PlayerPoint()
    local id = NpcId(_G.UnitGUID and UnitGUID("target"))
    if not id or not m then return nil end
    return { k = "npc", id = id, n = Clean(UnitName and UnitName("target") or "", 60), m = m,
        x = math.floor(x * 1000 + 0.5) / 1000, y = math.floor(y * 1000 + 0.5) / 1000 }
end

-- Punkt per Karte: Der naechste Linksklick (ohne Ziehen) auf die geoeffnete Weltkarte liefert Karte und Ort.
local pickHooked
function Creator.PickFromMap(cb)
    local WM = _G.WorldMapFrame
    local SC = WM and WM.ScrollContainer
    if not (SC and SC.GetNormalizedCursorPosition and WM.GetMapID) then return false end
    Creator.pickCb = cb
    if not pickHooked and SC.HookScript then
        pickHooked = true
        local downX, downY
        SC:HookScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then downX, downY = self:GetNormalizedCursorPosition() end
        end)
        SC:HookScript("OnMouseUp", function(self, button)
            local fn = Creator.pickCb
            if not fn or button ~= "LeftButton" then return end
            local x, y = self:GetNormalizedCursorPosition()
            x, y = Num(x), Num(y)
            if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return end
            if downX and (math.abs(x - downX) > 0.004 or math.abs((y or 0) - (downY or 0)) > 0.004) then return end
            local m = Num(WM:GetMapID())
            if not m then return end
            Creator.pickCb = nil
            fn(m, math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000)
        end)
    end
    if not WM:IsShown() and _G.ToggleWorldMap then pcall(ToggleWorldMap) end
    return true
end

function Creator.CancelPick() Creator.pickCb = nil end

function Creator.PlaceFromPosition()
    local m, x, y = Creator.PlayerPoint()
    if not m then return nil end
    return { k = "pos", m = m, x = math.floor(x * 1000 + 0.5) / 1000, y = math.floor(y * 1000 + 0.5) / 1000 }
end

------------------------------------------------------------------------
-- Pruefen und speichern
------------------------------------------------------------------------

local function CleanPlace(p)
    if type(p) ~= "table" then return nil end
    local m, x, y = Num(p.m), Num(p.x), Num(p.y)
    if not m or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return { k = p.k == "npc" and "npc" or "pos", id = Num(p.id), n = p.n and Clean(p.n, 60) or nil, m = m, x = x, y = y }
end

local function CleanIds(list)
    local out, seen = {}, {}
    for _, v in ipairs(type(list) == "table" and list or {}) do
        v = Num(v)
        if v and v > 0 and not seen[v] and #out < 8 then out[#out + 1] = v seen[v] = true end
    end
    return #out > 0 and out or nil
end

-- Geld: "1g 10s 20k" <-> Kupfer
function Creator.ParseMoney(text)
    text = tostring(text or ""):lower()
    local total, found = 0, false
    for n, u in text:gmatch("(%d+)%s*([gsk]?)") do
        n = tonumber(n)
        if u == "g" then total = total + n * 10000 found = true
        elseif u == "s" then total = total + n * 100 found = true
        elseif u == "k" or u == "c" then total = total + n found = true
        end
    end
    if not found then
        local plain = tonumber(text:match("^%s*(%d+)%s*$"))
        if plain then return plain end
    end
    return math.max(0, math.min(total, 1000000000))
end

function Creator.FormatMoney(c)
    c = math.floor(tonumber(c) or 0)
    if c <= 0 then return "" end
    local g, sv, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if sv > 0 then t[#t + 1] = sv .. "s" end
    if k > 0 then t[#t + 1] = k .. "k" end
    return table.concat(t, " ")
end

local function CleanObj(o)
    if type(o) ~= "table" then return nil end
    local t = o.type
    if t == "kill" or t == "talk" then
        local name, id = Clean(o.name, 60), Num(o.id)
        if name == "" and not id then return nil end
        return { type = t, name = name ~= "" and name or nil, id = id, count = t == "kill" and math.max(1, math.min(999, Num(o.count) or 1)) or nil }
    elseif t == "collect" then
        local id = Num(o.item)
        if not id or id <= 0 then return nil end
        return { type = t, item = id, name = o.name and Clean(o.name, 60) or nil, count = math.max(1, math.min(9999, Num(o.count) or 1)) }
    elseif t == "cast" then
        local id, name = Num(o.spell), Clean(o.name, 60)
        if not id and name == "" then return nil end
        local tn, ti = Clean(o.tname, 60), Num(o.tid)
        return { type = t, spell = id, name = name ~= "" and name or nil, tname = tn ~= "" and tn or nil, tid = ti }
    elseif t == "mail" then
        local to, item = Clean(o.to, 40), Num(o.item)
        if to == "" or not item or item <= 0 then return nil end
        return { type = t, to = to, item = item, name = o.name and Clean(o.name, 60) or nil,
            count = math.max(1, math.min(200, Num(o.count) or 1)), cod = math.max(0, math.min(1000000000, Num(o.cod) or 0)) }
    elseif t == "goto" then
        local m, x, y = Num(o.m), Num(o.x), Num(o.y)
        if not m or not x or not y then return nil end
        local nm = o.name and Clean(o.name, 60) or nil
        local msg = o.msg and Clean(o.msg, 300) or ""
        return { type = t, m = m, x = x, y = y, name = (nm and nm ~= "") and nm or nil, msg = msg ~= "" and msg or nil }
    end
    return nil
end

-- Rueckgabe: bereinigte Quest oder nil, Grund
function Creator.Clean(def)
    if type(def) ~= "table" then return nil, "invalid" end
    local name = Clean(def.name, 60)
    if name == "" then return nil, "name" end
    local q = {
        name = name,
        text = Clean(def.text, 600),
        reward = Clean(def.reward, 120),
        endtext = Clean(def.endtext, 600),
        money = math.max(0, math.min(1000000000, math.floor(Num(def.money) or 0))),
        cat = Creator.CATEGORIES[1],
        req = {},
        prec = PREC[def.prec] and def.prec or "normal",
        lvl = math.max(1, math.min(130, Num(def.lvl) or 1)),
        start = CleanPlace(def.start),
        turn = CleanPlace(def.turn),
        bf = CleanIds(def.bf),
        af = CleanIds(def.af),
        objs = {},
        way = {},
        auto = def.auto == true,       -- in der Naehe automatisch annehmen/abgeben, ohne Fenster
    }
    for _, c in ipairs(Creator.CATEGORIES) do if def.cat == c then q.cat = c end end
    local rq = type(def.req) == "table" and def.req or {}
    for _, c in ipairs(Creator.CLASSES) do if rq.class == c then q.req.class = c end end
    for _, f in ipairs(Creator.FACTIONS) do if rq.faction == f then q.req.faction = f end end
    local race = Clean(rq.race, 30)
    if race ~= "" then q.req.race = race end
    for _, o in ipairs(def.objs or {}) do
        if #q.objs >= MAX_OBJS then break end
        local c = CleanObj(o)
        if c then q.objs[#q.objs + 1] = c end
    end
    for _, w in ipairs(def.way or {}) do
        if #q.way >= MAX_WAY then break end
        local p = CleanPlace(w)
        if p then q.way[#q.way + 1] = { m = p.m, x = p.x, y = p.y } end
    end
    if not q.start then return nil, "start" end
    if not q.turn then q.turn = q.start end
    if #q.objs == 0 then return nil, "objs" end
    return q
end

function Creator.Count()
    local n = 0
    for _ in pairs(Creator.db.quests) do n = n + 1 end
    return n
end

function Creator.Get(id) return Creator.db.quests[id] end

function Creator.List()
    local list = {}
    for id, q in pairs(Creator.db.quests) do list[#list + 1] = q end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

-- Neue Quest (id = nil) oder Aenderung. Rueckgabe: id oder nil, Grund
function Creator.Save(id, def)
    local q, why = Creator.Clean(def)
    if not q then return nil, why end
    if not id then
        if Creator.Count() >= MAX_QUESTS then return nil, "full" end
        local base = Codex() and Codex().LOCAL_BASE or 9000000
        id = base + Creator.db.nextId
        Creator.db.nextId = Creator.db.nextId + 1
    elseif not Creator.db.quests[id] then
        return nil, "unknown"
    end
    q.id = id
    q.rev = (Creator.db.quests[id] and Creator.db.quests[id].rev or 0) + 1
    Creator.db.quests[id] = q
    Creator.Sync()
    FW:Fire("CREATOR_CHANGED", id)
    FW:Fire("CREATOR_STRUCTURE", id)
    return id
end

function Creator.Delete(id)
    if not Creator.db.quests[id] then return false end
    Creator.db.quests[id] = nil
    Creator.chardb.state[id] = nil
    Creator.Sync()
    FW:Fire("CREATOR_CHANGED", id)
    FW:Fire("CREATOR_STRUCTURE", id)
    return true
end

------------------------------------------------------------------------
-- Einblenden in die Datenbank (Levelplan)
------------------------------------------------------------------------

local function PlaceRef(p)
    if not p then return nil end
    return { k = p.k == "npc" and "npc" or "other", id = p.id, n = p.n, m = p.m, x = p.x, y = p.y }
end

local function Entry(q)
    local C = Codex()
    local e = { t = q.name, lvl = q.lvl, loc = true, zone = q.start and q.start.m, seen = 1,
        give = PlaceRef(q.start), turn = PlaceRef(q.turn), obj = {}, dtx = q.text ~= "" and q.text or nil }
    for _, o in ipairs(q.objs) do
        if o.type == "kill" then
            local ent = { ty = "monster", name = o.name or ("#" .. tostring(o.id)), req = o.count or 1, txt = (o.name or "") }
            if o.id then ent.ids = { [o.id] = 1 } end
            e.obj[#e.obj + 1] = ent
        elseif o.type == "collect" then
            e.obj[#e.obj + 1] = { ty = "item", name = o.name or ("#" .. o.item), req = o.count, item = o.item, txt = o.name or "" }
        end
    end
    if q.bf or q.af then
        e.ed = C and C.CleanEd and C.CleanEd({ bf = q.bf, af = q.af }, "quests") or nil
    end
    return e
end

-- Rueckgabe: true, wenn die Datenbank bereit war. Die Sicht der Datenbank (Codex.V) bekommt jede ID einzeln gemeldet.
function Creator.Sync()
    local C = Codex()
    if not (C and C.db and C.db.quests) then
        Creator.syncInfo = { ok = false, at = _G.GetTime and GetTime() or 0 }
        return false
    end
    local changed = {}
    for id, e in pairs(C.db.quests) do
        if type(e) == "table" and e.loc and not Creator.db.quests[id] then
            C.db.quests[id] = nil
            changed[#changed + 1] = id
        end
    end
    local n = 0
    for id, q in pairs(Creator.db.quests) do
        C.db.quests[id] = Entry(q)
        changed[#changed + 1] = id
        n = n + 1
    end
    C.chainRev = (C.chainRev or 0) + 1
    for _, id in ipairs(changed) do FW:Fire("CODEX_CHANGED", "quest", id) end
    Creator.syncInfo = { ok = true, count = n, at = _G.GetTime and GetTime() or 0 }
    return true
end

------------------------------------------------------------------------
-- Stand und Zaehler
------------------------------------------------------------------------

local function State(id) return Creator.chardb.state[id] end

function Creator.Status(id)
    local s = State(id)
    return s and s.st or nil
end

-- Zaehler eines Ziels: Anzahl, Soll
local function ItemCount(id)
    local fn = _G.GetItemCount
    return fn and tonumber(fn(id)) or 0
end

function Creator.ObjProgress(id, i)
    local q, s = Creator.db.quests[id], State(id)
    local o = q and q.objs[i]
    if not o then return 0, 1 end
    if o.type == "collect" then return math.min(ItemCount(o.item), o.count), o.count end
    if o.type == "kill" then return math.min(s and s.prog and s.prog[i] or 0, o.count), o.count end
    return (s and s.prog and s.prog[i]) and 1 or 0, 1   -- goto, talk, cast, mail: erledigt oder nicht
end

-- Name einer Kreatur-ID: Datenbank, sonst das beim Wirken gemerkte Ziel, sonst die Nummer
function Creator.UnitNameOf(uid, qid, i)
    local C = Codex()
    local ok, name = pcall(function()
        local ent = C and C.V and C.V().units and C.V().units[uid]
        return ent and C.NameOf and C.NameOf(ent) or nil
    end)
    if ok and name and name ~= "" then return name end
    local s = qid and State(qid)
    local c = s and s.cast and s.cast[i]
    if c and c.npc == uid and c.name then return c.name end
    return "#" .. tostring(uid)
end

function Creator.ObjText(id, i)
    local q = Creator.db.quests[id]
    local o = q and q.objs[i]
    if not o then return "" end
    local have, need = Creator.ObjProgress(id, i)
    if o.type == "kill" then
        return string.format(L.CREATOR_OBJ_KILL, o.name or ("#" .. tostring(o.id)), have, need)
    elseif o.type == "collect" then
        local nm = o.name
        if not nm and _G.GetItemInfo then nm = GetItemInfo(o.item) end
        return string.format(L.CREATOR_OBJ_COLLECT, nm or ("#" .. o.item), have, need)
    elseif o.type == "goto" then
        return string.format(L.CREATOR_OBJ_GOTO, (o.name and o.name ~= "") and o.name or string.format("%.1f / %.1f", o.x * 100, o.y * 100), have > 0 and L.CREATOR_DONE or L.CREATOR_OPEN)
    end
    if o.type == "cast" then
        local nm = o.name or (o.spell and ("#" .. o.spell)) or "?"
        local st = have > 0 and L.CREATOR_DONE or L.CREATOR_OPEN
        if o.tname or o.tid then return string.format(L.CREATOR_OBJ_CAST_ON, nm, o.tname or Creator.UnitNameOf(o.tid, id, i), st) end
        return string.format(L.CREATOR_OBJ_CAST, nm, st)
    elseif o.type == "mail" then
        local nm = o.name
        if not nm and _G.GetItemInfo then nm = GetItemInfo(o.item) end
        return string.format(L.CREATOR_OBJ_MAIL, o.count, nm or ("#" .. o.item), o.to, have > 0 and L.CREATOR_DONE or L.CREATOR_OPEN)
    end
    return string.format(L.CREATOR_OBJ_TALK, o.name or ("#" .. tostring(o.id)), have > 0 and L.CREATOR_DONE or L.CREATOR_OPEN)
end

-- Wegpunkte: feste Reihenfolge, ein Punkt zaehlt als erreicht, wenn man in der Naehe war
function Creator.WayReached(id)
    local q, s = Creator.db.quests[id], State(id)
    local n = q and #(q.way or {}) or 0
    local r = s and tonumber(s.wp) or 0
    return math.max(0, math.min(r, n))
end

function Creator.WayText(id, i)
    local q = Creator.db.quests[id]
    local w = q and q.way and q.way[i]
    if not w then return "" end
    return string.format(L.CREATOR_OBJ_WAY, w.x * 100, w.y * 100, i <= Creator.WayReached(id) and L.CREATOR_DONE or L.CREATOR_OPEN)
end

-- Der naechste Punkt der laufenden Quest (nil, wenn nicht angenommen oder alle erreicht)
function Creator.WayNext(id)
    local q = Creator.db.quests[id]
    if not q or Creator.Status(id) ~= "active" then return nil end
    local i = Creator.WayReached(id) + 1
    local w = q.way and q.way[i]
    if not w then return nil end
    return { m = w.m, x = w.x, y = w.y, i = i, n = #q.way, text = Creator.WayText(id, i) }
end

function Creator.IsReady(id)
    local q = Creator.db.quests[id]
    if not q or Creator.Status(id) ~= "active" then return false end
    if Creator.WayReached(id) < #(q.way or {}) then return false end
    for i = 1, #q.objs do
        local have, need = Creator.ObjProgress(id, i)
        if have < need then return false end
    end
    return true
end

-- Besitz-Ziel zu einer Brief-Aufgabe: Das Item muss in den Taschen sein, bevor der Brief vorbereitet wird. Nach dem Versand gilt es als erledigt.
function Creator.OwnProgress(id, i)
    local q, s = Creator.db.quests[id], State(id)
    local o = q and q.objs[i]
    if not o or o.type ~= "mail" then return 0, 1 end
    if s and s.prog and s.prog[i] then return o.count, o.count end
    return math.min(ItemCount(o.item), o.count), o.count
end

local function ItemName(o)
    local nm = o.name
    if not nm and _G.GetItemInfo then nm = GetItemInfo(o.item) end
    return nm or ("#" .. tostring(o.item))
end

-- alle Ziele vor der Brief-Aufgabe erledigt (Wegpunkte, Ziele ausser Brief, Item besessen)? Grundlage fuer die Frage "Quest abgeben?"
function Creator.PreMailDone(id, ignoreOwn)
    local q = Creator.db.quests[id]
    if not q or Creator.Status(id) ~= "active" then return false end
    if Creator.WayReached(id) < #(q.way or {}) then return false end
    for i, o in ipairs(q.objs) do
        if o.type == "mail" then
            local have, need = Creator.OwnProgress(id, i)
            if not ignoreOwn and have < need then return false end
        else
            local have, need = Creator.ObjProgress(id, i)
            if have < need then return false end
        end
    end
    return true
end

function Creator.Objectives(id)
    local q = Creator.db.quests[id]
    local out = {}
    for i = 1, q and #(q.way or {}) or 0 do
        out[#out + 1] = { text = Creator.WayText(id, i), finished = i <= Creator.WayReached(id), type = "way" }
    end
    for i = 1, q and #q.objs or 0 do
        if q.objs[i].type == "mail" then
            local oh, on = Creator.OwnProgress(id, i)
            out[#out + 1] = { text = string.format(L.CREATOR_OBJ_OWN, ItemName(q.objs[i]), oh, on), finished = oh >= on, type = "collect" }
        end
        local have, need = Creator.ObjProgress(id, i)
        out[#out + 1] = { text = Creator.ObjText(id, i), finished = have >= need, type = q.objs[i].type }
    end
    return out
end

function Creator.ActiveList()
    local list = {}
    for id, s in pairs(Creator.chardb.state) do
        if s.st == "active" and Creator.db.quests[id] then list[#list + 1] = id end
    end
    table.sort(list)
    return list
end

local function Say(text)
    if FW.Print then FW:Print(text) end
end

-- Voraussetzung: Klasse, Fraktion, Volk (leer = jede/jedes)
function Creator.Qualifies(id)
    local q = Creator.db.quests[id]
    local r = q and q.req
    if not r then return true end
    if r.class and _G.UnitClass then
        local _, token = UnitClass("player")
        if token and token ~= r.class then return false, "class" end
    end
    if r.faction and _G.UnitFactionGroup then
        local f = UnitFactionGroup("player")
        if f and f ~= r.faction then return false, "faction" end
    end
    if r.race and _G.UnitRace then
        local name, token = UnitRace("player")
        local want = r.race:lower()
        if not ((name and name:lower() == want) or (token and token:lower() == want)) then return false, "race" end
    end
    return true
end

function Creator.Accept(id)
    local q = Creator.db.quests[id]
    if not q or State(id) then return false end
    if not Creator.Qualifies(id) then return false end
    Creator.chardb.state[id] = { st = "active", prog = {}, wp = 0, t = _G.time and time() or 0 }
    FW:Fire("CREATOR_CHANGED", id)
    FW:Fire("QUEST_ACCEPTED_LOCAL", id)
    Say(string.format(L.CREATOR_ACCEPTED, q.name))
    return true
end

function Creator.Abandon(id)
    local s = State(id)
    if not s or s.st ~= "active" then return false end
    Creator.chardb.state[id] = nil
    FW:Fire("CREATOR_CHANGED", id)
    return true
end

function Creator.Complete(id)
    local q = Creator.db.quests[id]
    if not q or not Creator.IsReady(id) then return false end
    Creator.chardb.state[id].st = "done"
    FW:Fire("CREATOR_CHANGED", id)
    FW:Fire("QUEST_TURNED_IN_LOCAL", id)
    Say(string.format(L.CREATOR_DONE_MSG, q.name, q.reward ~= "" and q.reward or "-"))
    if q.endtext and q.endtext ~= "" then Say(q.endtext) end
    return true
end

function Creator.Reset(id)
    if Creator.chardb.state[id] then
        Creator.chardb.state[id] = nil
        FW:Fire("CREATOR_CHANGED", id)
        return true
    end
    return false
end

------------------------------------------------------------------------
-- Ereignisse
------------------------------------------------------------------------

local function NameMatch(a, b)
    return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end

function Creator.OnKill(name, unitId)
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "kill" and ((o.id and unitId and o.id == unitId) or (not o.id and NameMatch(o.name, name)) or (o.id and not unitId and NameMatch(o.name, name))) then
                s.prog[i] = math.min((s.prog[i] or 0) + 1, o.count)
                FW:Fire("CREATOR_CHANGED", id)
            end
        end
    end
end

function Creator.OnTalk(unitId, name)
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "talk" and not s.prog[i] and ((o.id and unitId and o.id == unitId) or (not o.id and NameMatch(o.name, name))) then
                s.prog[i] = true
                FW:Fire("CREATOR_CHANGED", id)
            end
        end
    end
end

-- Zauber: Ziel (GUID) beim Wirken; ID oder Name zaehlt
function Creator.OnCast(spellId, spellName, targetGuid)
    local nid = NpcId(targetGuid)
    local tname = _G.UnitName and UnitName("target") or nil
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "cast" and not s.prog[i] then
                local spellOk = (o.spell and spellId and o.spell == spellId) or (o.name and spellName and NameMatch(o.name, spellName))
                local targetOk = true
                if o.tid or o.tname then
                    targetOk = (o.tid and nid and o.tid == nid) or (o.tname and tname and NameMatch(o.tname, tname)) or false
                end
                if spellOk and targetOk then
                    s.prog[i] = true
                    s.cast = s.cast or {}
                    s.cast[i] = { spell = spellId, npc = nid, name = tname, at = _G.time and time() or 0 }
                    FW:Fire("CREATOR_CHANGED", id)
                    Creator.Reached(id, i)
                    FW:Fire("CREATOR_CAST_DONE", id, i)
                end
            end
        end
    end
end

-- Brief verschickt: Empfaenger, Item-ID, Anzahl, Nachnahme (Kupfer)
local function Bare(n) return tostring(n or ""):gsub("%-.*$", ""):lower() end
function Creator.OnMailSent(to, itemId, count, cod)
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "mail" and not s.prog[i] and Bare(o.to) == Bare(to) and o.item == itemId
                and (tonumber(count) or 0) >= o.count and (tonumber(cod) or 0) >= (o.cod or 0) then
                s.prog[i] = true
                FW:Fire("CREATOR_CHANGED", id)
                Creator.Reached(id, i)
            end
        end
    end
end

-- Brief vorbereiten: Empfaenger, Betreff und Nachnahme der ersten offenen Brief-Aufgabe eintragen (gesendet wird per Klick)
function Creator.FirstMailTask()
    local ch = Creator.mailChoice
    local cq, cs = ch and Creator.db.quests[ch], ch and State(ch)
    if cq and cs and cs.st == "active" then
        for i, o in ipairs(cq.objs) do
            if o.type == "mail" and not cs.prog[i] then return ch, i, o, cq end
        end
    end
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "mail" and not s.prog[i] then return id, i, o, q end
        end
    end
end

-- Taschen: Staepel eines Items [{bag, slot, count}]
function Creator.FindStacks(itemId)
    local CC = _G.C_Container
    local nslots = (CC and CC.GetContainerNumSlots) or _G.GetContainerNumSlots
    local getinfo = (CC and CC.GetContainerItemInfo) or _G.GetContainerItemInfo
    local out = {}
    if not (nslots and getinfo) then return out end
    -- auch die Reagenzientasche (Tasche 5, Kraeuter/Erze), seit 0.15.4
    for bag = 0, math.max(4, tonumber(_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 5) do
        local ok, n = pcall(nslots, bag)
        for slot = 1, ok and tonumber(n) or 0 do
            local ok2, a, b, c, d, e, f, g, h, i, j = pcall(getinfo, bag, slot)
            if ok2 and a then
                local id, cnt
                if type(a) == "table" then id, cnt = a.itemID, a.stackCount or a.count or a.itemCount else id, cnt = j, b end
                if id == itemId then out[#out + 1] = { bag = bag, slot = slot, count = tonumber(cnt), raw = type(a) } end
            end
        end
    end
    return out
end

local function Later(t, fn)
    if t and t > 0 and _G.C_Timer and C_Timer.After then C_Timer.After(t, fn) else fn() end
end

local function ClearCursorSafe()
    if _G.CursorHasItem and CursorHasItem() and _G.ClearCursor then pcall(ClearCursor) end
end

-- Summe der Items im Brief: Anzahl der Stuecke dieses Items ueber alle Anlagen-Plaetze
function Creator.MailItemCount(itemId)
    local n = 0
    if not _G.GetSendMailItem then return 0 end
    for i = 1, tonumber(_G.ATTACHMENTS_MAX_SEND) or 12 do
        local ok, name, iid, _, cnt = pcall(GetSendMailItem, i)
        if ok and type(name) == "string" and name ~= "" and (iid == nil or iid == itemId) then n = n + (tonumber(cnt) or 1) end
    end
    return n
end

-- Ablaufprotokoll fuer den Brief (bleibt ueber mehrere Durchlaeufe erhalten, erscheint im Dev-Log)
Creator.trace = Creator.trace or {}
local t0 = _G.GetTime and GetTime() or 0
function Creator.Trace(msg)
    local tr = Creator.trace
    tr[#tr + 1] = string.format("[%6.2f] %s", (_G.GetTime and GetTime() or 0) - t0, tostring(msg))
    if #tr > 160 then table.remove(tr, 1) end
    if FW and FW.Fire then pcall(FW.Fire, FW, "CREATOR_TRACE", tr[#tr]) end
end
local function Note(info, msg)
    if info and info.steps then info.steps[#info.steps + 1] = msg end
    Creator.Trace(msg)
end

local function IsLocked(bag, slot)
    local CC = _G.C_Container
    local getinfo = (CC and CC.GetContainerItemInfo) or _G.GetContainerItemInfo
    if not getinfo then return nil end
    local ok, a, _, c = pcall(getinfo, bag, slot)
    if not ok or not a then return nil end
    if type(a) == "table" then return a.isLocked and true or false end
    return c and true or false
end

local function Snapshot(itemId, label)
    local parts = {}
    for _, st in ipairs(Creator.FindStacks(itemId)) do
        parts[#parts + 1] = string.format("%d/%d x%s%s", st.bag, st.slot, tostring(st.count), IsLocked(st.bag, st.slot) and " gesperrt" or "")
    end
    local mail = "?"
    if _G.GetSendMailItem then
        local ok, nm, _, _, cnt = pcall(GetSendMailItem, 1)
        mail = ok and ((type(nm) == "string" and nm ~= "") and (nm .. " x" .. tostring(cnt)) or "leer") or "Fehler"
    end
    Creator.Trace(string.format("%s: Taschen [%s]; Brief-Platz 1 %s; Cursor %s; Senden-Reiter %s", label, table.concat(parts, ", "), mail,
        tostring(_G.CursorHasItem and CursorHasItem() or nil), tostring(_G.SendMailFrame and SendMailFrame:IsShown() or nil)))
end

local function BagApi()
    local CC = _G.C_Container
    return {
        pick = (CC and CC.PickupContainerItem) or _G.PickupContainerItem,
        split = (CC and CC.SplitContainerItem) or _G.SplitContainerItem,
        use = (CC and CC.UseContainerItem) or _G.UseContainerItem,
        getinfo = (CC and CC.GetContainerItemInfo) or _G.GetContainerItemInfo,
        nslots = (CC and CC.GetContainerNumSlots) or _G.GetContainerNumSlots,
    }
end

-- Schritt 1 (kann waehrend der Text getippt wird laufen): Stuecke fuers Beilegen bereitstellen.
-- Stapel == Menge: wird so verwendet. Stapel > Menge: im Inventar abteilen (Menge auf den Cursor, in einen freien Platz legen),
-- Pause, neu suchen. cb(Liste { {bag, slot, take} }). Mit pause laufen die Schritte mit Pausen, ohne sofort.
function Creator.PrepareItems(itemId, count, cb, pause)
    local api = BagApi()
    local info = { item = itemId, want = count, steps = {}, paused = pause and true or false }
    Creator.mailInfo = info
    Creator.Trace(string.format("--- Neuer Ablauf: Item %s, Menge %s, Pause %s", tostring(itemId), tostring(count), tostring(pause)))
    Snapshot(itemId, "Start")
    local pieces = {}
    local function Finish()
        info.prepared = #pieces
        if cb then cb(pieces) end
    end
    if not (api.pick and _G.ClickSendMailItemButton) then info.err = "keine Taschen-/Brief-Funktion" Finish() return pieces end
    if _G.GetSendMailItem then
        local ok, name = pcall(GetSendMailItem, 1)
        info.slot1 = ok and tostring(name) or "Fehler"
        -- ein leerer Platz kann nil, "" oder 0 melden: nur ein echter Name zaehlt
        if ok and type(name) == "string" and name ~= "" then info.err = "schon etwas angehaengt (" .. name .. ")" Finish() return pieces end
    end
    local stacks = Creator.FindStacks(itemId)
    -- Stapelgroesse unbekannt (Antwort ohne Zahl): bei genau einem Stapel die Menge in den Taschen nehmen
    for _, st in ipairs(stacks) do
        if not st.count then
            local total = _G.GetItemCount and tonumber(GetItemCount(itemId)) or nil
            st.count = (#stacks == 1 and total) or 1
            info.guessed = true
        end
    end
    local function FreeSlot()
        if not (api.getinfo and api.nslots) then return nil end
        for bag = 0, 4 do
            local okn, n = pcall(api.nslots, bag)
            for slot = 1, okn and tonumber(n) or 0 do
                local ok2, a = pcall(api.getinfo, bag, slot)
                if ok2 and not a then return bag, slot end
            end
        end
    end
    local planned, k = 0, 0
    local Step
    Step = function()
        k = k + 1
        local st = stacks[k]
        if not st or planned >= count then Finish() return end
        local take = math.min(st.count, count - planned)
        if take >= st.count then
            pieces[#pieces + 1] = { bag = st.bag, slot = st.slot, take = take }
            Note(info, string.format("Tasche %d/%d: Stapel %d passt genau", st.bag, st.slot, st.count))
            planned = planned + take
            Step()
            return
        end
        local fb, fs = FreeSlot()
        if not fb then info.err = "kein freier Taschenplatz zum Abteilen" Finish() return end
        if not api.split then info.err = "Teilen nicht moeglich" Finish() return end
        local ok1 = pcall(api.split, st.bag, st.slot, take)
        Note(info, string.format("Tasche %d/%d: Stapel %d, %d abteilen%s; freier Platz %d/%d", st.bag, st.slot, st.count, take, ok1 and "" or " FEHLER", fb, fs))
        if not ok1 then info.err = "Teilen schlug fehl" Finish() return end
        Later(pause, function()
            Note(info, "Cursor nach dem Teilen: " .. tostring(_G.CursorHasItem and CursorHasItem() or nil))
            local ok2 = pcall(api.pick, fb, fs)   -- im freien Platz ablegen
            Note(info, string.format("Ablegen im freien Platz %d/%d%s, Cursor danach %s", fb, fs, ok2 and "" or " FEHLER", tostring(_G.CursorHasItem and CursorHasItem() or nil)))
            -- Der Server antwortet mit Verzoegerung: mehrmals nachsehen (bis ca. 3 s), nicht nur einmal
            local tries = 0
            local function Scan()
                tries = tries + 1
                local found
                for _, s2 in ipairs(Creator.FindStacks(itemId)) do
                    if s2.count == take and not (s2.bag == st.bag and s2.slot == st.slot) then
                        if s2.bag == fb and s2.slot == fs then found = s2 break end
                        found = found or s2
                    end
                end
                if not found and tries < 12 then
                    if tries == 1 then Snapshot(itemId, "Teilstueck noch nicht sichtbar") end
                    Later(math.max(pause or 0, 0.25), Scan)
                    return
                end
                ClearCursorSafe()
                if not found then
                    Note(info, "Abgeteilter Stapel nicht gefunden nach " .. tries .. " Suchen" .. (ok2 and "" or " (Ablegen FEHLER)"))
                    Snapshot(itemId, "Nach Suche ohne Erfolg")
                    info.err = "abgeteilter Stapel nicht gefunden"
                    Finish()
                    return
                end
                Note(info, string.format("Abgeteilt: Tasche %d/%d (%d), gefunden nach %d Suchen", found.bag, found.slot, found.count, tries))
                pieces[#pieces + 1] = { bag = found.bag, slot = found.slot, take = take }
                planned = planned + take
                Step()
            end
            Later(pause, Scan)
        end)
    end
    Step()
    return pieces
end

-- Schritt 2: die bereitgestellten Stuecke nacheinander in den Brief legen: aufnehmen, ablegen, kontrollieren.
-- Bleibt der Platz leer (Ablegen greift nicht), wird das Stueck stattdessen mit "Benutzen" angehaengt (das Spiel haengt es bei
-- offenem Senden-Reiter an). Zu viel im Brief: wieder herausnehmen. cb(angehaengte Menge).
function Creator.AttachPieces(pieces, cb, pause)
    local api = BagApi()
    local click = _G.ClickSendMailItemButton
    local info = Creator.mailInfo or { steps = {} }
    Creator.mailInfo = info
    local done, slotIdx, k = 0, 1, 0
    local MAXTRY = 5
    local function Finish()
        info.done = done
        Snapshot(info.item, "Ende Anhaengen (angehaengt " .. done .. ")")
        if cb then cb(done) end
        return done
    end
    local function MailSlot(i)
        if not _G.GetSendMailItem then return nil end
        local ok, nm, iid, tex, cnt = pcall(GetSendMailItem, i)
        if ok and type(nm) == "string" and nm ~= "" then return tonumber(cnt) or 1 end
        return 0
    end
    local Step, Try
    Step = function()
        k = k + 1
        local pc = pieces[k]
        if not pc or slotIdx > (tonumber(_G.ATTACHMENTS_MAX_SEND) or 12) then Finish() return end
        Snapshot(info.item, "Vor Anhaengen Stueck " .. k)
        Try(pc, 1)
    end
    Try = function(pc, attempt)
        -- frisch abgeteilte Stuecke sind kurz gesperrt (Antwort des Servers): warten, bis sie frei sind
        local waited = 0
        local function Go()
            local locked = IsLocked(pc.bag, pc.slot)
            if locked and waited < 3 then
                waited = waited + 0.2
                if waited < 0.25 then Note(info, string.format("Tasche %d/%d gesperrt, warte", pc.bag, pc.slot)) end
                Later(0.2, Go)
                return
            end
            if locked then Note(info, "Stueck blieb gesperrt, versuche trotzdem") end
            ClearCursorSafe()
            local ok = pcall(api.pick, pc.bag, pc.slot)
            Note(info, string.format("Versuch %d: Aufnehmen Tasche %d/%d%s, Cursor danach %s", attempt, pc.bag, pc.slot, ok and "" or " FEHLER",
                tostring(_G.CursorHasItem and CursorHasItem() or nil)))
            Later(pause, function()
                Note(info, "Cursor hat Item: " .. tostring(_G.CursorHasItem and CursorHasItem() or nil))
                local okc = pcall(click, slotIdx)
                Note(info, string.format("Klick auf Anhang-Platz %d%s; Platz sofort: %s", slotIdx, okc and "" or " FEHLER", tostring(MailSlot(slotIdx))))
                Later(pause, function()
                    local cursorLeft = _G.CursorHasItem and CursorHasItem()
                    ClearCursorSafe()
                    local got = MailSlot(slotIdx)
                    Note(info, string.format("Nach Pause: Platz %d = %s, Cursor hielt noch %s", slotIdx, tostring(got), tostring(cursorLeft)))
                    if got == 0 and attempt < MAXTRY then
                        Later(0.5, function() Try(pc, attempt + 1) end)
                        return
                    end
                    local function Judge(g)
                        if g and g > pc.take then
                            Note(info, string.format("Kontrolle: im Brief %d statt %d", g, pc.take))
                            pcall(click, slotIdx, true)   -- zu viel: wieder herausnehmen (lieber leer als falsch)
                            ClearCursorSafe()
                            info.err = "Menge im Brief stimmte nicht"
                            Finish()
                            return
                        end
                        if g and g > 0 then slotIdx = slotIdx + 1; done = done + g end
                        Step()
                    end
                    if got == 0 and api.use then
                        Note(info, "Platz " .. slotIdx .. " leer: Ablegen griff nicht, versuche Benutzen")
                        pcall(api.use, pc.bag, pc.slot)
                        Later(pause, function()
                            ClearCursorSafe()
                            local g2 = MailSlot(slotIdx)
                            Note(info, "Nach Benutzen: Platz " .. slotIdx .. " = " .. tostring(g2))
                            if g2 == 0 then info.err = "Item liess sich nicht anhaengen" end
                            Judge(g2)
                        end)
                        return
                    end
                    if got == 0 then info.err = "Item liess sich nicht anhaengen" end
                    Judge(got)
                end)
            end)
        end
        Go()
    end
    Step()
    return done
end

-- beides hintereinander (Hilfefenster, Tests): Rueckgabe ohne cb die angehaengte Menge
function Creator.AttachItems(itemId, count, cb, pause)
    Creator.Trace("Hinzufuegen/AttachItems aufgerufen")
    local result = 0
    Creator.PrepareItems(itemId, count, function(pieces)
        Creator.AttachPieces(pieces, function(n) result = n; if cb then cb(n) end end, pause)
    end, pause)
    return result
end

-- Brieftext mit den erfassten Daten: eine Zeile zum Zauber und, wenn Freewood-Beasts das Wildtier kennt, der echte
-- Freewood-Code (FW1:beasts:...), den der Empfaenger im Reiter Austausch einfuegt. Ohne Raster, damit er in einen Brief passt.
local MAIL_MAX = 480
-- Fuer den Brief: nur der eine am haeufigsten gesichtete Ort statt des ganzen Rasters (die Fundorte werden ohnehin geteilt)
local function OneSpot(rec)
    local best = rec.cells and rec.cells[1]
    rec.cells, rec.grid = nil, nil
    if best then rec.cells = { { m = best.m, x = best.x, y = best.y, n = 1 } } end
end

function Creator.BeastCode(npc)
    local B, X = FW.Beasts, FW.Export
    local rec = B and npc and B.ShareRecord and B:ShareRecord(npc)
    if not (rec and X and X.Encode) then return nil end
    OneSpot(rec)
    local code = X.Encode("beasts", { list = { rec } })
    return code, rec
end

function Creator.MailBody(id)
    local q, s = Creator.db.quests[id], State(id)
    if not q then return "" end
    local lines = { q.name }
    for i, o in ipairs(q.objs) do
        local c = o.type == "cast" and s and s.cast and s.cast[i]
        if c then
            lines[#lines + 1] = string.format(L.CREATOR_MAIL_BODY_CAST, tostring(o.name or c.spell or "?"), tostring(c.name or c.npc or "?"))
            local head = table.concat(lines, "\n")
            local B = FW.Beasts
            local rec = B and c.npc and B.ShareRecord and B:ShareRecord(c.npc)
            if rec then
                -- zu lang: erst weniger Zusatzzeilen und Faehigkeiten, dann ganz weglassen (erst Zusatzzeilen, dann Faehigkeiten)
                local code
                local function Trim(list, n)
                    if type(list) ~= "table" then return list end
                    local out = {}
                    for k = 1, math.min(n, #list) do out[k] = list[k] end
                    return #out > 0 and out or nil
                end
                local steps = {
                    function() end,
                    function() rec.extra = Trim(rec.extra, 4) rec.petAbilities = Trim(rec.petAbilities, 30) end,
                    function() rec.extra = nil end,
                    function() rec.petAbilities = nil end,
                }
                OneSpot(rec)
                for _, step in ipairs(steps) do
                    step()
                    local X = FW.Export
                    code = X and X.Encode and X.Encode("beasts", { list = { rec } })
                    if code and #head + 1 + #code <= MAIL_MAX then break end
                    code = nil
                end
                if code then lines[#lines + 1] = code else lines[#lines + 1] = L.CREATOR_MAIL_TOO_LONG end
            end
        end
    end
    return (table.concat(lines, "\n")):sub(1, 500)
end

local function SetEdit(edit, text)
    if edit and edit.SetText then pcall(edit.SetText, edit, text) end
end

local function ShowSendTab()
    if _G.MailFrameTab2 and MailFrameTab2.Click then pcall(MailFrameTab2.Click, MailFrameTab2)
    elseif _G.MailFrameTab_OnClick and _G.MailFrame then pcall(MailFrameTab_OnClick, MailFrame, 2) end
end

-- Nachnahme: Auswahlknopf setzen (nicht klicken: ein Klick schaltet einen schon gewaehlten Knopf wieder aus), Betrag eintragen
local function ApplyCod(o)
    if (o.cod or 0) <= 0 then return end
    local cod, money = _G.SendMailCODButton, _G.SendMailSendMoneyButton
    if cod and cod.SetChecked then
        pcall(cod.SetChecked, cod, true)
        if money and money.SetChecked then pcall(money.SetChecked, money, false) end
        local onclick = cod.GetScript and cod:GetScript("OnClick")
        if onclick then pcall(onclick, cod) end
        pcall(cod.SetChecked, cod, true)
    elseif cod and cod.Click then
        pcall(cod.Click, cod)
    end
    if _G.MoneyInputFrame_SetCopper and _G.SendMailMoney then pcall(MoneyInputFrame_SetCopper, SendMailMoney, o.cod) end
    if _G.SetSendMailCOD then pcall(SetSendMailCOD, o.cod) end
end

local function ItemLabel(o)
    local nm = o.name
    if not nm and _G.GetItemInfo then nm = GetItemInfo(o.item) end
    return nm or ("#" .. o.item)
end

local guard = { state = "off" }
Creator.guard = guard

local function Short(v, n)
    v = tostring(v == nil and "" or v)
    v = v:gsub("\n", "\\n")
    if #v > n then v = v:sub(1, n) .. "..." end
    return v
end
local function Norm(v) return (tostring(v or ""):gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- erwarteter Brieftext je Quest (einmal berechnet; die Pruefung laeuft oft)
local bodyCache = {}
local function ExpectedBody(id)
    -- der Text, den das Addon selbst in den Brief geschrieben hat, ist die Wahrheit (der Freewood-Code kann sich zwischen zwei Berechnungen aendern)
    if guard.expected and guard.expectedId == id then return guard.expected end
    if bodyCache[id] == nil then bodyCache[id] = Creator.MailBody(id) end
    return bodyCache[id]
end

-- Betrag aus dem Eingabefeld (was der Spieler sieht). GetSendMailCOD liefert erst nach dem Senden-Klick den neuen Wert.
local function MoneyFieldCopper()
    if _G.MoneyInputFrame_GetCopper and _G.SendMailMoney then
        local ok, v = pcall(MoneyInputFrame_GetCopper, SendMailMoney)
        if ok and tonumber(v) then return tonumber(v), "Feld" end
    end
    if _G.GetSendMailCOD then
        local ok, v = pcall(GetSendMailCOD)
        if ok and tonumber(v) then return tonumber(v), "Spiel" end
    end
    return 0, "?"
end

-- Anlagen, die nicht zur Aufgabe gehoeren
local function OtherAttachments(itemId)
    local n = 0
    if not _G.GetSendMailItem then return 0 end
    for i = 1, tonumber(_G.ATTACHMENTS_MAX_SEND) or 12 do
        local ok, name, iid = pcall(GetSendMailItem, i)
        if ok and type(name) == "string" and name ~= "" and iid ~= nil and iid ~= itemId then n = n + 1 end
    end
    return n
end

-- Pruefliste des Briefs: Empfaenger, Betreff, Text, Item in der Menge, Nachnahme. Rueckgabe: Liste, alles erfuellt, Aufgabe, Quest, ID
-- Jeder Eintrag: key, ok, text, act (Ist-Wert fuers Log)
function Creator.MailCheck()
    local id, i, o, q = Creator.FirstMailTask()
    if not id then return nil end
    local list = {}
    local nameBox, subjBox, bodyBox = _G.SendMailNameEditBox, _G.SendMailSubjectEditBox, _G.SendMailBodyEditBox
    local to = nameBox and nameBox.GetText and nameBox:GetText() or ""
    list[#list + 1] = { key = "to", ok = Norm(to):lower() == o.to:lower(), text = string.format(L.CREATOR_CHK_TO, o.to), act = Short(to, 40) }
    local subj = subjBox and subjBox.GetText and subjBox:GetText() or ""
    list[#list + 1] = { key = "subject", ok = Norm(subj) == Norm(q.name), text = string.format(L.CREATOR_CHK_SUBJECT, q.name), act = Short(subj, 60) }
    local body = bodyBox and bodyBox.GetText and bodyBox:GetText() or ""
    local exp = ExpectedBody(id)
    list[#list + 1] = { key = "body", ok = body ~= "" and Norm(body) == Norm(exp), text = L.CREATOR_CHK_BODY,
        act = string.format("Laenge %d, erwartet %d%s", #body, #exp, Norm(body) == Norm(exp) and ", gleich" or ", ABWEICHUNG") }
    local have = Creator.MailItemCount(o.item)
    local other = OtherAttachments(o.item)
    list[#list + 1] = { key = "item", ok = have == o.count and other == 0, text = string.format(L.CREATOR_CHK_ITEM, o.count, ItemLabel(o), have),
        act = string.format("%d von Item %s, fremde Anlagen %d", have, tostring(o.item), other) }
    if (o.cod or 0) > 0 then
        local cur, srcName = MoneyFieldCopper()
        local radio = _G.SendMailCODButton
        local checked = not (radio and radio.GetChecked) or radio:GetChecked() and true or false
        list[#list + 1] = { key = "cod", ok = cur == o.cod and checked, text = string.format(L.CREATOR_CHK_COD, Creator.FormatMoney(o.cod)),
            act = string.format("%s Kupfer (%s), Nachnahme-Knopf %s", tostring(cur), srcName, tostring(checked)) }
    end
    local all = true
    for _, c in ipairs(list) do if not c.ok then all = false end end
    return list, all, o, q, id
end

-- ---------------------------------------------------------------------------------------------
-- Sperre: Ein vom Addon befuellter Brief darf nur abgeschickt werden, solange er unveraendert ist.
--   filling : Addon befuellt, "Senden" ist grau (Hinzufuegen darf reparieren)
--   armed   : alles stimmt, "Senden" frei; Abbild des Briefs ist gemerkt
--   locked  : irgendetwas wurde veraendert -> "Senden" bleibt grau, bis der Briefkasten neu geoeffnet wird
--   off     : keine Sperre (normale Briefe)
-- ---------------------------------------------------------------------------------------------
local function MailSnapshot()
    local t = {}
    local nb, sb, bb = _G.SendMailNameEditBox, _G.SendMailSubjectEditBox, _G.SendMailBodyEditBox
    t.to = Norm(nb and nb.GetText and nb:GetText() or ""):lower()
    t.subject = sb and sb.GetText and sb:GetText() or ""
    t.body = bb and bb.GetText and bb:GetText() or ""
    local items = {}
    if _G.GetSendMailItem then
        for i = 1, tonumber(_G.ATTACHMENTS_MAX_SEND) or 12 do
            local ok, name, iid, _, cnt = pcall(GetSendMailItem, i)
            if ok and type(name) == "string" and name ~= "" then items[#items + 1] = string.format("%d:%s x%s", i, name, tostring(cnt)) end
        end
    end
    t.items = table.concat(items, ",")
    t.cod = MoneyFieldCopper()
    local radio = _G.SendMailCODButton
    t.codOn = (radio and radio.GetChecked and radio:GetChecked()) and true or false
    local money = 0
    if _G.GetSendMailMoney then local ok, v = pcall(GetSendMailMoney) money = ok and tonumber(v) or 0 end
    t.money = money
    return t
end
local GUARD_FIELDS = { "to", "subject", "body", "items", "cod", "codOn", "money" }
local function SnapDiff(a, b)
    for _, k in ipairs(GUARD_FIELDS) do
        if a[k] ~= b[k] then return k, a[k], b[k] end
    end
end

local function SetSendEnabled(on)
    local b = _G.SendMailMailButton
    if not (b and b.Enable) then return end
    if on then
        if _G.SendMailFrame_CanSend then pcall(SendMailFrame_CanSend) else pcall(b.Enable, b) end
    else
        pcall(b.Disable, b)
    end
end

local function TraceChecks(label, list)
    local parts = {}
    for _, c in ipairs(list or {}) do parts[#parts + 1] = string.format("%s=%s (%s)", c.key, c.ok and "ok" or "FALSCH", c.act or "") end
    Creator.Trace(label .. ": " .. table.concat(parts, "; "))
end

function Creator.GuardState() return guard.state, guard.reason end

function Creator.GuardStart()
    guard.state, guard.snap, guard.reason, guard.expected, guard.expectedId = "filling", nil, nil, nil, nil
    Creator.Trace("Sperre: Befuellen beginnt, Senden grau")
    SetSendEnabled(false)
end

function Creator.GuardOff(why)
    if guard.state ~= "off" then Creator.Trace("Sperre aus: " .. tostring(why)) end
    guard.state, guard.snap, guard.reason, guard.expected, guard.expectedId = "off", nil, nil, nil, nil
end

-- wird sehr oft aufgerufen (Takt und bei jeder Aenderung des Briefs durch das Spiel); billig halten
function Creator.GuardTick()
    local st = guard.state
    if st == "off" then return end
    if _G.MailFrame and MailFrame.IsShown and not MailFrame:IsShown() then return end
    if st == "filling" then
        SetSendEnabled(false)
        local list, all = Creator.MailCheck()
        if list and all then
            guard.snap = MailSnapshot()
            guard.state = "armed"
            TraceChecks("Sperre: alles stimmt, Senden frei", list)
            Creator.Trace(string.format("Sperre: Abbild gemerkt (Text %d Zeichen, Anlagen '%s', Nachnahme %s)", #guard.snap.body, guard.snap.items, tostring(guard.snap.cod)))
            SetSendEnabled(true)
            FW:Fire("CREATOR_MAIL_UPDATE")
        end
    elseif st == "armed" then
        local k, was, now = SnapDiff(guard.snap, MailSnapshot())
        if k then
            guard.state = "locked"
            guard.reason = k
            local w, n = tostring(was), tostring(now)
            if k == "body" then
                local at = 1
                while at <= #w and w:sub(at, at) == n:sub(at, at) do at = at + 1 end
                w, n = string.format("Laenge %d", #w), string.format("Laenge %d, erste Abweichung bei Zeichen %d", #n, at)
            end
            Creator.Trace(string.format("Sperre: GESPERRT, Feld '%s' veraendert: vorher '%s', jetzt '%s'", k, Short(w, 60), Short(n, 80)))
            SetSendEnabled(false)
            FW:Fire("CREATOR_MAIL_UPDATE")
            FW:Fire("CREATOR_MAIL_LOCKED", k)
        end
    elseif st == "locked" then
        SetSendEnabled(false)
    end
end

local guardLooping = false
function Creator.GuardLoop()
    if guardLooping then return end
    guardLooping = true
    local function Tick()
        if guard.state == "off" or not (_G.C_Timer and C_Timer.After) then guardLooping = false return end
        pcall(Creator.GuardTick)
        C_Timer.After(0.2, Tick)
    end
    Tick()
end

-- "Hinzufuegen" im Hilfefenster: ergaenzt, was fehlt, sofort (der Klick ist die Eingabe des Spielers)
function Creator.MailAdd()
    if guard.state == "locked" or guard.state == "armed" then Creator.Trace("Hinzufuegen abgelehnt (Sperre " .. guard.state .. ")") return false end
    local list, all, o, q, id = Creator.MailCheck()
    if not list then return false end
    TraceChecks("Hinzufuegen, Ist-Stand", list)
    for _, c in ipairs(list) do
        if not c.ok then
            if c.key == "to" then
                SetEdit(_G.SendMailNameEditBox, o.to)
                SetEdit(_G.SendMailSubjectEditBox, q.name)
            elseif c.key == "body" then
                SetEdit(_G.SendMailBodyEditBox, (guard.expectedId == id and guard.expected) or Creator.MailBody(id))
            elseif c.key == "item" then
                -- falsche Menge liegt schon im Brief: alles wieder herausnehmen, dann richtig beilegen
                if Creator.MailItemCount(o.item) > 0 and _G.ClickSendMailItemButton then
                    for slot = 1, tonumber(_G.ATTACHMENTS_MAX_SEND) or 12 do pcall(ClickSendMailItemButton, slot, true) end
                    ClearCursorSafe()
                end
                if _G.C_Timer and C_Timer.After then
                    Creator.AttachItems(o.item, o.count, function() ApplyCod(o) FW:Fire("CREATOR_MAIL_UPDATE") end, 0.4)
                else
                    Creator.AttachItems(o.item, o.count)
                end
            elseif c.key == "cod" and Creator.MailItemCount(o.item) > 0 then
                ApplyCod(o)
            end
        end
    end
    FW:Fire("CREATOR_MAIL_UPDATE")
    return true
end

-- Text wie von Hand getippt in ein Feld schreiben (kleine Stuecke mit kurzen Pausen)
function Creator.TypeText(edit, text, done)
    if not (edit and edit.SetText) or text == "" then SetEdit(edit, text) if done then done() end return end
    local step = 8
    local ticks = math.ceil(#text / step)
    local gap = math.max(0.02, math.min(0.1, 3 / ticks))   -- insgesamt etwa 3 Sekunden
    local pos = 0
    local function Tick()
        pos = math.min(#text, pos + step)
        SetEdit(edit, text:sub(1, pos))
        if pos >= #text then
            if done then done() end
        else
            Later(gap, Tick)
        end
    end
    Tick()
end

-- Alles nacheinander mit Pausen: Reiter, Empfaenger, Text (wird getippt), dann Item, dann Nachnahme, dann Kontrolle.
-- Klappt etwas nicht, oeffnet sich das Hilfefenster mit Pruefliste und "Hinzufuegen".
local flowGen = 0
function Creator.PrefillMail()
    local id, i, o, q = Creator.FirstMailTask()
    if not id then return false end
    local name = _G.SendMailNameEditBox
    if not (name and name.GetText and (name:GetText() or "") == "") then return false end
    local oh, on = Creator.OwnProgress(id, i)
    if oh < on then
        -- Besitz-Ziel nicht erfuellt: nichts vorbereiten, klar sagen was fehlt
        Creator.Trace(string.format("Kein Brief: Item %s fehlt (%d von %d)", tostring(o.item), oh, on))
        Say(string.format(L.CREATOR_MAIL_NOITEM, on, ItemLabel(o), oh))
        return false
    end
    flowGen = flowGen + 1
    local gen = flowGen
    local function Alive() return gen == flowGen end
    ShowSendTab()
    Creator.GuardStart()
    Creator.GuardLoop()
    SetEdit(name, o.to)
    SetEdit(_G.SendMailSubjectEditBox, q.name)
    -- Waehrend der Text getippt wird, teilt das Addon das Item schon ab; ist der Text fertig, kommt es in den Anhang
    Creator.Trace("PrefillMail gestartet fuer Quest " .. tostring(id))
    local typed, prepared, pieces = false, false, nil
    local function Deliver()
        if not (typed and prepared) or not Alive() then return end
        Later(0.4, function()
            if not Alive() then return end
            Creator.AttachPieces(pieces, function()
                if not Alive() then return end
                ApplyCod(o)
                Later(0.5, function()
                    if not Alive() then return end
                    local _, all = Creator.MailCheck()
                    if all then
                        Say(string.format(L.CREATOR_MAIL_READY, o.count, ItemLabel(o), o.to))
                    else
                        local why = Creator.mailInfo and Creator.mailInfo.err
                        Say(string.format(L.CREATOR_MAIL_PREFILLED, o.count, ItemLabel(o), o.to) .. (why and (" (" .. why .. ")") or ""))
                    end
                    if not all then FW:Fire("CREATOR_MAIL_HELP", all) end
                end)
            end, 0.4)
        end)
    end
    Creator.PrepareItems(o.item, o.count, function(list) pieces, prepared = list, true Creator.Trace("Abteilen fertig, " .. #list .. " Stueck(e)") Deliver() end, 0.4)
    local bodyText = Creator.MailBody(id)
    guard.expected, guard.expectedId = bodyText, id
    Creator.Trace(string.format("Brieftext berechnet: %d Zeichen", #bodyText))
    Creator.TypeText(_G.SendMailBodyEditBox, bodyText, function()
        local bb = _G.SendMailBodyEditBox
        local actual = bb and bb.GetText and bb:GetText() or ""
        if Norm(actual) ~= Norm(bodyText) then
            Creator.Trace(string.format("Spiel hat den Text veraendert: geschrieben %d, im Feld %d Zeichen; Feldtext gilt als Soll", #bodyText, #actual))
            guard.expected = actual
        end
        typed = true
        Creator.Trace("Text fertig getippt")
        Deliver()
    end)
    return true
end

-- Beim Oeffnen fragen, ob die Quest abgegeben werden soll (nur wenn alles vor dem Brief erledigt ist)
function Creator.AskMail()
    local list = {}
    for _, id in ipairs(Creator.ActiveList()) do
        local q, s = Creator.db.quests[id], State(id)
        for i, o in ipairs(q.objs) do
            if o.type == "mail" and not s.prog[i] and Creator.PreMailDone(id, true) then
                local oh, on = Creator.OwnProgress(id, i)
                if oh < on then
                    Creator.Trace(string.format("Quest %d: Item %s fehlt (%d von %d), keine Frage", id, tostring(o.item), oh, on))
                    Say(string.format(L.CREATOR_MAIL_NOITEM, on, ItemLabel(o), oh))
                else
                    list[#list + 1] = { id = id, i = i }
                end
                break
            end
        end
    end
    local n = #list
    Creator.askQueue = list
    Creator.Trace(string.format("Briefkasten geoeffnet: %d Quest(s) abgabebereit", n))
    Creator.NextAsk()
    return n
end

function Creator.NextAsk()
    local c = Creator.askQueue and table.remove(Creator.askQueue, 1)
    if not c then return false end
    Creator.Trace(string.format("Frage: Quest %d abgeben?", c.id))
    FW:Fire("CREATOR_MAIL_ASK", c.id, c.i)
    return true
end

-- Antwort auf die Frage: Ja = Brief vorbereiten, Nein = naechste Quest (oder nichts)
function Creator.AnswerMail(id, yes)
    Creator.Trace(string.format("Antwort fuer Quest %s: %s", tostring(id), yes and "Ja" or "Nein"))
    if not yes then Creator.NextAsk() return false end
    Creator.askQueue = {}
    Creator.mailChoice = id
    local ok = Creator.PrefillMail()
    if not ok then
        Creator.mailChoice = nil
        Say(L.CREATOR_MAIL_NOTEMPTY)
    end
    return ok
end

-- Beim Oeffnen immer bei null anfangen (das Spiel raeumt den Brief beim Schliessen ab; ein altes Abbild gaelte sonst als Veraenderung)
function Creator.MailOpened()
    Creator.GuardOff("Briefkasten geoeffnet")
    Creator.mailChoice, Creator.askQueue = nil, nil
    bodyCache = {}
end

function Creator.MailClosed()
    flowGen = flowGen + 1
    Creator.GuardOff("Briefkasten geschlossen")
    Creator.mailChoice, Creator.askQueue = nil, nil
    FW:Fire("CREATOR_MAIL_ASK_CLOSE")
    bodyCache = {}
    SetSendEnabled(true)
    FW:Fire("CREATOR_MAIL_HELP_CLOSE")
end

-- Angebot: Das Fenster mit Text, Zielen und Annehmen/Abgeben oeffnet sich (wie bei einer normalen Quest).
-- Nach "Schliessen" kommt es fuer dieselbe Quest und Art erst nach OFFER_GAP Sekunden wieder von selbst.
local OFFER_GAP = 90
local offered = {}
local function NowT() return _G.GetTime and GetTime() or 0 end

function Creator.Offer(id, mode, force)
    local q = Creator.db.quests[id]
    if not q then return false end
    local key = id .. mode
    if not force and offered[key] and NowT() - offered[key] < OFFER_GAP then return false end
    offered[key] = NowT()
    Creator.offer = { id = id, mode = mode }
    FW:Fire("CREATOR_OFFER", id, mode)
    return true
end

function Creator.CloseOffer()
    Creator.offer = nil
    FW:Fire("CREATOR_OFFER_CLOSED")
end

-- Annehmen/Abgeben aus dem Fenster
function Creator.Confirm(id, mode)
    local ok
    if mode == "accept" then ok = Creator.Accept(id) else ok = Creator.Complete(id) end
    if ok then Creator.CloseOffer() end
    return ok
end

-- Ziel erreicht: mit eigenem Text oeffnet sich ein Fenster, sonst gibt es eine Chat-Zeile
function Creator.Reached(id, i)
    local q = Creator.db.quests[id]
    local o = q and q.objs[i]
    if not o then return end
    if o.type ~= "goto" then
        Say(string.format(L.CREATOR_REACHED_MSG, Creator.ObjText(id, i)))
        return
    end
    if o.msg and o.msg ~= "" then
        Creator.notice = { id = id, title = q.name, text = o.msg }
        FW:Fire("CREATOR_NOTICE", id, i)
    else
        Say(string.format(L.CREATOR_REACHED_MSG, (o.name and o.name ~= "") and o.name or string.format("%.1f / %.1f", o.x * 100, o.y * 100)))
    end
end

-- Alle 1,5 Sekunden: Orte erreicht? Start/Abgabe in der Naehe?
-- Ort ohne NPC (Position): in der Naehe oeffnet sich das Angebot. NPC: erst im Gespraech (GOSSIP_SHOW).
-- Mit "automatisch" nimmt die Quest in der Naehe ohne Fenster an/ab.
function Creator.Tick()
    -- Eintraege in der Datenbank fehlen (zum Beispiel weil sie nach dem Laden ersetzt wurde): nachtragen
    local C0 = Codex()
    if C0 and C0.db and C0.db.quests then
        for id in pairs(Creator.db.quests) do
            if C0.db.quests[id] == nil then Creator.Sync() break end
        end
    end
    local pm = Creator.PlayerPoint()
    if not pm then return end
    for _, q in pairs(Creator.db.quests) do
        local id = q.id
        local R = PREC[q.prec] or NEAR
        local st = Creator.Status(id)
        if st == "active" then
            local s = State(id)
            for _ = 1, #(q.way or {}) do
                local nx = Creator.WayNext(id)
                if not (nx and Near(nx.m, nx.x, nx.y, R)) then break end
                s.wp = nx.i
                FW:Fire("CREATOR_CHANGED", id)
            end
            for i, o in ipairs(q.objs) do
                if o.type == "goto" and not s.prog[i] and Near(o.m, o.x, o.y, R) then
                    s.prog[i] = true
                    FW:Fire("CREATOR_CHANGED", id)
                    Creator.Reached(id, i)
                end
            end
            if Creator.IsReady(id) and q.turn and Near(q.turn.m, q.turn.x, q.turn.y, R) then
                if q.auto then Creator.Complete(id)
                elseif q.turn.k ~= "npc" then Creator.Offer(id, "turnin") end
            end
        elseif st == nil and q.start and Near(q.start.m, q.start.x, q.start.y, R) then
            if q.auto then Creator.Accept(id)
            elseif q.start.k ~= "npc" then Creator.Offer(id, "accept") end
        end
    end
end

-- Jede Interaktion mit einem NPC zaehlt (Gespraech, Haendler, Lehrer, Bank, Flugmeister, Questfenster):
-- das Spiel laesst sie nur in Reichweite und nach einem Rechtsklick zu.
function Creator.OnGossip(event)
    local nid = NpcId(_G.UnitGUID and UnitGUID("npc"))
    Creator.lastInteract = { event = event or "GOSSIP_SHOW", npc = nid, name = _G.UnitName and UnitName("npc") or nil, at = _G.GetTime and GetTime() or 0 }
    if not nid then return end
    local name = _G.UnitName and UnitName("npc")
    Creator.OnTalk(nid, name)
    -- mehrere Quests am selben NPC: die mit der kleinsten ID zeigt das Fenster zuerst (die letzte Offer gewinnt)
    local all = Creator.List()
    for i = #all, 1, -1 do
        local q = all[i]
        local id = q.id
        local st = Creator.Status(id)
        if st == nil and q.start and q.start.k == "npc" and q.start.id == nid then Creator.Offer(id, "accept", true)
        elseif st == "active" and q.turn and q.turn.k == "npc" and q.turn.id == nid and Creator.IsReady(id) then Creator.Offer(id, "turnin", true) end
    end
end

Creator.INTERACT_EVENTS = { "GOSSIP_SHOW", "MERCHANT_SHOW", "QUEST_GREETING", "TRAINER_SHOW", "BANKFRAME_OPENED",
    "TAXIMAP_OPENED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PET_STABLE_SHOW", "AUCTION_HOUSE_SHOW" }

local ticking = false
local function Loop()
    if not ticking then return end
    pcall(Creator.Tick)
    if C_Timer and C_Timer.After then C_Timer.After(TICK, Loop) end
end

local mailPending
function Creator:OnEnable()
    Creator.Sync()
    local C = Codex()
    if C then
        C.LocalStatus = Creator.Status
        C.LocalActive = Creator.ActiveList
        C.LocalReady = Creator.IsReady
        C.LocalObjectives = Creator.Objectives
        C.LocalWayNext = Creator.WayNext
    end
    FW:On("CODEX_KILL", function(_, name, uid) Creator.OnKill(name, uid) end, Creator)
    for _, ev in ipairs(Creator.INTERACT_EVENTS) do
        pcall(FW.RegisterEvent, FW, ev, function() pcall(Creator.OnGossip, ev) end, Creator)
    end
    -- die Datenbank ist beim Laden manchmal noch nicht bereit: nachholen
    if C_Timer and C_Timer.After then
        for _, t in ipairs({ 2, 6, 15 }) do
            C_Timer.After(t, function() if not (Creator.syncInfo and Creator.syncInfo.ok) then Creator.Sync() end end)
        end
    end
    pcall(FW.RegisterEvent, FW, "UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellId)
        if unit and unit ~= "player" then return end
        local name
        if spellId then
            local gi = _G.GetSpellInfo or (C_Spell and C_Spell.GetSpellName)
            if gi then
                local ok, a = pcall(gi, spellId)
                if ok then name = type(a) == "table" and a.name or a end
            end
        end
        pcall(Creator.OnCast, tonumber(spellId), name, _G.UnitGUID and UnitGUID("target") or nil)
    end, Creator)
    if _G.hooksecurefunc and _G.SendMail then
        pcall(hooksecurefunc, "SendMail", function(to, subject, body)
            Creator.Trace(string.format("SENDEN ausgeloest: an '%s', Betreff '%s', Text %d Zeichen, Sperre %s%s", tostring(to), Short(subject, 40), #(body or ""), guard.state,
                guard.reason and (" (" .. guard.reason .. ")") or ""))
            Creator.GuardOff("Brief gesendet")
            local items = {}
            for i = 1, tonumber(_G.ATTACHMENTS_MAX_SEND) or 12 do
                if _G.GetSendMailItem then
                    local ok, a, b, c, d = pcall(GetSendMailItem, i)
                    local itemId = ok and ((type(b) == "number" and b) or nil)
                    if itemId then items[#items + 1] = { id = itemId, count = tonumber(d) or 1 } end
                end
            end
            mailPending = { to = to, items = items, cod = _G.GetSendMailCOD and tonumber(GetSendMailCOD()) or 0 }
        end)
    end
    pcall(FW.RegisterEvent, FW, "MAIL_SEND_SUCCESS", function()
        local mp = mailPending
        mailPending = nil
        if not mp then return end
        for _, it in ipairs(mp.items) do pcall(Creator.OnMailSent, mp.to, it.id, it.count, mp.cod) end
    end, Creator)
    if not Creator.fieldHooks then
        Creator.fieldHooks = true
        -- jede Eingabe im Brief (auch Betrag) wird sofort geprueft, nicht erst im Takt
        for _, nm in ipairs({ "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailBodyEditBox", "SendMailMoneyGold", "SendMailMoneySilver", "SendMailMoneyCopper" }) do
            local fr = _G[nm]
            if fr and fr.HookScript then pcall(fr.HookScript, fr, "OnTextChanged", function() pcall(Creator.GuardTick) end) end
        end
        if _G.SendMailCODButton and SendMailCODButton.HookScript then pcall(SendMailCODButton.HookScript, SendMailCODButton, "OnClick", function() pcall(Creator.GuardTick) end) end
        if _G.SendMailSendMoneyButton and SendMailSendMoneyButton.HookScript then pcall(SendMailSendMoneyButton.HookScript, SendMailSendMoneyButton, "OnClick", function() pcall(Creator.GuardTick) end) end
    end
    if _G.hooksecurefunc and _G.SendMailFrame_CanSend then pcall(hooksecurefunc, "SendMailFrame_CanSend", function() pcall(Creator.GuardTick) end) end
    pcall(FW.RegisterEvent, FW, "MAIL_CLOSED", function() pcall(Creator.MailClosed) end, Creator)
    if _G.MailFrame and MailFrame.HookScript and not Creator.hideHook then
        Creator.hideHook = true
        -- das Ereignis MAIL_CLOSED kommt nicht immer; das Verschwinden des Fensters ist sicher
        pcall(MailFrame.HookScript, MailFrame, "OnHide", function() pcall(Creator.MailClosed) end)
    end
    pcall(FW.RegisterEvent, FW, "MAIL_SHOW", function()
        pcall(Creator.MailOpened)
        if C_Timer and C_Timer.After then C_Timer.After(0.3, function() pcall(Creator.AskMail) end) else pcall(Creator.AskMail) end
    end, Creator)
    FW:RegisterEvent("BAG_UPDATE_DELAYED", function() FW:Fire("CREATOR_CHANGED") end, Creator)
    ticking = true
    if C_Timer and C_Timer.After then C_Timer.After(TICK, Loop) end
end

function Creator:OnDisable()
    ticking = false
    local C = Codex()
    if C then C.LocalStatus, C.LocalActive, C.LocalReady, C.LocalObjectives, C.LocalWayNext = nil, nil, nil, nil, nil end
    for _, ev in ipairs(Creator.INTERACT_EVENTS) do pcall(FW.UnregisterEvent, FW, ev, Creator) end
    FW:UnregisterEvent("BAG_UPDATE_DELAYED", Creator)
    for _, ev in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "MAIL_SEND_SUCCESS", "MAIL_SHOW", "MAIL_CLOSED" }) do pcall(FW.UnregisterEvent, FW, ev, Creator) end
end
