"""
Baut eine fertige Roblox-Place-Datei (place/1v1-Shooter.rbxlx) mit allen Skripten aus src/.
Die Datei kann direkt in Roblox Studio geöffnet werden (Doppelklick) – ganz ohne Rojo.

Aufbau wie in default.project.json:
  src/shared    -> ReplicatedStorage.Shared          (ModuleScripts)
  src/server    -> ServerScriptService.Server        (Script + ModuleScripts)
  src/client    -> StarterPlayer.StarterPlayerScripts
  src/character -> StarterPlayer.StarterCharacterScripts

Ausführen:  python tools/build_place.py
"""

import os
import sys
from xml.sax.saxutils import escape

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
OUT = os.path.join(ROOT, "place", "1v1-Shooter.rbxlx")

_ref = 0


def ref():
    global _ref
    _ref += 1
    return f"RBX{_ref:08X}"


def cdata(text):
    # "]]>" darf in CDATA nicht vorkommen -> aufteilen
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"


def script_item(path, indent):
    name = os.path.basename(path)
    if name.endswith(".server.luau"):
        cls, name = "Script", name[: -len(".server.luau")]
    elif name.endswith(".client.luau"):
        cls, name = "LocalScript", name[: -len(".client.luau")]
    else:
        cls, name = "ModuleScript", name[: -len(".luau")]
    source = open(path, encoding="utf-8").read()
    pad = "  " * indent
    return (
        f'{pad}<Item class="{cls}" referent="{ref()}">\n'
        f"{pad}  <Properties>\n"
        f'{pad}    <string name="Name">{escape(name)}</string>\n'
        f'{pad}    <ProtectedString name="Source">{cdata(source)}</ProtectedString>\n'
        f"{pad}  </Properties>\n"
        f"{pad}</Item>\n"
    )


def scripts_in(folder, indent):
    files = sorted(f for f in os.listdir(folder) if f.endswith(".luau"))
    return "".join(script_item(os.path.join(folder, f), indent) for f in files)


def container(cls, name, children, indent):
    pad = "  " * indent
    return (
        f'{pad}<Item class="{cls}" referent="{ref()}">\n'
        f'{pad}  <Properties>\n{pad}    <string name="Name">{escape(name)}</string>\n{pad}  </Properties>\n'
        f"{children}"
        f"{pad}</Item>\n"
    )


src = os.path.join(ROOT, "src")
body = ""
body += container("ReplicatedStorage", "ReplicatedStorage",
                  container("Folder", "Shared", scripts_in(os.path.join(src, "shared"), 2), 1), 0)
body += container("ServerScriptService", "ServerScriptService",
                  container("Folder", "Server", scripts_in(os.path.join(src, "server"), 2), 1), 0)
body += container("StarterPlayer", "StarterPlayer",
                  container("StarterPlayerScripts", "StarterPlayerScripts", scripts_in(os.path.join(src, "client"), 2), 1)
                  + container("StarterCharacterScripts", "StarterCharacterScripts",
                              scripts_in(os.path.join(src, "character"), 2), 1), 0)

xml = (
    '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
    'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
    'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
    + body
    + "</roblox>\n"
)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w", encoding="utf-8") as f:
    f.write(xml)
print("Gespeichert:", OUT, f"({len(xml) // 1024} KB, {_ref} Objekte)")
