-- ================= WAIT FOR GAME LOADED =================
if not game:IsLoaded() then
	pcall(function() game.Loaded:Wait() end)
	repeat task.wait(0.1) until game:IsLoaded()
end

local Players = game:GetService("Players")
while not Players.LocalPlayer do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
end
local LocalPlayer = Players.LocalPlayer

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local okVU, VirtualUser = pcall(function()
	return game:GetService("VirtualUser")
end)

-- ================= SINGLETON / CLEANUP GUARD (MOBILE RE-EXECUTE SAFE) =================
local ENV = (type(getgenv) == "function" and getgenv()) or shared
ENV._NACheatStarted = true -- để lệnh queue_on_teleport không chạy script lần 2
if type(ENV._NACheatCleanup) == "function" then
	pcall(ENV._NACheatCleanup)
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Modules = ReplicatedStorage:WaitForChild("Modules")
local QuestsModule = Modules:WaitForChild("Quests")
local okQuests, QuestsData = pcall(require, QuestsModule)
if not okQuests or type(QuestsData) ~= "table" then
	QuestsData = {}
end

local FIRST_SEA_PLACE_ID = 75616037906915
local MAX_LEVEL_FIRST_SEA = 675
local CONFIG_FILE = "NACheat_Hub_Config.json"
local STAGE_EXP = { 0, 4000, 12000, 24000, 48000, 60000 }
local CODES = {
	"BETATESTER", "RELEASE", "NEWUPDATE", "THUNDERFRUIT",
	"PROJECT_REMASTERED", "SORRYFORERROR", "SORRYFORERROR2",
}

local STATS = {
	{ Key = "Melee", Label = "Melee" },
	{ Key = "Defense", Label = "Defense" },
	{ Key = "Sword", Label = "Sword" },
	{ Key = "Gun", Label = "Gun" },
	{ Key = "Blox Fruit", Label = "Fruit" },
}

local DEFAULT_CONFIG = {
	AutoFarm = false,
	MasteryFarm = false,
	MasteryHealth = 15,
	MasteryFruitName = "",
	AutoBoss = false,
	AutoAllBoss = false,
	TakeBossQuest = true,
	SelectedBoss = nil,
	KillAura = false,
	KillAuraRange = 600,
	IgnoreBossQuests = false,
	QuestMode = "Auto",
	ManualQuest = nil,
	WeaponMode = "AutoMelee",
	SelectedWeapon = "Combat",
	HoverHeight = 10,
	BringRadius = 40,
	UpdateDelay = 0.08,
	M1Cooldown = 0.14,
	PatrolSpeed = 0.5,
	AutoStats = false,
	Stats = { Melee = true, Defense = false, Sword = false, Gun = false, ["Blox Fruit"] = false },
	AutoKenFarm = false,
	HopKen = false,
	HopBoss = false,
	KenFallbackAny = false,
	AutoChest = false,
	ChestDelay = 0.45,
	ChestIgnoreTime = 30,
	TeleSmooth = false,
	TeleSpeed = 180,
	AutoBuso = false,
	AutoKen = false,
	AutoCodes = false,
	AntiAFK = true,
	Team = "Pirates",
	Notifications = true,
}

local function CloneTable(tbl)
	local copy = {}
	for k, v in pairs(tbl) do
		copy[k] = type(v) == "table" and CloneTable(v) or v
	end
	return copy
end

local CONFIG = CloneTable(DEFAULT_CONFIG)

local function LoadConfig()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return false end
	if not isfile(CONFIG_FILE) then return false end
	local ok, raw = pcall(readfile, CONFIG_FILE)
	if not ok or type(raw) ~= "string" then return false end
	local okJson, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okJson or type(decoded) ~= "table" then return false end

	for k, v in pairs(decoded) do
		if k == "Stats" and type(v) == "table" then
			for sk, sv in pairs(v) do
				if CONFIG[k][sk] ~= nil and type(sv) == "boolean" then
					CONFIG[k][sk] = sv
				end
			end
		elseif k == "ManualQuest" and type(v) == "table" then
			CONFIG.ManualQuest = v
		elseif (k == "SelectedBoss" or k == "SelectedWeapon") and type(v) == "string" then
			CONFIG[k] = v
		elseif DEFAULT_CONFIG[k] ~= nil and type(v) == type(DEFAULT_CONFIG[k]) then
			CONFIG[k] = v
		end
	end
	return true
