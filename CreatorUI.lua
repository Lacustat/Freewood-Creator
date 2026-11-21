-- Freewood-Creator: Reiter "Creator" (Liste links, Formular rechts)
local ADDON, NS = ...

local FW = _G.Freewood
local Creator = NS and NS.Creator
if not FW or not Creator then
    return
end

local UI = FW.UI
local ROW_H = 40
local LIST_W = 250
local FORM_H = 830

local function MakeInput(parent, width, maxLetters)
    local box = UI.CreatePanel(parent, "bgDeep", "bronze")
    box:SetSize(width, 26)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetAutoFocus(false)
    edit:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -2)
    edit:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 2)
    edit:SetMaxLetters(maxLetters or 100)
    if not edit:SetFont(UI.GetFontPath("body"), 12, "") then
        edit:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
    end
    edit:SetTextColor(UI.Color("text"))
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box.edit = edit
    return box
end

local function PlaceText(p)
    local L = FW.L
    if not p then return L.CREATOR_NOWHERE end
    local where = string.format("%.1f / %.1f", (p.x or 0) * 100, (p.y or 0) * 100)
    if p.k == "npc" then return string.format("%s #%s  (%s)", p.n or "NPC", tostring(p.id), where) end
    return string.format("%s  (%s)", L.CREATOR_USE_POS, where)
end

local function MapName(m)
    local ok, info = pcall(function() return _G.C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m) end)
    return ok and info and info.name or tostring(m)
end

