-- Übungspuppen zum Testen von Schießen, Trefferzonen und Spraymuster.
-- Drei stehen still, eine läuft hin und her (zum Üben auf bewegliche Ziele).

local Players = game:GetService("Players")

local TrainingDummies = {}

local RESPAWN_DELAY = 3

local function createRig(): Model?
	local ok, rig = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		local shirt = Color3.fromRGB(70, 85, 60)
		local skin = Color3.fromRGB(205, 160, 120)
		desc.HeadColor = skin
		desc.TorsoColor = shirt
		desc.LeftArmColor = shirt
		desc.RightArmColor = shirt
		desc.LeftLegColor = Color3.fromRGB(50, 50, 55)
		desc.RightLegColor = Color3.fromRGB(50, 50, 55)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		warn("[Dummies] Konnte Übungspuppe nicht erstellen:", rig)
		return nil
	end
	return rig
end

local function spawnDummy(parent: Instance, cframe: CFrame, patrol: { Vector3 }?)
	local rig = createRig()
	if not rig then
		return
	end
	rig.Name = "Übungspuppe"
	local hum = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	hum.MaxHealth = 100
	hum.Health = 100
	rig:PivotTo(cframe)
	rig.Parent = parent

	if patrol then
		hum.WalkSpeed = 12
		root:SetNetworkOwner(nil)
		task.spawn(function()
			local i = 1
			while hum.Health > 0 and rig.Parent do
				hum:MoveTo(patrol[i])
				hum.MoveToFinished:Wait()
				i = i % #patrol + 1
			end
		end)
	else
		root.Anchored = true
	end

	hum.Died:Connect(function()
		task.wait(RESPAWN_DELAY)
		rig:Destroy()
		spawnDummy(parent, cframe, patrol)
	end)
end

-- center = Mitte der generierten Arena, lookAt = wohin die Puppen schauen
function TrainingDummies.spawn(center: Vector3, lookAt: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "TrainingDummies"
	folder.Parent = workspace

	local function at(x: number, z: number): CFrame
		local pos = center + Vector3.new(x, 3, z)
		return CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	end

	spawnDummy(folder, at(8, -15))
	spawnDummy(folder, at(35, 14))
	spawnDummy(folder, at(60, -12))

	-- läuft quer zur Schussrichtung hin und her
	spawnDummy(folder, at(-20, -15), {
		center + Vector3.new(-20, 0, 15),
		center + Vector3.new(-20, 0, -15),
	})
end

return TrainingDummies