end

local function SaveConfig()
	if type(writefile) ~= "function" then
		return false, "Executor does not support writefile"
	end
	local okJson, encoded = pcall(HttpService.JSONEncode, HttpService, CONFIG)
	if not okJson then return false, "Failed to encode settings" end
	local okWrite, err = pcall(writefile, CONFIG_FILE, encoded)
	if not okWrite then return false, tostring(err) end
	return true
end

local loadedFromDisk = LoadConfig()
if CONFIG.Team ~= "Marines" then CONFIG.Team = "Pirates" end

CONFIG.AutoFarm = false
CONFIG.MasteryFarm = false
CONFIG.AutoBoss = false
CONFIG.AutoAllBoss = false
CONFIG.KillAura = false
CONFIG.AutoKenFarm = false
CONFIG.AutoChest = false
CONFIG.AutoCodes = false
CONFIG.HopKen = false
CONFIG.HopBoss = false

-- ================= HOP RESUME =================
local HOP_SCRIPT_FILE = "NACheat_Hub.lua"
local HOP_RESUME_FILE = "NACheat_Hop_Resume.json"
local hopVisited = {}

local function RestoreAfterHop()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return false end
	local ok, data = pcall(function()
		if not isfile(HOP_RESUME_FILE) then return nil end
		return HttpService:JSONDecode(readfile(HOP_RESUME_FILE))
	end)
	if not ok or type(data) ~= "table" or type(data.config) ~= "table" then return false end
	if data.placeId ~= game.PlaceId or os.time() - (tonumber(data.time) or 0) > 180 then return false end

	for k, v in pairs(data.config) do
		if k == "ManualQuest" or k == "SelectedBoss" or (DEFAULT_CONFIG[k] ~= nil and type(v) == type(DEFAULT_CONFIG[k])) then
			CONFIG[k] = v
		end
	end
	if type(data.visited) == "table" then hopVisited = data.visited end
	return true
end

local resumedFromHop = RestoreAfterHop()

local MELEE_NAMES = {
	"Godhuman", "Sanguine Art", "Dragon Talon", "Electric Claw", "Sharkman Karate",
	"Death Step", "Superhuman", "Dragon Breath", "Water Kung Fu", "Fishman Karate",
	"Electric", "Electro", "Black Leg", "Dark Step", "Combat",
}

local SWORD_NAMES = {
	"Cursed Dual Katana", "True Triple Katana", "Dark Blade", "Hallow Scythe",
	"Shark Anchor", "Fox Lamp", "Spikey Trident", "Dragon Trident", "Buddy Sword",
	"Rengoku", "Yama", "Tushita", "Canvander", "Midnight Blade", "Twin Hooks",
	"Gravity Cane", "Soul Cane", "Bisento", "Dual-Headed Blade", "Triple Katana",
	"Dual Katana", "Iron Mace", "Cutlass", "Katana", "Pipe", "Saber", "Pole",
	"Warden's Sword", "Shark Saw", "Trident", "Longsword", "Jitte",
}

local GUN_NAMES = {
	"Soul Guitar", "Acidum Rifle", "Serpent Bow", "Kabucha", "Bizarre Rifle",
	"Bazooka", "Cannon", "Refined Flintlock", "Refined Musket", "Refined Slingshot",
	"Flintlock", "Musket", "Slingshot", "Magma Blaster",
}

local NON_MELEE_TOOLTIPS = {
	["devil fruit"] = true,
	["blox fruit"] = true,
	["sword"] = true,
	["gun"] = true,
}

local SWORD_SET = {}
for _, name in ipairs(SWORD_NAMES) do
	SWORD_SET[string.lower(name)] = true
end

local GUN_SET = {}
for _, name in ipairs(GUN_NAMES) do
	GUN_SET[string.lower(name)] = true
end

local HAKI_MARKERS = { "Buso", "HasBuso", "Haki", "Enhancement", "Armament", "BusoArm", "HakiAura" }

