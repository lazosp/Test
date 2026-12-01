-- Baut eine AK-47 aus einfachen Parts (Holzschaft, Stahlgehäuse, gebogenes Magazin).
-- Wird für die Waffe in der Hand (Tool, für andere Spieler sichtbar)
-- und für das First-Person-Viewmodel benutzt.
--
-- Koordinaten: Lauf zeigt nach -Z, oben ist +Y. Ursprung = Gehäuse.
-- Gesamtlänge ≈ 4 Studs (≈ 0,9 m wie das Original mit Holzschaft).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshData = require(script.Parent:WaitForChild("AK47MeshData"))

local AK47Model = {}

local WOOD = Color3.fromRGB(122, 64, 32)
local WOOD_DARK = Color3.fromRGB(92, 48, 24)
local STEEL = Color3.fromRGB(38, 38, 42)
local STEEL_LIGHT = Color3.fromRGB(62, 62, 68)

local METAL = Enum.Material.Metal
local WOODMAT = Enum.Material.Wood
local CYL = Enum.PartType.Cylinder

AK47Model.GRIP_POINT = Vector3.new(0, -0.25, 0.08) -- hier hält die rechte Hand
AK47Model.HANDGUARD_POINT = Vector3.new(0, -0.05, -1.2) -- hier hält die linke Hand
AK47Model.MUZZLE_POINT = Vector3.new(0, 0.1, -2.62)
AK47Model.EJECT_POINT = Vector3.new(0.13, 0.16, -0.45) -- Auswurföffnung (rechts)

