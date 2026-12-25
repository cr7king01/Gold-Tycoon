# Projektkontext

Stand: Version 1 fertig (M0 bis M6), vom Nutzer in Studio und mit zwei echten Konten bestätigt. Version 2 (Lobby): L1 bis L3 gebaut und automatisch getestet. Schonfrist (L2) vom Nutzer in Studio bestätigt, L3 noch nicht. Place-IDs fehlen.

## Geplante Struktur

```
default.project.json   Rojo-Zuordnung für den Place "Welt"
lobby.project.json     Rojo-Zuordnung für den Place "Lobby"
rokit.toml             feste Werkzeugversionen
src/shared             -> ReplicatedStorage.Shared
  Config/Balance       alle Balancing-Werte
  Config/Save          Zeiten und Namen fürs Speichern
  Config/World         Positionen und Maße der Karte
  Types                gemeinsame Typen
  Logic/Resources      zentrales Hinzufügen/Abziehen mit Grenzen
  Logic/Guards         Reichweite und Abklingzeit prüfen
  Logic/Production     ein Tick: Maschine -> Puffer -> Sieb -> Gold, Engpass
  Logic/Upgrades       Kosten, Wirkung und Kauf
  Logic/Actions        Sammeln, Abgeben, Verkaufen, Feld nachwachsen
  Logic/RollingAverage Mittelwert für Rate und Engpass
  Logic/Format         Zahlen für die Anzeige
  Logic/State          Anfangszustand
  Logic/Offline        Offline-Ertrag, max. 8 h
  Config/Lobby         Regeln für Lobby und Weltserver (V2)
  Config/Places        IDs der Places, 0 = noch nicht angelegt
  Logic/Directory      Verzeichnis der Welten, Beitrittsregeln (V2)
  Logic/OwnerGrace     Schonfrist ohne Besitzer (V2)
  Logic/SaveSchema     Prüfung, Migrationen, Sperre (reine Funktionen für UpdateAsync)
src/server             -> ServerScriptService.Server
  Main.server          Startreihenfolge und Tick
  MapBuilder           baut die Karte aus Parts
  SessionService       Weltbesitzer, Laden, automatisches Speichern, Sitzungsende
  DirectoryService     Eintrag dieses Servers im Verzeichnis, nur auf reservierten Servern aktiv
  ExitService          Rückkehr in die Lobby, sonst Trennung mit Hinweis
  WorldState           einziger Besitzer der gemeinsamen Daten
  StateSync            schickt den Anzeige-Zustand an die Clients
  Interaction          prüft jede Taste: Figur, Reichweite, Abklingzeit
  PlayerState          einziger Besitzer der persönlichen Daten
  FieldService         Sandfelder und Sammeln
  StationService       Siebanlage und Verkaufsstelle
  PurchaseService      Käufe von Upgrades und Maschine
  SaveService          DataStore, Sperre, Wiederholung
src/common             -> ServerScriptService.Common, in beiden Places
  DirectoryStore       alle Zugriffe auf den MemoryStore
  Teleporter           Teleport mit Wiederholung und Zeitlimit
src/lobby/server       -> ServerScriptService.Server im Place "Lobby": Main, LobbyMap, TravelService
src/lobby/client       -> StarterPlayerScripts.Client im Place "Lobby": Main, Menu
src/client             -> StarterPlayerScripts.Client
  Main.client, Hud, Shop
tests                  Lune: run (Logik), server (Server und Client mit Attrappe aus mock), session (Speichern), world (Weltserver und Schonfrist), lobby (Lobby und Weg in die Welt), coop (Zufallstest mit Buchführung), simulate (Balancing)
```

Server-Module werden bei wachsendem Umfang ergänzt; neue Anlagen kommen als weitere Schritte in `Production`.

## Datenfluss

1. Client löst Absicht aus. Server prüft und ändert `WorldState` / `PlayerState` über `Logic/Resources`.
2. Servertick 1x/s rechnet `Production.step` auf den Weltdaten.
3. Server schickt den Zustand 1x/s und nach jeder Änderung an die Clients. Diese zeigen ihn nur an.

## Eingaben und Remotes

Remotes sind in `default.project.json` angelegt. Gekauft werden kann von überall auf der Karte, daher keine Distanzprüfung bei `RequestPurchase`.