-- ================= STATE =================
local currentQuestKey, startedQuestKey = nil, nil
local currentQuestName, currentEnemyName = nil, nil
local lastQuestTry, lastM1, lastUpdate = 0, 0, 0
local patrolAngle, patrolTween, teleTween = 0, nil, nil
local lastStats, lastBuso, lastKen, kenPausedUntil = 0, 0, 0, 0
local killAuraOrigin = nil
local customTeleSpots = {}
local cachedAttackRemotes = {}
local codesRunning = false
local Main, OpenButton, ScreenGui, NotifyGui = nil, nil, nil, nil
local scriptAlive = true
local connections = {}

local function TrackConnection(conn)
	if conn then
		table.insert(connections, conn)
	end
	return conn
end

-- ================= NOTIFICATIONS =================
local STYLES = {
	quest = { "QUEST", Color3.fromRGB(56, 189, 248) },
	complete = { "COMPLETE", Color3.fromRGB(250, 204, 21) },
	level = { "LEVEL UP", Color3.fromRGB(52, 211, 153) },
	farm = { "FARM", Color3.fromRGB(74, 222, 128) },
	boss = { "BOSS", Color3.fromRGB(244, 63, 94) },
	haki = { "HAKI", Color3.fromRGB(129, 140, 248) },
	ken = { "KEN", Color3.fromRGB(45, 212, 191) },
	stats = { "STATS", Color3.fromRGB(244, 114, 182) },
	chest = { "CHEST", Color3.fromRGB(234, 179, 8) },
	tele = { "TELEPORT", Color3.fromRGB(96, 165, 250) },
	code = { "CODES", Color3.fromRGB(192, 132, 252) },
	warn = { "WARNING", Color3.fromRGB(245, 158, 11) },
	on = { "ENABLED", Color3.fromRGB(52, 211, 153) },
	off = { "DISABLED", Color3.fromRGB(148, 163, 184) },
	info = { "INFO", Color3.fromRGB(148, 163, 184) },
}

local oldNotify = PlayerGui:FindFirstChild("AutoFarmNotify")
if oldNotify then oldNotify:Destroy() end

NotifyGui = Instance.new("ScreenGui")
NotifyGui.Name = "AutoFarmNotify"
NotifyGui.ResetOnSpawn = false
NotifyGui.DisplayOrder = 50
NotifyGui.Parent = PlayerGui

local Holder = Instance.new("Frame")
Holder.AnchorPoint = Vector2.new(1, 1)
Holder.Position = UDim2.new(1, -16, 1, -16)
Holder.Size = UDim2.new(0, 260, 1, -32)
Holder.BackgroundTransparency = 1
Holder.Parent = NotifyGui

local holderLayout = Instance.new("UIListLayout")
holderLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
holderLayout.SortOrder = Enum.SortOrder.LayoutOrder
holderLayout.Padding = UDim.new(0, 8)
holderLayout.Parent = Holder

local notifyOrder = 0
local function Notify(kind, message, duration)
	if not scriptAlive then return end
	if not CONFIG.Notifications and kind ~= "warn" then return end
	local style = STYLES[kind] or STYLES.info
	duration = duration or 3.5
	notifyOrder += 1

	local slot = Instance.new("Frame")
	slot.Size = UDim2.new(1, 0, 0, 54)
	slot.BackgroundTransparency = 1
	slot.LayoutOrder = notifyOrder
	slot.Parent = Holder

	local card = Instance.new("Frame")
	card.Size = UDim2.fromScale(1, 1)
	card.Position = UDim2.fromScale(1.15, 0)
	card.BackgroundColor3 = Color3.fromRGB(18, 19, 24)
	card.BackgroundTransparency = 0.04
	card.ClipsDescendants = true
	card.Parent = slot
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(40, 44, 56)
	stroke.Thickness = 1
	stroke.Parent = card

	local accent = Instance.new("Frame")
	accent.Position = UDim2.fromOffset(0, 10)
	accent.Size = UDim2.new(0, 3, 1, -20)
	accent.BackgroundColor3 = style[2]
	accent.BorderSizePixel = 0
	accent.Parent = card
	Instance.new("UICorner", accent).CornerRadius = UDim.new(1, 0)

	local function makeLabel(content, y, height, size, color, font)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(14, y)
		label.Size = UDim2.new(1, -24, 0, height)
		label.Text = content
		label.TextSize = size
		label.TextColor3 = color
		label.Font = font
		label.TextWrapped = true
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = card
	end

	makeLabel(style[1], 7, 14, 11, style[2], Enum.Font.GothamBold)
	makeLabel(message, 22, 26, 12, Color3.fromRGB(235, 238, 245), Enum.Font.GothamMedium)

	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, 2)
	bar.BackgroundColor3 = style[2]
	bar.BackgroundTransparency = 0.25
	bar.BorderSizePixel = 0
	bar.Parent = card

	TweenService:Create(card, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(bar, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 2) }):Play()
	task.delay(duration, function()
		if not card.Parent or not scriptAlive then return end
		local out = TweenService:Create(card, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(1.15, 0) })
		out:Play()
		out.Completed:Wait()
		if slot.Parent then slot:Destroy() end
	end)
