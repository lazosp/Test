-- Einstiegspunkt des Servers: Arena bauen, Waffen und Match-System starten.

local ArenaBuilder = require(script.Parent:WaitForChild("ArenaBuilder"))
local WeaponService = require(script.Parent:WaitForChild("WeaponService"))
local MatchService = require(script.Parent:WaitForChild("MatchService"))

local arena = ArenaBuilder.build()
WeaponService.init(MatchService)
MatchService.start(arena, WeaponService)

print("[1v1] Server gestartet")