| Name | Richtung | Inhalt | Serverprüfung |
|---|---|---|---|
| ProximityPrompt Sandfeld | Spieler -> Server | keiner | Distanz, Abklingzeit, Feld nicht leer, Platz im Inventar |
| ProximityPrompt Sieb | Spieler -> Server | keiner | Distanz, Abklingzeit, Sand vorhanden, Platz im Puffer |
| ProximityPrompt Verkauf | Spieler -> Server | keiner | Distanz, Abklingzeit, Gold vorhanden |
| RequestPurchase | Client -> Server | itemId | Typ, bekannte ID, Abklingzeit, Maximalstufe, Kosten |
| RequestSetClosed | Client -> Server | true/false | Typ, nur Besitzer, reservierter Server, Abklingzeit |
| RequestOwnWorld (Lobby) | Client -> Server | keiner | Abklingzeit, keine laufende Reise |
| RequestJoin (Lobby) | Client -> Server | UserId des Besitzers | Typ, Abklingzeit, Freundschaft, offen, Platz frei |
| RequestFriendWorlds (Lobby) | Client -> Server | UserIds von Freunden, max. 20 | Typ, Abklingzeit, Freundschaft je ID |
| TravelStatus, FriendWorlds (Lobby) | Server -> Client | Stand der Reise, laufende Welten ohne Server-ID | - |
| StateSync | Server -> Client | Welt, eigene Daten, Angebote mit Preisen | - |
| Notify | Server -> Client | Hinweis-ID, optional Betrag | - |

## Formeln

- Kosten = aufrunden(Basiskosten * Faktor ^ Stufe)
- Alle Mengen sind ganze Zahlen. Ausbeute und Goldrest zählen in Zehntausendstel (500 = 5 %).
- Goldertrag: Rest += gesiebter Sand * Ausbeute; ganze Einheiten gehen in Gold, der Bruchteil bleibt im Rest
- Offline-Schritte = abrunden(begrenzt(jetzt - savedAt, 0, 8 h) * 20 %); nur Maschine und Sieb laufen, verkauft wird nichts
- Gold pro Minute = gesiebter Sand/s (Mittel über 30 s) * 60 * Ausbeute
- Engpass: Sandzufuhr (Mittel über 30 s) >= 90 % des Siebtempos -> Sieb, sonst Sand

## Speicherschema v1

DataStores `World` und `Player`, in Studio `World_Studio` und `Player_Studio`. Schlüssel ist jeweils die UserId.

```
Welt:    { schemaVersion, savedAt, lock = { sessionId, expiresAt }?,
           data = { money, gold, goldRemainder, sieveBuffer,
                    upgrades = { sieveSpeed, goldYield }, machines = { collector } } }
Spieler: { schemaVersion, savedAt, lock = { sessionId, expiresAt }?,
           data = { sand, upgrades = { collectAmount, inventory } } }
```

- Laden und Sperre setzen in einem `UpdateAsync`. Fremde, nicht abgelaufene Sperre: nicht laden.
- Jedes Speichern prüft die eigene Sperre und verlängert sie. Beim Verlassen wird sie gelöst.
- Beschädigt oder neuere Schema-Version: nicht laden, nicht speichern.
- Lässt sich die Welt nicht laden, wird in der Sitzung gar nichts geladen oder gespeichert. Das HUD zeigt eine Warnung.
- Gespeichert wird alle 60 s, nach Käufen frühestens nach 10 s, beim Verlassen und in `BindToClose`. Die Sperre gilt 300 s ab dem letzten Speichern.
- Letztes Speichern mit 4 Wiederholungen (15 s). Automatisches Speichern versucht es einmal pro Durchlauf.
- Je Spielstand läuft auf einem Server nur eine Nutzung gleichzeitig (`inUse` in SaveService). Schneller Wiederbeitritt wartet auf das alte Speichern.
- Verlorene Sperre: Der Server schreibt nicht mehr und schickt die Betroffenen weg.
- Schemaänderung: `SaveSchema.VERSION` erhöhen und Migration eintragen.

## Balancing (Stand M1)

Gegenüber den Startwerten geändert: Sieb 2 statt 1 Sand/s, Sammelmaschine 380 statt 250 Geld. Alle Werte: `Config/Balance`.

Simulation solo (perfekter Spieler / 1,5-fache Zeiten), Spielweise "Mischung": erstes Upgrade 0:45 / 1:11, Maschine 6:15 / 8:31.
Laufwege stammen aus `Config/World`. Wer Positionen ändert, muss die Simulation neu laufen lassen.

## Annahmen

- Jeder Spieler darf aus der gemeinsamen Kasse kaufen, auch Gäste.
- Sammelmaschine ist in V1 ein Einmalkauf, genau ein Stück.
- Verkaufen verkauft das gesamte gemeinsame Gold.
- Die Karte wird per Code erzeugt, nicht von Hand in Studio gebaut.
- Sandfelder werden nicht gespeichert.

## Bekannte Probleme