local function BuildQuests(content)
    local L = FW.L
    local f = CreateFrame("Frame", nil, content)
    local cur = { id = nil, start = nil, turn = nil, way = {}, prec = "normal", cat = "general", req = {} }
    local rows = {}
    local objRows = {}

    ---------------- links: Liste ----------------
    local title = UI.CreateLabel(f, L.CREATOR_LIST, { font = "heading", size = 14, color = "goldLight" })
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    -- Hinweis (nur lokal, Kills zaehlen ...) als goldenes "i" hinter der Ueberschrift (0.16.0, vorher unten im Formular)
    if UI.CreateInfoIcon then UI.CreateInfoIcon(f, L.CREATOR_LIST, L.CREATOR_NOTE):SetPoint("LEFT", title, "RIGHT", 6, 0) end
    local newBtn = UI.CreateButton(f, L.CREATOR_NEW, LIST_W, 28, nil, "primary")
    newBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -28)
    local listScroll = UI.CreateScrollFrame(f)
    listScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -66)
    listScroll:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    listScroll:SetWidth(LIST_W)
    local empty = UI.CreateLabel(listScroll.child, L.CREATOR_EMPTY, { size = 12, color = "textDim", justifyV = "TOP" })
    empty:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 4, -6)
    empty:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", -4, -6)
    empty:SetWordWrap(true)

    local separator = f:CreateTexture(nil, "ARTWORK")
    separator:SetColorTexture(UI.Color("bronze", 0.5))
    separator:SetWidth(1)
    separator:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 10, 0)
    separator:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", LIST_W + 10, 0)

    ---------------- rechts: Formular ----------------
    local formScroll = UI.CreateScrollFrame(f)
    formScroll:SetPoint("TOPLEFT", f, "TOPLEFT", LIST_W + 22, 0)
    formScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    local form = formScroll.child
    formScroll:SetContentHeight(FORM_H)

    local function Label(text, y)
        local l = UI.CreateLabel(form, text, { size = 12 })
        l:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -y - 4)
        return l
    end

    -- Erklaerzeile: immer UNTER dem Feld, feste Hoehe (2 Zeilen), bricht um und kann so nichts ueberlappen
    local HINT_W = 640
    local function Hint(text, yy, x, anchor, w)
        local h = UI.CreateLabel(form, text or "", { size = 10, color = "textDim", justifyV = "TOP" })
        h:SetPoint("TOPLEFT", anchor or form, "TOPLEFT", x or 150, -yy)
        h:SetWidth(w or HINT_W)
        h:SetHeight(26)
        h:SetWordWrap(true)
        return h
    end
    -- Tooltip beim Darueberfahren (Feld und ggf. das Eingabefeld darin)
    local function Tip(widget, title, text)
        if not widget or not text then return end
        local function On(self)
            if not _G.GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(title or "")
            GameTooltip:AddLine(text, 1, 1, 1, true)
            GameTooltip:Show()
        end
        local function Off() if _G.GameTooltip then GameTooltip:Hide() end end
        local targets = { widget }
        if widget.edit then targets[#targets + 1] = widget.edit end
        for _, t in ipairs(targets) do
            if t.HookScript and t.SetScript then
                pcall(function() t:HookScript("OnEnter", On) t:HookScript("OnLeave", Off) end)
            end
        end
    end

    local ROW = 66            -- Zeile mit einem Feld + Erklaerung
    local y = 0
    local function Step(h) local v = y; y = y + h; return v end

    local yy = Step(ROW)
    Label(L.CREATOR_NAME, yy)
    local nameBox = MakeInput(form, 300, 60)
    nameBox:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    local statusLabel = UI.CreateLabel(form, "", { size = 11, color = "textDim", justify = "RIGHT" })
    statusLabel:SetPoint("TOPLEFT", form, "TOPLEFT", 460, -yy - 6)
    Hint(L.CREATOR_H_NAME, yy + 30)
    Tip(nameBox, L.CREATOR_NAME, L.CREATOR_H_NAME)

    yy = Step(ROW)
    Label(L.CREATOR_LEVEL, yy)
    local lvlBox = MakeInput(form, 70, 3)
    lvlBox:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    Hint(L.CREATOR_H_LEVEL, yy + 30)
    Tip(lvlBox, L.CREATOR_LEVEL, L.CREATOR_H_LEVEL)

    -- Genauigkeit: wie nah man an Orte und Wegpunkte heran muss
    local function Options(list, prefix)
        return function()
            local out = {}
            for _, v in ipairs(list) do out[#out + 1] = { value = v, text = FW.L[prefix .. v] } end
            return out
        end
    end
    yy = Step(ROW)
    Label(L.CREATOR_PREC, yy)
    local precDD = UI.CreateDropdown(form, 110, 26, {
        getOptions = Options(Creator.PREC_ORDER, "CREATOR_PREC_"),
        onChange = function(v) cur.prec = v or "normal" end,
    })
    precDD:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    precDD:SetValue("normal")
    Hint(L.CREATOR_H_PREC, yy + 30)

    yy = Step(ROW)
    Label(L.CREATOR_REWARD, yy)
    local rewardBox = MakeInput(form, 300, 120)
    rewardBox:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    Hint(L.CREATOR_H_REWARD, yy + 30)
    Tip(rewardBox, L.CREATOR_REWARD, L.CREATOR_H_REWARD)

    yy = Step(ROW)
    Label(L.CREATOR_MONEY, yy)
    local moneyBox = MakeInput(form, 120, 20)
    moneyBox:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    Hint(L.CREATOR_H_MONEY, yy + 30)
    Tip(moneyBox, L.CREATOR_MONEY, L.CREATOR_H_MONEY)

    yy = Step(130)
    Label(L.CREATOR_TEXT, yy)
    local textArea = UI.CreateTextArea(form, 450, 90)
    textArea:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    textArea.edit:SetMaxLetters(600)
    Hint(L.CREATOR_H_TEXT, yy + 94)

    yy = Step(130)
    Label(L.CREATOR_ENDTEXT, yy)
    local endArea = UI.CreateTextArea(form, 450, 90)
    endArea:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    endArea.edit:SetMaxLetters(600)
    Hint(L.CREATOR_H_ENDTEXT, yy + 94)

    -- Kategorie und Voraussetzung
    yy = Step(ROW)
    Label(L.CREATOR_CAT, yy)
    local catDD = UI.CreateDropdown(form, 150, 26, {
        getOptions = Options(Creator.CATEGORIES, "CREATOR_CAT_"),
        onChange = function(v) cur.cat = v or "general" end,
    })
    catDD:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    catDD:SetValue("general")
    local ApplyTemplate
    local tplDD = UI.CreateDropdown(form, 150, 26, {
        allText = L.CREATOR_TEMPLATE,
        getOptions = Options({ "beast", "delivery", "explore" }, "CREATOR_TPL_"),
        onChange = function(v)
            if v then ApplyTemplate(v) end
            -- Auswahl zeigt wieder "Vorlage"
            if _G.C_Timer and C_Timer.After then C_Timer.After(0, function() if tplDD then tplDD:SetValue(nil) end end) end
        end,
    })
    tplDD:SetPoint("LEFT", catDD, "RIGHT", 12, 0)
    tplDD:SetValue(nil)
    Hint(L.CREATOR_H_CAT, yy + 30)

    yy = Step(ROW)
    Label(L.CREATOR_FOR, yy)
    local classDD = UI.CreateDropdown(form, 150, 26, {
        allText = L.CREATOR_ANY_CLASS,
        getOptions = Options(Creator.CLASSES, "CREATOR_CLASS_"),
        onChange = function(v) cur.req.class = v end,
    })
    classDD:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy)
    classDD:SetValue(nil)
    local facDD = UI.CreateDropdown(form, 150, 26, {
        allText = L.CREATOR_ANY_FACTION,
        getOptions = Options(Creator.FACTIONS, "CREATOR_FACTION_"),
        onChange = function(v) cur.req.faction = v end,
    })
    facDD:SetPoint("LEFT", classDD, "RIGHT", 8, 0)
    facDD:SetValue(nil)
    local raceBox = MakeInput(form, 140, 30)
    raceBox:SetPoint("LEFT", facDD, "RIGHT", 8, 0)
    Hint(L.CREATOR_H_FOR, yy + 30)
    Tip(raceBox, L.CREATOR_FOR, L.CREATOR_RACE_HINT)

    -- Start und Abgabe
    local mapButtons = {}
    local function PlaceRow(label, yy2, key, hintText)
        Label(label, yy2)
        local txt = UI.CreateLabel(form, "", { size = 11, color = "goldLight" })
        txt:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy2 - 5)
        local b1 = UI.CreateButton(form, L.CREATOR_USE_TARGET, 110, 24, function()
            local p = Creator.PlaceFromTarget()
            if p then cur[key] = p; f.Refresh() end
        end, "default")
        b1:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -yy2 - 22)
        local b2 = UI.CreateButton(form, L.CREATOR_USE_POS, 130, 24, function()
            local p = Creator.PlaceFromPosition()
            if p then cur[key] = p; f.Refresh() end
        end, "default")
        b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
        local b3
        b3 = UI.CreateButton(form, L.CREATOR_WAY_MAP, 150, 24, function()
            local ok = Creator.PickFromMap(function(m, x, yv)
                b3:SetLabel(FW.L.CREATOR_WAY_MAP)
                cur[key] = { k = "pos", m = m, x = math.floor(x * 1000 + 0.5) / 1000, y = math.floor(yv * 1000 + 0.5) / 1000 }
                f.Refresh()
            end)
            if ok then
                b3:SetLabel(FW.L.CREATOR_WAY_MAP_WAIT)
                txt:SetText(FW.L.CREATOR_WAY_MAP_HINT)
            end
        end, "default")
        b3:SetPoint("LEFT", b2, "RIGHT", 8, 0)
        mapButtons[#mapButtons + 1] = b3
        Hint(hintText, yy2 + 52)
        return txt
    end
    local startTxt = PlaceRow(L.CREATOR_START, Step(90), "start", L.CREATOR_H_START)
    local turnTxt = PlaceRow(L.CREATOR_TURN, Step(90), "turn", L.CREATOR_H_TURN)

    -- Ziele
    local objTitle = UI.CreateLabel(form, L.CREATOR_OBJS, { font = "heading", size = 13, color = "goldLight" })
    local objY = Step(64)
    objTitle:SetPoint("TOPLEFT", form, "TOPLEFT", 4, -objY)
    local addObj = UI.CreateButton(form, L.CREATOR_ADD_OBJ, 90, 24, nil, "default")
    addObj:SetPoint("TOPLEFT", form, "TOPLEFT", 150, -objY + 2)
    Hint(L.CREATOR_H_OBJS, objY + 30, 4, nil, 760)
    local objBase = y        -- hier beginnen die Zeilen der Ziele

    local objEnd, wayTy = objBase, 0
    local wayBase = CreateFrame("Frame", nil, form)
    wayBase:SetSize(1, 1)
    local function UpdateHeight()
        wayBase:ClearAllPoints()
        wayBase:SetPoint("TOPLEFT", form, "TOPLEFT", 0, -(objEnd + 10))
        formScroll:SetContentHeight(objEnd + 10 + wayTy + 330)
    end

    local function ObjRow(i)
        local r = {}
        r.type = "kill"
        local function Small(text)
            return UI.CreateLabel(form, text or "", { size = 10, color = "textDim" })
        end
        r.lblType, r.lblBox, r.lblCount, r.lblMsg, r.lblCod = Small(L.CREATOR_F_TYPE), Small(""), Small(L.CREATOR_F_COUNT), Small(""), Small(L.CREATOR_F_MAIL_COD)
        r.btn = UI.CreateDropdown(form, 110, 26, {
            getOptions = function()
                local out = {}
                for _, t in ipairs(Creator.TYPES) do out[#out + 1] = { value = t, text = FW.L["CREATOR_TYPE_" .. t] } end
                return out
            end,
            onChange = function(v)
                if not v or v == r.type then return end
                r.type = v
                r.data = {}
                r.msg.edit:SetText(""); r.cod.edit:SetText("")
                f.RefreshObj(i)
            end,
        })
        r.box = MakeInput(form, 200, 80)
        r.count = MakeInput(form, 50, 4)
        r.pick = UI.CreateButton(form, "", 130, 26, function()
            if r.type == "goto" then
                local p = Creator.PlaceFromPosition()
                if p then r.data = { m = p.m, x = p.x, y = p.y } end
            else
                local p = Creator.PlaceFromTarget()
                if p then r.data = { id = p.id }; r.box.edit:SetText(p.n or "") end
            end
            f.RefreshObj(i)
        end, "default")
        r.find = UI.CreateButton(form, L.CREATOR_FIND, 120, 24, function()
            local Pk = NS and NS.Pick
            if not Pk then return end
            if r.type == "collect" then
                Pk.Open("items", function(id, name)
                    r.data = { item = id, itemName = name }
                    r.box.edit:SetText(name)
                    f.RefreshObj(i)
                end, { text = r.box.edit:GetText():match("%a") and r.box.edit:GetText() or "" })
            else
                Pk.Open("units", function(id, name)
                    r.data = { id = id }
                    r.box.edit:SetText(name)
                    f.RefreshObj(i)
                end, { text = r.box.edit:GetText():match("%a") and r.box.edit:GetText() or "" })
            end
        end, "primary")
        r.mapBtn = UI.CreateButton(form, L.CREATOR_WAY_MAP, 150, 24, function()
            local ok = Creator.PickFromMap(function(m, x, yv)
                r.mapBtn:SetLabel(FW.L.CREATOR_WAY_MAP)
                r.data = { m = m, x = math.floor(x * 1000 + 0.5) / 1000, y = math.floor(yv * 1000 + 0.5) / 1000 }
                f.RefreshObj(i)
            end)
            if ok then
                r.mapBtn:SetLabel(FW.L.CREATOR_WAY_MAP_WAIT)
                r.info:SetText(FW.L.CREATOR_WAY_MAP_HINT)
            end
        end, "default")
        mapButtons[#mapButtons + 1] = r.mapBtn
        r.del = UI.CreateButton(form, "X", 26, 26, function()
            r.type, r.data = "kill", {}
            r.box.edit:SetText("")
            r.count.edit:SetText("")
            r.used = false
            f.RefreshObj(i)
        end, "danger")
        r.info = UI.CreateLabel(form, "", { size = 10, color = "textDim" })
        r.msg = MakeInput(form, 392, 300)
        r.cod = MakeInput(form, 130, 20)
        r.hint = Hint("", 0, 4, nil, 760)
        r.yy = 0
        r.data = {}
        return r
    end
    for i = 1, 6 do objRows[i] = ObjRow(i) end

    local function Put(widget, x, yy2, point)
        widget:ClearAllPoints()
        widget:SetPoint(point or "TOPLEFT", form, "TOPLEFT", x, -yy2)
    end

    -- Zeilen der Ziele von oben nach unten setzen; benutzte Zeilen rutschen zusammen
    local function LayoutObjs()
        local cy = objBase
        for i = 1, 6 do
            local r = objRows[i]
            local widgets = { r.btn, r.box, r.count, r.pick, r.find, r.mapBtn, r.del, r.info, r.msg, r.cod, r.hint, r.lblType, r.lblBox, r.lblCount, r.lblMsg, r.lblCod }
            if not r.used then
                for _, w in ipairs(widgets) do w:Hide() end
            else
                local two = r.type == "goto" or r.type == "cast" or r.type == "mail"
                r.yy = cy
                -- Zeile 1: Beschriftungen oben, Felder darunter
                Put(r.lblType, 4, cy); Put(r.lblBox, 120, cy); Put(r.lblCount, 326, cy)
                Put(r.btn, 4, cy + 14); Put(r.box, 120, cy + 14); Put(r.count, 326, cy + 14)
                Put(r.pick, 382, cy + 14); Put(r.del, 518, cy + 14); Put(r.info, 552, cy + 20)
                local hy = cy + 46
                local canFind = r.type == "kill" or r.type == "talk" or r.type == "collect"
                if canFind then Put(r.find, 120, cy + 46); hy = cy + 76 end
                if two then
                    Put(r.lblMsg, 4, cy + 46); Put(r.lblCod, 170, cy + 46)
                    Put(r.msg, 4, cy + 60); Put(r.cod, 170, cy + 60)
                    Put(r.mapBtn, 402, cy + 58)
                    hy = cy + 90
                end
                Put(r.hint, 4, hy)
                cy = cy + (two and 126 or ((r.type == "kill" or r.type == "talk" or r.type == "collect") and 108 or 82))
            end
        end
        objEnd = cy
        UpdateHeight()
    end

    function f.RefreshObj(i)
        local r = objRows[i]
        if r.used then
            r.btn:Show(); r.box:Show(); r.del:Show(); r.hint:Show(); r.lblType:Show(); r.lblBox:Show(); r.info:Show()
            r.btn:SetValue(r.type)
            local hasCount = r.type == "kill" or r.type == "collect" or r.type == "mail"
            r.count:SetShown(hasCount); r.lblCount:SetShown(hasCount)
            r.pick:SetShown(r.type ~= "collect" and r.type ~= "cast" and r.type ~= "mail")
            r.pick:SetLabel(r.type == "goto" and L.CREATOR_USE_POS or L.CREATOR_USE_TARGET)
            local second = r.type == "goto" or r.type == "cast" or r.type == "mail"
            r.msg:SetShown(second); r.lblMsg:SetShown(second)
            r.cod:SetShown(r.type == "mail"); r.lblCod:SetShown(r.type == "mail")
            r.mapBtn:SetShown(r.type == "goto")
            r.find:SetShown(r.type == "kill" or r.type == "talk" or r.type == "collect")
            r.msg:SetWidth(r.type == "mail" and 150 or 392)
            r.lblBox:SetText(L["CREATOR_F_BOX_" .. r.type] or "")
            r.lblMsg:SetText(L["CREATOR_F_MSG_" .. r.type] or "")
            r.hint:SetText(L["CREATOR_H_OBJ_" .. r.type] or "")
            if r.type == "goto" then
                r.info:SetText(r.data.m and string.format("%.1f / %.1f", r.data.x * 100, r.data.y * 100) or "")
            elseif r.data.id then
                r.info:SetText("ID " .. r.data.id)
            elseif r.data.item then
                r.info:SetText("ID " .. r.data.item)
            else
                r.info:SetText("")
            end
        else
            r.info:SetText("")
        end
        LayoutObjs()
    end

    addObj:SetScript("OnClick", function()
        for i = 1, 6 do
            if not objRows[i].used then
                objRows[i].used, objRows[i].type, objRows[i].data = true, "kill", {}
                objRows[i].box.edit:SetText("")
                objRows[i].count.edit:SetText("1")
                f.RefreshObj(i)
                return
            end
        end
    end)

    -- Wegpunkte (alles haengt an wayBase und rutscht mit der Zahl der Ziele)
    local wayTitle = UI.CreateLabel(form, L.CREATOR_WAY, { font = "heading", size = 13, color = "goldLight" })
    wayTitle:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 4, 0)
    local wayMsg = UI.CreateLabel(form, "", { size = 11, color = "textDim" })
    wayMsg:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 260, -1)
    Hint(L.CREATOR_H_WAY, 26, 4, wayBase, 760)
    local function AddWay(m, x, yy2)
        if #cur.way >= Creator.MAX_WAY then wayMsg:SetText(FW.L.CREATOR_WAY_FULL) return false end
        cur.way[#cur.way + 1] = { m = m, x = x, y = yy2 }
        wayMsg:SetText("")
        f.RefreshWay()
        return true
    end
    local wayNow = UI.CreateButton(form, L.CREATOR_WAY_NOW, 130, 24, function()
        local p = Creator.PlaceFromPosition()
        if p then AddWay(p.m, p.x, p.y) end
    end, "default")
    wayNow:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 4, -58)
    local wayMap
    wayMap = UI.CreateButton(form, L.CREATOR_WAY_MAP, 150, 24, function()
        local ok = Creator.PickFromMap(function(m, x, yy2)
            wayMap:SetLabel(FW.L.CREATOR_WAY_MAP)
            AddWay(m, x, yy2)
            if f.Refresh then f.Refresh() end
        end)
        if ok then
            wayMap:SetLabel(FW.L.CREATOR_WAY_MAP_WAIT)
            wayMsg:SetText(FW.L.CREATOR_WAY_MAP_HINT)
        end
    end, "default")
    wayMap:SetPoint("LEFT", wayNow, "RIGHT", 8, 0)
    local wayTypedLbl = UI.CreateLabel(form, L.CREATOR_WAY_TYPED, { size = 11, color = "textDim" })
    wayTypedLbl:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 4, -94)
    local wayX = MakeInput(form, 56, 6)
    wayX:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 330, -90)
    local wayYBox = MakeInput(form, 56, 6)
    wayYBox:SetPoint("LEFT", wayX, "RIGHT", 6, 0)
    local wayAdd = UI.CreateButton(form, L.CREATOR_WAY_ADD, 100, 24, function()
        local x = tonumber((wayX.edit:GetText() or ""):gsub(",", "."))
        local yy2 = tonumber((wayYBox.edit:GetText() or ""):gsub(",", "."))
        local m = Creator.PlayerPoint()
        if not (x and yy2 and x >= 0 and x <= 100 and yy2 >= 0 and yy2 <= 100 and m) then
            wayMsg:SetText("|cffff7060" .. FW.L.CREATOR_WAY_BAD .. "|r")
            return
        end
        if AddWay(m, math.floor(x * 10 + 0.5) / 1000, math.floor(yy2 * 10 + 0.5) / 1000) then
            wayX.edit:SetText(""); wayYBox.edit:SetText("")
        end
    end, "default")
    wayAdd:SetPoint("LEFT", wayYBox, "RIGHT", 8, 0)

    local wayRows = {}
    local WAY_LIST_Y = 126
    for i = 1, Creator.MAX_WAY do
        local r = {}
        local yy2 = WAY_LIST_Y + (i - 1) * 26
        r.txt = UI.CreateLabel(form, "", { size = 12 })
        r.txt:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 8, -yy2 - 5)
        r.up = UI.CreateButton(form, "^", 26, 22, function()
            if i > 1 then cur.way[i], cur.way[i - 1] = cur.way[i - 1], cur.way[i]; f.RefreshWay() end
        end, "default")
        r.up:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 330, -yy2)
        r.dn = UI.CreateButton(form, "v", 26, 22, function()
            if i < #cur.way then cur.way[i], cur.way[i + 1] = cur.way[i + 1], cur.way[i]; f.RefreshWay() end
        end, "default")
        r.dn:SetPoint("LEFT", r.up, "RIGHT", 4, 0)
        r.del = UI.CreateButton(form, "X", 26, 22, function()
            table.remove(cur.way, i)
            f.RefreshWay()
        end, "danger")
        r.del:SetPoint("LEFT", r.dn, "RIGHT", 4, 0)
        wayRows[i] = r
    end
    local wayNone = UI.CreateLabel(form, L.CREATOR_WAY_NONE, { size = 11, color = "textDim" })
    wayNone:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 8, -WAY_LIST_Y - 4)

    -- alles danach haengt an diesem Anker und rutscht mit der Zahl der Wegpunkte
    local tail = CreateFrame("Frame", nil, form)
    tail:SetSize(1, 1)
    local function T(widget, x, yy2, point)
        widget:SetPoint(point or "TOPLEFT", tail, "TOPLEFT", x, -yy2)
    end

    -- Reihenfolge
    local tl1 = UI.CreateLabel(form, L.CREATOR_BEFORE, { size = 12 })
    T(tl1, 4, 4)
    local beforeBox = MakeInput(form, 250, 60)
    T(beforeBox, 190, 0)
    local function AddQuestId(box)
        return function()
            local Pk = NS and NS.Pick
            if not Pk then return end
            Pk.Open("quests", function(id)
                local t = box.edit:GetText() or ""
                if t:match("%S") then t = t .. ", " end
                box.edit:SetText(t .. tostring(id))
            end)
        end
    end
    local beforeFind = UI.CreateButton(form, L.CREATOR_FIND, 100, 26, AddQuestId(beforeBox), "primary")
    T(beforeFind, 450, 0)
    Hint(L.CREATOR_H_BEFORE, 30, 190, tail)
    local tl2 = UI.CreateLabel(form, L.CREATOR_AFTER, { size = 12 })
    T(tl2, 4, 70)
    local afterBox = MakeInput(form, 250, 60)
    T(afterBox, 190, 66)
    local afterFind = UI.CreateButton(form, L.CREATOR_FIND, 100, 26, AddQuestId(afterBox), "primary")
    T(afterFind, 450, 66)
    Hint(L.CREATOR_H_AFTER, 96, 190, tail)

    local autoBox = UI.CreateCheckbox(form, L.CREATOR_AUTO, function() return cur.auto == true end, function(v) cur.auto = v and true or false end)
    T(autoBox, 4, 136)
    Hint(L.CREATOR_H_AUTO, 162, 4, tail, 760)

    -- Knoepfe
    local msg = UI.CreateLabel(form, "", { size = 12, color = "goldLight", justifyV = "TOP" })
    T(msg, 4, 272)
    msg:SetPoint("TOPRIGHT", tail, "TOPRIGHT", -4, -272)
    msg:SetWordWrap(true)
    local save = UI.CreateButton(form, L.CREATOR_SAVE, 110, 28, nil, "primary")
    T(save, 4, 198)
    local accept = UI.CreateButton(form, L.CREATOR_ACCEPT, 130, 28, nil, "default")
    accept:SetPoint("LEFT", save, "RIGHT", 8, 0)
    local reset = UI.CreateButton(form, L.CREATOR_RESET, 170, 28, nil, "default")
    reset:SetPoint("LEFT", accept, "RIGHT", 8, 0)
    local del = UI.CreateButton(form, L.CREATOR_DELETE, 100, 28, nil, "danger")
    del:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    -- aufs Brett stellen (nur mit dem Modul Freewood-Brett)
    local toBoard
    if FW.Brett and FW.Brett.OpenPublish then
        toBoard = UI.CreateButton(form, FW.L.BRETT_TO_BOARD, 130, 28, function()
            if cur.id then FW.Brett.OpenPublish(cur.id) end
        end, "default")
        T(toBoard, 4, 236)
    end

    function f.RefreshWay()
        local n = #cur.way
        for i, r in ipairs(wayRows) do
            local w = cur.way[i]
            r.txt:SetShown(w ~= nil); r.up:SetShown(w ~= nil); r.dn:SetShown(w ~= nil); r.del:SetShown(w ~= nil)
            if w then r.txt:SetText(string.format("%d.  %.1f / %.1f   (%s %s)", i, w.x * 100, w.y * 100, FW.L.CREATOR_WAY_MAP_LABEL, MapName(w.m))) end
        end
        wayNone:SetShown(n == 0)
        local ty = WAY_LIST_Y + (n == 0 and 28 or n * 26 + 10)
        tail:ClearAllPoints()
        tail:SetPoint("TOPLEFT", wayBase, "TOPLEFT", 0, -ty)
        wayTy = ty
        UpdateHeight()
    end

    ApplyTemplate = function(kind)
        local plan = {
            beast = { cat = "beasts", text = "Ich benötige Informationen über ein Wildtier. Du findest es in der Gegend ... Wirke den Zauber auf das Tier und schicke mir die Daten per Post.",
                objs = { "cast", "mail" } },
            delivery = { cat = "delivery", text = "Ich brauche diese Ware. Schicke sie mir per Post.", objs = { "collect", "mail" } },
            explore = { cat = "explore", text = "Sieh dir diesen Ort für mich an.", objs = { "goto", "goto" } },
        }
        local t = plan[kind]
        if not t then return end
        cur.cat = t.cat
        catDD:SetValue(cur.cat)
        if (textArea:GetText() or "") == "" then textArea:SetText(t.text) end
        for i = 1, 6 do
            local r = objRows[i]
            r.used, r.data = false, {}
            r.msg.edit:SetText(""); r.cod.edit:SetText(""); r.box.edit:SetText(""); r.count.edit:SetText("")
            if t.objs[i] then
                r.used, r.type = true, t.objs[i]
                r.count.edit:SetText("1")
            end
            f.RefreshObj(i)
        end
    end

    ---------------- Werte laden / lesen ----------------
    local function Load(id)
        cur.id = id
        local q = id and Creator.Get(id)
        cur.start = q and q.start or nil
        cur.turn = q and q.turn or nil
        cur.auto = q and q.auto == true or false
        cur.way = {}
        for _, w in ipairs(q and q.way or {}) do cur.way[#cur.way + 1] = { m = w.m, x = w.x, y = w.y } end
        Creator.CancelPick()
        wayMsg:SetText("")
        wayMap:SetLabel(FW.L.CREATOR_WAY_MAP)
        for _, b in ipairs(mapButtons) do b:SetLabel(FW.L.CREATOR_WAY_MAP) end
        if autoBox.Refresh then autoBox:Refresh() end
        nameBox.edit:SetText(q and q.name or "")
        lvlBox.edit:SetText(q and tostring(q.lvl) or tostring(_G.UnitLevel and UnitLevel("player") or 1))
        rewardBox.edit:SetText(q and q.reward or "")
        textArea:SetText(q and q.text or "")
        endArea:SetText(q and q.endtext or "")
        moneyBox.edit:SetText(q and Creator.FormatMoney(q.money) or "")
        cur.cat = q and q.cat or "general"
        catDD:SetValue(cur.cat)
        cur.req = { class = q and q.req and q.req.class, faction = q and q.req and q.req.faction }
        classDD:SetValue(cur.req.class)
        facDD:SetValue(cur.req.faction)
        raceBox.edit:SetText(q and q.req and q.req.race or "")
        cur.prec = q and q.prec or "normal"
        precDD:SetValue(cur.prec)
        beforeBox.edit:SetText(q and q.bf and table.concat(q.bf, ", ") or "")
        afterBox.edit:SetText(q and q.af and table.concat(q.af, ", ") or "")
        for i = 1, 6 do
            local r, o = objRows[i], q and q.objs[i]
            r.used = o ~= nil
            r.data = {}
            r.msg.edit:SetText("")
            r.cod.edit:SetText("")
            if o then
                r.type = o.type
                if o.type == "collect" then
                    local nm = NS and NS.Pick and NS.Pick.NameOf("items", o.item)
                    r.box.edit:SetText(nm or tostring(o.item))
                    r.data = { item = o.item, itemName = nm }
                    r.count.edit:SetText(tostring(o.count))
                elseif o.type == "cast" then
                    r.box.edit:SetText(o.name or tostring(o.spell or ""))
                    r.msg.edit:SetText(o.tname or (o.tid and tostring(o.tid)) or "")
                elseif o.type == "mail" then
                    r.box.edit:SetText(o.to or "")
                    r.count.edit:SetText(tostring(o.count or 1))
                    r.msg.edit:SetText(tostring(o.item or ""))
                    r.cod.edit:SetText(Creator.FormatMoney(o.cod))
                elseif o.type == "goto" then
                    r.box.edit:SetText(o.name or "")
                    r.msg.edit:SetText(o.msg or "")
                    r.data = { m = o.m, x = o.x, y = o.y }
                else
                    r.box.edit:SetText(o.name or tostring(o.id or ""))
                    r.data = { id = o.id }
                    r.count.edit:SetText(tostring(o.count or 1))
                end
            end
            f.RefreshObj(i)
        end
        msg:SetText("")
        f.RefreshWay()
        f.Refresh()
    end

    local function Ids(text)
        local list = {}
        for n in tostring(text or ""):gmatch("%d+") do list[#list + 1] = tonumber(n) end
        return list
    end

    local function Collect()
        local def = {
            name = nameBox.edit:GetText(), lvl = tonumber(lvlBox.edit:GetText()), reward = rewardBox.edit:GetText(),
            text = textArea:GetText(), endtext = endArea:GetText(), prec = cur.prec, money = Creator.ParseMoney(moneyBox.edit:GetText()),
            cat = cur.cat, req = { class = cur.req.class, faction = cur.req.faction, race = raceBox.edit:GetText() }, start = cur.start, turn = cur.turn,
            bf = Ids(beforeBox.edit:GetText()), af = Ids(afterBox.edit:GetText()), objs = {}, way = {}, auto = cur.auto == true,
        }
        for _, w in ipairs(cur.way) do def.way[#def.way + 1] = { m = w.m, x = w.x, y = w.y } end
        for i = 1, 6 do
            local r = objRows[i]
            if r.used then
                local text = r.box.edit:GetText() or ""
                local o = { type = r.type }
                if r.type == "collect" then
                    if r.data.item and r.data.itemName == text then
                        o.item = r.data.item
                    else
                        o.item = tonumber(text:match("item:(%d+)")) or tonumber(text:match("%d+"))
                    end
                    o.count = tonumber(r.count.edit:GetText())
                elseif r.type == "cast" then
                    local num = text:match("^%s*(%d+)%s*$")
                    o.spell, o.name = num and tonumber(num) or nil, (not num) and text or nil
                    local t2 = r.msg.edit:GetText() or ""
                    local tn = t2:match("^%s*(%d+)%s*$")
                    o.tid, o.tname = tn and tonumber(tn) or nil, (not tn) and t2 or nil
                elseif r.type == "mail" then
                    local t2 = r.msg.edit:GetText() or ""
                    o.to, o.item = text, tonumber(t2:match("item:(%d+)")) or tonumber(t2:match("%d+"))
                    o.count = tonumber(r.count.edit:GetText())
                    o.cod = Creator.ParseMoney(r.cod.edit:GetText())
                elseif r.type == "goto" then
                    o.m, o.x, o.y, o.name, o.msg = r.data.m, r.data.x, r.data.y, text, r.msg.edit:GetText()
                else
                    o.id = r.data.id or (text:match("^%s*%d+%s*$") and tonumber(text)) or nil
                    o.name = (not text:match("^%s*%d+%s*$")) and text or nil
                    o.count = tonumber(r.count.edit:GetText())
                end
                def.objs[#def.objs + 1] = o
            end
        end
        return def
    end

    function f.Refresh()
        local L2 = FW.L
        local list = Creator.List()
        for _, r in ipairs(rows) do r:Hide() end
        empty:SetShown(#list == 0)
        for i, q in ipairs(list) do
            local r = rows[i]
            if not r then
                r = UI.CreatePanel(listScroll.child, "card", "bronze")
                r:SetHeight(ROW_H - 4)
                r:EnableMouse(true)
                r.name = UI.CreateLabel(r, "", { size = 12 })
                r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -5)
                r.name:SetPoint("RIGHT", r, "RIGHT", -8, 0)
                r.name:SetWordWrap(false)
                r.sub = UI.CreateLabel(r, "", { size = 10, color = "textDim" })
                r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -21)
                r:SetScript("OnMouseUp", function(self) Load(self.qid) end)
                rows[i] = r
            end
            r.qid = q.id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", 0, -(i - 1) * ROW_H)
            r.name:SetText(q.name)
            r.sub:SetText(string.format("#%d  %s  %s", q.id, L2["CREATOR_STATE_" .. (Creator.Status(q.id) or "none")], q.id == cur.id and "<" or ""))
            r:Show()
        end
        listScroll:SetContentHeight(math.max(1, #list * ROW_H))
        startTxt:SetText(PlaceText(cur.start))
        turnTxt:SetText(PlaceText(cur.turn))
        statusLabel:SetText(cur.id and L2["CREATOR_STATE_" .. (Creator.Status(cur.id) or "none")] or "")
        accept:SetShown(cur.id ~= nil and Creator.Status(cur.id) == nil)
        reset:SetShown(cur.id ~= nil and Creator.Status(cur.id) ~= nil)
        del:SetShown(cur.id ~= nil)
    end

    newBtn:SetScript("OnClick", function() Load(nil) end)
    save:SetScript("OnClick", function()
        local id, why = Creator.Save(cur.id, Collect())
        if id then
            cur.id = id
            msg:SetText(string.format(FW.L.CREATOR_SAVED, id))
            f.Refresh()
        else
            msg:SetText("|cffff7060" .. (FW.L["CREATOR_ERR_" .. tostring(why)] or FW.L.CREATOR_ERR_invalid) .. "|r")
        end
    end)
    accept:SetScript("OnClick", function() if cur.id then Creator.Accept(cur.id) end end)
    reset:SetScript("OnClick", function() if cur.id then Creator.Reset(cur.id) end end)
    del:SetScript("OnClick", function()
        if cur.id then
            local gone = Creator.Delete(cur.id)
            if gone then Load(nil) end
        end
    end)

    FW:On("CREATOR_CHANGED", function() if f:IsVisible() then f.Refresh() end end, f)   -- IsVisible: nicht bei geschlossenem Fenster
    f.Load = Load
    f.ApplyTemplate = ApplyTemplate
    Load(nil)
    return f
end

------------------------------------------------------------------------
-- Angebot-Fenster: Text, Ziele, Belohnung, Annehmen/Abgeben/Schliessen (wie bei einer normalen Quest)
------------------------------------------------------------------------

local offerFrame

local function BuildOffer()
    local L = FW.L
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(430, 400)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.title = UI.CreateLabel(f, "", { font = "heading", size = 16, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    f.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -14)
    f.title:SetWordWrap(false)
    f.sub = UI.CreateLabel(f, "", { size = 11, color = "textDim" })
    f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -38)
    f.text = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -62)
    f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -62)
    f.text:SetHeight(110)
    f.text:SetWordWrap(true)
    f.objTitle = UI.CreateLabel(f, L.CREATOR_OFFER_OBJS, { font = "heading", size = 13, color = "goldLight" })
    f.objTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -182)
    f.objs = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.objs:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -204)
    f.objs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -204)
    f.objs:SetHeight(100)
    f.objs:SetWordWrap(true)
    f.rewTitle = UI.CreateLabel(f, L.CREATOR_OFFER_REWARD, { font = "heading", size = 13, color = "goldLight" })
    f.rewTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -312)
    f.reward = UI.CreateLabel(f, "", { size = 12 })
    f.reward:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -332)
    f.reward:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -332)
    f.reward:SetWordWrap(false)
    f.note = UI.CreateLabel(f, "", { size = 11, color = "textDim" })
    f.note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 50)
    f.ok = UI.CreateButton(f, "", 150, 28, function()
        if f.qid then Creator.Confirm(f.qid, f.mode) end
    end, "primary")
    f.ok:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f.close = UI.CreateButton(f, L.CREATOR_OFFER_CLOSE, 130, 28, function() Creator.CloseOffer() end, "default")
    f.close:SetPoint("LEFT", f.ok, "RIGHT", 8, 0)
    f:Hide()

    function f.Fill(id, mode)
        local q = Creator.Get(id)
        if not q then f:Hide() return end
        f.qid, f.mode = id, mode
        f.title:SetText(q.name)
        f.sub:SetText(string.format(FW.L.CREATOR_OFFER_LEVEL, q.lvl))
        local ready0 = mode == "accept" or Creator.IsReady(id)
        local shown = q.text
        if mode == "turnin" and ready0 and q.endtext and q.endtext ~= "" then shown = q.endtext end
        f.text:SetText(shown ~= "" and shown or "")
        local lines = {}
        for _, o in ipairs(Creator.Objectives(id)) do
            lines[#lines + 1] = (o.finished and "|cff6cc070" or "|cffe6e2d6") .. o.text .. "|r"
        end
        f.objs:SetText(table.concat(lines, "\n"))
        local rew = q.reward ~= "" and q.reward or ""
        if (q.money or 0) > 0 then rew = (rew ~= "" and (rew .. "  -  ") or "") .. Creator.FormatMoney(q.money) end
        f.reward:SetText(rew ~= "" and rew or "-")
        f.ok:SetLabel(mode == "accept" and FW.L.CREATOR_OFFER_ACCEPT or FW.L.CREATOR_OFFER_TURNIN)
        local ready = ready0
        local qualifies = mode ~= "accept" or Creator.Qualifies(id)
        if not qualifies then ready = false end
        f.note:SetText(not qualifies and FW.L.CREATOR_REQ_NOT_MET or (ready and "" or FW.L.CREATOR_OFFER_NOTREADY))
        f.ok:SetShown(ready)
        f:Show()
        f:Raise()
    end
    return f
end

-- Hilfefenster fuer den Brief: Pruefliste, "Hinzufuegen", "Senden" (erst wenn alles im Brief liegt)
local mailHelp
local function BuildMailHelp()
    local L = FW.L
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(330, 280)
    if _G.MailFrame then f:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 8, 0) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.title = UI.CreateLabel(f, L.CREATOR_MAILHELP_TITLE, { font = "heading", size = 15, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    f.lines = {}
    for i = 1, 5 do
        local l = UI.CreateLabel(f, "", { size = 12 })
        l:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -40 - (i - 1) * 22)
        l:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -40 - (i - 1) * 22)
        l:SetWordWrap(false)
        f.lines[i] = l
    end
    f.note = UI.CreateLabel(f, L.CREATOR_MAILHELP_NOTE, { size = 11, color = "textDim", justifyV = "TOP" })
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -156)
    f.note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -156)
    f.note:SetHeight(40)
    f.note:SetWordWrap(true)
    f.add = UI.CreateButton(f, L.CREATOR_MAILHELP_ADD, 140, 28, function()
        Creator.MailAdd()
        f.Refresh()
    end, "primary")
    f.add:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
    f.send = UI.CreateButton(f, L.CREATOR_MAILHELP_SEND, 140, 28, function()
        local b = _G.SendMailMailButton
        if b and b.Click then pcall(b.Click, b) end
        f:Hide()
    end, "primary")
    f.send:SetPoint("LEFT", f.add, "RIGHT", 8, 0)
    f.send:Hide()
    f.close = UI.CreateButton(f, L.CREATOR_OFFER_CLOSE, 90, 24, function() f:Hide() end, "default")
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
    f:Hide()

    function f.Refresh()
        local list, all = Creator.MailCheck()
        if not list then f:Hide() return end
        for i, l in ipairs(f.lines) do
            local c = list[i]
            if c then
                l:SetText((c.ok and "|cff6cc070[x] " or "|cffff7060[ ] ") .. c.text .. "|r")
            else
                l:SetText("")
            end
        end
        local st = Creator.GuardState and Creator.GuardState() or "off"
        local locked = st == "locked"
        f.send:SetShown(all and not locked and st ~= "filling" and true or false)
        f.add:SetShown(not all and st ~= "armed" and not locked)
        if locked then f.note:SetText("|cffff7060" .. FW.L.CREATOR_MAILHELP_LOCKED .. "|r")
        elseif st == "filling" then f.note:SetText(FW.L.CREATOR_MAILHELP_FILLING)
        else f.note:SetText(FW.L.CREATOR_MAILHELP_NOTE) end
    end

    local function Loop()
        if not f:IsShown() then return end
        f.Refresh()
        if _G.C_Timer and C_Timer.After then C_Timer.After(0.5, Loop) end
    end
    f:SetScript("OnShow", function() Loop() end)
    return f
