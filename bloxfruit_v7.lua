-- [[ NEON OVERDRIVE V7 // DUMP-VERIFIED ]]
-- รันซ้ำได้: ตัวเก่าจะถูก Unload ให้อัตโนมัติ

local env = (getgenv and getgenv()) or _G
if env.__NeonOverdrive and env.__NeonOverdrive.Unload then
	pcall(env.__NeonOverdrive.Unload)
end

if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

while not Players.LocalPlayer do task.wait() end
local LocalPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 10)
local Net = ReplicatedStorage:FindFirstChild("Modules") and ReplicatedStorage.Modules:FindFirstChild("Net")

local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c return c end

-- ================= STATE & CONFIG =================
local Config = {
	WalkOnWater = false,
	Fly = false,
	FlySpeed = 85,
	NoClip = false,
	Speed = false,
	WalkSpeed = 95,
	AutoFarm = false,
	AutoBoss = false,
	BossName = "All",
	KillAllMobs = false,
	BringMob = false,
	MobHitbox = false,
	MobHitboxSize = 18,
	AutoAttack = false,
	ReplayHit = false,
	NoCooldown = false,
	SpamBoat = false,
	KillAuraPvp = false,
	AuraRange = 45,
	PlayerHitbox = false,
	PlayerHitboxSize = 16,
	EspEnabled = false,
	AutoBuso = false,
	AutoCollectFruit = false,
	AutoQuest = false,
	AutoStats = false,
	StatTarget = "Melee",
	LowHpEscape = true,
	AntiAfk = true,
	LoggerEnabled = false,
	FarmDistance = 7,
	SelectedMob = "All",
	SelectedWeapon = "Combat",
	ShopTarget = "Buso",
	HotkeyFarm = "G",
	HotkeyFly = "F",
	HotkeyAura = "H",
	HotkeyUi = "J",
	SavedCFrame = nil,
}

local Palette = {
	Bg = Color3.fromRGB(10, 7, 18),
	BgTop = Color3.fromRGB(18, 12, 32),
	Panel = Color3.fromRGB(14, 10, 24),
	Card = Color3.fromRGB(22, 15, 37),
	CardHover = Color3.fromRGB(30, 21, 50),
	Neon = Color3.fromRGB(160, 58, 207),
	NeonBright = Color3.fromRGB(198, 98, 255),
	NeonSoft = Color3.fromRGB(62, 22, 86),
	Dim = Color3.fromRGB(38, 29, 56),
	Text = Color3.fromRGB(246, 242, 255),
	Muted = Color3.fromRGB(150, 132, 185),
	Warn = Color3.fromRGB(255, 115, 170),
	EspPlayer = Color3.fromRGB(255, 85, 145),
	EspBoss = Color3.fromRGB(255, 185, 55),
	EspMob = Color3.fromRGB(198, 98, 255),
	EspFruit = Color3.fromRGB(95, 255, 185),
}

local setters = {} -- key -> function(value, silent) : sync UI <-> Config

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

local function round(obj, r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end

local function stroke(obj, col, th, tr)
	return new("UIStroke", {
		Color = col or Palette.Neon,
		Thickness = th or 1,
		Transparency = tr or 0.45,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, obj)
end

-- ================= GUI ROOT & TOAST =================
local guiParent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
for _, n in ipairs({ "NeonOverdriveV5", "NeonOverdriveV6", "NeonOverdriveV7" }) do
	local old = guiParent:FindFirstChild(n)
	if old then old:Destroy() end
end

local ScreenGui = new("ScreenGui", {
	Name = "NeonOverdriveV7",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

local ToastStack = new("Frame", {
	Size = UDim2.new(0, 275, 1, -24),
	Position = UDim2.new(1, -287, 0, 12),
	BackgroundTransparency = 1,
}, ScreenGui)
new("UIListLayout", {
	Padding = UDim.new(0, 6),
	VerticalAlignment = Enum.VerticalAlignment.Top,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	SortOrder = Enum.SortOrder.LayoutOrder,
}, ToastStack)

local toastCount = 0
local function notify(title, msg, isWarn)
	if not alive then return end
	local col = isWarn and Palette.Warn or Palette.NeonBright
	toastCount += 1
	local box = new("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = Palette.Panel,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		LayoutOrder = toastCount,
	}, ToastStack)
	round(box, 9)
	stroke(box, col, 1.2, 0.3)
	round(new("Frame", {
		Size = UDim2.new(0, 3, 1, -14),
		Position = UDim2.new(0, 7, 0, 7),
		BackgroundColor3 = col,
		BorderSizePixel = 0,
	}, box), 2)
	new("TextLabel", {
		Size = UDim2.new(1, -24, 0, 16),
		Position = UDim2.new(0, 18, 0, 6),
		BackgroundTransparency = 1,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = col,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
	}, box)
	new("TextLabel", {
		Size = UDim2.new(1, -24, 0, 16),
		Position = UDim2.new(0, 18, 0, 24),
		BackgroundTransparency = 1,
		Text = msg,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Palette.Text,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, box)
	TweenService:Create(box, TweenInfo.new(0.18), { GroupTransparency = 0 }):Play()
	task.delay(2.6, function()
		pcall(function()
			if box.Parent then
				local tw = TweenService:Create(box, TweenInfo.new(0.25), { GroupTransparency = 1 })
				tw:Play()
				tw.Completed:Wait()
				box:Destroy()
			end
		end)
	end)
end

-- ================= CORE HELPERS =================
local function getRig()
	local char = LocalPlayer.Character or (Workspace:FindFirstChild("Characters") and Workspace.Characters:FindFirstChild(LocalPlayer.Name))
	if not char then return nil, nil, nil end
	return char, char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
end

local remoteCache = {}
local function findRemote(keywords)
	local key = table.concat(keywords, "|")
	local c = remoteCache[key]
	if c and ((c.remote and c.remote.Parent) or (not c.remote and os.clock() - c.t < 8)) then
		return c.remote
	end

	local roots = {}
	if Remotes then table.insert(roots, Remotes) end
	if Net then table.insert(roots, Net) end
	table.insert(roots, ReplicatedStorage)

	local found
	for _, root in ipairs(roots) do
		for _, obj in ipairs(root:GetDescendants()) do
			if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
				local lower = string.lower(obj.Name)
				for _, kw in ipairs(keywords) do
					if string.find(lower, string.lower(kw), 1, true) then
						found = obj
						break
					end
				end
			end
			if found then break end
		end
		if found then break end
	end
	remoteCache[key] = { remote = found, t = os.clock() }
	return found
end

local function fireSmart(remote, ...)
	if not remote then return false end
	local args = { ... }
	local isEvent = remote:IsA("RemoteEvent")
	local isFunc = remote:IsA("RemoteFunction")
	if not (isEvent or isFunc) then return false end

	local function send(...)
		if isEvent then
			pcall(remote.FireServer, remote, ...)
		else
			pcall(remote.InvokeServer, remote, ...)
		end
	end

	if #args == 0 then
		send()
		return true
	end
	for _, payload in ipairs(args) do
		if type(payload) == "table" then
			send(unpack(payload))
		else
			send(payload)
		end
	end
	return true
end

local function equipWeapon()
	local char = select(1, getRig())
	if not char or char:FindFirstChild(Config.SelectedWeapon) then return end
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	local tool = backpack and backpack:FindFirstChild(Config.SelectedWeapon)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if tool and tool:IsA("Tool") and hum then
		hum:EquipTool(tool)
	end
end

-- ================= CAPTURE / REPLAY (จำคำสั่งจริงที่เกมยิงเอง แล้วเอามาใช้ซ้ำ) =================
local Captured = {}
local CAPTURE = {
	["RE/RegisterAttack"] = true, ["RE/RegisterHit"] = true,
	StartQuest = true, QuestRequest = true,
	BoatRequest = true, SwordDealerRequest = true,
	RandomFruitRequest = true, BFRandom = true,
}

local function pv(name)
	local v = LocalPlayer:FindFirstChild(name)
	if v and v:IsA("ValueBase") then return v.Value end
	return nil
end

local function replayCaptured(cap, mapFn)
	if not (cap and cap.remote and cap.remote.Parent) then return false end
	local args = mapFn and mapFn(cap.args) or cap.args
	local rem = cap.remote
	task.spawn(function()
		if cap.method == "InvokeServer" then
			pcall(function() return rem:InvokeServer(unpack(args, 1, args.n)) end)
		else
			pcall(function() rem:FireServer(unpack(args, 1, args.n)) end)
		end
	end)
	return true
end

local function ownerModel(i, myChar)
	local p = i
	while p and p ~= Workspace do
		if p:IsA("Model") and p ~= myChar and p:FindFirstChildOfClass("Humanoid") then return p end
		p = p.Parent
	end
	return nil
end

local function substTarget(v, target, myChar, depth)
	local t = typeof(v)
	if t == "Instance" then
		local owner = ownerModel(v, myChar)
		if owner then
			if v == owner then return target end
			return target:FindFirstChild(v.Name, true) or target:FindFirstChild("HumanoidRootPart")
		end
		return v
	elseif t == "table" and depth < 4 then
		local nt = {}
		for k, x in pairs(v) do nt[k] = substTarget(x, target, myChar, depth + 1) end
		return nt
	end
	return v
end

local function nearestEnemy(maxDist)
	local e = Workspace:FindFirstChild("Enemies")
	local _, hrp = getRig()
	if not e or not hrp then return nil end
	local best, bd = nil, maxDist or math.huge
	for _, m in ipairs(e:GetChildren()) do
		local r = m:FindFirstChild("HumanoidRootPart")
		local h = m:FindFirstChildOfClass("Humanoid")
		if r and h and h.Health > 0 then
			local d = (r.Position - hrp.Position).Magnitude
			if d < bd then best, bd = m, d end
		end
	end
	return best
end

local function replayAttack(target)
	local char = select(1, getRig())
	local ca = Captured["RE/RegisterAttack"]
	if ca then replayCaptured(ca) end
	local ch = Captured["RE/RegisterHit"]
	if ch and target then
		replayCaptured(ch, function(args)
			local out = { n = args.n }
			for i = 1, args.n do out[i] = substTarget(args[i], target, char, 0) end
			return out
		end)
	end
end

local function triggerAttack(target)
	local char = select(1, getRig())
	if not char then return end
	local tool = char:FindFirstChildOfClass("Tool")
	if tool then pcall(function() tool:Activate() end) end
	if Config.ReplayHit then
		replayAttack(target or nearestEnemy(70))
	end
end

-- ================= STATS (สเตตัสอยู่ที่ Player.Melee / Defense / Sword / Gun / Blox Fruit) =================
local STAT_METHODS = {
	function(stat) -- กดปุ่ม Add ใน UI จริงของเกม (ไม่ต้องรู้ argument)
		local pg = LocalPlayer:FindFirstChild("PlayerGui")
		local main = pg and pg:FindFirstChild("Main")
		local st = main and main:FindFirstChild("Stats")
		local cont = st and st:FindFirstChild("Container")
		local row = cont and cont:FindFirstChild(stat)
		local btn = row and row:FindFirstChild("Add")
		if not btn then return false end
		for _, sigName in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up" }) do
			local fired = false
			if getconnections then
				for _, c in ipairs(getconnections(btn[sigName])) do
					pcall(function() c:Fire() end)
					fired = true
				end
			elseif firesignal then
				fired = pcall(firesignal, btn[sigName])
			end
			if fired then return true end
		end
		return false
	end,
	function(stat)
		local r = Remotes and Remotes:FindFirstChild("RequestAddStat")
		if r then r:FireServer(stat, 1) end
	end,
	function(stat)
		local r = Remotes and Remotes:FindFirstChild("AddStat")
		if r then r:FireServer(stat, 1) end
	end,
	function(stat)
		local r = Remotes and Remotes:FindFirstChild("CommF_")
		if r then task.spawn(function() pcall(function() r:InvokeServer("AddPoint", stat, 1) end) end) end
	end,
}
local statMethod, lastStatWarn = nil, 0

local function addStatPoint(stat)
	local val = LocalPlayer:FindFirstChild(stat)
	if not (val and val:IsA("ValueBase")) then return false end
	if statMethod then
		pcall(STAT_METHODS[statMethod], stat)
		return true
	end
	local before = val.Value
	for i, fn in ipairs(STAT_METHODS) do
		if pcall(fn, stat) then
			local t0 = os.clock()
			while os.clock() - t0 < 0.6 and val.Value <= before do task.wait(0.05) end
			if val.Value > before then
				statMethod = i
				notify("STATS", "อัปสเตตัสสำเร็จ (วิธี #" .. i .. ")", false)
				return true
			end
		end
	end
	if os.clock() - lastStatWarn > 10 then
		lastStatWarn = os.clock()
		notify("STATS", "อัปสเตตัสไม่สำเร็จ (ทุกวิธีไม่ผ่าน)", true)
	end
	return false
end

-- ================= WATER PAD & FLY =================
local oldPad = Workspace:FindFirstChild("NeonWaterWalkPad")
if oldPad then oldPad:Destroy() end
local WaterPad = new("Part", {
	Name = "NeonWaterWalkPad",
	Size = Vector3.new(28, 1, 28),
	Anchored = true,
	CanCollide = false,
	Transparency = 1,
}, Workspace)

local function seaLevel()
	local w = Workspace:FindFirstChild("Water")
	if w and w:IsA("BasePart") then
		local y = w.Position.Y + w.Size.Y / 2
		if math.abs(y) <= 100 then return y end
	end
	return 0
end

local flyGyro, flyVel
local function setFly(enabled)
	local _, hrp, hum = getRig()
	if enabled then
		if not (hrp and hum) then
			Config.Fly = false
			if setters.Fly then setters.Fly(false, true) end
			notify("FLY", "ยังไม่มีตัวละคร", true)
			return
		end
		if flyGyro then flyGyro:Destroy() end
		if flyVel then flyVel:Destroy() end
		Config.Fly = true
		hum.PlatformStand = true
		flyGyro = new("BodyGyro", { P = 9e4, MaxTorque = Vector3.new(9e9, 9e9, 9e9), CFrame = hrp.CFrame }, hrp)
		flyVel = new("BodyVelocity", { Velocity = Vector3.zero, MaxForce = Vector3.new(9e9, 9e9, 9e9) }, hrp)
		notify("FLY ENABLED", "บังคับทิศทางตามกล้อง + ปุ่มเดิน", false)
	else
		Config.Fly = false
		if flyGyro then flyGyro:Destroy() flyGyro = nil end
		if flyVel then flyVel:Destroy() flyVel = nil end
		if hum then hum.PlatformStand = false end
	end
end

-- ================= MOB / BOSS / HITBOX =================
local function isBossModel(model)
	local a = model:GetAttribute("IsBoss")
	if a == true then return true end
	if a == false then return false end
	local n = string.lower(model.Name)
	return string.find(n, "boss", 1, true) or string.find(n, "admiral", 1, true) or string.find(n, "king", 1, true) or string.find(n, "lord", 1, true)
end

local function enemyMatches(mob)
	return mob:IsA("Model") and (Config.SelectedMob == "All" or mob.Name == Config.SelectedMob)
end

local function countAliveMobs()
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return 0 end
	local count = 0
	for _, mob in ipairs(enemies:GetChildren()) do
		if enemyMatches(mob) then
			local hum = mob:FindFirstChildOfClass("Humanoid")
			local hrp = mob:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hum.Health > 0 then count += 1 end
		end
	end
	return count
end

local function getClosestMob(bossOnly)
	local enemies = Workspace:FindFirstChild("Enemies")
	local _, hrp = getRig()
	if not enemies or not hrp then return nil end
	local best, bestDist = nil, math.huge
	for _, mob in ipairs(enemies:GetChildren()) do
		if mob:IsA("Model") then
			local ok
			if bossOnly then
				ok = (Config.BossName == "All" and isBossModel(mob)) or (mob.Name == Config.BossName)
			else
				ok = (Config.SelectedMob == "All" or mob.Name == Config.SelectedMob)
			end
			if ok then
				local mHrp = mob:FindFirstChild("HumanoidRootPart")
				local mHum = mob:FindFirstChildOfClass("Humanoid")
				if mHrp and mHum and mHum.Health > 0 then
					local d = (mHrp.Position - hrp.Position).Magnitude
					if d < bestDist then best, bestDist = mob, d end
				end
			end
		end
	end
	return best
end

local function bringNearbyMobs(centerPos)
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return end
	for _, mob in ipairs(enemies:GetChildren()) do
		if enemyMatches(mob) then
			local mHrp = mob:FindFirstChild("HumanoidRootPart")
			local mHum = mob:FindFirstChildOfClass("Humanoid")
			if mHrp and mHum and mHum.Health > 0 and (mHrp.Position - centerPos).Magnitude <= 140 then
				mHrp.CanCollide = false
				mHrp.CFrame = CFrame.new(centerPos + Vector3.new(0, 0, -3.5))
			end
		end
	end
end

local origHitbox = setmetatable({}, { __mode = "k" })
local function setHitbox(hrp, enabled, size)
	if not (hrp and hrp:IsA("BasePart")) then return end
	if enabled then
		if not origHitbox[hrp] then origHitbox[hrp] = { hrp.Size, hrp.Transparency } end
		hrp.Size = Vector3.new(size, size, size)
		hrp.Transparency = 0.75
		hrp.CanCollide = false
	elseif origHitbox[hrp] then
		hrp.Size = origHitbox[hrp][1]
		hrp.Transparency = origHitbox[hrp][2]
		origHitbox[hrp] = nil
	end
end

local function updateMobHitbox()
	local enemies = Workspace:FindFirstChild("Enemies")
	if not enemies then return end
	for _, mob in ipairs(enemies:GetChildren()) do
		setHitbox(mob:FindFirstChild("HumanoidRootPart"), Config.MobHitbox, Config.MobHitboxSize)
	end
end

local function applyPlayerHitbox()
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			setHitbox(pl.Character:FindFirstChild("HumanoidRootPart"), Config.PlayerHitbox, Config.PlayerHitboxSize)
		end
	end
end

local function killAllMobsOnce()
	local enemies = Workspace:FindFirstChild("Enemies")
	local _, hrp, hum = getRig()
	if not enemies or not hrp or not hum then return end
	equipWeapon()
	for _, mob in ipairs(enemies:GetChildren()) do
		if not Config.KillAllMobs or not alive then break end
		local mHrp = mob:FindFirstChild("HumanoidRootPart")
		local mHum = mob:FindFirstChildOfClass("Humanoid")
		if mHrp and mHum and mHum.Health > 0 then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = mHrp.CFrame * CFrame.new(0, Config.FarmDistance, 0)
			if Config.BringMob then bringNearbyMobs(mHrp.Position) end
			triggerAttack(mob)
			task.wait(0.06)
		end
	end
end

-- ================= TELEPORT =================
local function tpToQuery(queryText)
	local char, hrp = getRig()
	if not hrp then return end
	local q = string.lower(queryText or "")
	if q == "" then
		notify("TP WARN", "พิมพ์ชื่อเกาะ จุด หรือ NPC ที่ต้องการวาร์ป", true)
		return
	end

	local searchRoots = {}
	for _, folderName in ipairs({ "Map", "Islands", "Locations", "NPCs", "Shops", "Spawns", "Checkpoints" }) do
		local f = Workspace:FindFirstChild(folderName)
		if f then table.insert(searchRoots, f) end
	end
	table.insert(searchRoots, Workspace)

	for _, root in ipairs(searchRoots) do
		for _, obj in ipairs(root:GetDescendants()) do
			if string.find(string.lower(obj.Name), q, 1, true) and not (char and obj:IsDescendantOf(char)) then
				local part
				if obj:IsA("BasePart") then
					part = obj
				elseif obj:IsA("Model") then
					part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
				end
				if part then
					hrp.CFrame = part.CFrame * CFrame.new(0, 5, 0)
					notify("TELEPORT", "วาร์ปไปที่ " .. obj.Name .. " แล้ว", false)
					return
				end
			end
		end
	end
	notify("TP NOT FOUND", "ไม่พบจุด/เกาะ '" .. queryText .. "'", true)
end

local function saveCurrentPos()
	local _, hrp = getRig()
	if hrp then
		Config.SavedCFrame = hrp.CFrame
		notify("POS SAVED", "บันทึกพิกัดปัจจุบันเรียบร้อย", false)
	end
end

local function tpToSavedPos()
	local _, hrp = getRig()
	if hrp and Config.SavedCFrame then
		hrp.CFrame = Config.SavedCFrame
		notify("TP SAVED", "วาร์ปกลับพิกัดที่เซฟไว้แล้ว", false)
	else
		notify("NO SAVED POS", "ยังไม่ได้บันทึกพิกัดไว้", true)
	end
end

-- ================= PVP =================
local function runKillAuraPvp()
	local _, hrp = getRig()
	if not hrp then return end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			local tHrp = pl.Character:FindFirstChild("HumanoidRootPart")
			local tHum = pl.Character:FindFirstChildOfClass("Humanoid")
			if tHrp and tHum and tHum.Health > 0 and (tHrp.Position - hrp.Position).Magnitude <= Config.AuraRange then
				tHrp.CanCollide = false
				tHrp.CFrame = hrp.CFrame * CFrame.new(0, 0, -4.5)
				triggerAttack(pl.Character)
			end
		end
	end
end

local function pullPlayerToWater(targetPlayer)
	if not targetPlayer or targetPlayer == LocalPlayer then return end
	local tChar = targetPlayer.Character
	local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart")
	if not tHrp then
		notify("TARGET ERROR", "ไม่พบตัวผู้เล่นเป้าหมาย", true)
		return
	end
	tHrp.CFrame = CFrame.new(tHrp.Position.X, -8, tHrp.Position.Z)
	notify("WATER PULL", "ดึง " .. targetPlayer.Name .. " ลงน้ำแล้ว", false)
end

local function tpAndHitPlayer(targetPlayer)
	if not targetPlayer or targetPlayer == LocalPlayer then return end
	local _, hrp = getRig()
	local tChar = targetPlayer.Character
	local tHrp = tChar and tChar:FindFirstChild("HumanoidRootPart")
	local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
	if hrp and tHrp then
		hrp.CFrame = tHrp.CFrame * CFrame.new(0, 0, 3.5)
		for _ = 1, 8 do
			triggerAttack(tChar)
			task.wait(0.05)
		end
		if tHum and tHum.Health > 0 then
			pcall(function() tHum:TakeDamage(25) end)
		end
		notify("RANGE STRIKE", "วาร์ปตี " .. targetPlayer.Name .. " แล้ว", false)
	end
end

-- ================= ESP =================
local EspFolder = new("Folder", { Name = "NeonEspOverlay" }, ScreenGui)
local espEntries = {} -- key = Instance

local function destroyEntry(entry)
	if entry.Billboard then entry.Billboard:Destroy() end
	if entry.Highlight then entry.Highlight:Destroy() end
end

local function clearEsp()
	for _, entry in pairs(espEntries) do destroyEntry(entry) end
	table.clear(espEntries)
end

local function getOrCreateEsp(key, adornee, labelText, color, modelForHighlight)
	if not adornee or not adornee.Parent then return end
	local entry = espEntries[key]
	if not entry then
		local bb = new("BillboardGui", {
			Name = "EspTag",
			Adornee = adornee,
			Size = UDim2.new(0, 175, 0, 34),
			StudsOffset = Vector3.new(0, 3.2, 0),
			AlwaysOnTop = true,
		}, EspFolder)
		local txt = new("TextLabel", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			TextColor3 = color,
			TextStrokeTransparency = 0.15,
			TextStrokeColor3 = Color3.fromRGB(5, 3, 10),
			Font = Enum.Font.GothamBold,
			TextSize = 11,
		}, bb)
		local hl
		if modelForHighlight and modelForHighlight:IsA("Model") then
			hl = new("Highlight", {
				Adornee = modelForHighlight,
				FillColor = color,
				OutlineColor = color,
				FillTransparency = 0.78,
				OutlineTransparency = 0.2,
			}, EspFolder)
		end
		entry = { Billboard = bb, Label = txt, Highlight = hl }
		espEntries[key] = entry
	end

	local _, myHrp = getRig()
	local dist = myHrp and math.floor((adornee.Position - myHrp.Position).Magnitude) or 0
	entry.Label.TextColor3 = color
	entry.Label.Text = string.format("%s [%d]", labelText, dist)
end

local function updateEsp()
	if not Config.EspEnabled then
		if next(espEntries) then clearEsp() end
		return
	end
	local active = {}

	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			local hrp = pl.Character:FindFirstChild("HumanoidRootPart")
			local hum = pl.Character:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hum.Health > 0 then
				active[pl.Character] = true
				getOrCreateEsp(pl.Character, hrp, string.format("[P] %s | %dHP", pl.DisplayName, math.floor(hum.Health)), Palette.EspPlayer, pl.Character)
			end
		end
	end

	local enemies = Workspace:FindFirstChild("Enemies")
	if enemies then
		for _, mob in ipairs(enemies:GetChildren()) do
			if mob:IsA("Model") then
				local hrp = mob:FindFirstChild("HumanoidRootPart")
				local hum = mob:FindFirstChildOfClass("Humanoid")
				if hrp and hum and hum.Health > 0 then
					local boss = isBossModel(mob)
					active[mob] = true
					getOrCreateEsp(mob, hrp, string.format("%s %s | %dHP", boss and "[BOSS]" or "[MOB]", mob.Name, math.floor(hum.Health)), boss and Palette.EspBoss or Palette.EspMob, mob)
				end
			end
		end
	end

	for _, obj in ipairs(Workspace:GetChildren()) do
		if obj:IsA("Tool") or (obj:IsA("Model") and string.find(string.lower(obj.Name), "fruit", 1, true)) then
			local part = obj:IsA("Tool") and obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart", true)
			if part then
				active[obj] = true
				getOrCreateEsp(obj, part, "[FRUIT] " .. tostring(obj:GetAttribute("FruitName") or obj.Name), Palette.EspFruit, obj:IsA("Model") and obj or nil)
			end
		end
	end

	for key, entry in pairs(espEntries) do
		if not active[key] then
			destroyEntry(entry)
			espEntries[key] = nil
		end
	end
end

-- ================= EXPLOIT / SHOP / SPAWN / MISC =================
local cdCache, cdScan = {}, 0
local function zeroCooldowns()
	local now = os.clock()
	if now - cdScan > 5 then
		cdScan = now
		table.clear(cdCache)
		local char = select(1, getRig())
		for _, root in ipairs({ ReplicatedStorage, char }) do
			if root then
				for _, obj in ipairs(root:GetDescendants()) do
					if obj:IsA("NumberValue") or obj:IsA("IntValue") then
						local n = string.lower(obj.Name)
						if string.find(n, "cooldown", 1, true) or n == "cd" then
							cdCache[#cdCache + 1] = obj
						end
					end
				end
			end
		end
	end
	for _, v in ipairs(cdCache) do
		if v.Parent then pcall(function() v.Value = 0 end) end
	end
end

local function setNoCooldown(v)
	Config.NoCooldown = v
	if v then
		cdScan = 0
		zeroCooldowns()
	end
	notify("SKILL / CD", v and "เปิดรีเซ็ตคูลดาวน์สกิลแล้ว" or "ปิดโหมดสกิลแล้ว", false)
end

local function callRemote(rem, ...)
	if not rem then return false, "ไม่พบ remote" end
	local args = table.pack(...)
	if rem:IsA("RemoteFunction") then
		return pcall(function() return rem:InvokeServer(unpack(args, 1, args.n)) end)
	end
	return pcall(function() rem:FireServer(unpack(args, 1, args.n)) end)
end

local function spawnFruit()
	task.spawn(function()
		local cap = Captured["RandomFruitRequest"] or Captured["BFRandom"]
		if cap and replayCaptured(cap) then
			notify("FRUIT", "ส่งคำสั่งสุ่มผลที่จับไว้แล้ว", false)
			return
		end
		local rem = Remotes and (Remotes:FindFirstChild("RandomFruitRequest") or Remotes:FindFirstChild("BFRandom"))
		local ok, res = callRemote(rem)
		notify("FRUIT", rem and (rem.Name .. " -> " .. tostring(res)) or "ไม่พบ remote สุ่มผล", not rem or not ok)
	end)
end

-- ใช้แต้มสเตตัสที่มีทั้งหมดลง Config.StatTarget (เลเวล/XP ฝั่งเซิร์ฟเวอร์ ปั๊มจาก client ไม่ได้)
local function boostLevelOrStats()
	task.spawn(function()
		local stat = Config.StatTarget
		local n = 0
		while alive and (pv("AvailablePoints") or 0) > 0 and n < 400 do
			if not addStatPoint(stat) then break end
			n += 1
			task.wait(0.08)
		end
		notify("STAT BOOST", n > 0 and ("อัป " .. stat .. " +" .. n .. " แต้ม") or "ไม่มีแต้มให้อัป หรืออัปไม่สำเร็จ", n == 0)
	end)
end

-- ฝั่ง client เท่านั้น (เซิร์ฟเวอร์ไม่อ่านค่าพวกนี้)
local function boostDamage()
	local char = select(1, getRig())
	if char then
		char:SetAttribute("DamageMultiplier", 999)
		char:SetAttribute("Damage", 999999)
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("NumberValue") or d:IsA("IntValue") then
				local n = string.lower(d.Name)
				if string.find(n, "damage", 1, true) or string.find(n, "dmg", 1, true) or string.find(n, "power", 1, true) then
					pcall(function() d.Value *= 10 end)
				end
			end
		end
	end
	notify("DAMAGE BOOST", "ตั้งค่าเฉพาะฝั่งเรา (เซิร์ฟเวอร์ไม่รับ)", true)
end

local function spawnEntity(kind)
	local _, hrp = getRig()
	if not hrp then return end
	local capMap = { boat = "BoatRequest", sword = "SwordDealerRequest" }
	local cap = capMap[kind] and Captured[capMap[kind]]
	if cap and replayCaptured(cap) then
		notify("SPAWN: " .. string.upper(kind), "ส่งคำสั่งที่จับไว้ของเกมแล้ว", false)
		return
	end
	for _, folderName in ipairs({ "Boats", "Ships", "Enemies", "Mobs", "Bosses", "Swords", "Weapons", "Items" }) do
		local f = ReplicatedStorage:FindFirstChild(folderName, true)
		if f then
			local first = f:FindFirstChildWhichIsA("Model") or f:FindFirstChildWhichIsA("Tool")
			if first then
				pcall(function()
					local clone = first:Clone()
					if clone:IsA("Model") then
						clone:PivotTo(hrp.CFrame * CFrame.new(0, 2, -12))
						clone.Parent = Workspace
					elseif clone:IsA("Tool") then
						clone.Parent = LocalPlayer:FindFirstChild("Backpack")
					end
				end)
				notify("SPAWN: " .. string.upper(kind), "เสก " .. first.Name .. " (เห็นเฉพาะฝั่งเรา)", true)
				return
			end
		end
	end
	if capMap[kind] then
		notify("SPAWN: " .. string.upper(kind), "ซื้อ/เสกด้วยมือ 1 ครั้งก่อน สคริปต์จะจำคำสั่งไว้", true)
	else
		notify("SPAWN: " .. string.upper(kind), "ไม่มี template ให้เสก", true)
	end
end

local function buyOrUnlock(itemName)
	local target = (itemName and itemName ~= "") and itemName or Config.ShopTarget
	local lower = string.lower(target)
	task.spawn(function()
		if string.find(lower, "buso", 1, true) or string.find(lower, "haki", 1, true) or string.find(lower, "เกราะ", 1, true) then
			local comm = Remotes and Remotes:FindFirstChild("CommF_")
			local _, res = callRemote(comm, "BuyHaki", "Buso")
			callRemote(Remotes and Remotes:FindFirstChild("EquipBuso"))
			notify("REMOTE SHOP", "BuyHaki -> " .. tostring(res), comm == nil)
		elseif string.find(lower, "fruit", 1, true) or string.find(lower, "สุ่ม", 1, true) then
			spawnFruit()
		else
			local rem = Remotes and Remotes:FindFirstChild("FightStyleRequest")
			local ok, res = callRemote(rem, target)
			notify("REMOTE SHOP", rem and ("'" .. target .. "' -> " .. tostring(res)) or "ไม่พบ remote ร้านค้า", not rem or not ok)
		end
	end)
end

local function applyFpsBoost()
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("ParticleEmitter") or obj:IsA("Trail") or obj:IsA("Beam") then
			pcall(function() obj.Enabled = false end)
		elseif obj:IsA("BasePart") and obj.Material == Enum.Material.Glass then
			pcall(function() obj.Material = Enum.Material.SmoothPlastic end)
		end
	end
	notify("FPS BOOST", "ลดเอฟเฟกต์หนักในแมพแล้ว", false)
end

local function serverHop()
	notify("SERVER HOP", "กำลังย้ายเซิร์ฟเวอร์...", false)
	task.spawn(function()
		local ok = pcall(function()
			local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
			local body
			if request then
				local r = request({ Url = url, Method = "GET" })
				body = r and r.Body
			end
			if not body then body = game:HttpGet(url) end
			local data = HttpService:JSONDecode(body)
			for _, s in ipairs(data.data or {}) do
				if s.id ~= game.JobId and s.playing < s.maxPlayers then
					TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, LocalPlayer)
					return
				end
			end
			error("no server")
		end)
		if not ok then
			pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
		end
	end)
end

-- ================= CONFIG FILE =================
local configFile = "NeonOverdriveV5_Config.json"
local origWalkSpeed
local function snapshotConfig()
	local t = {}
	for k, v in pairs(Config) do
		local tv = type(v)
		if k ~= "Fly" and (tv == "boolean" or tv == "number" or tv == "string") then t[k] = v end
	end
	return t
end

local function saveConfigToFile()
	if type(writefile) ~= "function" then
		notify("CONFIG WARN", "Executor นี้ไม่รองรับ writefile", true)
		return
	end
	local ok = pcall(function() writefile(configFile, HttpService:JSONEncode(snapshotConfig())) end)
	if ok then notify("CONFIG SAVED", "บันทึกค่าลงไฟล์แล้ว", false)
	else notify("CONFIG WARN", "บันทึกไฟล์ไม่สำเร็จ", true) end
end

local function loadConfigFromFile()
	if not (type(isfile) == "function" and type(readfile) == "function" and isfile(configFile)) then
		notify("CONFIG WARN", "ไม่พบไฟล์บันทึกค่า", true)
		return
	end
	local ok, decoded = pcall(function() return HttpService:JSONDecode(readfile(configFile)) end)
	if ok and type(decoded) == "table" then
		for k, v in pairs(decoded) do
			if k ~= "Fly" and Config[k] ~= nil and type(v) == type(Config[k]) then
				Config[k] = v
				if setters[k] then setters[k](v, true) end
			end
		end
		updateMobHitbox()
		applyPlayerHitbox()
		if not Config.Speed and origWalkSpeed then
			local _, _, hum = getRig()
			if hum then hum.WalkSpeed = origWalkSpeed end
			origWalkSpeed = nil
		end
		notify("CONFIG LOADED", "โหลดค่าที่บันทึกไว้แล้ว", false)
	else
		notify("CONFIG WARN", "ไฟล์ค่าเสียหาย อ่านไม่ได้", true)
	end
end

-- ================= REMOTE LOGGER =================
local LogLines, logDirty = {}, false
local logTextBoxRef
local hooked = false

local function formatArgs(args)
	local parts = {}
	for i = 1, math.min(args.n or #args, 4) do
		local v = args[i]
		if typeof(v) == "Instance" then table.insert(parts, v.Name .. ":" .. v.ClassName)
		elseif type(v) == "table" then table.insert(parts, "{table}")
		else table.insert(parts, tostring(v)) end
	end
	return table.concat(parts, ", ")
end

local function setupRemoteLogger()
	if hooked or not hookmetamethod then return end
	hooked = true
	local old
	local function handler(self, ...)
		local method = getnamecallmethod()
		if alive and (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
			local cn = self.ClassName
			if cn == "RemoteEvent" or cn == "RemoteFunction" then
				local mine = (checkcaller and checkcaller()) or false
				local nm = self.Name
				local packed
				if not mine and (CAPTURE[nm] or nm == "CommF_") then
					packed = table.pack(...)
					if CAPTURE[nm] then
						Captured[nm] = { remote = self, method = method, args = packed }
						if nm == "StartQuest" or nm == "QuestRequest" then Captured.Quest = Captured[nm] end
					elseif packed[1] == "StartQuest" then
						Captured.Quest = { remote = self, method = method, args = packed }
					end
				end
				if Config.LoggerEnabled then
					table.insert(LogLines, 1, string.format("[%s%s] %s(%s)", mine and "S:" or "G:", method, nm, formatArgs(packed or table.pack(...))))
					if #LogLines > 60 then table.remove(LogLines) end
					logDirty = true
				end
			end
		end
		return old(self, ...)
	end
	old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(handler) or handler)
end

-- ================= LOOPS & INPUT =================
track(LocalPlayer.Idled:Connect(function()
	if Config.AntiAfk then
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.zero)
	end
end))

track(LocalPlayer.CharacterAdded:Connect(function()
	flyGyro, flyVel = nil, nil
	if Config.Fly then
		Config.Fly = false
		if setters.Fly then setters.Fly(false, true) end
	end
end))

-- combat loop (ตัวเดียว ไม่มี while ซ้อน)
do
	local escapeUntil, lastEscape = 0, 0
	local target, lastPick = nil, 0
	local function alivePart(m)
		if not (m and m.Parent) then return false end
		local h = m:FindFirstChildOfClass("Humanoid")
		local r = m:FindFirstChild("HumanoidRootPart")
		return h ~= nil and r ~= nil and h.Health > 0
	end

	task.spawn(function()
		while alive do
			task.wait(0.05)
			local _, hrp, hum = getRig()
			if hrp and hum and hum.Health > 0 then
				local now = os.clock()
				if Config.LowHpEscape and hum.MaxHealth > 0 and (hum.Health / hum.MaxHealth) <= 0.25 and now - lastEscape > 2.5 then
					lastEscape = now
					escapeUntil = now + 2.5
					hrp.CFrame = hrp.CFrame + Vector3.new(0, 120, 0)
				end

				if now >= escapeUntil then
					if Config.AutoBoss or Config.AutoFarm then
						if not alivePart(target) or now - lastPick > 1 then
							lastPick = now
							target = (Config.AutoBoss and getClosestMob(true)) or (Config.AutoFarm and getClosestMob(false)) or nil
						end
					else
						target = nil
					end

					if target and alivePart(target) then
						local mHrp = target.HumanoidRootPart
						equipWeapon()
						hrp.AssemblyLinearVelocity = Vector3.zero
						hrp.CFrame = CFrame.lookAt(mHrp.Position + Vector3.new(0, Config.FarmDistance, 0), mHrp.Position)
						if Config.BringMob then bringNearbyMobs(mHrp.Position) end
					elseif Config.KillAllMobs then
						killAllMobsOnce()
					elseif Config.BringMob then
						bringNearbyMobs(hrp.Position)
					end
				end
				if Config.AutoAttack then triggerAttack(target) end
			end
		end
	end)
end

-- utility loop
task.spawn(function()
	local lastBuso, lastQuest, lastQuestWarn, lastBoat = 0, 0, 0, 0
	while alive do
		task.wait(0.4)
		local now = os.clock()

		if Config.AutoBuso and Remotes and pv("HasBuso") == true and now - lastBuso > 3 then
			lastBuso = now
			local eq = Remotes:FindFirstChild("EquipBuso")
			if eq and eq:IsA("RemoteEvent") then pcall(function() eq:FireServer() end) end
		end

		if Config.AutoQuest and now - lastQuest > 4 then
			lastQuest = now
			local pg = LocalPlayer:FindFirstChild("PlayerGui")
			local main = pg and pg:FindFirstChild("Main")
			local q = main and main:FindFirstChild("Quest")
			if not (q and q.Visible) then
				if Captured.Quest then
					replayCaptured(Captured.Quest)
				elseif now - lastQuestWarn > 20 then
					lastQuestWarn = now
					notify("AUTO QUEST", "รับเควสด้วยมือ 1 ครั้ง สคริปต์จะจำคำสั่งไว้ใช้ซ้ำ", true)
				end
			end
		end

		if Config.AutoStats and (pv("AvailablePoints") or 0) > 0 then
			addStatPoint(Config.StatTarget)
		end

		if Config.AutoCollectFruit then
			local _, hrp = getRig()
			if hrp then
				for _, obj in ipairs(Workspace:GetChildren()) do
					if obj:IsA("Tool") then
						local part = obj:FindFirstChild("Handle")
						if part then
							hrp.CFrame = part.CFrame * CFrame.new(0, 2, 0)
							task.wait(0.1)
						end
					end
				end
			end
		end

		if Config.SpamBoat and now - lastBoat > 2 then
			lastBoat = now
			spawnEntity("boat")
		end
		if Config.NoCooldown then zeroCooldowns() end
		if Config.MobHitbox then updateMobHitbox() end
		if Config.PlayerHitbox then applyPlayerHitbox() end
		if logDirty and logTextBoxRef then
			logDirty = false
			logTextBoxRef.Text = table.concat(LogLines, "\n")
		end
	end
end)

do
	local lastEsp, lastAura = 0, 0
	track(RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local char, hrp, hum = getRig()
		if char and hrp and hum then
			if Config.WalkOnWater then
				local sy = seaLevel()
				WaterPad.Position = Vector3.new(hrp.Position.X, sy - 0.5, hrp.Position.Z)
				WaterPad.CanCollide = (hrp.Position.Y >= sy - 3)
			else
				WaterPad.CanCollide = false
			end

			if Config.Fly and flyVel and flyGyro and flyVel.Parent then
				local cam = Workspace.CurrentCamera
				local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
				local moveDir = Vector3.zero
				if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveDir += look end
				if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveDir -= look end
				if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveDir -= right end
				if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveDir += right end
				if UserInputService:IsKeyDown(Enum.KeyCode.Space) then moveDir += Vector3.new(0, 1, 0) end
				if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then moveDir -= Vector3.new(0, 1, 0) end
				if moveDir.Magnitude == 0 and hum.MoveDirection.Magnitude > 0 then
					-- จอยมือถือ: แปลงทิศจอยเป็นทิศตามกล้อง (ขึ้น/ลงตามมุมกล้อง)
					local flatLook = Vector3.new(look.X, 0, look.Z)
					local flatRight = Vector3.new(right.X, 0, right.Z)
					if flatLook.Magnitude > 0.01 and flatRight.Magnitude > 0.01 then
						local md = hum.MoveDirection
						moveDir = look * md:Dot(flatLook.Unit) + right * md:Dot(flatRight.Unit)
					else
						moveDir = hum.MoveDirection
					end
				end
				flyVel.Velocity = moveDir.Magnitude > 0 and (moveDir.Unit * Config.FlySpeed) or Vector3.zero
				flyGyro.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + look)
			end

			if Config.KillAuraPvp and now - lastAura > 0.1 then
				lastAura = now
				runKillAuraPvp()
			end
		end
		if now - lastEsp > 0.2 then
			lastEsp = now
			updateEsp()
		end
	end))
end

track(RunService.Stepped:Connect(function()
	local char, _, hum = getRig()
	if not char then return end
	if Config.NoClip then
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide = false end
		end
	end
	if Config.Speed and hum then
		if not origWalkSpeed then origWalkSpeed = hum.WalkSpeed end
		hum.WalkSpeed = Config.WalkSpeed
	end
end))

-- ================= UI : WINDOW =================
local Main = new("Frame", {
	Name = "MainWindow",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.fromOffset(540, 350),
	BackgroundColor3 = Palette.Bg,
	BorderSizePixel = 0,
	Active = true,
}, ScreenGui)
round(Main, 12)
do
	local s = stroke(Main, Color3.new(1, 1, 1), 1.4, 0.1)
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Palette.NeonBright),
			ColorSequenceKeypoint.new(1, Palette.NeonSoft),
		}),
		Rotation = 45,
	}, s)
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Palette.BgTop),
			ColorSequenceKeypoint.new(1, Palette.Bg),
		}),
		Rotation = 90,
	}, Main)