end

local lastNotifyByKey = {}
local function NotifyEvery(key, cooldown, kind, message, duration)
	if os.clock() - (lastNotifyByKey[key] or 0) < cooldown then return end
	lastNotifyByKey[key] = os.clock()
	Notify(kind, message, duration)
end

-- ================= HELPERS =================
local function Fmt(n)
	return (tostring(math.floor(tonumber(n) or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function GetValue(name, default)
	local v = LocalPlayer:FindFirstChild(name)
	return v and v.Value or default
end

local function GetBeli()
	local data = LocalPlayer:FindFirstChild("Data")
	local second = data and data:FindFirstChild("SecondData")
	local beli = second and second:FindFirstChild("Beli")
	return beli and beli.Value or 0
end

local function GetRoot()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	return char:FindFirstChild("HumanoidRootPart"), char, hum
end

local function GetTools()
	local tools = {}
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	for _, container in ipairs({ LocalPlayer.Character, backpack }) do
		if container then
			for _, tool in ipairs(container:GetChildren()) do
				if tool:IsA("Tool") then table.insert(tools, tool) end
			end
		end
	end
	return tools
end

local function StopPatrol()
	if patrolTween then
		pcall(function() patrolTween:Cancel() end)
		patrolTween = nil
	end
end

local function StopTeleport()
	if teleTween then
		pcall(function() teleTween:Cancel() end)
		teleTween = nil
	end
end

local function ResetQuest()
	currentQuestKey, startedQuestKey = nil, nil
end

local function StopAutoFarmState()
	CONFIG.AutoFarm = false
	CONFIG.MasteryFarm = false
	currentEnemyName = nil
	ResetQuest()
	StopPatrol()
	StopTeleport()
end

-- ================= REDEEM CODES =================
local function RedeemCodes()
	if codesRunning or not scriptAlive then return end
	local remote = Remotes:FindFirstChild("CODES")
	if not remote then
		Notify("info", "Remote CODES not found", 3)
		return
	end
	codesRunning = true
	Notify("code", "Redeeming codes...", 3)
	task.spawn(function()
		local redeemed = 0
		for _, code in ipairs(CODES) do
			if not CONFIG.AutoCodes or not scriptAlive then break end
			local ok, success, reason = pcall(remote.InvokeServer, remote, "redeemcode", code)
			if ok and success then
				redeemed += 1
				Notify("code", "Redeemed code: " .. code, 3.5)
			elseif ok and reason ~= "ALREADY_REDEEMED" then
				Notify("info", code .. ": " .. tostring(reason), 3)
			end
			task.wait(1.2)
		end
		Notify("code", ("Codes finished (%d new)"):format(redeemed), 4)
		codesRunning = false
	end)
end

-- ================= TELEPORT SYSTEM =================
local function GetPivotPos(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.Position end
	if obj:IsA("Attachment") then return obj.WorldPosition end
	if obj:IsA("Model") then
		local ok, cf = pcall(obj.GetPivot, obj)
		if ok and typeof(cf) == "CFrame" then return cf.Position end
		local primary = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
		if primary then return primary.Position end
	end
	return nil
end

local function GetIslandList()
	local list, seen = {}, {}
	local function addSpot(name, pos, category)
		if typeof(pos) ~= "Vector3" then return end
		local cleanName = tostring(name or "Unknown"):gsub("^%s+", ""):gsub("%s+$", "")
		if cleanName == "" then return end
		local key = string.lower(cleanName) .. "_" .. math.floor(pos.X) .. "_" .. math.floor(pos.Z)
		if seen[key] then return end
		seen[key] = true
		table.insert(list, { Name = cleanName, Position = pos, Category = category or "Map" })
	end
	for _, spot in ipairs(customTeleSpots) do addSpot(spot.Name, spot.Position, "Saved") end
	for _, folderName in ipairs({ "Map", "Islands", "Island", "Locations", "Spawns", "SpawnLocations", "Portals", "NPCs" }) do
		local found = workspace:FindFirstChild(folderName)
		if found then
			for _, child in ipairs(found:GetChildren()) do
				local pos = GetPivotPos(child)
				if pos then addSpot(child.Name, pos, containerName or folderName) end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.Category == "Saved" and b.Category ~= "Saved" then return true end
		if a.Category ~= "Saved" and b.Category == "Saved" then return false end
		return string.lower(a.Name) < string.lower(b.Name)
	end)
	return list
end

local function TeleportToPosition(targetPos, label)
	local root, _, hum = GetRoot()
	if not root or typeof(targetPos) ~= "Vector3" then
		Notify("info", "Character not ready to teleport", 2.5)
		return
	end
	StopPatrol()
	StopTeleport()
	local dest = targetPos + Vector3.new(0, 6, 0)
	local dist = (root.Position - dest).Magnitude
	if CONFIG.TeleSmooth and dist > 15 then
		local duration = math.clamp(dist / math.max(CONFIG.TeleSpeed, 30), 0.15, 6)
		Notify("tele", ("Flying to %s (%.0fm)..."):format(label or "Island", dist / 3), 2.5)
		teleTween = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = CFrame.new(dest) })
		if hum then hum.PlatformStand = false end
		teleTween:Play()
		task.spawn(function()
			local currentTween = teleTween
			if currentTween then currentTween.Completed:Wait() end
			if root and root.Parent then root.AssemblyLinearVelocity = Vector3.zero end
			if teleTween == currentTween then teleTween = nil end
		end)
	else
		root.CFrame = CFrame.new(dest)
		root.AssemblyLinearVelocity = Vector3.zero
		Notify("tele", ("Teleported to %s"):format(label or "Island"), 2.5)
	end
end

-- ================= QUESTS & BOSS DATA =================
local function GetQuestList()
	local list = {}
	local maxLevel = game.PlaceId == FIRST_SEA_PLACE_ID and MAX_LEVEL_FIRST_SEA or math.huge
	for group, quests in pairs(QuestsData) do
		if type(quests) == "table" and group ~= "BartiloQuest" then
			for index, quest in ipairs(quests) do
				if quest.LevelReq and quest.Task and quest.LevelReq <= maxLevel then
					local enemy, count = next(quest.Task)
					table.insert(list, {
						Group = group, Index = index, Enemy = enemy, Count = count,
						LevelReq = quest.LevelReq, IsBoss = count == 1,
					})
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.LevelReq ~= b.LevelReq then return a.LevelReq < b.LevelReq end
		return a.Group < b.Group
	end)
	return list