end

function Creator.ShowMailHelp()
    if not Creator.FirstMailTask() then return false end
    mailHelp = mailHelp or BuildMailHelp()
    mailHelp:Show()
    mailHelp:Raise()
    mailHelp.Refresh()
    return true
end

FW:On("CREATOR_MAIL_HELP", function(_, allOk)
    -- Zwischenlage: alles ok -> Fenster mit Senden-Knopf, sonst mit Hinzufuegen
    Creator.ShowMailHelp()
end, Creator)
FW:On("CREATOR_MAIL_UPDATE", function() if mailHelp and mailHelp:IsShown() then mailHelp.Refresh() end end, Creator)
-- Fehlerfenster bei veraendertem Brief: "OK" schliesst auch den Briefkasten
local lockDlg
local function ShowLockDialog()
    local L = FW.L
    if not lockDlg then
        local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
        f:SetSize(400, 150)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f.title = UI.CreateLabel(f, L.CREATOR_LOCKED_TITLE, { font = "heading", size = 16, color = "goldLight" })
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
        f.text = UI.CreateLabel(f, L.CREATOR_LOCKED_TEXT, { size = 12, justifyV = "TOP" })
        f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42)
        f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42)
        f.text:SetHeight(60)
        f.text:SetWordWrap(true)
        f.ok = UI.CreateButton(f, L.CREATOR_LOCKED_OK, 220, 28, function()
            f:Hide()
            if _G.CloseMail then pcall(CloseMail) end
            if _G.MailFrame and MailFrame.IsShown and MailFrame:IsShown() then
                if _G.HideUIPanel then pcall(HideUIPanel, MailFrame) else MailFrame:Hide() end
            end
        end, "primary")
        f.ok:SetPoint("BOTTOM", f, "BOTTOM", 0, 14)
        f:Hide()
        lockDlg = f
    end
    lockDlg:Show()
    lockDlg:Raise()
