-- Freewood-Creator: Namenssuche (statt IDs eintippen)
-- Ein Suchfenster fuer Kreaturen, Gegenstaende, Objekte, Quests und weitere Arten (Instanzen ueber Anbieter des Core).
-- Quelle: Startdaten des Codex (Freewood-CodexData, Namen auf Deutsch und Englisch), vom Spiel gelernte Kreaturen und
-- seit 0.15.4 der Katalog des Codex (eigener Katalog-Lauf und Forever-Startdaten, nur deutsche Namen). Der Katalog kennt
-- auch hergestellte Items (z. B. Feueroel) sowie Forever-eigene NPCs und Quests, die in den pfQuest-Daten fehlen.
-- Die gewaehlte ID wird im Hintergrund gespeichert; getippt wird nur der Name.
--
-- Inhalt
--   1. Suche (Pick.Search, rein rechnend, testbar)
--   2. Anbieter fuer weitere Arten (Pick.RegisterProvider)
--   3. Suchfenster (Pick.Open)
-- UNGEPRUEFT im Spiel (Forever).

local ADDON, NS = ...

local FW = _G.Freewood
if not FW then return end

local Pick = {}
if NS then NS.Pick = Pick end
FW.Pick = Pick

local G = _G
local LIMIT = 40          -- so viele Treffer zeigt das Fenster hoechstens
local RAW_MAX = 400       -- danach wird die Suche abgebrochen (Rest waere ohnehin zu viel)
local MIN_CHARS = 2

Pick.providers = {}

------------------------------------------------------------------------
-- 1. Suche
------------------------------------------------------------------------

local function Codex() return FW.Codex end
local function Seed()
    local C = Codex()
    return C and C.Seed or nil
end

local function NameFor(kind, id)
    local S = Seed()
    if not S then return nil end
    if kind == "quests" then return S.QuestTitle and S.QuestTitle(id) end
    return S.Name and S.Name(kind, id)
end

local function InfoFor(kind, id)
    local S = Seed()
    if not S then return "" end
    local ok, e = pcall(function() return S.Entity and S.Entity(kind, id) end)
    if ok and type(e) == "table" and e.l1 then
        if e.l2 and e.l2 ~= e.l1 then return string.format("%d-%d", e.l1, e.l2) end
        return tostring(e.l1)
    end
    return ""
end

-- Name zu einer ID (fuer die Anzeige gespeicherter Auswahl); nil, wenn unbekannt
function Pick.NameOf(kind, id)
    if not id then return nil end
    local p = Pick.providers[kind]
    if p and p.nameOf then return p.nameOf(id) end
    local n = NameFor(kind, id)
    if n then return n end
    n = Pick.CatalogName and Pick.CatalogName(kind, id)
    if n then return n end
    local C = Codex()
    if kind == "units" and C and C.db and C.db.units and C.db.units[id] and C.NameOf then return C.NameOf(C.db.units[id]) end
    return nil
end

local function Rank(hay, q)
    local s = hay:find(q, 1, true)
    if not s then return nil end
    if s == 1 then return 1 end
    if hay:sub(s - 1, s - 1) == "\n" or hay:sub(s - 1, s - 1) == " " then return 2 end
    return 3
end

-- Grossbuchstaben mit Umlaut klein machen (string.lower kennt nur ASCII)
local UML = { ["Ä"] = "ä", ["Ö"] = "ö", ["Ü"] = "ü" }
local function Lower(s)
    return (s:lower():gsub("\195[\132\150\156]", UML))
end
Pick.Lower = Lower

-- Katalog des Codex: { [id] = "Text" } je Art, eigener zuerst, dann die Startdaten (Freewood-ForeverData)
local CAT_KEY = { units = "n", items = "i", quests = "q" }
local function CatalogParse(kind, v)
    if type(v) ~= "string" then return nil end
    if kind == "items" then
        return v:match("^%d+|%d+|%d+|%d+|(.+)$"), nil
    elseif kind == "quests" then
        local lv, t = v:match("^(%d+)|(.+)$")
        lv = tonumber(lv)
        return t, (lv and lv > 0) and tostring(lv) or nil
    end
    return v, nil