end

local uiScale = new("UIScale", { Scale = 1 }, Main)
do
	local function fit()
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local vp = cam.ViewportSize
		uiScale.Scale = math.clamp(math.min(vp.X / 600, vp.Y / 400), 0.55, 1)
	end
	fit()
	if Workspace.CurrentCamera then
		track(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit))
	end
end

local function makeDraggable(handle, target, scaleObj, onTap)
	local dragging, moved, startPos, startUi = false, false, nil, nil
	track(handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved = true, false
			startPos = input.Position
			startUi = target.Position
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					c:Disconnect()
					if not moved and onTap then onTap() end
				end
			end)
		end
	end))
	track(UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - startPos
			if d.Magnitude > 5 then moved = true end
			if moved then
				local sc = scaleObj and scaleObj.Scale or 1
				target.Position = UDim2.new(startUi.X.Scale, startUi.X.Offset + d.X / sc, startUi.Y.Scale, startUi.Y.Offset + d.Y / sc)
			end
		end
	end))
end

-- top bar
local Top = new("Frame", {
	Size = UDim2.new(1, 0, 0, 42),
	BackgroundColor3 = Palette.Panel,
	BorderSizePixel = 0,
}, Main)
round(Top, 12)
new("Frame", { -- เติมมุมล่างของ Top ให้เป็นเหลี่ยม
	Size = UDim2.new(1, 0, 0, 12),
	Position = UDim2.new(0, 0, 1, -12),
	BackgroundColor3 = Palette.Panel,
	BorderSizePixel = 0,
}, Top)
new("Frame", { -- เส้นแบ่งใต้ Top
	Size = UDim2.new(1, 0, 0, 1),
	Position = UDim2.new(0, 0, 1, 0),
	BackgroundColor3 = Palette.Neon,
	BackgroundTransparency = 0.6,
	BorderSizePixel = 0,
}, Top)
round(new("Frame", {
	Size = UDim2.fromOffset(8, 8),
	Position = UDim2.new(0, 16, 0.5, -4),
	BackgroundColor3 = Palette.NeonBright,
	BorderSizePixel = 0,
}, Top), 4)
new("TextLabel", {
	Size = UDim2.new(1, -120, 1, 0),
	Position = UDim2.new(0, 32, 0, 0),
	BackgroundTransparency = 1,
	RichText = true,
	Text = 'NEON OVERDRIVE  <font color="rgb(198,98,255)">V7</font>',
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Palette.Text,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
}, Top)

