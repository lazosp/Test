# FPS-Prototyp (Roblox) – Bewegung & Schießen

Ein Taktik-Shooter-Prototyp in Luau mit realistischer Bewegung, Spraymustern und einer AK-47.
Aktuell ist es ein **Übungsmodus**: Du spawnst mit einer AK in der Arena und kannst auf
Übungspuppen (und andere Spieler) schießen.

![AK-47 Vorschau](docs/ak47-vorschau.png)

## Steuerung

| Taste | Aktion |
|---|---|
| W A S D | Laufen |
| Maus | Umsehen (immer First Person) |
| Linksklick (halten) | Schießen (Dauerfeuer) |
| R | Nachladen |
| Leertaste | Springen |
| Shift (halten) | Langsam gehen (genauer) |
| Strg / C (halten) | Ducken (am genauesten) |

## Was drin ist

**Bewegung**
- Eigene Physik mit Beschleunigung und Reibung statt Robloxs sofortiger Höchstgeschwindigkeit
- **Counter-Strafing**: Wer kurz die Gegenrichtung drückt, steht schneller still und schießt genauer
- In der Luft kaum Lenkung, der Schwung bleibt erhalten
- Gehen (Shift) und Ducken (Strg/C) verlangsamen dich, Ducken senkt die Kamera
- Wer getroffen wird, wird kurz abgebremst ("Tagging")

**Schießen**
- **Bewegungs-Ungenauigkeit**: Im Stehen trifft die AK genau, beim Laufen streuen die Kugeln
  stark, im Sprung noch stärker. Erst unter ca. 34 % des Höchsttempos gilt man als "stehend".
- **Spraymuster**: Bei Dauerfeuer steigen die Kugeln erst nach oben, dann ziehen sie nach links,
  dann nach rechts. Gegensteuern mit der Maus (nach unten ziehen) kann man lernen.
- Die Kamera zeigt nur die Hälfte des Rückstoßes, die Kugeln gehen weiter hoch
- Das **dynamische Fadenkreuz** zeigt die echte aktuelle Streuung
- **Trefferzonen**: Kopf x4 (144 = One-Tap), Bauch x1,25, Brust/Arme x1, Beine x0,75
- Leichter Schadensabfall über die Distanz
- 30 Schuss + 90 Reserve, 600 Schuss/Minute, 2,45 s Nachladen
- Der Server prüft jeden Schuss (Feuerrate, Munition, Ursprung) und berechnet den Schaden selbst

**Optik**
- AK-47 aus Parts: Holzschaft, Stahlgehäuse, gebogenes Magazin, Kimme & Korn, Mündungsbremse
- First-Person-Viewmodel mit Händen: Ziehen, Wackeln beim Laufen, Nachziehen bei Mausbewegung,
  Rückstoß-Ruck, Mündungsfeuer mit Licht, Nachlade-Animation (Magazin raus/rein)
- Leuchtspuren, Einschusslöcher, Funken, Hitmarker, Treffer-Liste ("-144 Kopf")
- Andere Spieler sehen die AK in deiner Hand, deine Leuchtspuren und dein Mündungsfeuer

## Projektstruktur

```
src/
├── shared/                         -> ReplicatedStorage.Shared
│   ├── Config.luau                 ALLE Werte (Tempo, Schaden, Streuung, Spraymuster, Sounds)
│   ├── AK47Model.luau              Baut die AK-47 aus Parts
│   └── Remotes.luau                RemoteEvents
├── server/                         -> ServerScriptService.Server
│   ├── Main.server.luau            Startpunkt, Spawnen, Waffe geben
│   ├── WeaponService.luau          Schüsse prüfen, Trefferzonen, Schaden, Nachladen
│   ├── TrainingDummies.luau        Übungspuppen (3 stehend, 1 laufend)
│   └── ArenaBuilder.luau           Baut Lobby + Arena
├── client/                         -> StarterPlayer.StarterPlayerScripts
│   ├── Main.client.luau            Verbindet alles, läuft jeden Frame
│   ├── CameraController.luau       Eigene First-Person-Kamera
│   ├── MovementController.luau     Bewegungsphysik
│   ├── WeaponController.luau       Feuern, Streuung, Rückstoß, Nachladen
│   ├── Viewmodel.luau              Waffe + Hände vor der Kamera, Animationen
│   ├── Effects.luau                Leuchtspur, Einschusslöcher, Sounds
│   └── HUD.luau                    Fadenkreuz, Munition, Leben, Hitmarker
└── character/                      -> StarterPlayer.StarterCharacterScripts
    └── Health.server.luau          Schaltet Lebensregeneration ab
```

