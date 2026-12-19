-- [[ NEON OVERDRIVE V10 // ไฟล์เดียว แยกส่วนด้วยคอมเมนต์ ]]
-- สถาปัตยกรรม: Boot > Util > Data(Mob/Island/Safe) > Hook(Capture/SilentAim) > Quest > Hover/Bring
--             > Combat > Fruit/Safe > Move > Bounty > World > UI > Loops
-- รันซ้ำได้: ตัวเก่า (V5-V8) จะถูก Unload ให้เอง

-- ================= 0. BOOT =================
local env = (getgenv and getgenv()) or _G
if env.__NeonOverdrive and env.__NeonOverdrive.Unload then pcall(env.__NeonOverdrive.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local VIM do local ok, s = pcall(game.GetService, game, "VirtualInputManager") VIM = ok and s or nil end

while not Players.LocalPlayer do task.wait() end
local LocalPlayer = Players.LocalPlayer
local Remotes = RS:FindFirstChild("Remotes") or RS:WaitForChild("Remotes", 10)
local Net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")

local alive = true
local conns = {}
local function track(c) conns[#conns + 1] = c return c end

-- โมดูล (ตารางเปล่า ไว้เก็บฟังก์ชัน/สถานะของแต่ละระบบ)
local Util, Data, Hook, Quest, Hover, Mob, Combat, Fruit, Move, Bounty, World = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}

-- ตารางสถานะกลาง: สลับสวิตช์ที่ไหนก็แค่แก้ค่าในตารางนี้ (ลูปทุกตัวเช็กค่าเองทุกรอบ)
local Config = {
	-- Main / Farm
	AutoFarm = false, SelectedMob = "Auto", SelectedWeapon = "Combat",
	AutoQuest = true, BringMob = false, BringRadius = 250, HoverHeight = 12,
	AutoBuyStyle = false, AutoStats = false,
	StatW_Melee = 5, StatW_Defense = 2, StatW_Sword = 0, StatW_Gun = 0, StatW_BloxFruit = 0,
	LowHpEscape = true,
	-- Combat
	AutoAttack = false, FastAttack = false, AttackDelay = 0.1, FastRange = 60,
	MobHitbox = false, MobHitboxSize = 20, KillAura = false, AuraRange = 45,
	-- Fruit & Safe
	EspEnabled = false, AutoCollectFruit = false, SafeZone = "SafeZone 1", AutoReturnDelay = 0,
	-- Move
	SpeedOn = false, WalkSpeed = 60, InfEnergy = false, InfJump = false, WalkOnWater = false,
	NoClip = false, Fly = false, FlySpeed = 85, DashBoost = false, DashMult = 1.8, DashCD = false,
	BuddhaSize = false, BuddhaScale = 2.5,
	-- Bounty / PvP
	BountyTarget = "", AimPart = "Head", Prediction = 0.12, SilentAim = false, CameraLock = false,
	BountyGun = false, GunRange = 250,
	PlayerHitbox = false, PlayerHitboxSize = 16, KillAuraPvp = false, AuraPvpRange = 45,
	-- World / Misc
	TeleportTarget = "", AutoChest = false, AutoBuso = false, AutoKen = false, AntiAfk = true,
	LoggerEnabled = false,
	-- V9 เพิ่ม
	AutoBoss = false, BossTarget = "Any", BossAlert = true,
	AutoMastery = false, MasteryTarget = 600, DeathMode = "Resume",
	FruitAlert = true, FruitWanted = "Any", FruitOnlyWanted = false, FruitHop = false, FruitHopWait = 25,
	BountyAuto = false, BountyMinB = 0, BountyLvlDiff = 300, IgnoreTeam = true, IgnoreFriends = true,
	EscapeMode = false, EscapeHp = 35, EscapeRange = 80,
	AutoEvent = false, AutoRejoin = false,
	-- V10: Buddha AoE + Auto Skill
	BuddhaAoE = false, FastMaxTargets = 12,
	AutoSkill = false, SkillZ = false, SkillX = true, SkillC = true, SkillV = false, SkillF = false,
	SkillDelay = 1.2, SkillMinEnergy = 20,
	HotkeyFarm = "G", HotkeyFly = "F", HotkeyUi = "J",
}
env.NeonConfig = Config

local Palette = {
	Bg = Color3.fromRGB(10, 7, 18), BgTop = Color3.fromRGB(18, 12, 32), Panel = Color3.fromRGB(14, 10, 24),
	Card = Color3.fromRGB(22, 15, 37), CardHover = Color3.fromRGB(30, 21, 50),
	Neon = Color3.fromRGB(160, 58, 207), NeonBright = Color3.fromRGB(198, 98, 255), NeonSoft = Color3.fromRGB(62, 22, 86),
	Dim = Color3.fromRGB(38, 29, 56), Text = Color3.fromRGB(246, 242, 255), Muted = Color3.fromRGB(150, 132, 185),
	Warn = Color3.fromRGB(255, 115, 170), EspPlayer = Color3.fromRGB(255, 85, 145), EspBoss = Color3.fromRGB(255, 185, 55),
	EspMob = Color3.fromRGB(198, 98, 255), EspFruit = Color3.fromRGB(95, 255, 185),
}
local setters = {} -- key -> function(value, silent) ซิงก์ UI <-> Config

-- ================= 1. UTIL =================
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function round(obj, r) return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj) end
local function stroke(obj, col, th, tr)
	return new("UIStroke", { Color = col or Palette.Neon, Thickness = th or 1, Transparency = tr or 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj)
end

local guiParent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui")
for _, n in ipairs({ "NeonOverdriveV5", "NeonOverdriveV6", "NeonOverdriveV7", "NeonOverdriveV8", "NeonOverdriveV9", "NeonOverdriveV10" }) do
	local old = guiParent:FindFirstChild(n)
	if old then old:Destroy() end
end
local ScreenGui = new("ScreenGui", { Name = "NeonOverdriveV10", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, guiParent)

local ToastStack = new("Frame", { Size = UDim2.new(0, 275, 1, -24), Position = UDim2.new(1, -287, 0, 12), BackgroundTransparency = 1 }, ScreenGui)
new("UIListLayout", { Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }, ToastStack)
local toastCount = 0
local function notify(title, msg, isWarn)
	if not alive then return end
	local col = isWarn and Palette.Warn or Palette.NeonBright
	toastCount += 1
	local box = new("CanvasGroup", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = Palette.Panel, BorderSizePixel = 0, GroupTransparency = 1, LayoutOrder = toastCount }, ToastStack)
	round(box, 9) stroke(box, col, 1.2, 0.3)
	round(new("Frame", { Size = UDim2.new(0, 3, 1, -14), Position = UDim2.new(0, 7, 0, 7), BackgroundColor3 = col, BorderSizePixel = 0 }, box), 2)
	new("TextLabel", { Size = UDim2.new(1, -24, 0, 16), Position = UDim2.new(0, 18, 0, 6), BackgroundTransparency = 1, Text = title, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = col, Font = Enum.Font.GothamBold, TextSize = 11 }, box)
	new("TextLabel", { Size = UDim2.new(1, -24, 0, 16), Position = UDim2.new(0, 18, 0, 24), BackgroundTransparency = 1, Text = msg, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Palette.Text, Font = Enum.Font.Gotham, TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd }, box)
	TweenService:Create(box, TweenInfo.new(0.18), { GroupTransparency = 0 }):Play()
	task.delay(2.8, function()
		pcall(function()
			if box.Parent then
				local tw = TweenService:Create(box, TweenInfo.new(0.25), { GroupTransparency = 1 })
				tw:Play() tw.Completed:Wait() box:Destroy()
			end
		end)
	end)
end

local function getRig()
	local char = LocalPlayer.Character or (WS:FindFirstChild("Characters") and WS.Characters:FindFirstChild(LocalPlayer.Name))
	if not char then return nil, nil, nil end
	return char, char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
end

-- อ่านค่า IntValue/NumberValue บน Player (ดัมยืนยัน: Level, AvailablePoints, Melee, Defense, Sword, Gun, Blox Fruit, Energy ...)
local function pv(name)
	local v = LocalPlayer:FindFirstChild(name)
	if v and v:IsA("ValueBase") then return v.Value end
	return nil
end
local function beli()
	local d = LocalPlayer:FindFirstChild("Data")
	local b = d and d:FindFirstChild("Beli")
	return b and b.Value or 0
end

-- ยิง remote แบบกัน error (RemoteFunction จะรันใน thread แยก กันค้าง)
function Util.call(call)
	if not (call and call.remote and call.remote.Parent) then return false end
	local args, rem = call.args, call.remote
	task.spawn(function()
		if call.method == "InvokeServer" then
			pcall(function() return rem:InvokeServer(unpack(args, 1, args.n)) end)
		else
			pcall(function() rem:FireServer(unpack(args, 1, args.n)) end)
		end
	end)
	return true
end
function Util.make(remote, method, ...)
	return { remote = remote, method = method, args = table.pack(...) }
end
function Util.remote(name)
	return Remotes and Remotes:FindFirstChild(name)
end
function Util.clickGui(btn) -- กดปุ่ม GUI ของเกมโดยเรียก connection ตรงๆ (ไม่ต้องรู้ remote)
	if not btn then return false end
	for _, sig in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up" }) do
		local fired = false
		if getconnections then
			for _, c in ipairs(getconnections(btn[sig])) do pcall(function() c:Fire() end) fired = true end
		elseif firesignal then
			fired = pcall(firesignal, btn[sig])
		end
		if fired then return true end
	end
	return false
end
function Util.tp(cf)
	local _, hrp = getRig()
	if hrp then
		hrp.CFrame = cf
		hrp.AssemblyLinearVelocity = Vector3.zero
		return true
	end
	return false
end
function Util.posOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	return nil
end

-- ================= 2. DATA (สร้างจากดัมตอนรัน ไม่ฮาร์ดโค้ด) =================
Data.mobs = {}      -- เรียงตามเลเวล { Name, Level, MinLevel, MaxLevel, Spawns = {CFrame} }
Data.mobByName = {}

-- ดัมยืนยัน: workspace._WorldOrigin.EnemySpawns มี Part ชื่อ "Trainee [Lv. 5]" ... "Galley Captain [Lv. 650]"
function Data.buildMobs()
	table.clear(Data.mobs) table.clear(Data.mobByName)
	local wo = WS:FindFirstChild("_WorldOrigin")
	local folder = wo and wo:FindFirstChild("EnemySpawns")
	if not folder then return end
	for _, part in ipairs(folder:GetChildren()) do
		if part:IsA("BasePart") then
			local disp = part:GetAttribute("DisplayName") or part.Name
			local name, lvl = string.match(disp, "^(.-)%s*%[Lv%.%s*(%d+)%]")
			lvl = tonumber(lvl)
			if name and lvl then
				local e = Data.mobByName[name]
				if not e then
					e = { Name = name, Level = lvl, Spawns = {} }
					Data.mobByName[name] = e
					Data.mobs[#Data.mobs + 1] = e
				end
				e.Spawns[#e.Spawns + 1] = part.CFrame
			end
		end
	end
	table.sort(Data.mobs, function(a, b) return a.Level < b.Level end)
	for i, e in ipairs(Data.mobs) do
		e.MinLevel = e.Level
		e.MaxLevel = Data.mobs[i + 1] and (Data.mobs[i + 1].Level - 1) or 750
	end
end
function Data.pickMob(lvl)
	local best
	for _, e in ipairs(Data.mobs) do if e.Level <= lvl then best = e end end
	return best or Data.mobs[1]
end

function Data.safeZones()
	local out = {}
	local f = WS:FindFirstChild("SafeZones")
	if f then
		for i, p in ipairs(f:GetChildren()) do
			if p:IsA("BasePart") then out[#out + 1] = { name = "SafeZone " .. i, cf = p.CFrame * CFrame.new(0, p.Size.Y / 2 + 5, 0) } end
		end
	end
	if Data.customSafe then out[#out + 1] = { name = "Custom (ที่เซฟไว้)", cf = Data.customSafe } end
	return out
end
function Data.resolveSafe()
	local list = Data.safeZones()
	for _, z in ipairs(list) do if z.name == Config.SafeZone then return z.cf end end
	return list[1] and list[1].cf
end

-- ปลายทางวาร์ป: เกาะใน workspace.Map + NPC ใน workspace.NPCs
function Data.tpDestinations()
	local out = {}
	local map = WS:FindFirstChild("Map")
	if map then
		for _, m in ipairs(map:GetChildren()) do
			if m:IsA("Model") and m.Name ~= "Unloaded" then out[#out + 1] = { value = "Map/" .. m.Name, text = "[เกาะ] " .. m.Name } end
		end
	end
	local npcs = WS:FindFirstChild("NPCs")
	if npcs then
		for _, n in ipairs(npcs:GetChildren()) do out[#out + 1] = { value = "NPCs/" .. n.Name, text = "[NPC] " .. n.Name } end
	end
	table.sort(out, function(a, b) return a.text < b.text end)
	return out
end

-- ================= 3. HOOK (จับคำสั่งจริงของเกม + Silent Aim) =================
-- Remote Spy ในตัว: จำ argument ที่เกมยิงเอง (ไม่นับที่สคริปต์เรายิง) ไว้ replay ภายหลัง
Hook.Captured = {}
Hook.LogLines, Hook.logDirty, Hook.installed = {}, false, false
local Captured = Hook.Captured
local CAPTURE = {
	["RE/RegisterAttack"] = true, ["RE/RegisterHit"] = true, ["RE/ShootGunEvent"] = true,
	StartQuest = true, QuestRequest = true, FightStyleRequest = true,
}
local COMM = { CommF_ = true, CommE = true, CommE_ = true, CommF__ = true }

function Hook.fmt(args)
	local parts = {}
	for i = 1, math.min(args.n or #args, 5) do
		local v = args[i]
		if typeof(v) == "Instance" then parts[#parts + 1] = v.Name .. ":" .. v.ClassName
		elseif type(v) == "table" then parts[#parts + 1] = "{table}"
		else parts[#parts + 1] = tostring(v) end
	end
	return table.concat(parts, ", ")
end

-- แทนที่เป้าหมาย/ตำแหน่งใน argument ที่จับได้ ให้ชี้ไปที่เป้าหมายใหม่ (ใช้ทั้ง Fast Attack และ Silent Aim)
local function ownerModel(i, myChar)
	local p = i
	while p and p ~= WS do
		if p:IsA("Model") and p ~= myChar and p:FindFirstChildOfClass("Humanoid") then return p end
		p = p.Parent
	end
	return nil
end
function Hook.substMob(v, target, myChar, depth)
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
		for k, x in pairs(v) do nt[k] = Hook.substMob(x, target, myChar, depth + 1) end
		return nt
	end
	return v
end
function Hook.substAim(v, pos, part, ch, myPos, depth)
	local t = typeof(v)
	if t == "Vector3" then
		if (v - myPos).Magnitude > 8 then return pos end -- จุดใกล้ตัว = ปากกระบอก คงไว้
		return v
	elseif t == "CFrame" then
		if (v.Position - myPos).Magnitude > 8 then return CFrame.new(pos) end
		return v
	elseif t == "Instance" then
		local owner = ownerModel(v, select(1, getRig()))
		if owner then return (v == owner) and ch or part end
		return v
	elseif t == "table" and depth < 4 then
		local nt = {}
		for k, x in pairs(v) do nt[k] = Hook.substAim(x, pos, part, ch, myPos, depth + 1) end
		return nt
	end
	return v
end

function Hook.install()
	if Hook.installed or not hookmetamethod or not getnamecallmethod then return end
	Hook.installed = true
	local old
	local function handler(self, ...)
		local method = getnamecallmethod()
		if alive and (method == "FireServer" or method == "InvokeServer") and typeof(self) == "Instance" then
			local cn = self.ClassName
			if cn == "RemoteEvent" or cn == "RemoteFunction" then
				local mine = (checkcaller and checkcaller()) or false
				local nm = self.Name
				local packed
				if not mine then
					if CAPTURE[nm] then
						packed = table.pack(...)
						Captured[nm] = { remote = self, method = method, args = packed }
						if nm == "StartQuest" or nm == "QuestRequest" then Quest.onCapture(Captured[nm]) end
					elseif COMM[nm] then
						packed = table.pack(...)
						local key = nm .. ":" .. tostring(packed[1])
						Captured[key] = { remote = self, method = method, args = packed }
						if nm == "CommF_" and packed[1] == "StartQuest" then Quest.onCapture(Captured[key]) end
					end
					-- Silent Aim: เขียนทับ argument ของกระสุนปืนจริงให้ชี้ไปที่เป้าหมาย
					if (Config.SilentAim or Bounty.active) and nm == "RE/ShootGunEvent" then
						local pos, part, ch = Bounty.aim()
						local _, myHrp = getRig()
						if pos and myHrp then
							local a = packed or table.pack(...)
							local out = { n = a.n }
							for i = 1, a.n do out[i] = Hook.substAim(a[i], pos, part, ch, myHrp.Position, 0) end
							return old(self, unpack(out, 1, out.n))
						end
					end
				end
				if Config.LoggerEnabled then
					table.insert(Hook.LogLines, 1, string.format("[%s%s] %s(%s)", mine and "S:" or "G:", method, nm, Hook.fmt(packed or table.pack(...))))
					if #Hook.LogLines > 60 then table.remove(Hook.LogLines) end
					Hook.logDirty = true
				end
			end
		end
		return old(self, ...)
	end
	old = hookmetamethod(game, "__namecall", newcclosure and newcclosure(handler) or handler)
end

-- ================= 4. QUEST (ตารางจากดัม + เรียนรู้ argument จากเกม) =================
-- FILL: ถ้ามี Remote Spy log ของการรับเควส ใส่ argument ตรงนี้ จะแม่นที่สุด (ไม่ต้องรับด้วยมือ)
Quest.REMOTE = "StartQuest"      -- FILL: ชื่อ remote รับเควส
Quest.ARGS = {
	-- FILL: ["ชื่อมอน"] = { argument ตามที่ Spy จับได้ ... },   เช่น ["Trainee"] = { "TraineeQuest", 1 },
}
Quest.NPC = {
	-- FILL (ไม่บังคับ): ["ชื่อมอน"] = CFrame.new(x, y, z)   ตำแหน่ง NPC เควส ถ้าเกมต้องยืนใกล้ก่อนรับ
}
Quest.book = {}          -- เรียนรู้อัตโนมัติ: ชื่อมอน -> call ที่เกมยิงตอนรับเควสของมอนตัวนั้น
Quest.pending, Quest.lastTry, Quest.lastWarn = nil, 0, 0

function Quest.frame()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	return main and main:FindFirstChild("Quest")
end
function Quest.active() local q = Quest.frame() return q ~= nil and q.Visible end
function Quest.text()
	local q = Quest.frame()
	if not q then return "" end
	local parts = {}
	for _, d in ipairs(q:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then parts[#parts + 1] = d.Text end
	end
	return string.lower(table.concat(parts, " "))
end
function Quest.matches(name) return string.find(Quest.text(), string.lower(name), 1, true) ~= nil end
function Quest.abandon()
	local q = Quest.frame()
	Util.clickGui(q and q:FindFirstChild("Abandon"))
end
function Quest.onCapture(call) Quest.pending = { call = call, t = os.clock() } end
function Quest.learn() -- หลังรับเควสด้วยมือ ~1.5 วิ: อ่านข้อความเควสเพื่อรู้ว่าเป็นของมอนตัวไหน แล้วจำ
	local p = Quest.pending
	if p and os.clock() - p.t > 1.5 then
		Quest.pending = nil
		local best
		local txt = Quest.text()
		for _, e in ipairs(Data.mobs) do
			if string.find(txt, string.lower(e.Name), 1, true) and (not best or #e.Name > #best.Name) then best = e end
		end
		if best then
			Quest.book[best.Name] = p.call
			notify("QUEST LEARNED", "จำคำสั่งรับเควสของ " .. best.Name .. " แล้ว", false)
		end
	end
end
function Quest.resolve(name)
	local a = Quest.ARGS[name]
	if a then
		local rem = Util.remote(Quest.REMOTE)
		if rem then return Util.make(rem, rem:IsA("RemoteFunction") and "InvokeServer" or "FireServer", unpack(a)) end
	end
	return Quest.book[name]
end
-- ===== Quest auto-discovery: อ่านตารางเควสจาก ModuleScript ของเกมเอง (ไม่ต้องรับด้วยมือ) =====
-- ดัมยืนยันว่ามี ReplicatedStorage.QuestData และ ReplicatedStorage.Modules.Quests
-- ระบบ: require โมดูล > เดินตารางหาเควสที่พูดถึงชื่อมอน > ลองยิง remote ด้วยรูปแบบ argument ต่างๆ
-- > ยืนยันผลจาก UI เควส (Main.Quest) > จำรูปแบบที่สำเร็จไว้ใช้ต่อ
Quest.db, Quest.sig, Quest.dbCount, Quest.lastDiscover, Quest.backoffUntil = {}, nil, 0, 0, 0
local LV_FIELDS = { "LevelReq", "LevelMin", "MinLevel", "ReqLevel", "RequiredLevel", "Level", "Lv" }

local function mobInString(s)
	if type(s) ~= "string" or #s > 80 then return nil end
	local low = string.lower(s)
	local best
	for _, e in ipairs(Data.mobs) do
		if string.find(low, string.lower(e.Name), 1, true) and (not best or #e.Name > #best) then best = e.Name end
	end
	return best
end

function Quest.discover()
	Quest.lastDiscover = os.clock()
	table.clear(Quest.db)
	if #Data.mobs == 0 then return end
	local mods = RS:FindFirstChild("Modules")
	local seen = {}
	local function walk(t, path, depth)
		if seen[t] or depth > 6 then return end
		seen[t] = true
		local mentions = {}
		for _, v in pairs(t) do
			if type(v) == "string" then
				local m = mobInString(v)
				if m then mentions[m] = true end
			elseif type(v) == "table" then
				for k2, v2 in pairs(v) do
					local m = mobInString(k2) or mobInString(v2)
					if m then mentions[m] = true end
				end
			end
		end
		if next(mentions) and #path > 0 then
			local lvl, cf
			for _, f in ipairs(LV_FIELDS) do
				if type(t[f]) == "number" then lvl = t[f] break end
			end
			for _, v in pairs(t) do
				local ty = typeof(v)
				if ty == "CFrame" then cf = v break elseif ty == "Vector3" then cf = CFrame.new(v) break end
			end
			for m in pairs(mentions) do
				local list = Quest.db[m] or {}
				Quest.db[m] = list
				list[#list + 1] = { path = path, depth = #path, levelReq = lvl, cf = cf }
			end
		end
		for k, v in pairs(t) do
			if type(v) == "table" and (type(k) == "string" or type(k) == "number") then
				local np = table.clone(path)
				np[#np + 1] = k
				walk(v, np, depth + 1)
			end
		end
	end
	for _, m in ipairs({ RS:FindFirstChild("QuestData"), mods and mods:FindFirstChild("Quests") }) do
		if m and m:IsA("ModuleScript") then
			local ok, res = pcall(require, m)
			if ok and type(res) == "table" then pcall(walk, res, {}, 0) end
		end
	end
	local n = 0
	for _ in pairs(Quest.db) do n += 1 end
	Quest.dbCount = n
end

function Quest.candidates(mobName)
	local out = {}
	local lvl = tonumber(pv("Level")) or 1
	for _, c in ipairs(Quest.db[mobName] or {}) do out[#out + 1] = c end
	table.sort(out, function(a, b)
		local af = (not a.levelReq or a.levelReq <= lvl) and 1 or 0
		local bf = (not b.levelReq or b.levelReq <= lvl) and 1 or 0
		if af ~= bf then return af > bf end
		if a.depth ~= b.depth then return a.depth > b.depth end
		return (a.levelReq or 0) > (b.levelReq or 0)
	end)
	return out
end

Quest.SIGS = {
	function(p) return table.pack(unpack(p)) end,
	function(p) return table.pack(p[1]) end,
}
function Quest.try(rem, args, entry)
	Util.call({ remote = rem, method = rem:IsA("RemoteFunction") and "InvokeServer" or "FireServer", args = args })
	local t0 = os.clock()
	while alive and os.clock() - t0 < 1.2 do
		if Quest.active() and Quest.matches(entry.Name) then return true end
		task.wait(0.15)
	end
	return false
end
function Quest.autoAccept(entry)
	if Quest.dbCount == 0 and os.clock() - Quest.lastDiscover > 20 then pcall(Quest.discover) end
	local cands = Quest.candidates(entry.Name)
	if #cands == 0 then return false end
	local comm = Util.remote("CommF_")
	local function attempt(c)
		if Quest.sig then -- วิธีที่เคยสำเร็จ ลองก่อน
			local rem = (Quest.sig.remote == "CommF_") and comm or Util.remote(Quest.sig.remote)
			if rem then
				local args = (Quest.sig.remote == "CommF_") and table.pack("StartQuest", unpack(c.path)) or Quest.SIGS[Quest.sig.sig](c.path)
				if Quest.try(rem, args, entry) then return true end
			end
		end
		for _, rn in ipairs({ "StartQuest", "QuestRequest" }) do
			local rem = Util.remote(rn)
			if rem then
				for si, sig in ipairs(Quest.SIGS) do
					if si == 1 or #c.path > 1 then
						if Quest.try(rem, sig(c.path), entry) then Quest.sig = { remote = rn, sig = si } return true end
					end
				end
			end
		end
		if comm and Quest.try(comm, table.pack("StartQuest", unpack(c.path)), entry) then
			Quest.sig = { remote = "CommF_", sig = 0 }
			return true
		end
		return false
	end
	for ci = 1, math.min(#cands, 2) do
		local c = cands[ci]
		if attempt(c) then return true end
		if c.cf then -- เควสบางอันต้องยืนใกล้ NPC: วาร์ปไปจุดที่ข้อมูลเควสระบุแล้วลองใหม่
			Util.tp(c.cf * CFrame.new(0, 3, 0))
			task.wait(0.5)
			if attempt(c) then return true end
		end
	end
	return false
end

function Quest.dump() -- ส่งไฟล์นี้ให้ผู้พัฒนา ถ้ารับเควสอัตโนมัติไม่ติด
	local out = {}
	local function w(x) out[#out + 1] = x end
	local function dumpTable(t, indent, depth, seen)
		if depth > 3 then w(indent .. "...") return end
		local n = 0
		for k, v in pairs(t) do
			n += 1
			if n > 25 then w(indent .. "...(cap)") break end
			if type(v) == "table" then
				w(indent .. tostring(k) .. " = {")
				if not seen[v] then seen[v] = true dumpTable(v, indent .. "  ", depth + 1, seen) end
				w(indent .. "}")
			else
				w(indent .. tostring(k) .. " = " .. typeof(v) .. ":" .. string.sub(tostring(v), 1, 60))
			end
		end
	end
	local mods = RS:FindFirstChild("Modules")
	local cons = mods and mods:FindFirstChild("Constructors")
	for _, m in ipairs({ RS:FindFirstChild("QuestData"), mods and mods:FindFirstChild("Quests"), mods and mods:FindFirstChild("QuestController"), cons and cons:FindFirstChild("QuestConstructor"), RS:FindFirstChild("DialoguesList") }) do
		if m and m:IsA("ModuleScript") then
			w("=== " .. m:GetFullName() .. " ===")
			local ok, res = pcall(require, m)
			if ok and type(res) == "table" then dumpTable(res, "  ", 0, {}) else w("  require ไม่ได้: " .. tostring(res)) end
		end
	end
	w("=== QuestDB (discover) ===")
	for mob, list in pairs(Quest.db) do
		for _, c in ipairs(list) do
			local ps = {}
			for i, x in ipairs(c.path) do ps[i] = tostring(x) end
			w(mob .. " path=" .. table.concat(ps, "/") .. " lvlReq=" .. tostring(c.levelReq) .. " cf=" .. tostring(c.cf ~= nil))
		end
	end
	w("sig = " .. (Quest.sig and (Quest.sig.remote .. "#" .. Quest.sig.sig) or "-"))
	local str = table.concat(out, "\n")
	if type(writefile) == "function" then pcall(writefile, "neon_quest_dump.txt", str) end
	if type(setclipboard) == "function" then pcall(setclipboard, str) end
	notify("QUEST DUMP", "บันทึก neon_quest_dump.txt และคัดลอกลง clipboard แล้ว", false)
end

function Quest.ensure(entry)
	local now = os.clock()
	if now - Quest.lastTry < 3 then return end
	if Quest.active() and Quest.matches(entry.Name) then return end
	Quest.lastTry = now
	local call = Quest.resolve(entry.Name)
	if call then
		if Quest.active() then Quest.abandon() task.wait(0.4) end
		local npc = Quest.NPC[entry.Name]
		if npc then Util.tp(npc) task.wait(0.3) end
		Util.call(call)
		return
	end
	if now < Quest.backoffUntil then return end
	if Quest.active() then Quest.abandon() task.wait(0.4) end
	if Quest.autoAccept(entry) then
		notify("AUTO QUEST", "รับเควสของ " .. entry.Name .. " แล้ว", false)
		return
	end
	Quest.backoffUntil = os.clock() + 60
	notify("AUTO QUEST", "รับเควสอัตโนมัติไม่สำเร็จ ฟาร์มต่อโดยไม่มีเควส (ดู Dump ข้อมูลเควส แท็บ WORLD)", true)
end

-- ================= 5. HOVER + BRING MOB =================
-- Smart Hover: วาร์ปครั้งเดียวแล้วลอยนิ่งด้วย BodyVelocity(0,0,0) อัปเดตตำแหน่งเมื่อเป้าหมายหลุดระยะเท่านั้น
Hover.bv, Hover.lastTp, Hover.TOL = nil, 0, 8
function Hover.clear()
	if Hover.bv then Hover.bv:Destroy() Hover.bv = nil end
end
function Hover.to(hrp, point)
	if not Hover.bv or Hover.bv.Parent ~= hrp then
		if Hover.bv then Hover.bv:Destroy() end
		Hover.bv = new("BodyVelocity", { Name = "NeonHover", MaxForce = Vector3.new(1e9, 1e9, 1e9), Velocity = Vector3.zero, P = 1e4 }, hrp)
	end
	local now = os.clock()
	if (hrp.Position - point).Magnitude > Hover.TOL and now - Hover.lastTp > 0.25 then
		Hover.lastTp = now
		hrp.CFrame = CFrame.new(point) * hrp.CFrame.Rotation
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Safe Bring Mob
-- ข้อควรระวัง Network Ownership: มอนถูกควบคุมโดยเซิร์ฟเวอร์ (หรือผู้เล่นที่ใกล้สุด) การแก้ CFrame จากฝั่งเรา
-- จะมีผลจริงเมื่อเรามี ownership ของมอนตัวนั้นเท่านั้น ถ้าไม่มี มอนอาจ snap กลับ/เห็นรวมกองแค่ฝั่งเรา
-- จึงตั้ง SimulationRadius ให้กว้างไว้ (ถ้า executor รองรับ) และสั่งทีละรอบห่างกัน ไม่ทุกเฟรม
Mob.cache = setmetatable({}, { __mode = "k" })
function Mob.enemies() return WS:FindFirstChild("Enemies") end
function Mob.alive(m)
	if not (m and m.Parent) then return false end
	local h = m:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0 and m:FindFirstChild("HumanoidRootPart") ~= nil
end
function Mob.list(filter, maxDist)
	local e = Mob.enemies()
	local _, hrp = getRig()
	local out = {}
	if not (e and hrp) then return out end
	for _, m in ipairs(e:GetChildren()) do
		if m:IsA("Model") and Mob.alive(m) and (not filter or filter(m)) then
			local d = (m.HumanoidRootPart.Position - hrp.Position).Magnitude
			if not maxDist or d <= maxDist then out[#out + 1] = { m = m, d = d } end
		end
	end
	table.sort(out, function(a, b) return a.d < b.d end)
	for i, x in ipairs(out) do out[i] = x.m end
	return out
end
function Mob.bring(list, gather)
	if sethiddenproperty then
		pcall(sethiddenproperty, LocalPlayer, "SimulationRadius", 1e9)
		pcall(sethiddenproperty, LocalPlayer, "MaximumSimulationRadius", 1e9)
	end
	for _, m in ipairs(list) do
		local hrp = m:FindFirstChild("HumanoidRootPart")
		local hum = m:FindFirstChildOfClass("Humanoid")
		if hrp and hum then
			if not Mob.cache[m] then
				Mob.cache[m] = true
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then p.CanCollide = false end
				end
			end
			hum.WalkSpeed = 0
			hum.JumpPower = 0
			if (hrp.Position - gather).Magnitude > 3 then
				hrp.CFrame = CFrame.new(gather)
				hrp.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end

-- Hitbox ขยาย (เก็บขนาดเดิมไว้คืนค่า)
local origHitbox = setmetatable({}, { __mode = "k" })
local function setHitbox(hrp, enabled, size)
	if not (hrp and hrp:IsA("BasePart")) then return end
	if enabled then
		if not origHitbox[hrp] then origHitbox[hrp] = { hrp.Size, hrp.Transparency } end
		hrp.Size = Vector3.new(size, size, size)
		hrp.Transparency = 0.75
		hrp.CanCollide = false
	elseif origHitbox[hrp] then
		hrp.Size, hrp.Transparency = origHitbox[hrp][1], origHitbox[hrp][2]
		origHitbox[hrp] = nil
	end
end
function Mob.hitboxes()
	local e = Mob.enemies()
	if e then
		for _, m in ipairs(e:GetChildren()) do setHitbox(m:FindFirstChild("HumanoidRootPart"), Config.MobHitbox, Config.MobHitboxSize) end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			setHitbox(pl.Character:FindFirstChild("HumanoidRootPart"), Config.PlayerHitbox, Config.PlayerHitboxSize)
		end
	end
end

-- ================= 6. COMBAT =================
-- ===== Buddha AoE =====
-- ผลพระ (Buddha-Buddha) มีท่าตีที่เกมคำนวณเป้าหมายในรัศมีกว้างเอง (ระยะที่เซิร์ฟเวอร์ยอมรับจริง)
-- โหมดนี้ถือผลพระเป็นอาวุธหลัก > คลิกตีให้สคริปต์ของเกมยิง RegisterHit ของผลพระ > Hook จำ argument
-- > Fast Attack ยิงซ้ำใส่มอนทุกตัวในระยะ (ต้องมีผลนี้ในกระเป๋าก่อน)
function Combat.buddhaTool()
	local function find(c)
		if not c then return nil end
		for _, t in ipairs(c:GetChildren()) do
			if t:IsA("Tool") and (t.Name == "Buddha-Buddha" or t:GetAttribute("FruitName") == "Buddha-Buddha") then return t end
		end
		return nil
	end
	return find(LocalPlayer:FindFirstChild("Backpack")) or find(select(1, getRig()))
end
function Combat.weaponName()
	if Config.BuddhaAoE then
		local t = Combat.buddhaTool()
		if t then return t.Name end
	end
	return Config.SelectedWeapon
end

-- Auto Skill: กดปุ่มสกิลบน GUI ของเกมโดยตรง (Main.Skills.Container, ปุ่ม Mobile) ถ้าไม่มีปุ่มค่อยจำลองกดคีย์
-- ชื่อสกิลของ Buddha อนุมานจากชื่อ Animation ในดัม: Z=Transform X=Impact C=Beam V=Levitate F=Grab
Combat.skillLast = {}
function Combat.skillButtons()
	local out = {}
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local main = pg and pg:FindFirstChild("Main")
	local sk = main and main:FindFirstChild("Skills")
	local cont = sk and sk:FindFirstChild("Container")
	if not cont then return out end
	for _, d in ipairs(cont:GetDescendants()) do
		if d:IsA("TextButton") and (d.Name == "Mobile" or d.Name == "_Mobile") and not d:FindFirstAncestor("Template") then
			local key = d.Parent and string.upper(d.Parent.Name)
			if key and #key == 1 then
				local visible, p = true, d.Parent
				while p and p ~= cont do
					if p:IsA("GuiObject") and not p.Visible then visible = false break end
					p = p.Parent
				end
				if visible and not out[key] then out[key] = d end
			end
		end
	end
	return out
end
function Combat.pressSkill(key)
	local btn = Combat.skillButtons()[key]
	if btn and Util.clickGui(btn) then return true end
	if VIM then
		pcall(function()
			VIM:SendKeyEvent(true, Enum.KeyCode[key], false, game)
			task.wait(0.05)
			VIM:SendKeyEvent(false, Enum.KeyCode[key], false, game)
		end)
		return true
	end
	return false
end
function Combat.skillStep()
	if not Config.AutoSkill then return end
	local _, hrp, hum = getRig()
	if not (hrp and hum and hum.Health > 0) then return end
	local now = os.clock()
	if not (now < Combat.engagedUntil or Bounty.active or #Mob.list(nil, Config.FastRange) > 0) then return end
	local e, m = pv("Energy"), pv("MaxEnergy")
	if e and m and m > 0 and e / m * 100 < Config.SkillMinEnergy then return end
	Combat.equip()
	for _, key in ipairs({ "Z", "X", "C", "V", "F" }) do
		if Config["Skill" .. key] and now - (Combat.skillLast[key] or 0) >= Config.SkillDelay then
			Combat.skillLast[key] = now
			Combat.pressSkill(key)
			task.wait(0.15)
		end
	end
end

function Combat.equip(name)
	local char, _, hum = getRig()
	name = name or Combat.weaponName()
	if not char or not hum or char:FindFirstChild(name) then return end
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local tool = bp and bp:FindFirstChild(name)
	if tool and tool:IsA("Tool") then hum:EquipTool(tool) end
end
-- Auto Attack: คลิกโจมตีปกติ (ผ่าน Tool:Activate ซึ่งทำให้สคริปต์ของเกมยิง RegisterAttack/RegisterHit เอง
-- และ Hook จะจำ argument ไว้ให้ Fast Attack ใช้ต่อโดยอัตโนมัติ)
function Combat.activate()
	local char = select(1, getRig())
	local tool = char and char:FindFirstChildOfClass("Tool")
	if tool then pcall(function() tool:Activate() end) end
end
function Combat.canFast() return Captured["RE/RegisterHit"] ~= nil end
-- Fast Attack: ยิง RegisterAttack + RegisterHit ซ้ำ โดยเปลี่ยนเป้าหมายไปทีละตัวที่อยู่ในระยะ
function Combat.fast(targets)
	local char = select(1, getRig())
	if Captured["RE/RegisterAttack"] then Util.call(Captured["RE/RegisterAttack"]) end
	local ch = Captured["RE/RegisterHit"]
	for i = 1, math.min(#targets, Config.FastMaxTargets) do
		local tgt = targets[i]
		local a = ch.args
		local out = { n = a.n }
		for k = 1, a.n do out[k] = Hook.substMob(a[k], tgt, char, 0) end
		Util.call({ remote = ch.remote, method = ch.method, args = out })
	end
end

Combat.bossSeen = setmetatable({}, { __mode = "k" })
function Combat.bossWatch()
	if not Config.BossAlert then return end
	local e = Mob.enemies()
	if not e then return end
	for _, m in ipairs(e:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("IsBoss") == true and Mob.alive(m) and not Combat.bossSeen[m] then
			Combat.bossSeen[m] = true
			notify("BOSS SPAWN", m.Name .. " Lv." .. tostring(m:GetAttribute("Level") or "?"), false)
		end
	end
end

Combat.engagedUntil, Combat.lastBring = 0, 0
function Combat.tick()
	local _, hrp, hum = getRig()
	if not (hrp and hum and hum.Health > 0) then return end
	local now = os.clock()
	local fast = Config.FastAttack
	local engaged = now < Combat.engagedUntil
	if not (Config.AutoAttack or fast or Config.KillAura or engaged) then return end

	Combat.equip()
	local range = Config.KillAura and math.max(Config.AuraRange, Config.FastRange) or Config.FastRange
	local targets = Mob.list(nil, range)

	-- Kill Aura: มอนทุกตัวในรัศมี (ไม่จำกัดมอนเควส) ดึงมาจุดตีหน้าตัว
	if Config.KillAura and #targets > 0 and now - Combat.lastBring > 0.25 then
		Combat.lastBring = now
		Mob.bring(Mob.list(nil, Config.AuraRange), hrp.Position + hrp.CFrame.LookVector * 6)
	end

	if fast and Combat.canFast() and #targets > 0 then
		Combat.fast(targets)
	else
		Combat.activate()
	end
end

-- ================= 7. FRUIT & SAFE ZONE =================
Fruit.collecting, Fruit.atSafe, Fruit.returnCF = false, false, nil
function Fruit.list()
	local out = {}
	for _, o in ipairs(WS:GetChildren()) do
		if o:IsA("Tool") then
			local h = o:FindFirstChild("Handle")
			if h then out[#out + 1] = { obj = o, part = h } end
		elseif o:IsA("Model") and string.find(string.lower(o.Name), "fruit", 1, true) then
			local p = o:FindFirstChildWhichIsA("BasePart", true)
			if p then out[#out + 1] = { obj = o, part = p } end
		end
	end
	return out
end
function Fruit.name(f) return tostring(f.obj:GetAttribute("FruitName") or f.obj.Name) end
function Fruit.wanted(f)
	return (not Config.FruitOnlyWanted) or Config.FruitWanted == "Any" or Fruit.name(f) == Config.FruitWanted
end
Fruit.seen = setmetatable({}, { __mode = "k" })
Fruit.lastSeenAny = os.clock()
function Fruit.watch() -- แจ้งเตือนผลเกิด + ย้ายเซิร์ฟเมื่อไม่มีผลที่ต้องการนานเกินกำหนด
	local list = Fruit.list()
	local _, hrp = getRig()
	for _, f in ipairs(list) do
		if Fruit.wanted(f) then Fruit.lastSeenAny = os.clock() end
		if Config.FruitAlert and not Fruit.seen[f.obj] then
			Fruit.seen[f.obj] = true
			notify("FRUIT SPAWN", string.format("%s | %sm", Fruit.name(f), hrp and tostring(math.floor((f.part.Position - hrp.Position).Magnitude)) or "?"), false)
		end
	end
	if Config.FruitHop and not Fruit.collecting and not Fruit.atSafe and os.clock() - Fruit.lastSeenAny > Config.FruitHopWait then
		Fruit.lastSeenAny = os.clock() + 40
		World.serverHop()
	end
end
function Fruit.goSafe()
	local cf = Data.resolveSafe()
	if cf and Util.tp(cf) then
		Hover.clear()
		Fruit.atSafe = true
		notify("SAFE ZONE", "วาร์ปเข้า Safe Zone แล้ว", false)
		if Config.AutoReturnDelay > 0 then
			task.delay(Config.AutoReturnDelay, function() if alive and Fruit.atSafe then Fruit.back() end end)
		end
	else
		notify("SAFE ZONE", "ไม่พบ Safe Zone ให้วาร์ป", true)
	end
end
function Fruit.back()
	if Fruit.returnCF then
		Util.tp(Fruit.returnCF)
		notify("RETURN", "กลับจุดเดิมแล้ว", false)
	else
		notify("RETURN", "ยังไม่มีจุดเดิมที่บันทึกไว้", true)
	end
	Fruit.atSafe, Fruit.returnCF = false, nil
end
function Fruit.loop()
	local tries = setmetatable({}, { __mode = "k" })
	while alive do
		task.wait(0.5)
		if Config.AutoCollectFruit and not Fruit.atSafe then
			local _, hrp, hum = getRig()
			if hrp and hum and hum.Health > 0 then
				local best, bd
				for _, f in ipairs(Fruit.list()) do
					if (tries[f.obj] or 0) < 3 and Fruit.wanted(f) then
						local d = (f.part.Position - hrp.Position).Magnitude
						if not bd or d < bd then best, bd = f, d end
					end
				end
				if best then
					Fruit.collecting = true
					if not Fruit.returnCF then Fruit.returnCF = hrp.CFrame end -- LastCFrame ก่อนไปเก็บ
					Hover.clear()
					hrp.CFrame = best.part.CFrame * CFrame.new(0, 2, 0)
					if firetouchinterest then
						pcall(firetouchinterest, hrp, best.part, 0)
						task.wait(0.05)
						pcall(firetouchinterest, hrp, best.part, 1)
					end
					local t0 = os.clock()
					while alive and os.clock() - t0 < 2 and best.obj.Parent == WS do task.wait(0.1) end
					if best.obj.Parent ~= WS then
						notify("FRUIT", "เก็บผลไม้แล้ว: " .. tostring(best.obj:GetAttribute("FruitName") or best.obj.Name), false)
						Fruit.goSafe()
					else
						tries[best.obj] = (tries[best.obj] or 0) + 1
					end
					Fruit.collecting = false
				end
			end
		end
	end
end

-- ================= 8. MOVEMENT & BUFFS =================
Move.flyGyro, Move.flyVel, Move.origSpeed = nil, nil, nil
function Move.seaLevel()
	local w = WS:FindFirstChild("Water")
	if w and w:IsA("BasePart") then
		local y = w.Position.Y + w.Size.Y / 2
		if math.abs(y) <= 100 then return y end
	end
	return 0
end
local oldPad = WS:FindFirstChild("NeonWaterWalkPad")
if oldPad then oldPad:Destroy() end
Move.pad = new("Part", { Name = "NeonWaterWalkPad", Size = Vector3.new(28, 1, 28), Anchored = true, CanCollide = false, Transparency = 1 }, WS)

function Move.setFly(enabled)
	local _, hrp, hum = getRig()
	if enabled then
		if not (hrp and hum) then
			Config.Fly = false
			if setters.Fly then setters.Fly(false, true) end
			notify("FLY", "ยังไม่มีตัวละคร", true)
			return
		end
		if Move.flyGyro then Move.flyGyro:Destroy() end
		if Move.flyVel then Move.flyVel:Destroy() end
		Hover.clear()
		Config.Fly = true
		hum.PlatformStand = true
		Move.flyGyro = new("BodyGyro", { P = 9e4, MaxTorque = Vector3.new(9e9, 9e9, 9e9), CFrame = hrp.CFrame }, hrp)
		Move.flyVel = new("BodyVelocity", { Velocity = Vector3.zero, MaxForce = Vector3.new(9e9, 9e9, 9e9) }, hrp)
		notify("FLY", "เปิดบิน (ทิศตามกล้อง/จอย)", false)
	else
		Config.Fly = false
		if Move.flyGyro then Move.flyGyro:Destroy() Move.flyGyro = nil end
		if Move.flyVel then Move.flyVel:Destroy() Move.flyVel = nil end
		if hum then hum.PlatformStand = false end
	end
end

-- Buddha Size: ปรับสเกลฝั่ง client (เซิร์ฟเวอร์ไม่ replicate สเกลที่เราแก้ ผู้เล่นอื่นจะไม่เห็นตัวใหญ่)
local SCALE_NAMES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }
function Move.applyScale(on)
	local _, _, hum = getRig()
	if not hum then return end
	for _, n in ipairs(SCALE_NAMES) do
		local v = hum:FindFirstChild(n)
		if v and v:IsA("NumberValue") then
			if on then
				Move.origScale = Move.origScale or {}
				if not Move.origScale[n] then Move.origScale[n] = v.Value end
				v.Value = Config.BuddhaScale
			elseif Move.origScale and Move.origScale[n] then
				v.Value = Move.origScale[n]
			end
		end
	end
	if not on then Move.origScale = nil end
end

-- Dash: สแกนค่าคูลดาวน์ที่ชื่อเกี่ยวกับ dash/dodge/geppo/soru/flash แล้วตั้งเป็น 0 (ถ้าเกมมีค่าแบบนี้)
Move.dashVals, Move.dashScan, Move.dashCount = {}, 0, 0
function Move.zeroDash()
	local now = os.clock()
	if now - Move.dashScan > 3 then
		Move.dashScan = now
		table.clear(Move.dashVals)
		local char = select(1, getRig())
		for _, root in ipairs({ char, LocalPlayer }) do
			if root then
				for _, o in ipairs(root:GetDescendants()) do
					if o:IsA("NumberValue") or o:IsA("IntValue") then
						local n = string.lower(o.Name)
						if (string.find(n, "dash", 1, true) or string.find(n, "dodge", 1, true) or string.find(n, "geppo", 1, true) or string.find(n, "soru", 1, true) or string.find(n, "flash", 1, true))
							and (string.find(n, "cooldown", 1, true) or string.find(n, "cd", 1, true) or string.find(n, "delay", 1, true)) then
							Move.dashVals[#Move.dashVals + 1] = o
						end
					end
				end
			end
		end
		Move.dashCount = #Move.dashVals
	end
	for _, v in ipairs(Move.dashVals) do
		if v.Parent then pcall(function() v.Value = 0 end) end
	end
end

-- ================= 9. BOUNTY (Aim + Auto Gun) =================
function Bounty.target()
	local p = Players:FindFirstChild(Config.BountyTarget)
	local ch = p and p.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if p and p ~= LocalPlayer and ch and hum and hum.Health > 0 then return p, ch end
	return nil
end
-- ตำแหน่งเล็ง = ตำแหน่งเป้า + ความเร็ว * Prediction (วินาที)
function Bounty.aim()
	local _, ch = Bounty.target()
	if not ch then return nil end
	local part = ch:FindFirstChild(Config.AimPart == "Head" and "Head" or "HumanoidRootPart") or ch:FindFirstChild("HumanoidRootPart")
	if not part then return nil end
	return part.Position + part.AssemblyLinearVelocity * Config.Prediction, part, ch
end
function Bounty.gunName()
	local pd = LocalPlayer:FindFirstChild("PlayerData")
	local g = pd and pd:FindFirstChild("Gun")
	if g and g.Value ~= "" then return g.Value end
	return nil
end
function Bounty.tick()
	local _, hrp, hum = getRig()
	if not (hrp and hum and hum.Health > 0) then return end
	local pos = Bounty.aim()
	if not pos then return end
	if (pos - hrp.Position).Magnitude > Config.GunRange then return end
	local gun = Bounty.gunName()
	if gun then Combat.equip(gun) end
	Combat.activate()
end
-- เพิ่มเติม PvP เดิม: Kill Aura ผู้เล่น / TP Strike / ดึงลงน้ำ (เลือกเป้าจาก Dropdown)
function Bounty.auraPvp()
	local _, hrp = getRig()
	if not hrp then return end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			local r = pl.Character:FindFirstChild("HumanoidRootPart")
			local h = pl.Character:FindFirstChildOfClass("Humanoid")
			if r and h and h.Health > 0 and not Bounty.isFriendly(pl) and (r.Position - hrp.Position).Magnitude <= Config.AuraPvpRange then
				r.CanCollide = false
				r.CFrame = hrp.CFrame * CFrame.new(0, 0, -4.5)
			end
		end
	end
	Combat.activate()
end
function Bounty.strike()
	local p, ch = Bounty.target()
	local _, hrp = getRig()
	if not (p and ch and hrp) then notify("BOUNTY", "ยังไม่ได้เลือกเป้า/เป้าตายแล้ว", true) return end
	hrp.CFrame = ch.HumanoidRootPart.CFrame * CFrame.new(0, 0, 3.5)
	for _ = 1, 8 do Combat.activate() task.wait(0.05) end
	notify("STRIKE", "วาร์ปตี " .. p.Name, false)
end
function Bounty.toWater()
	local p, ch = Bounty.target()
	if not (p and ch) then notify("BOUNTY", "ยังไม่ได้เลือกเป้า/เป้าตายแล้ว", true) return end
	local r = ch.HumanoidRootPart
	r.CFrame = CFrame.new(r.Position.X, Move.seaLevel() - 8, r.Position.Z)
	notify("WATER PULL", "ดึง " .. p.Name .. " ลงน้ำ (เห็นเฉพาะฝั่งเรา)", false)
end
function Bounty.playerOptions()
	local list = {}
	local _, myHrp = getRig()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then
			local lvl = p:FindFirstChild("Level")
			local ls = p:FindFirstChild("leaderstats")
			local b = ls and ls:FindFirstChild("Bounty/Honor")
			local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local dist = (r and myHrp) and math.floor((r.Position - myHrp.Position).Magnitude) or 99999
			list[#list + 1] = {
				value = p.Name, dist = dist,
				text = string.format("%s | Lv.%s | B:%s | %s", p.DisplayName, lvl and lvl.Value or "?", b and math.floor(b.Value) or "?", dist < 99999 and (dist .. "m") or "?"),
			}
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)
	return list
end

-- Team/Friend filter: ไม่ล็อก ไม่ตี ไม่นับเป็นภัย
function Bounty.isFriendly(p)
	if Config.IgnoreTeam and p.Team ~= nil and p.Team == LocalPlayer.Team then return true end
	if Config.IgnoreFriends then
		local ok, f = pcall(function() return LocalPlayer:IsFriendsWith(p.UserId) end)
		if ok and f then return true end
	end
	return false
end
function Bounty.inSafe(pos) -- ผู้เล่นใน Safe Zone ทำดาเมจไม่ได้ ข้ามไป
	local f = WS:FindFirstChild("SafeZones")
	if not f then return false end
	for _, part in ipairs(f:GetChildren()) do
		if part:IsA("BasePart") then
			local rel = part.CFrame:PointToObjectSpace(pos)
			if math.abs(rel.X) <= part.Size.X / 2 + 10 and math.abs(rel.Z) <= part.Size.Z / 2 + 10 and math.abs(rel.Y) <= part.Size.Y / 2 + 60 then return true end
		end
	end
	return false
end

-- Bounty Hunter Auto + Target Queue: เลือกเป้าค่าหัวสูงสุดที่เข้าเงื่อนไข > ลอยตาม > ยิง/ตี > เป้าตายแล้วเปลี่ยนเป้าถัดไป
Bounty.done, Bounty.active, Bounty.wasActive, Bounty.lastName = {}, false, false, nil
function Bounty.pickNext()
	local myLv = tonumber(pv("Level")) or 1
	local best, bs
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and not Bounty.isFriendly(p) and not (Bounty.done[p.Name] and os.clock() - Bounty.done[p.Name] < 60) then
			local ch = p.Character
			local r = ch and ch:FindFirstChild("HumanoidRootPart")
			local h = ch and ch:FindFirstChildOfClass("Humanoid")
			local lvl = p:FindFirstChild("Level")
			local ls = p:FindFirstChild("leaderstats")
			local b = ls and ls:FindFirstChild("Bounty/Honor")
			local bv = b and b.Value or 0
			if r and h and h.Health > 0 and bv >= Config.BountyMinB and (not lvl or lvl.Value <= myLv + Config.BountyLvlDiff) and not Bounty.inSafe(r.Position) then
				if not bs or bv > bs then best, bs = p, bv end
			end
		end
	end
	return best
end
function Bounty.autoStep()
	if not Config.BountyAuto then
		if Bounty.wasActive then Bounty.wasActive = false Bounty.active = false Hover.clear() end
		return
	end
	local _, hrp, hum = getRig()
	if not (hrp and hum and hum.Health > 0) or Fruit.atSafe or Fruit.collecting then Bounty.active = false return end
	local p, ch = Bounty.target()
	if not p or Bounty.isFriendly(p) then
		if Bounty.lastName then Bounty.done[Bounty.lastName] = os.clock() Bounty.lastName = nil end
		local nxt = Bounty.pickNext()
		if not nxt then
			Bounty.active = false
			if Bounty.wasActive then Bounty.wasActive = false Hover.clear() end
			return
		end
		Config.BountyTarget = nxt.Name
		if setters.BountyTarget then setters.BountyTarget(nxt.Name, true) end
		Bounty.lastName = nxt.Name
		notify("BOUNTY TARGET", nxt.DisplayName, false)
		p, ch = Bounty.target()
		if not p then return end
	end
	Bounty.lastName = p.Name
	local r = ch:FindFirstChild("HumanoidRootPart")
	if not r then return end
	if Bounty.inSafe(r.Position) then Bounty.done[p.Name] = os.clock() Config.BountyTarget = "" return end
	Bounty.active, Bounty.wasActive = true, true
	local gun = Bounty.gunName()
	Hover.to(hrp, r.Position + Vector3.new(0, gun and 14 or 4, 0))
	Combat.equip(gun or Config.SelectedWeapon)
	Combat.activate()
end
function Bounty.escapeCheck() -- เลือดต่ำ + มีผู้เล่นศัตรูใกล้ = เข้า Safe Zone
	if not Config.EscapeMode or Fruit.atSafe then return end
	local _, hrp, hum = getRig()
	if not (hrp and hum and hum.Health > 0 and hum.MaxHealth > 0) then return end
	if hum.Health / hum.MaxHealth * 100 > Config.EscapeHp then return end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and not Bounty.isFriendly(p) and p.Character then
			local r = p.Character:FindFirstChild("HumanoidRootPart")
			if r and (r.Position - hrp.Position).Magnitude <= Config.EscapeRange then
				if not Fruit.returnCF then Fruit.returnCF = hrp.CFrame end
				Bounty.active = false
				Fruit.goSafe()
				notify("ESCAPE", "เลือดต่ำและมีผู้เล่นใกล้ เข้า Safe Zone", true)
				return
			end
		end
	end
end

-- ================= 10. WORLD & MISC =================
-- Stats: อัปตามสัดส่วนน้ำหนัก (สเตตัสอยู่บน Player ตรงๆ) วิธีกด: ปุ่ม Add ใน GUI ของเกม > remote สำรอง
local STAT_NAMES = { "Melee", "Defense", "Sword", "Gun", "Blox Fruit" }
local STAT_KEY = { Melee = "StatW_Melee", Defense = "StatW_Defense", Sword = "StatW_Sword", Gun = "StatW_Gun", ["Blox Fruit"] = "StatW_BloxFruit" }
local STAT_METHODS = {
	function(stat)
		local pg = LocalPlayer:FindFirstChild("PlayerGui")
		local main = pg and pg:FindFirstChild("Main")
		local st = main and main:FindFirstChild("Stats")
		local cont = st and st:FindFirstChild("Container")
		local row = cont and cont:FindFirstChild(stat)
		return Util.clickGui(row and row:FindFirstChild("Add"))
	end,
	function(stat) local r = Util.remote("RequestAddStat") if r then r:FireServer(stat, 1) end end,
	function(stat) local r = Util.remote("AddStat") if r then r:FireServer(stat, 1) end end,
	function(stat) local r = Util.remote("CommF_") if r then task.spawn(function() pcall(function() r:InvokeServer("AddPoint", stat, 1) end) end) end end,
}
World.statMethod, World.lastStatWarn = nil, 0
function World.addStat(stat)
	local val = LocalPlayer:FindFirstChild(stat)
	if not (val and val:IsA("ValueBase")) then return false end
	if World.statMethod then pcall(STAT_METHODS[World.statMethod], stat) return true end
	local before = val.Value
	for i, fn in ipairs(STAT_METHODS) do
		if pcall(fn, stat) then
			local t0 = os.clock()
			while os.clock() - t0 < 0.6 and val.Value <= before do task.wait(0.05) end
			if val.Value > before then
				World.statMethod = i
				notify("STATS", "อัปสเตตัสสำเร็จ (วิธี #" .. i .. ")", false)
				return true
			end
		end
	end
	if os.clock() - World.lastStatWarn > 10 then
		World.lastStatWarn = os.clock()
		notify("STATS", "อัปสเตตัสไม่สำเร็จ (ทุกวิธีไม่ผ่าน)", true)
	end
	return false
end
function World.pickStat() -- เลือกสเตตัสที่ "ขาด" สัดส่วนที่สุด
	local best, bestScore
	for _, st in ipairs(STAT_NAMES) do
		local w = Config[STAT_KEY[st]] or 0
		if w > 0 then
			local score = (pv(st) or 0) / w
			if not bestScore or score < bestScore then best, bestScore = st, score end
		end
	end
	return best
end

-- Auto Buy Fighting Style: ตรวจเงิน Beli + ยังไม่มี > ซื้อ > ตรวจผลว่าได้จริง
-- FILL: ราคา/คำสั่งซื้อด้านล่างเป็นค่าตามเกม Blox Fruits ต้นฉบับ (ยังไม่ยืนยันกับแมพนี้ ดู Remote Spy ตอนซื้อด้วยมือ)
World.STYLES = {
	{ Name = "Dark Step", Alias = { "dark step", "black leg", "dark leg" }, Price = 150000, Buy = { "BuyBlackLeg" } },
	{ Name = "Electric", Alias = { "electric", "electro" }, Price = 500000, Buy = { "BuyElectro" } },
	{ Name = "Water Kung Fu", Alias = { "water kung fu", "fishman karate" }, Price = 750000, Buy = { "BuyFishmanKarate" } },
}
function World.ownsStyle(st)
	local function has(container)
		if not container then return false end
		for _, c in ipairs(container:GetChildren()) do
			local n = string.lower(c.Name)
			for _, a in ipairs(st.Alias) do if n == a then return true end end
		end
		return false
	end
	local pd = LocalPlayer:FindFirstChild("PlayerData")
	local fs = pd and pd:FindFirstChild("FightStyle")
	if fs then for _, a in ipairs(st.Alias) do if string.lower(fs.Value) == a then return true end end end
	return has(LocalPlayer:FindFirstChild("Backpack")) or has(select(1, getRig())) or has(LocalPlayer:FindFirstChild("MasteryData"))
end
World.lastStyleTry = 0
function World.buyStyles()
	if os.clock() - World.lastStyleTry < 8 then return end
	for _, st in ipairs(World.STYLES) do
		if not World.ownsStyle(st) and beli() >= st.Price then
			World.lastStyleTry = os.clock()
			local comm = Util.remote("CommF_")
			local res
			if comm then
				local ok, r = pcall(function() return comm:InvokeServer(unpack(st.Buy)) end)
				res = ok and r or nil
			end
			task.wait(1.2)
			if World.ownsStyle(st) then
				notify("STYLE", "ซื้อหมัด " .. st.Name .. " สำเร็จ", false)
				Combat.equip(st.Name)
			else
				notify("STYLE", st.Name .. " ซื้อไม่สำเร็จ (ตอบกลับ: " .. tostring(res) .. ") ดู Remote Spy แล้วแก้ World.STYLES", true)
			end
			return
		end
	end
end

-- Haki: Buso (Remotes.EquipBuso, ต้อง HasBuso = true) + Ken/Observation (ตรวจผลจาก Player attribute KenActive)
function World.haki()
	if Config.AutoBuso and pv("HasBuso") == true then
		local eq = Util.remote("EquipBuso")
		if eq and eq:IsA("RemoteEvent") then pcall(function() eq:FireServer() end) end
	end
	if Config.AutoKen and LocalPlayer:GetAttribute("KenUnlocked") == true and LocalPlayer:GetAttribute("KenActive") ~= true then
		local attempts = {
			function() local c = Captured["CommE:Ken"] if c then Util.call(c) end end,
			function() local r = Util.remote("CommE") if r then pcall(function() r:FireServer("Ken", true) end) end end,
			function() if VIM then VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game) task.wait(0.05) VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game) end end,
		}
		for _, fn in ipairs(attempts) do
			pcall(fn)
			task.wait(0.5)
			if LocalPlayer:GetAttribute("KenActive") == true then break end
		end
	end
end

-- Auto Chest
World.chestCache, World.chestScan, World.visited = {}, 0, {}
function World.chests()
	local now = os.clock()
	if now - World.chestScan > 15 then
		World.chestScan = now
		table.clear(World.chestCache)
		for _, o in ipairs(WS:GetDescendants()) do
			if (o:IsA("BasePart") or o:IsA("Model")) and string.match(o.Name, "^Chest%d*$") then World.chestCache[#World.chestCache + 1] = o end
		end
	end
	return World.chestCache
end
function World.chestStep()
	local _, hrp = getRig()
	if not hrp then return end
	local best, bd
	for _, c in ipairs(World.chests()) do
		local p = c.Parent and Util.posOf(c)
		if p and (not World.visited[c] or os.clock() - World.visited[c] > 120) then
			local d = (p - hrp.Position).Magnitude
			if not bd or d < bd then best, bd = c, d end
		end
	end
	if best then
		World.visited[best] = os.clock()
		Hover.clear()
		hrp.CFrame = CFrame.new(Util.posOf(best) + Vector3.new(0, 3, 0))
		local part = best:IsA("BasePart") and best or best:FindFirstChildWhichIsA("BasePart", true)
		if part and firetouchinterest then
			pcall(firetouchinterest, hrp, part, 0)
			task.wait(0.05)
			pcall(firetouchinterest, hrp, part, 1)
		end
		task.wait(0.5) -- หน่วงกันเด้งออก
	end
end

function World.tpTo(value)
	local kind, name = string.match(value or "", "^(%w+)/(.+)$")
	local root = kind and WS:FindFirstChild(kind)
	local inst = root and root:FindFirstChild(name)
	local p = inst and Util.posOf(inst)
	if not p then notify("TELEPORT", "เลือกปลายทางก่อน (หรือกด Refresh)", true) return end
	Hover.clear()
	Util.tp(CFrame.new(p + Vector3.new(0, kind == "Map" and 40 or 6, 0)))
	notify("TELEPORT", "วาร์ปไป " .. name, false)
end

function World.fpsBoost()
	for _, o in ipairs(WS:GetDescendants()) do
		if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") then pcall(function() o.Enabled = false end)
		elseif o:IsA("BasePart") and o.Material == Enum.Material.Glass then pcall(function() o.Material = Enum.Material.SmoothPlastic end) end
	end
	notify("FPS BOOST", "ลดเอฟเฟกต์หนักแล้ว", false)
end
-- Auto-load หลังย้ายเซิร์ฟ/รีจอยน์: เซฟสคริปต์นี้เป็นไฟล์ NeonOverdrive_Autoload.lua ในโฟลเดอร์ workspace ของ executor
function World.queueReload()
	if queue_on_teleport and type(isfile) == "function" and type(readfile) == "function" and isfile("NeonOverdrive_Autoload.lua") then
		pcall(queue_on_teleport, "loadstring(readfile(\"NeonOverdrive_Autoload.lua\"))()")
		return true
	end
	return false
end

-- Auto Mastery: อ่าน Player attribute Mastery_<ชื่ออาวุธ> แล้วสลับไปอาวุธที่มาสเตอรี่ต่ำสุดที่ยังไม่ถึงเป้า
function World.mastery()
	if not Config.AutoMastery then return end
	local best, bl
	local function consider(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") then
				local key = string.gsub(t.Name, "[%s%-]", "_")
				local lv = LocalPlayer:GetAttribute("Mastery_" .. key)
				if type(lv) == "number" and lv < Config.MasteryTarget and (not bl or lv < bl) then best, bl = t.Name, lv end
			end
		end
	end
	consider(LocalPlayer:FindFirstChild("Backpack"))
	consider(select(1, getRig()))
	if best then
		if best ~= Config.SelectedWeapon then
			Config.SelectedWeapon = best
			if setters.SelectedWeapon then setters.SelectedWeapon(best, true) end
			notify("MASTERY", "ฟาร์มมาสเตอรี่ " .. best .. " (Lv." .. tostring(bl) .. ")", false)
		end
	else
		Config.AutoMastery = false
		if setters.AutoMastery then setters.AutoMastery(false, true) end
		notify("MASTERY", "ทุกอาวุธถึงเป้าแล้ว", false)
	end
end

-- Event Pack: เก็บของอีเวนต์ (Gift/Present/Candy) ใน workspace.Event แบบวาร์ป + touch/prompt/click
World.eventCache, World.eventScan, World.eventVisited = {}, 0, {}
function World.eventItems()
	local now = os.clock()
	if now - World.eventScan > 10 then
		World.eventScan = now
		table.clear(World.eventCache)
		local ev = WS:FindFirstChild("Event")
		if ev then
			for _, o in ipairs(ev:GetDescendants()) do
				if o:IsA("BasePart") or o:IsA("Model") then
					local n = string.lower(o.Name)
					if string.find(n, "gift", 1, true) or string.find(n, "present", 1, true) or string.find(n, "candy", 1, true) then
						World.eventCache[#World.eventCache + 1] = o
					end
				end
			end
		end
	end
	return World.eventCache
end
function World.eventStep()
	local _, hrp = getRig()
	if not hrp then return end
	local best, bd
	for _, o in ipairs(World.eventItems()) do
		local pos = o.Parent and Util.posOf(o)
		if pos and (not World.eventVisited[o] or os.clock() - World.eventVisited[o] > 90) then
			local d = (pos - hrp.Position).Magnitude
			if not bd or d < bd then best, bd = o, d end
		end
	end
	if not best then return end
	World.eventVisited[best] = os.clock()
	Hover.clear()
	hrp.CFrame = CFrame.new(Util.posOf(best) + Vector3.new(0, 3, 0))
	task.wait(0.15)
	local part = best:IsA("BasePart") and best or best:FindFirstChildWhichIsA("BasePart", true)
	if part and firetouchinterest then
		pcall(firetouchinterest, hrp, part, 0)
		task.wait(0.05)
		pcall(firetouchinterest, hrp, part, 1)
	end
	for _, d in ipairs(best:GetDescendants()) do
		if d:IsA("ProximityPrompt") and fireproximityprompt then pcall(fireproximityprompt, d)
		elseif d:IsA("ClickDetector") and fireclickdetector then pcall(fireclickdetector, d) end
	end
	task.wait(0.5)
end

-- Auto Rejoin: หลุด/โดนเตะ ให้กลับเข้าเซิร์ฟเดิม (ถ้าไม่ได้ ค่อยเซิร์ฟใหม่) และโหลดสคริปต์ต่อถ้าตั้ง Autoload ไว้
function World.setupRejoin()
	track(game:GetService("GuiService").ErrorMessageChanged:Connect(function()
		if not (alive and Config.AutoRejoin) then return end
		pcall(World.save, true)
		World.queueReload()
		task.wait(2)
		pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
		task.wait(8)
		pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end)
	end))
end

-- Death Handler: ตายแล้วเลือกได้ Resume (ฟาร์มต่อ) / Stop (ปิดโหมดอัตโนมัติ) / Hop (ย้ายเซิร์ฟ)
Move.deaths = 0
function World.onDeath()
	Move.deaths += 1
	notify("DEATH", "ตายครั้งที่ " .. Move.deaths .. " | โหมด: " .. Config.DeathMode, true)
	if Config.DeathMode == "Stop" then
		for _, k in ipairs({ "AutoFarm", "AutoBoss", "BountyAuto", "AutoCollectFruit", "AutoChest", "AutoEvent", "KillAura", "KillAuraPvp", "BountyGun" }) do
			if Config[k] then
				Config[k] = false
				if setters[k] then setters[k](false, true) end
			end
		end
	elseif Config.DeathMode == "Hop" then
		task.delay(3, World.serverHop)
	end
end

function World.serverHop()
	notify("SERVER HOP", "กำลังย้ายเซิร์ฟเวอร์...", false)
	pcall(World.save, true)
	World.queueReload()
	task.spawn(function()
		local ok = pcall(function()
			local url = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100", game.PlaceId)
			local body
			if request then local r = request({ Url = url, Method = "GET" }) body = r and r.Body end
			if not body then body = game:HttpGet(url) end
			for _, s in ipairs(HttpService:JSONDecode(body).data or {}) do
				if s.id ~= game.JobId and s.playing < s.maxPlayers then
					TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, LocalPlayer)
					return
				end
			end
			error("no server")
		end)
		if not ok then pcall(function() TeleportService:Teleport(game.PlaceId, LocalPlayer) end) end
	end)
end

-- Config file
World.cfgFile = "NeonOverdriveV9_Config.json"
function World.save(silent)
	if type(writefile) ~= "function" then if not silent then notify("CONFIG", "ไม่รองรับ writefile", true) end return end
	local t = {}
	for k, v in pairs(Config) do
		local tv = type(v)
		if k ~= "Fly" and (tv == "boolean" or tv == "number" or tv == "string") then t[k] = v end
	end
	local ok = pcall(function() writefile(World.cfgFile, HttpService:JSONEncode(t)) end)
	if not silent then notify("CONFIG", ok and "บันทึกแล้ว" or "บันทึกไม่สำเร็จ", not ok) end
end
function World.load(silent)
	if not (type(isfile) == "function" and type(readfile) == "function" and isfile(World.cfgFile)) then if not silent then notify("CONFIG", "ไม่พบไฟล์", true) end return end
	local ok, d = pcall(function() return HttpService:JSONDecode(readfile(World.cfgFile)) end)
	if ok and type(d) == "table" then
		for k, v in pairs(d) do
			if k ~= "Fly" and Config[k] ~= nil and type(v) == type(Config[k]) then
				Config[k] = v
				if setters[k] then setters[k](v, true) end
			end
		end
		Mob.hitboxes()
		Move.applyScale(Config.BuddhaSize)
		if not silent then notify("CONFIG", "โหลดแล้ว", false) end
	else
		if not silent then notify("CONFIG", "ไฟล์เสีย", true) end
	end
end

-- ================= 11. UI =================
local Main = new("Frame", { Name = "MainWindow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.fromOffset(540, 350), BackgroundColor3 = Palette.Bg, BorderSizePixel = 0, Active = true }, ScreenGui)
round(Main, 12)
do
	local s = stroke(Main, Color3.new(1, 1, 1), 1.4, 0.1)
	new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Palette.NeonBright), ColorSequenceKeypoint.new(1, Palette.NeonSoft) }), Rotation = 45 }, s)
	new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Palette.BgTop), ColorSequenceKeypoint.new(1, Palette.Bg) }), Rotation = 90 }, Main)
end
local uiScale = new("UIScale", { Scale = 1 }, Main)
do
	local function fit()
		local cam = WS.CurrentCamera
		if cam then uiScale.Scale = math.clamp(math.min(cam.ViewportSize.X / 600, cam.ViewportSize.Y / 400), 0.55, 1) end
	end
	fit()
	if WS.CurrentCamera then track(WS.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)) end
end

local function makeDraggable(handle, target, scaleObj, onTap)
	local dragging, moved, startPos, startUi = false, false, nil, nil
	track(handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, moved, startPos, startUi = true, false, input.Position, target.Position
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false c:Disconnect()
					if not moved and onTap then onTap() end
				end
			end)
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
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

local Top = new("Frame", { Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = Palette.Panel, BorderSizePixel = 0 }, Main)
round(Top, 12)
new("Frame", { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), BackgroundColor3 = Palette.Panel, BorderSizePixel = 0 }, Top)
new("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Palette.Neon, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, Top)
round(new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.new(0, 16, 0.5, -4), BackgroundColor3 = Palette.NeonBright, BorderSizePixel = 0 }, Top), 4)
new("TextLabel", { Size = UDim2.new(1, -120, 1, 0), Position = UDim2.new(0, 32, 0, 0), BackgroundTransparency = 1, RichText = true, Text = 'NEON OVERDRIVE  <font color="rgb(198,98,255)">V10</font>', TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Palette.Text, Font = Enum.Font.GothamBold, TextSize = 13 }, Top)
local HideBtn = new("TextButton", { Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -38, 0.5, -14), BackgroundColor3 = Palette.Card, Text = "×", TextColor3 = Palette.NeonBright, Font = Enum.Font.GothamBold, TextSize = 17, AutoButtonColor = false }, Top)
round(HideBtn, 7) stroke(HideBtn, Palette.Neon, 1, 0.6)
HideBtn.MouseButton1Click:Connect(function() Main.Visible = false end)
makeDraggable(Top, Main, uiScale)

local FloatBtn = new("TextButton", { Size = UDim2.fromOffset(42, 42), Position = UDim2.new(0, 14, 0.3, 0), BackgroundColor3 = Palette.Panel, Text = "N", TextColor3 = Palette.NeonBright, Font = Enum.Font.GothamBlack, TextSize = 18, AutoButtonColor = false }, ScreenGui)
round(FloatBtn, 21) stroke(FloatBtn, Palette.NeonBright, 1.4, 0.15)
makeDraggable(FloatBtn, FloatBtn, nil, function() Main.Visible = not Main.Visible end)

local Side = new("Frame", { Size = UDim2.new(0, 110, 1, -52), Position = UDim2.new(0, 8, 0, 48), BackgroundTransparency = 1 }, Main)
local TabHolder = new("Frame", { Size = UDim2.new(1, 0, 1, -50), BackgroundTransparency = 1 }, Side)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, TabHolder)
local StatusCard = new("Frame", { Size = UDim2.new(1, 0, 0, 42), Position = UDim2.new(0, 0, 1, -42), BackgroundColor3 = Palette.Card, BorderSizePixel = 0 }, Side)
round(StatusCard, 8) stroke(StatusCard, Palette.Neon, 1, 0.65)
local StatusA = new("TextLabel", { Size = UDim2.new(1, -16, 0, 18), Position = UDim2.new(0, 8, 0, 4), BackgroundTransparency = 1, Text = "LV -", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Palette.NeonBright, Font = Enum.Font.Code, TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd }, StatusCard)
local StatusB = new("TextLabel", { Size = UDim2.new(1, -16, 0, 18), Position = UDim2.new(0, 8, 0, 21), BackgroundTransparency = 1, Text = "-", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Palette.Muted, Font = Enum.Font.Code, TextSize = 10, TextTruncate = Enum.TextTruncate.AtEnd }, StatusCard)
new("Frame", { Size = UDim2.new(0, 1, 1, -62), Position = UDim2.new(0, 124, 0, 52), BackgroundColor3 = Palette.Neon, BackgroundTransparency = 0.7, BorderSizePixel = 0 }, Main)
local Content = new("Frame", { Size = UDim2.new(1, -140, 1, -56), Position = UDim2.new(0, 132, 0, 50), BackgroundTransparency = 1 }, Main)

-- คอมโพเนนต์
local pages, tabButtons, orderOf = {}, {}, {}
local function nextOrder(parent) orderOf[parent] = (orderOf[parent] or 0) + 1 return orderOf[parent] end
local function buildPage(name)
	local sf = new("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = Palette.NeonBright, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false }, Content)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
	new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, sf)
	pages[name] = sf
	return sf
end
local function openTab(name)
	for k, p in pairs(pages) do p.Visible = (k == name) end
	for k, b in pairs(tabButtons) do
		local act = (k == name)
		TweenService:Create(b.btn, TweenInfo.new(0.12), { BackgroundColor3 = act and Palette.NeonSoft or Palette.Card, TextColor3 = act and Palette.Text or Palette.Muted }):Play()
		b.bar.Visible = act
	end
end
do
	for i, name in ipairs({ "MAIN", "COMBAT", "FRUIT", "MOVE", "BOUNTY", "WORLD" }) do
		local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), LayoutOrder = i, BackgroundColor3 = Palette.Card, Text = name, TextColor3 = Palette.Muted, Font = Enum.Font.GothamBold, TextSize = 11, AutoButtonColor = false }, TabHolder)
		round(b, 8)
		local bar = new("Frame", { Size = UDim2.new(0, 3, 1, -12), Position = UDim2.new(0, 4, 0, 6), BackgroundColor3 = Palette.NeonBright, BorderSizePixel = 0, Visible = false }, b)
		round(bar, 2)
		tabButtons[name] = { btn = b, bar = bar }
		b.MouseButton1Click:Connect(function() openTab(name) end)
		buildPage(name)
	end
end

local function section(parent, text)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Text = string.upper(text), TextColor3 = Palette.Muted, Font = Enum.Font.GothamBold, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom, LayoutOrder = nextOrder(parent) }, parent)
end
local function hoverFx(btn, base, over)
	btn.MouseEnter:Connect(function() TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = over }):Play() end)
	btn.MouseLeave:Connect(function() TweenService:Create(btn, TweenInfo.new(0.1), { BackgroundColor3 = base }):Play() end)
end
local function makeCard(parent, h)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Palette.Card, BorderSizePixel = 0, LayoutOrder = nextOrder(parent) }, parent)
	round(row, 8) stroke(row, Palette.Neon, 1, 0.65)
	return row
end
local function rowLabel(row, text, w, y, h)
	return new("TextLabel", { Size = UDim2.new(w or 1, -20, 0, h or 34), Position = UDim2.new(0, 12, 0, y or 0), BackgroundTransparency = 1, Text = text, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Palette.Text, Font = Enum.Font.GothamMedium, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd }, row)
end
local function infoLabel(parent, text, h)
	local l = new("TextLabel", { Size = UDim2.new(1, 0, 0, h or 30), BackgroundTransparency = 1, Text = text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Palette.Muted, Font = Enum.Font.Gotham, TextSize = 10, LayoutOrder = nextOrder(parent) }, parent)
	return l
end

local function toggle(parent, text, key, onChange)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Palette.Card, Text = "", AutoButtonColor = false, LayoutOrder = nextOrder(parent) }, parent)
	round(row, 8) stroke(row, Palette.Neon, 1, 0.65)
	hoverFx(row, Palette.Card, Palette.CardHover)
	rowLabel(row, text, 1, 0, 34).Size = UDim2.new(1, -72, 1, 0)
	local pill = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10), BackgroundColor3 = Palette.Dim, BorderSizePixel = 0 }, row)
	round(pill, 10)
	local dot = new("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.new(0, 3, 0.5, -7), BackgroundColor3 = Palette.Muted, BorderSizePixel = 0 }, pill)
	round(dot, 7)
	local state = (key and Config[key]) and true or false
	local function paint(v, instant)
		local info = TweenInfo.new(instant and 0 or 0.14)
		TweenService:Create(pill, info, { BackgroundColor3 = v and Palette.Neon or Palette.Dim }):Play()
		TweenService:Create(dot, info, { Position = v and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7), BackgroundColor3 = v and Palette.Text or Palette.Muted }):Play()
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
end
local function button(parent, text, fn, accent)
	local base = accent and Palette.NeonSoft or Palette.Card
	local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = base, Text = text, TextColor3 = Palette.Text, Font = Enum.Font.GothamBold, TextSize = 12, AutoButtonColor = false, TextTruncate = Enum.TextTruncate.AtEnd, LayoutOrder = nextOrder(parent) }, parent)
	round(b, 8) stroke(b, Palette.NeonBright, 1, accent and 0.3 or 0.6)
	hoverFx(b, base, accent and Palette.Neon or Palette.CardHover)
	b.MouseButton1Click:Connect(function() fn() end)
	return b