end

local function GetBossList()
	local bosses = {}
	for _, q in ipairs(GetQuestList()) do
		if q.IsBoss then table.insert(bosses, q) end
	end
	return bosses
end

local function GetBestQuest()
	local level, best = GetValue("Level", 1), nil
	for _, q in ipairs(GetQuestList()) do
		if level >= q.LevelReq and not (CONFIG.IgnoreBossQuests and q.IsBoss) then best = q end
	end
	return best
end

task.spawn(function()
	local questEvent = Remotes:WaitForChild("QuestEvent", 10)
	if questEvent then
		TrackConnection(questEvent.OnClientEvent:Connect(function(action, data)
			if not scriptAlive then return end
			if action == "Start" and data then
				Notify("quest", ("%s: defeat %s x%s"):format(tostring(data.Name), tostring(data.Mob), tostring(data.Need)))
			elseif action == "Complete" then
				Notify("complete", "Reward received!", 4)
			elseif action == "Abandon" then
				Notify("quest", "Quest abandoned", 3)
			end
			if action == "Complete" or action == "Abandon" then startedQuestKey = nil end
		end))
	end
end)

local function StartQuest(quest)
	if not CONFIG.AutoFarm or not scriptAlive then return end
	local key = quest.Group .. ":" .. quest.Index
	if key ~= currentQuestKey then
		currentQuestKey = key
		currentQuestName, currentEnemyName = quest.Group, quest.Enemy
		Notify("farm", ("Target: %s (Lv %d)"):format(quest.Enemy, quest.LevelReq), 3)
	end
	if startedQuestKey == key or os.clock() - lastQuestTry < 2 then return end
	lastQuestTry = os.clock()
	local remote = Remotes:FindFirstChild("QuestRequest")
	if not remote then return end
	task.spawn(function()
		if not CONFIG.AutoFarm or not scriptAlive then return end
		local ok, result = pcall(remote.InvokeServer, remote, "StartQuest", { Table = quest.Group, Number = quest.Index })
		if not CONFIG.AutoFarm or not scriptAlive then return end
		if ok and result == "Accepted" then
			startedQuestKey = key
		elseif ok and result == "LevelTooLow" then
			NotifyEvery("questlow", 10, "info", "Level too low for quest " .. quest.Group, 3)
		end
	end)