## In Roblox Studio laden

1. Rojo installieren, z. B. über [Rokit](https://github.com/rojo-rbx/rokit): `rokit install`
2. Das **Rojo-Plugin** in Roblox Studio installieren.
3. Im Projektordner `rojo serve` ausführen.
4. In Studio eine neue **Baseplate** öffnen, dann Rojo-Plugin → **Connect**.
5. **Play** drücken. Für zwei Spieler: Reiter **Test** → **Clients and Servers** → 2 Spieler → **Start**.

Ohne Rojo: Jede Datei als Script, LocalScript oder ModuleScript an den oben angegebenen Ort
kopieren. `.server.luau` wird ein Script, `.client.luau` ein LocalScript, alles andere ein
ModuleScript. Der Name ist der Dateiname ohne Endung.

## Realistisches Waffenmodell einbauen

Die mitgelieferte AK ist aus einfachen Parts gebaut (Platzhalter). Für einen realistischen Look
braucht man ein **3D-Mesh mit PBR-Texturen** (Farbe, Normal Map, Rauheit, Metall). Das Spiel
nutzt so ein Modell automatisch, sobald es da ist:

1. Modell besorgen: selbst in **Blender** modellieren oder ein Modell mit passender Lizenz nehmen
   (z. B. CC0/CC-BY auf Sketchfab oder aus dem Roblox Creator Store).
   **Keine Modelle aus anderen Spielen** (z. B. CS:GO) – die gehören den Herstellern und
   Roblox entfernt solche Inhalte.
2. In Studio: **Datei → Importieren → 3D** (`.fbx` / `.obj`). Texturen über eine
   `SurfaceAppearance` an den MeshParts einstellen.
3. Unter `ReplicatedStorage` einen Ordner **`Assets`** anlegen und das Modell als **`AK47`** hineinlegen.
4. Im Modell:
   - **`Handle`**: Part/MeshPart als direktes Kind, sitzt am **Pistolengriff**,
     der Lauf zeigt in Richtung **-Z** (Vorderseite des Handles).
   - **`Muzzle`**: Attachment an der Laufmündung (für Mündungsfeuer & Leuchtspur).
   - **`LeftHand`** (optional): Attachment am Handschutz, dort greift die linke Hand.
   - **`Mag`** (optional): Magazin-Teile so benennen (oder in ein Model `Mag` packen),
     dann verschwindet das Magazin beim Nachladen.
5. Größe: echte AK ≈ 0,9 m ≈ **3,2–4 Studs** lang.

Für den Look außerdem empfohlen: `Lighting.Technology = Future`, `EnvironmentSpecularScale` und
`EnvironmentDiffuseScale` auf 1, sowie realistische Hände/Ärmel als Mesh.

## Sounds hinzufügen

Aus Lizenzgründen sind keine Sounds dabei. Such dir im **Creator Store** (Toolbox → Audio)
passende Sounds und trag die IDs in `Config.luau` unter `Sounds` ein, z. B.
`Fire = "rbxassetid://123456789"`.

## Bekannte Einschränkungen

- Nur Maus & Tastatur (keine Handy- oder Controller-Steuerung)
- Ducken senkt nur die Kamera. Für andere Spieler sieht man es noch nicht, und die Hitbox
  bleibt gleich hoch (dafür braucht es eine Ducken-Animation).
- Das Spraymuster ist ein eigenes Muster, kein 1:1-Nachbau aus einem anderen Spiel.

## Nächste Schritte (Ideen)

- Sounds & Schritte (Laufen laut, Gehen/Ducken leise)
- Ducken-Animation + niedrigere Hitbox
- Weitere Waffen (Pistole, Sniper mit Zielfernrohr)
- 1v1-Match-System wieder einbauen (liegt im Git-Verlauf)
- Einstellungsmenü (Sensitivität, Fadenkreuzfarbe)
