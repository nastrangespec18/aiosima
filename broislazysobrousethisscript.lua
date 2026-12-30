if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")
while not Players.LocalPlayer do
	task.wait()
end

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

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local QuestsData = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Quests"))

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
	-- Autofarm
	AutoFarm = false,
	MasteryFarm = false,
	MasteryHealth = 15, -- % máu quái để chuyển từ melee sang fruit
	MasteryFruitName = "", -- để trống = tự nhận diện
	AutoBoss = false,
	AutoAllBoss = false,
	TakeBossQuest = true,
	SelectedBoss = nil,
	KillAura = false,
	KillAuraRange = 600,
	IgnoreBossQuests = false,
	QuestMode = "Auto",
	ManualQuest = nil,
	-- Weapon & Combat
	WeaponMode = "AutoMelee", -- "AutoMelee" | "AutoSword" | "Custom"
	SelectedWeapon = "Combat",
	HoverHeight = 10,
	BringRadius = 40,
	UpdateDelay = 0.08,
	M1Cooldown = 0.14,
	PatrolSpeed = 0.5,
	-- Stat
	AutoStats = false,
	Stats = { Melee = true, Defense = false, Sword = false, Gun = false, ["Blox Fruit"] = false },
	-- Farm Other
	AutoKenFarm = false,
	HopKen = false,
	HopBoss = false,
	KenFallbackAny = false,
	AutoChest = false,
	ChestDelay = 0.45,
	ChestIgnoreTime = 30,
	-- Teleport
	TeleSmooth = false,
	TeleSpeed = 180,
	-- Setting
	AutoBuso = false,
	AutoKen = false,
	AutoCodes = false,
	AntiAFK = true,
	Team = "Pirates", -- "Pirates" | "Marines" (join team luôn bật)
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

-- Luôn reset các trạng thái Auto Farm khi mới execute để tránh kẹt trạng thái cũ trên mobile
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

-- ================= HOP RESUME (khôi phục trạng thái sau khi đổi server) =================
local HOP_SCRIPT_FILE = "NACheat_Hub.lua" -- lưu script này vào thư mục workspace của executor với đúng tên này
local HOP_RESUME_FILE = "NACheat_Hop_Resume.json"
local hopVisited = {}