end
local function input(parent, label, placeholder, key, fn)
	local row = makeCard(parent, 36)
	rowLabel(row, label, 0.42, 0, 36)
	local tb = new("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.new(0.58, -12, 0, 26), Position = UDim2.new(1, -6, 0.5, 0), BackgroundColor3 = Palette.Panel, Text = key and tostring(Config[key]) or "", PlaceholderText = placeholder, PlaceholderColor3 = Palette.Muted, TextColor3 = Palette.Text, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false }, row)
	round(tb, 6) stroke(tb, Palette.Neon, 1, 0.6)
	tb.FocusLost:Connect(function() fn(tb.Text, tb) end)
	if key then setters[key] = function(v) tb.Text = tostring(v) end end
end
local function slider(parent, text, key, min, max, step, suffix, onChange)
	local row = makeCard(parent, 46)
	rowLabel(row, text, 0.65, 0, 26)
	local valLbl = new("TextLabel", { Size = UDim2.new(0.35, -12, 0, 26), Position = UDim2.new(0.65, 0, 0, 0), BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Palette.NeonBright, Font = Enum.Font.Code, TextSize = 12 }, row)
	local tr = new("Frame", { Size = UDim2.new(1, -24, 0, 6), Position = UDim2.new(0, 12, 0, 31), BackgroundColor3 = Palette.Dim, BorderSizePixel = 0 }, row)
	round(tr, 3)
	local fill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Palette.Neon, BorderSizePixel = 0 }, tr)
	round(fill, 3)
	local knob = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Palette.Text, BorderSizePixel = 0, ZIndex = 2 }, tr)
	round(knob, 7) stroke(knob, Palette.NeonBright, 1.5, 0)
	local hit = new("TextButton", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 0, 22), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, row)
	local function set(v, silent)
		v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
		v = math.floor(v * 1000 + 0.5) / 1000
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
		local w = tr.AbsoluteSize.X
		if w > 0 then set(min + math.clamp((x - tr.AbsolutePosition.X) / w, 0, 1) * (max - min)) end
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true parent.ScrollingEnabled = false fromX(i.Position.X)
		end
	end)
	track(UIS.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then fromX(i.Position.X) end
	end))
	track(UIS.InputEnded:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then dragging = false parent.ScrollingEnabled = true end
	end))
	setters[key] = set