end
Creator.ShowLockDialog = ShowLockDialog

-- Frage beim Oeffnen des Briefkastens: Quest abgeben?
local askDlg
local function ShowAskDialog(id, i)
    local L = FW.L
    local q = Creator.Get(id)
    local o = q and q.objs[i]
    if not o then return end
    if not askDlg then
        local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
        f:SetSize(460, 250)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f.title = UI.CreateLabel(f, L.CREATOR_ASK_TITLE, { font = "heading", size = 16, color = "goldLight" })
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -16)
        f.quest = UI.CreateLabel(f, "", { font = "heading", size = 14, color = "text" })
        f.quest:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -46)
        f.quest:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -46)
        f.quest:SetWordWrap(false)
        f.sep = f:CreateTexture(nil, "ARTWORK")
        f.sep:SetColorTexture(UI.Color("bronze"))
        f.sep:SetHeight(1)
        f.sep:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -72)
        f.sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -72)
        f.rows = {}
        local names = { L.CREATOR_ASK_TO, L.CREATOR_ASK_ITEM, L.CREATOR_ASK_CODL }
        for n = 1, 3 do
            local lab = UI.CreateLabel(f, names[n], { size = 12, color = "textDim" })
            lab:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -84 - (n - 1) * 26)
            lab:SetWidth(100)
            local val = UI.CreateLabel(f, "", { size = 13, color = "goldLight" })
            val:SetPoint("TOPLEFT", f, "TOPLEFT", 126, -84 - (n - 1) * 26)
            val:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -84 - (n - 1) * 26)
            val:SetWordWrap(false)
            f.rows[n] = val
        end
        f.note = UI.CreateLabel(f, L.CREATOR_ASK_NOTE, { size = 11, color = "textDim", justifyV = "TOP" })
        f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -170)
        f.note:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -170)
        f.note:SetHeight(34)
        f.note:SetWordWrap(true)
        f.yes = UI.CreateButton(f, L.CREATOR_ASK_YES, 230, 30, function()
            local qid = f.qid
            f:Hide()
            Creator.AnswerMail(qid, true)
        end, "primary")
        f.yes:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 16)
        f.no = UI.CreateButton(f, L.CREATOR_ASK_NO, 130, 30, function()
            local qid = f.qid
            f:Hide()
            Creator.AnswerMail(qid, false)
        end, "default")
        f.no:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
        f:Hide()
        askDlg = f
    end
    local nm = o.name
    if not nm and _G.GetItemInfo then nm = GetItemInfo(o.item) end
    askDlg.qid = id
    askDlg.quest:SetText("\"" .. tostring(q.name) .. "\"")
    askDlg.rows[1]:SetText(tostring(o.to or ""))
    askDlg.rows[2]:SetText(string.format("%dx %s", o.count or 1, nm or ("#" .. tostring(o.item))))
    local cod = o.cod or 0
    askDlg.rows[3]:SetText(cod > 0 and ((_G.GetCoinTextureString and GetCoinTextureString(cod)) or Creator.FormatMoney(cod)) or L.CREATOR_ASK_NOCOD)
    askDlg:Show()
    askDlg:Raise()