-- { Name, Größe, Position, Rotation in Grad (X,Y,Z) oder nil, Farbe, Material, Form }
-- Zylinder liegen in Roblox entlang der X-Achse, daher Rotation (0, 90, 0) für Läufe.
local SPECS = {
	-- Gehäuse
	{ "Receiver", Vector3.new(0.22, 0.26, 1.15), Vector3.new(0, 0.05, -0.25), nil, STEEL, METAL },
	{ "DustCover", Vector3.new(0.2, 0.1, 1.0), Vector3.new(0, 0.22, -0.2), nil, STEEL_LIGHT, METAL },
	{ "RearSight", Vector3.new(0.12, 0.08, 0.16), Vector3.new(0, 0.26, -0.86), nil, STEEL, METAL },
	{ "FrontTrunnion", Vector3.new(0.2, 0.22, 0.12), Vector3.new(0, 0.1, -0.86), nil, STEEL, METAL },
	{ "RearTrunnion", Vector3.new(0.18, 0.22, 0.1), Vector3.new(0, 0.05, 0.34), nil, STEEL, METAL },
	{ "ChargingHandle", Vector3.new(0.14, 0.05, 0.06), Vector3.new(0.15, 0.14, -0.62), nil, STEEL_LIGHT, METAL },
	{ "Selector", Vector3.new(0.02, 0.07, 0.42), Vector3.new(0.12, 0.1, -0.12), nil, STEEL_LIGHT, METAL },

	-- Lauf & Gasrohr
	{ "Barrel", Vector3.new(1.55, 0.09, 0.09), Vector3.new(0, 0.1, -1.6), Vector3.new(0, 90, 0), STEEL, METAL, CYL },
	{ "GasTube", Vector3.new(0.9, 0.1, 0.1), Vector3.new(0, 0.24, -1.3), Vector3.new(0, 90, 0), STEEL, METAL, CYL },
	{ "GasBlock", Vector3.new(0.13, 0.22, 0.12), Vector3.new(0, 0.17, -1.68), nil, STEEL, METAL },
	{ "FrontSightBase", Vector3.new(0.12, 0.14, 0.14), Vector3.new(0, 0.16, -2.1), nil, STEEL, METAL },
	{ "FrontSightPost", Vector3.new(0.03, 0.14, 0.03), Vector3.new(0, 0.29, -2.1), nil, STEEL, METAL },
	{ "FrontSightEarL", Vector3.new(0.02, 0.12, 0.05), Vector3.new(-0.05, 0.28, -2.1), nil, STEEL, METAL },
	{ "FrontSightEarR", Vector3.new(0.02, 0.12, 0.05), Vector3.new(0.05, 0.28, -2.1), nil, STEEL, METAL },
	{ "MuzzleBrake", Vector3.new(0.24, 0.13, 0.13), Vector3.new(0, 0.1, -2.48), Vector3.new(0, 90, 0), STEEL, METAL, CYL },

	-- Handschutz (Holz)
	{ "LowerHandguard", Vector3.new(0.21, 0.2, 0.6), Vector3.new(0, 0.03, -1.2), nil, WOOD, WOODMAT },
	{ "UpperHandguard", Vector3.new(0.17, 0.11, 0.48), Vector3.new(0, 0.25, -1.12), nil, WOOD, WOODMAT },

	-- Griff & Abzug
	{ "PistolGrip", Vector3.new(0.17, 0.48, 0.22), Vector3.new(0, -0.27, 0.08), Vector3.new(-15, 0, 0), WOOD_DARK, WOODMAT },
	{ "TriggerGuard", Vector3.new(0.05, 0.04, 0.34), Vector3.new(0, -0.17, -0.17), nil, STEEL, METAL },
	{ "TriggerGuardFront", Vector3.new(0.05, 0.1, 0.04), Vector3.new(0, -0.12, -0.33), nil, STEEL, METAL },
	{ "Trigger", Vector3.new(0.03, 0.1, 0.03), Vector3.new(0, -0.1, -0.1), Vector3.new(10, 0, 0), STEEL, METAL },

	-- Gebogenes Magazin (vier Segmente)
	{ "Mag", Vector3.new(0.15, 0.3, 0.27), Vector3.new(0, -0.22, -0.5), Vector3.new(10, 0, 0), STEEL_LIGHT, METAL },
	{ "Mag", Vector3.new(0.15, 0.3, 0.26), Vector3.new(0, -0.5, -0.58), Vector3.new(22, 0, 0), STEEL_LIGHT, METAL },
	{ "Mag", Vector3.new(0.15, 0.3, 0.25), Vector3.new(0, -0.76, -0.71), Vector3.new(34, 0, 0), STEEL_LIGHT, METAL },
	{ "Mag", Vector3.new(0.17, 0.05, 0.27), Vector3.new(0, -0.89, -0.8), Vector3.new(34, 0, 0), STEEL, METAL },

	-- Schaft (Holz)
	{ "StockFront", Vector3.new(0.15, 0.22, 0.55), Vector3.new(0, 0, 0.58), Vector3.new(8, 0, 0), WOOD, WOODMAT },
	{ "StockRear", Vector3.new(0.16, 0.42, 0.6), Vector3.new(0, -0.12, 1.1), Vector3.new(8, 0, 0), WOOD, WOODMAT },
	{ "ButtPlate", Vector3.new(0.17, 0.44, 0.06), Vector3.new(0, -0.16, 1.42), Vector3.new(8, 0, 0), STEEL, METAL },
}

local function setupPart(part: BasePart, anchored: boolean)
	part.Anchored = anchored
	part.CanCollide = false
	part.CanQuery = false -- Kugeln sollen durch Waffen hindurchgehen
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