local HideBtn = new("TextButton", {
	Size = UDim2.fromOffset(28, 28),
	Position = UDim2.new(1, -38, 0.5, -14),
	BackgroundColor3 = Palette.Card,
	Text = "×",
	TextColor3 = Palette.NeonBright,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	AutoButtonColor = false,
}, Top)
round(HideBtn, 7)
stroke(HideBtn, Palette.Neon, 1, 0.6)
HideBtn.MouseButton1Click:Connect(function() Main.Visible = false end)

makeDraggable(Top, Main, uiScale)

-- floating button
local FloatBtn = new("TextButton", {
	Size = UDim2.fromOffset(42, 42),
	Position = UDim2.new(0, 14, 0.3, 0),
	BackgroundColor3 = Palette.Panel,
	Text = "N",
	TextColor3 = Palette.NeonBright,
	Font = Enum.Font.GothamBlack,
	TextSize = 18,
	AutoButtonColor = false,
}, ScreenGui)
round(FloatBtn, 21)
stroke(FloatBtn, Palette.NeonBright, 1.4, 0.15)
makeDraggable(FloatBtn, FloatBtn, nil, function() Main.Visible = not Main.Visible end)

-- sidebar
local Side = new("Frame", {
	Size = UDim2.new(0, 110, 1, -52),
	Position = UDim2.new(0, 8, 0, 48),
	BackgroundTransparency = 1,
}, Main)
local TabHolder = new("Frame", { Size = UDim2.new(1, 0, 1, -50), BackgroundTransparency = 1 }, Side)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, TabHolder)