end
local function segmented(parent, text, key, options)
	local row = makeCard(parent, 58)
	rowLabel(row, text, 1, 3, 20)
	local holder = new("Frame", { Size = UDim2.new(1, -16, 0, 26), Position = UDim2.new(0, 8, 0, 25), BackgroundTransparency = 1 }, row)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	local btns = {}
	local function paint(v)
		for name, b in pairs(btns) do
			b.BackgroundColor3 = (name == v) and Palette.NeonSoft or Palette.Panel
			b.TextColor3 = (name == v) and Palette.Text or Palette.Muted
		end
	end
	for i, name in ipairs(options) do
		local b = new("TextButton", { Size = UDim2.new(1 / #options, -4, 1, 0), LayoutOrder = i, BackgroundColor3 = Palette.Panel, Text = name, TextColor3 = Palette.Muted, Font = Enum.Font.GothamBold, TextSize = 10, AutoButtonColor = false }, holder)
		round(b, 6)
		btns[name] = b
		b.MouseButton1Click:Connect(function() Config[key] = name paint(name) end)
	end
	paint(Config[key])
	setters[key] = function(v) paint(v) end
end
-- Dropdown: รายการสร้างสดทุกครั้งที่เปิด + ปุ่ม Refresh ในลิสต์ (ผู้ใช้ไม่ต้องพิมพ์ชื่อเอง)
local function dropdown(parent, label, key, getOptions, onPick)
	local card = new("Frame", { Size = UDim2.new(1, 0, 0, 36), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Palette.Card, BorderSizePixel = 0, LayoutOrder = nextOrder(parent) }, parent)
	round(card, 8) stroke(card, Palette.Neon, 1, 0.65)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 4) }, card)
	local head = new("TextButton", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = 1 }, card)
	rowLabel(head, label, 0.4, 0, 36)
	local valLbl = new("TextLabel", { Size = UDim2.new(0.6, -34, 1, 0), Position = UDim2.new(0.4, 0, 0, 0), BackgroundTransparency = 1, Text = tostring(Config[key]), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Palette.NeonBright, Font = Enum.Font.GothamBold, TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd }, head)
	new("TextLabel", { Size = UDim2.fromOffset(20, 36), Position = UDim2.new(1, -26, 0, 0), BackgroundTransparency = 1, Text = "v", TextColor3 = Palette.Muted, Font = Enum.Font.GothamBold, TextSize = 12 }, head)
	local list = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, LayoutOrder = 2 }, card)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, list)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, list)
	local rebuild
	local function optionButton(text, order, active, color)
		local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, BackgroundColor3 = color or (active and Palette.NeonSoft or Palette.Panel), Text = text, TextColor3 = Palette.Text, Font = Enum.Font.Gotham, TextSize = 11, AutoButtonColor = false, TextTruncate = Enum.TextTruncate.AtEnd }, list)
		round(b, 6)
		return b
	end
	rebuild = function()
		for _, c in ipairs(list:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
		optionButton("[ Refresh รายการ ]", 0, false, Palette.Dim).MouseButton1Click:Connect(rebuild)
		local opts = getOptions()
		if #opts == 0 then optionButton("(ไม่มีรายการ)", 1, false) end
		for i, opt in ipairs(opts) do
			optionButton(opt.text, i, opt.value == Config[key]).MouseButton1Click:Connect(function()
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

-- ตัวสร้างรายการ Dropdown
local function mobOptions()
	local list = { { value = "Auto", text = "Auto (ตามเลเวลตัวเอง)" } }
	for _, e in ipairs(Data.mobs) do
		list[#list + 1] = { value = e.Name, text = string.format("%s  [Lv.%d-%d]", e.Name, e.MinLevel, e.MaxLevel) }
	end
	return list
end
local function weaponOptions()
	local list, seen = {}, {}
	local function add(c)
		if not c then return end
		for _, t in ipairs(c:GetChildren()) do
			if t:IsA("Tool") and not seen[t.Name] then seen[t.Name] = true list[#list + 1] = { value = t.Name, text = t.Name } end
		end
	end
	add(LocalPlayer:FindFirstChild("Backpack")) add(select(1, getRig()))
	return list
end
local function safeOptions()
	local list = {}
	for _, z in ipairs(Data.safeZones()) do list[#list + 1] = { value = z.name, text = z.name } end
	return list
end

local function bossOptions()
	local list, seen = { { value = "Any", text = "Any (บอสตัวไหนก็ได้)" } }, {}
	local e = Mob.enemies()
	if e then
		for _, m in ipairs(e:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("IsBoss") == true and not seen[m.Name] then
				seen[m.Name] = true
				list[#list + 1] = { value = m.Name, text = string.format("%s  [Lv.%s]", m.Name, tostring(m:GetAttribute("Level") or "?")) }
			end
		end
	end
	return list
end
local function fruitOptions()
	local list, seen = { { value = "Any", text = "Any (ทุกผล)" } }, {}
	for _, f in ipairs(Fruit.list()) do
		local n = Fruit.name(f)
		if not seen[n] then seen[n] = true list[#list + 1] = { value = n, text = n } end
	end
	return list
end

-- ---------- Tab 1: MAIN ----------
local pMain = pages.MAIN
section(pMain, "Auto Farm / Auto Level")
toggle(pMain, "Auto Farm (ฟาร์มตามเลเวล/มอนที่เลือก)", "AutoFarm", function(v) if not v then Hover.clear() end end)
dropdown(pMain, "มอนเป้าหมาย", "SelectedMob", mobOptions)
dropdown(pMain, "อาวุธ/หมัด", "SelectedWeapon", weaponOptions)
toggle(pMain, "รับเควสอัตโนมัติ (Auto Quest)", "AutoQuest")
toggle(pMain, "รวมมอน (Safe Bring Mob)", "BringMob")
slider(pMain, "ระยะลอยเหนือมอน", "HoverHeight", 5, 30, 1, " studs")
slider(pMain, "รัศมีดึงมอน", "BringRadius", 50, 500, 10, " studs")
toggle(pMain, "หนีเมื่อเลือดต่ำกว่า 25%", "LowHpEscape")
section(pMain, "Progression")
toggle(pMain, "ซื้อหมัดอัตโนมัติ (Dark Step/Electric/Water Kung Fu)", "AutoBuyStyle")
toggle(pMain, "อัปสเตตัสอัตโนมัติ (ตามสัดส่วน)", "AutoStats")
slider(pMain, "สัดส่วน Melee", "StatW_Melee", 0, 10, 1)
slider(pMain, "สัดส่วน Defense", "StatW_Defense", 0, 10, 1)
slider(pMain, "สัดส่วน Sword", "StatW_Sword", 0, 10, 1)
slider(pMain, "สัดส่วน Gun", "StatW_Gun", 0, 10, 1)
slider(pMain, "สัดส่วน Blox Fruit", "StatW_BloxFruit", 0, 10, 1)
section(pMain, "Boss")
toggle(pMain, "Auto Boss (บอสมาก่อนมอนปกติ)", "AutoBoss")
dropdown(pMain, "บอสเป้าหมาย", "BossTarget", bossOptions)
toggle(pMain, "แจ้งเตือนเมื่อบอสเกิด", "BossAlert")
section(pMain, "Mastery")
toggle(pMain, "Auto Mastery (สลับอาวุธที่มาสเตอรี่ต่ำสุด)", "AutoMastery")
slider(pMain, "มาสเตอรี่เป้าหมาย", "MasteryTarget", 10, 1000, 10)
section(pMain, "Death")
segmented(pMain, "เมื่อตาย (Resume = ฟาร์มต่อ / Stop = หยุด / Hop = ย้ายเซิร์ฟ)", "DeathMode", { "Resume", "Stop", "Hop" })

-- ---------- Tab 2: COMBAT ----------
local pCombat = pages.COMBAT
section(pCombat, "Attack")
toggle(pCombat, "Auto Attack (คลิกตีปกติ)", "AutoAttack")
toggle(pCombat, "Fast Attack (ยิง Remote ซ้ำทุกตัวในระยะ)", "FastAttack")
slider(pCombat, "Delay Fast Attack", "AttackDelay", 0.05, 0.15, 0.01, " s")
slider(pCombat, "ระยะ Fast Attack", "FastRange", 10, 200, 5, " studs")
infoLabel(pCombat, "Fast Attack ใช้ argument ที่เกมยิงเอง: เปิด Auto Attack หรือตีด้วยมือ 1 ครั้งก่อน ระบบจะจำให้อัตโนมัติ (ดูสถานะที่แท็บ WORLD > Learn)", 40)
section(pCombat, "Hitbox & Aura")
toggle(pCombat, "ขยาย Hitbox มอน (ระยะแบบผลพระ)", "MobHitbox", function() Mob.hitboxes() end)
slider(pCombat, "ขนาด Hitbox", "MobHitboxSize", 4, 60, 1, " studs", function() if Config.MobHitbox then Mob.hitboxes() end end)
toggle(pCombat, "Kill Aura (มอนทุกตัวรอบตัว)", "KillAura")
slider(pCombat, "รัศมี Kill Aura", "AuraRange", 10, 150, 1, " studs")
section(pCombat, "Buddha AoE & Skill")
toggle(pCombat, "Buddha AoE (ถือผลพระตีกวาดระยะไกล)", "BuddhaAoE", function(v)
	Captured["RE/RegisterHit"], Captured["RE/RegisterAttack"] = nil, nil -- ให้เรียนรู้ใหม่จากท่าตีของผลพระ
	if v and not Combat.buddhaTool() then notify("BUDDHA", "ไม่พบ Buddha-Buddha ในกระเป๋า (ต้องมีผลนี้ก่อน)", true) end
end)
slider(pCombat, "จำนวนเป้าสูงสุดต่อรอบ (AoE)", "FastMaxTargets", 1, 30, 1)
toggle(pCombat, "Auto Skill (กดสกิลอัตโนมัติเมื่อมีเป้า)", "AutoSkill")
toggle(pCombat, "สกิล X (Impact)", "SkillX")
toggle(pCombat, "สกิล C (Beam)", "SkillC")
toggle(pCombat, "สกิล Z (Transform: กดซ้ำจะสลับเปิด/ปิด)", "SkillZ")
toggle(pCombat, "สกิล V (Levitate)", "SkillV")
toggle(pCombat, "สกิล F (Grab)", "SkillF")
slider(pCombat, "เว้นระยะกดสกิลแต่ละปุ่ม", "SkillDelay", 0.5, 8, 0.1, " s")
slider(pCombat, "ไม่กดสกิลเมื่อ Energy ต่ำกว่า", "SkillMinEnergy", 0, 90, 5, " %")
button(pCombat, "กดสกิล Z ครั้งเดียว (Transform)", function() Combat.equip() Combat.pressSkill("Z") end)

-- ---------- Tab 3: FRUIT ----------
local pFruit = pages.FRUIT
section(pFruit, "Fruit")
toggle(pFruit, "ESP (ผู้เล่น/บอส/มอน/ผลไม้)", "EspEnabled", function(v) if not v then World.clearEsp() end end)
toggle(pFruit, "เก็บผลไม้อัตโนมัติ (วาร์ปเก็บ > เข้า Safe Zone)", "AutoCollectFruit")
section(pFruit, "Safe Zone")
dropdown(pFruit, "Safe Zone", "SafeZone", safeOptions)
button(pFruit, "เซฟตำแหน่งนี้เป็น Safe Zone ของฉัน", function()
	local _, hrp = getRig()
	if hrp then Data.customSafe = hrp.CFrame Config.SafeZone = "Custom (ที่เซฟไว้)" if setters.SafeZone then setters.SafeZone(Config.SafeZone) end notify("SAFE ZONE", "เซฟตำแหน่งแล้ว", false) end
end)
button(pFruit, "วาร์ปไป Safe Zone ตอนนี้", function()
	local _, hrp = getRig()
	if hrp and not Fruit.returnCF then Fruit.returnCF = hrp.CFrame end
	Fruit.goSafe()
end, true)
button(pFruit, "กลับจุดเดิม (Return to Previous Spot)", Fruit.back)
slider(pFruit, "กลับจุดเดิมอัตโนมัติ (0 = ปิด)", "AutoReturnDelay", 0, 120, 5, " s")
section(pFruit, "Notifier / Filter / Hop")
toggle(pFruit, "แจ้งเตือนเมื่อผลไม้เกิด", "FruitAlert")
toggle(pFruit, "เก็บเฉพาะผลที่เลือก", "FruitOnlyWanted")
dropdown(pFruit, "ผลที่ต้องการ", "FruitWanted", fruitOptions)
toggle(pFruit, "ย้ายเซิร์ฟหาผลไม้ (เมื่อไม่มีผลที่ต้องการ)", "FruitHop")
slider(pFruit, "รอก่อนย้ายเซิร์ฟ", "FruitHopWait", 10, 180, 5, " s")

-- ---------- Tab 4: MOVE ----------
local pMove = pages.MOVE
section(pMove, "Speed & Energy")
toggle(pMove, "วิ่งไว (กันเกมรีเซ็ตค่า)", "SpeedOn", function(v)
	if not v then
		local _, _, hum = getRig()
		if hum then hum.WalkSpeed = Move.origSpeed or 16 end
		Move.origSpeed = nil
	end
end)
slider(pMove, "ความเร็ววิ่ง", "WalkSpeed", 16, 250, 1)
toggle(pMove, "สเตมิน่า/Energy ไม่จำกัด", "InfEnergy")
section(pMove, "Air & Water")
toggle(pMove, "กระโดดกลางอากาศไม่จำกัด (Moonwalk/Skywalk)", "InfJump")
toggle(pMove, "เดินบนน้ำ", "WalkOnWater")
toggle(pMove, "ทะลุกำแพง (NoClip)", "NoClip")
toggle(pMove, "บินอิสระ (Fly)", "Fly", function(v) Move.setFly(v) end)
slider(pMove, "ความเร็วบิน", "FlySpeed", 20, 250, 5)
section(pMove, "Dash")
toggle(pMove, "แดชไกล/แรงขึ้น (คูณความเร็วตอนแดช)", "DashBoost")
slider(pMove, "ตัวคูณแดช", "DashMult", 1, 3, 0.1, "x")
toggle(pMove, "แดชไม่มีคูลดาวน์ (สแกนค่าในเกม)", "DashCD")
section(pMove, "Buddha Size (เห็นเฉพาะฝั่งเรา)")
toggle(pMove, "ตัวใหญ่แบบผลพระ", "BuddhaSize", function(v) Move.applyScale(v) end)
slider(pMove, "ขนาดตัว", "BuddhaScale", 1, 6, 0.1, "x", function() if Config.BuddhaSize then Move.applyScale(true) end end)

-- ---------- Tab 5: BOUNTY ----------
local pBounty = pages.BOUNTY
section(pBounty, "Target")
dropdown(pBounty, "เป้าหมาย", "BountyTarget", Bounty.playerOptions)
segmented(pBounty, "จุดที่เล็ง", "AimPart", { "Head", "HumanoidRootPart" })
slider(pBounty, "Prediction (คาดการณ์ทิศเดิน)", "Prediction", 0, 0.5, 0.01, " s")
section(pBounty, "Gun & Aim")
toggle(pBounty, "Silent Aim (ยิงยังไงก็โดน เขียนทับกระสุนจริง)", "SilentAim")
toggle(pBounty, "ยิงปืนอัตโนมัติ (ถือปืน + ยิงเป้า)", "BountyGun")
slider(pBounty, "ระยะยิงสูงสุด", "GunRange", 30, 600, 10, " studs")
toggle(pBounty, "ล็อกกล้องใส่เป้า (สำรอง)", "CameraLock")
infoLabel(pBounty, "Silent Aim ทำงานกับกระสุนที่เกมยิงเอง (RE/ShootGunEvent) ต้องถือปืนของเกมและยิงได้ตามปกติ", 30)
section(pBounty, "Extra PvP")
button(pBounty, "วาร์ปตีเป้า (TP Strike)", Bounty.strike, true)
button(pBounty, "ดึงเป้าลงน้ำ (เห็นเฉพาะฝั่งเรา)", Bounty.toWater)
toggle(pBounty, "Kill Aura ผู้เล่นรอบตัว", "KillAuraPvp")
slider(pBounty, "ระยะ Kill Aura PvP", "AuraPvpRange", 10, 120, 1, " studs")
toggle(pBounty, "ขยาย Hitbox ผู้เล่น", "PlayerHitbox", function() Mob.hitboxes() end)
slider(pBounty, "ขนาด Hitbox ผู้เล่น", "PlayerHitboxSize", 4, 60, 1, " studs", function() if Config.PlayerHitbox then Mob.hitboxes() end end)
section(pBounty, "Bounty Hunter Auto")
toggle(pBounty, "ล่าค่าหัวอัตโนมัติ (เลือกเป้า > ตาม > ยิง > เป้าถัดไป)", "BountyAuto")
slider(pBounty, "ค่าหัวเป้าขั้นต่ำ", "BountyMinB", 0, 50000, 500)
slider(pBounty, "เลเวลเป้าสูงกว่าเราได้ไม่เกิน", "BountyLvlDiff", 0, 1000, 50)
toggle(pBounty, "ไม่แตะเพื่อนร่วมทีม", "IgnoreTeam")
toggle(pBounty, "ไม่แตะเพื่อน Roblox", "IgnoreFriends")
toggle(pBounty, "Escape Mode (เลือดต่ำ + มีคนใกล้ = เข้า Safe Zone)", "EscapeMode")
slider(pBounty, "Escape เมื่อเลือดต่ำกว่า", "EscapeHp", 5, 90, 5, " %")
slider(pBounty, "Escape เมื่อมีผู้เล่นในระยะ", "EscapeRange", 20, 300, 10, " studs")

-- ---------- Tab 6: WORLD ----------
local pWorld = pages.WORLD
section(pWorld, "Teleport")
dropdown(pWorld, "ปลายทาง", "TeleportTarget", Data.tpDestinations)
button(pWorld, "วาร์ปไปปลายทางที่เลือก", function() World.tpTo(Config.TeleportTarget) end, true)
toggle(pWorld, "วาร์ปเก็บกล่องสมบัติอัตโนมัติ", "AutoChest")
section(pWorld, "Haki & Utility")
toggle(pWorld, "ฮาคิเกราะอัตโนมัติ (Buso)", "AutoBuso")
toggle(pWorld, "ฮาคิสังเกตอัตโนมัติ (Ken)", "AutoKen")
toggle(pWorld, "เก็บของอีเวนต์ (Gift/Candy) อัตโนมัติ", "AutoEvent")
toggle(pWorld, "Auto Rejoin (หลุดแล้วกลับเข้าเอง)", "AutoRejoin")
infoLabel(pWorld, "ย้ายเซิร์ฟ/รีจอยน์แล้วให้สคริปต์รันต่อเอง: เซฟสคริปต์นี้เป็นไฟล์ NeonOverdrive_Autoload.lua ในโฟลเดอร์ workspace ของ executor (ค่าที่ตั้งไว้จะถูกเซฟ/โหลดให้อัตโนมัติ)", 52)
toggle(pWorld, "Anti-AFK", "AntiAfk")
section(pWorld, "Learn / Debug")
local LearnLbl = infoLabel(pWorld, "-", 60)
toggle(pWorld, "จับ Remote ลง Log (G = เกมยิง, S = สคริปต์เรา)", "LoggerEnabled", function(v)
	if v then
		Hook.install()
		if not Hook.installed then notify("LOGGER", "Executor ไม่รองรับ hookmetamethod", true) end
	end
end)
local logBox = new("TextBox", { Size = UDim2.new(1, 0, 0, 120), BackgroundColor3 = Palette.Panel, Text = "", PlaceholderText = "Log ของ Remote...", PlaceholderColor3 = Palette.Muted, TextColor3 = Palette.NeonBright, Font = Enum.Font.Code, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, MultiLine = true, ClearTextOnFocus = false, LayoutOrder = nextOrder(pWorld) }, pWorld)
round(logBox, 8) stroke(logBox, Palette.Neon, 1, 0.6)
button(pWorld, "แสดงคำสั่งที่จับได้ทั้งหมด", function()
	local lines = {}
	for k, c in pairs(Captured) do lines[#lines + 1] = string.format("%s -> %s(%s)", k, c.remote.Name, Hook.fmt(c.args)) end
	table.sort(lines)
	logBox.Text = #lines > 0 and table.concat(lines, "\n") or "(ยังไม่ได้จับคำสั่งของเกม)"
end)
button(pWorld, "Dump ข้อมูลเควส (ส่งให้ผม ถ้ารับเควสไม่ติด)", Quest.dump)
button(pWorld, "ล้าง Log", function() table.clear(Hook.LogLines) logBox.Text = "" end)
section(pWorld, "System")
button(pWorld, "บูสต์ FPS", World.fpsBoost)
button(pWorld, "ย้ายเซิร์ฟเวอร์", World.serverHop)
button(pWorld, "บันทึกการตั้งค่า", World.save)
button(pWorld, "โหลดการตั้งค่า", World.load)
section(pWorld, "Hotkeys (คีย์บอร์ด)")
for _, hk in ipairs({ { "Auto Farm", "HotkeyFarm" }, { "Fly", "HotkeyFly" }, { "ซ่อน/เปิด UI", "HotkeyUi" } }) do
	input(pWorld, hk[1], "A-Z", hk[2], function(t, tb)
		local up = string.upper(t)
		local ok, valid = pcall(function() return Enum.KeyCode[up] end)
		if up ~= "" and ok and valid then Config[hk[2]] = up tb.Text = up else tb.Text = Config[hk[2]] end
	end)
end

-- ================= ESP (ผู้เล่น/บอส/มอน/ผลไม้) =================
local EspFolder = new("Folder", { Name = "NeonEspOverlay" }, ScreenGui)
local espEntries = {}
local function destroyEntry(e) if e.Billboard then e.Billboard:Destroy() end if e.Highlight then e.Highlight:Destroy() end end
function World.clearEsp() for _, e in pairs(espEntries) do destroyEntry(e) end table.clear(espEntries) end
local function espTag(key, adornee, text, color, model)
	if not adornee or not adornee.Parent then return end
	local e = espEntries[key]
	if not e then
		local bb = new("BillboardGui", { Adornee = adornee, Size = UDim2.new(0, 175, 0, 34), StudsOffset = Vector3.new(0, 3.2, 0), AlwaysOnTop = true }, EspFolder)
		local txt = new("TextLabel", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, TextColor3 = color, TextStrokeTransparency = 0.15, TextStrokeColor3 = Color3.fromRGB(5, 3, 10), Font = Enum.Font.GothamBold, TextSize = 11 }, bb)
		local hl = model and new("Highlight", { Adornee = model, FillColor = color, OutlineColor = color, FillTransparency = 0.78, OutlineTransparency = 0.2 }, EspFolder) or nil
		e = { Billboard = bb, Label = txt, Highlight = hl }
		espEntries[key] = e
	end
	local _, myHrp = getRig()
	e.Label.TextColor3 = color
	e.Label.Text = string.format("%s [%d]", text, myHrp and math.floor((adornee.Position - myHrp.Position).Magnitude) or 0)
end
function World.updateEsp()
	if not Config.EspEnabled then if next(espEntries) then World.clearEsp() end return end
	local active = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LocalPlayer and pl.Character then
			local r, h = pl.Character:FindFirstChild("HumanoidRootPart"), pl.Character:FindFirstChildOfClass("Humanoid")
			if r and h and h.Health > 0 then
				active[pl.Character] = true
				espTag(pl.Character, r, string.format("[P] %s | %dHP", pl.DisplayName, math.floor(h.Health)), Palette.EspPlayer, pl.Character)
			end
		end
	end
	local e = Mob.enemies()
	if e then
		for _, m in ipairs(e:GetChildren()) do
			if m:IsA("Model") and Mob.alive(m) then
				local boss = m:GetAttribute("IsBoss") == true
				active[m] = true
				espTag(m, m.HumanoidRootPart, string.format("%s %s Lv.%s", boss and "[BOSS]" or "[MOB]", m.Name, tostring(m:GetAttribute("Level") or "?")), boss and Palette.EspBoss or Palette.EspMob, m)
			end
		end
	end
	for _, f in ipairs(Fruit.list()) do
		active[f.obj] = true
		espTag(f.obj, f.part, "[FRUIT] " .. tostring(f.obj:GetAttribute("FruitName") or f.obj.Name), Palette.EspFruit, f.obj:IsA("Model") and f.obj or nil)
	end
	for key, entry in pairs(espEntries) do
		if not active[key] then destroyEntry(entry) espEntries[key] = nil end
	end
end

-- ================= 12. LOOPS & LIFECYCLE =================
-- ฟาร์ม: ลูปเดียว ทุก 0.1 วิ (ไม่มี while ซ้อน ไม่วาปรัว: ใช้ Hover.to ที่วาปเมื่อหลุดระยะเท่านั้น)
Combat.farmEscapeUntil, Combat.farmLastEscape, Combat.target, Combat.spawnIdx, Combat.lastSpawnMove = 0, 0, nil, 0, 0
task.spawn(function()
	while alive do
		task.wait(0.1)
		local ok, err = pcall(function()
			local _, hrp, hum = getRig()
			if not (hrp and hum and hum.Health > 0) then Hover.clear() return end
			local now = os.clock()
			if Config.LowHpEscape and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth <= 0.25 and now - Combat.farmLastEscape > 2.5 then
				Combat.farmLastEscape, Combat.farmEscapeUntil = now, now + 2.5
				hrp.CFrame = hrp.CFrame + Vector3.new(0, 120, 0)
				Hover.clear()
			end
			if Fruit.collecting or Fruit.atSafe or Config.Fly or Bounty.active or now < Combat.farmEscapeUntil then
				if Config.Fly then Hover.clear() end
				return
			end
			if Config.AutoBoss then -- Auto Boss: บอส (attribute IsBoss) มาก่อนมอนปกติเสมอ
				local bosses = Mob.list(function(m) return m:GetAttribute("IsBoss") == true and (Config.BossTarget == "Any" or m.Name == Config.BossTarget) end)
				if #bosses > 0 then
					local b = bosses[1]
					Combat.target = b
					Combat.entry = { Name = b.Name, Level = tonumber(b:GetAttribute("Level")) or 0 }
					Hover.to(hrp, b.HumanoidRootPart.Position + Vector3.new(0, Config.HoverHeight, 0))
					Combat.engagedUntil = now + 0.5
					return
				end
			end
			if not Config.AutoFarm then
				Hover.clear()
				return
			end
			local entry
			if Config.SelectedMob == "Auto" then entry = Data.pickMob(tonumber(pv("Level")) or 1) else entry = Data.mobByName[Config.SelectedMob] end
			if not entry then return end
			Combat.entry = entry
			if Config.AutoQuest then Quest.ensure(entry) end
			local mobs = Mob.list(function(m) return m.Name == entry.Name end)
			if #mobs == 0 then
				local sp = entry.Spawns[(Combat.spawnIdx % #entry.Spawns) + 1]
				Hover.to(hrp, sp.Position + Vector3.new(0, Config.HoverHeight + 5, 0))
				if now - Combat.lastSpawnMove > 4 then Combat.spawnIdx += 1 Combat.lastSpawnMove = now end
				return
			end
			if not (Combat.target and Mob.alive(Combat.target) and Combat.target.Name == entry.Name) then Combat.target = mobs[1] end
			local mHrp = Combat.target.HumanoidRootPart
			Hover.to(hrp, mHrp.Position + Vector3.new(0, Config.HoverHeight, 0))
			if Config.BringMob then
				local inRange = Mob.list(function(m) return m.Name == entry.Name end, Config.BringRadius)
				Mob.bring(inRange, hrp.Position - Vector3.new(0, Config.HoverHeight, 0))
			end
			Combat.engagedUntil = now + 0.5
		end)
		if not ok then warn("[Neon] farm:", err) end
	end
end)

-- โจมตี: Auto / Fast (ความถี่ปรับได้) / Kill Aura
task.spawn(function()
	while alive do
		task.wait(Config.FastAttack and math.max(0.05, Config.AttackDelay) or 0.1)
		local ok, err = pcall(Combat.tick)
		if not ok then warn("[Neon] combat:", err) end
	end
end)

-- งานเสริม (ทุก 0.4 วิ)
task.spawn(function()
	local lastHaki, lastStat, lastMast = 0, 0, 0
	while alive do
		task.wait(0.4)
		local now = os.clock()
		pcall(function()
			Quest.learn()
			Combat.bossWatch()
			Combat.skillStep()
			Fruit.watch()
			if Config.AutoMastery and now - lastMast > 3 then lastMast = now World.mastery() end
			if Config.AutoEvent and not Fruit.collecting and not Fruit.atSafe and not Bounty.active then World.eventStep() end
			if (Config.AutoBuso or Config.AutoKen) and now - lastHaki > 4 then lastHaki = now World.haki() end
			if Config.AutoStats and (pv("AvailablePoints") or 0) > 0 then
				local st = World.pickStat()
				if st then World.addStat(st) end
			end
			if Config.AutoBuyStyle then World.buyStyles() end
			if Config.MobHitbox or Config.PlayerHitbox then Mob.hitboxes() end
			if Config.DashCD then Move.zeroDash() end
			if Config.BuddhaSize then Move.applyScale(true) end
			if Config.AutoChest and not Fruit.collecting and not Fruit.atSafe then World.chestStep() end
			if Hook.logDirty then Hook.logDirty = false logBox.Text = table.concat(Hook.LogLines, "\n") end
		end)
	end
end)

-- ยิงปืนอัตโนมัติ (Bounty)
task.spawn(function()
	while alive do
		task.wait(0.12)
		if Config.BountyGun then pcall(Bounty.tick) end
	end
end)

-- Bounty Hunter Auto + Escape Mode
task.spawn(function()
	while alive do
		task.wait(0.15)
		pcall(Bounty.autoStep)
		pcall(Bounty.escapeCheck)
	end
end)

-- Energy ไม่จำกัด + แผงสถานะ
task.spawn(function()
	local lastUi = 0
	while alive do
		task.wait(0.15)
		if Config.InfEnergy then
			pcall(function()
				local char = select(1, getRig())
				for _, root in ipairs({ char, LocalPlayer }) do
					if root then
						local e, m = root:FindFirstChild("Energy"), root:FindFirstChild("MaxEnergy")
						if e and m and e:IsA("ValueBase") and m:IsA("ValueBase") then e.Value = m.Value end
					end
				end
			end)
		end
		if os.clock() - lastUi > 0.7 then
			lastUi = os.clock()
			StatusA.Text = string.format("LV %s  PTS %s", tostring(pv("Level") or "-"), tostring(pv("AvailablePoints") or "-"))
			local e = Combat.entry
			StatusB.Text = Config.AutoFarm and e and (e.Name .. " Lv." .. e.Level) or "idle"
			local function has(k) return Captured[k] and "OK" or "-" end
			local qn = 0 for _ in pairs(Quest.book) do qn += 1 end
			LearnLbl.Text = string.format("Attack:%s  Hit:%s  Gun:%s  Quest:%s  QuestBook:%d\nStat วิธี:%s  Hook:%s  Dash values:%d\nMobDB:%d ชนิด  SafeZone:%d  QuestDB:%d  QSig:%s", has("RE/RegisterAttack"), has("RE/RegisterHit"), has("RE/ShootGunEvent"), Captured.Quest and "OK" or has("StartQuest"), qn, tostring(World.statMethod or "-"), Hook.installed and "OK" or "ไม่รองรับ", Move.dashCount, #Data.mobs, #Data.safeZones(), Quest.dbCount, Quest.sig and (Quest.sig.remote .. "#" .. Quest.sig.sig) or "-")
		end
	end
end)

-- ESP + Fly + Water Walk + PvP aura (Heartbeat)
do
	local lastEsp, lastAura = 0, 0
	track(RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local char, hrp, hum = getRig()
		if char and hrp and hum then
			if Config.WalkOnWater then
				local sy = Move.seaLevel()
				Move.pad.Position = Vector3.new(hrp.Position.X, sy - 0.5, hrp.Position.Z)
				Move.pad.CanCollide = (hrp.Position.Y >= sy - 3)
			else
				Move.pad.CanCollide = false
			end
			if Config.Fly and Move.flyVel and Move.flyGyro and Move.flyVel.Parent then
				local cam = WS.CurrentCamera
				local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
				local dir = Vector3.zero
				if UIS:IsKeyDown(Enum.KeyCode.W) then dir += look end
				if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= look end
				if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= right end
				if UIS:IsKeyDown(Enum.KeyCode.D) then dir += right end
				if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
				if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.new(0, 1, 0) end
				if dir.Magnitude == 0 and hum.MoveDirection.Magnitude > 0 then -- จอยมือถือ: แปลงเป็นทิศตามกล้อง
					local fl, fr = Vector3.new(look.X, 0, look.Z), Vector3.new(right.X, 0, right.Z)
					if fl.Magnitude > 0.01 and fr.Magnitude > 0.01 then
						local md = hum.MoveDirection
						dir = look * md:Dot(fl.Unit) + right * md:Dot(fr.Unit)
					else
						dir = hum.MoveDirection
					end
				end
				Move.flyVel.Velocity = dir.Magnitude > 0 and (dir.Unit * Config.FlySpeed) or Vector3.zero
				Move.flyGyro.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + look)
			end
			-- Dash boost: ถ้าความเร็วแนวราบพุ่งสูงผิดปกติ (กำลังแดช) คูณความเร็วครั้งเดียวต่อการแดช
			if Config.DashBoost then
				local v = hrp.AssemblyLinearVelocity
				local flat = Vector3.new(v.X, 0, v.Z).Magnitude
				if flat > math.max(60, Config.WalkSpeed * 1.6) and now - (Move.lastDash or 0) > 0.5 then
					Move.lastDash = now
					hrp.AssemblyLinearVelocity = Vector3.new(v.X * Config.DashMult, v.Y, v.Z * Config.DashMult)
				end
			end
			if Config.KillAuraPvp and now - lastAura > 0.15 then lastAura = now Bounty.auraPvp() end
			if Config.CameraLock then
				local pos = Bounty.aim()
				local cam = WS.CurrentCamera
				if pos and cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, pos) end
			end
		end
		if now - lastEsp > 0.25 then lastEsp = now World.updateEsp() end
	end))
end

track(RunService.Stepped:Connect(function()
	local char, _, hum = getRig()
	if not char then return end
	if Config.NoClip then
		for _, p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") then p.CanCollide = false end end
	end
	if Config.SpeedOn and hum then
		if not Move.origSpeed then Move.origSpeed = hum.WalkSpeed end
		if hum.WalkSpeed ~= Config.WalkSpeed then hum.WalkSpeed = Config.WalkSpeed end -- กันเกมรีเซ็ตค่า
	end
end))

track(UIS.JumpRequest:Connect(function()
	if Config.InfJump then
		local _, _, hum = getRig()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end))

track(LocalPlayer.Idled:Connect(function()
	if Config.AntiAfk then VirtualUser:CaptureController() VirtualUser:ClickButton2(Vector2.zero) end
end))

-- ตายหรือเกิดใหม่: ล้างสถานะทุกอย่างที่ผูกกับตัวละครเก่า แล้วเปิดฮาคิให้ใหม่
track(LocalPlayer.CharacterAdded:Connect(function(char)
	Hover.clear()
	task.spawn(function()
		local h = char:WaitForChild("Humanoid", 10)
		if h and alive then track(h.Died:Connect(function() if alive then World.onDeath() end end)) end
	end)
	Move.flyGyro, Move.flyVel, Move.origSpeed, Move.origScale = nil, nil, nil, nil
	Combat.target, Fruit.collecting = nil, false
	if Config.Fly then
		Config.Fly = false
		if setters.Fly then setters.Fly(false, true) end
	end
	task.spawn(function()
		local t0 = os.clock()
		while alive and os.clock() - t0 < 10 and char.Parent and char:GetAttribute("CharacterReady") ~= true do task.wait(0.3) end
		if alive then
			task.wait(1)
			pcall(World.haki)
			if Config.BuddhaSize then Move.applyScale(true) end
		end
	end)
end))

local function unload()
	if not alive then return end
	alive = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(Hover.clear)
	pcall(Move.setFly, false)
	Config.MobHitbox, Config.PlayerHitbox = false, false
	pcall(Mob.hitboxes)
	pcall(Move.applyScale, false)
	if Move.origSpeed then
		local _, _, hum = getRig()
		if hum then hum.WalkSpeed = Move.origSpeed end
	end
	pcall(function() ScreenGui:Destroy() end)
	pcall(function() Move.pad:Destroy() end)
end
env.__NeonOverdrive = { Unload = unload }
button(pWorld, "ปิดสคริปต์ (Unload)", unload)

track(UIS.InputBegan:Connect(function(i, gp)
	if gp then return end
	local k = string.upper(i.KeyCode.Name)
	if k == "UNKNOWN" then return end
	if k == string.upper(Config.HotkeyFarm or "") then setters.AutoFarm(not Config.AutoFarm)
	elseif k == string.upper(Config.HotkeyFly or "") then setters.Fly(not Config.Fly)
	elseif k == string.upper(Config.HotkeyUi or "") then Main.Visible = not Main.Visible end
end))

task.spawn(Fruit.loop)
Data.buildMobs()
Hook.install()
task.spawn(function() task.wait(1) pcall(Quest.discover) end)
World.setupRejoin()
do
	local _, _, h = getRig()
	if h then track(h.Died:Connect(function() if alive then World.onDeath() end end)) end
end
openTab("MAIN")
if type(isfile) == "function" and isfile(World.cfgFile) then pcall(World.load, true) end
if not Hook.installed then notify("HOOK WARN", "Executor ไม่รองรับ hook: Fast Attack/Silent Aim/เรียนรู้เควสจะใช้ไม่ได้", true) end
if #Data.mobs == 0 then notify("DATA WARN", "ไม่พบ _WorldOrigin.EnemySpawns ฟาร์มอัตโนมัติจะใช้ไม่ได้", true) end
notify("OVERDRIVE V10 READY", "มอน " .. #Data.mobs .. " ชนิด | Hook " .. (Hook.installed and "OK" or "-"), false)
