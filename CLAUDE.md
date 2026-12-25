# Regeln

## Arbeit
- Deutsch, kurz, ungeschönt, keine Emojis. Bei schlechten Ideen widersprechen.
- Nichts erfinden: Versionen und APIs in der offiziellen Doku prüfen. Fehlende, ergebnisrelevante Entscheidungen erfragen.
- Nur Angefordertes bauen, Mechaniken nicht ohne Zustimmung ändern.
- Vollständiger Code, keine Platzhalter-Funktionen. Einfachste robuste Lösung zuerst.
- Nie Tests behaupten, die nicht liefen. Trennen: automatisch getestet / vom Nutzer in Studio zu testen.
- Nach jedem Meilenstein (M0-M6) anhalten, berichten, Studio-Testliste geben, auf Freigabe warten.
- Studio-Schritte einzeln erklären, der Nutzer ist Anfänger.
- README.md, PROJECT_CONTEXT.md und CLAUDE.md selbstständig aktuell halten.
- Nur Assets mit geklärten Rechten, keine ungeprüften Toolbox-Modelle mit Skripten.

## Technik
- Luau `--!strict`, Rojo. Welt: `src/server`, `src/client`. Lobby: `src/lobby`. Gemeinsam: `src/shared`, `src/common` (nur Server). Dazu `tests`.
- Spiellogik als reine Module in `src/shared`, ohne Roblox-Dienste.
- Balancing-Werte nur in Config-Modulen.
- Produktion: Servertick 1x/s mit aggregierten Werten, unabhängig von der Darstellung.
- Keine weiteren Frameworks, Pakete oder Werkzeuge ohne Zustimmung.
- Der Server entscheidet alles. Clients senden nur Absichten. Immer prüfen: Typ, Distanz, Abklingzeit, Besitz, Kosten.
- Ressourcen nur über zentrale Methoden: nie negativ, nie über Kapazität, kein Yield zwischen Abbuchen und Gutschreiben.
- DataStore: `UpdateAsync`, Schema-Version, Migrationen, Sitzungssperre, Wiederholung mit Wartezeit.
- Laden fehlgeschlagen: Spieler informieren, Speichern sperren, niemals mit Leerdaten überschreiben.

## Koop
- Gemeinsam: Geld, Gold, Anlagen, Maschinen, Anlagen-Upgrades, Weltfortschritt.
- Persönlich: Inventar, Werkzeug-Upgrades, später Skillpunkte.
- Maschinenleistung unabhängig von der Spielerzahl. Alles solo erreichbar.
- V1: max. 4 Spieler. Auf reservierten Servern gehört die Welt dem im Verzeichnis eingetragenen Besitzer, sonst dem ersten Spieler. Fehlt er, läuft sie mit Gästen 3 Minuten weiter, dann speichern und Sitzung für alle mit Hinweis beenden.

## Nicht in V1 (aber nicht verbauen)
Förderbänder, Strom, Hochofen, Sektoren, dynamischer Markt, Skilltree, Wetter, Sammlerstücke, Mitarbeiter, Drohnen, Banane, Monetarisierung, Lobby.