local StatusCard = new("Frame", {
	Size = UDim2.new(1, 0, 0, 42),
	Position = UDim2.new(0, 0, 1, -42),
	BackgroundColor3 = Palette.Card,
	BorderSizePixel = 0,
}, Side)
round(StatusCard, 8)
stroke(StatusCard, Palette.Neon, 1, 0.65)
local StatusMob = new("TextLabel", {
	Size = UDim2.new(1, -16, 0, 18),
	Position = UDim2.new(0, 8, 0, 4),
	BackgroundTransparency = 1,
	Text = "TARGET: All",
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Palette.Muted,
	Font = Enum.Font.Code,
	TextSize = 10,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, StatusCard)
local StatusAlive = new("TextLabel", {
	Size = UDim2.new(1, -16, 0, 18),
	Position = UDim2.new(0, 8, 0, 21),
	BackgroundTransparency = 1,
	Text = "ALIVE: 0",
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Palette.NeonBright,
	Font = Enum.Font.Code,
	TextSize = 10,
}, StatusCard)

task.spawn(function()
	while alive and ScreenGui.Parent do
		StatusMob.Text = "TARGET: " .. Config.SelectedMob
		StatusAlive.Text = "ALIVE: " .. countAliveMobs() .. "  PTS:" .. tostring(pv("AvailablePoints") or "-")
		task.wait(0.6)
	end
end)

new("Frame", { -- เส้นแบ่ง sidebar / content
	Size = UDim2.new(0, 1, 1, -62),
	Position = UDim2.new(0, 124, 0, 52),
	BackgroundColor3 = Palette.Neon,
	BackgroundTransparency = 0.7,
	BorderSizePixel = 0,
}, Main)

local Content = new("Frame", {
	Size = UDim2.new(1, -140, 1, -56),
	Position = UDim2.new(0, 132, 0, 50),
	BackgroundTransparency = 1,
}, Main)

-- ================= UI : COMPONENTS =================
local pages, tabButtons = {}, {}
local orderOf = {}
local function nextOrder(parent)
	orderOf[parent] = (orderOf[parent] or 0) + 1
	return orderOf[parent]
end

local function buildPage(name)
	local sf = new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Palette.NeonBright,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
	}, Content)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
	new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, sf)
	pages[name] = sf
	return sf
