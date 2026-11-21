# Freewood-Creator

**Deutsch & English · German & English.** Autor · Author: Lacustat. Version 0.16.0 · Interface 16001 (World of Warcraft: Forever).

## Inhalt · Contents
- [Deutsch](#deutsch)
- [English](#english)
- [Tastenbelegung · Key bindings](#tastenbelegung--key-bindings)
- [Änderungen · Changes](#änderungen--changes)

## Deutsch

### Was ist das?
Mit dem Creator erstellst du eigene Quests: töten, sammeln, hingehen, mit jemandem sprechen. Sie erscheinen in deinem Levelplan und lassen sich wie normale Quests annehmen und abgeben. Die Quests bleiben auf deinem Rechner.

### Funktionen
- Ziele: Töten, Sammeln, Hingehen (auch mit Wegpunkten und Karten-Klick), Sprechen mit, Zaubern, Brief senden.
- Start und Abgabe an einem NPC oder an einer Position; Abschlusstext, Text beim Erreichen, einstellbare Genauigkeit.
- Reihenfolge im Plan über „Kommt vor / nach“; Kategorie, Voraussetzung (Klasse, Fraktion, Volk), Belohnung.
- Vorlagen (Wildtierdaten, Item liefern, Ort erkunden) und Briefe mit Nachnahme-Vorlage.
- Fortschritt pro Charakter; eigene Quests bekommen IDs ab 9000001.

### Abhängigkeiten
- Benötigt: `Freewood-Core`, `Freewood-Codex`
- Optional: `Freewood-Quest`, `Freewood-Dev`, `Freewood-Beasts`, `Freewood-Brett`

### Befehle
- `/fwcreator`: Reiter öffnen
- `/fwbrief`: Brief-Vorlage am Briefkasten

### Installation
Den Ordner `Freewood-Creator` nach `World of Warcraft\_forever_\Interface\AddOns\` kopieren. Neue Dateien lädt das Spiel erst nach einem kompletten Neustart; ein `/reload` genügt nur, wenn sich bestehende Dateien geändert haben. Fehler sichtbar machen: `/console scriptErrors 1`, danach `/reload`.

### Hinweise

- Die Quests werden nie automatisch geteilt. Mit dem Modul Brett können Aufträge anderen Spielern angeboten werden.

### Lizenz
GPL-3.0, siehe `LICENSE`.

---

## English

### What is it?
With the Creator you build your own quests: kill, collect, go somewhere, talk to someone. They appear in your level plan and can be accepted and turned in like normal quests. The quests stay on your computer.

### Features
- Objectives: kill, collect, go to (also with waypoints and map click), talk to, cast, send a letter.
- Start and turn-in at an NPC or at a position; completion text, text on arrival, adjustable accuracy.
- Order in the plan via “comes before / after”; category, requirement (class, faction, race), reward.
- Templates (beast data, deliver an item, explore a place) and letters with a cash-on-delivery template.
- Progress per character; your own quests get IDs from 9000001.

### Dependencies
- Required: `Freewood-Core`, `Freewood-Codex`
- Optional: `Freewood-Quest`, `Freewood-Dev`, `Freewood-Beasts`, `Freewood-Brett`

### Commands
- `/fwcreator`: Reiter öffnen
- `/fwbrief`: Brief-Vorlage am Briefkasten

### Installation
Copy the folder `Freewood-Creator` to `World of Warcraft\_forever_\Interface\AddOns\`. New files only load after a full game restart; a `/reload` is enough only when existing files changed. To see errors: `/console scriptErrors 1`, then `/reload`.

### Notes

- Quests are never shared automatically. With the Brett module, jobs can be offered to other players.

### License
GPL-3.0, see `LICENSE`.

## Tastenbelegung · Key bindings
**DE:** Unter Optionen > Tastaturbelegung gibt es einen eigenen Abschnitt für dieses Modul. Dort lässt sich eine Taste zum Öffnen und Schließen des Reiters belegen (zum Beispiel J für die Gilde). Ist der Reiter schon offen, schließt dieselbe Taste das Fenster. Nach der Installation einmal das Spiel neu starten, damit die neue Datei Bindings.xml gelesen wird.
**EN:** Options > Key Bindings has its own section for this module. Bind a key to open and close the tab (for example J for the guild). If the tab is already open, the same key closes the window. Restart the game once after installing so the new Bindings.xml file is read.

## Änderungen · Changes
**0.16.0 DE:** Erklärungen als goldenes „i“ aus dem Core (braucht Core 0.58.0): Hinweis zu deinen Quests hinter „Meine Quests“ statt unten im Formular, Erfolgsformular (Beschreibung, Schwellen, Titel) mit „i“ neben dem Feld und dadurch kompakter, Namenssuche mit „i“ hinter dem Titel. Hinweise, die sich ändern (Briefhilfe, Bestätigung), bleiben sichtbar. Ungeprüft im Spiel. **EN:** explanations as the golden "i" from the Core (needs Core 0.58.0): note on your quests behind "My quests" instead of at the bottom of the form, achievement form (description, thresholds, title) with an "i" next to the field and thus more compact, name search with an "i" behind the title. Hints that change (mail help, confirmation) stay visible. Unchecked in game.

**0.15.4 DE:** Die Namenssuche liest zusätzlich den Katalog des Codex (eigener Katalog-Lauf zuerst, dann die Forever-Startdaten). So findet sie auch hergestellte Items wie Feueröl sowie Forever-eigene NPCs und Quests, die in den pfQuest-Daten fehlen. Doppelte Treffer werden zusammengeführt; Ä, Ö und Ü sind bei der Suche groß oder klein egal. Der Katalog hat nur deutsche Namen. Test `texlua tests/pick_test.lua`. Ungeprüft im Spiel. **EN:** The name search also reads the Codex catalog (own catalog run first, then the Forever starter data). It now finds crafted items such as Fire Oil as well as Forever-only NPCs and quests missing from the pfQuest data. Duplicate hits are merged; Ä, Ö and Ü match in either case. The catalog has German names only. Test `texlua tests/pick_test.lua`. Unchecked in game.
**0.15.3 DE:** Die Item-Suche schließt jetzt die Reagenzientasche (Tasche 5, Kräuter und Erze) ein. Freie Plätze werden weiter nur in den normalen Taschen gezählt. Test `texlua tests/reagentbag_test.lua`. Ungeprüft im Spiel. **EN:** The item search now includes the reagent bag (bag 5, herbs and ores). Free slots are still counted in the normal bags only. Test `texlua tests/reagentbag_test.lua`. Unchecked in game.
**0.15.0 DE:** Knopf „Aufs Brett“ im Herausforderungs- und im Erfolge-Editor: stellt die gespeicherte Herausforderung beziehungsweise den Erfolg aufs Brett (Freewood-Brett ab 0.7.0, optional). Höchstens 5 je Art; erneutes Einstellen aktualisiert den Eintrag. Andere übernehmen sie im Reiter „Brett: Neues“. **EN:** Button "Post on board" in the challenge and achievement editors: posts the saved challenge or achievement on the board (Freewood-Brett 0.7.0 or newer, optional). At most 5 per kind; posting again updates the entry. Others take them over in the "Board: New" tab.
**0.14.0 DE:** Unterreiter „Erfolge“: eigene Erfolge erstellen. Ein Erfolg besteht aus Name, Beschreibung (mit {n} für die Zahl), einem Zähler aus der Statistik (Sprünge, Emotes, Tode ...), 1 bis 4 Schwellen (Bronze bis Platin) und optional einem Titel (ab Gold). Gespeichert im Core (Freewood-Core ab 0.30.0); der Erfolg erscheint im Reiter „Erfolge“ in der Kategorie „Eigene“. Datei `CreatorAch.lua`, Test `texlua tests/rules_editor_test.lua`. Ungeprüft im Spiel. **EN:** Sub-tab "Achievements": create your own achievements. An achievement has a name, a description (with {n} for the number), a statistics counter (jumps, emotes, deaths ...), 1 to 4 thresholds (Bronze to Platinum) and optionally a title (from Gold). Saved in the Core (Freewood-Core 0.30.0 or newer); it shows in the "Achievements" tab in the category "My own". File `CreatorAch.lua`, test `texlua tests/rules_editor_test.lua`. Unchecked in game.
**0.13.0 DE:** Der Reiter „Creator“ hat jetzt Unterreiter: Quests (wie bisher) und Herausforderungen (Erfolge folgen). Der Herausforderungs-Editor setzt eine Herausforderung aus Bausteinen („Sätzen“) zusammen: Ziele (Kreatur besiegen, Stufe, Quest, Zone, Gegenstände, Zähler), Regeln (ohne Gruppe, höchstens N Spieler, unter Stufe N, höchstens N Tode, Zeitlimit, in einer Instanz bleiben, nur mit Partner), Warnungen (zu Beginn, bei Stufe, in Zone, Restzeit) und Belohnung (Punkte, Titel, Text). Kreaturen, Quests, Gegenstände, Instanzen und Zonen werden über das Suchfenster nach Namen gewählt. Darunter steht der Inhalt in einfachen Worten; „Meine Warnungen anzeigen“ zeigt die Hinweise zum Ausprobieren. Gespeichert wird im Core (Freewood-Core ab 0.29.0), gespielt im Hauptreiter „Herausforderungen“. Datei `CreatorRules.lua`, Test `texlua tests/rules_editor_test.lua` (Core-Ordner per `FW_CORE`). Ungeprüft im Spiel. **EN:** The "Creator" tab now has sub-tabs: Quests (as before) and Challenges (achievements follow). The challenge editor builds a challenge from blocks ("sentences"): goals (defeat a creature, level, quest, zone, items, counter), rules (no group, at most N players, below level N, at most N deaths, time limit, stay in an instance, only with a partner), warnings (at start, at level, in zone, time left) and a reward (points, title, text). Creatures, quests, items, instances and zones are chosen by name in the search window. Below, the content is shown in plain words; "Show my warnings" previews the notices. Saved in the Core (Freewood-Core 0.29.0 or newer), played in the main tab "Challenges". File `CreatorRules.lua`, test `texlua tests/rules_editor_test.lua` (Core folder via `FW_CORE`). Unchecked in game.
**0.12.0 DE:** Namenssuche statt IDs: Bei den Zielen Töten, Sprechen mit und Sammeln gibt es den Knopf „Suchen ...“. Ein Fenster sucht nach dem Namen (Deutsch oder Englisch, aus den Startdaten des Codex plus den vom Spiel gelernten Kreaturen); ein Klick auf den Treffer trägt Name und ID ein. Dasselbe gibt es bei „Kommt vor / nach“ für Quests. Neue Datei `CreatorPick.lua` (`FW.Pick`: `Search`, `Open`, `RegisterProvider` für weitere Arten wie Instanzen). Test: `texlua tests/pick_test.lua`. Ungeprüft im Spiel. **EN:** Search by name instead of IDs: the kill, talk-to and collect objectives have a "Search ..." button. A window searches by name (German or English, from the Codex starter data plus creatures learned in the game); clicking a result fills in name and ID. The same for "comes before / after" quests. New file `CreatorPick.lua` (`FW.Pick`: `Search`, `Open`, `RegisterProvider` for more kinds such as instances). Test: `texlua tests/pick_test.lua`. Unchecked in game.
