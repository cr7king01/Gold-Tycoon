# Gold-Tycoon (Arbeitstitel)

Incremental-/Tycoon-Spiel für Roblox, solo oder im Koop bis 4 Spieler. Ein Astronaut gewinnt in der Wüste Gold aus Sand und automatisiert die Produktion Schritt für Schritt.

## Stand

Version 1 ist fertig (M0 bis M6), auch mit zwei echten Konten getestet. Bis es eine Lobby gibt, nicht öffentlich freigeben: Fremde würden sonst in deiner Welt landen. Spielbar: Sand sammeln, in die Siebanlage füllen, Gold verkaufen (Taste E), im Menü "Upgrades" vier Upgrades und die Sammelmaschine kaufen. Der Spielstand wird automatisch gespeichert, Maschine und Sieb arbeiten offline bis zu 8 Stunden mit 20 % Leistung weiter.

Version 2 (Lobby) ist in Arbeit: L1 (Logik), L2 (Weltserver) und L3 (Lobby mit Menü und Teleport) sind gebaut. L3 ist erst nutzbar, wenn beide Place-IDs eingetragen sind. Neu im Spiel: Geht der Besitzer, können Gäste noch 3 Minuten weiterspielen, danach endet die Sitzung. Die Rückkehr in die Lobby und der Knopf "Welt offen/geschlossen" wirken erst, wenn die Lobby läuft.

Die IDs der beiden Places stehen in `src/shared/Config/Places.luau`. Solange dort 0 steht, werden Spieler am Sitzungsende wie bisher mit Hinweis getrennt.

## Einrichtung unter Windows

Repository: https://github.com/cr7king01/Gold-Tycoon

### 1. Roblox Studio
1. Auf https://create.roblox.com anmelden, Studio herunterladen, `RobloxStudio.exe` ausführen.
2. Studio starten und anmelden.

### 2. Git und VS Code
1. Git von https://git-scm.com installieren, Vorgaben übernehmen.
2. Optional: VS Code von https://code.visualstudio.com, um Dateien anzusehen.

### 3. Rokit (installiert Rojo und Testwerkzeuge)
1. Startmenü, "PowerShell" eingeben, öffnen (nicht als Administrator).
2. Ausführen:
   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```
3. PowerShell schließen und neu öffnen.

### 4. Projekt holen
1. Projekt herunterladen:
   ```powershell
   git clone https://github.com/cr7king01/Gold-Tycoon.git "$HOME\gold-tycoon"
   ```
2. In den Ordner wechseln:
   ```powershell
   cd "$HOME\gold-tycoon"
   ```
3. Werkzeuge installieren, Rückfragen zum Vertrauen der drei Werkzeuge bestätigen:
   ```powershell
   rokit install
   ```
4. Prüfen, erwartet wird `Rojo 7.8.1`:
   ```powershell
   rojo --version
   ```
5. Studio schließen, dann das Studio-Plugin installieren:
   ```powershell
   rojo plugin install
   ```

### 5. Place anlegen
1. Studio öffnen, neuen Place aus der Vorlage "Baseplate" erstellen.
2. Im Explorer unter `Workspace` die Objekte `Baseplate` und `SpawnLocation` löschen. Ab M2 baut der Code die Karte.
3. File > Publish, Namen eintragen, speichern. Das Spiel danach nicht öffentlich freigeben.
4. Für das Speichern nötig: File > Experience Settings > Security > "Enable Studio Access to API Services" einschalten, Save. Laut Roblox nur für Testversionen, nicht für ein Live-Spiel.
5. Maximale Spielerzahl auf 4 setzen: im Creator Dashboard (https://create.roblox.com/dashboard/creations) in den Einstellungen des Place. Die genaue Menübezeichnung ist nicht verifiziert.

## Start

1. PowerShell im Projektordner:
   ```powershell
   rojo serve
   ```
   Fenster offen lassen.
2. In Studio den Place öffnen, Plugin "Rojo" öffnen, Connect.
3. Im Auswahlmenü neben Play "Test" wählen, Play klicken.

### Zwei Places
Das Spiel besteht aus zwei Places mit eigenem Projekt. Vor dem Verbinden immer den passenden Place öffnen, danach jeweils veröffentlichen.

| Place | Befehl |
|---|---|
| Welt | `rojo serve` |
| Lobby (Start-Place) | `rojo serve lobby.project.json` |

Immer nur einen der beiden Befehle laufen lassen, vorher mit Strg+C beenden. Bis die Place-IDs eingetragen sind, verhindert nichts, dass Code im falschen Place landet.

Code nur in den Dateien ändern, nicht in Studio. Rojo überschreibt Änderungen in Studio.

## Testen

### Zwei Spieler in Studio
1. Im Auswahlmenü neben Play "Server & Clients" wählen, 2 Clients einstellen.
2. Play oder F7. Es öffnen sich ein Serverfenster und zwei Spielerfenster.
3. Beenden mit "End Session".

Die Testspieler sind keine echten Konten (nach Forenberichten negative UserIds). Studio speichert in eigene Datenspeicher mit der Endung `_Studio`, getrennt vom veröffentlichten Spiel. Echtes Speichern und Beitreten muss zusätzlich mit zwei Konten im veröffentlichten, nicht öffentlichen Spiel geprüft werden.

### Zwei echte Konten
Studio-Testspieler ersetzen das nicht. Nötig sind ein zweites Konto (Freund) und ein zweites Gerät.
1. `rojo serve` starten und in Studio verbinden, damit der aktuelle Code im Place ist.
2. File > Publish. Das Spiel nicht öffentlich freigeben. Nach jeder Codeänderung erneut veröffentlichen.
3. File > Invite early testers, Freund auswählen, Invite. Roblox verlangt dafür eventuell eine Altersprüfung.
4. Beide starten das Spiel über Roblox, nicht über Studio. Das veröffentlichte Spiel beginnt mit einem neuen Spielstand, weil Studio getrennt speichert.

### Automatische Tests
Im Projektordner, Studio wird nicht gebraucht:
```powershell
lune run tests/run
```
Server- und Client-Code in einer nachgebauten Roblox-Umgebung:
```powershell
lune run tests/server
```
Speichern, Laden und Sitzungsende:
```powershell
lune run tests/session
```
Weltserver, Schonfrist und Rückkehr in die Lobby:
```powershell
lune run tests/world
```
Lobby, Beitritt und der ganze Weg bis in die Welt und zurück:
```powershell
lune run tests/lobby
```
Zwei Spieler spielen zufällig, eine Buchführung prüft Sand, Gold und Geld:
```powershell
lune run tests/coop
```
Balancing-Simulation für 1 und 4 Spieler:
```powershell
lune run tests/simulate
```
Aussehen, Bedienung und echtes Netzwerk deckt das nicht ab, das muss in Studio getestet werden.

Alle sieben enden mit Fehlercode 1, wenn etwas nicht stimmt.

Typprüfung (einmalig vorher `lune setup` ausführen):
```powershell
luau-lsp analyze --platform=standard --base-luaurc .luaurc src/shared tests
```

## Werkzeuge

| Werkzeug | Version | Zweck |
|---|---|---|
| Rojo | 7.8.1 | Dateien nach Studio synchronisieren |
| Lune | 0.11.2 | Tests und Simulation außerhalb von Studio |
| luau-lsp | 1.71.0 | Prüfung der `--!strict`-Typen |

Weitere Dokumente: `PROJECT_CONTEXT.md` (Architektur), `CLAUDE.md` (Regeln).
