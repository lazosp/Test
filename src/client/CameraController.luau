-- Eigene First-Person-Kamera (Scriptable): rohe Mausbewegung, kein Zoom,
-- volle Kontrolle über Rückstoß ("View Punch") und Ducken.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local C = Config.Camera

local MAX_PITCH = math.rad(88)

local CameraController = {
	yaw = 0, -- Radiant, links/rechts
	pitch = 0, -- Radiant, hoch/runter
}

function CameraController.applyMouse(delta: Vector2)
	local sens = math.rad(C.Sensitivity)
	CameraController.yaw -= delta.X * sens
	CameraController.pitch = math.clamp(CameraController.pitch - delta.Y * sens, -MAX_PITCH, MAX_PITCH)
end

function CameraController.setFromLookVector(look: Vector3)
	CameraController.yaw = math.atan2(-look.X, -look.Z)
	CameraController.pitch = 0
end

-- Blickrichtung inkl. Zusatzwinkel (in Grad: hoch, rechts)
function CameraController.getCFrame(eye: Vector3, extraPitchDeg: number, extraYawDeg: number): CFrame
	return CFrame.new(eye)
		* CFrame.fromOrientation(
			CameraController.pitch + math.rad(extraPitchDeg),
			CameraController.yaw - math.rad(extraYawDeg),
			0
		)
end

function CameraController.render(eye: Vector3, punchPitchDeg: number, punchYawDeg: number): CFrame
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = C.FieldOfView
	local cf = CameraController.getCFrame(eye, punchPitchDeg, punchYawDeg)
	camera.CFrame = cf
	return cf
end

return CameraController