- Welt und Spieler liegen in zwei Schlüsseln und sind nicht gemeinsam atomar speicherbar. Nach einem Serverabsturz kann ein persönliches Upgrade ohne Abbuchung (oder umgekehrt) übrig bleiben. Gegenmaßnahme: nach Käufen beide zeitnah speichern.
- Nach einem Serverabsturz ist der Spielstand bis zu 5 Minuten gesperrt und höchstens der Fortschritt seit dem letzten Speichern verloren.
- Wer solo immer nur das Günstigste kauft, bekommt die Maschine erst nach 18 bis 24 Minuten. Mit Kostenfaktoren bis 1,35 wurde keine Lösung gefunden.
- Kaufen 4 Spieler ohne Blick auf den Engpass, verdienen sie in 30 Minuten weniger als einer allein: Persönliche Upgrades werden viermal aus der gemeinsamen Kasse bezahlt.
- 8 h offline mit einer Maschine bringen trotz Drosselung 288 Gold = 5760 Geld, also 15 Maschinenpreise.

## Entscheidungen

- Offline-Leistung 20 %.
- Persönliche Upgrades sind in andere Welten mitnehmbar, auch wenn der Besitzer sie bezahlt hat.
- Das Spiel bleibt bis zur Lobby nicht öffentlich.
- Werkzeuge: Rojo, Lune, luau-lsp. Öffentliches GitHub-Repository cr7king01/Gold-Tycoon, keine Geheimnisse einchecken.

## Plan Lobby (Version 2, freigegeben)

- Zwei Places in einem Spiel: Start-Place wird Lobby, neuer Place "Welt" (max. 4 Spieler) bekommt den heutigen Code. DataStores gelten je Spiel, Spielstände bleiben erhalten.
- Je Sitzung ein reservierter Server: GUID in `TeleportOptions.ReservedServerId`, dann `TeleportAsync`. `ReserveServerAsync` ist laut Doku veraltet.
- Verzeichnis im MemoryStore (Hash Map, kurze Ablaufzeit): Besitzer -> Server-ID, Spielerzahl, offen/geschlossen; Server-ID -> Besitzer. Der Weltserver meldet sich regelmäßig.
- Der Weltserver liest den Besitzer aus dem Verzeichnis über `game.PrivateServerId`, nicht aus Teleportdaten, weil diese über den Client laufen.
- Die Weltsperre im DataStore bleibt die letzte Absicherung.
- Sitzungsende: zurück in die Lobby teleportieren statt `Kick`. `Kick` bleibt als Ausweg, wenn der Teleport scheitert.
- Einladung: `PromptGameInvite` mit Besitzer-ID als LaunchData; Eingeladene landen in der Lobby und werden von dort weitergeleitet.
- Zugriff im Creator Dashboard: "Secure within universe only", damit niemand die Lobby umgeht.
- Studio: `TeleportAsync` ist im Modus Test prüfbar, `PrivateServerId` ist dort aber immer leer. Nur in Studio schickt die Lobby deshalb die Server-ID als Teleportdaten mit. Der Besitzer kommt auch dort aus dem Verzeichnis.
- Etappen: L1 Logik und Tests, L2 Weltserver, L3 Lobby, L4 Einladungen und Test mit zwei Konten.
- Entschieden: 3 Minuten Schonfrist, wenn der Besitzer fehlt und noch Gäste da sind. Beitreten dürfen nur Roblox-Freunde des Besitzers, dazu ein Schalter "Welt geschlossen". Lobby ist eine kleine Plattform mit Menü.
- Eintrag je Besitzer: `{ serverId, phase, playerCount, isClosed, updatedAt }`. Phasen: starting, running, ending. Nur running nimmt Gäste an.
- Beim `claim` muss die Zuordnung Server -> Besitzer mit erneuert werden, sonst findet ein neu gestarteter Server mit gleicher ID seinen Besitzer nicht.
- MemoryStore: Hash Map `Worlds` (Schlüssel UserId des Besitzers -> Eintrag) und `Servers` (Server-ID -> UserId). Beide schreibt beim `claim` die Lobby, der Weltserver aktualisiert nur `Worlds`.
- Der Platz des Besitzers zählt immer als belegt. Meldung alle 20 s und bei Änderungen, höchstens 1x/s.
- Fällt das Verzeichnis aus, läuft die Sitzung weiter, nur Beitritte gehen nicht. Ist der Besitzer beim Start nicht zu finden, wird nichts geladen und alle gehen zurück.

- Die Freundesliste (`GetFriendsOnlineAsync`) gibt es nur im Client. Er schlägt UserIds vor, der Server prüft jede. Ob `PlaceId` dort bei reservierten Servern den Welt-Place meldet, ist ungeprüft (Test in L4).
- Ist eine Lobby eingetragen, nimmt ein Weltserver ohne Reservierung niemanden an und schickt alle in die Lobby.
- `$ignoreUnknownInstances: false` bei Remotes entfernt Reste, wenn der alte Start-Place zur Lobby wird.

## Nächster Schritt

Der Nutzer sieht sich das Menü in Studio an, legt den Place "Welt" an und nennt beide Place-IDs. Dann IDs in `Config/Places` eintragen, `servePlaceIds` in beiden Projektdateien setzen und L3 in Studio testen. Danach L4: Einladungen.
