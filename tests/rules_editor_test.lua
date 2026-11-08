-- Test des Herausforderungs-Editors im Creator (texlua tests/rules_editor_test.lua, Core liegt unter ../freewood-forever-core)
local CORE = os.getenv("FW_CORE") or "../freewood-forever-core"
local fails, n = 0, 0
local function eq(a, b, m) n = n + 1; if a ~= b then fails = fails + 1; print("FEHLER " .. m, a, b) end end

local function Frame()
    local o = { text = "" }
    return setmetatable(o, { __index = function(t, k)
        if k == "GetText" then return function(self) return self.text end end
        if k == "SetText" then return function(self, v) self.text = v end end
        if k == "SetLabel" then return function(self, v) self.label = v end end
        if k == "SetScript" then return function(self, ev, fn) local sc = rawget(self, "scripts"); if not sc then sc = {}; rawset(self, "scripts", sc) end; sc[ev] = fn end end
        if k == "child" or k == "scroll" or k == "edit" then local c = Frame(); rawset(t, k, c); return c end
        if k == "GetWidth" or k == "GetHeight" then return function() return 600 end end
        if k == "SetValue" then return function(self, v) self.value = v end end
        return function() return Frame() end
    end })
end
_G.CreateFrame = function() return Frame() end
_G.UIParent = Frame()
_G.time = function() return 100 end
local created = { dropdowns = {}, buttons = {} }
local UI = setmetatable({
    CreatePanel = function() return Frame() end,
    CreateButton = function(_, label, _, _, fn) local b = Frame(); b.label = label; b.fn = fn; created.buttons[#created.buttons + 1] = b; return b end,
    CreateDropdown = function(_, _, _, opts) local d = Frame(); d.opts = opts; created.dropdowns[#created.dropdowns + 1] = d; return d end,
    CreateScrollFrame = function() return Frame() end,
    CreateLabel = function(_, t) local l = Frame(); l.text = t or ""; return l end,
    Color = function() return 1, 1, 1 end, GetFontPath = function() return "x" end,
    RegisterTab = function() end,
}, { __index = function() return function() return Frame() end end })

local printed = {}
local FW = { UI = UI, activeLocale = "enUS", modules = {}, locales = {}, chardb = {}, Util = { IsSecret = function() return false end },
    Print = function(_, t) printed[#printed + 1] = t end, Fire = function() end, RegisterEvent = function() end, On = function() end }
FW.L = setmetatable({}, { __index = function(_, k) return FW.locales[k] or k end })
function FW:AddLocale(loc, t) if loc == "enUS" then for k, v in pairs(t) do FW.locales[k] = v end end end
function FW:NewModule(name, opts) opts.db = { defs = {}, seq = 0, done = {}, titles = {} }; self.modules[name] = opts; return opts end
_G.Freewood = FW
_G.SlashCmdList = {}

local function CoreLoad(f) assert(loadfile(CORE .. "/" .. f))("Freewood-Core", FW) end
CoreLoad("Core/RulesLocales.lua"); CoreLoad("Core/RulesData.lua"); CoreLoad("Core/Rules.lua")
local NS = { Creator = {} }
local function Load(f) assert(loadfile(f))("Freewood-Creator", NS) end
Load("Locales.lua")
Load("CreatorPick.lua")
NS.Creator.subs = {}
function NS.Creator.RegisterSub(id, key, order, build) NS.Creator.subs[#NS.Creator.subs + 1] = { id = id, key = key, build = build } end
Load("CreatorRules.lua")
Load("CreatorAch.lua")
local P = FW.Pick

-- Anbieter
local r = P.Search("inst", "wehklagen")
eq(#r, 1, "Instanz nach deutschem Namen"); eq(r[1].id, 43, "Kennung Wehklagen")
eq(#P.Search("inst", "wailing"), 1, "Instanz nach englischem Namen")
eq(#P.Search("inst", "", 100) >= 20, true, "leere Suche zeigt alle")
eq(P.NameOf("inst", 43) ~= nil, true, "NameOf Instanz")
eq(#P.Search("zone", "barrens") >= 1, true, "Zone englisch")
eq(P.NameOf("zone", 1) ~= nil, true, "NameOf Zone")
eq(P.NameOf("zone", 99999), nil, "unbekannte Zone")

-- Anmeldung als Unterreiter
eq(#NS.Creator.subs, 2, "zwei Unterreiter angemeldet"); eq(NS.Creator.subs[1].id, "challenges", "Kennung"); eq(NS.Creator.subs[2].id, "ach", "Kennung Erfolge")

-- Erfolge-Editor
local d = NS.Creator.AchDefFrom("Huepfer", "Springe {n} mal.", "jumps", { "10", "", "100", "abc" }, "der Springer")
eq(#d.t, 2, "leere und ungueltige Schwellen weggelassen"); eq(d.t[2], 100, "Schwelle als Zahl")
local aid = FW.Rules.SaveAch(d)
eq(aid, "A1", "Erfolg gespeichert"); eq(FW.Rules.GetAch(aid).name, "Huepfer", "Name gelesen")
eq(select(2, FW.Rules.SaveAch(NS.Creator.AchDefFrom("X", "", "jumps", {}, ""))), "RV_THRESH", "ohne Schwellen abgelehnt")
FW.Rules.DeleteAch(aid)

-- Editor bauen und bedienen
local f = NS.Creator.subs[1].build(Frame())
f.Refresh()
local adds = {}
for _, d in ipairs(created.dropdowns) do if d.opts and d.opts.getOptions then adds[#adds + 1] = d end end
-- die ersten drei Auswahlfelder sind "Baustein hinzufuegen" fuer Ziele, Regeln, Warnungen
local function Types(dd) local t = {}; for _, o in ipairs(dd.opts.getOptions()) do t[#t + 1] = o.value end; return t end
local goalTypes = Types(adds[1]); eq(goalTypes[1], "kill", "Zielbausteine"); eq(#goalTypes, 6, "6 Zielarten")
eq(#Types(adds[2]), 7, "7 Regelarten"); eq(#Types(adds[3]), 4, "4 Warnungsarten")
adds[1].opts.onChange("level")
adds[2].opts.onChange("nogroup")
adds[3].opts.onChange("start")

-- Namen und Speichern: Name fehlt -> Fehler, nichts gespeichert
local save
for _, b in ipairs(created.buttons) do if b.label == FW.L.CREATOR_SAVE then save = b end end
eq(save ~= nil, true, "Speichern-Knopf")
local function Click(b) local sc = rawget(b, "scripts"); local fn = (sc and sc.OnClick) or rawget(b, "fn"); if fn then fn(b) end end
Click(save)
eq(#FW.Rules.List(), 0, "ohne Name nicht gespeichert")

local fa = NS.Creator.subs[2].build(Frame()); fa.Refresh()
eq(type(fa.Refresh), "function", "Erfolge-Editor gebaut")
-- Aufs Brett
eq(NS.Creator.ShareToBoard("c", "L1"), false, "ohne Brett nichts")
local posted
FW.Brett = { Share = function(art, id) posted = art .. id; return 1, "new" end }
eq(NS.Creator.ShareToBoard("c", nil), false, "ohne Speichern nicht")
eq(NS.Creator.ShareToBoard("a", "A1"), true, "mit Brett gestellt"); eq(posted, "aA1", "Art und Kennung weitergegeben")
FW.Brett = { Share = function() return nil, "full" end }
eq(NS.Creator.ShareToBoard("c", "L1"), false, "voll")
print(string.format("%d Pruefungen, %d Fehler", n, fails))
os.exit(fails == 0 and 0 or 1)
