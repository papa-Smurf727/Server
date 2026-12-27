local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterGui = game:GetService("StarterGui")

local growRequest = ReplicatedStorage:FindFirstChild("GrowRequest")
if not growRequest then
	growRequest = Instance.new("RemoteEvent")
	growRequest.Name = "GrowRequest"
	growRequest.Parent = ReplicatedStorage
elseif not growRequest:IsA("RemoteEvent") then
	growRequest:Destroy()
	growRequest = Instance.new("RemoteEvent")
	growRequest.Name = "GrowRequest"
	growRequest.Parent = ReplicatedStorage
end

local readMe = ServerStorage:FindFirstChild("READ-ME")
if not readMe then
	readMe = Instance.new("Script")
	readMe.Name = "READ-ME"
	readMe.Parent = ServerStorage
elseif not readMe:IsA("Script") then
	readMe:Destroy()
	readMe = Instance.new("Script")
	readMe.Name = "READ-ME"
	readMe.Parent = ServerStorage
end
readMe.Source = [[
-- PolyRunner usage
-- Set ServerUrl and optionally ApiKey on ServerScriptService.PolyRunner:
--   PolyRunner:SetAttribute("ServerUrl", "https://your-cloud-host.example")
--   PolyRunner:SetAttribute("ApiKey", "set-this-only-in-ServerScriptService")
-- Enable HttpService: Http requests must be allowed in Game Settings.
-- Put StringValues in ServerStorage or Workspace. Names should end in
-- .py, .rs, .cpp, .js, .html, .dart, .xml, or .snail.
-- Scripts in ServerStorage and Workspace with matching source names are also scanned.
-- Output markers:
--   POLY_PARTS:{"Scale": 2, "Count": 3}
--   POLY_ACTION:{"type":"grow","size":1}
]]
readMe.Disabled = true

local scaleCpp = ServerStorage:FindFirstChild("scale.cpp")
if not scaleCpp then
	scaleCpp = Instance.new("StringValue")
	scaleCpp.Name = "scale.cpp"
	scaleCpp.Parent = ServerStorage
elseif not scaleCpp:IsA("StringValue") then
	scaleCpp:Destroy()
	scaleCpp = Instance.new("StringValue")
	scaleCpp.Name = "scale.cpp"
	scaleCpp.Parent = ServerStorage
end
if scaleCpp.Value == "" then
	scaleCpp.Value = [[#include <iostream>

int main() {
    std::cout << "POLY_PARTS:{\"Scale\":2,\"Count\":3}" << std::endl;
    return 0;
}
]]
end

local growGui = StarterGui:FindFirstChild("GrowGui")
if not growGui then
	growGui = Instance.new("ScreenGui")
	growGui.Name = "GrowGui"
	growGui.ResetOnSpawn = false
	growGui.Parent = StarterGui
elseif not growGui:IsA("ScreenGui") then
	growGui:Destroy()
	growGui = Instance.new("ScreenGui")
	growGui.Name = "GrowGui"
	growGui.ResetOnSpawn = false
	growGui.Parent = StarterGui
end

local growButton = growGui:FindFirstChild("GrowButton")
if not growButton then
	growButton = Instance.new("TextButton")
	growButton.Name = "GrowButton"
	growButton.Parent = growGui
elseif not growButton:IsA("TextButton") then
	growButton:Destroy()
	growButton = Instance.new("TextButton")
	growButton.Name = "GrowButton"
	growButton.Parent = growGui
end
growButton.Text = "Grow"
growButton.Size = UDim2.new(0, 120, 0, 44)
growButton.Position = UDim2.new(0, 24, 1, -68)

local growClient = growButton:FindFirstChild("GrowClient")
if not growClient then
	growClient = Instance.new("LocalScript")
	growClient.Name = "GrowClient"
	growClient.Parent = growButton
elseif not growClient:IsA("LocalScript") then
	growClient:Destroy()
	growClient = Instance.new("LocalScript")
	growClient.Name = "GrowClient"
	growClient.Parent = growButton
end
growClient.Source = [[
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local growRequest = ReplicatedStorage:WaitForChild("GrowRequest")
script.Parent.Activated:Connect(function()
	growRequest:FireServer("grow")
end)
]]

local polyRunner = ServerScriptService:FindFirstChild("PolyRunner")
if not polyRunner then
	polyRunner = Instance.new("Script")
	polyRunner.Name = "PolyRunner"
	polyRunner.Parent = ServerScriptService
elseif not polyRunner:IsA("Script") then
	polyRunner:Destroy()
	polyRunner = Instance.new("Script")
	polyRunner.Name = "PolyRunner"
	polyRunner.Parent = ServerScriptService