end
Creator.ShowAskDialog = ShowAskDialog
FW:On("CREATOR_MAIL_ASK", function(_, id, i) ShowAskDialog(id, i) end, Creator)
FW:On("CREATOR_MAIL_ASK_CLOSE", function() if askDlg then askDlg:Hide() end end, Creator)
FW:On("CREATOR_MAIL_LOCKED", function() ShowLockDialog() end, Creator)
FW:On("CREATOR_MAIL_HELP_CLOSE", function() if mailHelp then mailHelp:Hide() end if lockDlg then lockDlg:Hide() end end, Creator)

SLASH_FREEWOODBRIEF1 = "/fwbrief"
SlashCmdList["FREEWOODBRIEF"] = function() Creator.ShowMailHelp() end

local noticeFrame
local function BuildNotice()
    local f = UI.CreatePanel(UIParent, "bgDeep", "gold")
    f:SetSize(420, 220)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.title = UI.CreateLabel(f, "", { font = "heading", size = 16, color = "goldLight" })
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    f.title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -14)
    f.title:SetWordWrap(false)
    f.text = UI.CreateLabel(f, "", { size = 12, justifyV = "TOP" })
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -44)
    f.text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -44)
    f.text:SetHeight(120)
    f.text:SetWordWrap(true)
    f.ok = UI.CreateButton(f, FW.L.CREATOR_OK, 110, 28, function() f:Hide() end, "primary")
    f.ok:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 14)
    f:Hide()
    return f