-- Eigenes, realistisches Modell (MeshParts mit Texturen) verwenden, falls vorhanden:
--   ReplicatedStorage > Assets > AK47 (Model)
-- Variante 1: das Blender-Modell aus assets/ak47/AK47.fbx (MeshParts "Receiver", "Barrel",
--   "Wood", "Mag"). Griff, Mündung und Größe kommen dann automatisch aus AK47MeshData.
-- Variante 2: ein beliebiges anderes Modell mit
--     Handle      Part/MeshPart (direktes Kind!), sitzt am Pistolengriff, Lauf zeigt nach -Z
--     Muzzle      Attachment an der Laufmündung (irgendwo im Modell)
--     LeftHand    Attachment am Handschutz (optional, Position der linken Hand)
--     Mag         alle Magazin-Teile so benennen (optional, für die Nachlade-Animation)
local function getAsset(name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local asset = assets and assets:FindFirstChild(name)
	return if asset and asset:IsA("Model") then asset else nil
end

local function getCustomModel(): Model?
	local custom = getAsset("AK47")
	if custom then
		local handle = custom:FindFirstChild("Handle")
		local receiver = custom:FindFirstChild("Receiver", true)
		if (handle and handle:IsA("BasePart")) or (receiver and receiver:IsA("BasePart")) then
			return custom
		end
		warn("[AK47] Assets.AK47 braucht ein Teil 'Handle' oder 'Receiver' – nutze Part-Modell.")
	end
	return nil
end

-- true, wenn das Blender-Modell (mit "Receiver") benutzt wird
function AK47Model.usesMeshModel(): boolean
	local custom = getCustomModel()
	return custom ~= nil and custom:FindFirstChild("Handle") == nil
end

local function buildFromCustom(custom: Model, anchored: boolean): Model
	local model = custom:Clone()
	model.Name = "AK47"
	for _, inst in model:GetDescendants() do
		if inst:IsA("Script") or inst:IsA("LocalScript") then
			inst:Destroy() -- keine fremden Skripte aus importierten Modellen ausführen
		end
	end

	local handle = model:FindFirstChild("Handle") :: BasePart?
	if not handle then
		-- Blender-Modell: Handle & Mündung aus den exportierten Maßen erzeugen
		local receiver = model:FindFirstChild("Receiver", true) :: BasePart
		local ratio = receiver.Size.Magnitude / MeshData.ReceiverSize.Magnitude
		if math.abs(ratio - 1) > 0.03 then
			model:ScaleTo(model:GetScale() / ratio) -- falls der Import eine andere Einheit benutzt hat
		end
		local newHandle = Instance.new("Part")
		newHandle.Name = "Handle"
		newHandle.Size = Vector3.new(0.2, 0.2, 0.2)
		newHandle.Transparency = 1
		newHandle.CFrame = receiver.CFrame * CFrame.new(MeshData.GripOffset)
		newHandle.Parent = model
		if not model:FindFirstChild("Muzzle", true) then
			local muzzle = Instance.new("Attachment")
			muzzle.Name = "Muzzle"
			muzzle.Position = MeshData.MuzzleOffset - MeshData.GripOffset
			muzzle.Parent = newHandle
		end
		if MeshData.EjectOffset and not model:FindFirstChild("Eject", true) then
			local eject = Instance.new("Attachment")
			eject.Name = "Eject"
			eject.Position = MeshData.EjectOffset - MeshData.GripOffset
			eject.Parent = newHandle
		end
		handle = newHandle
	end
	assert(handle)

	model.PrimaryPart = handle
	-- Griff an dieselbe Stelle wie beim Part-Modell setzen, damit Hände & Viewmodel passen
	model:PivotTo(CFrame.new(AK47Model.GRIP_POINT))

	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			setupPart(inst, anchored)
			if not anchored and inst ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = handle
				weld.Part1 = inst
				weld.Parent = inst
			end
		end
	end

	if not model:FindFirstChild("Muzzle", true) then
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = AK47Model.MUZZLE_POINT - AK47Model.GRIP_POINT
		muzzle.Parent = handle
	end
	return model
end

-- Hände/Ärmel aus Blender (assets/arms/Arms.fbx) passend an die Waffe setzen.
-- Gibt nil zurück, wenn kein Arms-Modell vorhanden ist (dann nutzt das Viewmodel Block-Hände).
function AK47Model.buildArms(gun: Model): Model?
	local asset = getAsset("Arms")
	local receiver = gun:FindFirstChild("Receiver", true)
	if not asset or not (receiver and receiver:IsA("BasePart")) then
		return nil
	end
	local arms = asset:Clone()
	local ref = arms:FindFirstChild("ArmsRef", true)
	if not (ref and ref:IsA("BasePart")) then
		warn("[AK47] Assets.Arms braucht das Teil 'ArmsRef'.")
		return nil
	end
	local ratio = ref.Size.Magnitude / MeshData.ArmsRefSize.Magnitude
	if math.abs(ratio - 1) > 0.03 then
		arms:ScaleTo(arms:GetScale() / ratio)
	end
	-- ArmsRef sitzt im Blender-Modell genau in der Mitte des Receivers
	arms:PivotTo(receiver.CFrame * ref.CFrame:ToObjectSpace(arms:GetPivot()))
	for _, inst in arms:GetDescendants() do
		if inst:IsA("BasePart") then
			setupPart(inst, true)
			inst.CastShadow = false
		elseif inst:IsA("Script") or inst:IsA("LocalScript") then
			inst:Destroy()
		end
	end
	ref.Transparency = 1
	return arms
end

-- Auswurföffnung für Patronenhülsen
function AK47Model.getEject(container: Instance): Attachment?
	local eject = container:FindFirstChild("Eject", true)
	return if eject and eject:IsA("Attachment") then eject else nil
end

-- Bewegliches Verschluss-Teil (Blender: "Bolt", Part-Modell: "ChargingHandle")
function AK47Model.getBolt(container: Instance): BasePart?
	local bolt = container:FindFirstChild("Bolt", true) or container:FindFirstChild("ChargingHandle", true)
	return if bolt and bolt:IsA("BasePart") then bolt else nil
end

-- Findet das Mündungs-Attachment (egal wo im Modell / Tool)
function AK47Model.getMuzzle(container: Instance): Attachment?
	local muzzle = container:FindFirstChild("Muzzle", true)
	return if muzzle and muzzle:IsA("Attachment") then muzzle else nil
end

-- Position der linken Hand im Waffen-Koordinatensystem
function AK47Model.getLeftHandPoint(model: Model): Vector3
	local attachment = model:FindFirstChild("LeftHand", true)
	if attachment and attachment:IsA("Attachment") then
		return attachment.WorldPosition
	end
	return AK47Model.HANDGUARD_POINT
end

-- anchored = true  -> für das Viewmodel (wird jeden Frame bewegt)
-- anchored = false -> für das Tool (alle Teile sind an "Handle" geschweißt)
-- Nutzt automatisch ein eigenes Modell aus ReplicatedStorage.Assets.AK47, falls vorhanden.
function AK47Model.build(anchored: boolean): Model
	local custom = getCustomModel()
	if custom then
		return buildFromCustom(custom, anchored)
	end

	local model = Instance.new("Model")
	model.Name = "AK47"

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.CFrame = CFrame.new(AK47Model.GRIP_POINT)
	handle.Transparency = 1
	setupPart(handle, anchored)
	handle.Parent = model

	for _, spec in SPECS do
		local part = Instance.new("Part")
		part.Name = spec[1]
		if spec[7] then
			part.Shape = spec[7]
		end
		part.Size = spec[2]
		local rot: Vector3 = spec[4] or Vector3.zero
		part.CFrame = CFrame.new(spec[3]) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		part.Color = spec[5]
		part.Material = spec[6]
		setupPart(part, anchored)
		part.Parent = model

		if not anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = AK47Model.MUZZLE_POINT - AK47Model.GRIP_POINT
	muzzle.Parent = handle

	local eject = Instance.new("Attachment")
	eject.Name = "Eject"
	eject.Position = AK47Model.EJECT_POINT - AK47Model.GRIP_POINT
	eject.Parent = handle

	model.PrimaryPart = handle
	return model
end

return AK47Model
