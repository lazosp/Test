-- Visuelle Effekte: Leuchtspur, Einschusslöcher, Funken, Treffer am Körper, Sounds.

local Debris = game:GetService("Debris")

local Effects = {}

local folder = Instance.new("Folder")
folder.Name = "ClientEffects"
folder.Parent = workspace

local function effectPart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Kurze Leuchtspur. Wie bei echten Leuchtspurgeschossen nur ein Teilstück der Flugbahn.
function Effects.tracer(from: Vector3, to: Vector3)
	local distance = (to - from).Magnitude
	if distance < 1 then
		return
	end
	local length = math.min(distance * 0.6, 14)
	local startOffset = math.random() * (distance - length)
	local direction = (to - from).Unit
	local a = from + direction * startOffset
	local b = a + direction * length

	local beam = effectPart()
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 215, 140)
	beam.Transparency = 0.2
	beam.Size = Vector3.new(0.05, 0.05, length)
	beam.CFrame = CFrame.lookAt((a + b) / 2, b)
	beam.Parent = folder
	Debris:AddItem(beam, 0.035)
end

function Effects.impact(position: Vector3, normal: Vector3?, hitCharacter: boolean)
	if hitCharacter then
		-- kleiner roter "Treffer"-Puff im Roblox-Stil
		local puff = effectPart()
		puff.Shape = Enum.PartType.Ball
		puff.Material = Enum.Material.Neon
		puff.Color = Color3.fromRGB(200, 30, 30)
		puff.Size = Vector3.new(0.35, 0.35, 0.35)
		puff.Position = position
		puff.Parent = folder
		Debris:AddItem(puff, 0.08)
		return
	end
	if not normal then
		return
	end

	-- Einschussloch (rund, liegt flach auf der Oberfläche)
	local hole = effectPart()
	hole.Shape = Enum.PartType.Cylinder
	hole.Size = Vector3.new(0.02, 0.16, 0.16)
	hole.CFrame = CFrame.lookAt(position + normal * 0.01, position + normal) * CFrame.Angles(0, math.rad(90), 0)
	hole.Color = Color3.fromRGB(20, 20, 20)
	hole.Material = Enum.Material.SmoothPlastic
	hole.Parent = folder
	Debris:AddItem(hole, 10)

	-- Funken / Staub
	for _ = 1, 3 do
		local spark = effectPart()
		spark.Material = Enum.Material.Neon
		spark.Color = Color3.fromRGB(255, 200, 120)
		spark.Size = Vector3.new(0.05, 0.05, 0.25)
		local dir = (normal + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)).Unit
		spark.CFrame = CFrame.lookAt(position + dir * 0.2, position + dir)
		spark.Parent = folder
		Debris:AddItem(spark, 0.05)
	end
end

-- Leere Patronenhülse (7,62×39, Messing) fliegt aus der Auswurföffnung
local BRASS = Color3.fromRGB(196, 150, 62)
function Effects.shell(position: Vector3, velocity: Vector3)
	local shell = Instance.new("Part")
	shell.Name = "Shell"
	shell.Shape = Enum.PartType.Cylinder
	shell.Size = Vector3.new(0.14, 0.045, 0.045)
	shell.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	shell.Color = BRASS
	shell.Material = Enum.Material.Metal
	shell.Reflectance = 0.15
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CanCollide = false -- erst kurz später, damit sie nicht am eigenen Körper hängen bleibt
	shell.CastShadow = false
	shell.Massless = false
	shell.Parent = folder
	shell.AssemblyLinearVelocity = velocity
	shell.AssemblyAngularVelocity = Vector3.new(math.random(-25, 25), math.random(-25, 25), math.random(-40, 40))
	task.delay(0.15, function()
		if shell.Parent then
			shell.CanCollide = true
		end
	end)
	Debris:AddItem(shell, 3)
end

-- Mündungsfeuer an der Waffe eines anderen Spielers
function Effects.worldFlash(muzzle: Attachment)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 90)
	light.Brightness = 4
	light.Range = 10
	light.Parent = muzzle
	Debris:AddItem(light, 0.04)
end

function Effects.sound(soundId: string, parent: Instance, volume: number?)
	if soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.6
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 4)
end

-- Sound an einer Position in der Welt (für Schüsse anderer Spieler)
function Effects.soundAt(soundId: string, position: Vector3, volume: number?)
	if soundId == "" then
		return
	end
	local anchor = effectPart()
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = position
	anchor.Parent = folder
	Effects.sound(soundId, anchor, volume)
	Debris:AddItem(anchor, 4)
end

return Effects