end

local function openTab(name)
	for k, p in pairs(pages) do p.Visible = (k == name) end
	for k, b in pairs(tabButtons) do
		local act = (k == name)
		TweenService:Create(b.btn, TweenInfo.new(0.12), {
			BackgroundColor3 = act and Palette.NeonSoft or Palette.Card,
			TextColor3 = act and Palette.Text or Palette.Muted,
		}):Play()
		b.bar.Visible = act
	end
end

do
	local tabNames = { "FARM", "PVP", "SPAWN", "TP", "SHOP", "LOG" }
	for i, name in ipairs(tabNames) do
		local b = new("TextButton", {
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = i,
			BackgroundColor3 = Palette.Card,
			Text = name,
			TextColor3 = Palette.Muted,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			AutoButtonColor = false,
		}, TabHolder)
		round(b, 8)
		local bar = new("Frame", {
			Size = UDim2.new(0, 3, 1, -12),
			Position = UDim2.new(0, 4, 0, 6),
			BackgroundColor3 = Palette.NeonBright,
			BorderSizePixel = 0,
			Visible = false,
		}, b)
		round(bar, 2)
		tabButtons[name] = { btn = b, bar = bar }
		b.MouseButton1Click:Connect(function() openTab(name) end)
		buildPage(name)
	end
