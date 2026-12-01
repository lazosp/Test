# FPS-Prototyp (Roblox) – Bewegung & Schießen

Ein Taktik-Shooter-Prototyp in Luau mit realistischer Bewegung, Spraymustern und einer AK-47.
Aktuell ist es ein **Übungsmodus**: Du spawnst mit einer AK in der Arena und kannst auf
Block-Avatar-Gegner (und andere Spieler) schießen.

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
- **Trefferzonen**: **Kopftreffer = sofort tot**, Bauch x1,25, Brust/Arme x1, Beine x0,75
- **Blut** bei jedem Körpertreffer: Sprühnebel, Tropfen und Flecken an Wand & Boden (abschaltbar in `Config.Blood`)
- Leichter Schadensabfall über die Distanz
- 30 Schuss + 90 Reserve, 600 Schuss/Minute, 2,45 s Nachladen
- Der Server prüft jeden Schuss (Feuerrate, Munition, Ursprung) und berechnet den Schaden selbst

**Optik**
- AK-47 aus Parts: Holzschaft, Stahlgehäuse, gebogenes Magazin, Kimme & Korn, Mündungsbremse
- First-Person-Viewmodel mit Händen: Ziehen, Wackeln beim Laufen, Nachziehen bei Mausbewegung,
  federnder Rückstoß, Verschluss fährt bei jedem Schuss zurück, Hülsenauswurf, Mündungsfeuer mit
  Licht & Rauch, Nachlade-Animation wie bei der echten AK (Magazin rauskippen & fallen lassen,
  linke Hand holt ein neues, einrasten, bei leerem Magazin Spannhebel ziehen)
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
│   ├── TrainingDummies.luau        Block-Avatar-Gegner mit AK (3 stehend, 1 läuft hin & her)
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

### Am einfachsten: fertige Place-Datei

`place/1v1-Shooter.rbxlx` enthält alle Skripte an der richtigen Stelle. Datei herunterladen,
in Roblox Studio öffnen (**Datei → Öffnen** oder Doppelklick), **Play** drücken – fertig.
Danach nur noch die 3D-Modelle importieren (Abschnitt „Realistische AK-47 & Hände“).
Nach Code-Änderungen neu bauen mit `python tools/build_place.py`.

### Mit Rojo (für Entwickler)

1. Rojo installieren, z. B. über [Rokit](https://github.com/rojo-rbx/rokit): `rokit install`
2. Das **Rojo-Plugin** in Roblox Studio installieren.
3. Im Projektordner `rojo serve` ausführen.
4. In Studio eine neue **Baseplate** öffnen, dann Rojo-Plugin → **Connect**.
5. **Play** drücken. Für zwei Spieler: Reiter **Test** → **Clients and Servers** → 2 Spieler → **Start**.

Ohne Rojo: Jede Datei als Script, LocalScript oder ModuleScript an den oben angegebenen Ort
kopieren. `.server.luau` wird ein Script, `.client.luau` ein LocalScript, alles andere ein
ModuleScript. Der Name ist der Dateiname ohne Endung.

## Realistische AK-47 & Hände (Blender)

`tools/blender/build_ak47.py` erzeugt die AK-47 und die First-Person-Hände komplett per Skript
in Blender: Modellierung, gebackene PBR-Texturen (Farbe, Normal, Rauheit, Metall) und FBX-Export.

| Datei | Inhalt |
|---|---|
| `assets/ak47/AK47.fbx` | Waffe: MeshParts `Receiver`, `Barrel`, `Wood`, `Mag` |
| `assets/ak47/textures/` | Texturen pro MeshPart (`_Color`, `_Normal`, `_Roughness`, `_Metalness`) |
| `assets/arms/Arms.fbx` | Hände: MeshParts `GloveL`, `GloveR`, `SleeveL`, `SleeveR`, `ArmsRef` (unsichtbarer Ausrichtungspunkt) |
| `assets/arms/textures/` | Texturen der Hände |
| `src/shared/AK47MeshData.luau` | Maße & Viewmodel-Position (automatisch erzeugt) |
| `docs/ak47-render-*.png` | Vorschaubilder |

![Vorschau First Person](docs/ak47-render-firstperson.png)

### In Roblox Studio einbauen

1. **Datei → Importieren → 3D** und `assets/ak47/AK47.fbx` wählen.
   Im Import-Fenster: *Scale Unit* = **Stud** (falls die Größe nicht stimmt, rechnet das Spiel
   automatisch nach). Mehrere Meshes **nicht** zusammenführen.
2. Das importierte Model in **`AK47`** umbenennen und in einen Ordner **`ReplicatedStorage/Assets`** legen.
3. Dasselbe mit `assets/arms/Arms.fbx` → Model **`Arms`** in `ReplicatedStorage/Assets`.
4. **Texturen prüfen:** Jedes MeshPart braucht eine `SurfaceAppearance` mit den vier Bildern aus
   dem `textures`-Ordner (ColorMap, NormalMap, RoughnessMap, MetalnessMap). Wenn der Importer sie
   nicht automatisch angelegt hat: Bilder über den **Asset Manager** hochladen und die IDs eintragen.
5. **Beleuchtung:** `Lighting.Technology = Future` für realistische Reflexionen.
6. Spielen – das Spiel findet die Modelle automatisch. Ohne sie wird die Part-AK benutzt.

### Modell neu erzeugen / ändern

```
pip install bpy                                    # Blender als Python-Modul (Python 3.13)
python tools/blender/build_ak47.py .               # volle Qualität (~10 min)
python tools/blender/build_ak47.py . --quick       # schnelle Vorschau
VM="0.42,-0.46,-0.55,4,-3" python tools/blender/build_ak47.py .   # Waffenposition (x,y,z,Gieren,Rollen)
```

Oder in Blender: `blender -b -P tools/blender/build_ak47.py -- .`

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
