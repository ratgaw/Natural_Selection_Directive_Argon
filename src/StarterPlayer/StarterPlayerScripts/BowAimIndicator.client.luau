-- Ground aim indicator for bows and slings, shown only to the drawing player while
-- the shot is held. A center line marks where the shot is heading and two edge lines
-- mark the accuracy cone; as the draw fills, the lines get longer and the cone
-- narrows. The lines follow the ground and stop at the first thing in the way.
-- PlayerCombat fires DrawTelegraph with the draw stats on start and nil on release.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local draw_telegraph_event = ReplicatedStorage:WaitForChild("DrawTelegraph")
local local_player = Players.LocalPlayer

-- Placeholders, tune once tested.
local LINE_COLOR = Color3.fromRGB(255, 60, 60) -- same red as the melee swing cone
local CENTER_WIDTH = 0.35 -- studs
local EDGE_WIDTH = 0.15
local CENTER_TRANSPARENCY = 0.35
local EDGE_TRANSPARENCY = 0.6
local LINE_THICKNESS = 0.05
local SEGMENT_LENGTH = 10 -- each line is this many studs per piece, so it can bend over hills
local GROUND_CLEARANCE = 0.1
-- Must match Fire_Projectile's start offset in PlayerCombat.
local START_DISTANCE = 3
-- Each ground ray starts this far above the previous ground point, so the line
-- climbs slopes without jumping onto roofs or treetops.
local GROUND_RAY_CLEARANCE = 8
local GROUND_RAY_DISTANCE = 60

local indicator_folder = Instance.new("Folder")
indicator_folder.Name = "BowAimIndicator"
indicator_folder.Parent = workspace

local raycast_params = RaycastParams.new()
raycast_params.FilterType = Enum.RaycastFilterType.Exclude

-- side: which edge of the cone the line follows (-1, 0 = center, 1).
local lines = {
	{side = 0, width = CENTER_WIDTH, transparency = CENTER_TRANSPARENCY, pool = {}, shown = 0},
	{side = -1, width = EDGE_WIDTH, transparency = EDGE_TRANSPARENCY, pool = {}, shown = 0},
	{side = 1, width = EDGE_WIDTH, transparency = EDGE_TRANSPARENCY, pool = {}, shown = 0},
}

local render_connection = nil

local function Get_Segment(line, index)
	local segment = line.pool[index]
	if not segment then
		segment = Instance.new("Part")
		segment.Name = "AimSegment"
		segment.Anchored = true
		segment.CanCollide = false
		segment.CanQuery = false
		segment.CanTouch = false
		segment.CastShadow = false
		segment.Material = Enum.Material.Neon
		segment.Color = LINE_COLOR
		segment.Parent = indicator_folder
		line.pool[index] = segment
	end
	return segment
end

-- Hides every piece of the line after the first `count`.
local function Trim_Line(line, count)
	for index = count + 1, line.shown do
		line.pool[index].Transparency = 1
	end
	line.shown = count
end

local function Hide_Indicator()
	if render_connection then
		render_connection:Disconnect()
		render_connection = nil
	end
	for _, line in ipairs(lines) do
		Trim_Line(line, 0)
	end
end

-- Ground position under (x, z), or the previous height if nothing is hit.
local function Get_Ground_Point(x, z, previous_y)
	local result = workspace:Raycast(Vector3.new(x, previous_y + GROUND_RAY_CLEARANCE, z), Vector3.new(0, -GROUND_RAY_DISTANCE, 0), raycast_params)
	return Vector3.new(x, result and result.Position.Y + GROUND_CLEARANCE or previous_y, z)
end

local function Draw_Line(line, origin, direction, length, start_y)
	local count = math.ceil(length / SEGMENT_LENGTH)
	local from_position = origin + direction * START_DISTANCE
	local from_point = Get_Ground_Point(from_position.X, from_position.Z, start_y)
	for index = 1, count do
		local distance = START_DISTANCE + math.min(index * SEGMENT_LENGTH, length)
		local to_position = origin + direction * distance
		local to_point = Get_Ground_Point(to_position.X, to_position.Z, from_point.Y)
		local segment = Get_Segment(line, index)
		segment.Size = Vector3.new(line.width, LINE_THICKNESS, (to_point - from_point).Magnitude)
		segment.CFrame = CFrame.lookAt((from_point + to_point) / 2, to_point)
		segment.Transparency = line.transparency
		from_point = to_point
	end
	Trim_Line(line, count)
end

local function Show_Indicator(draw_stats)
	Hide_Indicator()
	local start_time = os.clock()
	render_connection = RunService.RenderStepped:Connect(function()
		local character = local_player.Character
		local humanoid = character and character:FindFirstChild("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or humanoid.Health <= 0 then
			Hide_Indicator()
			return
		end
		local look = root.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		if forward.Magnitude < 0.001 then
			return
		end
		forward = forward.Unit
		raycast_params.FilterDescendantsInstances = {character}
		local fraction = math.clamp((os.clock() - start_time) / draw_stats.MaxDrawTime, 0, 1)
		local length = draw_stats.MinRange + (draw_stats.MaxRange - draw_stats.MinRange) * fraction
		local cone_angle = draw_stats.MinConeAngle + (draw_stats.MaxConeAngle - draw_stats.MinConeAngle) * fraction
		-- End the lines where a dead-center shot would hit something.
		local hit = workspace:Raycast(root.Position + forward * START_DISTANCE, forward * length, raycast_params)
		if hit then
			length = math.max(hit.Distance, 0.5)
		end
		local feet_y = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
		for _, line in ipairs(lines) do
			local direction = CFrame.Angles(0, line.side * math.rad(cone_angle / 2), 0):VectorToWorldSpace(forward)
			Draw_Line(line, root.Position, direction, length, feet_y)
		end
	end)
end

draw_telegraph_event.OnClientEvent:Connect(function(draw_stats)
	if draw_stats then
		Show_Indicator(draw_stats)
	else
		Hide_Indicator()
	end
end)
