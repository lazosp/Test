# 1v1 Shooter (Roblox)

Ein kompaktes 1v1-Arena-Shooter-Grundgerüst für Roblox, geschrieben in Luau.

## Features

- **Warteschlange**: Die ersten zwei Spieler kämpfen, alle anderen schauen aus der Lobby zu.
  Der Gewinner bleibt drin, der Verlierer stellt sich hinten an (`WinnerStays`).
- **Runden-System**: Intro → Countdown (eingefroren) → Kampf → Rundenende.
  Wer zuerst 5 Runden gewinnt, gewinnt das Match. Läuft die Zeit ab, gewinnt, wer mehr Leben hat.
- **Hitscan-Waffe** mit Dauerfeuer, Magazin, Nachladen (Taste **R**), Streuung, Rückstoß und
  doppeltem Schaden bei Kopftreffern.
- **Server-autoritativ**: Der Server prüft Feuerrate, Munition und Schussursprung und berechnet
  Treffer selbst – der Client kann sich keinen Schaden "ausdenken".
- **HUD**: Namen, Punktestand, Runde, Timer, Ansagen, Fadenkreuz, Hitmarker, Munitionsanzeige.
- **Ego-Perspektive** für die Kämpfer, Zuschauer bleiben in der dritten Person.
- **Leaderboard** mit `Siege` und `Kills`.
- **Automatisch generierte Map**: Lobby + symmetrische Arena mit Deckung.
- Keine Lebensregeneration (für faire Duelle).

## Projektstruktur

```
src/
├── shared/                    -> ReplicatedStorage.Shared
│   ├── Config.luau            Alle Einstellungen (Schaden, Runden, Zeiten, ...)
│   └── Remotes.luau           RemoteEvents
├── server/                    -> ServerScriptService.Server
│   ├── Main.server.luau       Startpunkt
│   ├── ArenaBuilder.luau      Baut Lobby + Arena
│   ├── MatchService.luau      Warteschlange, Runden, Punkte
│   └── WeaponService.luau     Schüsse prüfen, Schaden, Nachladen
├── client/                    -> StarterPlayer.StarterPlayerScripts
│   ├── WeaponClient.client.luau  Eingabe, Fadenkreuz, Tracer, Munition
│   └── HUD.client.luau           Punktestand, Timer, Kamera
└── character/                 -> StarterPlayer.StarterCharacterScripts
    └── Health.server.luau     Deaktiviert Lebensregeneration
```

## In Roblox Studio laden

### Variante A: Mit Rojo (empfohlen)

1. Rojo installieren, z. B. über [Rokit](https://github.com/rojo-rbx/rokit): `rokit install`
2. Das **Rojo-Plugin** in Roblox Studio installieren (Plugin-Marktplatz → "Rojo").
3. Im Projektordner ausführen: `rojo serve`
4. In Studio eine neue **Baseplate** öffnen → Rojo-Plugin → **Connect**.
5. Auf **Play** drücken. Zum Testen mit 2 Spielern: Reiter **Test** → **Clients and Servers**
   → 2 Spieler → **Start**.

Alternativ als Datei bauen: `rojo build -o 1v1-Shooter.rbxlx` und die Datei in Studio öffnen.

### Variante B: Von Hand kopieren

Lege in Studio folgende Objekte an und kopiere jeweils den Inhalt der Datei hinein:

| Datei | Objekt-Typ | Ort in Studio |
|---|---|---|
| `shared/Config.luau` | ModuleScript `Config` | ReplicatedStorage → Ordner `Shared` |
| `shared/Remotes.luau` | ModuleScript `Remotes` | ReplicatedStorage → Ordner `Shared` |
| `server/Main.server.luau` | Script `Main` | ServerScriptService → Ordner `Server` |
| `server/ArenaBuilder.luau` | ModuleScript `ArenaBuilder` | ServerScriptService → Ordner `Server` |
| `server/MatchService.luau` | ModuleScript `MatchService` | ServerScriptService → Ordner `Server` |
| `server/WeaponService.luau` | ModuleScript `WeaponService` | ServerScriptService → Ordner `Server` |
| `client/WeaponClient.client.luau` | LocalScript `WeaponClient` | StarterPlayer → StarterPlayerScripts |
| `client/HUD.client.luau` | LocalScript `HUD` | StarterPlayer → StarterPlayerScripts |
| `character/Health.server.luau` | Script `Health` | StarterPlayer → StarterCharacterScripts |

## Eigene Map bauen

Die Arena wird nur generiert, wenn es keine gibt. Für eine eigene Map:

1. In `Workspace` ein Model namens **`Arena`** anlegen.
2. Darin zwei Parts **`SpawnA`** und **`SpawnB`** platzieren (Vorderseite = Blickrichtung beim Spawn).
   Am besten `Transparency = 1`, `CanCollide = false`.
3. Für die Lobby irgendwo eine `SpawnLocation` hinsetzen (am besten mit `Duration = 0`).

## Anpassen

Fast alles steht in `src/shared/Config.luau`, z. B.:

- `RoundsToWin`, `RoundTime` – Match-Länge
- `Weapon.Damage`, `Weapon.FireInterval`, `Weapon.MagazineSize`, `Weapon.Spread` – Waffen-Balancing
- `Weapon.Automatic = false` – macht aus dem Blaster eine Pistole (ein Schuss pro Klick)
- `FirstPerson = false` – Kampf in der dritten Person

## Ideen für die nächsten Schritte

- Sounds (Schuss, Treffer, Nachladen) und ein Mündungsfeuer
- Ein Viewmodel (sichtbare Waffe in der Ego-Perspektive)
- Mehrere Waffen / Waffenauswahl vor der Runde
- Zielen über Kimme (rechte Maustaste, FOV-Zoom)
- Mehrere Arenen, die zufällig gewählt werden
- Gespeicherte Statistiken mit `DataStoreService` und ein Ranglisten-/ELO-System
- Mobile-Steuerung (Feuer-Button)
