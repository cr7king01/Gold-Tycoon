# Projektkontext

Stand: M1 fertig, wartet auf Freigabe. Vorhanden: `src/shared` (außer Config/World, Remotes, SaveSchema) und `tests`. `src/server` und `src/client` sind leer.

## Geplante Struktur

```
default.project.json   Rojo-Zuordnung Dateien -> Studio
rokit.toml             feste Werkzeugversionen
src/shared             -> ReplicatedStorage.Shared
  Config/Balance       alle Balancing-Werte
  Config/World         Positionen und Maße der Karte
  Types                gemeinsame Typen
  Remotes              Namen der Remotes
  Logic/Resources      zentrales Hinzufügen/Abziehen mit Grenzen
  Logic/Production     ein Tick: Maschine -> Puffer -> Sieb -> Gold, Engpass
  Logic/Upgrades       Kosten, Wirkung und Kauf
  Logic/Actions        Sammeln, Abgeben, Verkaufen, Feld nachwachsen
  Logic/State          Anfangszustand
  Logic/Offline        Offline-Ertrag, max. 8 h
  Logic/SaveSchema     Prüfung, Migrationen (M5)
src/server             -> ServerScriptService.Server
  Main.server          Startreihenfolge, Tick, Sitzungsende
  MapBuilder           baut die Karte aus Parts
  SessionService       Weltbesitzer, Beitritt, Verlassen
  WorldState           einziger Besitzer der gemeinsamen Daten
  PlayerState          einziger Besitzer der persönlichen Daten
  InteractionService   Sammeln, Abgeben, Verkaufen
  PurchaseService      Upgrades und Maschine
  SaveService          DataStore, Sperre, Wiederholung
src/client             -> StarterPlayerScripts.Client
  Main.client, Hud, Shop
tests                  Lune: Unit-Tests und Balancing-Simulation
```

Server-Module werden bei wachsendem Umfang ergänzt; neue Anlagen kommen als weitere Schritte in `Production`.

## Datenfluss

1. Client löst Absicht aus. Server prüft und ändert `WorldState` / `PlayerState` über `Logic/Resources`.
2. Servertick 1x/s rechnet `Production.step` auf den Weltdaten.
3. Server schickt den Zustand an die Clients. Diese zeigen ihn nur an.

## Eingaben und Remotes

| Name | Richtung | Inhalt | Serverprüfung |
|---|---|---|---|
| ProximityPrompt Sandfeld | Spieler -> Server | keiner | Distanz, Abklingzeit, Feld nicht leer, Platz im Inventar |
| ProximityPrompt Sieb | Spieler -> Server | keiner | Distanz, Abklingzeit, Sand vorhanden, Platz im Puffer |
| ProximityPrompt Verkauf | Spieler -> Server | keiner | Distanz, Abklingzeit, Gold vorhanden |
| RequestPurchase | Client -> Server | itemId | Typ, bekannte ID, Abklingzeit, Maximalstufe, Kosten |
| StateSync | Server -> Client | Welt + eigene Daten | - |
| Notify | Server -> Client | Hinweistext-ID | - |

## Formeln

- Kosten = aufrunden(Basiskosten * Faktor ^ Stufe)
- Alle Mengen sind ganze Zahlen. Ausbeute und Goldrest zählen in Zehntausendstel (500 = 5 %).
- Goldertrag: Rest += gesiebter Sand * Ausbeute; ganze Einheiten gehen in Gold, der Bruchteil bleibt im Rest
- Offline-Schritte = abrunden(begrenzt(jetzt - savedAt, 0, 8 h) * 20 %); nur Maschine und Sieb laufen, verkauft wird nichts
- Engpass: Sandzufuhr (Mittel über 30 s) >= 90 % des Siebtempos -> Sieb, sonst Sand

## Speicherschema v1

Zwei DataStores, eigene Namen für Studio-Tests. Schlüssel ist jeweils die UserId.

```
Welt:    { schemaVersion, savedAt, lock = { sessionId, expiresAt }?,
           data = { money, gold, goldRemainder, sieveBuffer,
                    upgrades = { sieveSpeed, goldYield }, machines = { collector } } }
Spieler: { schemaVersion, savedAt, lock = { sessionId, expiresAt }?,
           data = { sand, upgrades = { collectAmount, inventory } } }
```

- Laden und Sperre setzen in einem `UpdateAsync`. Fremde, nicht abgelaufene Sperre: nicht laden.
- Jedes Speichern prüft die eigene Sperre und verlängert sie. Beim Verlassen wird sie gelöst.
- Neuere Schema-Version als der Server kennt: nicht laden, nicht speichern.

## Balancing (Stand M1)

Gegenüber den Startwerten geändert: Sieb 2 statt 1 Sand/s, Sammelmaschine 360 statt 250 Geld. Alle Werte: `Config/Balance`.

Simulation solo (perfekter Spieler / 1,5-fache Zeiten), Spielweise "Mischung": erstes Upgrade 0:47 / 1:13, Maschine 6:04 / 7:57.
Laufwege sind angenommen (48/32/48 Studs) und müssen in M2 mit der echten Karte abgeglichen werden.

## Annahmen

- Sammelmaschine ist in V1 ein Einmalkauf, genau ein Stück.
- Verkaufen verkauft das gesamte gemeinsame Gold.
- Die Karte wird per Code erzeugt, nicht von Hand in Studio gebaut.
- Sandfelder werden nicht gespeichert.

## Bekannte Probleme

- Welt und Spieler liegen in zwei Schlüsseln und sind nicht gemeinsam atomar speicherbar. Nach einem Serverabsturz kann ein persönliches Upgrade ohne Abbuchung (oder umgekehrt) übrig bleiben. Gegenmaßnahme: nach persönlichem Kauf beide zeitnah speichern.
- Wer solo immer nur das Günstigste kauft, bekommt die Maschine erst nach 17 bis 23 Minuten. Mit Kostenfaktoren bis 1,35 wurde keine Lösung gefunden.
- Kaufen 4 Spieler ohne Blick auf den Engpass, verdienen sie in 30 Minuten weniger als einer allein: Persönliche Upgrades werden viermal aus der gemeinsamen Kasse bezahlt.
- 8 h offline mit einer Maschine bringen trotz Drosselung 288 Gold = 5760 Geld, also 16 Maschinenpreise.

## Entscheidungen

- Offline-Leistung 20 %.
- Persönliche Upgrades sind in andere Welten mitnehmbar, auch wenn der Besitzer sie bezahlt hat.
- Das Spiel bleibt bis zur Lobby nicht öffentlich.
- Werkzeuge: Rojo, Lune, luau-lsp. Öffentliches GitHub-Repository cr7king01/Gold-Tycoon, keine Geheimnisse einchecken.

## Nächster Schritt

Freigabe M1, danach M2: Karte, Sammeln, Inventar.