end
polyRunner:SetAttribute("ServerUrl", polyRunner:GetAttribute("ServerUrl") or "")
polyRunner:SetAttribute("ApiKey", polyRunner:GetAttribute("ApiKey") or "")
polyRunner.Source = [[
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

HttpService.HttpEnabled = true

local scriptBase = script
local baseUrl = scriptBase:GetAttribute("ServerUrl")
if type(baseUrl) ~= "string" then
	baseUrl = ""
end
baseUrl = baseUrl:gsub("/+$", "")

local apiKey = scriptBase:GetAttribute("ApiKey")
if type(apiKey) ~= "string" then
	apiKey = ""
end

local routes = {
	[".py"] = "/run",
	[".js"] = "/run/js",
	[".cpp"] = "/run/cpp",
	[".rs"] = "/run/rust",
	[".dart"] = "/run/dart",
	[".xml"] = "/run/xml",
	[".html"] = "/run/xml",
	[".snail"] = "/run/snail",
}

local function getExtension(name)
	return name:lower():match("(%.[^%.]+)$") or ""
end

local function getSources()
	local sources = {}

	local function scan(parent)
		if not parent then
			return
		end
		for _, child in ipairs(parent:GetDescendants()) do
			if child:IsA("StringValue") then
				local extension = getExtension(child.Name)
				if routes[extension] then
					table.insert(sources, {name = child.Name, code = child.Value, route = routes[extension]})
				end
			elseif child:IsA("Script") or child:IsA("LocalScript") or child:IsA("ModuleScript") then
				local extension = getExtension(child.Name)
				if routes[extension] then
					local ok, code = pcall(function()
						return child.Source
					end)
					if ok and type(code) == "string" then
						table.insert(sources, {name = child.Name, code = code, route = routes[extension]})
					end
				end
			end
		end
	end

	scan(ServerStorage)
	scan(workspace)
	scan(game:GetService("ServerScriptService"))
	return sources
end

local function ensureBuild()
	local build = workspace:FindFirstChild("PolyBuild")
	if not build then
		build = Instance.new("Folder")
		build.Name = "PolyBuild"
		build.Parent = workspace
	end
	return build
end

local function grow(action)
	local size = tonumber(action.size) or tonumber(action.scale) or 1
	local build = ensureBuild()
	local part = Instance.new("Part")
	part.Name = "PolyGrow"
	part.Anchored = true
	part.Size = Vector3.new(size, size, size)
	part.Position = Vector3.new(0, size / 2 + 4, 0)
	part.Color = Color3.fromRGB(65, 185, 255)
	part.Parent = build
	return part
end

local function scale(action)
	local build = ensureBuild()
	local factor = tonumber(action.factor) or tonumber(action.scale) or 1
	for _, part in ipairs(build:GetChildren()) do
		if part:IsA("BasePart") then
			part.Size = part.Size * factor
		end
	end
end

local function handleAction(text)
	if type(text) ~= "string" then
		return
	end
	for marker in text:gmatch("POLY_ACTION:(%{.-%})") do
		local ok, action = pcall(function()
			return HttpService:JSONDecode(marker)
		end)
		if ok and type(action) == "table" then
			if action.type == "grow" then
				grow(action)
			elseif action.type == "scale" then
				scale(action)
			end
		end
	end
end

local function applyParts(parts)
	if type(parts) ~= "table" then
		return
	end
	local build = ensureBuild()
	for index, item in ipairs(parts) do
		if type(item) == "table" then
			local part = Instance.new("Part")
			part.Name = tostring(item.name or ("PolyPart_" .. index))
			part.Anchored = true
			local size = tonumber(item.size) or 4
			part.Size = Vector3.new(size, size, size)
			part.Position = Vector3.new((index - 1) * (size + 1), size / 2 + 4, 0)
			part.Parent = build
			if item.color then
				local ok, color = pcall(function()
					return Color3.new(tonumber(item.color.r) or 1, tonumber(item.color.g) or 1, tonumber(item.color.b) or 1)
				end)
				if ok then
					part.Color = color
				end
			end
		end
	end

	-- Some language adapters return a keyed parts object instead of a list.
	if #parts == 0 then
		local index = 0
		for name, value in pairs(parts) do
			index = index + 1
			local part = Instance.new("Part")
			part.Name = tostring(name)
			part.Anchored = true
			part.Size = Vector3.new(tonumber(value) or 4, tonumber(value) or 4, tonumber(value) or 4)
			part.Position = Vector3.new((index - 1) * 5, 6, 0)
			part.Parent = build
		end
	end
end

local function runSource(source)
	if baseUrl == "" then
		warn("PolyRunner: set the PolyRunner ServerUrl attribute")
		return
	end

	local headers = {
		["Content-Type"] = "application/json",
	}
	if apiKey ~= "" then
		headers["X-Api-Key"] = apiKey
	end

	local ok, response = pcall(function()
		return HttpService:RequestAsync({
			Url = baseUrl .. source.route,
			Method = "POST",
			Headers = headers,
			Body = HttpService:JSONEncode({code = source.code}),
		})
	end)

	if not ok then
		warn("PolyRunner request failed:", response)
		return
	end
	if not response.Success then
		warn("PolyRunner HTTP error:", response.StatusCode, response.Body)
		return
	end

	local decodedOk, result = pcall(function()
		return HttpService:JSONDecode(response.Body)
	end)
	if not decodedOk or type(result) ~= "table" then
		warn("PolyRunner returned invalid JSON")
		return
	end

	if result.parts then
		applyParts(result.parts)
	end
	handleAction(result.stdout)
end

for _, source in ipairs(getSources()) do
	runSource(source)
end

local growRequest = ReplicatedStorage:WaitForChild("GrowRequest")
growRequest.OnServerEvent:Connect(function(player, action)
	if action == "grow" then
		grow({size = 4})
	elseif type(action) == "table" then
		if action.type == "grow" then
			grow(action)
		elseif action.type == "scale" then
			scale(action)
		end
	end
end)
]]