end
FW:On("CREATOR_NOTICE", function()
    local n = Creator.notice
    if not n then return end
    noticeFrame = noticeFrame or BuildNotice()
    noticeFrame.title:SetText(n.title or "")
    noticeFrame.text:SetText(n.text or "")
    noticeFrame:Show()
    noticeFrame:Raise()
end, Creator)

FW:On("CREATOR_OFFER", function(_, id, mode)
    offerFrame = offerFrame or BuildOffer()
    offerFrame.Fill(id, mode)
end, Creator)
FW:On("CREATOR_OFFER_CLOSED", function()
    if offerFrame then offerFrame:Hide() end
end, Creator)
FW:On("CREATOR_CHANGED", function()
    if offerFrame and offerFrame:IsShown() and offerFrame.qid then offerFrame.Fill(offerFrame.qid, offerFrame.mode) end
end, offerFrame or Creator)

------------------------------------------------------------------------
-- Unterreiter: Quests | Erfolge | Herausforderungen
-- Weitere Dateien melden sich mit Creator.RegisterSub(id, textKey, order, build) an; build(parent) gibt einen Frame mit Refresh() zurueck.
------------------------------------------------------------------------

Creator.subs = Creator.subs or {}
function Creator.RegisterSub(id, textKey, order, build)
    for _, s in ipairs(Creator.subs) do if s.id == id then return end end
    Creator.subs[#Creator.subs + 1] = { id = id, textKey = textKey, order = order or 100, build = build }
    table.sort(Creator.subs, function(a, b) return a.order < b.order end)
end
Creator.RegisterSub("quests", "CREATOR_SUB_QUESTS", 1, BuildQuests)

local function Build(content)
    local L = FW.L
    local w = CreateFrame("Frame", nil, content)
    local active
    local buttons, frames = {}, {}
    local x = 0
    for _, s in ipairs(Creator.subs) do
        local b = UI.CreateButton(w, L[s.textKey], 150, 26, function() w.Select(s.id) end, "ghost")
        b:SetPoint("TOPLEFT", w, "TOPLEFT", x, 0)
        b.sid = s.id
        buttons[#buttons + 1] = b
        x = x + 156
    end
    function w.Select(id)
        active = id
        for _, s in ipairs(Creator.subs) do
            if s.id == id and not frames[id] then
                local fr = s.build(w)
                fr:ClearAllPoints()
                fr:SetPoint("TOPLEFT", w, "TOPLEFT", 0, -34)
                fr:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 0, 0)
                frames[id] = fr
            end
        end
        for sid, fr in pairs(frames) do
            if sid == id then fr:Show() else fr:Hide() end
        end
        for _, b in ipairs(buttons) do b:SetStyle(b.sid == id and "primary" or "ghost") end
        local fr = frames[id]
        if fr and fr.Refresh then fr.Refresh() end
    end
    function w.Refresh() w.Select(active or "quests") end
    return w
end

UI:RegisterTab("creator", {
    label = function() return FW.L.CREATOR_TAB end,
    order = 55,
    build = Build,
    onShow = function(f) f.Refresh() end,
})

SLASH_FREEWOODCREATOR1 = "/fwcreator"
SlashCmdList["FREEWOODCREATOR"] = function() UI:Toggle("creator") end
