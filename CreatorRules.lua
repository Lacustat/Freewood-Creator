-- Freewood-Creator: Herausforderungen erstellen (Satz-Editor)
-- Eine Herausforderung wird aus Bausteinen ("Saetzen") zusammengesetzt: Ziele, Regeln, Warnungen, dazu Belohnung (Punkte, Titel, Text).
-- Alles sind reine Daten; Pruefung, Speichern und Spielen uebernimmt der Core (FW.Rules). Namen werden gesucht (CreatorPick), nie als IDs getippt.
--
-- Inhalt
--   1. Anbieter "inst" und "zone" fuer das Suchfenster
--   2. Editor (Liste links, Formular rechts)
-- UNGEPRUEFT im Spiel (Forever). Braucht Freewood-Core ab 0.29.0.

local ADDON, NS = ...

local FW = _G.Freewood
local Creator = NS and NS.Creator
if not FW or not Creator then return end

local G = _G
local UI = FW.UI
local R = FW.Rules
local Pick = FW.Pick
if not R or not Pick or not Creator.RegisterSub then return end

------------------------------------------------------------------------
-- 1. Anbieter
------------------------------------------------------------------------

local function Provider(list, idOf)
    local function Name(e) return R.NameOfEntry(e) end
    return {
        search = function(query, limit)
            local q = tostring(query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            local out, n = {}, 0
            for i, e in ipairs(list) do
                local hay = ((e.de or "") .. "\n" .. (e.en or "")):lower()
                if q == "" or hay:find(q, 1, true) then
                    n = n + 1
                    if #out < limit then out[#out + 1] = { id = idOf(e, i), name = Name(e), info = "" } end
                end
            end
            return out, n > limit
        end,
        nameOf = function(id)
            for i, e in ipairs(list) do if idOf(e, i) == id then return Name(e) end end
            return nil
        end,
    }
end
Pick.RegisterProvider("inst", Provider(R.INSTANCES, function(e) return e.id end))
Pick.RegisterProvider("zone", Provider(R.ZONES, function(_, i) return i end))

------------------------------------------------------------------------
-- 2. Editor
------------------------------------------------------------------------

local LIST_W, ROW_H = 250, 46
local KINDS = { "goal", "rule", "warn" }
local SEC = { goal = "CR_GOALS", rule = "CR_RULES", warn = "CR_WARNS" }
local HINT = { goal = "CR_HINT_GOALS", rule = "CR_HINT_RULES", warn = "CR_HINT_WARNS" }

local function MakeInput(parent, width, maxLetters)
    local box = UI.CreatePanel(parent, "bgDeep", "bronze")
    box:SetSize(width, 26)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetAutoFocus(false)
    edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -2)
    edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 2)
    edit:SetMaxLetters(maxLetters or 100)
    if not edit:SetFont(UI.GetFontPath("body"), 12, "") then edit:SetFont("Fonts\\FRIZQT__.TTF", 12, "") end
    edit:SetTextColor(UI.Color("text"))
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box.edit = edit
    return box
end

-- Aufs Brett stellen (Brett ist optional); art "c" Herausforderung, "a" Erfolg
function Creator.ShareToBoard(art, id)
    local L = FW.L
    local B = FW.Brett
    if not B or not B.Share then FW:Print(L.CR_NO_BOARD) return false end
    if not id then FW:Print(L.CR_SHARE_SAVE_FIRST) return false end
    local oid, status = B.Share(art, id)
    if not oid then
        FW:Print(L["CR_SHARE_ERR_" .. tostring(status)] or tostring(status))
        return false
    end
    FW:Print(status == "updated" and L.CR_SHARE_UPDATED or L.CR_SHARE_DONE)
    return true
end

local function Copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = Copy(x) end
    return o
end

local function FieldLabel(btype, k)
    local L = FW.L
    local a = L["RB_F_" .. btype .. "_" .. k]
    if a ~= "RB_F_" .. btype .. "_" .. k then return a end
    return L["RB_F_" .. k]
end

local function NewDef()
    return { name = "", desc = "", goals = {}, rules = {}, warns = {}, reward = { points = 10, title = "", text = "" } }
end