local function RestoreAfterHop()
	if type(isfile) ~= "function" or type(readfile) ~= "function" then return false end
	local ok, data = pcall(function()
		if not isfile(HOP_RESUME_FILE) then return nil end
		return HttpService:JSONDecode(readfile(HOP_RESUME_FILE))
	end)
	if not ok or type(data) ~= "table" or type(data.config) ~= "table" then return false end
	-- chỉ khôi phục nếu vừa hop xong (tối đa 3 phút) và đúng game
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
	CONFIG.MasteryFarm = false -- mastery phụ thuộc autofarm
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
	local list = {}
	local seen = {}

	local function addSpot(name, pos, category)
		if typeof(pos) ~= "Vector3" then return end
		local cleanName = tostring(name or "Unknown"):gsub("^%s+", ""):gsub("%s+$", "")
		if cleanName == "" then return end
		local key = string.lower(cleanName) .. "_" .. math.floor(pos.X) .. "_" .. math.floor(pos.Z)
		if seen[key] then return end
		seen[key] = true
		table.insert(list, {
			Name = cleanName,
			Position = pos,
			Category = category or "Map",
		})
	end

	for _, spot in ipairs(customTeleSpots) do
		addSpot(spot.Name, spot.Position, "Saved")
	end

	local candidateContainers = {}
	for _, folderName in ipairs({ "Map", "Islands", "Island", "Locations", "Spawns", "SpawnLocations", "Portals", "NPCs" }) do
		local found = workspace:FindFirstChild(folderName)
		if found then table.insert(candidateContainers, found) end
	end

	for _, container in ipairs(candidateContainers) do
		for _, child in ipairs(container:GetChildren()) do
			local pos = GetPivotPos(child)
			if pos then
				addSpot(child.Name, pos, container.Name)
			end
		end
	end

	if #list == 0 then
		local origin = workspace:FindFirstChild("_WorldOrigin")
		local spawns = origin and origin:FindFirstChild("EnemySpawns")
		if spawns then
			for _, obj in ipairs(spawns:GetDescendants()) do
				if obj:IsA("BasePart") or obj:IsA("Attachment") then
					local pos = obj:IsA("Attachment") and obj.WorldPosition or obj.Position
					addSpot(obj.Name, pos, "Spawn")
				end
			end
		end
	end

	if #list == 0 then
		local excluded = {
			["Enemies"] = true,
			["Chests"] = true,
			["Characters"] = true,
			["Camera"] = true,
			["Terrain"] = true,
		}
		for _, child in ipairs(workspace:GetChildren()) do
			if not excluded[child.Name] and not Players:GetPlayerFromCharacter(child) then
				if child:IsA("Model") or child:IsA("Folder") then
					local pos = GetPivotPos(child)
					if pos and pos.Magnitude > 5 then
						addSpot(child.Name, pos, "World")
					end
				end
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
		teleTween = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
			CFrame = CFrame.new(dest),
		})
		if hum then hum.PlatformStand = false end
		teleTween:Play()
		task.spawn(function()
			local currentTween = teleTween
			if currentTween then
				currentTween.Completed:Wait()
			end
			if root and root.Parent then
				root.AssemblyLinearVelocity = Vector3.zero
			end
			if teleTween == currentTween then
				teleTween = nil
			end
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
		if q.IsBoss then
			table.insert(bosses, q)
		end
	end
	return bosses
end

local function GetBestQuest()
	local level, best = GetValue("Level", 1), nil
	for _, q in ipairs(GetQuestList()) do
		if level >= q.LevelReq and not (CONFIG.IgnoreBossQuests and q.IsBoss) then
			best = q
		end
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
			if action == "Complete" or action == "Abandon" then
				startedQuestKey = nil
			end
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

-- ================= WEAPON SELECTION & NO-CLICK M1 COMBAT =================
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
	for _, tool in ipairs(tools) do
		if IsMeleeTool(tool) then return tool end
	end
	for _, meleeName in ipairs(MELEE_NAMES) do
		local target = string.lower(meleeName)
		for _, tool in ipairs(tools) do
			if string.find(string.lower(tool.Name), target, 1, true) then
				return tool
			end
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
	for _, tool in ipairs(tools) do
		if IsSwordTool(tool) then return tool end
	end
	for _, swordName in ipairs(SWORD_NAMES) do
		local target = string.lower(swordName)
		for _, tool in ipairs(tools) do
			if string.find(string.lower(tool.Name), target, 1, true) then
				return tool
			end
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
	local cached = cachedAttackRemotes[tool.Name]
	if cached then return cached end

	local found = {}
	local function scan(container)
		if not container then return end
		for _, d in ipairs(container:GetDescendants()) do
			if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
				local n = string.lower(d.Name)
				if string.find(n, "attack", 1, true)
					or string.find(n, "combat", 1, true)
					or string.find(n, "swing", 1, true)
					or string.find(n, "slash", 1, true)
					or string.find(n, "punch", 1, true)
					or string.find(n, "hit", 1, true)
					or string.find(n, "m1", 1, true)
					or string.find(n, "shoot", 1, true)
					or string.find(n, "fire", 1, true)
				then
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

-- ================= ENEMY FINDING, MAGNET & NO-CLICK M1 =================
local function IsAliveEnemy(enemy)
	if not enemy or not enemy.Parent then return false end
	if enemy:FindFirstChildOfClass("ForceField") then return false end
	local hum = enemy:FindFirstChildOfClass("Humanoid")
	local part = enemy:FindFirstChild("HumanoidRootPart")
	return hum and part and hum.Health > 0 and hum:GetState() ~= Enum.HumanoidStateType.Dead
end

local function FindEnemy(name, root)
	local enemies = workspace:FindFirstChild("Enemies")
	if not enemies then return nil end
	local best, bestRank, bestDist = nil, math.huge, math.huge
	for _, enemy in ipairs(enemies:GetChildren()) do
		if IsAliveEnemy(enemy) and string.find(enemy.Name, name, 1, true) then
			local part = enemy.HumanoidRootPart
			local rank = enemy.Name == name and 1 or 2
			local dist = (root.Position - part.Position).Magnitude
			if rank < bestRank or (rank == bestRank and dist < bestDist) then
				best, bestRank, bestDist = enemy, rank, dist
			end
		end
	end
	return best
end

local function BringEnemies(enemyName, anchorPos, matchPrefix)
	local folder = workspace:FindFirstChild("Enemies")
	local grouped = {}
	if not folder or CONFIG.BringRadius <= 0 then return grouped end

	for _, enemy in ipairs(folder:GetChildren()) do
		if IsAliveEnemy(enemy) then
			local matched = matchPrefix and string.find(enemy.Name, enemyName, 1, true) or (enemy.Name == enemyName)
			if matched then
				local eRoot = enemy.HumanoidRootPart
				if (eRoot.Position - anchorPos).Magnitude <= CONFIG.BringRadius then
					eRoot.CFrame = CFrame.new(anchorPos)
					eRoot.AssemblyLinearVelocity = Vector3.zero
					eRoot.CanCollide = false
					table.insert(grouped, enemy)
				end
			end
		end
	end
	return grouped
end

local function PerformNoClickM1(tool, groupedEnemies)
	local char = LocalPlayer.Character
	if not tool or not char or tool.Parent ~= char then return end
	if os.clock() - lastM1 < CONFIG.M1Cooldown then return end
	lastM1 = os.clock()

	tool.Enabled = false
	tool.Enabled = true
	pcall(tool.Activate, tool)

	local remotes = GetAttackRemotesForTool(tool)
	for _, r in ipairs(remotes) do
		if r:IsA("RemoteEvent") then
			pcall(r.FireServer, r, groupedEnemies)
			pcall(r.FireServer, r, tool)
		elseif r:IsA("RemoteFunction") then
			pcall(r.InvokeServer, r, groupedEnemies)
		end
	end

	local handle = tool:FindFirstChild("Handle")
	if handle and type(firetouchinterest) == "function" then
		for _, enemy in ipairs(groupedEnemies) do
			local eRoot = enemy and enemy:FindFirstChild("HumanoidRootPart")
			if eRoot then
				pcall(firetouchinterest, handle, eRoot, 0)
				pcall(firetouchinterest, handle, eRoot, 1)
			end
		end
	end
end

local function GetSpawnPosition(name)
	local origin = workspace:FindFirstChild("_WorldOrigin")
	local spawns = origin and origin:FindFirstChild("EnemySpawns")
	if not spawns then return nil end
	local fallback
	for _, obj in ipairs(spawns:GetDescendants()) do
		if obj:IsA("BasePart") or obj:IsA("Attachment") then
			local pos = obj:IsA("Attachment") and obj.WorldPosition or obj.Position
			if obj.Name == name then return pos end
			if string.find(string.lower(obj.Name), string.lower(name), 1, true) then fallback = pos end
		end
	end
	return fallback
end

local function Patrol(root, enemyName)
	if not CONFIG.AutoFarm and not CONFIG.AutoBoss and not CONFIG.AutoKenFarm then
		StopPatrol()
		return
	end
	if patrolTween and patrolTween.PlaybackState == Enum.PlaybackState.Playing then return end
	NotifyEvery("patrol", 20, "farm", "Searching for " .. enemyName .. "...", 3)
	local center = GetSpawnPosition(enemyName) or root.Position
	patrolAngle = (patrolAngle + 1.5) % (math.pi * 2)
	local offset = Vector3.new(math.cos(patrolAngle) * 15, 8, math.sin(patrolAngle) * 15)
	patrolTween = TweenService:Create(root, TweenInfo.new(CONFIG.PatrolSpeed, Enum.EasingStyle.Linear), { CFrame = CFrame.new(center + offset) })
	patrolTween:Play()
end

local function EngageTarget(root, target, tool, matchPrefix)
	local targetRoot = target.HumanoidRootPart
	local distStuds = math.clamp(tonumber(CONFIG.HoverHeight) or 10, 1, 20)
	local hoverPos = targetRoot.Position + Vector3.new(0, distStuds, 0)
	root.CFrame = CFrame.new(hoverPos) * CFrame.Angles(-math.pi / 2, 0, 0)
	root.AssemblyLinearVelocity = Vector3.zero

	local grouped = BringEnemies(target.Name, targetRoot.Position, matchPrefix)
	if #grouped == 0 then
		table.insert(grouped, target)
	end

	local activeTool = tool or EquipTool()
	PerformNoClickM1(activeTool, grouped)
end

-- ================= FARM MASTERY FRUIT =================
local Mastery = {
	Keys = { "Z", "X", "C", "V" },
	ScanInterval = 2, -- quét cooldown mỗi 2 giây
	CastGap = 0.6, -- nghỉ giữa 2 chiêu để animation kịp chạy
	ForceRetry = 30, -- phòng khi đọc nhầm cooldown: quá 30s vẫn bấm thử
	activeUntil = 0,
	tool = nil,
	target = nil,
	lastPress = {},
	phase = "Off",
	skills = "-",
}

local okVIM, VIM = pcall(game.GetService, game, "VirtualInputManager")

function Mastery.HealthPercent(enemy)
	local hum = enemy:FindFirstChildOfClass("Humanoid")
	if not hum or hum.MaxHealth <= 0 then return 100 end
	return hum.Health / hum.MaxHealth * 100
end

function Mastery.FindFruitTool()
	local tools = GetTools()
	local wanted = string.lower(CONFIG.MasteryFruitName or "")
	if wanted ~= "" then
		for _, tool in ipairs(tools) do
			if string.find(string.lower(tool.Name), wanted, 1, true) then return tool end
		end
		return nil
	end
	for _, tool in ipairs(tools) do
		local tip = string.lower(tool.ToolTip or "")
		local wType = GetWeaponAttrType(tool)
		if string.find(tip, "fruit", 1, true) or string.find(wType, "fruit", 1, true) then
			return tool
		end
	end
	return nil
end

function Mastery.Equip(tool)
	local _, char, hum = GetRoot()
	if not tool or not char or not hum then return end
	if tool.Parent ~= char then pcall(hum.EquipTool, hum, tool) end
end

function Mastery.Engage(root, target)
	local anchor = target.HumanoidRootPart.Position
	local grouped = BringEnemies(target.Name, anchor, true)
	if #grouped == 0 then table.insert(grouped, target) end

	-- con ít máu nhất quyết định giai đoạn, tránh để melee đánh chết nó
	local focus, lowest = target, Mastery.HealthPercent(target)
	for _, enemy in ipairs(grouped) do
		local pct = Mastery.HealthPercent(enemy)
		if pct < lowest then focus, lowest = enemy, pct end
	end

	local height = math.clamp(tonumber(CONFIG.HoverHeight) or 10, 1, 20)
	root.CFrame = CFrame.new(focus.HumanoidRootPart.Position + Vector3.new(0, height, 0)) * CFrame.Angles(-math.pi / 2, 0, 0)
	root.AssemblyLinearVelocity = Vector3.zero

	if lowest <= CONFIG.MasteryHealth then
		local fruit = Mastery.FindFruitTool()
		if fruit then
			Mastery.Equip(fruit)
			Mastery.tool, Mastery.target = fruit, focus
			Mastery.activeUntil = os.clock() + 0.5
			Mastery.phase = ("Fruit (%.0f%%)"):format(lowest)
			return
		end
		NotifyEvery("nofruit", 10, "info", "Fruit tool not found - using melee", 3)
	end

	Mastery.activeUntil = 0
	Mastery.phase = ("Melee (%.0f%%)"):format(lowest)
	local melee = FindMeleeTool()
	if melee then
		Mastery.Equip(melee)
		PerformNoClickM1(melee, grouped)
	else
		NotifyEvery("nomelee", 10, "info", "Melee tool not found", 3)
	end
end

function Mastery.IsActive()
	local tool, target = Mastery.tool, Mastery.target
	return scriptAlive and CONFIG.AutoFarm and CONFIG.MasteryFarm
		and os.clock() < Mastery.activeUntil
		and tool ~= nil and tool.Parent == LocalPlayer.Character
		and target ~= nil and IsAliveEnemy(target)
end

-- "ready" | "cooldown" | "unknown"
function Mastery.ReadState(frame)
	if not frame then return "unknown" end
	local found = false
	for _, obj in ipairs(frame:GetDescendants()) do
		local name = string.lower(obj.Name)
		if obj:IsA("GuiObject") and (string.find(name, "cooldown", 1, true) or name == "cd") then
			found = true
			if obj.Visible then
				if obj:IsA("TextLabel") or obj:IsA("TextButton") then
					local n = tonumber(string.match(obj.Text, "%d+%.?%d*"))
					if n and n > 0 then return "cooldown" end
				end
				local painted = obj.BackgroundTransparency < 1 or obj:IsA("ImageLabel")
				if painted and obj.Size.X.Scale > 0.01 and obj.Size.Y.Scale > 0.01 then
					return "cooldown"
				end
			end
		end
	end
	return found and "ready" or "unknown"
end

function Mastery.ScanSkills(toolName)
	local frames, scores = {}, {}
	for _, obj in ipairs(PlayerGui:GetDescendants()) do
		if obj:IsA("GuiObject") and table.find(Mastery.Keys, obj.Name) and not obj:IsDescendantOf(ScreenGui) then
			local score, node = 0, obj.Parent
			while node and node ~= PlayerGui do
				if node.Name == toolName then
					score = 2
				elseif string.find(string.lower(node.Name), "skill", 1, true) then
					score = math.max(score, 1)
				end
				node = node.Parent
			end
			if score > (scores[obj.Name] or 0) then
				frames[obj.Name], scores[obj.Name] = obj, score
			end
		end
	end

	local states = {}
	for _, key in ipairs(Mastery.Keys) do
		states[key] = Mastery.ReadState(frames[key])
	end
	return states
end

function Mastery.Aim(target)
	local camera = workspace.CurrentCamera
	local part = target and target:FindFirstChild("HumanoidRootPart")
	if not (camera and part and okVIM and VIM) then return end
	local pos, onScreen = camera:WorldToViewportPoint(part.Position)
	if onScreen then pcall(function() VIM:SendMouseMoveEvent(pos.X, pos.Y, game) end) end
end

function Mastery.Press(key)
	if UserInputService:GetFocusedTextBox() then return false end
	if okVIM and VIM then
		local ok = pcall(function()
			VIM:SendKeyEvent(true, Enum.KeyCode[key], false, game)
			task.wait(0.15)
			VIM:SendKeyEvent(false, Enum.KeyCode[key], false, game)
		end)
		if ok then return true end
	end
	if type(keypress) == "function" and type(keyrelease) == "function" then
		local ok = pcall(function()
			keypress(string.byte(key))
			task.wait(0.15)
			keyrelease(string.byte(key))
		end)
		return ok
	end
	NotifyEvery("nokey", 20, "info", "Executor cannot simulate key presses", 4)
	return false
end

function Mastery.CastCycle()
	local states = Mastery.ScanSkills(Mastery.tool.Name)
	local text = {}
	for _, key in ipairs(Mastery.Keys) do
		local mark = states[key] == "ready" and "OK" or states[key] == "cooldown" and "CD" or "?"
		table.insert(text, key .. ":" .. mark)
	end
	Mastery.skills = table.concat(text, "  ")

	for _, key in ipairs(Mastery.Keys) do
		if not Mastery.IsActive() then break end
		local stale = os.clock() - (Mastery.lastPress[key] or 0) > Mastery.ForceRetry
		if states[key] ~= "cooldown" or stale then
			Mastery.Aim(Mastery.target)
			if Mastery.Press(key) then Mastery.lastPress[key] = os.clock() end
			task.wait(Mastery.CastGap)
		end
	end
end

-- Gửi file này lại nếu dò cooldown bị sai
function Mastery.Dump()
	local lines = {}
	for _, tool in ipairs(GetTools()) do
		table.insert(lines, ("TOOL %s | tooltip=%s | type=%s"):format(tool.Name, tool.ToolTip, GetWeaponAttrType(tool)))
	end
	local fruit = Mastery.FindFruitTool()
	if fruit then
		for _, d in ipairs(fruit:GetDescendants()) do
			table.insert(lines, ("IN_FRUIT %s | %s"):format(d:GetFullName(), d.ClassName))
		end
	end
	for _, obj in ipairs(PlayerGui:GetDescendants()) do
		local path = string.lower(obj:GetFullName())
		if obj:IsA("GuiObject") and not obj:IsDescendantOf(ScreenGui)
			and (string.find(path, "skill", 1, true) or string.find(path, "cooldown", 1, true) or table.find(Mastery.Keys, obj.Name)) then
			local extra = (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Text or ""
			table.insert(lines, ("GUI %s | %s | visible=%s | size=%s | text=%s"):format(obj:GetFullName(), obj.ClassName, tostring(obj.Visible), tostring(obj.Size), extra))
		end
		if #lines >= 600 then break end
	end
	local dump = table.concat(lines, "\n")
	local saved = type(writefile) == "function" and pcall(writefile, "NA_skill_dump.txt", dump)
	local copied = type(setclipboard) == "function" and pcall(setclipboard, dump)
	print(dump)
	Notify("info", saved and "Saved NA_skill_dump.txt" or copied and "Skill info copied" or "Skill info printed to console", 4)
end

task.spawn(function()
	while scriptAlive do
		if Mastery.IsActive() then
			local started = os.clock()
			local ok, err = pcall(Mastery.CastCycle)
			if not ok then warn("[Mastery] " .. tostring(err)) end
			while Mastery.IsActive() and os.clock() - started < Mastery.ScanInterval do
				task.wait(0.1)
			end
		end
		task.wait(0.1)
	end
end)

local function FarmLevel(root)
	if not CONFIG.AutoFarm then return end
	local quest = CONFIG.QuestMode == "Manual" and CONFIG.ManualQuest or GetBestQuest()
	if not quest then return end
	StartQuest(quest)
	if not CONFIG.AutoFarm then return end
	-- khi farm mastery, Mastery.Engage tự quản lý vũ khí
	local tool = not CONFIG.MasteryFarm and EquipTool() or nil

	local target = FindEnemy(quest.Enemy, root)
	if not target then
		Patrol(root, quest.Enemy)
		return
	end
	StopPatrol()
	if CONFIG.MasteryFarm then
		Mastery.Engage(root, target)
	else
		EngageTarget(root, target, tool, true)
	end
end

local function FarmBoss(root)
	if not CONFIG.SelectedBoss then
		NotifyEvery("noboss_sel", 15, "boss", "Select a boss in Autofarm -> Boss Farm", 3)
		return
	end

	local bossQuest = nil
	for _, q in ipairs(GetBossList()) do
		if q.Enemy == CONFIG.SelectedBoss then
			bossQuest = q
			break
		end
	end

	if bossQuest and CONFIG.TakeBossQuest and GetValue("Level", 1) >= bossQuest.LevelReq then
		StartQuest(bossQuest)
	else
		currentEnemyName = CONFIG.SelectedBoss
	end

	local target = FindEnemy(CONFIG.SelectedBoss, root)
	if not target then
		local spawnPos = GetSpawnPosition(CONFIG.SelectedBoss)
		if spawnPos then
			StopPatrol()
			root.CFrame = CFrame.new(spawnPos + Vector3.new(0, 25, 0))
			root.AssemblyLinearVelocity = Vector3.zero
		else
			Patrol(root, CONFIG.SelectedBoss)
		end
		NotifyEvery("waitboss", 15, "boss", "Waiting for boss: " .. CONFIG.SelectedBoss, 3)
		return
	end

	StopPatrol()
	EngageTarget(root, target, EquipTool(), true)
end

-- ================= SERVER HOP =================
local Hop = {
	busy = false,
	status = "Idle",
	startedAt = os.clock(),
	checkedBosses = {},
	scanning = nil,
}

function Hop.Wanted()
	return scriptAlive and ((CONFIG.AutoKenFarm and CONFIG.HopKen) or (CONFIG.AutoAllBoss and CONFIG.HopBoss))
end

function Hop.Clear()
	if type(delfile) == "function" and type(isfile) == "function" then
		pcall(function()
			if isfile(HOP_RESUME_FILE) then delfile(HOP_RESUME_FILE) end
		end)
	elseif type(writefile) == "function" then
		pcall(writefile, HOP_RESUME_FILE, "{}")
	end
end

function Hop.SaveResume()
	if type(writefile) ~= "function" then return end
	pcall(function()
		writefile(HOP_RESUME_FILE, HttpService:JSONEncode({
			time = os.time(),
			placeId = game.PlaceId,
			visited = hopVisited,
			config = CONFIG,
		}))
	end)
end

function Hop.QueueFunction()
	return (type(queue_on_teleport) == "function" and queue_on_teleport)
		or (type(syn) == "table" and syn.queue_on_teleport)
		or (type(fluxus) == "table" and fluxus.queue_on_teleport)
		or nil
end

function Hop.CheckSetup()
	local hasFile = type(isfile) == "function" and isfile(HOP_SCRIPT_FILE)
	if not (Hop.QueueFunction() and hasFile) then
		Notify("info", "To auto-run after hop: save script as workspace/" .. HOP_SCRIPT_FILE .. " or use autoexec", 8)
	end
end

function Hop.Queue()
	local queue = Hop.QueueFunction()
	if not queue or ENV._NACheatQueued then return end
	local code = ([[
		repeat task.wait() until game:IsLoaded()
		task.wait(5)
		local env = (type(getgenv) == "function" and getgenv()) or shared
		if not env._NACheatStarted and type(isfile) == "function" and isfile("%s") then
			loadstring(readfile("%s"))()
		end
	]]):format(HOP_SCRIPT_FILE, HOP_SCRIPT_FILE)
	ENV._NACheatQueued = pcall(queue, code)
end

function Hop.FindServer()
	local cursor = ""
	for _ = 1, 3 do
		local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
			.. "/servers/Public?sortOrder=Asc&limit=100&excludeFullGames=true"
		if cursor ~= "" then url = url .. "&cursor=" .. cursor end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(game:HttpGet(url))
		end)
		if not ok or type(data) ~= "table" or type(data.data) ~= "table" then return nil end

		local candidates = {}
		for _, server in ipairs(data.data) do
			if server.id ~= game.JobId and not table.find(hopVisited, server.id)
				and (server.playing or 0) < (server.maxPlayers or 0) then
				table.insert(candidates, server.id)
			end
		end
		if #candidates > 0 then return candidates[math.random(#candidates)] end
		if type(data.nextPageCursor) ~= "string" then break end
		cursor = data.nextPageCursor
	end
	table.clear(hopVisited) -- đã đi hết, cho phép quay lại server cũ
	return nil
end

function Hop.Request(reason)
	if Hop.busy or not Hop.Wanted() then return end
	Hop.busy = true
	Notify("tele", reason .. " - hopping server...", 4)

	task.spawn(function()
		if not table.find(hopVisited, game.JobId) then table.insert(hopVisited, game.JobId) end
		while #hopVisited > 30 do table.remove(hopVisited, 1) end
		Hop.Queue()

		local failures = 0
		-- thử đến khi rời được server, hoặc người dùng tắt hop
		while Hop.Wanted() do
			Hop.status = "Finding server..."
			local serverId = Hop.FindServer()
			if not Hop.Wanted() then break end
			Hop.SaveResume()

			local ok
			if serverId then
				Hop.status = "Joining..."
				table.insert(hopVisited, serverId)
				ok = pcall(function()
					TeleportService:TeleportToPlaceInstance(game.PlaceId, serverId, LocalPlayer)
				end)
			elseif failures >= 2 then
				Hop.status = "Joining random server..."
				ok = pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
			end
			failures += 1
			task.wait(ok and 10 or 5) -- nghỉ để tránh bị giới hạn request
		end

		Hop.busy = false
		Hop.status = "Idle"
		if scriptAlive then Hop.Clear() end -- người dùng tắt hop
	end)
end

function Hop.ResetBosses()
	table.clear(Hop.checkedBosses)
	Hop.scanning = nil
end

-- Hop khi mọi điểm spawn boss đã được ghé mà không còn boss nào
function Hop.CheckBosses(bosses)
	if not CONFIG.HopBoss or os.clock() - Hop.startedAt < 10 then return end
	local enemies = workspace:FindFirstChild("Enemies")
	if not enemies then return end

	for _, enemy in ipairs(enemies:GetChildren()) do
		local hum = enemy:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			for _, boss in ipairs(bosses) do
				if string.find(enemy.Name, boss.Enemy, 1, true) then return end
			end
		end
	end

	local visitable = 0
	for _, boss in ipairs(bosses) do
		if GetSpawnPosition(boss.Enemy) then
			visitable += 1
			if not Hop.checkedBosses[boss.Enemy] then return end
		end
	end
	if visitable > 0 then Hop.Request("No bosses left") end
end

-- Hop khi hết điểm né
task.spawn(function()
	local seenDodges, zeroCount = false, 0
	while scriptAlive do
		local maxDodges = GetValue("InstinctMaxDodges", 0)
		local dodges = GetValue("InstinctDodges", 0)
		if maxDodges > 0 and dodges > 0 then
			seenDodges, zeroCount = true, 0
		elseif CONFIG.AutoKenFarm and CONFIG.HopKen and maxDodges > 0
			-- mới vào server: chờ 15s cho dữ liệu load xong trước khi tin số 0
			and (seenDodges or os.clock() - Hop.startedAt > 15) then
			zeroCount += 1
			if zeroCount >= 2 then Hop.Request("No dodges left") end
		else
			zeroCount = 0
		end
		task.wait(0.5)
	end
end)

local allBossTarget, scanIndex, lastScan = nil, 0, 0

local function FarmAllBosses(root)
	local bosses = GetBossList()
	if #bosses == 0 then return end

	if not (allBossTarget and IsAliveEnemy(allBossTarget)) then
		allBossTarget = nil
		for _, boss in ipairs(bosses) do
			allBossTarget = FindEnemy(boss.Enemy, root)
			if allBossTarget then
				Hop.checkedBosses[boss.Enemy] = true -- đã tìm thấy, giết xong là tính
				Hop.scanning = nil
				Notify("boss", "Attacking: " .. boss.Enemy, 3)
				break
			end
		end
	end

	if allBossTarget then
		currentEnemyName = allBossTarget.Name
		StopPatrol()
		EngageTarget(root, allBossTarget, EquipTool(), false)
		return
	end

	-- No boss loaded: visit each boss spawn for 3s so it can stream in
	if os.clock() - lastScan < 3 then
		root.AssemblyLinearVelocity = Vector3.zero
		return
	end
	-- đã đứng đủ 3s ở điểm spawn trước mà không thấy boss
	if Hop.scanning then
		Hop.checkedBosses[Hop.scanning] = true
		Hop.scanning = nil
	end
	Hop.CheckBosses(bosses)
	lastScan = os.clock()
	for _ = 1, #bosses do
		scanIndex = scanIndex % #bosses + 1
		local name = bosses[scanIndex].Enemy
		local spawnPos = GetSpawnPosition(name)
		if spawnPos then
			Hop.scanning = name
			currentEnemyName = name
			StopPatrol()
			root.CFrame = CFrame.new(spawnPos + Vector3.new(0, 25, 0))
			root.AssemblyLinearVelocity = Vector3.zero
			return
		end
	end
end

local function KillAura(root)
	if not killAuraOrigin then killAuraOrigin = root.Position end
	local enemies = workspace:FindFirstChild("Enemies")
	if not enemies then return end

	local best, bestDist = nil, math.huge
	for _, enemy in ipairs(enemies:GetChildren()) do
		if IsAliveEnemy(enemy) then
			local part = enemy.HumanoidRootPart
			if (part.Position - killAuraOrigin).Magnitude <= CONFIG.KillAuraRange then
				local dist = (root.Position - part.Position).Magnitude
				if dist < bestDist then
					best, bestDist = enemy, dist
				end
			end
		end
	end

	if not best then
		NotifyEvery("killaura_wait", 15, "farm", "Kill Aura: waiting for nearby mobs", 3)
		return
	end

	StopPatrol()
	currentEnemyName = best.Name
	EngageTarget(root, best, EquipTool(), false)
end

-- ================= STAT =================
local function AutoStats()
	if os.clock() - lastStats < 2 then return end
	lastStats = os.clock()
	local points = GetValue("AvailablePoints", 0)
	if points <= 0 then return end

	local level = GetValue("Level", 1)
	local maxStat = math.max(750, level)
	local selected = {}
	for _, stat in ipairs(STATS) do
		if CONFIG.Stats[stat.Key] and GetValue(stat.Key, 1) < maxStat then
			table.insert(selected, stat)
		end
	end
	if #selected == 0 then
		NotifyEvery("nostat", 30, "stats", "No stat selected (or already maxed)", 3)
		return
	end

	local remote = Remotes:FindFirstChild("RequestAddStat")
	if not remote then return end
	local share = math.floor(points / #selected)
	local extra = points % #selected
	for i, stat in ipairs(selected) do
		local amount = share + (i <= extra and 1 or 0)
		if amount > 0 then
			pcall(remote.FireServer, remote, stat.Key, amount)
			Notify("stats", ("+%d points into %s"):format(amount, stat.Label), 2.5)
		end
	end
end

-- ================= FARM OTHER (OBSERVATION, CHEST) =================
local function EnsureBuso()
	if os.clock() - lastBuso < 1.5 then return end
	local has = LocalPlayer:FindFirstChild("HasBuso")
	if not (has and has.Value) then return end
	local buso = LocalPlayer:FindFirstChild("Buso")
	if buso and buso.Value then return end
	if not GetRoot() then return end
	lastBuso = os.clock()
	local remote = Remotes:FindFirstChild("EquipBuso")
	if remote then pcall(remote.FireServer, remote) end
end

task.spawn(function()
	local remote = Remotes:WaitForChild("DisableKen", 10)
	if remote then
		TrackConnection(remote.OnClientEvent:Connect(function(seconds)
			if not scriptAlive then return end
			seconds = tonumber(seconds) or 5
			kenPausedUntil = os.clock() + seconds + 0.5
			if seconds > 0 then Notify("ken", ("Ken depleted! Waiting %ds"):format(math.ceil(seconds)), 3) end
		end))
	end
end)

local function EnsureKen()
	if os.clock() < kenPausedUntil or os.clock() - lastKen < 1.2 then return end
	if LocalPlayer:GetAttribute("KenUnlocked") ~= true then return end
	if LocalPlayer:GetAttribute("KenActive") == true then return end
	if LocalPlayer:GetAttribute("KenRaidDisabled") == true then
		NotifyEvery("kenraid", 30, "ken", "Ken disabled inside raid", 3)
		return
	end
	if not GetRoot() then return end
	lastKen = os.clock()
	local remote = Remotes:FindFirstChild("CommE")
	if remote then pcall(remote.FireServer, remote, "Ken", true) end
end

local function HasHakiEnhancement(enemy)
	if not enemy then return false end
	for _, key in ipairs(HAKI_MARKERS) do
		if enemy:GetAttribute(key) == true then return true end
	end
	for _, obj in ipairs(enemy:GetDescendants()) do
		for _, key in ipairs(HAKI_MARKERS) do
			if obj.Name == key then
				if obj:IsA("BoolValue") then
					if obj.Value == true then return true end
				else
					return true
				end
			end
		end
	end
	local darkLimbs = 0
	for _, limbName in ipairs({ "Right Arm", "Left Arm", "RightHand", "LeftHand", "RightLowerArm", "LeftLowerArm" }) do
		local limb = enemy:FindFirstChild(limbName)
		if limb and limb:IsA("BasePart") then
			local c = limb.Color
			local hakiMat = limb.Material == Enum.Material.Metal or limb.Material == Enum.Material.Neon or limb.Material == Enum.Material.ForceField
			if hakiMat and c.R < 0.16 and c.G < 0.16 and c.B < 0.16 then
				darkLimbs += 1
			end
		end
	end
	return darkLimbs >= 2
end

local function FindKenTarget(root)
	local enemies = workspace:FindFirstChild("Enemies")
	if not enemies then return nil end
	local bestHaki, bestHakiDist = nil, math.huge
	local bestAny, bestAnyDist = nil, math.huge

	for _, enemy in ipairs(enemies:GetChildren()) do
		if IsAliveEnemy(enemy) then
			local dist = (root.Position - enemy.HumanoidRootPart.Position).Magnitude
			if HasHakiEnhancement(enemy) then
				if dist < bestHakiDist then bestHaki, bestHakiDist = enemy, dist end
			elseif CONFIG.KenFallbackAny and dist < bestAnyDist then
				bestAny, bestAnyDist = enemy, dist
			end
		end
	end
	return bestHaki or bestAny
end

local function AutoKenFarm(root)
	if LocalPlayer:GetAttribute("KenUnlocked") ~= true then
		NotifyEvery("kenlock", 30, "ken", "Observation (Ken) is not unlocked yet", 3)
		return false
	end

	EnsureKen()

	local target = FindKenTarget(root)
	if not target then
		NotifyEvery("nokennpc", 15, "ken", "No NPC with Haki Enhancement found", 3)
		return true
	end

	StopPatrol()
	local targetRoot = target.HumanoidRootPart
	local maxDodges = GetValue("InstinctMaxDodges", 0)
	local dodges = GetValue("InstinctDodges", 0)
	local outOfDodges = maxDodges > 0 and dodges <= 0
	local kenReady = LocalPlayer:GetAttribute("KenActive") == true and os.clock() >= kenPausedUntil and not outOfDodges

	if not kenReady then
		local waitPos = targetRoot.Position + Vector3.new(0, 45, 0.8)
		root.CFrame = CFrame.lookAt(waitPos, targetRoot.Position)
	else
		local frontPos = targetRoot.Position + targetRoot.CFrame.LookVector * 3.2 + Vector3.new(0, 0.5, 0)
		root.CFrame = CFrame.lookAt(frontPos, targetRoot.Position)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- Chest Farm
local chestTarget, chestArrived, chestCount = nil, 0, 0
local chestVisited = setmetatable({}, { __mode = "k" })

local function FindChest(root)
	local folder = workspace:FindFirstChild("Chests")
	if not folder then return nil end
	local best, bestDist = nil, math.huge
	for _, part in ipairs(folder:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 and (chestVisited[part] or 0) <= os.clock() then
			local dist = (root.Position - part.Position).Magnitude
			if dist < bestDist then best, bestDist = part, dist end
		end
	end
	return best
end

local function AutoChest(root)
	if chestTarget and (not chestTarget:IsDescendantOf(workspace) or os.clock() - chestArrived >= CONFIG.ChestDelay) then
		chestVisited[chestTarget] = os.clock() + CONFIG.ChestIgnoreTime
		chestTarget = nil
	end
	if not chestTarget then
		chestTarget = FindChest(root)
		if not chestTarget then
			NotifyEvery("nochest", 30, "chest", "No chests available right now", 3)
			return false
		end
		chestArrived = os.clock()
		chestCount += 1
		NotifyEvery("chest", 4, "chest", "Chests collected: " .. chestCount, 2)
	end
	StopPatrol()
	root.CFrame = chestTarget.CFrame + Vector3.new(0, 1, 0)
	root.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- ================= EVENTS & ANTI-AFK =================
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

-- ================= JOIN TEAM (LUÔN BẬT) =================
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

-- nút chọn phe: tên/chữ là Pirate(s)/Marine(s), hoặc nằm trong khung chọn team
function JoinTeam.FindButton()
	local word = JoinTeam.Keyword()
	for _, obj in ipairs(PlayerGui:GetDescendants()) do
		if obj:IsA("GuiButton") and not obj:IsDescendantOf(ScreenGui) and IsOnScreen(obj) then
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

function JoinTeam.Dump()
	local lines = { "Current team: " .. JoinTeam.CurrentName() }
	for _, team in ipairs(game:GetService("Teams"):GetTeams()) do
		table.insert(lines, "TEAM " .. team.Name)
	end
	for _, remote in ipairs(Remotes:GetDescendants()) do
		table.insert(lines, ("REMOTE %s | %s"):format(remote:GetFullName(), remote.ClassName))
	end
	for _, obj in ipairs(PlayerGui:GetDescendants()) do
		if obj:IsA("GuiButton") and not obj:IsDescendantOf(ScreenGui) and IsOnScreen(obj) then
			local text = obj:IsA("TextButton") and obj.Text or ""
			table.insert(lines, ("BUTTON %s | text=%s"):format(obj:GetFullName(), text))
		end
		if #lines >= 600 then break end
	end
	local dump = table.concat(lines, "\n")
	local saved = type(writefile) == "function" and pcall(writefile, "NA_team_dump.txt", dump)
	local copied = type(setclipboard) == "function" and pcall(setclipboard, dump)
	print(dump)
	Notify("info", saved and "Saved NA_team_dump.txt" or copied and "Team info copied" or "Team info printed to console", 4)
end

-- chỉ lưu riêng lựa chọn phe, không đụng các cài đặt khác đã lưu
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
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	while scriptAlive and not Players.LocalPlayer do
		task.wait(0.2)
	end
	-- Chờ remote CommF_ hoặc nút chọn team xuất hiện trước khi bắt đầu join
	while scriptAlive and not JoinTeam.IsJoined() and not Remotes:FindFirstChild("CommF_") and not JoinTeam.FindButton() do
		task.wait(0.5)
	end

	task.wait(1)
	while scriptAlive do
		if JoinTeam.IsJoined() then
			JoinTeam.attempts = 0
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
		end
		task.wait(2)
	end
end)

-- ================= MAIN LOOP =================
TrackConnection(RunService.Heartbeat:Connect(function()
	if not scriptAlive then return end
	local now = os.clock()
	if now - lastUpdate < CONFIG.UpdateDelay then return end
	lastUpdate = now

	if CONFIG.AutoStats then AutoStats() end
	if CONFIG.AutoBuso then EnsureBuso() end
	if CONFIG.AutoKen and not CONFIG.AutoKenFarm then
		EnsureKen()
	end

	local root = GetRoot()
	if not root then return end
	if CONFIG.AutoKenFarm and AutoKenFarm(root) then return end
	if CONFIG.AutoChest and AutoChest(root) then return end
	if CONFIG.KillAura then
		KillAura(root)
		return
	end
	if CONFIG.AutoAllBoss then
		FarmAllBosses(root)
		return
	end
	if CONFIG.AutoBoss then
		FarmBoss(root)
		return
	end
	if CONFIG.AutoFarm then
		FarmLevel(root)
	else
		StopPatrol()
	end
end))

-- ================= MODERN MINIMALIST INTERFACE =================
local THEME = {
	Bg = Color3.fromRGB(16, 17, 21),
	Sidebar = Color3.fromRGB(19, 20, 26),
	Card = Color3.fromRGB(24, 26, 33),
	CardHover = Color3.fromRGB(30, 33, 42),
	InputBg = Color3.fromRGB(15, 16, 20),
	Border = Color3.fromRGB(38, 41, 52),
	BorderFocus = Color3.fromRGB(88, 125, 255),
	Accent = Color3.fromRGB(88, 125, 255),
	Success = Color3.fromRGB(52, 211, 153),
	SwitchOff = Color3.fromRGB(48, 52, 66),
	Warn = Color3.fromRGB(245, 158, 11),
	Danger = Color3.fromRGB(239, 68, 68),
	Text = Color3.fromRGB(240, 242, 248),
	Muted = Color3.fromRGB(142, 149, 168),
}

local old = PlayerGui:FindFirstChild("AutoFarmMenu")
if old then old:Destroy() end

ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "AutoFarmMenu"
ScreenGui.ResetOnSpawn = false
ScreenGui.DisplayOrder = 40
ScreenGui.Parent = PlayerGui

local function CleanupScript()
	scriptAlive = false
	CONFIG.AutoFarm = false
	CONFIG.MasteryFarm = false
	CONFIG.AutoBoss = false
	CONFIG.AutoAllBoss = false
	CONFIG.KillAura = false
	CONFIG.AutoKenFarm = false
	CONFIG.HopKen = false
	CONFIG.HopBoss = false
	CONFIG.AutoChest = false
	CONFIG.AutoCodes = false
	StopPatrol()
	StopTeleport()
	for _, conn in ipairs(connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(connections)
	if ScreenGui and ScreenGui.Parent then
		pcall(function() ScreenGui:Destroy() end)
	end
	if NotifyGui and NotifyGui.Parent then
		pcall(function() NotifyGui:Destroy() end)
	end
end

ENV._NACheatCleanup = CleanupScript

TrackConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if not gameProcessed and input.KeyCode == Enum.KeyCode.End then
		Hop.Clear()
		CleanupScript()
	end
end))

local function Tween(obj, duration, props)
	local t = TweenService:Create(obj, TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function Create(className, parent, props)
	local obj = Instance.new(className)
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end

local function AddCorner(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = obj
	return c
end

local function AddStroke(obj, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or THEME.Border
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end

local function MakeDraggable(handle, target)
	local dragInput, dragStart, startPos
	local dragged = false
	TrackConnection(handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput, dragStart, startPos = input, input.Position, target.Position
			dragged = false
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragInput = nil end
			end)
		end
	end))
	TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if dragInput and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			if delta.Magnitude > 5 then dragged = true end
			target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	return function() return dragged end
end

OpenButton = Create("TextButton", ScreenGui, {
	Size = UDim2.fromOffset(44, 44),
	Position = UDim2.fromOffset(20, 100),
	Text = "NA",
	BackgroundColor3 = THEME.Bg,
	BackgroundTransparency = 0.05,
	TextColor3 = THEME.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	AutoButtonColor = false,
})
AddCorner(OpenButton, 22)
local openStroke = AddStroke(OpenButton, THEME.Border, 1.2)
local openDot = Create("Frame", OpenButton, {
	Size = UDim2.fromOffset(6, 6),
	Position = UDim2.new(1, -11, 0, 7),
	BackgroundColor3 = THEME.Accent,
	BorderSizePixel = 0,
})
AddCorner(openDot, 3)

OpenButton.MouseEnter:Connect(function()
	Tween(OpenButton, 0.15, { BackgroundColor3 = THEME.CardHover })
	Tween(openStroke, 0.15, { Color = THEME.Accent })
end)
OpenButton.MouseLeave:Connect(function()
	Tween(OpenButton, 0.15, { BackgroundColor3 = THEME.Bg })
	Tween(openStroke, 0.15, { Color = THEME.Border })
end)

Main = Create("Frame", ScreenGui, {
	Size = UDim2.new(0, 560, 0, 400),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	BackgroundColor3 = THEME.Bg,
	BackgroundTransparency = 0.02,
	Visible = false,
	Active = true,
	ClipsDescendants = true,
})
AddCorner(Main, 12)
AddStroke(Main, THEME.Border, 1)
Create("UISizeConstraint", Main, {
	MaxSize = Vector2.new(620, 460),
	MinSize = Vector2.new(360, 280),
})

local mainScale = Create("UIScale", Main, { Scale = 1 })
local function FitToScreen()
	local camera = workspace.CurrentCamera
	if not camera then return end
	local view = camera.ViewportSize
	mainScale.Scale = math.clamp(math.min((view.X - 20) / 560, (view.Y - 80) / 400), 0.5, 1)
end
FitToScreen()
if workspace.CurrentCamera then
	TrackConnection(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(FitToScreen))
end

local Header = Create("Frame", Main, {
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundTransparency = 1,
	Active = true,
})
Create("Frame", Main, {
	Position = UDim2.fromOffset(0, 44),
	Size = UDim2.new(1, 0, 0, 1),
	BackgroundColor3 = THEME.Border,
	BorderSizePixel = 0,
})

local StatusDot = Create("Frame", Header, {
	Position = UDim2.fromOffset(16, 19),
	Size = UDim2.fromOffset(6, 6),
	BackgroundColor3 = THEME.Muted,
	BorderSizePixel = 0,
})
AddCorner(StatusDot, 3)

Create("TextLabel", Header, {
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(0, 160, 1, 0),
	BackgroundTransparency = 1,
	Text = "NA CHEAT",
	TextColor3 = THEME.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local HubBadge = Create("TextLabel", Header, {
	Position = UDim2.fromOffset(106, 13),
	Size = UDim2.fromOffset(38, 18),
	BackgroundColor3 = THEME.Card,
	Text = "HUB",
	TextColor3 = THEME.Accent,
	Font = Enum.Font.GothamBold,
	TextSize = 10,
})
AddCorner(HubBadge, 5)
AddStroke(HubBadge, THEME.Border, 1)

local Close = Create("TextButton", Header, {
	Size = UDim2.fromOffset(28, 28),
	Position = UDim2.new(1, -36, 0, 8),
	Text = "×",
	BackgroundColor3 = THEME.Card,
	BackgroundTransparency = 1,
	TextColor3 = THEME.Muted,
	Font = Enum.Font.GothamMedium,
	TextSize = 18,
	AutoButtonColor = false,
})
AddCorner(Close, 6)
Close.MouseEnter:Connect(function()
	Tween(Close, 0.12, { BackgroundTransparency = 0, TextColor3 = THEME.Danger })
end)
Close.MouseLeave:Connect(function()
	Tween(Close, 0.12, { BackgroundTransparency = 1, TextColor3 = THEME.Muted })
end)

local Sidebar = Create("ScrollingFrame", Main, {
	Size = UDim2.new(0, 132, 1, -45),
	Position = UDim2.fromOffset(0, 45),
	BackgroundColor3 = THEME.Sidebar,
	BackgroundTransparency = 0.3,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	ScrollBarImageColor3 = THEME.Border,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
Create("UIPadding", Sidebar, {
	PaddingTop = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 8),
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
})
Create("UIListLayout", Sidebar, { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder })

Create("Frame", Main, {
	Position = UDim2.fromOffset(132, 45),
	Size = UDim2.new(0, 1, 1, -45),
	BackgroundColor3 = THEME.Border,
	BorderSizePixel = 0,
})

local ContentHolder = Create("Frame", Main, {
	Position = UDim2.fromOffset(133, 45),
	Size = UDim2.new(1, -133, 1, -45),
	BackgroundTransparency = 1,
})

local Body, order = nil, 0
local pages = {}
local activePage = nil
local uiRefreshers = {}

local function RefreshAllUI()
	for _, refresh in ipairs(uiRefreshers) do
		refresh()
	end
end

local function SelectPage(name)
	activePage = name
	for pageName, page in pairs(pages) do
		local selected = pageName == name
		page.Frame.Visible = selected
		Tween(page.Button, 0.15, {
			BackgroundTransparency = selected and 0 or 1,
			TextColor3 = selected and THEME.Text or THEME.Muted,
		})
		Tween(page.Indicator, 0.15, {
			BackgroundTransparency = selected and 0 or 1,
			Size = selected and UDim2.fromOffset(3, 14) or UDim2.fromOffset(3, 0),
		})
	end
end

local function Page(name)
	local count = #Sidebar:GetChildren()
	local button = Create("TextButton", Sidebar, {
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = count,
		Text = "   " .. name,
		BorderSizePixel = 0,
		BackgroundColor3 = THEME.Card,
		BackgroundTransparency = 1,
		TextColor3 = THEME.Muted,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutoButtonColor = false,
	})
	AddCorner(button, 7)

	local indicator = Create("Frame", button, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(3, 0),
		BackgroundColor3 = THEME.Accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	AddCorner(indicator, 2)

	button.MouseEnter:Connect(function()
		if activePage ~= name then
			Tween(button, 0.12, { TextColor3 = THEME.Text })
		end
	end)
	button.MouseLeave:Connect(function()
		if activePage ~= name then
			Tween(button, 0.12, { TextColor3 = THEME.Muted })
		end
	end)

	Body = Create("ScrollingFrame", ContentHolder, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.Border,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
	})
	Create("UIPadding", Body, {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	})
	Create("UIListLayout", Body, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })

	pages[name] = { Frame = Body, Button = button, Indicator = indicator }
	button.MouseButton1Click:Connect(function() SelectPage(name) end)
end

local function Section(title)
	order += 1
	return Create("TextLabel", Body, {
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Text = string.upper(title),
		TextColor3 = THEME.Muted,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
end

local function Card(height)
	order += 1
	local frame = Create("Frame", Body, {
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order,
		BackgroundColor3 = THEME.Card,
		BorderSizePixel = 0,
	})
	AddCorner(frame, 8)
	AddStroke(frame, THEME.Border, 1)
	return frame
end

local function ActionButton(label, accentColor, onClick)
	order += 1
	local bg = accentColor or THEME.Card
	local btn = Create("TextButton", Body, {
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = order,
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		Text = label,
		TextColor3 = THEME.Text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		AutoButtonColor = false,
	})
	AddCorner(btn, 8)
	if not accentColor then AddStroke(btn, THEME.Border, 1) end
	btn.MouseEnter:Connect(function()
		Tween(btn, 0.12, { BackgroundTransparency = accentColor and 0.15 or 0, BackgroundColor3 = accentColor or THEME.CardHover })
	end)
	btn.MouseLeave:Connect(function()
		Tween(btn, 0.12, { BackgroundTransparency = 0, BackgroundColor3 = accentColor or THEME.Card })
	end)
	if onClick then btn.MouseButton1Click:Connect(onClick) end
	return btn
end

local function Toggle(label, getter, setter, silentGuard)
	local cleanLabel = label:gsub("^%s+", "")
	local card = Card(36)

	local hit = Create("TextButton", card, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	})

	Create("TextLabel", card, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -64, 1, 0),
		BackgroundTransparency = 1,
		Text = cleanLabel,
		TextColor3 = THEME.Text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local track = Create("Frame", card, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(34, 18),
		BackgroundColor3 = THEME.SwitchOff,
		BorderSizePixel = 0,
	})
	AddCorner(track, 9)

	local knob = Create("Frame", track, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	})
	AddCorner(knob, 7)

	local function refresh(animate)
		local on = getter()
		local targetColor = on and THEME.Success or THEME.SwitchOff
		local targetPos = on and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
		if animate then
			Tween(track, 0.16, { BackgroundColor3 = targetColor })
			Tween(knob, 0.16, { Position = targetPos })
		else
			track.BackgroundColor3 = targetColor
			knob.Position = targetPos
		end
	end

	hit.MouseEnter:Connect(function() Tween(card, 0.12, { BackgroundColor3 = THEME.CardHover }) end)
	hit.MouseLeave:Connect(function() Tween(card, 0.12, { BackgroundColor3 = THEME.Card }) end)
	-- Mobile fix: toggle only on a real press + release on this row (no swipe, no repeat)
	local pressInput, pressPos, pressScroll, lastToggle = nil, nil, nil, 0
	local page = Body
	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	hit.InputBegan:Connect(function(input)
		if isPress(input) and input.UserInputState == Enum.UserInputState.Begin then
			pressInput, pressPos, pressScroll = input, input.Position, page.CanvasPosition
		end
	end)
	hit.InputEnded:Connect(function(input)
		if input ~= pressInput or input.UserInputState ~= Enum.UserInputState.End then return end
		pressInput = nil
		if (input.Position - pressPos).Magnitude > 10 then return end
		if (page.CanvasPosition - pressScroll).Magnitude > 3 then return end
		if os.clock() - lastToggle < 0.4 then return end
		lastToggle = os.clock()

		local prev = getter()
		setter(not prev)
		local nowOn = getter()
		refresh(true)
		if not (silentGuard and prev == nowOn) then
			Notify(nowOn and "on" or "off", cleanLabel, 2)
		end
	end)
	refresh(false)
	table.insert(uiRefreshers, function() refresh(true) end)
	return card, refresh
end

local function ConfigToggle(label, key, onChange, silentGuard)
	return Toggle(label, function() return CONFIG[key] end, function(value)
		CONFIG[key] = value
		if onChange then onChange(value) end
	end, silentGuard)
end

local function InputRow(label, initialText, placeholder, onCommit, syncFunc)
	local card = Card(36)
	Create("TextLabel", card, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -162, 1, 0),
		BackgroundTransparency = 1,
		Text = label,
		TextColor3 = THEME.Text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local box = Create("TextBox", card, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(140, 24),
		BackgroundColor3 = THEME.InputBg,
		Text = initialText or "",
		PlaceholderText = placeholder or "",
		PlaceholderColor3 = THEME.Muted,
		TextColor3 = THEME.Text,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		ClearTextOnFocus = false,
	})
	AddCorner(box, 6)
	local boxStroke = AddStroke(box, THEME.Border, 1)

	box.Focused:Connect(function() Tween(boxStroke, 0.12, { Color = THEME.BorderFocus }) end)
	box.FocusLost:Connect(function()
		Tween(boxStroke, 0.12, { Color = THEME.Border })
		if onCommit then onCommit(box) end
	end)
	if syncFunc then
		table.insert(uiRefreshers, function() box.Text = syncFunc() end)
	end
	return box
end

local function MakeInfoCard(rowTitles)
	local card = Card(16 + #rowTitles * 24)
	Create("UIPadding", card, {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	})
	Create("UIListLayout", card, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
	local outputs = {}
	for _, titleText in ipairs(rowTitles) do
		local row = Create("Frame", card, {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
		})
		Create("TextLabel", row, {
			Size = UDim2.fromScale(0.42, 1),
			BackgroundTransparency = 1,
			Text = titleText,
			TextColor3 = THEME.Muted,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		table.insert(outputs, Create("TextLabel", row, {
			Position = UDim2.fromScale(0.42, 0),
			Size = UDim2.fromScale(0.58, 1),
			BackgroundTransparency = 1,
			Text = "—",
			TextColor3 = THEME.Text,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}))
	end
	return outputs
end

local function MakeListBox(height)
	order += 1
	local scroll = Create("ScrollingFrame", Body, {
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order,
		BackgroundColor3 = THEME.InputBg,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = THEME.Border,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	})
	AddCorner(scroll, 8)
	AddStroke(scroll, THEME.Border, 1)
	Create("UIPadding", scroll, { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) })
	Create("UIListLayout", scroll, { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder })
	return scroll
end

-- ================= TAB 1: AUTOFARM =================
Page("Autofarm")
Section("Overview")
local statusRows = MakeInfoCard({ "Level", "Beli", "Active Quest", "Target" })
local StatLevel, StatBeli, StatQuest, StatEnemy = statusRows[1], statusRows[2], statusRows[3], statusRows[4]

Section("Auto Farm Level")
ConfigToggle("Auto Farm Level", "AutoFarm", function(on)
	if not on then
		StopAutoFarmState()
		RefreshAllUI()
	else
		ResetQuest()
	end
end)

InputRow("NPC Distance (studs)", tostring(CONFIG.HoverHeight), "1 - 20", function(box)
	local n = tonumber(box.Text)
	if n and n >= 1 and n <= 20 then
		CONFIG.HoverHeight = math.floor(n * 100) / 100
		Notify("farm", "NPC distance: " .. tostring(CONFIG.HoverHeight) .. " studs", 2.5)
	else
		Notify("info", "Distance must be between 1 and 20 studs", 2.5)
	end
	box.Text = tostring(CONFIG.HoverHeight)
end, function() return tostring(CONFIG.HoverHeight) end)

local ModeButton = ActionButton(
	CONFIG.QuestMode == "Manual" and (CONFIG.ManualQuest and ("Quest Mode: MANUAL (" .. CONFIG.ManualQuest.Group .. ")") or "Quest Mode: MANUAL (choose below)") or "Quest Mode: AUTO (best quest)",
	CONFIG.QuestMode == "Manual" and THEME.Warn or THEME.Accent
)
ConfigToggle("Ignore Boss Quests", "IgnoreBossQuests", ResetQuest)

local QuestScroll = MakeListBox(115)
QuestScroll.Visible = CONFIG.QuestMode == "Manual"

local function RefreshQuestList()
	for _, child in ipairs(QuestScroll:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	local level = GetValue("Level", 1)
	for i, q in ipairs(GetQuestList()) do
		local unlocked = level >= q.LevelReq
		local button = Create("TextButton", QuestScroll, {
			Size = UDim2.new(1, -4, 0, 26),
			LayoutOrder = i,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			BackgroundColor3 = q.IsBoss and Color3.fromRGB(52, 28, 34) or THEME.Card,
			TextColor3 = unlocked and THEME.Text or THEME.Muted,
			Text = ("  %s (Lv %d) - %s x%d%s"):format(q.Group, q.LevelReq, q.Enemy, q.Count, unlocked and "" or " [LOCK]"),
		})
		AddCorner(button, 5)
		button.MouseButton1Click:Connect(function()
			if GetValue("Level", 1) < q.LevelReq then
				Notify("info", "Level " .. q.LevelReq .. " required", 3)
				return
			end
			CONFIG.ManualQuest = q
			ResetQuest()
			ModeButton.Text = "Quest Mode: MANUAL (" .. q.Group .. ")"
			Notify("farm", "Manual quest: " .. q.Group, 3)
		end)
	end
end

ModeButton.MouseButton1Click:Connect(function()
	local manual = CONFIG.QuestMode == "Auto"
	CONFIG.QuestMode = manual and "Manual" or "Auto"
	CONFIG.ManualQuest = nil
	QuestScroll.Visible = manual
	ModeButton.Text = manual and "Quest Mode: MANUAL (choose below)" or "Quest Mode: AUTO (best quest)"
	ModeButton.BackgroundColor3 = manual and THEME.Warn or THEME.Accent
	if manual then RefreshQuestList() end
	ResetQuest()
end)

Section("Farm Mastery Fruit")
Toggle("Farm Mastery Fruit", function() return CONFIG.MasteryFarm end, function(value)
	if value and not CONFIG.AutoFarm then
		Notify("info", "Turn on Auto Farm Level first", 3)
		return
	end
	CONFIG.MasteryFarm = value
	Mastery.activeUntil = 0
end, true)

InputRow("Switch to Fruit at HP (%)", tostring(CONFIG.MasteryHealth), "1 - 99", function(box)
	local n = tonumber(box.Text)
	if n and n >= 1 and n <= 99 then
		CONFIG.MasteryHealth = n
		Notify("farm", "Fruit finisher at " .. n .. "% HP", 2.5)
	else
		Notify("info", "Use a value between 1 and 99", 2.5)
	end
	box.Text = tostring(CONFIG.MasteryHealth)
end, function() return tostring(CONFIG.MasteryHealth) end)

InputRow("Fruit Name", CONFIG.MasteryFruitName, "empty = auto", function(box)
	CONFIG.MasteryFruitName = box.Text
end, function() return CONFIG.MasteryFruitName end)

Mastery.rows = MakeInfoCard({ "Phase", "Skills" })
ActionButton("Dump Skill Info (debug)", nil, Mastery.Dump)

Section("Choose Weapon")
local WEAPON_MODE_LABELS = {
	AutoMelee = "Weapon Mode: AUTO MELEE",
	AutoSword = "Weapon Mode: AUTO SWORD",
	Custom = "Weapon Mode: SELECTED WEAPON",
}

local WeaponModeBtn = ActionButton(WEAPON_MODE_LABELS[CONFIG.WeaponMode] or WEAPON_MODE_LABELS.AutoMelee, nil)
local SelectedWeaponLbl = InputRow("Selected Weapon", CONFIG.SelectedWeapon, "Weapon name", function(box)
	if box.Text ~= "" then
		CONFIG.SelectedWeapon = box.Text
		CONFIG.WeaponMode = "Custom"
		WeaponModeBtn.Text = WEAPON_MODE_LABELS.Custom
		Notify("farm", "Weapon selected: " .. box.Text, 3)
	end
end, function() return CONFIG.SelectedWeapon end)

WeaponModeBtn.MouseButton1Click:Connect(function()
	if CONFIG.WeaponMode == "AutoMelee" then
		CONFIG.WeaponMode = "AutoSword"
	elseif CONFIG.WeaponMode == "AutoSword" then
		CONFIG.WeaponMode = "Custom"
	else
		CONFIG.WeaponMode = "AutoMelee"
	end
	WeaponModeBtn.Text = WEAPON_MODE_LABELS[CONFIG.WeaponMode]
	Notify("farm", WeaponModeBtn.Text, 2)
end)
table.insert(uiRefreshers, function()
	WeaponModeBtn.Text = WEAPON_MODE_LABELS[CONFIG.WeaponMode] or WEAPON_MODE_LABELS.AutoMelee
end)

local WeaponScroll = MakeListBox(96)
local function RefreshWeaponList()
	for _, child in ipairs(WeaponScroll:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	for i, tool in ipairs(GetTools()) do
		local tip = tool.ToolTip ~= "" and (" [" .. tool.ToolTip .. "]") or ""
		local isSelected = CONFIG.WeaponMode == "Custom" and CONFIG.SelectedWeapon == tool.Name
		local btn = Create("TextButton", WeaponScroll, {
			Size = UDim2.new(1, -4, 0, 26),
			LayoutOrder = i,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			BackgroundColor3 = isSelected and THEME.Accent or THEME.Card,
			TextColor3 = THEME.Text,
			Text = ("  %s%s"):format(tool.Name, tip),
		})
		AddCorner(btn, 5)
		btn.MouseButton1Click:Connect(function()
			CONFIG.SelectedWeapon = tool.Name
			CONFIG.WeaponMode = "Custom"
			SelectedWeaponLbl.Text = tool.Name
			WeaponModeBtn.Text = WEAPON_MODE_LABELS.Custom
			Notify("farm", "Weapon selected: " .. tool.Name, 3)
			RefreshWeaponList()
		end)
	end
end
ActionButton("Refresh Weapon List", nil, RefreshWeaponList)

Section("Boss Farm")
ConfigToggle("Auto Farm Boss", "AutoBoss", function(on)
	if not on then StopPatrol() end
end)
ConfigToggle("Auto Accept Boss Quest", "TakeBossQuest")
ConfigToggle("Auto Kill All Bosses", "AutoAllBoss", function(on)
	allBossTarget, lastScan = nil, 0
	Hop.ResetBosses()
	if not on then
		StopPatrol()
		CONFIG.HopBoss = false -- hop phụ thuộc kill all boss
		if not Hop.Wanted() then Hop.Clear() end
		RefreshAllUI()
	end
end)
Toggle("Hop Server When No Boss Left", function() return CONFIG.HopBoss end, function(value)
	if value and not CONFIG.AutoAllBoss then
		Notify("info", "Turn on Auto Kill All Bosses first", 3)
		return
	end
	CONFIG.HopBoss = value
	if value then
		Hop.ResetBosses()
		Hop.CheckSetup()
	elseif not Hop.Wanted() then
		Hop.Clear()
	end
end, true)

local BossScroll = MakeListBox(120)
local function RefreshBossList()
	for _, child in ipairs(BossScroll:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	local enemiesFolder = workspace:FindFirstChild("Enemies")
	for i, boss in ipairs(GetBossList()) do
		local alive = false
		if enemiesFolder then
			for _, enemy in ipairs(enemiesFolder:GetChildren()) do
				if IsAliveEnemy(enemy) and string.find(enemy.Name, boss.Enemy, 1, true) then
					alive = true
					break
				end
			end
		end
		local selected = CONFIG.SelectedBoss == boss.Enemy
		local btn = Create("TextButton", BossScroll, {
			Size = UDim2.new(1, -4, 0, 26),
			LayoutOrder = i,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			BackgroundColor3 = selected and THEME.Accent or THEME.Card,
			TextColor3 = alive and THEME.Success or THEME.Text,
			Text = ("  %s (Lv %d) %s"):format(boss.Enemy, boss.LevelReq, alive and "[ALIVE]" or ""),
		})
		AddCorner(btn, 5)
		btn.MouseButton1Click:Connect(function()
			CONFIG.SelectedBoss = boss.Enemy
			ResetQuest()
			Notify("boss", "Selected boss: " .. boss.Enemy, 3)
			RefreshBossList()
		end)
	end
end
ActionButton("Refresh Boss List", nil, RefreshBossList)

Section("Kill Aura Farm")
ConfigToggle("Kill Aura (Nearby Mobs)", "KillAura", function(on)
	if on then
		local root = GetRoot()
		killAuraOrigin = root and root.Position or nil
	else
		StopPatrol()
	end
end)
InputRow("Kill Aura Distance (studs)", tostring(CONFIG.KillAuraRange), "50 - 5000", function(box)
	local n = tonumber(box.Text)
	if n and n >= 50 and n <= 5000 then
		CONFIG.KillAuraRange = math.floor(n)
		Notify("farm", "Kill Aura distance: " .. CONFIG.KillAuraRange .. " studs", 3)
	else
		Notify("info", "Use a value between 50 and 5000", 3)
	end
	box.Text = tostring(CONFIG.KillAuraRange)
end, function() return tostring(CONFIG.KillAuraRange) end)
ActionButton("Set Kill Aura Center Here", nil, function()
	local root = GetRoot()
	if root then
		killAuraOrigin = root.Position
		Notify("farm", "Kill Aura center updated to current position", 3)
	end
end)

-- ================= TAB 2: STAT =================
Page("Stat")
Section("Point Allocation")
ConfigToggle("Auto Stats", "AutoStats")
Section("Select Stats")
for _, stat in ipairs(STATS) do
	Toggle(stat.Label,
		function() return CONFIG.Stats[stat.Key] end,
		function(value) CONFIG.Stats[stat.Key] = value end)
end

-- ================= TAB 3: FARM OTHER =================
Page("Farm Other")
Section("Enchantment Haki")
local busoRows = MakeInfoCard({ "Enchantment Active", "Haki Exp", "Stage" })
local BusoActiveLbl, BusoExpLbl, BusoStageLbl = busoRows[1], busoRows[2], busoRows[3]

Section("Observation Haki (Ken)")
ConfigToggle("Auto Farm Observation (Haki NPC)", "AutoKenFarm", function(on)
	if not on then
		StopPatrol()
		CONFIG.HopKen = false -- hop phụ thuộc auto farm observation
		if not Hop.Wanted() then Hop.Clear() end
		RefreshAllUI()
	end
end)
Toggle("Hop Server When No Dodges", function() return CONFIG.HopKen end, function(value)
	if value and not CONFIG.AutoKenFarm then
		Notify("info", "Turn on Auto Farm Observation first", 3)
		return
	end
	CONFIG.HopKen = value
	if value then
		Hop.CheckSetup()
	elseif not Hop.Wanted() then
		Hop.Clear()
	end
end, true)
local hopRows = MakeInfoCard({ "Server Hop" })
Hop.label = hopRows[1]
ConfigToggle("Fallback to Nearest NPC", "KenFallbackAny")
local kenRows = MakeInfoCard({ "Ken Unlocked", "Ken Active", "Ken Exp", "Dodges" })
local KenUnlockedLbl, KenActiveLbl, KenExpLbl, KenDodgesLbl = kenRows[1], kenRows[2], kenRows[3], kenRows[4]

Section("Chest Farm")
ConfigToggle("Farm Chest (Tele All Chests)", "AutoChest", function(on)
	chestTarget = nil
	chestCount = 0
	table.clear(chestVisited)
	if on and not workspace:FindFirstChild("Chests") then
		Notify("info", "Workspace.Chests folder not found", 3)
	end
end)

-- ================= TAB 4: TELEPORT =================
Page("Teleport")
Section("Teleport Settings")
ConfigToggle("Smooth Tween Teleport", "TeleSmooth")
InputRow("Tween Speed (studs/s)", tostring(CONFIG.TeleSpeed), "30 - 1000", function(box)
	local n = tonumber(box.Text)
	if n and n >= 30 and n <= 1000 then
		CONFIG.TeleSpeed = math.floor(n)
		Notify("tele", "Teleport speed: " .. CONFIG.TeleSpeed, 2.5)
	else
		Notify("info", "Use a value between 30 and 1000", 2.5)
	end
	box.Text = tostring(CONFIG.TeleSpeed)
end, function() return tostring(CONFIG.TeleSpeed) end)

ActionButton("Stop Active Teleport", nil, function()
	StopTeleport()
	Notify("tele", "Teleport cancelled", 2)
end)

Section("Custom Spot")
local customSpotName = ""
InputRow("Spot Name", "", "Enter island/spot name", function(box)
	customSpotName = box.Text
end)
ActionButton("Save Current Position", THEME.Accent, function()
	local root = GetRoot()
	if not root then
		Notify("info", "Character not found", 2.5)
		return
	end
	local name = customSpotName:gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		name = "Spot #" .. (#customTeleSpots + 1)
	end
	table.insert(customTeleSpots, { Name = name, Position = root.Position })
	Notify("tele", "Saved spot: " .. name, 2.5)
	if RefreshIslandList then RefreshIslandList() end
end)

Section("Islands & Locations")
local IslandScroll = MakeListBox(155)
local islandFilter = ""
InputRow("Search Island", "", "Filter name...", function(box)
	islandFilter = string.lower(box.Text or "")
	if RefreshIslandList then RefreshIslandList() end
end)

RefreshIslandList = function()
	for _, child in ipairs(IslandScroll:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	local root = GetRoot()
	local list = GetIslandList()
	local shown = 0

	for i, item in ipairs(list) do
		local matches = islandFilter == "" or string.find(string.lower(item.Name), islandFilter, 1, true) ~= nil
		if matches then
			shown += 1
			local distText = ""
			if root then
				local studs = (root.Position - item.Position).Magnitude
				distText = (" [%.0fm]"):format(studs / 3)
			end
			local btn = Create("TextButton", IslandScroll, {
				Size = UDim2.new(1, -4, 0, 28),
				LayoutOrder = i,
				BorderSizePixel = 0,
				Font = Enum.Font.GothamMedium,
				TextSize = 11,
				TextXAlignment = Enum.TextXAlignment.Left,
				BackgroundColor3 = item.Category == "Saved" and Color3.fromRGB(28, 42, 62) or THEME.Card,
				TextColor3 = item.Category == "Saved" and THEME.Accent or THEME.Text,
				Text = ("  %s%s"):format(item.Name, distText),
			})
			AddCorner(btn, 5)
			btn.MouseButton1Click:Connect(function()
				TeleportToPosition(item.Position, item.Name)
			end)
		end
	end

	if shown == 0 then
		local empty = Create("TextButton", IslandScroll, {
			Size = UDim2.new(1, -4, 0, 28),
			LayoutOrder = 1,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			BackgroundColor3 = THEME.Card,
			TextColor3 = THEME.Muted,
			Text = "No matching island/location found",
			AutoButtonColor = false,
		})
		AddCorner(empty, 5)
	end
end

ActionButton("Refresh Island List", nil, RefreshIslandList)

-- ================= TAB 5: SETTING =================
Page("Setting")
Section("Join Team (Always On)")
local TEAM_LABELS = { Pirates = "Team: PIRATE", Marines = "Team: MARINE" }
local TeamButton = ActionButton(TEAM_LABELS[CONFIG.Team], THEME.Accent)
TeamButton.MouseButton1Click:Connect(function()
	CONFIG.Team = CONFIG.Team == "Pirates" and "Marines" or "Pirates"
	TeamButton.Text = TEAM_LABELS[CONFIG.Team]
	JoinTeam.attempts = 0
	JoinTeam.SaveChoice()
	Notify("info", TEAM_LABELS[CONFIG.Team], 2)
end)
table.insert(uiRefreshers, function()
	TeamButton.Text = TEAM_LABELS[CONFIG.Team] or TEAM_LABELS.Pirates
end)
local teamRows = MakeInfoCard({ "Current Team" })
JoinTeam.label = teamRows[1]
ActionButton("Dump Team Info (debug)", nil, JoinTeam.Dump)

Section("Haki Automation")
ConfigToggle("Auto Use Enchantment", "AutoBuso")
ConfigToggle("Auto Use Observation", "AutoKen")

Section("Codes & General")
ConfigToggle("Auto Redeem Codes", "AutoCodes", function(on)
	if on then RedeemCodes() end
end)
ConfigToggle("Anti AFK", "AntiAFK")
ConfigToggle("Notifications", "Notifications")

Section("Config Storage")
ActionButton("Save Settings", THEME.Accent, function()
	local ok, err = SaveConfig()
	if ok then
		Notify("complete", "Settings saved! Auto-loads on next execute", 4)
	else
		Notify("info", "Save failed: " .. tostring(err), 4)
	end
end)
ActionButton("Reset Default Settings", nil, function()
	CONFIG = CloneTable(DEFAULT_CONFIG)
	Hop.Clear()
	RefreshAllUI()
	SaveConfig()
	Notify("info", "Settings reset to default", 3)
end)

-- ================= INITIALIZE UI =================
SelectPage("Autofarm")
RefreshWeaponList()
RefreshBossList()
RefreshIslandList()

local wasOpenDragged = MakeDraggable(OpenButton, OpenButton)
MakeDraggable(Header, Main)

OpenButton.MouseButton1Click:Connect(function()
	if wasOpenDragged() then return end
	Main.Visible = not Main.Visible
	if Main.Visible then
		RefreshWeaponList()
		RefreshBossList()
		RefreshIslandList()
		if QuestScroll.Visible then RefreshQuestList() end
	end
end)
Close.MouseButton1Click:Connect(function() Main.Visible = false end)

task.spawn(function()
	while ScreenGui.Parent and scriptAlive do
		StatLevel.Text = tostring(GetValue("Level", 1))
		StatBeli.Text = "$" .. Fmt(GetBeli())
		StatQuest.Text = currentQuestName or "None"
		StatEnemy.Text = currentEnemyName or "None"
		Mastery.rows[1].Text = CONFIG.MasteryFarm and Mastery.phase or "Off"
		Mastery.rows[2].Text = CONFIG.MasteryFarm and Mastery.skills or "-"

		local busoVal = LocalPlayer:FindFirstChild("Buso")
		local hakiExp = GetValue("HakiExp", 0)
		local stage = 0
		for i = #STAGE_EXP, 1, -1 do
			if hakiExp >= STAGE_EXP[i] then stage = i - 1 break end
		end
		local nextExp = STAGE_EXP[stage + 2]
		BusoActiveLbl.Text = (busoVal and busoVal.Value) and "YES" or "NO"
		BusoExpLbl.Text = nextExp and ("%s / %s"):format(Fmt(hakiExp), Fmt(nextExp)) or ("%s (MAX)"):format(Fmt(hakiExp))
		BusoStageLbl.Text = ("%d / 5"):format(stage)

		KenUnlockedLbl.Text = LocalPlayer:GetAttribute("KenUnlocked") == true and "YES" or "NO"
		KenActiveLbl.Text = LocalPlayer:GetAttribute("KenActive") == true and "YES" or "NO"
		KenExpLbl.Text = ("%s / 5,000"):format(Fmt(GetValue("InstinctExp", 0)))
		KenDodgesLbl.Text = ("%s / %s"):format(tostring(GetValue("InstinctDodges", 0)), tostring(GetValue("InstinctMaxDodges", 0)))

		Hop.label.Text = Hop.status
		JoinTeam.label.Text = JoinTeam.CurrentName()

		local anyActive = CONFIG.AutoFarm or CONFIG.AutoBoss or CONFIG.AutoAllBoss or CONFIG.KillAura or CONFIG.AutoKenFarm or CONFIG.AutoChest or CONFIG.AutoCodes
		StatusDot.BackgroundColor3 = anyActive and THEME.Success or THEME.Muted
		task.wait(1)
	end
end)

if resumedFromHop then Notify("tele", "Resumed after server hop", 4) end
Notify("info", loadedFromDisk and "Loaded saved settings!" or "NA CHEAT Hub loaded!", 4)
