-- Test der Namenssuche (texlua tests/pick_test.lua)
local fails, n = 0, 0
local function eq(a, b, m) n = n + 1; if a ~= b then fails = fails + 1; print("FEHLER " .. m, a, b) end end
local function Proxy() return setmetatable({}, { __index = function() return function() return Proxy() end end }) end
_G.CreateFrame = function() return Proxy() end
_G.UIParent = Proxy()
local names = { units = { [10] = "Mutanus der Verschlinger", [11] = "Mutanus' Schatten", [12] = "Wolf", [13] = "Der Wolfsmeister" },
    items = { [1] = "Zähes Stockfleisch", [2] = "Stockfleisch-Eintopf" }, quests = {} }
local Seed = {
    Available = function() return true end, Load = function() return true end,
    IDs = function(kind) local l = {} for id in pairs(names[kind] or {}) do l[#l + 1] = id end table.sort(l) return l end,
    Haystack = function(kind, id) return ((names[kind][id]) or ""):lower() end,
    Name = function(kind, id) return names[kind][id] end,
    QuestTitle = function(id) return names.quests[id] end,
    Entity = function(kind, id) if id == 10 then return { l1 = 18, l2 = 19 } end end,
}
local liveUnits = { [99] = { n = "Wolfsjäger" } }
local FW = { UI = setmetatable({}, { __index = function() return function() return Proxy() end end }), L = setmetatable({}, { __index = function(_, k) return k end }),
    Codex = { Seed = Seed, db = { units = liveUnits }, NameOf = function(u) return u.n end } }
_G.Freewood = FW
local NS = {}
assert(loadfile("CreatorPick.lua"))("Freewood-Creator", NS)
local P = NS.Pick

local r = P.Search("units", "mutanus")
eq(#r, 2, "zwei Treffer fuer Mutanus"); eq(r[1].id, 11, "gleicher Rang: kuerzerer Name zuerst")
eq(r[2].info, "18-19", "Stufe als Info")
r = P.Search("units", "MUTANUS DER")
eq(#r, 1, "Gross/Klein egal, mehrere Woerter"); eq(r[1].name, "Mutanus der Verschlinger", "Name")
r = P.Search("units", "wolf")
eq(#r, 3, "Wolf, Wolfsmeister und gelernter Wolfsjaeger"); eq(r[1].name, "Wolf", "kuerzester Treffer zuerst")
local live = false
for _, x in ipairs(r) do if x.id == 99 then live = true end end
eq(live, true, "gelernte Kreatur gefunden")
eq(#P.Search("units", "w"), 0, "zu kurz")
eq(#P.Search("units", ""), 0, "leer")
eq(#P.Search("items", "stockfleisch"), 2, "Items")
eq(P.NameOf("items", 1), "Zähes Stockfleisch", "NameOf Item"); eq(P.NameOf("units", 99), "Wolfsjäger", "NameOf gelernte Kreatur"); eq(P.NameOf("units", 12345), nil, "unbekannt")
-- Anbieter
P.RegisterProvider("inst", { search = function(q) return { { id = 43, name = "Höhlen des Wehklagens" } }, false end, nameOf = function(id) return id == 43 and "Höhlen des Wehklagens" or nil end })
eq(P.Search("inst", "")[1].id, 43, "Anbieter"); eq(P.NameOf("inst", 43), "Höhlen des Wehklagens", "Anbieter NameOf")
-- viele Treffer: Begrenzung
for i = 100, 160 do names.units[i] = "Orc " .. i end
local many, more = P.Search("units", "orc", 40)
eq(#many, 40, "Begrenzung auf 40"); eq(more, true, "mehr Treffer gemeldet")
eq(P.Open("units", function() end), true, "Fenster baut ohne Fehler")
print(string.format("%d Pruefungen, %d Fehler", n, fails))
os.exit(fails == 0 and 0 or 1)