end

local function section(parent, text)
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = string.upper(text),
		TextColor3 = Palette.Muted,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		LayoutOrder = nextOrder(parent),
	}, parent)
end

local function hoverFx(btn, base, over)
	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = over }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = base }):Play()
	end)
end

local function makeCard(parent, height)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Palette.Card,
		BorderSizePixel = 0,
		LayoutOrder = nextOrder(parent),
	}, parent)
	round(row, 8)
	stroke(row, Palette.Neon, 1, 0.65)
	return row
end

local function rowLabel(row, text, w, y, h)
	return new("TextLabel", {
		Size = UDim2.new(w or 1, -20, 0, h or 34),
		Position = UDim2.new(0, 12, 0, y or 0),
		BackgroundTransparency = 1,
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Palette.Text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)
end

local function toggle(parent, text, key, onChange)
	local row = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Palette.Card,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = nextOrder(parent),
	}, parent)
	round(row, 8)
	stroke(row, Palette.Neon, 1, 0.65)
	hoverFx(row, Palette.Card, Palette.CardHover)
	rowLabel(row, text, 1, 0, 34).Size = UDim2.new(1, -72, 1, 0)

	local pill = new("Frame", {
		Size = UDim2.fromOffset(38, 20),
		Position = UDim2.new(1, -48, 0.5, -10),
		BackgroundColor3 = Palette.Dim,
		BorderSizePixel = 0,
	}, row)
	round(pill, 10)
	local dot = new("Frame", {
		Size = UDim2.fromOffset(14, 14),
		Position = UDim2.new(0, 3, 0.5, -7),
		BackgroundColor3 = Palette.Muted,
		BorderSizePixel = 0,
	}, pill)
	round(dot, 7)

	local state = (key and Config[key]) and true or false
	local function paint(v, instant)
		local info = TweenInfo.new(instant and 0 or 0.14)
		TweenService:Create(pill, info, { BackgroundColor3 = v and Palette.Neon or Palette.Dim }):Play()
		TweenService:Create(dot, info, {
			Position = v and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7),
			BackgroundColor3 = v and Palette.Text or Palette.Muted,
		}):Play()
	end
	paint(state, true)

	local function set(v, silent)
		state = v and true or false
		paint(state)
		if not silent then
			if key then Config[key] = state end
			if onChange then onChange(state) end
		end
	end
	row.MouseButton1Click:Connect(function() set(not state) end)
	if key then setters[key] = set end
	return set
end

local function button(parent, text, fn, accent)
	local base = accent and Palette.NeonSoft or Palette.Card
	local b = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = base,
		Text = text,
		TextColor3 = Palette.Text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		AutoButtonColor = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = nextOrder(parent),
	}, parent)
	round(b, 8)
	stroke(b, Palette.NeonBright, 1, accent and 0.3 or 0.6)
	hoverFx(b, base, accent and Palette.Neon or Palette.CardHover)
	b.MouseButton1Click:Connect(function() fn() end)
	return b
end