end

-- ================= WEAPON & COMBAT =================
local function GetWeaponAttrType(tool)
	local wType = tool:GetAttribute("WeaponType") or tool:GetAttribute("Category") or tool:GetAttribute("Type")
	return type(wType) == "string" and string.lower(wType) or ""
end

local function IsMeleeTool(tool)
	local tip = string.lower(tool.ToolTip or "")
	if tip == "melee" or tip == "fighting style" then return true end
	return GetWeaponAttrType(tool) == "melee"
end

local function IsSwordTool(tool)
	local tip = string.lower(tool.ToolTip or "")
	if tip == "sword" or GetWeaponAttrType(tool) == "sword" then return true end
	return SWORD_SET[string.lower(tool.Name)] == true
end

local function FindMeleeTool()
	local tools = GetTools()
	for _, tool in ipairs(tools) do if IsMeleeTool(tool) then return tool end end
	for _, meleeName in ipairs(MELEE_NAMES) do
		local target = string.lower(meleeName)
		for _, tool in ipairs(tools) do
			if string.find(string.lower(tool.Name), target, 1, true) then return tool end
		end
	end
	for _, tool in ipairs(tools) do
		local tip = string.lower(tool.ToolTip or "")
		local lowerName = string.lower(tool.Name)
		if (tool:FindFirstChild("Handle") or tool:FindFirstChild("SkillSetup")) and not NON_MELEE_TOOLTIPS[tip] and not SWORD_SET[lowerName] and not GUN_SET[lowerName] then
			return tool
		end
	end
	return nil
end

local function FindSwordTool()
	local tools = GetTools()
	for _, tool in ipairs(tools) do if IsSwordTool(tool) then return tool end end
	for _, swordName in ipairs(SWORD_NAMES) do
		local target = string.lower(swordName)
		for _, tool in ipairs(tools) do
			if string.find(string.lower(tool.Name), target, 1, true) then return tool end
		end
	end
	return nil
end

local function EquipTool()
	local _, char, hum = GetRoot()
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if not char or not backpack then return nil end
	if CONFIG.WeaponMode == "AutoMelee" then
		local melee = FindMeleeTool()
		if melee then
			if melee.Parent == backpack then pcall(function() hum:EquipTool(melee) end) end
			return melee
		end
	elseif CONFIG.WeaponMode == "AutoSword" then
		local sword = FindSwordTool()
		if sword then
			if sword.Parent == backpack then pcall(function() hum:EquipTool(sword) end) end
			return sword
		end
	end
	local wanted = string.lower(CONFIG.SelectedWeapon or "Combat")
	for _, container in ipairs({ char, backpack }) do
		for _, tool in ipairs(container:GetChildren()) do
			if tool:IsA("Tool") and string.find(string.lower(tool.Name), wanted, 1, true) then
				if container == backpack then pcall(function() hum:EquipTool(tool) end) end
				return tool
			end
		end
	end
	NotifyEvery("notool", 15, "info", "Weapon not found (" .. tostring(CONFIG.WeaponMode) .. ")", 3)
	return nil
end

