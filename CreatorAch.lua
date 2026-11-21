-- Freewood-Creator: eigene Erfolge erstellen
-- Ein Erfolg = ein Zaehler aus der Statistik (Spruenge, Emotes, Tode ...) mit 1 bis 4 Schwellen (Bronze bis Platin), Name, Beschreibung und
-- optional einem Titel (ab Gold). Reine Daten; Pruefung, Speichern und Anzeige uebernimmt der Core (FW.Rules, Reiter "Erfolge").
-- UNGEPRUEFT im Spiel (Forever). Braucht Freewood-Core ab 0.30.0.

local ADDON, NS = ...

local FW = _G.Freewood
local Creator = NS and NS.Creator
if not FW or not Creator then return end

local UI = FW.UI
local R = FW.Rules
if not R or not R.SaveAch or not Creator.RegisterSub then return end

local LIST_W = 250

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

local TIERS = { "ACH_TIER_1", "ACH_TIER_2", "ACH_TIER_3", "ACH_TIER_4" }

-- Aus den Eingabefeldern eine Definition bauen (rein, testbar)
function Creator.AchDefFrom(name, desc, key, thresholds, title)
    local t = {}
    for _, v in ipairs(thresholds or {}) do
        local n = tonumber(v)
        if n then t[#t + 1] = n end
    end
    return { name = name, desc = desc, key = key, t = t, title = title }
end

local function BuildEditor(content)
    local L = FW.L
    local f = CreateFrame("Frame", nil, content)
    local cur = { id = nil, key = nil }
    local listRows = {}

    local title = UI.CreateLabel(f, L.CA_LIST, { font = "heading", size = 14, color = "goldLight" })
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local newBtn = UI.CreateButton(f, L.CA_NEW, LIST_W, 28, nil, "primary")
    newBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -28)
    local listScroll = UI.CreateScrollFrame(f)
    listScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -66)
    listScroll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    listScroll:SetWidth(LIST_W)
    local empty = UI.CreateLabel(listScroll.child, L.CA_EMPTY, { size = 12, color = "textDim", justifyV = "TOP" })
    empty:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 4, -6)
    empty:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", -4, -6)
    empty:SetWordWrap(true)

    local sep = f:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(UI.Color("bronze", 0.5))
    sep:SetWidth(1)
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 10, 0)
    sep:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LIST_W + 10, 0)

    local formScroll = UI.CreateScrollFrame(f)
    formScroll:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 22, 0)
    formScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    local form = formScroll.child

    local function Lbl(text, y) local l = UI.CreateLabel(form, text, { size = 12 }); l:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -y - 5); return l end
    Lbl(L.CA_NAME, 0)
    local inName = MakeInput(form, 380, 40); inName:SetPoint("TOPLEFT", form, "TOPLEFT", 150, 0)
    Lbl(L.CA_DESC, 36)
    local inDesc = MakeInput(form, 480, 200); inDesc:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -36)
    -- Erklaerungen als goldenes "i" neben dem Feld (0.16.0, vorher Text darunter)
    if UI.CreateInfoIcon then UI.CreateInfoIcon(form, L.CA_DESC, L.CA_DESC_HINT):SetPoint("LEFT", inDesc, "RIGHT", 6, 0) end
    Lbl(L.CA_COUNTER, 70)
    local dd = UI.CreateDropdown(form, 300, 26, {
        getOptions = function()
            local out = {}
            for _, c in ipairs(R.COUNTERS) do out[#out + 1] = { value = c.key, text = R.NameOfEntry(c) } end
            return out
        end,
        textOf = function(v)
            local c = v and R.CounterEntry(v)
            return c and R.NameOfEntry(c) or L.CR_CHOOSE
        end,
        onChange = function(v) cur.key = v end,
    })
    dd:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -70)
    local head = UI.CreateLabel(form, L.CA_THRESH, { font = "heading", size = 13, color = "goldLight" })
    head:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -114)
    if UI.CreateInfoIcon then UI.CreateInfoIcon(form, L.CA_THRESH, L.CA_THRESH_HINT):SetPoint("LEFT", head, "RIGHT", 6, 0) end
    local inT = {}
    for i = 1, 4 do
        local y = 142 + (i - 1) * 32
        Lbl(L[TIERS[i]] or ("#" .. i), y)
        inT[i] = MakeInput(form, 110, 9); inT[i]:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -y)
    end
    Lbl(L.CA_TITLE, 276)
    local inTitle = MakeInput(form, 260, 30); inTitle:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -276)
    if UI.CreateInfoIcon then UI.CreateInfoIcon(form, L.CA_TITLE, L.CA_TITLE_HINT):SetPoint("LEFT", inTitle, "RIGHT", 6, 0) end
    local status = UI.CreateLabel(form, "", { size = 12, color = "danger", justifyV = "TOP" })
    status:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -314); status:SetWidth(640); status:SetHeight(30); status:SetWordWrap(true)
    local saveBtn = UI.CreateButton(form, L.CREATOR_SAVE, 130, 28, nil, "primary")
    saveBtn:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -352)
    local delBtn = UI.CreateButton(form, L.CREATOR_DELETE, 130, 28, nil, "default")
    delBtn:SetPoint("TOPLEFT", form, "TOPLEFT", 140, -352)
    local shareBtn = UI.CreateButton(form, L.CR_SHARE, 190, 28, function() Creator.ShareToBoard("a", cur.id) end, "default")
    shareBtn:SetPoint("TOPLEFT", form, "TOPLEFT", 276, -352)
    formScroll:SetContentHeight(400)

    local function Read()
        local th = {}
        for i = 1, 4 do th[i] = inT[i].edit:GetText() end
        -- leere Felder am Ende weglassen
        local list = {}
        for i = 1, 4 do if th[i] and th[i] ~= "" then list[#list + 1] = th[i] end end
        return Creator.AchDefFrom(inName.edit:GetText(), inDesc.edit:GetText(), cur.key, list, inTitle.edit:GetText())
    end

    local function Load(def)
        cur.id = def and def.id or nil
        cur.key = def and def.key or nil
        inName.edit:SetText(def and def.name or "")
        inDesc.edit:SetText(def and def.desc or "")
        for i = 1, 4 do inT[i].edit:SetText(def and def.t[i] and tostring(def.t[i]) or "") end
        inTitle.edit:SetText(def and def.title or "")
        dd:SetValue(cur.key)
        status:SetText("")
    end

    local function Mine()
        local out = {}
        for _, d in ipairs(R.ListAch()) do if d.src == "mine" then out[#out + 1] = d end end
        return out
    end

    local function RenderList()
        local items = Mine()
        for i, d in ipairs(items) do
            local r = listRows[i]
            if not r then r = UI.CreateButton(listScroll.child, "", LIST_W - 8, 30, nil, "ghost"); listRows[i] = r end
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
        local id, err = R.SaveAch(Read(), cur.id)
        if not id then status:SetText(L[err] or tostring(err)); return end
        cur.id = id
        status:SetText("")
        FW:Print(string.format(L.CA_SAVED, inName.edit:GetText() or ""))
        RenderList()
    end)
    delBtn:SetScript("OnClick", function()
        if cur.id then R.DeleteAch(cur.id) end
        Load(nil); RenderList()
    end)

    function f.Refresh() RenderList() end
    Load(nil)
    return f
end

Creator.RegisterSub("ach", "CREATOR_SUB_ACH", 2, BuildEditor)