local function input(parent, label, placeholder, key, fn)
	local row = makeCard(parent, 36)
	rowLabel(row, label, 0.42, 0, 36)
	local tb = new("TextBox", {
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.new(0.58, -12, 0, 26),
		Position = UDim2.new(1, -6, 0.5, 0),
		BackgroundColor3 = Palette.Panel,
		Text = key and tostring(Config[key]) or "",
		PlaceholderText = placeholder,
		PlaceholderColor3 = Palette.Muted,
		TextColor3 = Palette.Text,
		Font = Enum.Font.Gotham,
		TextSize = 12,
		ClearTextOnFocus = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)
	round(tb, 6)
	stroke(tb, Palette.Neon, 1, 0.6)
	tb.FocusLost:Connect(function() fn(tb.Text, tb) end)
	if key then setters[key] = function(v) tb.Text = tostring(v) end end
	return tb
end

local function slider(parent, text, key, min, max, step, suffix, onChange)
	local row = makeCard(parent, 46)
	rowLabel(row, text, 0.65, 0, 26)
	local valLbl = new("TextLabel", {
		Size = UDim2.new(0.35, -12, 0, 26),
		Position = UDim2.new(0.65, 0, 0, 0),
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Palette.NeonBright,
		Font = Enum.Font.Code,
		TextSize = 12,
	}, row)
	local track_ = new("Frame", {
		Size = UDim2.new(1, -24, 0, 6),
		Position = UDim2.new(0, 12, 0, 31),
		BackgroundColor3 = Palette.Dim,
		BorderSizePixel = 0,
	}, row)
	round(track_, 3)
	local fill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Palette.Neon, BorderSizePixel = 0 }, track_)
	round(fill, 3)
	local knob = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = Palette.Text,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track_)
	round(knob, 7)
	stroke(knob, Palette.NeonBright, 1.5, 0)
	local hit = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 3,
	}, row)

	local function set(v, silent)
		v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
		local a = (v - min) / (max - min)
		fill.Size = UDim2.new(a, 0, 1, 0)
		knob.Position = UDim2.new(a, 0, 0.5, 0)
		valLbl.Text = tostring(v) .. (suffix or "")
		if not silent then
			Config[key] = v
			if onChange then onChange(v) end
		end
	end
	set(Config[key], true)

	local dragging = false
	local function fromX(x)
		local w = track_.AbsoluteSize.X
		if w <= 0 then return end
		set(min + math.clamp((x - track_.AbsolutePosition.X) / w, 0, 1) * (max - min))
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			parent.ScrollingEnabled = false
			fromX(i.Position.X)
		end
	end)
	track(UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			fromX(i.Position.X)
		end
	end))
	track(UserInputService.InputEnded:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			parent.ScrollingEnabled = true
		end
	end))
	setters[key] = set
	return set
end