local function GetAttackRemotesForTool(tool)
	if not tool then return {} end
	if cachedAttackRemotes[tool.Name] then return cachedAttackRemotes[tool.Name] end
	local found = {}
	local function scan(container)
		if not container then return end
		for _, d in ipairs(container:GetDescendants()) do
			if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
				local n = string.lower(d.Name)
				if string.find(n, "attack", 1, true) or string.find(n, "combat", 1, true) or string.find(n, "swing", 1, true)
					or string.find(n, "slash", 1, true) or string.find(n, "punch", 1, true) or string.find(n, "hit", 1, true)
					or string.find(n, "m1", 1, true) or string.find(n, "shoot", 1, true) or string.find(n, "fire", 1, true) then
					table.insert(found, d)
				end
			end
		end
	end
	scan(tool)
	scan(Remotes)
	cachedAttackRemotes[tool.Name] = found
	return found
end

-- ================= JOIN TEAM (CHỜ GAME LOAD XONG MỚI JOIN) =================
local JoinTeam = { attempts = 0, maxAttempts = 10 }

function JoinTeam.Keyword()
	return CONFIG.Team == "Marines" and "marine" or "pirate"
end

function JoinTeam.CurrentName()
	local team = LocalPlayer.Team
	return team and team.Name or "None"
end

function JoinTeam.IsJoined()
	return string.find(string.lower(JoinTeam.CurrentName()), JoinTeam.Keyword(), 1, true) ~= nil
end

function JoinTeam.IsGameReady()
	if not game:IsLoaded() or not LocalPlayer or not LocalPlayer.Parent then return false end
	if not PlayerGui or not PlayerGui.Parent then return false end
	if not Remotes or not Remotes.Parent then return false end
	if LocalPlayer.Team ~= nil or LocalPlayer.Character ~= nil then return true end
	if Remotes:FindFirstChild("CommF_") ~= nil or JoinTeam.FindButton() ~= nil then return true end
	return false
end

function JoinTeam.TryRemote()
	local teamName = CONFIG.Team
	local commF = Remotes:FindFirstChild("CommF_")
	if commF and commF:IsA("RemoteFunction") then
		task.spawn(function() pcall(commF.InvokeServer, commF, "SetTeam", teamName) end)
	end
	for _, remote in ipairs(Remotes:GetDescendants()) do
		local name = string.lower(remote.Name)
		local isTeamRemote = name == "team" or (string.find(name, "team", 1, true)
			and (string.find(name, "set", 1, true) or string.find(name, "join", 1, true)
				or string.find(name, "choose", 1, true) or string.find(name, "select", 1, true)))
		if isTeamRemote then
			if remote:IsA("RemoteEvent") then
				pcall(remote.FireServer, remote, teamName)
			elseif remote:IsA("RemoteFunction") then
				task.spawn(function() pcall(remote.InvokeServer, remote, teamName) end)
			end
		end
	end
end

local function IsOnScreen(obj)
	local node = obj
	while node and node ~= PlayerGui do
		if node:IsA("GuiObject") and not node.Visible then return false end
		if node:IsA("ScreenGui") and not node.Enabled then return false end
		node = node.Parent
	end
	return true
end

function JoinTeam.FindButton()
	local word = JoinTeam.Keyword()
	for _, obj in ipairs(PlayerGui:GetDescendants()) do
		if obj:IsA("GuiButton") and (not ScreenGui or not obj:IsDescendantOf(ScreenGui)) and IsOnScreen(obj) then
			local name = string.lower(obj.Name)
			local text = obj:IsA("TextButton") and string.lower(obj.Text) or ""
			if name == word or name == word .. "s" or text == word or text == word .. "s" then
				return obj
			end
			local path = string.lower(obj:GetFullName())
			if (string.find(path, "team", 1, true) or string.find(path, "choose", 1, true))
				and string.find(path, word, 1, true) then
				return obj
			end
		end
	end
	return nil
end

local okVIM, VIM = pcall(game.GetService, game, "VirtualInputManager")

function JoinTeam.Click(button)
	if type(firesignal) == "function" then
		pcall(firesignal, button.Activated)
		pcall(firesignal, button.MouseButton1Click)
	elseif type(getconnections) == "function" then
		for _, signal in ipairs({ button.Activated, button.MouseButton1Click }) do
			for _, connection in ipairs(getconnections(signal)) do
				pcall(function() connection:Fire() end)
			end
		end
	elseif okVIM and VIM then
		local center = button.AbsolutePosition + button.AbsoluteSize / 2
		local inset = game:GetService("GuiService"):GetGuiInset()
		pcall(function()
			VIM:SendMouseButtonEvent(center.X, center.Y + inset.Y, 0, true, game, 0)
			task.wait(0.1)
			VIM:SendMouseButtonEvent(center.X, center.Y + inset.Y, 0, false, game, 0)
		end)
	end