local function BuildEditor(content)
    local L = FW.L
    local f = CreateFrame("Frame", nil, content)
    local cur = { id = nil, def = NewDef() }
    local listRows = {}
    local sec = {}   -- sec[kind] = { rows = {}, title, hint, add }
    local layoutNow

    ---------------- links: Liste ----------------
    local title = UI.CreateLabel(f, L.CR_LIST, { font = "heading", size = 14, color = "goldLight" })
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local newBtn = UI.CreateButton(f, L.CR_NEW, LIST_W, 28, nil, "primary")
    newBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -28)
    local listScroll = UI.CreateScrollFrame(f)
    listScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -66)
    listScroll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    listScroll:SetWidth(LIST_W)
    local empty = UI.CreateLabel(listScroll.child, L.CR_EMPTY, { size = 12, color = "textDim", justifyV = "TOP" })
    empty:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 4, -6)
    empty:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", -4, -6)
    empty:SetWordWrap(true)

    local sep = f:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(UI.Color("bronze", 0.5))
    sep:SetWidth(1)
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 10, 0)
    sep:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LIST_W + 10, 0)

    ---------------- rechts: Formular ----------------
    local formScroll = UI.CreateScrollFrame(f)
    formScroll:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 22, 0)
    formScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    local form = formScroll.child

    local function Lbl(text, opts)
        return UI.CreateLabel(form, text, opts or { size = 12 })
    end
    local lName, lDesc, lPts, lTitle, lText = Lbl(L.CR_NAME), Lbl(L.CR_DESC), Lbl(L.CR_POINTS), Lbl(L.CR_TITLE), Lbl(L.CR_TEXT)
    local inName, inDesc = MakeInput(form, 420, 60), MakeInput(form, 420, 300)
    local inPts, inTitle, inText = MakeInput(form, 70, 3), MakeInput(form, 220, 30), MakeInput(form, 420, 200)
    local head = Lbl(L.CR_REWARD_HEAD, { font = "heading", size = 13, color = "goldLight" })
    local preview = UI.CreateLabel(form, "", { size = 12, color = "goldLight", justifyV = "TOP" })
    preview:SetWidth(640); preview:SetHeight(48); preview:SetWordWrap(true)
    local previewHead = Lbl(L.CR_PREVIEW, { font = "heading", size = 13, color = "goldLight" })
    local status = UI.CreateLabel(form, "", { size = 12, color = "danger", justifyV = "TOP" })
    status:SetWidth(640); status:SetHeight(32); status:SetWordWrap(true)
    local honor = UI.CreateLabel(form, L.CR_HONOR, { size = 10, color = "textDim", justifyV = "TOP" })
    honor:SetWidth(640); honor:SetHeight(26); honor:SetWordWrap(true)
    local saveBtn = UI.CreateButton(form, L.CREATOR_SAVE, 130, 28, nil, "primary")
    local delBtn = UI.CreateButton(form, L.CREATOR_DELETE, 130, 28, nil, "default")
    local testBtn = UI.CreateButton(form, L.CR_TEST, 190, 28, nil, "default")
    local shareBtn = UI.CreateButton(form, L.CR_SHARE, 190, 28, nil, "default")

    local function ReadHead()
        local d = cur.def
        d.name = inName.edit:GetText() or ""
        d.desc = inDesc.edit:GetText() or ""
        d.reward = d.reward or {}
        d.reward.points = tonumber(inPts.edit:GetText()) or 0
        d.reward.title = inTitle.edit:GetText() or ""
        d.reward.text = inText.edit:GetText() or ""
    end

    local function Preview()
        ReadHead()
        local clean, err = R.Validate(cur.def)
        if clean then
            preview:SetText(R.Describe(clean))
            status:SetText("")
        else
            preview:SetText("")
            status:SetText(L[err] or tostring(err))
        end
    end
    for _, e in ipairs({ inName, inDesc, inPts, inTitle, inText }) do
        e.edit:SetScript("OnTextChanged", function(_, user) if user then Preview() end end)
    end

    ---------------- Bausteinzeilen ----------------
    local function Slot(row, j)
        local s = row.slots[j]
        if s then return s end
        s = {}
        s.num = MakeInput(row, 70, 9)
        s.txt = MakeInput(row, 330, 240)
        s.btn = UI.CreateButton(row, "", 210, 26, nil, "default")
        s.clr = UI.CreateButton(row, "x", 26, 26, nil, "ghost")
        s.dd = UI.CreateDropdown(row, 220, 26, {
            getOptions = function()
                local out = {}
                for _, c in ipairs(R.COUNTERS) do out[#out + 1] = { value = c.key, text = R.NameOfEntry(c) } end
                return out
            end,
            textOf = function(v)
                local c = v and R.CounterEntry(v)
                return c and R.NameOfEntry(c) or L.CR_CHOOSE
            end,
        })
        s.cap = UI.CreateLabel(row, "", { size = 10, color = "textDim" })
        row.slots[j] = s
        return s
    end

    local function HideSlot(s)
        s.num:Hide(); s.txt:Hide(); s.btn:Hide(); s.clr:Hide(); s.dd:Hide(); s.cap:Hide()
    end

    local function NewRow(kind)
        local r = CreateFrame("Frame", nil, form)
        r:SetSize(640, ROW_H)
        r.slots = {}
        r.name = UI.CreateLabel(r, "", { size = 12, color = "goldLight" })
        r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
        r.name:SetWidth(170)
        r.name:SetWordWrap(false)
        r.del = UI.CreateButton(r, "x", 26, 26, nil, "ghost")
        r.del:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        return r
    end

    local function FillRow(row, kind, idx, b)
        local L = FW.L
        row.name:SetText(L["RB_" .. kind .. "_" .. b.type] or b.type)
        row.del:SetScript("OnClick", function()
            table.remove(cur.def[kind .. "s"], idx)
            layoutNow()
        end)
        local spec = R.SPEC[kind][b.type]
        local x = 180
        for j, fl in ipairs(spec.f) do
            local s = Slot(row, j)
            HideSlot(s)
            local w
            if fl.t == "num" then
                w = s.num
                if b[fl.k] == nil then b[fl.k] = fl.def end
                w.edit:SetText(tostring(b[fl.k] or ""))
                w.edit:SetScript("OnTextChanged", function(_, user) if user then b[fl.k] = tonumber(w.edit:GetText()); Preview() end end)
                w:Show()
            elseif fl.t == "text" then
                w = s.txt
                w.edit:SetText(b[fl.k] or "")
                w.edit:SetScript("OnTextChanged", function(_, user) if user then b[fl.k] = w.edit:GetText(); Preview() end end)
                w:Show()
            elseif fl.t == "choice" then
                w = s.dd
                w:SetValue(b[fl.k])
                w.fwOnChange = function(v) b[fl.k] = v; Preview() end
                w:Show()
            elseif fl.t == "pick" then
                w = s.btn
                local nm = b[fl.nameKey or ""]
                if (not nm) and b[fl.k] then nm = Pick.NameOf(fl.kind, b[fl.k]) end
                w:SetLabel(nm or (fl.opt and L.CR_ANY or L.CR_CHOOSE))
                w:SetScript("OnClick", function()
                    Pick.Open(fl.kind, function(id, name)
                        b[fl.k] = id
                        if fl.nameKey then b[fl.nameKey] = name end
                        FillRow(row, kind, idx, b)
                        Preview()
                    end)
                end)
                w:Show()
                if fl.opt then
                    s.clr:ClearAllPoints()
                    s.clr:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x + 214, 2)
                    s.clr:SetScript("OnClick", function()
                        b[fl.k] = nil
                        if fl.nameKey then b[fl.nameKey] = nil end
                        FillRow(row, kind, idx, b)
                        Preview()
                    end)
                    s.clr:Show()
                end
            end
            w:ClearAllPoints()
            w:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x, 2)
            s.cap:ClearAllPoints()
            s.cap:SetPoint("TOPLEFT", row, "TOPLEFT", x, -1)
            s.cap:SetText(FieldLabel(b.type, fl.k) or "")
            s.cap:Show()
            local wid = (fl.t == "num" and 70) or (fl.t == "text" and 330) or (fl.t == "choice" and 220) or 210
            x = x + wid + ((fl.t == "pick" and fl.opt) and 34 or 8)
            if x > 540 and j < #spec.f then x = 180 end
        end
        for j = #spec.f + 1, #row.slots do HideSlot(row.slots[j]) end
    end

    for _, kind in ipairs(KINDS) do
        local S = { rows = {}, used = 0 }
        S.title = Lbl(L[SEC[kind]], { font = "heading", size = 13, color = "goldLight" })
        S.hint = UI.CreateLabel(form, L[HINT[kind]], { size = 10, color = "textDim", justifyV = "TOP" })
        S.hint:SetWidth(640); S.hint:SetHeight(26); S.hint:SetWordWrap(true)
        S.add = UI.CreateDropdown(form, 240, 26, {
            getOptions = function()
                local out = {}
                for _, t in ipairs(R.ORDER[kind]) do out[#out + 1] = { value = t, text = L["RB_" .. kind .. "_" .. t] } end
                return out
            end,
            textOf = function() return L.CR_ADD end,
            onChange = function(v)
                if not v or v == "" then return end
                local list = cur.def[kind .. "s"]
                if #list >= R.LIMITS[kind] then status:SetText(L.RV_MANY); return end
                list[#list + 1] = { type = v }
                layoutNow()
            end,
        })
        sec[kind] = S
    end

    ---------------- Layout ----------------
    function layoutNow()
        local y = 0
        local function At(w, x, yy) w:ClearAllPoints(); w:SetPoint("TOPLEFT", form, "TOPLEFT", x, -yy) end
        At(lName, 4, y + 5); At(inName, 150, y); y = y + 32
        At(lDesc, 4, y + 5); At(inDesc, 150, y); y = y + 40
        for _, kind in ipairs(KINDS) do
            local S = sec[kind]
            At(S.title, 4, y + 5); At(S.add, 150 + 270, y); y = y + 30
            At(S.hint, 4, y); y = y + 28
            local list = cur.def[kind .. "s"]
            for i, b in ipairs(list) do
                local row = S.rows[i]
                if not row then row = NewRow(kind); S.rows[i] = row end
                At(row, 4, y)
                FillRow(row, kind, i, b)
                row:Show()
                y = y + ROW_H
            end
            for i = #list + 1, #S.rows do S.rows[i]:Hide() end
            y = y + 10
        end
        At(head, 4, y + 5); y = y + 30
        At(lPts, 4, y + 5); At(inPts, 150, y); y = y + 32
        At(lTitle, 4, y + 5); At(inTitle, 150, y); y = y + 32
        At(lText, 4, y + 5); At(inText, 150, y); y = y + 40
        At(previewHead, 4, y); y = y + 24
        At(preview, 4, y); y = y + 52
        At(status, 4, y); y = y + 34
        At(saveBtn, 4, y); At(delBtn, 140, y); At(testBtn, 276, y); At(shareBtn, 472, y); y = y + 40
        At(honor, 4, y); y = y + 40
        formScroll:SetContentHeight(y)
        Preview()
    end

    ---------------- Liste ----------------
    local function Mine()
        local out = {}
        for _, d in ipairs(R.List()) do if d.src == "mine" then out[#out + 1] = d end end
        return out
    end

    local function Load(def)
        cur.id = def and def.id or nil
        cur.def = def and Copy(def) or NewDef()
        cur.def.reward = cur.def.reward or { points = 0, title = "", text = "" }
        inName.edit:SetText(cur.def.name or "")
        inDesc.edit:SetText(cur.def.desc or "")
        inPts.edit:SetText(tostring(cur.def.reward.points or 0))
        inTitle.edit:SetText(cur.def.reward.title or "")
        inText.edit:SetText(cur.def.reward.text or "")
        layoutNow()
    end

    local function RenderList()
        local items = Mine()
        for i, d in ipairs(items) do
            local r = listRows[i]
            if not r then
                r = UI.CreateButton(listScroll.child, "", LIST_W - 8, 30, nil, "ghost")
                listRows[i] = r
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 0, -(i - 1) * 34)
            r:SetLabel(d.name)
            r:SetStyle(cur.id == d.id and "primary" or "ghost")
            r:SetScript("OnClick", function() Load(d); RenderList() end)
            r:Show()
        end
        for i = #items + 1, #listRows do listRows[i]:Hide() end
        if #items == 0 then empty:Show() else empty:Hide() end
        listScroll:SetContentHeight(math.max(1, #items * 34))
    end

    newBtn:SetScript("OnClick", function() Load(nil); RenderList() end)
    saveBtn:SetScript("OnClick", function()
        ReadHead()
        local id, err = R.Save(cur.def, cur.id)
        if not id then status:SetText(L[err] or tostring(err)); return end
        cur.id = id
        status:SetText("")
        FW:Print(string.format(L.CR_SAVED, cur.def.name))
        RenderList()
    end)
    delBtn:SetScript("OnClick", function()
        if cur.id then R.Delete(cur.id) end
        Load(nil); RenderList()
    end)
    shareBtn:SetScript("OnClick", function() Creator.ShareToBoard("c", cur.id) end)
    testBtn:SetScript("OnClick", function()
        ReadHead()
        local clean = R.Validate(cur.def)
        if not clean then return end
        local shown = 0
        for _, wr in ipairs(clean.warns) do
            shown = shown + 1
            R.Notify("warn", { name = clean.name, id = "test" }, wr.text)
        end
        if shown == 0 then FW:Print(L.CR_TEST_NONE) end
    end)

    function f.Refresh() RenderList(); layoutNow() end
    Load(nil)
    return f
end

Creator.RegisterSub("challenges", "CREATOR_SUB_CHALLENGES", 3, BuildEditor)