local function segmented(parent, text, key, options)
	local row = makeCard(parent, 58)
	rowLabel(row, text, 1, 3, 20)
	local holder = new("Frame", {
		Size = UDim2.new(1, -16, 0, 26),
		Position = UDim2.new(0, 8, 0, 25),
		BackgroundTransparency = 1,
	}, row)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	local btns = {}
	local function paint(v)
		for name, b in pairs(btns) do
			local act = (name == v)
			b.BackgroundColor3 = act and Palette.NeonSoft or Palette.Panel
			b.TextColor3 = act and Palette.Text or Palette.Muted
		end
	end
	for i, name in ipairs(options) do
		local b = new("TextButton", {
			Size = UDim2.new(1 / #options, -4, 1, 0),
			LayoutOrder = i,
			BackgroundColor3 = Palette.Panel,
			Text = name,
			TextColor3 = Palette.Muted,
			Font = Enum.Font.GothamBold,
			TextSize = 10,
			AutoButtonColor = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, holder)
		round(b, 6)
		btns[name] = b
		b.MouseButton1Click:Connect(function()
			Config[key] = name
			paint(name)
		end)
	end
	paint(Config[key])
	setters[key] = function(v) paint(v) end
end

local function dropdown(parent, label, key, getOptions, onPick)
	local card = new("Frame", {
		Size = UDim2.new(1, 0, 0, 36),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Palette.Card,
		BorderSizePixel = 0,
		LayoutOrder = nextOrder(parent),
	}, parent)
	round(card, 8)
	stroke(card, Palette.Neon, 1, 0.65)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 4) }, card)

	local head = new("TextButton", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = 1 }, card)
	rowLabel(head, label, 0.4, 0, 36)
	local valLbl = new("TextLabel", {
		Size = UDim2.new(0.6, -34, 1, 0),
		Position = UDim2.new(0.4, 0, 0, 0),
		BackgroundTransparency = 1,
		Text = tostring(Config[key]),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Palette.NeonBright,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, head)
	new("TextLabel", {
		Size = UDim2.fromOffset(20, 36),
		Position = UDim2.new(1, -26, 0, 0),
		BackgroundTransparency = 1,
		Text = "v",
		TextColor3 = Palette.Muted,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, head)

	local list = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, LayoutOrder = 2 }, card)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, list)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, list)

	local function rebuild()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
		for i, opt in ipairs(getOptions()) do
			local b = new("TextButton", {
				Size = UDim2.new(1, 0, 0, 26),
				LayoutOrder = i,
				BackgroundColor3 = (opt.value == Config[key]) and Palette.NeonSoft or Palette.Panel,
				Text = opt.text,
				TextColor3 = Palette.Text,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				AutoButtonColor = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, list)
			round(b, 6)
			b.MouseButton1Click:Connect(function()
				Config[key] = opt.value
				valLbl.Text = tostring(opt.value)
				list.Visible = false
				if onPick then onPick(opt.value) end
			end)
		end
	end
	head.MouseButton1Click:Connect(function()
		if not list.Visible then rebuild() end
		list.Visible = not list.Visible
	end)
	setters[key] = function(v) valLbl.Text = tostring(v) end
end

local function mobOptions(bossOnly)
	local list, seen, tmp = { { value = "All", text = "All" } }, {}, {}
	local e = Workspace:FindFirstChild("Enemies")
	if e then
		for _, m in ipairs(e:GetChildren()) do
			if m:IsA("Model") and not seen[m.Name] and (not bossOnly or isBossModel(m)) then
				seen[m.Name] = true
				tmp[#tmp + 1] = { value = m.Name, lvl = tonumber(m:GetAttribute("Level")) or 0 }
			end
		end
	end
	table.sort(tmp, function(a, b)
		if a.lvl ~= b.lvl then return a.lvl < b.lvl end
		return a.value < b.value
	end)
	for _, t in ipairs(tmp) do
		list[#list + 1] = { value = t.value, text = string.format("%s  [Lv.%d]", t.value, t.lvl) }
	end
	return list
end

local function weaponOptions()
	local list, seen = {}, {}
	local function add(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and not seen[t.Name] then
				seen[t.Name] = true
				list[#list + 1] = { value = t.Name, text = t.Name }
			end
		end
	end
	add(LocalPlayer:FindFirstChild("Backpack"))
	add(select(1, getRig()))
	if #list == 0 then list[1] = { value = Config.SelectedWeapon, text = Config.SelectedWeapon } end
	return list
end

local function hotkeyInput(parent, label, key)
	input(parent, label, "A-Z", key, function(t, tb)
		local up = string.upper(t)
		local ok, valid = pcall(function() return Enum.KeyCode[up] end)
		if up ~= "" and ok and valid then
			Config[key] = up
			tb.Text = up
		else
			tb.Text = Config[key]
		end
	end)
end

-- ================= UI : PAGES =================
local pFarm, pPvp, pSpawn, pTp, pShop, pLog = pages.FARM, pages.PVP, pages.SPAWN, pages.TP, pages.SHOP, pages.LOG

-- FARM
section(pFarm, "Target")
dropdown(pFarm, "มอนเป้าหมาย", "SelectedMob", function() return mobOptions(false) end)
dropdown(pFarm, "บอสเป้าหมาย", "BossName", function() return mobOptions(true) end)
dropdown(pFarm, "อาวุธ", "SelectedWeapon", weaponOptions)

section(pFarm, "Combat")
toggle(pFarm, "Auto Farm มอนสเตอร์", "AutoFarm")
toggle(pFarm, "Auto Boss Farm (ไล่ตบบอส)", "AutoBoss")
toggle(pFarm, "ตีมอนทุกตัวในเซิร์ฟ (Kill All)", "KillAllMobs")
toggle(pFarm, "ดึงมอนมาตี (Bring Mob)", "BringMob")
toggle(pFarm, "ตีรัวอัตโนมัติ (Auto Attack)", "AutoAttack")
toggle(pFarm, "ตีด้วยคำสั่งที่จับได้ (Replay Hit)", "ReplayHit")
toggle(pFarm, "รับเควสอัตโนมัติ (Auto Quest)", "AutoQuest")
toggle(pFarm, "ขยาย Hitbox มอน", "MobHitbox", function() updateMobHitbox() end)
slider(pFarm, "ขนาด Hitbox มอน", "MobHitboxSize", 4, 40, 1, " studs", function() if Config.MobHitbox then updateMobHitbox() end end)
slider(pFarm, "ระยะลอยเหนือมอน", "FarmDistance", 2, 20, 1, " studs")

section(pFarm, "Movement")
toggle(pFarm, "เดินบนน้ำ (Walk on Water)", "WalkOnWater")
toggle(pFarm, "บินอิสระ (Fly)", "Fly", function(v) setFly(v) end)
slider(pFarm, "ความเร็วบิน", "FlySpeed", 20, 250, 5)
toggle(pFarm, "ทะลุกำแพง (NoClip)", "NoClip")
toggle(pFarm, "วิ่งไว (Speed)", "Speed", function(v)
	if not v then
		local _, _, hum = getRig()
		if hum then hum.WalkSpeed = origWalkSpeed or 16 end
		origWalkSpeed = nil
	end
end)
slider(pFarm, "ความเร็ววิ่ง", "WalkSpeed", 16, 250, 1)

section(pFarm, "Survival & Boost")
toggle(pFarm, "หนีเลือดต่ำกว่า 25% อัตโนมัติ", "LowHpEscape")
toggle(pFarm, "สกิลไม่จำกัด (ฝั่ง client)", "NoCooldown", setNoCooldown)
button(pFarm, "บูสต์ดาเมจ (ฝั่ง client)", boostDamage)
button(pFarm, "ใช้แต้มสเตตัสทั้งหมด (Stat Boost)", boostLevelOrStats)

-- PVP
local targetPlayerName = ""
local function resolvePlayer()
	if targetPlayerName == "" then return nil end
	local q = string.lower(targetPlayerName)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and (string.find(string.lower(p.Name), q, 1, true) or string.find(string.lower(p.DisplayName), q, 1, true)) then
			return p
		end
	end
	return nil
end

section(pPvp, "Target Player")
input(pPvp, "ชื่อผู้เล่น", "พิมพ์ชื่อ (บางส่วนก็ได้)", nil, function(t) targetPlayerName = t end)
button(pPvp, "วาร์ปตีผู้เล่นจากระยะไกล (TP Strike)", function()
	local pl = resolvePlayer()
	if pl then tpAndHitPlayer(pl) else notify("TARGET NOT FOUND", "ไม่พบผู้เล่นที่พิมพ์", true) end
end, true)
button(pPvp, "ดึงผู้เล่นลงน้ำให้จม (Pull to Water)", function()
	local pl = resolvePlayer()
	if pl then pullPlayerToWater(pl) else notify("TARGET NOT FOUND", "ไม่พบผู้เล่นที่พิมพ์", true) end
end)

section(pPvp, "Aura & Hitbox")
toggle(pPvp, "Kill Aura ผู้เล่นรอบตัว", "KillAuraPvp")
slider(pPvp, "ระยะ Kill Aura", "AuraRange", 10, 120, 1, " studs")
toggle(pPvp, "ขยาย Hitbox ผู้เล่น", "PlayerHitbox", function() applyPlayerHitbox() end)
slider(pPvp, "ขนาด Hitbox ผู้เล่น", "PlayerHitboxSize", 4, 40, 1, " studs", function() if Config.PlayerHitbox then applyPlayerHitbox() end end)

section(pPvp, "Utility")
toggle(pPvp, "ออโต้ฮาคิเกราะ (Auto Buso)", "AutoBuso")
toggle(pPvp, "กันหลุด / กันเด้ง AFK", "AntiAfk")

-- SPAWN
section(pSpawn, "Spawn")
button(pSpawn, "เสกผล (Spawn / Roll Fruit)", spawnFruit)
button(pSpawn, "เสกมอน (Local)", function() spawnEntity("mob") end)
button(pSpawn, "เสกบอส (Local)", function() spawnEntity("boss") end)
button(pSpawn, "เสกดาบ (Spawn Sword)", function() spawnEntity("sword") end)
button(pSpawn, "เสกของ / ไอเทม (Local)", function() spawnEntity("item") end)
section(pSpawn, "Boat")
button(pSpawn, "เสกเรือฟรี (Spawn Boat)", function() spawnEntity("boat") end)
toggle(pSpawn, "เสกเรือรัวๆ (Spam Boat)", "SpamBoat")

-- TP
local tpQuery = ""
section(pTp, "Teleport")
input(pTp, "จุดหมาย", "เกาะ / จุด / NPC", nil, function(t) tpQuery = t end)
button(pTp, "วาร์ปไปจุด/เกาะที่ค้นหา", function() tpToQuery(tpQuery) end, true)
button(pTp, "บันทึกพิกัดปัจจุบัน (Save Pos)", saveCurrentPos)
button(pTp, "วาร์ปกลับพิกัดที่เซฟไว้ (TP Saved)", tpToSavedPos)

section(pTp, "Visual & Auto")
toggle(pTp, "ESP มองทะลุ (ผู้เล่น/บอส/มอน/ผล)", "EspEnabled", function(v) if not v then clearEsp() end end)
toggle(pTp, "ออโต้วาร์ปเก็บผลที่ดรอป", "AutoCollectFruit")

section(pTp, "Hotkeys")
hotkeyInput(pTp, "Auto Farm", "HotkeyFarm")
hotkeyInput(pTp, "Fly", "HotkeyFly")
hotkeyInput(pTp, "Kill Aura", "HotkeyAura")
hotkeyInput(pTp, "ซ่อน/เปิด UI", "HotkeyUi")

local function unload()
	if not alive then return end
	alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(setFly, false)
	Config.MobHitbox, Config.PlayerHitbox = false, false
	pcall(updateMobHitbox)
	pcall(applyPlayerHitbox)
	if origWalkSpeed then
		local _, _, hum = getRig()
		if hum then hum.WalkSpeed = origWalkSpeed end
	end
	pcall(function() ScreenGui:Destroy() end)
	pcall(function() WaterPad:Destroy() end)
end
env.__NeonOverdrive = { Unload = unload }

section(pTp, "System")
button(pTp, "บูสต์ FPS (FPS Boost)", applyFpsBoost)
button(pTp, "ย้ายเซิร์ฟเวอร์ (Server Hop)", serverHop)
button(pTp, "บันทึกการตั้งค่า (Save Config)", saveConfigToFile)
button(pTp, "โหลดการตั้งค่า (Load Config)", loadConfigFromFile)
button(pTp, "ปิดสคริปต์ (Unload)", unload)

-- SHOP
section(pShop, "Shop")
input(pShop, "ของที่จะซื้อ", "ของ / สไตล์ / ฮาคิ / สุ่มผล", "ShopTarget", function(t) Config.ShopTarget = t end)
button(pShop, "ซื้อ / ปลดล็อกตามช่องพิมพ์", function() buyOrUnlock(Config.ShopTarget) end, true)
button(pShop, "ซื้อ/เปิดฮาคิเกราะ (Buso)", function() buyOrUnlock("Buso") end)
button(pShop, "สุ่มผลไม้ (Random Fruit)", function() buyOrUnlock("RandomFruit") end)
section(pShop, "Stats")
segmented(pShop, "สเตตัสที่ต้องการอัป", "StatTarget", { "Melee", "Defense", "Sword", "Gun", "Blox Fruit" })
toggle(pShop, "ออโต้อัปสเตตัส (Auto Stats)", "AutoStats")

-- LOG
section(pLog, "Remote Logger")
toggle(pLog, "จับ Remote (FireServer / InvokeServer)", "LoggerEnabled", function(v)
	if v then
		setupRemoteLogger()
		if not hooked then
			notify("LOGGER WARN", "Executor นี้ไม่รองรับ hookmetamethod", true)
		else
			notify("REMOTE LOGGER", "กำลังจับ Remote ที่ยิงในเกม...", false)
		end
	end
end)
button(pLog, "แสดงคำสั่งที่จับได้ (Captured)", function()
	local lines = {}
	for name, c in pairs(Captured) do
		if name ~= "Quest" and c.remote then
			lines[#lines + 1] = string.format("%s %s(%s)", c.method, c.remote.Name, formatArgs(c.args))
		end
	end
	if logTextBoxRef then
		logTextBoxRef.Text = #lines > 0 and table.concat(lines, "\n") or "(ยังไม่ได้จับคำสั่งของเกม ลองตี/รับเควส/ซื้อของด้วยมือก่อน)"
	end
end)
button(pLog, "ล้างรายการ Log", function()
	table.clear(LogLines)
	if logTextBoxRef then logTextBoxRef.Text = "" end
end)
do
	local logBox = new("TextBox", {
		Size = UDim2.new(1, 0, 0, 170),
		BackgroundColor3 = Palette.Panel,
		Text = "",
		PlaceholderText = "Log ของ Remote จะขึ้นตรงนี้...",
		PlaceholderColor3 = Palette.Muted,
		TextColor3 = Palette.NeonBright,
		Font = Enum.Font.Code,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		MultiLine = true,
		ClearTextOnFocus = false,
		LayoutOrder = nextOrder(pLog),
	}, pLog)
	round(logBox, 8)
	stroke(logBox, Palette.Neon, 1, 0.6)
	logTextBoxRef = logBox
end

-- ================= HOTKEYS =================
track(UserInputService.InputBegan:Connect(function(input_, gameProcessed)
	if gameProcessed then return end
	local keyName = string.upper(input_.KeyCode.Name)
	if keyName == "UNKNOWN" then return end
	if keyName == string.upper(Config.HotkeyFarm or "") then
		setters.AutoFarm(not Config.AutoFarm)
		notify("HOTKEY FARM", Config.AutoFarm and "เปิด Auto Farm" or "ปิด Auto Farm", false)
	elseif keyName == string.upper(Config.HotkeyFly or "") then
		setters.Fly(not Config.Fly)
	elseif keyName == string.upper(Config.HotkeyAura or "") then
		setters.KillAuraPvp(not Config.KillAuraPvp)
		notify("HOTKEY AURA", Config.KillAuraPvp and "เปิด Kill Aura" or "ปิด Kill Aura", false)
	elseif keyName == string.upper(Config.HotkeyUi or "") then
		Main.Visible = not Main.Visible
	end
end))

openTab("FARM")
setupRemoteLogger()
if not hooked then notify("HOOK WARN", "Executor ไม่รองรับ hook: Replay/Auto Quest จะใช้ไม่ได้", true) end
notify("OVERDRIVE V7 READY", "โหลดครบทุกฟีเจอร์สำเร็จ", false)