end

function JoinTeam.SaveChoice()
	if type(writefile) ~= "function" or type(readfile) ~= "function" or type(isfile) ~= "function" then return end
	pcall(function()
		local data = {}
		if isfile(CONFIG_FILE) then data = HttpService:JSONDecode(readfile(CONFIG_FILE)) end
		data.Team = CONFIG.Team
		writefile(CONFIG_FILE, HttpService:JSONEncode(data))
	end)
end

task.spawn(function()
	task.wait(1)
	while scriptAlive do
		if not JoinTeam.IsGameReady() then
			task.wait(0.5)
		elseif JoinTeam.IsJoined() then
			JoinTeam.attempts = 0
			task.wait(2)
		elseif JoinTeam.attempts < JoinTeam.maxAttempts then
			JoinTeam.attempts += 1
			local ok, err = pcall(function()
				JoinTeam.TryRemote()
				task.wait(1)
				if scriptAlive and not JoinTeam.IsJoined() then
					local button = JoinTeam.FindButton()
					if button then JoinTeam.Click(button) end
				end
			end)
			if not ok then warn("[JoinTeam] " .. tostring(err)) end
			if JoinTeam.attempts == JoinTeam.maxAttempts and not JoinTeam.IsJoined() then
				Notify("info", "Could not join " .. CONFIG.Team .. " - use Dump Team Info in Setting", 8)
			end
			task.wait(2)
		else
			task.wait(2)
		end
	end
end)

-- ================= ANTI-AFK & LEVEL WATCH =================
TrackConnection(LocalPlayer.Idled:Connect(function()
	if not scriptAlive or not CONFIG.AntiAFK or not okVU or not VirtualUser then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end))

TrackConnection(LocalPlayer.CharacterAdded:Connect(function()
	if not scriptAlive then return end
	killAuraOrigin = nil
	startedQuestKey = nil
	StopTeleport()
	Notify("info", "Character respawned", 2)
end))

task.spawn(function()
	local level = LocalPlayer:WaitForChild("Level", 30)
	if not level then return end
	local previous = level.Value
	TrackConnection(level.Changed:Connect(function(value)
		if not scriptAlive then return end
		if value > previous then Notify("level", "You reached level " .. value) end
		previous = value
	end))
end)

-- ================= CLEANUP & MINIMAL UI =================
local oldMenu = PlayerGui:FindFirstChild("AutoFarmMenu")
if oldMenu then oldMenu:Destroy() end

ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "AutoFarmMenu"
ScreenGui.ResetOnSpawn = false
ScreenGui.DisplayOrder = 40
ScreenGui.Parent = PlayerGui

local function CleanupScript()
	scriptAlive = false
	StopPatrol()
	StopTeleport()
	for _, conn in ipairs(connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(connections)
	if ScreenGui and ScreenGui.Parent then pcall(function() ScreenGui:Destroy() end) end
	if NotifyGui and NotifyGui.Parent then pcall(function() NotifyGui:Destroy() end) end
end
ENV._NACheatCleanup = CleanupScript

OpenButton = Instance.new("TextButton")
OpenButton.Size = UDim2.fromOffset(44, 44)
OpenButton.Position = UDim2.fromOffset(20, 100)
OpenButton.Text = "NA"
OpenButton.Parent = ScreenGui

Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 320, 0, 180)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Visible = false
Main.Parent = ScreenGui

local TeamBtn = Instance.new("TextButton")
TeamBtn.Size = UDim2.new(1, -20, 0, 36)
TeamBtn.Position = UDim2.fromOffset(10, 10)
TeamBtn.Text = "Team: " .. CONFIG.Team
TeamBtn.Parent = Main
TeamBtn.MouseButton1Click:Connect(function()
	CONFIG.Team = CONFIG.Team == "Pirates" and "Marines" or "Pirates"
	TeamBtn.Text = "Team: " .. CONFIG.Team
	JoinTeam.attempts = 0
	JoinTeam.SaveChoice()
end)

OpenButton.MouseButton1Click:Connect(function()
	Main.Visible = not Main.Visible
end)

Notify("info", loadedFromDisk and "Loaded saved settings!" or "NA CHEAT Hub loaded!", 4)