end
local function CatalogTables(kind)
    local key = CAT_KEY[kind]
    if not key then return {} end
    local out = {}
    local C = Codex()
    local own = C and C.db and C.db.cat and C.db.cat[key]
    if type(own) == "table" then out[#out + 1] = own end
    local disabled = C and C.Forever and C.Forever.Disabled and C.Forever.Disabled()
    local g = G.FreewoodForeverData
    local ex = not disabled and g and g.ready and type(g.extra) == "table" and type(g.extra.cat) == "table" and g.extra.cat[key]
    if type(ex) == "table" then out[#out + 1] = ex end
    return out
end
-- Liste { { id, hay, name, info } } je Art, neu gebaut, wenn sich der Katalog aendert
local catCache = {}
local function CatalogList(kind)
    local tabs = CatalogTables(kind)
    if #tabs == 0 then return {} end
    local C = Codex()
    local rev = (C and C.Catalog and C.Catalog.Rev and C.Catalog.Rev()) or ""
    for _, t in ipairs(tabs) do rev = rev .. "|" .. tostring(t) end
    local c = catCache[kind]
    if c and c.rev == rev then return c.list, c.byId end
    local list, byId = {}, {}
    for _, t in ipairs(tabs) do
        for id, v in pairs(t) do
            id = tonumber(id)
            if id and not byId[id] then
                local name, info = CatalogParse(kind, v)
                if name and name ~= "" then
                    local e = { id = id, hay = Lower(name), name = name, info = info }
                    byId[id] = e
                    list[#list + 1] = e
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    catCache[kind] = { rev = rev, list = list, byId = byId }
    return list, byId
end
local function CatalogName(kind, id)
    local _, byId = CatalogList(kind)
    local e = byId and byId[id]
    return e and e.name or nil
end
Pick.CatalogList = CatalogList
Pick.CatalogName = CatalogName

-- Treffer: { { id = , name = , info = }, ... }, mehr (true, wenn es mehr Treffer gab als angezeigt)
function Pick.Search(kind, query, limit)
    limit = limit or LIMIT
    local p = Pick.providers[kind]
    if p then return p.search(query or "", limit) end
    local q = Lower(tostring(query or "")):gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" or #q < MIN_CHARS then return {}, false end
    local S = Seed()
    local seedOk = S and S.IDs and ((S.Available and S.Available()) or (S.Load and S.Load()))
    local found, raw = {}, 0
    local have = {}
    if seedOk then
        local ids = S.IDs(kind)
        for i = 1, #ids do
            local id = ids[i]
            local hay = S.Haystack and S.Haystack(kind, id)
            local r = hay and Rank(Lower(hay), q)
            if r then
                found[#found + 1] = { id = id, rank = r }
                have[id] = true
                raw = raw + 1
                if raw >= RAW_MAX then break end
            end
        end
    end
    -- Katalog des Codex (hergestellte Items, Forever-eigene NPCs und Quests)
    if raw < RAW_MAX then
        local list = CatalogList(kind)
        for i = 1, #list do
            local e = list[i]
            if not have[e.id] then
                local r = Rank(e.hay, q)
                if r then
                    found[#found + 1] = { id = e.id, rank = r, live = e.name, info = e.info }
                    have[e.id] = true
                    raw = raw + 1
                    if raw >= RAW_MAX then break end
                end
            end
        end
    end
    -- vom Spiel gelernte Kreaturen (Namen, die die Startdaten nicht kennen)
    local C = Codex()
    if kind == "units" and C and C.db and C.db.units and C.NameOf then
        for id, u in pairs(C.db.units) do
            if not have[id] then
                local n = C.NameOf(u)
                local hay = n and Lower(n)
                local r = hay and Rank(hay, q)
                if r then found[#found + 1] = { id = id, rank = r, live = n } end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        local na, nb = a.live or NameFor(kind, a.id) or "", b.live or NameFor(kind, b.id) or ""
        if #na ~= #nb then return #na < #nb end
        if na ~= nb then return na < nb end
        return a.id < b.id
    end)
    local out = {}
    for i = 1, math.min(limit, #found) do
        local f = found[i]
        local name = f.live or NameFor(kind, f.id) or ("#" .. tostring(f.id))
        local info = InfoFor(kind, f.id)
        if info == "" and f.info then info = f.info end
        out[#out + 1] = { id = f.id, name = name, info = info }
    end
    return out, #found > limit
end

------------------------------------------------------------------------
-- 2. Anbieter fuer weitere Arten
--   Pick.RegisterProvider(kind, { search = function(query, limit) -> list, more ; nameOf = function(id) -> name })
------------------------------------------------------------------------

function Pick.RegisterProvider(kind, def)
    Pick.providers[kind] = def
end

------------------------------------------------------------------------
-- 3. Suchfenster
------------------------------------------------------------------------

local UI = FW.UI
local dlg

local function Build()
    local L = FW.L
    local f = UI.CreatePanel(G.UIParent, "bgDeep", "bronze")
    f:SetSize(480, 420)
    f:SetPoint("CENTER", G.UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:Hide()

    f.title = UI.CreateLabel(f, "", { font = "heading", size = 14, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    f.hint = UI.CreateLabel(f, L.PICK_HINT, { size = 10, color = "textDim", justifyV = "TOP" })
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -34)
    f.hint:SetWidth(450); f.hint:SetHeight(26); f.hint:SetWordWrap(true)

    local box = UI.CreatePanel(f, "card", "bronze")
    box:SetSize(452, 28)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -64)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetAutoFocus(false)
    edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -3)
    edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 3)
    edit:SetMaxLetters(60)
    if not edit:SetFont(UI.GetFontPath("body"), 13, "") then edit:SetFont("Fonts\\FRIZQT__.TTF", 13, "") end
    edit:SetTextColor(UI.Color("text"))
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    f.edit = edit

    f.rows = {}
    for i = 1, 12 do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(452, 24)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -100 - (i - 1) * 25)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(UI.Color("hover"))
        r.hl:Hide()
        r.name = UI.CreateLabel(r, "", { size = 12 })
        r.name:SetPoint("LEFT", r, "LEFT", 8, 0)
        r.name:SetPoint("RIGHT", r, "RIGHT", -110, 0)
        r.name:SetWordWrap(false)
        r.info = UI.CreateLabel(r, "", { size = 10, color = "textDim", justify = "RIGHT" })
        r.info:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r.info:SetWidth(100)
        r:SetScript("OnEnter", function(self) self.hl:Show() end)
        r:SetScript("OnLeave", function(self) self.hl:Hide() end)
        r:SetScript("OnClick", function(self)
            local cb, item = f.onPick, self.item
            f:Hide()
            if cb and item then pcall(cb, item.id, item.name, item) end
        end)
        r:Hide()
        f.rows[i] = r
    end
    f.status = UI.CreateLabel(f, "", { size = 11, color = "textDim" })
    f.status:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -404 + 12 - 12)
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    f.close = UI.CreateButton(f, L.PICK_CLOSE, 110, 26, function() f:Hide() end, "default")
    f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)

    function f.Run()
        local items, more = Pick.Search(f.kind, edit:GetText(), 12)
        local q = edit:GetText() or ""
        for i = 1, 12 do
            local r, it = f.rows[i], items[i]
            if it then
                r.item = it
                r.name:SetText(it.name)
                r.info:SetText(it.info or "")
                r:Show()
            else
                r.item = nil
                r:Hide()
            end
        end
        if #items > 0 then
            f.status:SetText(more and L.PICK_MORE or string.format(L.PICK_COUNT, #items))
        elseif #q:gsub("%s", "") < MIN_CHARS and not Pick.providers[f.kind] then
            f.status:SetText(L.PICK_TYPE_MORE)
        else
            f.status:SetText(L.PICK_NONE)
        end
    end

    f.wait = nil
    edit:SetScript("OnTextChanged", function(_, user) if user then f.wait = 0.25 end end)
    f:SetScript("OnUpdate", function(self, elapsed)
        if self.wait then
            self.wait = self.wait - (elapsed or 0)
            if self.wait <= 0 then self.wait = nil; self.Run() end
        end
    end)
    f:SetScript("OnShow", function(self)
        self.edit:SetFocus()
    end)
    return f
end

-- kind: "units" | "items" | "objects" | "quests" | Anbieter-Art; onPick(id, name, item)
function Pick.Open(kind, onPick, opts)
    if not UI or not UI.CreatePanel then return false end
    dlg = dlg or Build()
    local L = FW.L
    dlg.kind, dlg.onPick = kind, onPick
    dlg.title:SetText(L["PICK_TITLE_" .. tostring(kind)] or L.PICK_TITLE)
    dlg.edit:SetText((opts and opts.text) or "")
    dlg:Show()
    dlg.Run()
    return true
end
