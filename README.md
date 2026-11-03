# Freewood-Forever-Creator

**Deutsch & English · German & English.** Autor · Author: Lacustat. Version 0.11.4 · Interface 16001 (World of Warcraft: Forever).

## Inhalt · Contents
- [Deutsch](#deutsch)
- [English](#english)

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
