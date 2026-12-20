--[[
	Chinrak Hub — fixed build
	credit: 钦 chin rak meena
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer

local env = getgenv and getgenv() or _G
if env.remasterizado then pcall(env.remasterizado.Destroy) end

local WindUI = (function()

local cloneref = cloneref or function(o) return o end
local function GetService(name)
	return cloneref(game:GetService(name))
end

local Players = GetService("Players")
local RunService = GetService("RunService")
local UserInputService = GetService("UserInputService")
local TweenService = GetService("TweenService")
local HttpService = GetService("HttpService")
local Lighting = GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

local GuiService
pcall(function() GuiService = GetService("GuiService") end)

local WindUI = {
	Version = "1.0.0",
	Name = "LiquidGlass",
	Themes = {},
	ThemeOrder = {},
	Theme = nil,
	CurrentThemeName = "Dark",
	Windows = {},
	Window = nil,
	Options = {},
	Transparency = 0.5,
	Acrylic = false,
	NotificationLower = false,
	Font = "BuilderSans",
	Connections = {},
	Unloaded = false,
}

--------------------------------------------------------------------------
-- 基础工具
--------------------------------------------------------------------------
local function Connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(WindUI.Connections, c)
	return c
end

local function SafeCall(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[LiquidGlass] callback error: " .. tostring(err))
	end
	return ok, err
end

local function Find(list, value)
	for i, v in ipairs(list) do
		if v == value then return i end
	end
	return nil
end

local function Clamp01(x)
	if x < 0 then return 0 elseif x > 1 then return 1 end
	return x
end

local function ToColor(c, fallback)
	if typeof(c) == "Color3" then return c end
	if type(c) == "string" then
		local ok, col = pcall(Color3.fromHex, c)
		if ok and col then return col end
	end
	return fallback
end

local function GetInset()
	if GuiService then
		local ok, a = pcall(function() return GuiService:GetGuiInset() end)
		if ok and typeof(a) == "Vector2" then return a end
	end
	return Vector2.new(0, 0)
end

local function MousePos()
	local ok, m = pcall(function() return UserInputService:GetMouseLocation() end)
	if not ok or typeof(m) ~= "Vector2" then return Vector2.new(0, 0) end
	return m - GetInset()
end

local function IsTouch()
	local ok, t = pcall(function()
		return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	end)
	return ok and t or false
end

local function IsClick(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local FontCache = {}
local function GetFont(weight)
	weight = weight or "Medium"
	local key = WindUI.Font .. "/" .. weight
	if FontCache[key] ~= nil then return FontCache[key] or nil end
	local ok, f = pcall(function()
		local w = Enum.FontWeight[weight]
		if WindUI.Font:find("rbxasset") then
			return Font.new(WindUI.Font, w)
		end
		return Font.fromName(WindUI.Font, w)
	end)
	if not ok or not f then
		ok, f = pcall(function()
			return Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight[weight])
		end)
	end
	FontCache[key] = (ok and f) or false
	return FontCache[key] or nil
end

--------------------------------------------------------------------------
-- 弹簧动画引擎 (液态感的核心: 带回弹的连续运动, 可随时改目标不打断速度)
--------------------------------------------------------------------------
local Springs = {}
local SpringHooks = {}

local function Pack(v)
	local t = typeof(v)
	if t == "number" then return { v }, t
	elseif t == "UDim2" then return { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset }, t
	elseif t == "Color3" then return { v.R, v.G, v.B }, t
	elseif t == "Vector2" then return { v.X, v.Y }, t
	elseif t == "UDim" then return { v.Scale, v.Offset }, t
	end
	return nil, t
end

local function Unpack(a, t)
	if t == "number" then return a[1]
	elseif t == "UDim2" then return UDim2.new(a[1], a[2], a[3], a[4])
	elseif t == "Color3" then return Color3.new(Clamp01(a[1]), Clamp01(a[2]), Clamp01(a[3]))
	elseif t == "Vector2" then return Vector2.new(a[1], a[2])
	elseif t == "UDim" then return UDim.new(a[1], a[2])
	end
end

local function SetProp(obj, prop, value)
	obj[prop] = value
end

-- freq: 振动频率 (越大越快), damp: 阻尼比 (<1 回弹, 1 无回弹)
local function Spring(obj, props, freq, damp)
	if obj == nil then return end
	freq = freq or 4
	damp = damp or 1
	local states = Springs[obj]
	for prop, goal in pairs(props) do
		local g, t = Pack(goal)
		if not g then
			if states then states[prop] = nil end
			obj[prop] = goal
		else
			if not states then
				states = {}
				Springs[obj] = states
			end
			local st = states[prop]
			if not st or st.t ~= t then
				local cur = Pack(obj[prop])
				st = { x = cur or g, v = {}, t = t }
				for i = 1, #g do st.v[i] = 0 end
				states[prop] = st
			end
			st.g = g
			st.f = freq
			st.d = damp
		end
	end
end

-- 立即设置 (同时取消这些属性上的弹簧)
local function Set(obj, props)
	local states = Springs[obj]
	for prop, v in pairs(props) do
		if states then states[prop] = nil end
		obj[prop] = v
	end
end

local function StepSprings(dt)
	if dt > 0.05 then dt = 0.05 end
	for obj, states in pairs(Springs) do
		for prop, st in pairs(states) do
			local w = 6.283185 * st.f
			local k, c = w * w, 2 * st.d * w
			-- 子步长保证 w*h <= 0.5, 高频弹簧也不会数值发散
			local n = math.max(1, math.ceil(dt * 240), math.ceil(dt * w * 2))
			local h = dt / n
			local x, v, g = st.x, st.v, st.g
			local done = true
			for i = 1, #g do
				local xi, vi, gi = x[i], v[i], g[i]
				for _ = 1, n do
					vi = vi + (-k * (xi - gi) - c * vi) * h
					xi = xi + vi * h
				end
				if math.abs(xi - gi) > 1e-3 or math.abs(vi) > 1e-2 then
					done = false
				end
				x[i], v[i] = xi, vi
			end
			local value
			if done then
				value = Unpack(g, st.t)
				states[prop] = nil
			else
				value = Unpack(x, st.t)
			end
			if not pcall(SetProp, obj, prop, value) then
				states[prop] = nil
			end
		end
		local hook = SpringHooks[obj]
		if hook then hook(obj) end
		if next(states) == nil then
			Springs[obj] = nil
		end
	end
end

local function Tween(obj, info, props)
	local states = Springs[obj]
	if states then
		for p in pairs(props) do states[p] = nil end
	end
	if type(info) == "number" then
		info = TweenInfo.new(info, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	end
	local tw = TweenService:Create(obj, info, props)
	tw:Play()
	return tw
end

--------------------------------------------------------------------------
-- 主题绑定 (属性 -> 主题键 / 函数), 切换主题时全部平滑过渡
--------------------------------------------------------------------------
local Bindings = {}
local ThemeListeners = {}

local function Resolve(key, theme)
	theme = theme or WindUI.Theme
	if type(key) == "function" then return key(theme) end
	return theme[key]
end

local function Bind(inst, map)
	local b = Bindings[inst]
	if not b then
		b = {}
		Bindings[inst] = b
	end
	for prop, key in pairs(map) do
		b[prop] = key
		local v = Resolve(key)
		if v ~= nil then
			if Springs[inst] then Springs[inst][prop] = nil end
			inst[prop] = v
		end
	end
end

-- 让已绑定的属性弹向当前解析值 (用于 hover / 选中 / 主题变化)
local function Restyle(inst, freq, damp)
	local b = Bindings[inst]
	if not b then return end
	local goals = {}
	for prop, key in pairs(b) do
		local v = Resolve(key)
		if v ~= nil then
			if Pack(v) then
				goals[prop] = v
			else
				Set(inst, { [prop] = v })
			end
		end
	end
	Spring(inst, goals, freq or 5, damp or 1)
end

local function ApplyTheme(instant)
	for inst in pairs(Bindings) do
		local alive = true
		if typeof(inst) == "Instance" then
			alive = inst.Parent ~= nil
		end
		if not alive then
			Bindings[inst] = nil
		elseif instant then
			for prop, key in pairs(Bindings[inst]) do
				local v = Resolve(key)
				if v ~= nil then Set(inst, { [prop] = v }) end
			end
		else
			Restyle(inst, 1.8, 1)
		end
	end
	for _, fn in ipairs(ThemeListeners) do
		task.spawn(SafeCall, fn, WindUI.CurrentThemeName)
	end
end

--------------------------------------------------------------------------
-- 实例构造
--------------------------------------------------------------------------
local function Create(class, props, children)
	local inst = Instance.new(class)
	local parent, theme
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then
				parent = v
			elseif k == "Theme" then
				theme = v
			elseif k == "Font" and type(v) == "string" then
				local f = GetFont(v)
				if f then inst.FontFace = f end
			else
				inst[k] = v
			end
		end
	end
	if theme then Bind(inst, theme) end
	if children then
		for _, c in ipairs(children) do c.Parent = inst end
	end
	if parent then inst.Parent = parent end
	return inst
end

local function Corner(r, parent)
	return Create("UICorner", { CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, r or 10), Parent = parent })
end

local function Padding(t, b, l, r, parent)
	return Create("UIPadding", {
		PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0),
		PaddingLeft = UDim.new(0, l or 0), PaddingRight = UDim.new(0, r or 0),
		Parent = parent,
	})
end

local function List(parent, pad, horizontal, props)
	local p = {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, pad or 0),
		FillDirection = horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		Parent = parent,
	}
	if props then for k, v in pairs(props) do p[k] = v end end
	return Create("UIListLayout", p)
end

local function NS(points)
	local kps = {}
	for _, p in ipairs(points) do
		table.insert(kps, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(kps)
end

local function CS(points)
	local kps = {}
	for _, p in ipairs(points) do
		table.insert(kps, ColorSequenceKeypoint.new(p[1], p[2]))
	end
	return ColorSequence.new(kps)
end

local function AccentSequence(theme)
	theme = theme or WindUI.Theme
	return CS({ { 0, theme.Accent }, { 1, theme.Accent2 } })
end

--------------------------------------------------------------------------
-- 图标 (Lucide, 支持 "home" / "lucide-home" / "rbxassetid://..." / 数字 id)
--------------------------------------------------------------------------
local IconMap ={["accessibility"]=10709751939,["activity"]=10709752035,["air-vent"]=10709752131,["airplay"]=10709752254,["alarm-check"]=10709752405,["alarm-clock"]=10709752630,["alarm-clock-off"]=10709752508,["alarm-minus"]=10709752732,["alarm-plus"]=10709752825,["album"]=10709752906,["alert-circle"]=10709752996,["alert-octagon"]=10709753064,["alert-triangle"]=10709753149,["align-center"]=10709753570,["align-center-horizontal"]=10709753272,["align-center-vertical"]=10709753421,["align-end-horizontal"]=10709753692,["align-end-vertical"]=10709753808,["align-horizontal-distribute-center"]=10747779791,["align-horizontal-distribute-end"]=10747784534,["align-horizontal-distribute-start"]=10709754118,["align-horizontal-justify-center"]=10709754204,["align-horizontal-justify-end"]=10709754317,["align-horizontal-justify-start"]=10709754436,["align-horizontal-space-around"]=10709754590,["align-horizontal-space-between"]=10709754749,["align-justify"]=10709759610,["align-left"]=10709759764,["align-right"]=10709759895,["align-start-horizontal"]=10709760051,["align-start-vertical"]=10709760244,["align-vertical-distribute-center"]=10709760351,["align-vertical-distribute-end"]=10709760434,["align-vertical-distribute-start"]=10709760612,["align-vertical-justify-center"]=10709760814,["align-vertical-justify-end"]=10709761003,["align-vertical-justify-start"]=10709761176,["align-vertical-space-around"]=10709761324,["align-vertical-space-between"]=10709761434,["anchor"]=10709761530,["angry"]=10709761629,["annoyed"]=10709761722,["aperture"]=10709761813,["apple"]=10709761889,["archive"]=10709762233,["archive-restore"]=10709762058,["armchair"]=10709762327,["arrow-big-down"]=10747796644,["arrow-big-left"]=10709762574,["arrow-big-right"]=10709762727,["arrow-big-up"]=10709762879,["arrow-down"]=10709767827,["arrow-down-circle"]=10709763034,["arrow-down-left"]=10709767656,["arrow-down-right"]=10709767750,["arrow-left"]=10709768114,["arrow-left-circle"]=10709767936,["arrow-left-right"]=10709768019,["arrow-right"]=10709768347,["arrow-right-circle"]=10709768226,["arrow-up"]=10709768939,["arrow-up-circle"]=10709768432,["arrow-up-down"]=10709768538,["arrow-up-left"]=10709768661,["arrow-up-right"]=10709768787,["asterisk"]=10709769095,["at-sign"]=10709769286,["award"]=10709769406,["axe"]=10709769508,["axis-3d"]=10709769598,["baby"]=10709769732,["backpack"]=10709769841,["baggage-claim"]=10709769935,["banana"]=10709770005,["banknote"]=10709770178,["bar-chart"]=10709773755,["bar-chart-2"]=10709770317,["bar-chart-3"]=10709770431,["bar-chart-4"]=10709770560,["bar-chart-horizontal"]=10709773669,["barcode"]=10747360675,["baseline"]=10709773863,["bath"]=10709773963,["battery"]=10709774640,["battery-charging"]=10709774068,["battery-full"]=10709774206,["battery-low"]=10709774370,["battery-medium"]=10709774513,["beaker"]=10709774756,["bed"]=10709775036,["bed-double"]=10709774864,["bed-single"]=10709774968,["beer"]=10709775167,["bell"]=10709775704,["bell-minus"]=10709775241,["bell-off"]=10709775320,["bell-plus"]=10709775448,["bell-ring"]=10709775560,["bike"]=10709775894,["binary"]=10709776050,["bitcoin"]=10709776126,["bluetooth"]=10709776655,["bluetooth-connected"]=10709776240,["bluetooth-off"]=10709776344,["bluetooth-searching"]=10709776501,["bold"]=10747813908,["bomb"]=10709781460,["bone"]=10709781605,["book"]=10709781824,["book-open"]=10709781717,["bookmark"]=10709782154,["bookmark-minus"]=10709781919,["bookmark-plus"]=10709782044,["bot"]=10709782230,["box"]=10709782497,["box-select"]=10709782342,["boxes"]=10709782582,["briefcase"]=10709782662,["brush"]=10709782758,["bug"]=10709782845,["building"]=10709783051,["building-2"]=10709782939,["bus"]=10709783137,["cake"]=10709783217,["calculator"]=10709783311,["calendar"]=10709789505,["calendar-check"]=10709783474,["calendar-check-2"]=10709783392,["calendar-clock"]=10709783577,["calendar-days"]=10709783673,["calendar-heart"]=10709783835,["calendar-minus"]=10709783959,["calendar-off"]=10709788784,["calendar-plus"]=10709788937,["calendar-range"]=10709789053,["calendar-search"]=10709789200,["calendar-x"]=10709789407,["calendar-x-2"]=10709789329,["camera"]=10709789686,["camera-off"]=10747822677,["car"]=10709789810,["carrot"]=10709789960,["cast"]=10709790097,["charge"]=10709790202,["check"]=10709790644,["check-circle"]=10709790387,["check-circle-2"]=10709790298,["check-square"]=10709790537,["chef-hat"]=10709790757,["cherry"]=10709790875,["chevron-down"]=10709790948,["chevron-first"]=10709791015,["chevron-last"]=10709791130,["chevron-left"]=10709791281,["chevron-right"]=10709791437,["chevron-up"]=10709791523,["chevrons-down"]=10709796864,["chevrons-down-up"]=10709791632,["chevrons-left"]=10709797151,["chevrons-left-right"]=10709797006,["chevrons-right"]=10709797382,["chevrons-right-left"]=10709797274,["chevrons-up"]=10709797622,["chevrons-up-down"]=10709797508,["chrome"]=10709797725,["circle"]=10709798174,["circle-dot"]=10709797837,["circle-ellipsis"]=10709797985,["circle-slashed"]=10709798100,["citrus"]=10709798276,["clapperboard"]=10709798350,["clipboard"]=10709799288,["clipboard-check"]=10709798443,["clipboard-copy"]=10709798574,["clipboard-edit"]=10709798682,["clipboard-list"]=10709798792,["clipboard-signature"]=10709798890,["clipboard-type"]=10709798999,["clipboard-x"]=10709799124,["clock"]=10709805144,["clock-1"]=10709799535,["clock-10"]=10709799718,["clock-11"]=10709799818,["clock-12"]=10709799962,["clock-2"]=10709803876,["clock-3"]=10709803989,["clock-4"]=10709804164,["clock-5"]=10709804291,["clock-6"]=10709804435,["clock-7"]=10709804599,["clock-8"]=10709804784,["clock-9"]=10709804996,["cloud"]=10709806740,["cloud-cog"]=10709805262,["cloud-drizzle"]=10709805371,["cloud-fog"]=10709805477,["cloud-hail"]=10709805596,["cloud-lightning"]=10709805727,["cloud-moon"]=10709805942,["cloud-moon-rain"]=10709805838,["cloud-off"]=10709806060,["cloud-rain"]=10709806277,["cloud-rain-wind"]=10709806166,["cloud-snow"]=10709806374,["cloud-sun"]=10709806631,["cloud-sun-rain"]=10709806475,["cloudy"]=10709806859,["clover"]=10709806995,["code"]=10709810463,["code-2"]=10709807111,["codepen"]=10709810534,["codesandbox"]=10709810676,["coffee"]=10709810814,["cog"]=10709810948,["coins"]=10709811110,["columns"]=10709811261,["command"]=10709811365,["compass"]=10709811445,["component"]=10709811595,["concierge-bell"]=10709811706,["connection"]=10747361219,["contact"]=10709811834,["contrast"]=10709811939,["cookie"]=10709812067,["copy"]=10709812159,["copyleft"]=10709812251,["copyright"]=10709812311,["corner-down-left"]=10709812396,["corner-down-right"]=10709812485,["corner-left-down"]=10709812632,["corner-left-up"]=10709812784,["corner-right-down"]=10709812939,["corner-right-up"]=10709813094,["corner-up-left"]=10709813185,["corner-up-right"]=10709813281,["cpu"]=10709813383,["croissant"]=10709818125,["crop"]=10709818245,["cross"]=10709818399,["crosshair"]=10709818534,["crown"]=10709818626,["cup-soda"]=10709818763,["curly-braces"]=10709818847,["currency"]=10709818931,["database"]=10709818996,["delete"]=10709819059,["diamond"]=10709819149,["dice-1"]=10709819266,["dice-2"]=10709819361,["dice-3"]=10709819508,["dice-4"]=10709819670,["dice-5"]=10709819801,["dice-6"]=10709819896,["dices"]=10723343321,["diff"]=10723343416,["disc"]=10723343537,["divide"]=10723343805,["divide-circle"]=10723343636,["divide-square"]=10723343737,["dollar-sign"]=10723343958,["download"]=10723344270,["download-cloud"]=10723344088,["droplet"]=10723344432,["droplets"]=10734883356,["drumstick"]=10723344737,["edit"]=10734883598,["edit-2"]=10723344885,["edit-3"]=10723345088,["egg"]=10723345518,["egg-fried"]=10723345347,["electricity"]=10723345749,["electricity-off"]=10723345643,["equal"]=10723345990,["equal-not"]=10723345866,["eraser"]=10723346158,["euro"]=10723346372,["expand"]=10723346553,["external-link"]=10723346684,["eye"]=10723346959,["eye-off"]=10723346871,["factory"]=10723347051,["fan"]=10723354359,["fast-forward"]=10723354521,["feather"]=10723354671,["figma"]=10723354801,["file"]=10723374641,["file-archive"]=10723354921,["file-audio"]=10723355148,["file-audio-2"]=10723355026,["file-axis-3d"]=10723355272,["file-badge"]=10723355622,["file-badge-2"]=10723355451,["file-bar-chart"]=10723355887,["file-bar-chart-2"]=10723355746,["file-box"]=10723355989,["file-check"]=10723356210,["file-check-2"]=10723356100,["file-clock"]=10723356329,["file-code"]=10723356507,["file-cog"]=10723356830,["file-cog-2"]=10723356676,["file-diff"]=10723357039,["file-digit"]=10723357151,["file-down"]=10723357322,["file-edit"]=10723357495,["file-heart"]=10723357637,["file-image"]=10723357790,["file-input"]=10723357933,["file-json"]=10723364435,["file-json-2"]=10723364361,["file-key"]=10723364605,["file-key-2"]=10723364515,["file-line-chart"]=10723364725,["file-lock"]=10723364957,["file-lock-2"]=10723364861,["file-minus"]=10723365254,["file-minus-2"]=10723365086,["file-output"]=10723365457,["file-pie-chart"]=10723365598,["file-plus"]=10723365877,["file-plus-2"]=10723365766,["file-question"]=10723365987,["file-scan"]=10723366167,["file-search"]=10723366550,["file-search-2"]=10723366340,["file-signature"]=10723366741,["file-spreadsheet"]=10723366962,["file-symlink"]=10723367098,["file-terminal"]=10723367244,["file-text"]=10723367380,["file-type"]=10723367606,["file-type-2"]=10723367509,["file-up"]=10723367734,["file-video"]=10723373884,["file-video-2"]=10723367834,["file-volume"]=10723374172,["file-volume-2"]=10723374030,["file-warning"]=10723374276,["file-x"]=10723374544,["file-x-2"]=10723374378,["files"]=10723374759,["film"]=10723374981,["filter"]=10723375128,["fingerprint"]=10723375250,["flag"]=10723375890,["flag-off"]=10723375443,["flag-triangle-left"]=10723375608,["flag-triangle-right"]=10723375727,["flame"]=10723376114,["flashlight"]=10723376471,["flashlight-off"]=10723376365,["flask-conical"]=10734883986,["flask-round"]=10723376614,["flip-horizontal"]=10723376884,["flip-horizontal-2"]=10723376745,["flip-vertical"]=10723377138,["flip-vertical-2"]=10723377026,["flower"]=10747830374,["flower-2"]=10723377305,["focus"]=10723377537,["folder"]=10723387563,["folder-archive"]=10723384478,["folder-check"]=10723384605,["folder-clock"]=10723384731,["folder-closed"]=10723384893,["folder-cog"]=10723385213,["folder-cog-2"]=10723385036,["folder-down"]=10723385338,["folder-edit"]=10723385445,["folder-heart"]=10723385545,["folder-input"]=10723385721,["folder-key"]=10723385848,["folder-lock"]=10723386005,["folder-minus"]=10723386127,["folder-open"]=10723386277,["folder-output"]=10723386386,["folder-plus"]=10723386531,["folder-search"]=10723386787,["folder-search-2"]=10723386674,["folder-symlink"]=10723386930,["folder-tree"]=10723387085,["folder-up"]=10723387265,["folder-x"]=10723387448,["folders"]=10723387721,["form-input"]=10723387841,["forward"]=10723388016,["frame"]=10723394389,["framer"]=10723394565,["frown"]=10723394681,["fuel"]=10723394846,["function-square"]=10723395041,["gamepad"]=10723395457,["gamepad-2"]=10723395215,["gauge"]=10723395708,["gavel"]=10723395896,["gem"]=10723396000,["ghost"]=10723396107,["gift"]=10723396402,["gift-card"]=10723396225,["git-branch"]=10723396676,["git-branch-plus"]=10723396542,["git-commit"]=10723396812,["git-compare"]=10723396954,["git-fork"]=10723397049,["git-merge"]=10723397165,["git-pull-request"]=10723397431,["git-pull-request-closed"]=10723397268,["git-pull-request-draft"]=10734884302,["glass"]=10723397788,["glass-2"]=10723397529,["glass-water"]=10723397678,["glasses"]=10723397895,["globe"]=10723404337,["globe-2"]=10723398002,["grab"]=10723404472,["graduation-cap"]=10723404691,["grape"]=10723404822,["grid"]=10723404936,["grip-horizontal"]=10723405089,["grip-vertical"]=10723405236,["hammer"]=10723405360,["hand"]=10723405649,["hand-metal"]=10723405508,["hard-drive"]=10723405749,["hard-hat"]=10723405859,["hash"]=10723405975,["haze"]=10723406078,["headphones"]=10723406165,["heart"]=10723406885,["heart-crack"]=10723406299,["heart-handshake"]=10723406480,["heart-off"]=10723406662,["heart-pulse"]=10723406795,["help-circle"]=10723406988,["hexagon"]=10723407092,["highlighter"]=10723407192,["history"]=10723407335,["home"]=10723407389,["hourglass"]=10723407498,["ice-cream"]=10723414308,["image"]=10723415040,["image-minus"]=10723414487,["image-off"]=10723414677,["image-plus"]=10723414827,["import"]=10723415205,["inbox"]=10723415335,["indent"]=10723415494,["indian-rupee"]=10723415642,["infinity"]=10723415766,["info"]=10723415903,["inspect"]=10723416057,["italic"]=10723416195,["japanese-yen"]=10723416363,["joystick"]=10723416527,["key"]=10723416652,["keyboard"]=10723416765,["lamp"]=10723417513,["lamp-ceiling"]=10723416922,["lamp-desk"]=10723417016,["lamp-floor"]=10723417131,["lamp-wall-down"]=10723417240,["lamp-wall-up"]=10723417356,["landmark"]=10723417608,["languages"]=10723417703,["laptop"]=10723423881,["laptop-2"]=10723417797,["lasso"]=10723424235,["lasso-select"]=10723424058,["laugh"]=10723424372,["layers"]=10723424505,["layout"]=10723425376,["layout-dashboard"]=10723424646,["layout-grid"]=10723424838,["layout-list"]=10723424963,["layout-template"]=10723425187,["leaf"]=10723425539,["library"]=10723425615,["life-buoy"]=10723425685,["lightbulb"]=10723425852,["lightbulb-off"]=10723425762,["line-chart"]=10723426393,["link"]=10723426722,["link-2"]=10723426595,["link-2-off"]=10723426513,["list"]=10723433811,["list-checks"]=10734884548,["list-end"]=10723426886,["list-minus"]=10723426986,["list-music"]=10723427081,["list-ordered"]=10723427199,["list-plus"]=10723427334,["list-start"]=10723427494,["list-video"]=10723427619,["list-x"]=10723433655,["loader"]=10723434070,["loader-2"]=10723433935,["locate"]=10723434557,["locate-fixed"]=10723434236,["locate-off"]=10723434379,["lock"]=10723434711,["log-in"]=10723434830,["log-out"]=10723434906,["luggage"]=10723434993,["magnet"]=10723435069,["mail"]=10734885430,["mail-check"]=10723435182,["mail-minus"]=10723435261,["mail-open"]=10723435342,["mail-plus"]=10723435443,["mail-question"]=10723435515,["mail-search"]=10734884739,["mail-warning"]=10734885015,["mail-x"]=10734885247,["mails"]=10734885614,["map"]=10734886202,["map-pin"]=10734886004,["map-pin-off"]=10734885803,["maximize"]=10734886735,["maximize-2"]=10734886496,["medal"]=10734887072,["megaphone"]=10734887454,["megaphone-off"]=10734887311,["meh"]=10734887603,["menu"]=10734887784,["message-circle"]=10734888000,["message-square"]=10734888228,["mic"]=10734888864,["mic-2"]=10734888430,["mic-off"]=10734888646,["microscope"]=10734889106,["microwave"]=10734895076,["milestone"]=10734895310,["minimize"]=10734895698,["minimize-2"]=10734895530,["minus"]=10734896206,["minus-circle"]=10734895856,["minus-square"]=10734896029,["monitor"]=10734896881,["monitor-off"]=10734896360,["monitor-speaker"]=10734896512,["moon"]=10734897102,["more-horizontal"]=10734897250,["more-vertical"]=10734897387,["mountain"]=10734897956,["mountain-snow"]=10734897665,["mouse"]=10734898592,["mouse-pointer"]=10734898476,["mouse-pointer-2"]=10734898194,["mouse-pointer-click"]=10734898355,["move"]=10734900011,["move-3d"]=10734898756,["move-diagonal"]=10734899164,["move-diagonal-2"]=10734898934,["move-horizontal"]=10734899414,["move-vertical"]=10734899821,["music"]=10734905958,["music-2"]=10734900215,["music-3"]=10734905665,["music-4"]=10734905823,["navigation"]=10734906744,["navigation-2"]=10734906332,["navigation-2-off"]=10734906144,["navigation-off"]=10734906580,["network"]=10734906975,["newspaper"]=10734907168,["octagon"]=10734907361,["option"]=10734907649,["outdent"]=10734907933,["package"]=10734909540,["package-2"]=10734908151,["package-check"]=10734908384,["package-minus"]=10734908626,["package-open"]=10734908793,["package-plus"]=10734909016,["package-search"]=10734909196,["package-x"]=10734909375,["paint-bucket"]=10734909847,["paintbrush"]=10734910187,["paintbrush-2"]=10734910030,["palette"]=10734910430,["palmtree"]=10734910680,["paperclip"]=10734910927,["party-popper"]=10734918735,["pause"]=10734919336,["pause-circle"]=10735024209,["pause-octagon"]=10734919143,["pen-tool"]=10734919503,["pencil"]=10734919691,["percent"]=10734919919,["person-standing"]=10734920149,["phone"]=10734921524,["phone-call"]=10734920305,["phone-forwarded"]=10734920508,["phone-incoming"]=10734920694,["phone-missed"]=10734920845,["phone-off"]=10734921077,["phone-outgoing"]=10734921288,["pie-chart"]=10734921727,["piggy-bank"]=10734921935,["pin"]=10734922324,["pin-off"]=10734922180,["pipette"]=10734922497,["pizza"]=10734922774,["plane"]=10734922971,["play"]=10734923549,["play-circle"]=10734923214,["plus"]=10734924532,["plus-circle"]=10734923868,["plus-square"]=10734924219,["podcast"]=10734929553,["pointer"]=10734929723,["pound-sterling"]=10734929981,["power"]=10734930466,["power-off"]=10734930257,["printer"]=10734930632,["puzzle"]=10734930886,["quote"]=10734931234,["radio"]=10734931596,["radio-receiver"]=10734931402,["rectangle-horizontal"]=10734931777,["rectangle-vertical"]=10734932081,["recycle"]=10734932295,["redo"]=10734932822,["redo-2"]=10734932586,["refresh-ccw"]=10734933056,["refresh-cw"]=10734933222,["refrigerator"]=10734933465,["regex"]=10734933655,["repeat"]=10734933966,["repeat-1"]=10734933826,["reply"]=10734934252,["reply-all"]=10734934132,["rewind"]=10734934347,["rocket"]=10734934585,["rocking-chair"]=10734939942,["rotate-3d"]=10734940107,["rotate-ccw"]=10734940376,["rotate-cw"]=10734940654,["rss"]=10734940825,["ruler"]=10734941018,["russian-ruble"]=10734941199,["sailboat"]=10734941354,["save"]=10734941499,["scale"]=10734941912,["scale-3d"]=10734941739,["scaling"]=10734942072,["scan"]=10734942565,["scan-face"]=10734942198,["scan-line"]=10734942351,["scissors"]=10734942778,["screen-share"]=10734943193,["screen-share-off"]=10734942967,["scroll"]=10734943448,["search"]=10734943674,["send"]=10734943902,["separator-horizontal"]=10734944115,["separator-vertical"]=10734944326,["server"]=10734949856,["server-cog"]=10734944444,["server-crash"]=10734944554,["server-off"]=10734944668,["settings"]=10734950309,["settings-2"]=10734950020,["share"]=10734950813,["share-2"]=10734950553,["sheet"]=10734951038,["shield"]=10734951847,["shield-alert"]=10734951173,["shield-check"]=10734951367,["shield-close"]=10734951535,["shield-off"]=10734951684,["shirt"]=10734952036,["shopping-bag"]=10734952273,["shopping-cart"]=10734952479,["shovel"]=10734952773,["shower-head"]=10734952942,["shrink"]=10734953073,["shrub"]=10734953241,["shuffle"]=10734953451,["sidebar"]=10734954301,["sidebar-close"]=10734953715,["sidebar-open"]=10734954000,["sigma"]=10734954538,["signal"]=10734961133,["signal-high"]=10734954807,["signal-low"]=10734955080,["signal-medium"]=10734955336,["signal-zero"]=10734960878,["siren"]=10734961284,["skip-back"]=10734961526,["skip-forward"]=10734961809,["skull"]=10734962068,["slack"]=10734962339,["slash"]=10734962600,["slice"]=10734963024,["sliders"]=10734963400,["sliders-horizontal"]=10734963191,["smartphone"]=10734963940,["smartphone-charging"]=10734963671,["smile"]=10734964441,["smile-plus"]=10734964188,["snowflake"]=10734964600,["sofa"]=10734964852,["sort-asc"]=10734965115,["sort-desc"]=10734965287,["speaker"]=10734965419,["sprout"]=10734965572,["square"]=10734965702,["star"]=10734966248,["star-half"]=10734965897,["star-off"]=10734966097,["stethoscope"]=10734966384,["sticker"]=10734972234,["sticky-note"]=10734972463,["stop-circle"]=10734972621,["stretch-horizontal"]=10734972862,["stretch-vertical"]=10734973130,["strikethrough"]=10734973290,["subscript"]=10734973457,["sun"]=10734974297,["sun-dim"]=10734973645,["sun-medium"]=10734973778,["sun-moon"]=10734973999,["sun-snow"]=10734974130,["sunrise"]=10734974522,["sunset"]=10734974689,["superscript"]=10734974850,["swiss-franc"]=10734975024,["switch-camera"]=10734975214,["sword"]=10734975486,["swords"]=10734975692,["syringe"]=10734975932,["table"]=10734976230,["table-2"]=10734976097,["tablet"]=10734976394,["tag"]=10734976528,["tags"]=10734976739,["target"]=10734977012,["tent"]=10734981750,["terminal"]=10734982144,["terminal-square"]=10734981995,["text-cursor"]=10734982395,["text-cursor-input"]=10734982297,["thermometer"]=10734983134,["thermometer-snowflake"]=10734982571,["thermometer-sun"]=10734982771,["thumbs-down"]=10734983359,["thumbs-up"]=10734983629,["ticket"]=10734983868,["timer"]=10734984606,["timer-off"]=10734984138,["timer-reset"]=10734984355,["toggle-left"]=10734984834,["toggle-right"]=10734985040,["tornado"]=10734985247,["toy-brick"]=10747361919,["train"]=10747362105,["trash"]=10747362393,["trash-2"]=10747362241,["tree-deciduous"]=10747362534,["tree-pine"]=10747362748,["trees"]=10747363016,["trending-down"]=10747363205,["trending-up"]=10747363465,["triangle"]=10747363621,["trophy"]=10747363809,["truck"]=10747364031,["tv"]=10747364593,["tv-2"]=10747364302,["type"]=10747364761,["umbrella"]=10747364971,["underline"]=10747365191,["undo"]=10747365484,["undo-2"]=10747365359,["unlink"]=10747365771,["unlink-2"]=10747397871,["unlock"]=10747366027,["upload"]=10747366434,["upload-cloud"]=10747366266,["usb"]=10747366606,["user"]=10747373176,["user-check"]=10747371901,["user-cog"]=10747372167,["user-minus"]=10747372346,["user-plus"]=10747372702,["user-x"]=10747372992,["users"]=10747373426,["utensils"]=10747373821,["utensils-crossed"]=10747373629,["venetian-mask"]=10747374003,["verified"]=10747374131,["vibrate"]=10747374489,["vibrate-off"]=10747374269,["video"]=10747374938,["video-off"]=10747374721,["view"]=10747375132,["voicemail"]=10747375281,["volume"]=10747376008,["volume-1"]=10747375450,["volume-2"]=10747375679,["volume-x"]=10747375880,["wallet"]=10747376205,["wand"]=10747376565,["wand-2"]=10747376349,["watch"]=10747376722,["waves"]=10747376931,["webcam"]=10747381992,["wifi"]=10747382504,["wifi-off"]=10747382268,["wind"]=10747382750,["wrap-text"]=10747383065,["wrench"]=10747383470,["x"]=10747384394,["x-circle"]=10747383819,["x-octagon"]=10747384037,["x-square"]=10747384217,["zoom-in"]=10747384552,["zoom-out"]=10747384679}

local function GetIcon(icon)
	if icon == nil or icon == "" then return nil end
	if type(icon) == "number" then return "rbxassetid://" .. icon end
	if type(icon) ~= "string" then return nil end
	if icon:find("^rbxasset") or icon:find("^rbxthumb") or icon:find("^http") then return icon end
	if tonumber(icon) then return "rbxassetid://" .. icon end
	local name = icon:gsub("^lucide[%-:]", ""):gsub("^geist:", ""):lower()
	local id = IconMap[name]
	if id then return "rbxassetid://" .. id end
	return nil
end
WindUI.GetIcon = GetIcon

function WindUI:AddIcons(map)
	for k, v in pairs(map or {}) do
		IconMap[tostring(k):lower()] = tonumber(tostring(v):match("%d+"))
	end
end

--------------------------------------------------------------------------
-- 主题 (17 套)
--------------------------------------------------------------------------
local function RGB(r, g, b) return Color3.fromRGB(r, g, b) end
local WHITE, BLACK = RGB(255, 255, 255), RGB(0, 0, 0)

local function Mix(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local DarkBase = {
	Dark = true,
	GlassT = 0.12, Panel = WHITE, PanelT = 0.95,
	Element = WHITE, ElementT = 0.94, HoverDelta = 0.04,
	Stroke = WHITE, StrokeT = 0.28, ElementStrokeT = 0.76,
	Text = RGB(240, 242, 248), SubText = RGB(162, 168, 186), Placeholder = RGB(122, 128, 146),
	Field = BLACK, FieldT = 0.72, Shadow = BLACK, ShadowT = 0.28,
	Track = WHITE, TrackT = 0.86, SheenT = 0.9, NoiseT = 0.96,
	Backdrop = BLACK, BackdropT = 0.42,
	Success = RGB(48, 209, 148), Warning = RGB(255, 196, 58), Error = RGB(242, 85, 96),
	-- 主题色只点缀小部件; 大面积 (选中项 / 激活卡片) 用很淡的染色
	InnerT = 0.55, IndicatorT = 0.9, ActiveT = 0.92, SelectT = 0.86,
	GlassShade = RGB(184, 188, 206),
	-- 环境光: 玻璃左上角 / 右下角透出的主题色强度 (透明度, 越小越浓)
	GlowT = 0.85, GlowT2 = 0.91,
	-- 中性色向主题色偏移的比例 (文字 / 次级文字 / 描边 / 卡片底)
	TintText = 0.04, TintSub = 0.12, TintStroke = 0.16, TintFill = 0.1,
}

local LightBase = {
	Dark = false,
	GlassT = 0.1, Panel = WHITE, PanelT = 0.42,
	Element = WHITE, ElementT = 0.22, HoverDelta = 0.1,
	Stroke = WHITE, StrokeT = 0.05, ElementStrokeT = 0.3,
	Text = RGB(24, 26, 36), SubText = RGB(84, 90, 108), Placeholder = RGB(128, 134, 152),
	Field = BLACK, FieldT = 0.94, Shadow = BLACK, ShadowT = 0.72,
	Track = BLACK, TrackT = 0.88, SheenT = 0.55, NoiseT = 0.97,
	Backdrop = BLACK, BackdropT = 0.65,
	Success = RGB(14, 164, 114), Warning = RGB(212, 122, 8), Error = RGB(220, 48, 62),
	InnerT = 0.88, IndicatorT = 0.1, ActiveT = 0.92, SelectT = 0.88,
	GlassShade = RGB(232, 235, 244),
	GlowT = 0.88, GlowT2 = 0.93,
	-- 浅色主题的描边 / 卡片保持纯白, 只给文字带一点色调
	TintText = 0.06, TintSub = 0.08, TintStroke = 0, TintFill = 0,
}

-- 实心主题色上的文字: 白字对比度够用 (>= 3.4) 时优先白字, 否则按 WCAG 对比度取更高者
local ON_DARK = RGB(20, 22, 28)
local function Luminance(c)
	local function lin(v)
		if v <= 0.03928 then return v / 12.92 end
		return ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
end
local function AutoOnAccent(c)
	local l = Luminance(c)
	local vsWhite = 1.05 / (l + 0.05)
	local vsDark = (l + 0.05) / (Luminance(ON_DARK) + 0.05)
	if vsWhite >= 3.4 or vsWhite >= vsDark then return WHITE end
	return ON_DARK
end

local function MakeTheme(name, base, over)
	local t = {}
	for k, v in pairs(base) do t[k] = v end
	for k, v in pairs(over) do t[k] = v end
	t.Name = name
	if t.OnAccent == nil then t.OnAccent = AutoOnAccent(t.Accent) end
	-- 带色调的中性色: 没有被主题显式指定的灰阶统一向主题色偏一点, 整体更协调
	local function tint(key, amount)
		if over[key] == nil and amount and amount > 0 then
			t[key] = Mix(base[key], t.Accent, amount)
		end
	end
	tint("Text", t.TintText)
	tint("SubText", t.TintSub)
	tint("Placeholder", t.TintSub)
	tint("Stroke", t.TintStroke)
	tint("Element", t.TintFill)
	tint("Panel", t.TintFill)
	tint("Track", t.TintFill)
	return t
end

local function RegisterTheme(t)
	if not WindUI.Themes[t.Name] then
		table.insert(WindUI.ThemeOrder, t.Name)
	end
	WindUI.Themes[t.Name] = t
end

-- 配色原则: 渐变两端取色相相邻 (约 30~45 度) 的两色; 深色底是带明显主题色调的深色 (不是死灰),
-- 再叠一层环境光; 深色主题用偏亮的主题色, 浅色主题用更深一档的主题色以保证对比度
for _, def in ipairs({
	{ "Dark",     DarkBase,  { Accent = RGB(10, 132, 255),  Accent2 = RGB(116, 98, 250),  Glass = RGB(13, 16, 25) } },
	{ "Midnight", DarkBase,  { Accent = RGB(124, 134, 255), Accent2 = RGB(178, 132, 255), Glass = RGB(10, 11, 27) } },
	{ "Aurora",   DarkBase,  { Accent = RGB(52, 222, 182),  Accent2 = RGB(66, 178, 255),  Glass = RGB(8, 19, 24) } },
	{ "Sakura",   DarkBase,  { Accent = RGB(255, 140, 182), Accent2 = RGB(236, 122, 238), Glass = RGB(25, 15, 22) } },
	{ "Ocean",    DarkBase,  { Accent = RGB(56, 190, 250),  Accent2 = RGB(52, 122, 255),  Glass = RGB(8, 17, 30) } },
	{ "Sunset",   DarkBase,  { Accent = RGB(255, 150, 72),  Accent2 = RGB(255, 96, 122),  Glass = RGB(25, 15, 16) } },
	{ "Emerald",  DarkBase,  { Accent = RGB(46, 214, 142),  Accent2 = RGB(32, 202, 184),  Glass = RGB(9, 21, 17) } },
	{ "Amethyst", DarkBase,  { Accent = RGB(186, 128, 255), Accent2 = RGB(238, 118, 246), Glass = RGB(19, 13, 30) } },
	{ "Crimson",  DarkBase,  { Accent = RGB(242, 62, 92),   Accent2 = RGB(248, 98, 84),  Glass = RGB(25, 12, 16) } },
	{ "Gold",     DarkBase,  { Accent = RGB(250, 196, 58),  Accent2 = RGB(255, 152, 62),  Glass = RGB(22, 18, 10) } },
	{ "Cyber",    DarkBase,  { Accent = RGB(32, 220, 240),  Accent2 = RGB(188, 122, 255), Glass = RGB(10, 11, 25) } },
	{ "Mint",     DarkBase,  { Accent = RGB(120, 236, 190), Accent2 = RGB(102, 226, 226), Glass = RGB(10, 21, 20) } },
	{ "Graphite", DarkBase,  { Accent = RGB(232, 234, 240), Accent2 = RGB(160, 164, 176), Glass = RGB(18, 18, 21) } },
	{ "Light",    LightBase, { Accent = RGB(0, 122, 255),   Accent2 = RGB(98, 90, 232),   Glass = RGB(242, 244, 250) } },
	{ "Pearl",    LightBase, { Accent = RGB(212, 82, 118),  Accent2 = RGB(222, 108, 84),  Glass = RGB(250, 244, 243) } },
	{ "Arctic",   LightBase, { Accent = RGB(6, 146, 186),   Accent2 = RGB(40, 102, 236),  Glass = RGB(238, 246, 250) } },
	{ "Lavender", LightBase, { Accent = RGB(124, 58, 237),  Accent2 = RGB(170, 62, 226),  Glass = RGB(245, 242, 253) } },
}) do
	RegisterTheme(MakeTheme(def[1], def[2], def[3]))
end
WindUI.Theme = WindUI.Themes.Dark

-- 玻璃底色透明度: 主题基准 + 用户滑块 + 模糊开启时更通透
local function GlassT(th)
	local t = th.GlassT + (WindUI.Transparency - 0.5) * 0.6 + (WindUI.Acrylic and 0.14 or 0)
	return math.clamp(t, 0, 0.93)
end

function WindUI:SetTheme(name)
	local th = self.Themes[name]
	if not th then return false end
	self.Theme = th
	self.CurrentThemeName = name
	ApplyTheme(false)
	return true
end

function WindUI:GetThemes()
	return self.Themes
end

function WindUI:GetCurrentTheme()
	return self.CurrentThemeName
end

function WindUI:OnThemeChange(fn)
	table.insert(ThemeListeners, fn)
end

-- 兼容 WindUI 主题格式: { Name, Accent, Background, Outline, Text, Placeholder, Button, Icon }
function WindUI:AddTheme(t)
	assert(type(t) == "table" and t.Name, "AddTheme: Name required")
	local glass = ToColor(t.Glass or t.Background, RGB(14, 16, 26))
	local isDark = t.Dark
	if isDark == nil then
		isDark = (glass.R * 0.299 + glass.G * 0.587 + glass.B * 0.114) < 0.55
	end
	local over = { Glass = glass }
	for k, v in pairs(t) do
		if k ~= "Name" and k ~= "Background" then
			over[k] = (typeof(v) == "Color3" or type(v) ~= "string") and v or ToColor(v, v)
		end
	end
	over.Accent = ToColor(t.Accent, RGB(96, 165, 250))
	over.Accent2 = ToColor(t.Accent2, over.Accent)
	if t.Outline then over.Stroke = ToColor(t.Outline, WHITE) end
	if t.Placeholder and not t.SubText then over.SubText = ToColor(t.Placeholder, nil) end
	if t.Text then over.Text = ToColor(t.Text, nil) end
	RegisterTheme(MakeTheme(t.Name, isDark and DarkBase or LightBase, over))
	return self.Themes[t.Name]
end

function WindUI:SetTransparency(alpha)
	self.Transparency = Clamp01(alpha)
	ApplyTheme(false)
end

function WindUI:GetTransparency()
	return self.Transparency
end

function WindUI:SetFont(font)
	self.Font = font
	FontCache = {}
end

function WindUI:Gradient(stops, props)
	local cps, tps = {}, {}
	local keys = {}
	for k in pairs(stops) do table.insert(keys, tonumber(k)) end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local s = stops[tostring(k)] or stops[k]
		table.insert(cps, { k / 100, ToColor(s.Color, WHITE) })
		table.insert(tps, { k / 100, s.Transparency or 0 })
	end
	local g = { Color = CS(cps), Transparency = NS(tps) }
	for k, v in pairs(props or {}) do g[k] = v end
	return g
end

-- 本地化接口 (保留 WindUI 调用形式, 无翻译时原样显示)
function WindUI:Localization() return { Enabled = false } end
function WindUI:SetLanguage() end
function WindUI:SetNotificationLower(v) self.NotificationLower = v and true or false end

--------------------------------------------------------------------------
-- 根 ScreenGui
--------------------------------------------------------------------------
local function ProtectGui(gui)
	pcall(function()
		if syn and syn.protect_gui then syn.protect_gui(gui) end
		if protectgui then protectgui(gui) end
	end)
end

local function MountGui(gui)
	ProtectGui(gui)
	local ok = pcall(function()
		local h = gethui and gethui()
		if not h then error("no gethui") end
		gui.Parent = h
	end)
	if not ok then
		ok = pcall(function() gui.Parent = GetService("CoreGui") end)
	end
	if not ok or not gui.Parent then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
end

local function NewScreenGui(name, order, ignoreInset)
	local gui = Create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = ignoreInset and true or false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = order,
	})
	MountGui(gui)
	return gui
end

local Overlay
local function GetOverlay()
	if Overlay and Overlay.Parent then return Overlay end
	Overlay = NewScreenGui("LiquidGlass_Overlay", 10010)
	return Overlay
end

--------------------------------------------------------------------------
-- 玻璃材质组件
--------------------------------------------------------------------------
local ASSET_SHADOW = "rbxassetid://8992230677"
local ASSET_NOISE = "rbxassetid://9968344227"

-- 高光边缘: 静态, 光源固定在左上; 迎光一侧亮, 背光一侧只有很弱的反光
local SPECULAR = NS({ { 0, 0.15 }, { 0.3, 0.6 }, { 0.5, 0.9 }, { 0.75, 0.85 }, { 1, 0.6 } })

local function Rim(parent, transparency, thickness, rotation)
	local stroke = Create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = thickness or 1,
		Theme = { Color = "Stroke", Transparency = transparency or "StrokeT" },
		Parent = parent,
	})
	local grad = Create("UIGradient", {
		Rotation = rotation or 45,
		Transparency = SPECULAR,
		Parent = stroke,
	})
	return stroke, grad
end

local function Sheen(parent, radius, z)
	local f = Create("Frame", {
		Name = "Sheen",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = z or 1,
		Theme = { BackgroundTransparency = "SheenT" },
		Parent = parent,
	}, {
		Create("UIGradient", {
			Rotation = 90,
			Transparency = NS({ { 0, 0 }, { 0.35, 0.75 }, { 0.6, 1 }, { 1, 1 } }),
		}),
	})
	Corner(radius, f)
	return f
end

local function Shadow(parent, spread, z)
	return Create("ImageLabel", {
		Name = "Shadow",
		Image = ASSET_SHADOW,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(99, 99, 99, 99),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 4),
		Size = UDim2.new(1, spread or 90, 1, spread or 90),
		BackgroundTransparency = 1,
		ZIndex = z or 0,
		Theme = { ImageColor3 = "Shadow", ImageTransparency = "ShadowT" },
		Parent = parent,
	})
end

local function Noise(parent, radius, z)
	local n = Create("ImageLabel", {
		Name = "Noise",
		Image = ASSET_NOISE,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.new(0, 128, 0, 128),
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = z or 1,
		Theme = { ImageTransparency = "NoiseT" },
		Parent = parent,
	})
	Corner(radius, n)
	return n
end

-- 标题文字渐变: 正文色 -> 偏主题色
local function TitleSequence(th)
	th = th or WindUI.Theme
	return CS({ { 0, th.Text }, { 1, Mix(th.Text, th.Accent, 0.45) } })
end

-- AbsolutePosition / AbsoluteSize 是经过所有祖先 UIScale 缩放后的屏幕像素,
-- 换算回本地偏移时要除以这个累计缩放
local function EffectiveScale(gui)
	local s = 1
	local node = gui
	while node and node.ClassName ~= "ScreenGui" do
		local sc = node:FindFirstChildWhichIsA("UIScale")
		if sc then s = s * sc.Scale end
		node = node.Parent
	end
	return math.max(s, 0.01)
end

-- 让 frame 的高度跟随 source 的实际高度 (source 为其内部的 AutomaticSize 内容框)。
-- 铺满型子元素 (Size.Y 带比例) 不能放进 AutomaticSize 容器: 它的高度取自容器自身,
-- 带正偏移时每次重算都会把容器再撑高一截 (无限拉长)。外层改为固定高度后就安全了。
local function FollowHeight(frame, source, extra)
	-- 缩放动画期间每帧都会触发, 所以这里要便宜: 用 frame 自身 "屏幕高度 / 本地高度"
	-- 得到累计缩放, 不必逐层向上查找 UIScale
	local function update()
		local cur = frame.Size
		local abs = source.AbsoluteSize.Y
		local s
		if cur.Y.Scale == 0 and cur.Y.Offset > 0 and frame.AbsoluteSize.Y > 0 then
			s = frame.AbsoluteSize.Y / cur.Y.Offset
		else
			s = EffectiveScale(source)
		end
		-- 窗口缩到几乎看不见时不更新, 等动画回来再算
		if s < 0.05 or abs <= 0 then return end
		local h = abs / s + (extra or 0)
		if math.abs(cur.Y.Offset - h) > 0.5 or cur.Y.Scale ~= 0 then
			frame.Size = UDim2.new(cur.X.Scale, cur.X.Offset, 0, h)
		end
	end
	source:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
end

-- 点击水波纹 (fx 为裁剪层)
local function Ripple(fx)
	local s = EffectiveScale(fx)
	local m = MousePos()
	local p, sz = fx.AbsolutePosition, fx.AbsoluteSize
	local lx, ly = (m.X - p.X) / s, (m.Y - p.Y) / s
	local w, h = sz.X / s, sz.Y / s
	if lx < 0 or ly < 0 or lx > w or ly > h then lx, ly = w / 2, h / 2 end
	local d = math.max(w, h) * 2.2
	local r = Create("Frame", {
		Name = "Ripple",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, lx, 0, ly),
		Size = UDim2.new(0, 0, 0, 0),
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		ZIndex = fx.ZIndex,
		Theme = { BackgroundColor3 = function(th) return th.Dark and WHITE or th.Accent end },
		Parent = fx,
	})
	Corner(UDim.new(1, 0), r)
	Tween(r, TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, d, 0, d),
		BackgroundTransparency = 1,
	})
	task.delay(0.65, function() r:Destroy() end)
end

local function IconImage(icon, size, props)
	local p = {
		Name = "Icon",
		Image = GetIcon(icon) or "",
		Size = UDim2.new(0, size or 18, 0, size or 18),
		BackgroundTransparency = 1,
		Theme = { ImageColor3 = "Text" },
	}
	for k, v in pairs(props or {}) do p[k] = v end
	return Create("ImageLabel", p)
end

-- 只有真的含富文本标签时才开 RichText: 富文本排版按主字体行高排回退字体,
-- 中文里笔画偏高的字 (如 "复") 顶部会被截掉 / 压扁
local function HasRichTag(s)
	return type(s) == "string" and s:find("<%/?%a") ~= nil
end

local function Text(props)
	local p = {
		BackgroundTransparency = 1,
		Font = "Medium",
		TextSize = 14,
		LineHeight = 1.1,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Theme = { TextColor3 = "Text" },
	}
	for k, v in pairs(props) do p[k] = v end
	if p.RichText == nil then p.RichText = HasRichTag(p.Text) end
	local label = Create("TextLabel", p)
	label:GetPropertyChangedSignal("Text"):Connect(function()
		local rich = HasRichTag(label.Text)
		if label.RichText ~= rich then label.RichText = rich end
	end)
	return label
end

-- 按压 / 悬停的液态缩放
local function PressScale(button, target)
	local scale = Create("UIScale", { Scale = 1, Parent = target or button })
	button.MouseButton1Down:Connect(function()
		Spring(scale, { Scale = 0.96 }, 6, 1)
	end)
	local function release()
		Spring(scale, { Scale = 1 }, 4, 0.45)
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
	return scale
end

-- 拖拽: began(input) / moved(input) / ended(input)
local function OnDrag(handle, began, moved, ended)
	handle.InputBegan:Connect(function(input)
		if not IsClick(input) then return end
		if began and began(input) == false then return end
		local moveConn, endConn
		moveConn = UserInputService.InputChanged:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseMovement or i == input
				or (input.UserInputType == Enum.UserInputType.Touch and i.UserInputType == Enum.UserInputType.Touch) then
				if moved then moved(i) end
			end
		end)
		endConn = UserInputService.InputEnded:Connect(function(i)
			if i == input or i.UserInputType == Enum.UserInputType.MouseButton1
				or (input.UserInputType == Enum.UserInputType.Touch and i.UserInputType == Enum.UserInputType.Touch) then
				moveConn:Disconnect()
				endConn:Disconnect()
				if ended then ended(i) end
			end
		end)
	end)
end

--------------------------------------------------------------------------
-- 真实背景模糊 (DepthOfField + 贴在镜头前的玻璃 Part)
--------------------------------------------------------------------------
local Acrylic = { Users = 0, Saved = {} }

function Acrylic.EnableDOF()
	if Acrylic.DOF then return end
	for _, obj in ipairs(Lighting:GetChildren()) do
		if obj:IsA("DepthOfFieldEffect") then
			Acrylic.Saved[obj] = obj.Enabled
			obj.Enabled = false
		end
	end
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "LiquidGlassDOF"
	dof.FarIntensity = 0
	dof.InFocusRadius = 0.1
	dof.NearIntensity = 1
	dof.Parent = Lighting
	Acrylic.DOF = dof
end

function Acrylic.DisableDOF()
	if Acrylic.DOF then
		Acrylic.DOF:Destroy()
		Acrylic.DOF = nil
	end
	for obj, en in pairs(Acrylic.Saved) do
		pcall(function() obj.Enabled = en end)
	end
	Acrylic.Saved = {}
end

function Acrylic.New()
	local part = Instance.new("Part")
	part.Name = "LiquidGlassBlur"
	part.Color = BLACK
	part.Material = Enum.Material.Glass
	part.Size = Vector3.new(1, 1, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Locked = true
	part.CastShadow = false
	part.Transparency = 0.98
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Brick
	mesh.Offset = Vector3.new(0, 0, -1e-6)
	mesh.Parent = part
	return part, mesh
end

function Acrylic.Update(part, mesh, frame)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local pos, size = frame.AbsolutePosition, frame.AbsoluteSize
	local vy = cam.ViewportSize.Y
	local inset = 8 + (math.clamp(vy, 0, 2560) / 2560) * 48
	local tl = pos + Vector2.new(inset / 2, inset / 2)
	local br = pos + size - Vector2.new(inset / 2, inset / 2)
	local function at(x, y)
		local ray = cam:ScreenPointToRay(x, y)
		return ray.Origin + ray.Direction * 0.001
	end
	local p1, p2, p3 = at(tl.X, tl.Y), at(br.X, tl.Y), at(br.X, br.Y)
	local cf = cam.CFrame
	part.CFrame = CFrame.fromMatrix((p1 + p3) / 2, cf.XVector, cf.YVector, cf.ZVector)
	mesh.Scale = Vector3.new((p2 - p1).Magnitude, (p2 - p3).Magnitude, 0)
end

--------------------------------------------------------------------------
-- 悬浮提示
--------------------------------------------------------------------------
local Tooltip = {}
function Tooltip.Get()
	if Tooltip.Frame and Tooltip.Frame.Parent then return Tooltip.Frame end
	local f = Create("Frame", {
		Name = "Tooltip",
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(0, 0, 0, 0),
		Visible = false,
		ZIndex = 50,
		Theme = { BackgroundColor3 = "Glass", BackgroundTransparency = function(th) return math.min(GlassT(th), 0.25) end },
		Parent = GetOverlay(),
	})
	Corner(8, f)
	Rim(f)
	Padding(6, 6, 10, 10, f)
	Tooltip.Label = Text({ Name = "Label", AutomaticSize = Enum.AutomaticSize.XY, TextSize = 12, ZIndex = 51, Parent = f })
	Tooltip.Frame = f
	return f
end

function Tooltip.Attach(gui, text)
	if not text or text == "" then return end
	local token = 0
	gui.MouseEnter:Connect(function()
		token = token + 1
		local my = token
		task.delay(0.45, function()
			if my ~= token then return end
			local f = Tooltip.Get()
			Tooltip.Label.Text = text
			local m = MousePos()
			f.Position = UDim2.new(0, m.X + 14, 0, m.Y + 16)
			f.Visible = true
			Tooltip.Owner = gui
		end)
	end)
	gui.MouseLeave:Connect(function()
		token = token + 1
		if Tooltip.Owner == gui and Tooltip.Frame then
			Tooltip.Frame.Visible = false
		end
	end)
	gui.MouseMoved:Connect(function()
		if Tooltip.Owner == gui and Tooltip.Frame and Tooltip.Frame.Visible then
			local m = MousePos()
			Tooltip.Frame.Position = UDim2.new(0, m.X + 14, 0, m.Y + 16)
		end
	end)
end

--------------------------------------------------------------------------
-- 通知
--------------------------------------------------------------------------
local NotifyHolder
local function GetNotifyHolder()
	if NotifyHolder and NotifyHolder.Parent then return NotifyHolder end
	NotifyHolder = Create("Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -16),
		Size = UDim2.new(0, 320, 1, -32),
		BackgroundTransparency = 1,
		Parent = GetOverlay(),
	})
	List(NotifyHolder, 10, false, { VerticalAlignment = Enum.VerticalAlignment.Bottom })
	return NotifyHolder
end

local NotifyTypes = {
	Success = { Icon = "check-circle", Color = "Success" },
	Warning = { Icon = "alert-triangle", Color = "Warning" },
	Error = { Icon = "x-circle", Color = "Error" },
	Info = { Icon = "info", Color = "Accent" },
}

function WindUI:Notify(cfg)
	cfg = cfg or {}
	local holder = GetNotifyHolder()
	holder.Position = UDim2.new(1, -16, 1, self.NotificationLower and -8 or -16)
	local kind = NotifyTypes[cfg.Type or ""] or NotifyTypes.Info
	local duration = cfg.Duration
	if duration == nil then duration = 5 end
	local N = { Closed = false }

	local wrap = Create("Frame", {
		Name = "Notification",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = math.floor(tick() * 10) % 1e8,
		Parent = holder,
	})
	-- 卡片固定高度并跟随内容框 (光泽层 / 倒计时条贴底, 不能放进自动高度容器)
	local card = Create("Frame", {
		Name = "Card",
		Size = UDim2.new(1, 0, 0, 60),
		Position = UDim2.new(0, 360, 0, 0),
		Theme = {
			BackgroundColor3 = "Glass",
			BackgroundTransparency = function(th) return math.min(GlassT(th), 0.3) end,
		},
		Parent = wrap,
	})
	Corner(14, card)
	Rim(card)
	Sheen(card, 14, 1)
	local inner = Create("Frame", {
		Name = "Inner",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = card,
	})
	Padding(12, 16, 14, 14, inner)
	FollowHeight(card, inner)

	local accentKey = kind.Color
	local icon = cfg.Icon or kind.Icon
	local iconBox = Create("Frame", {
		Name = "IconBox",
		Size = UDim2.new(0, 30, 0, 30),
		ZIndex = 2,
		Theme = { BackgroundColor3 = accentKey },
		BackgroundTransparency = 0.82,
		Parent = inner,
	})
	Corner(9, iconBox)
	IconImage(icon, 17, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), ZIndex = 3,
		Theme = { ImageColor3 = accentKey }, Parent = iconBox,
	})

	local body = Create("Frame", {
		Name = "Body",
		Position = UDim2.new(0, 42, 0, 0),
		Size = UDim2.new(1, cfg.CanClose == false and -42 or -66, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = inner,
	})
	List(body, 3)
	Text({ Name = "Title", Text = cfg.Title or "Notification", Font = "SemiBold", TextSize = 15,
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, ZIndex = 2, LayoutOrder = 1, Parent = body })
	if cfg.Content and cfg.Content ~= "" then
		Text({ Name = "Content", Text = tostring(cfg.Content), TextSize = 13, Font = "Regular",
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, ZIndex = 2, LayoutOrder = 2,
			Theme = { TextColor3 = "SubText" }, Parent = body })
	end
	if cfg.SubContent and cfg.SubContent ~= "" then
		Text({ Name = "SubContent", Text = tostring(cfg.SubContent), TextSize = 12, Font = "Regular",
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, ZIndex = 2, LayoutOrder = 3,
			Theme = { TextColor3 = "Placeholder" }, Parent = body })
	end

	local bar
	if duration and duration > 0 then
		local track = Create("Frame", {
			Name = "Timer",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 14, 1, -7),
			Size = UDim2.new(1, -28, 0, 2),
			ZIndex = 2,
			Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
			Parent = card,
		})
		Corner(1, track)
		bar = Create("Frame", { Name = "Fill", Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = WHITE, ZIndex = 3, Parent = track })
		Corner(1, bar)
		local g = Create("UIGradient", { Parent = bar })
		Bind(g, { Color = AccentSequence })
	end

	function N:Close()
		if N.Closed then return end
		N.Closed = true
		Spring(card, { Position = UDim2.new(0, 360, 0, 0) }, 3.2, 1)
		task.delay(0.22, function()
			local h = wrap.AbsoluteSize.Y
			wrap.AutomaticSize = Enum.AutomaticSize.None
			wrap.Size = UDim2.new(1, 0, 0, h)
			wrap.ClipsDescendants = true
			Spring(wrap, { Size = UDim2.new(1, 0, 0, 0) }, 4, 1)
			task.delay(0.4, function() wrap:Destroy() end)
		end)
	end

	if cfg.CanClose ~= false then
		local close = Create("ImageButton", {
			Name = "Close",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 4, 0, -2),
			Size = UDim2.new(0, 22, 0, 22),
			BackgroundTransparency = 1,
			Image = GetIcon("x") or "",
			ZIndex = 4,
			Theme = { ImageColor3 = "SubText" },
			Parent = inner,
		})
		close.MouseButton1Click:Connect(function() N:Close() end)
	end

	Spring(card, { Position = UDim2.new(0, 0, 0, 0) }, 2.6, 0.72)
	if bar then
		Tween(bar, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 1, 0) })
		task.delay(duration, function() N:Close() end)
	end
	return N
end

--------------------------------------------------------------------------
-- 颜色工具
--------------------------------------------------------------------------
local NamedColors = {
	Red = RGB(239, 68, 68), Orange = RGB(249, 115, 22), Yellow = RGB(234, 179, 8),
	Green = RGB(34, 197, 94), Blue = RGB(59, 130, 246), Purple = RGB(168, 85, 247),
	Pink = RGB(236, 72, 153), Grey = RGB(120, 120, 130), Gray = RGB(120, 120, 130), White = WHITE,
}

local function ResolveColor(c)
	if c == nil then return nil end
	if NamedColors[c] then return NamedColors[c] end
	return ToColor(c, nil)
end

local function ColorToHex(c)
	return string.format("%02X%02X%02X",
		math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function ToHSV(c)
	local r, g, b = c.R, c.G, c.B
	local mx, mn = math.max(r, g, b), math.min(r, g, b)
	local d = mx - mn
	local h = 0
	if d > 0 then
		if mx == r then h = ((g - b) / d) % 6
		elseif mx == g then h = (b - r) / d + 2
		else h = (r - g) / d + 4 end
		h = h / 6
	end
	local s = mx > 0 and d / mx or 0
	return h, s, mx
end

local function IsLucide(icon)
	if type(icon) ~= "string" then return false end
	local name = icon:gsub("^lucide[%-:]", ""):lower()
	return IconMap[name] ~= nil
end

--------------------------------------------------------------------------
-- 元素宿主 (Tab / SubTab / Section / Group 共用的元素方法)
--------------------------------------------------------------------------
local HostMethods = {}
local HostMT = { __index = HostMethods }
local Elements = {}

local function NewHost(window, tab, container, obj)
	local h = setmetatable(obj or {}, HostMT)
	h.Window = window
	h.Tab = tab or h
	h.Container = container
	h._order = 0
	return h
end

function HostMethods:_Order()
	self._order = self._order + 1
	return self._order
end

function HostMethods:_Added() end

local function NormalizeArgs(a, b)
	local cfg
	if type(a) == "table" then
		cfg = a
	elseif type(b) == "table" then
		cfg = b
		if cfg.Flag == nil and a ~= nil then cfg.Flag = a end
	elseif a ~= nil then
		cfg = { Title = tostring(a) }
	else
		cfg = {}
	end
	if cfg.Title == nil then cfg.Title = cfg.Name end
	if cfg.Desc == nil then cfg.Desc = cfg.Description or cfg.Content end
	if cfg.Value == nil and cfg.Default ~= nil then cfg.Value = cfg.Default end
	return cfg
end

--------------------------------------------------------------------------
-- 元素基座: 玻璃卡片 + 标题/描述 + 右侧控件区 + 锁定遮罩
--------------------------------------------------------------------------
local function ElementBase(host, cfg, opt)
	opt = opt or {}
	local window, tab = host.Window, host.Tab
	local state = { Hover = false, Press = false }
	local tint = ResolveColor(cfg.Color)
	local E = {
		__type = opt.Type, Type = opt.Type,
		Title = cfg.Title, Desc = cfg.Desc,
		Locked = false, Visible = true,
		Window = window, Tab = tab, Parent = host,
		Callback = cfg.Callback,
		UIElements = {},
	}

	local root = Create("Frame", {
		Name = opt.Type or "Element",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = host:_Order(),
		Theme = {
			-- Active: 开关打开等 "激活" 状态时卡片染上主题色微光
			BackgroundColor3 = function(th)
				if state.Active then return th.Accent end
				return tint or th.Element
			end,
			BackgroundTransparency = function(th)
				local base = state.Active and th.ActiveT or (tint and 0.78 or th.ElementT)
				if state.Press then return base - th.HoverDelta * 1.8 end
				if state.Hover then return base - th.HoverDelta end
				return base
			end,
		},
		Parent = host.Container,
	})
	Corner(12, root)
	local stroke = Rim(root, function(th)
		local t = th.ElementStrokeT
		if state.Active then t = t - 0.2 end
		if state.Hover then t = t - 0.24 end
		return math.max(t, 0)
	end)
	List(root, 0)

	-- 标题区: 外层 header 为固定高度 (跟随内部自动高度的 inner),
	-- 覆盖层 / 图标块 / 右侧控件都挂在 header 上, 不参与自动高度计算
	local header = Create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = root,
	})
	local inner = Create("Frame", {
		Name = "Inner",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = header,
	})
	Padding(13, 13, 14, 14, inner)
	Create("Frame", { Name = "MinHeight", Size = UDim2.new(0, 0, 0, opt.MinHeight or 18), BackgroundTransparency = 1, Parent = inner })
	FollowHeight(header, inner)

	-- 特效层 (水波纹 / 悬停柔光), 铺满标题区并裁剪, 位于文字下方
	local fx = Create("Frame", {
		Name = "FX",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 1,
		Parent = header,
	})

	local iconOff = 0
	local iconSrc = cfg.Icon or (opt.Type == "Paragraph" and cfg.Image) or nil
	local iconImg
	if iconSrc and GetIcon(iconSrc) then
		if IsLucide(iconSrc) then
			-- iOS 设置页风格的彩色图标块
			local chipColor = ResolveColor(cfg.IconColor)
			local chip = Create("Frame", {
				Name = "IconChip",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 14, 0.5, 0),
				Size = UDim2.new(0, 30, 0, 30),
				BackgroundColor3 = chipColor or WHITE,
				ZIndex = 2,
				Parent = header,
			})
			Corner(9, chip)
			if not chipColor then
				local g = Create("UIGradient", { Rotation = 45, Parent = chip })
				Bind(g, { Color = AccentSequence })
			end
			Create("Frame", {
				Name = "Gloss",
				Size = UDim2.new(1, 0, 0.5, 0),
				BackgroundColor3 = WHITE,
				BackgroundTransparency = 0.82,
				BorderSizePixel = 0,
				ZIndex = 2,
				Parent = chip,
			}, {
				Create("UIGradient", { Rotation = 90, Transparency = NS({ { 0, 0 }, { 1, 1 } }) }),
			})
			Corner(9, chip:FindFirstChild("Gloss"))
			iconImg = IconImage(iconSrc, 17, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, 0),
				ZIndex = 3,
				Theme = { ImageColor3 = chipColor and function() return WHITE end or "OnAccent" },
				Parent = chip,
			})
			iconOff = 42
		else
			local size = cfg.ImageSize or cfg.IconSize or 20
			if type(size) ~= "number" then size = 20 end
			size = math.min(size, 48)
			iconImg = Create("ImageLabel", {
				Name = "Icon",
				Image = GetIcon(iconSrc) or "",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 14, 0.5, 0),
				Size = UDim2.new(0, size, 0, size),
				BackgroundTransparency = 1,
				ZIndex = 2,
				Parent = header,
			})
			Corner(8, iconImg)
			iconOff = size + 12
		end
	end

	local right = opt.Right or 0
	local labels = Create("Frame", {
		Name = "Labels",
		Position = UDim2.new(0, iconOff, 0, 0),
		Size = UDim2.new(1, -(iconOff + right + (right > 0 and 14 or 0)), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = inner,
	})
	List(labels, 3)
	local title = Text({
		Name = "Title",
		Text = cfg.Title or "",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = cfg.Title ~= nil and cfg.Title ~= "",
		LayoutOrder = 1,
		Parent = labels,
	})
	local desc = Text({
		Name = "Desc",
		Text = cfg.Desc and tostring(cfg.Desc) or "",
		TextSize = 13,
		Font = "Regular",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = cfg.Desc ~= nil and cfg.Desc ~= "",
		LayoutOrder = 2,
		Theme = { TextColor3 = "SubText" },
		Parent = labels,
	})

	local control
	if right > 0 then
		control = Create("Frame", {
			Name = "Control",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.new(0, right, 0, opt.ControlHeight or 28),
			BackgroundTransparency = 1,
			ZIndex = 4,
			Parent = header,
		})
	end

	local click
	if opt.Clickable then
		click = Create("TextButton", {
			Name = "Click",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, 0),
			ZIndex = 3,
			Parent = header,
		})
		click.MouseButton1Down:Connect(function()
			if E.Locked then return end
			state.Press = true
			Restyle(root, 7)
			Ripple(fx)
		end)
		local function up()
			if state.Press then
				state.Press = false
				Restyle(root, 4)
			end
		end
		click.MouseButton1Up:Connect(up)
		click.MouseLeave:Connect(up)
	end

	root.MouseEnter:Connect(function()
		state.Hover = true
		Restyle(root, 6)
		Restyle(stroke, 6)
	end)
	root.MouseLeave:Connect(function()
		state.Hover = false
		state.Press = false
		Restyle(root, 4)
		Restyle(stroke, 4)
	end)

	-- 锁定遮罩
	local lock = Create("TextButton", {
		Name = "Lock",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Visible = false,
		Theme = { BackgroundColor3 = "Glass" },
		Parent = header,
	})
	Corner(12, lock)
	local lockRow = Create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(0, 0, 0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 21,
		Parent = lock,
	})
	List(lockRow, 6, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
	local lockIcon = IconImage("lock", 15, { ZIndex = 21, ImageTransparency = 1, LayoutOrder = 1, Theme = { ImageColor3 = "Text" }, Parent = lockRow })
	local lockText = Text({
		Name = "Reason", Text = "", TextSize = 12, ZIndex = 21, TextTransparency = 1, LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.new(0, 0, 1, 0), Parent = lockRow,
	})

	E.ElementFrame = root
	E.UIElements.Main = root
	E.UIElements.Header = header
	E.UIElements.Title = title
	E.UIElements.Desc = desc

	function E:SetTitle(t)
		E.Title = t
		title.Text = t and tostring(t) or ""
		title.Visible = t ~= nil and t ~= ""
	end

	function E:SetDesc(d)
		E.Desc = d
		desc.Text = d and tostring(d) or ""
		desc.Visible = d ~= nil and d ~= ""
	end
	E.SetDescription = E.SetDesc
	E.SetContent = E.SetDesc

	function E:Lock(reason)
		E.Locked = true
		if E._OnLock then E._OnLock() end
		lockText.Text = reason or cfg.LockedTitle or ""
		lock.Visible = true
		Spring(lock, { BackgroundTransparency = 0.42 }, 4, 1)
		Spring(lockIcon, { ImageTransparency = 0.1 }, 4, 1)
		Spring(lockText, { TextTransparency = 0.1 }, 4, 1)
	end

	function E:Unlock()
		E.Locked = false
		Spring(lock, { BackgroundTransparency = 1 }, 4, 1)
		Spring(lockIcon, { ImageTransparency = 1 }, 4, 1)
		Spring(lockText, { TextTransparency = 1 }, 4, 1)
		task.delay(0.35, function()
			if not E.Locked then lock.Visible = false end
		end)
	end

	function E:SetVisible(v)
		E.Visible = v and true or false
		root.Visible = E.Visible
	end

	function E:Highlight()
		Set(stroke, { Color = WindUI.Theme.Accent, Transparency = 0 })
		task.delay(0.15, function() Restyle(stroke, 1.2) end)
	end

	function E:Destroy()
		root:Destroy()
		local i = Find(tab.Elements, E)
		if i then table.remove(tab.Elements, i) end
		i = Find(window.AllElements, E)
		if i then table.remove(window.AllElements, i) end
		if E.Flag then
			window.Flags[E.Flag] = nil
			if WindUI.Options[E.Flag] == E then WindUI.Options[E.Flag] = nil end
		end
	end

	function E:GetValue() return E.Value end
	E.Get = E.GetValue

	function E:OnChanged(fn)
		E.Changed = fn
		SafeCall(fn, E.Value)
	end

	function E._Fire(...)
		SafeCall(E.Callback, ...)
		SafeCall(E.Changed, ...)
	end

	function E._SetActive(on, instant)
		state.Active = on and true or false
		Restyle(root, instant and 60 or 3.5)
		Restyle(stroke, instant and 60 or 3.5)
	end

	table.insert(tab.Elements, E)
	table.insert(window.AllElements, E)

	return E, {
		Root = root, Header = header, Labels = labels, Title = title, Desc = desc,
		Control = control, Click = click, Stroke = stroke, State = state, Icon = iconImg,
	}
end

local function Finalize(E, cfg, host)
	local w = host.Window
	if cfg.Flag then
		E.Flag = cfg.Flag
		w.Flags[cfg.Flag] = E
		WindUI.Options[cfg.Flag] = E
	end
	if cfg.Locked then E:Lock(cfg.LockedTitle) end
	if cfg.Tooltip then Tooltip.Attach(E.ElementFrame, cfg.Tooltip) end
	if cfg.Visible == false then E:SetVisible(false) end
	host:_Added(E)
	return E
end

-- 展开区 (下拉菜单 / 调色板 / 文本域 ...)
local function MakeBody(root, autoSize)
	local body = Create("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = autoSize and Enum.AutomaticSize.Y or Enum.AutomaticSize.None,
		ClipsDescendants = not autoSize,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = root,
	})
	return body
end

local function Field(parent, props)
	local p = {
		Name = "Field",
		Theme = { BackgroundColor3 = "Field", BackgroundTransparency = "FieldT" },
		Parent = parent,
	}
	for k, v in pairs(props or {}) do p[k] = v end
	local f = Create("Frame", p)
	Corner(9, f)
	return f
end

local function AccentFill(parent, props)
	local p = { BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = parent }
	for k, v in pairs(props or {}) do p[k] = v end
	local f = Create("Frame", p)
	local g = Create("UIGradient", { Parent = f })
	Bind(g, { Color = AccentSequence })
	return f, g
end

--------------------------------------------------------------------------
-- Toggle / Checkbox
--------------------------------------------------------------------------
function Elements.Toggle(host, cfg)
	local checkbox = cfg.Type == "Checkbox"
	local E, B = ElementBase(host, cfg, { Type = "Toggle", Right = checkbox and 26 or 48, Clickable = true })
	E.Value = cfg.Value and true or false

	local render
	if checkbox then
		local box = Create("Frame", {
			Name = "Checkbox",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0, 24, 0, 24),
			Theme = {
				BackgroundColor3 = function(th) return E.Value and th.Accent or th.Track end,
				BackgroundTransparency = function(th) return E.Value and 0 or th.TrackT end,
			},
			Parent = B.Control,
		})
		Corner(7, box)
		Rim(box, "ElementStrokeT")
		local check = IconImage("check", 16, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), ZIndex = 4,
			Theme = { ImageColor3 = "OnAccent" }, Parent = box,
		})
		local scale = Create("UIScale", { Scale = E.Value and 1 or 0, Parent = check })
		render = function(animate)
			if animate then
				Restyle(box, 5)
				Spring(scale, { Scale = E.Value and 1 or 0 }, 4.5, 0.5)
			else
				Restyle(box, 50)
				Set(scale, { Scale = E.Value and 1 or 0 })
			end
		end
	else
		local track = Create("Frame", {
			Name = "Track",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0, 46, 0, 26),
			Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
			Parent = B.Control,
		})
		Corner(UDim.new(1, 0), track)
		Rim(track, "ElementStrokeT")
		local fill = AccentFill(track, { Name = "Fill", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = E.Value and 0 or 1, ZIndex = 2 })
		Corner(UDim.new(1, 0), fill)
		local knob = Create("Frame", {
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, E.Value and 33 or 13, 0.5, 0),
			Size = UDim2.new(0, 20, 0, 20),
			BackgroundColor3 = WHITE,
			ZIndex = 4,
			Parent = track,
		})
		Corner(UDim.new(1, 0), knob)
		Create("UIStroke", { Color = BLACK, Transparency = 0.86, Thickness = 1, Parent = knob })
		Create("UIGradient", {
			Rotation = 90,
			Color = CS({ { 0, WHITE }, { 1, RGB(222, 228, 240) } }),
			Parent = knob,
		})
		B.Click.MouseButton1Down:Connect(function()
			if E.Locked then return end
			Spring(knob, { Size = UDim2.new(0, 25, 0, 20) }, 6, 1)
		end)
		render = function(animate)
			local x = E.Value and 33 or 13
			if animate then
				Spring(fill, { BackgroundTransparency = E.Value and 0 or 1 }, 4, 1)
				Spring(knob, { Size = UDim2.new(0, 26, 0, 20) }, 8, 1)
				Spring(knob, { Position = UDim2.new(0, x, 0.5, 0) }, 3.2, 0.6)
				task.delay(0.12, function()
					Spring(knob, { Size = UDim2.new(0, 20, 0, 20) }, 3.6, 0.45)
				end)
			else
				Set(fill, { BackgroundTransparency = E.Value and 0 or 1 })
				Set(knob, { Position = UDim2.new(0, x, 0.5, 0), Size = UDim2.new(0, 20, 0, 20) })
			end
		end
	end

	function E:Set(v, isCallback)
		E.Value = v and true or false
		render(true)
		E._SetActive(E.Value)
		if isCallback ~= false then E._Fire(E.Value) end
	end
	E.SetValue = E.Set

	B.Click.MouseButton1Click:Connect(function()
		if E.Locked then return end
		E:Set(not E.Value)
	end)

	render(false)
	E._SetActive(E.Value, true)
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Slider
--------------------------------------------------------------------------
function Elements.Slider(host, cfg)
	local v = cfg.Value
	local min, max, def
	if type(v) == "table" then
		min, max, def = v.Min, v.Max, v.Default
	else
		min, max, def = cfg.Min, cfg.Max, v
	end
	min = tonumber(min) or 0
	max = tonumber(max) or 100
	if max <= min then max = min + 1 end
	def = tonumber(def) or min

	local step = tonumber(cfg.Step)
	local decimals = 0
	if cfg.Rounding and not step then
		decimals = cfg.Rounding
		step = 10 ^ (-decimals)
	end
	step = step or 1
	if decimals == 0 then
		local s = tostring(step)
		local dot = s:find("%.")
		if dot then decimals = #s - dot end
	end

	local showBox = cfg.IsTextbox ~= false
	local width = cfg.Width or 200
	local E, B = ElementBase(host, cfg, { Type = "Slider", Right = width, ControlHeight = 28 })
	E.Value = { Min = min, Max = max, Default = def }
	E.Step = step

	local function fmt(x)
		return string.format("%." .. decimals .. "f", x)
	end
	local function quantize(x)
		x = math.clamp(x, min, max)
		x = min + math.floor((x - min) / step + 0.5) * step
		return tonumber(fmt(math.clamp(x, min, max)))
	end
	E.Value.Default = quantize(def)

	local boxW = showBox and 48 or 0
	local area = Create("TextButton", {
		Name = "Area",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(boxW + (showBox and 12 or 0)), 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		Parent = B.Control,
	})
	local track = Create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 6),
		Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
		Parent = area,
	})
	Corner(UDim.new(1, 0), track)
	local fill = AccentFill(track, { Name = "Fill", Size = UDim2.new(0, 0, 1, 0), ZIndex = 2 })
	Corner(UDim.new(1, 0), fill)
	local knob = Create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(0, 16, 0, 16),
		BackgroundColor3 = WHITE,
		ZIndex = 4,
		Parent = area,
	})
	Corner(UDim.new(1, 0), knob)
	local knobRing = Create("UIStroke", { Thickness = 2, Transparency = 0.4, Theme = { Color = "Accent" }, Parent = knob })

	local tip, tipLabel
	if cfg.IsTooltip then
		tip = Create("Frame", {
			Name = "Tooltip",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -6),
			Size = UDim2.new(0, 0, 0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			Visible = false,
			ZIndex = 8,
			Theme = { BackgroundColor3 = "Accent" },
			Parent = knob,
		})
		Corner(7, tip)
		Padding(0, 0, 8, 8, tip)
		tipLabel = Text({ Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, Font = "SemiBold", ZIndex = 9, Theme = { TextColor3 = "OnAccent" }, Parent = tip })
	end

	local box, boxFocused = nil, false
	if showBox then
		local holder = Field(B.Control, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0, boxW, 0, 26),
		})
		box = Create("TextBox", {
			Name = "Value",
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = fmt(E.Value.Default),
			ClearTextOnFocus = false,
			Font = "SemiBold",
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
			Theme = { TextColor3 = "Text" },
			Parent = holder,
		})
		box.Focused:Connect(function() boxFocused = true end)
	end

	local function render(instant)
		local p = (E.Value.Default - min) / (max - min)
		if instant then
			Set(fill, { Size = UDim2.new(p, 0, 1, 0) })
			Set(knob, { Position = UDim2.new(p, 0, 0.5, 0) })
		else
			Spring(fill, { Size = UDim2.new(p, 0, 1, 0) }, 6, 0.9)
			Spring(knob, { Position = UDim2.new(p, 0, 0.5, 0) }, 6, 0.9)
		end
		if box and not boxFocused then box.Text = fmt(E.Value.Default) end
		if tipLabel then tipLabel.Text = fmt(E.Value.Default) end
	end

	function E:Set(x)
		x = tonumber(x)
		if not x then return end
		E.Value.Default = quantize(x)
		render(false)
		E._Fire(E.Value.Default)
	end
	E.SetValue = E.Set

	function E:GetValue() return E.Value.Default end
	E.Get = E.GetValue

	function E:SetMin(m)
		min = tonumber(m) or min
		E.Value.Min = min
		E:Set(E.Value.Default)
	end

	function E:SetMax(m)
		max = tonumber(m) or max
		E.Value.Max = max
		E:Set(E.Value.Default)
	end

	function E:OnChanged(fn)
		E.Changed = fn
		SafeCall(fn, E.Value.Default)
	end

	if box then
		box.FocusLost:Connect(function()
			boxFocused = false
			local n = tonumber(box.Text)
			if n and not E.Locked then
				E:Set(n)
			else
				box.Text = fmt(E.Value.Default)
			end
		end)
	end

	local function fromX(px)
		local p = (px - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
		local x = quantize(min + Clamp01(p) * (max - min))
		if x ~= E.Value.Default then
			E.Value.Default = x
			render(false)
			E._Fire(x)
		end
	end

	OnDrag(area, function(input)
		if E.Locked then return false end
		Spring(knob, { Size = UDim2.new(0, 22, 0, 22) }, 5, 0.55)
		Spring(track, { Size = UDim2.new(1, 0, 0, 8) }, 5, 1)
		Spring(knobRing, { Transparency = 0 }, 5, 1)
		if tip then tip.Visible = true end
		fromX(input.Position.X)
	end, function(input)
		fromX(input.Position.X)
	end, function()
		Spring(knob, { Size = UDim2.new(0, 16, 0, 16) }, 4, 0.5)
		Spring(track, { Size = UDim2.new(1, 0, 0, 6) }, 5, 1)
		Spring(knobRing, { Transparency = 0.4 }, 5, 1)
		if tip then tip.Visible = false end
	end)

	render(true)
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Dropdown (单选 / 多选 / 搜索)
--------------------------------------------------------------------------
local function ItemKey(item)
	if type(item) == "table" then return tostring(item.Title or item.Name or item.Value or "") end
	return tostring(item)
end

function Elements.Dropdown(host, cfg)
	local width = math.clamp(cfg.MenuWidth or 170, 120, 240)
	local E, B = ElementBase(host, cfg, { Type = "Dropdown", Right = width, Clickable = true })
	E.Values = cfg.Values or {}
	E.Multi = cfg.Multi and true or false
	E.AllowNone = cfg.AllowNone
	E.Opened = false

	local function normalize(val)
		if E.Multi then
			local out = {}
			if type(val) == "table" and val.Title == nil then
				if #val > 0 then
					for _, x in ipairs(val) do table.insert(out, x) end
				else
					for k, on in pairs(val) do
						if on == true then table.insert(out, k) end
					end
				end
			elseif val ~= nil then
				table.insert(out, val)
			end
			return out
		end
		if type(val) == "number" and E.Values[val] ~= nil then return E.Values[val] end
		return val
	end
	E.Value = normalize(cfg.Value)

	local function isSelected(item)
		local k = ItemKey(item)
		if E.Multi then
			for _, x in ipairs(E.Value) do
				if ItemKey(x) == k then return true end
			end
			return false
		end
		return E.Value ~= nil and ItemKey(E.Value) == k
	end

	local function displayText()
		if E.Multi then
			if #E.Value == 0 then return "--" end
			local t = {}
			for _, x in ipairs(E.Value) do table.insert(t, ItemKey(x)) end
			return table.concat(t, ", ")
		end
		if E.Value == nil then return "--" end
		return ItemKey(E.Value)
	end

	local field = Field(B.Control, { Size = UDim2.new(1, 0, 1, 0) })
	Rim(field, "ElementStrokeT")
	local display = Text({
		Name = "Display",
		Text = displayText(),
		TextSize = 13,
		Position = UDim2.new(0, 10, 0, 0),
		Size = UDim2.new(1, -36, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = field,
	})
	local chevron = IconImage("chevron-down", 16, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
		Theme = { ImageColor3 = "SubText" }, Parent = field,
	})

	local body = MakeBody(B.Root, false)
	local menu = Create("Frame", {
		Name = "Menu",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Parent = body,
	})
	Padding(0, 10, 10, 10, menu)
	Create("Frame", {
		Name = "Line",
		Size = UDim2.new(1, 0, 0, 1),
		Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
		BorderSizePixel = 0,
		Parent = menu,
	})

	local searchH = 0
	local searchBox
	if cfg.SearchBarEnabled or #E.Values > 8 then
		searchH = 38
		local sf = Field(menu, { Position = UDim2.new(0, 0, 0, 7), Size = UDim2.new(1, 0, 0, 28) })
		IconImage("search", 14, {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0),
			Theme = { ImageColor3 = "Placeholder" }, Parent = sf,
		})
		searchBox = Create("TextBox", {
			Name = "Search",
			Text = "",
			PlaceholderText = "Search...",
			ClearTextOnFocus = false,
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 30, 0, 0),
			Size = UDim2.new(1, -36, 1, 0),
			TextSize = 13,
			Font = "Regular",
			TextXAlignment = Enum.TextXAlignment.Left,
			Theme = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" },
			Parent = sf,
		})
	end

	local list = Create("ScrollingFrame", {
		Name = "List",
		Position = UDim2.new(0, 0, 0, searchH + 6),
		Size = UDim2.new(1, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Theme = { ScrollBarImageColor3 = "SubText" },
		Parent = menu,
	})
	List(list, 2)

	local items = {}
	local function listHeight()
		local n = 0
		for _, it in ipairs(items) do
			if it.Button.Visible then n = n + 1 end
		end
		return math.max(math.min(n * 34, 238), 30)
	end

	local function restyleItems()
		for _, it in ipairs(items) do
			Restyle(it.Button, 6)
			Spring(it.Check, { ImageTransparency = isSelected(it.Item) and 0 or 1 }, 6, 1)
		end
		display.Text = displayText()
	end

	local function resize()
		local lh = listHeight()
		list.Size = UDim2.new(1, 0, 0, lh)
		if E.Opened then
			Spring(body, { Size = UDim2.new(1, 0, 0, lh + searchH + 16) }, 4.2, 0.8)
		end
	end

	function E:Open()
		if E.Locked then return end
		E.Opened = true
		resize()
		Spring(chevron, { Rotation = 180 }, 4.5, 0.65)
	end

	function E:Close()
		E.Opened = false
		Spring(body, { Size = UDim2.new(1, 0, 0, 0) }, 4.5, 1)
		Spring(chevron, { Rotation = 0 }, 4.5, 0.65)
	end
	E._OnLock = function() E:Close() end

	local function choose(item)
		if E.Locked then return end
		if E.Multi then
			local idx
			for i, x in ipairs(E.Value) do
				if ItemKey(x) == ItemKey(item) then idx = i end
			end
			if idx then
				if #E.Value > 1 or E.AllowNone then table.remove(E.Value, idx) end
			else
				table.insert(E.Value, item)
			end
		else
			if E.Value ~= nil and ItemKey(E.Value) == ItemKey(item) then
				if E.AllowNone then E.Value = nil end
			else
				E.Value = item
			end
			E:Close()
		end
		restyleItems()
		if type(item) == "table" and item.Callback then SafeCall(item.Callback, item) end
		E._Fire(E.Value)
	end

	local function build()
		for _, it in ipairs(items) do it.Button:Destroy() end
		items = {}
		for i, item in ipairs(E.Values) do
			local st = { Hover = false }
			local btn = Create("TextButton", {
				Name = "Option",
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, 32),
				LayoutOrder = i,
				Theme = {
					BackgroundColor3 = function(th) return isSelected(item) and th.Accent or th.Element end,
					BackgroundTransparency = function(th)
						if isSelected(item) then return th.SelectT end
						return st.Hover and (th.Dark and 0.92 or 0.5) or 1
					end,
				},
				Parent = list,
			})
			Corner(8, btn)
			local off = 10
			if type(item) == "table" and item.Icon and GetIcon(item.Icon) then
				IconImage(item.Icon, 16, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Parent = btn })
				off = 34
			end
			Text({
				Name = "Label",
				Text = ItemKey(item),
				TextSize = 13,
				Position = UDim2.new(0, off, 0, 0),
				Size = UDim2.new(1, -(off + 30), 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = btn,
			})
			local check = IconImage("check", 15, {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
				ImageTransparency = isSelected(item) and 0 or 1,
				Theme = { ImageColor3 = "Accent" }, Parent = btn,
			})
			btn.MouseEnter:Connect(function() st.Hover = true Restyle(btn, 7) end)
			btn.MouseLeave:Connect(function() st.Hover = false Restyle(btn, 5) end)
			btn.MouseButton1Click:Connect(function() choose(item) end)
			if type(item) == "table" and item.Locked then
				btn.Active = false
				btn.AutoButtonColor = false
			end
			table.insert(items, { Button = btn, Check = check, Item = item })
		end
		if searchBox then searchBox.Text = "" end
		restyleItems()
		resize()
	end

	if searchBox then
		searchBox:GetPropertyChangedSignal("Text"):Connect(function()
			local q = searchBox.Text:lower()
			for _, it in ipairs(items) do
				it.Button.Visible = q == "" or ItemKey(it.Item):lower():find(q, 1, true) ~= nil
			end
			resize()
		end)
	end

	B.Click.MouseButton1Click:Connect(function()
		if E.Locked then return end
		if E.Opened then E:Close() else E:Open() end
	end)

	function E:Refresh(values)
		E.Values = values or E.Values
		if E.Multi then
			local keep = {}
			for _, x in ipairs(E.Value) do
				for _, nv in ipairs(E.Values) do
					if ItemKey(nv) == ItemKey(x) then table.insert(keep, nv) break end
				end
			end
			E.Value = keep
		elseif E.Value ~= nil then
			local found
			for _, nv in ipairs(E.Values) do
				if ItemKey(nv) == ItemKey(E.Value) then found = nv break end
			end
			E.Value = found
		end
		build()
	end
	function E:SetValues(values) E:Refresh(values) end

	function E:Select(val)
		E.Value = normalize(val)
		restyleItems()
		E._Fire(E.Value)
	end
	E.Set = E.Select
	E.SetValue = E.Select

	build()
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Input / Textarea
--------------------------------------------------------------------------
function Elements.Input(host, cfg)
	local area = cfg.Type == "Textarea"
	local E, B = ElementBase(host, cfg, { Type = "Input", Right = area and 0 or (cfg.Width or 180) })
	E.Value = tostring(cfg.Value or "")
	local focused = false

	local parent
	if area then
		local body = MakeBody(B.Root, true)
		Padding(0, 12, 14, 14, body)
		parent = body
	end
	local field = Field(parent or B.Control, { Size = area and UDim2.new(1, 0, 0, cfg.Height or 96) or UDim2.new(1, 0, 1, 0) })
	local focusStroke = Create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = 1.5,
		Theme = {
			Color = "Accent",
			Transparency = function() return focused and 0.1 or 1 end,
		},
		Parent = field,
	})

	local off = 10
	if cfg.InputIcon and GetIcon(cfg.InputIcon) then
		IconImage(cfg.InputIcon, 15, {
			AnchorPoint = Vector2.new(0, area and 0 or 0.5), Position = UDim2.new(0, 9, area and 0 or 0.5, area and 9 or 0),
			Theme = { ImageColor3 = "Placeholder" }, Parent = field,
		})
		off = 30
	end
	local box = Create("TextBox", {
		Name = "Input",
		Text = E.Value,
		PlaceholderText = cfg.Placeholder or "",
		ClearTextOnFocus = cfg.ClearTextOnFocus or false,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, off, 0, area and 8 or 0),
		Size = UDim2.new(1, -(off + 10), 1, area and -16 or 0),
		TextSize = 13,
		Font = "Regular",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = area and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center,
		MultiLine = area,
		TextWrapped = area,
		Theme = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" },
		Parent = field,
	})
	if not area then box.TextTruncate = Enum.TextTruncate.AtEnd end

	local function commit(t)
		if cfg.MaxLength and #t > cfg.MaxLength then t = t:sub(1, cfg.MaxLength) end
		if cfg.Numeric and t ~= "" and not tonumber(t) then
			box.Text = E.Value
			return
		end
		E.Value = t
		E._Fire(t)
	end

	box.Focused:Connect(function()
		if E.Locked then box:ReleaseFocus() return end
		focused = true
		Restyle(focusStroke, 6)
	end)
	box.FocusLost:Connect(function()
		focused = false
		Restyle(focusStroke, 4)
		if E.Locked then box.Text = E.Value return end
		if box.Text ~= E.Value or cfg.Finished then commit(box.Text) end
	end)
	if cfg.Finished == false then
		box:GetPropertyChangedSignal("Text"):Connect(function()
			if focused and box.Text ~= E.Value then commit(box.Text) end
		end)
	end

	function E:Set(t)
		t = t == nil and "" or tostring(t)
		E.Value = t
		box.Text = t
		E._Fire(t)
	end
	E.SetValue = E.Set

	function E:SetPlaceholder(p)
		box.PlaceholderText = p or ""
	end

	E.UIElements.Input = box
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Keybind
--------------------------------------------------------------------------
local function KeyName(k)
	if typeof(k) == "EnumItem" then return k.Name end
	if type(k) == "string" and k ~= "" then return k end
	return "F"
end

function Elements.Keybind(host, cfg)
	local E, B = ElementBase(host, cfg, { Type = "Keybind", Right = 96, Clickable = true })
	E.Value = KeyName(cfg.Value)
	E.Picking = false

	local pill = Field(B.Control, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 0, 0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 3,
	})
	Padding(0, 0, 12, 12, pill)
	local pillStroke = Rim(pill, function(th) return E.Picking and 0 or th.ElementStrokeT end)
	local label = Text({
		Name = "Key",
		Text = E.Value,
		Font = "SemiBold",
		TextSize = 13,
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = pill,
	})

	local function show()
		label.Text = E.Picking and "..." or E.Value
		Restyle(pillStroke, 6)
	end

	function E:Set(k)
		E.Value = KeyName(k)
		show()
		SafeCall(cfg.ChangedCallback, E.Value)
	end
	E.SetValue = E.Set

	B.Click.MouseButton1Click:Connect(function()
		if E.Locked or E.Picking then return end
		E.Picking = true
		show()
		task.wait(0.15)
		local conn
		conn = UserInputService.InputBegan:Connect(function(input)
			local name
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Escape then
					name = E.Value
				else
					name = input.KeyCode.Name
				end
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				name = "MouseLeft"
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				name = "MouseRight"
			end
			if name then
				conn:Disconnect()
				E.Picking = false
				E:Set(name)
			end
		end)
	end)

	local conn
	conn = Connect(UserInputService.InputBegan, function(input)
		if not B.Root.Parent then conn:Disconnect() return end
		if E.Picking or E.Locked or UserInputService:GetFocusedTextBox() then return end
		local hit = (input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == E.Value)
			or (E.Value == "MouseLeft" and input.UserInputType == Enum.UserInputType.MouseButton1)
			or (E.Value == "MouseRight" and input.UserInputType == Enum.UserInputType.MouseButton2)
		if hit then E._Fire(E.Value) end
	end)

	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Colorpicker (SV 面板 + 色相条 + 透明度条 + HEX)
--------------------------------------------------------------------------
local RAINBOW = (function()
	local pts = {}
	for i = 0, 6 do table.insert(pts, { i / 6, Color3.fromHSV((i % 6) / 6, 1, 1) }) end
	return CS(pts)
end)()

function Elements.Colorpicker(host, cfg)
	local E, B = ElementBase(host, cfg, { Type = "Colorpicker", Right = 46, Clickable = true })
	local color = ToColor(cfg.Value or cfg.Default, RGB(96, 165, 250))
	local transp = cfg.Transparency
	local h, s, v = ToHSV(color)
	E.Value = color
	E.Transparency = transp
	E.Opened = false

	local swatch = Create("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 42, 0, 26),
		BackgroundColor3 = color,
		BackgroundTransparency = transp or 0,
		Parent = B.Control,
	})
	Corner(8, swatch)
	Rim(swatch)

	local PICK_H = 140
	local body = MakeBody(B.Root, false)
	local panel = Create("Frame", { Name = "Panel", Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Parent = body })
	Padding(2, 12, 14, 14, panel)

	local sideW = transp ~= nil and 56 or 30
	local sv = Create("TextButton", {
		Name = "SV",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, -sideW, 0, PICK_H),
		BackgroundColor3 = Color3.fromHSV(h, 1, 1),
		Parent = panel,
	})
	Corner(10, sv)
	local white = Create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = WHITE, Parent = sv }, {
		Create("UIGradient", { Transparency = NS({ { 0, 0 }, { 1, 1 } }) }),
	})
	Corner(10, white)
	local black = Create("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = BLACK, ZIndex = 2, Parent = sv }, {
		Create("UIGradient", { Rotation = 90, Transparency = NS({ { 0, 1 }, { 1, 0 } }) }),
	})
	Corner(10, black)
	local svCursor = Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, 14, 0, 14),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = sv,
	})
	Corner(UDim.new(1, 0), svCursor)
	Create("UIStroke", { Color = WHITE, Thickness = 2, Parent = svCursor })

	local function bar(name, xOff)
		local b = Create("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, xOff, 0, 0),
			Size = UDim2.new(0, 18, 0, PICK_H),
			BackgroundColor3 = WHITE,
			Parent = panel,
		})
		Corner(9, b)
		local cur = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.new(1, 4, 0, 6),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Parent = b,
		})
		Corner(3, cur)
		Create("UIStroke", { Color = WHITE, Thickness = 2, Parent = cur })
		return b, cur
	end

	local hue, hueCursor = bar("Hue", transp ~= nil and -26 or 0)
	Create("UIGradient", { Rotation = 90, Color = RAINBOW, Parent = hue })
	local alpha, alphaCursor, alphaGrad
	if transp ~= nil then
		alpha, alphaCursor = bar("Alpha", 0)
		alphaGrad = Create("UIGradient", { Rotation = 90, Transparency = NS({ { 0, 0 }, { 1, 0.95 } }), Parent = alpha })
	end

	local row = Create("Frame", {
		Name = "Row",
		Position = UDim2.new(0, 0, 0, PICK_H + 10),
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	List(row, 8, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
	local hexField = Field(row, { Size = UDim2.new(0, 96, 1, 0), LayoutOrder = 1 })
	Text({ Text = "#", TextSize = 13, Position = UDim2.new(0, 9, 0, 0), Size = UDim2.new(0, 10, 1, 0), Theme = { TextColor3 = "Placeholder" }, Parent = hexField })
	local hexBox = Create("TextBox", {
		Name = "Hex",
		Text = ColorToHex(color),
		ClearTextOnFocus = false,
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 20, 0, 0),
		Size = UDim2.new(1, -24, 1, 0),
		TextSize = 13,
		Font = "SemiBold",
		TextXAlignment = Enum.TextXAlignment.Left,
		Theme = { TextColor3 = "Text" },
		Parent = hexField,
	})
	local rgbLabel = Text({
		Name = "RGB", TextSize = 12, Font = "Regular", LayoutOrder = 2,
		Size = UDim2.new(1, -104, 1, 0), Theme = { TextColor3 = "SubText" }, Parent = row,
	})

	local function update(fire)
		color = Color3.fromHSV(h, s, v)
		E.Value = color
		E.Transparency = transp
		sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		swatch.BackgroundColor3 = color
		swatch.BackgroundTransparency = transp or 0
		svCursor.Position = UDim2.new(s, 0, 1 - v, 0)
		hueCursor.Position = UDim2.new(0.5, 0, h, 0)
		if alpha then
			alpha.BackgroundColor3 = color
			alphaCursor.Position = UDim2.new(0.5, 0, transp, 0)
		end
		hexBox.Text = ColorToHex(color)
		rgbLabel.Text = string.format("RGB  %d, %d, %d%s",
			math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5),
			transp ~= nil and string.format("   A %d%%", math.floor((1 - transp) * 100 + 0.5)) or "")
		if fire then E._Fire(color, transp) end
	end

	local function rel(gui, input)
		local p, sz = gui.AbsolutePosition, gui.AbsoluteSize
		return Clamp01((input.Position.X - p.X) / math.max(sz.X, 1)), Clamp01((input.Position.Y - p.Y) / math.max(sz.Y, 1))
	end
	local function svMove(input)
		s, v = rel(sv, input)
		v = 1 - v
		update(true)
	end
	OnDrag(sv, function(i) if E.Locked then return false end svMove(i) end, svMove)
	local function hueMove(input)
		local _, y = rel(hue, input)
		h = math.min(y, 0.999)
		update(true)
	end
	OnDrag(hue, function(i) if E.Locked then return false end hueMove(i) end, hueMove)
	if alpha then
		local function alphaMove(input)
			local _, y = rel(alpha, input)
			transp = y
			update(true)
		end
		OnDrag(alpha, function(i) if E.Locked then return false end alphaMove(i) end, alphaMove)
	end

	hexBox.FocusLost:Connect(function()
		local txt = hexBox.Text:gsub("#", "")
		local ok, c = pcall(Color3.fromHex, txt)
		if ok and c and not E.Locked then
			h, s, v = ToHSV(c)
			update(true)
		else
			hexBox.Text = ColorToHex(color)
		end
	end)

	function E:Open()
		if E.Locked then return end
		E.Opened = true
		Spring(body, { Size = UDim2.new(1, 0, 0, PICK_H + 52) }, 4, 0.8)
	end
	function E:Close()
		E.Opened = false
		Spring(body, { Size = UDim2.new(1, 0, 0, 0) }, 4.5, 1)
	end
	E._OnLock = function() E:Close() end

	B.Click.MouseButton1Click:Connect(function()
		if E.Locked then return end
		if E.Opened then E:Close() else E:Open() end
	end)

	function E:Update(c, t)
		c = ToColor(c, color)
		h, s, v = ToHSV(c)
		if t ~= nil then transp = t end
		update(true)
	end
	E.Set = E.Update
	E.SetValue = E.Update
	E.SetValueRGB = E.Update

	update(false)
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Button
--------------------------------------------------------------------------
function Elements.Button(host, cfg)
	local E, B = ElementBase(host, cfg, { Type = "Button", Right = 22, Clickable = true })
	local arrow = IconImage(cfg.RightIcon or "chevron-right", 18, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0),
		Theme = { ImageColor3 = "SubText" }, Parent = B.Control,
	})
	B.Click.MouseButton1Click:Connect(function()
		if E.Locked then return end
		Set(arrow, { Position = UDim2.new(1, 5, 0.5, 0) })
		Spring(arrow, { Position = UDim2.new(1, 0, 0.5, 0) }, 3.5, 0.4)
		E:Highlight()
		task.spawn(E._Fire)
	end)
	function E:Fire() E._Fire() end
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Paragraph (可带图片 / 缩略图 / 按钮组)
--------------------------------------------------------------------------
local function PillButton(parent, b, order)
	local primary = b.Variant ~= "Secondary" and b.Variant ~= "Tertiary"
	local btn = Create("TextButton", {
		Name = "Button",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(0, 0, 0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order or 1,
		Theme = {
			-- 主按钮底色为白, 由子级渐变上色
			BackgroundColor3 = primary and function() return WHITE end or "Element",
			BackgroundTransparency = function(th)
				if b.Variant == "Tertiary" then return 1 end
				return primary and 0 or math.max(th.ElementT - 0.04, 0)
			end,
		},
		Parent = parent,
	})
	Corner(10, btn)
	if primary then
		local g = Create("UIGradient", { Parent = btn })
		Bind(g, { Color = AccentSequence })
	else
		Rim(btn, "ElementStrokeT")
	end
	Padding(0, 0, 14, 14, btn)
	List(btn, 6, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
	if b.Icon and GetIcon(b.Icon) then
		IconImage(b.Icon, 15, { LayoutOrder = 1, Theme = { ImageColor3 = primary and "OnAccent" or "Text" }, Parent = btn })
	end
	Text({
		Text = b.Title or "Button", Font = "SemiBold", TextSize = 13, LayoutOrder = 2,
		Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X,
		Theme = { TextColor3 = primary and "OnAccent" or "Text" }, Parent = btn,
	})
	PressScale(btn)
	return btn
end

function Elements.Paragraph(host, cfg)
	local E, B = ElementBase(host, cfg, { Type = "Paragraph" })
	if cfg.Thumbnail then
		local thumb = Create("ImageLabel", {
			Name = "Thumbnail",
			Image = GetIcon(cfg.Thumbnail) or tostring(cfg.Thumbnail),
			Size = UDim2.new(1, 0, 0, cfg.ThumbnailSize or 120),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			LayoutOrder = 0,
			Parent = B.Root,
		})
		Corner(12, thumb)
		E.UIElements.Thumbnail = thumb
	end
	if cfg.Buttons and #cfg.Buttons > 0 then
		local row = MakeBody(B.Root, true)
		Padding(0, 12, 14, 14, row)
		List(row, 8, true, { Wraps = true })
		for i, b in ipairs(cfg.Buttons) do
			local btn = PillButton(row, b, i)
			btn.MouseButton1Click:Connect(function()
				if E.Locked then return end
				task.spawn(SafeCall, b.Callback)
			end)
		end
	end
	function E:SetImage(img)
		if B.Icon then B.Icon.Image = GetIcon(img) or "" end
	end
	function E:SetThumbnail(img)
		if E.UIElements.Thumbnail then E.UIElements.Thumbnail.Image = GetIcon(img) or tostring(img) end
	end
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- Code
--------------------------------------------------------------------------
function Elements.Code(host, cfg)
	cfg.Title = cfg.Title or "Code"
	local E, B = ElementBase(host, cfg, { Type = "Code", Right = 30, ControlHeight = 30 })
	E.Code = cfg.Code or ""
	local copy = Create("ImageButton", {
		Name = "Copy",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 28, 0, 28),
		Image = "",
		Theme = { BackgroundColor3 = "Field", BackgroundTransparency = "FieldT" },
		Parent = B.Control,
	})
	Corner(8, copy)
	local copyIcon = IconImage("copy", 15, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0),
		Theme = { ImageColor3 = "SubText" }, Parent = copy,
	})
	local body = MakeBody(B.Root, true)
	Padding(0, 12, 14, 14, body)
	local box = Field(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Padding(10, 10, 12, 12, box)
	local label = Create("TextLabel", {
		Name = "Code",
		Text = E.Code,
		Font = Enum.Font.Code,
		TextSize = 13,
		RichText = false,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Theme = { TextColor3 = "Text" },
		Parent = box,
	})
	copy.MouseButton1Click:Connect(function()
		pcall(function() (setclipboard or toclipboard)(E.Code) end)
		copyIcon.Image = GetIcon("check") or ""
		task.delay(1.2, function() copyIcon.Image = GetIcon("copy") or "" end)
		SafeCall(cfg.OnCopy)
	end)
	function E:SetCode(code)
		E.Code = code or ""
		label.Text = E.Code
	end
	E.Set = E.SetCode
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- ProgressBar
--------------------------------------------------------------------------
function Elements.ProgressBar(host, cfg)
	local v = cfg.Value
	local min, max, cur
	if type(v) == "table" then min, max, cur = v.Min, v.Max, v.Default else min, max, cur = cfg.Min, cfg.Max, v end
	min, max = tonumber(min) or 0, tonumber(max) or 100
	cur = tonumber(cur) or min
	local E, B = ElementBase(host, cfg, { Type = "ProgressBar", Right = 56 })
	local pct = Text({
		Name = "Percent", Font = "SemiBold", TextSize = 13, Size = UDim2.new(1, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right, Theme = { TextColor3 = "SubText" }, Parent = B.Control,
	})
	local body = MakeBody(B.Root, true)
	Padding(0, 14, 14, 14, body)
	local track = Create("Frame", {
		Name = "Track",
		Size = UDim2.new(1, 0, 0, 8),
		Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
		Parent = body,
	})
	Corner(UDim.new(1, 0), track)
	local fill = AccentFill(track, { Name = "Fill", Size = UDim2.new(0, 0, 1, 0) })
	Corner(UDim.new(1, 0), fill)

	local function render(instant)
		local p = Clamp01((cur - min) / math.max(max - min, 1e-9))
		E.Value = cur
		pct.Text = tostring(math.floor(p * 100 + 0.5)) .. "%"
		if instant then Set(fill, { Size = UDim2.new(p, 0, 1, 0) })
		else Spring(fill, { Size = UDim2.new(p, 0, 1, 0) }, 2.5, 0.85) end
	end
	function E:Set(x)
		cur = math.clamp(tonumber(x) or cur, min, max)
		render(false)
		E._Fire(cur)
	end
	E.SetValue = E.Set
	function E:Get() return cur end
	E.GetValue = E.Get
	function E:GetPercentage() return (cur - min) / math.max(max - min, 1e-9) * 100 end
	function E:SetRange(a, b) min, max = tonumber(a) or min, tonumber(b) or max render(false) end
	function E:SetMin(a) E:SetRange(a, max) end
	function E:SetMax(b) E:SetRange(min, b) end
	render(true)
	return Finalize(E, cfg, host)
end

--------------------------------------------------------------------------
-- 简单元素: Label / Divider / Space / Image
--------------------------------------------------------------------------
local function SimpleObject(host, frame, kind)
	local O = { __type = kind, Type = kind, ElementFrame = frame }
	function O:Destroy() frame:Destroy() end
	function O:SetVisible(v) frame.Visible = v and true or false end
	host:_Added(O)
	return O
end

function HostMethods:Label(a, b)
	local cfg = NormalizeArgs(a, b)
	local label = Text({
		Name = "Label",
		Text = cfg.Title or cfg.Text or "",
		TextSize = cfg.TextSize or 14,
		Font = "Regular",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		LayoutOrder = self:_Order(),
		Theme = { TextColor3 = cfg.Color and function() return ResolveColor(cfg.Color) end or "SubText" },
		Parent = self.Container,
	})
	Padding(2, 2, 6, 6, label)
	local O = SimpleObject(self, label, "Label")
	function O:Set(t) label.Text = t and tostring(t) or "" end
	O.SetTitle = O.Set
	O.SetText = O.Set
	return O
end

function HostMethods:Divider()
	local holder = Create("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, 0, 0, 9),
		BackgroundTransparency = 1,
		LayoutOrder = self:_Order(),
		Parent = self.Container,
	})
	Create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Text" },
		BackgroundTransparency = 0.82,
		Parent = holder,
	}, {
		Create("UIGradient", { Transparency = NS({ { 0, 1 }, { 0.15, 0 }, { 0.85, 0 }, { 1, 1 } }) }),
	})
	return SimpleObject(self, holder, "Divider")
end

function HostMethods:Space(cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local f = Create("Frame", {
		Name = "Space",
		Size = UDim2.new(1, 0, 0, 6 * (cfg.Columns or 1)),
		BackgroundTransparency = 1,
		LayoutOrder = self:_Order(),
		Parent = self.Container,
	})
	return SimpleObject(self, f, "Space")
end

function HostMethods:Image(cfg)
	cfg = type(cfg) == "table" and cfg or { Image = cfg }
	local img = Create("ImageLabel", {
		Name = "Image",
		Image = GetIcon(cfg.Image) or tostring(cfg.Image or ""),
		Size = UDim2.new(1, 0, 0, 100),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		LayoutOrder = self:_Order(),
		Parent = self.Container,
	})
	Corner(cfg.Radius or 12, img)
	Create("UIAspectRatioConstraint", { AspectRatio = cfg.AspectRatio or (16 / 9), Parent = img })
	local O = SimpleObject(self, img, "Image")
	function O:SetImage(i) img.Image = GetIcon(i) or tostring(i) end
	return O
end

--------------------------------------------------------------------------
-- 元素方法注册 (WindUI 名称 + Fluent / meyyUI 风格别名)
--------------------------------------------------------------------------
local function RegisterElement(name, ctor, aliases)
	local fn = function(self, a, b)
		return ctor(self, NormalizeArgs(a, b))
	end
	HostMethods[name] = fn
	for _, alias in ipairs(aliases or {}) do
		HostMethods[alias] = fn
	end
end

RegisterElement("Toggle", Elements.Toggle, { "AddToggle", "AddSwitch", "CreateToggle", "CreateSwitch" })
RegisterElement("Slider", Elements.Slider, { "AddSlider", "CreateSlider" })
RegisterElement("Dropdown", Elements.Dropdown, { "AddDropdown", "AddSelector", "CreateDropdown" })
RegisterElement("Input", Elements.Input, { "AddInput", "AddTextbox", "CreateInput" })
RegisterElement("Keybind", Elements.Keybind, { "AddKeybind", "CreateKeybind" })
RegisterElement("Colorpicker", Elements.Colorpicker, { "AddColorpicker", "AddColorPicker", "CreateColorpicker" })
RegisterElement("Button", Elements.Button, { "AddButton", "CreateButton" })
RegisterElement("Paragraph", Elements.Paragraph, { "AddParagraph", "CreateParagraph" })
RegisterElement("Code", Elements.Code, { "AddCode" })
RegisterElement("ProgressBar", Elements.ProgressBar, { "AddProgressBar", "Progress" })

function HostMethods:AddMultiDropdown(a, b)
	local cfg = NormalizeArgs(a, b)
	cfg.Multi = true
	return Elements.Dropdown(self, cfg)
end
HostMethods.CreateMultiDropdown = HostMethods.AddMultiDropdown
HostMethods.AddLabel = HostMethods.Label
HostMethods.CreateLabel = HostMethods.Label
HostMethods.AddDivider = HostMethods.Divider
HostMethods.AddSpace = HostMethods.Space

--------------------------------------------------------------------------
-- Section (可折叠, Box = true 时带玻璃底板)
--------------------------------------------------------------------------
function HostMethods:Section(a, b)
	local cfg = type(a) == "string" and { Title = a } or NormalizeArgs(a, b)
	local window, tab = self.Window, self.Tab
	local frame = Create("Frame", {
		Name = "Section",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = self:_Order(),
		Parent = self.Container,
	})
	List(frame, 8)

	local header = Create("TextButton", {
		Name = "Header",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = frame,
	})
	Padding(8, 0, 4, 4, header)
	local off = 0
	if cfg.Icon and GetIcon(cfg.Icon) then
		IconImage(cfg.Icon, 18, {
			Position = UDim2.new(0, 0, 0, 1),
			Theme = { ImageColor3 = cfg.IconThemed == false and "Text" or "Accent" }, Parent = header,
		})
		off = 26
	else
		local mark = AccentFill(header, {
			Name = "Mark",
			Position = UDim2.new(0, 0, 0, 2),
			Size = UDim2.new(0, 3, 0, 16),
		})
		Corner(UDim.new(1, 0), mark)
		mark:FindFirstChildWhichIsA("UIGradient").Rotation = 90
		off = 11
	end
	local labels = Create("Frame", {
		Name = "Labels",
		Position = UDim2.new(0, off, 0, 0),
		Size = UDim2.new(1, -(off + 24), 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = header,
	})
	List(labels, 2)
	local xAlign = cfg.TextXAlignment
	if type(xAlign) == "string" then xAlign = Enum.TextXAlignment[xAlign] end
	local title = Text({
		Name = "Title",
		Text = cfg.Title or "",
		Font = "SemiBold",
		TextSize = cfg.TextSize or 15,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = xAlign or Enum.TextXAlignment.Left,
		LayoutOrder = 1,
		Parent = labels,
	})
	local desc = Text({
		Name = "Desc",
		Text = cfg.Desc or "",
		Font = "Regular",
		TextSize = cfg.DescTextSize or 13,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextXAlignment = xAlign or Enum.TextXAlignment.Left,
		Visible = cfg.Desc ~= nil and cfg.Desc ~= "",
		LayoutOrder = 2,
		Theme = { TextColor3 = "SubText" },
		Parent = labels,
	})
	local chevron = IconImage("chevron-down", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 2),
		Visible = false,
		Theme = { ImageColor3 = "SubText" },
		Parent = header,
	})

	local body = Create("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Visible = false,
		Parent = frame,
	})
	local inner = Create("Frame", {
		Name = "Inner",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = body,
	})
	if cfg.Box then
		Bind(inner, { BackgroundColor3 = "Panel", BackgroundTransparency = "PanelT" })
		Corner(14, inner)
		Rim(inner, "ElementStrokeT")
		Padding(8, 8, 8, 8, inner)
	end
	List(inner, 8)

	local S = NewHost(window, tab, inner, {
		__type = "Section",
		Title = cfg.Title,
		Opened = cfg.Opened ~= false,
		Count = 0,
		ElementFrame = frame,
		UIElements = { Main = frame, Header = header, Title = title, Body = body },
	})
	local animating = 0

	function S:_Added()
		S.Count = S.Count + 1
		chevron.Visible = true
		chevron.Rotation = S.Opened and 0 or -90
		if S.Opened then body.Visible = true end
	end

	function S:Open()
		if S.Opened then return end
		S.Opened = true
		if S.Count == 0 then return end
		animating = animating + 1
		local my = animating
		body.Visible = true
		body.AutomaticSize = Enum.AutomaticSize.None
		body.ClipsDescendants = true
		Spring(body, { Size = UDim2.new(1, 0, 0, inner.AbsoluteSize.Y / EffectiveScale(body)) }, 3.6, 0.85)
		Spring(chevron, { Rotation = 0 }, 4.5, 0.65)
		task.delay(0.45, function()
			if my == animating and S.Opened then
				Set(body, { Size = UDim2.new(1, 0, 0, 0) })
				body.AutomaticSize = Enum.AutomaticSize.Y
				body.ClipsDescendants = false
			end
		end)
	end

	function S:Close()
		if not S.Opened then return end
		S.Opened = false
		if S.Count == 0 then return end
		animating = animating + 1
		local my = animating
		local hgt = body.AbsoluteSize.Y / EffectiveScale(body)
		body.AutomaticSize = Enum.AutomaticSize.None
		body.ClipsDescendants = true
		Set(body, { Size = UDim2.new(1, 0, 0, hgt) })
		Spring(body, { Size = UDim2.new(1, 0, 0, 0) }, 4, 1)
		Spring(chevron, { Rotation = -90 }, 4.5, 0.65)
		task.delay(0.35, function()
			if my == animating and not S.Opened then body.Visible = false end
		end)
	end

	header.MouseButton1Click:Connect(function()
		if S.Count == 0 then return end
		if S.Opened then S:Close() else S:Open() end
	end)

	function S:SetTitle(t)
		S.Title = t
		title.Text = t or ""
	end
	function S:SetDesc(d)
		desc.Text = d or ""
		desc.Visible = d ~= nil and d ~= ""
	end
	function S:SetVisible(v) frame.Visible = v and true or false end
	function S:Destroy() frame:Destroy() end

	self:_Added(S)
	return S
end
HostMethods.AddSection = HostMethods.Section
HostMethods.CreateSection = HostMethods.Section

--------------------------------------------------------------------------
-- Group (横向并排)
--------------------------------------------------------------------------
function HostMethods:Group()
	local frame = Create("Frame", {
		Name = "Group",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = self:_Order(),
		Parent = self.Container,
	})
	List(frame, 8, true)
	local G = NewHost(self.Window, self.Tab, frame, { __type = "Group", Items = {}, ElementFrame = frame })
	function G:_Added(E)
		local f = E.ElementFrame
		if not f then return end
		table.insert(G.Items, f)
		local n = #G.Items
		for _, item in ipairs(G.Items) do
			item.Size = UDim2.new(1 / n, -8 * (n - 1) / n, item.Size.Y.Scale, item.Size.Y.Offset)
		end
	end
	function G:Destroy() frame:Destroy() end
	self:_Added(G)
	return G
end

--------------------------------------------------------------------------
-- 窗口
--------------------------------------------------------------------------
WindUI.Strings = {
	CloseTitle = "关闭窗口",
	CloseContent = "确定要关闭窗口吗? 关闭后需要重新执行脚本才能再次打开。",
	Cancel = "取消",
	Close = "关闭",
	Hidden = "界面已隐藏",
	Reopen = "按 %s 重新打开",
	Search = "搜索...",
	Anonymous = "匿名用户",
}

local TOPBAR = 52
local SUBBAR = 40

-- 通用对话框 (窗口内 Dialog / 全屏 Popup 共用)
local function ShowDialog(parent, cfg, z, radius)
	z = z or 60
	local D = { Closed = false }
	local layer = Create("Frame", {
		Name = "DialogLayer",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = parent,
	})
	local backdrop = Create("TextButton", {
		Name = "Backdrop",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = z,
		Theme = { BackgroundColor3 = "Backdrop" },
		Parent = layer,
	})
	-- 窗口内对话框: 遮罩跟窗口一样圆角 (窗口不再用 CanvasGroup 裁剪)
	if radius then Corner(radius, backdrop) end
	local card = Create("CanvasGroup", {
		Name = "Dialog",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0, cfg.Width or 340, 0, 120),
		GroupTransparency = 1,
		ZIndex = z + 1,
		Theme = {
			BackgroundColor3 = "Glass",
			BackgroundTransparency = function(th) return math.min(GlassT(th), 0.1) end,
		},
		Parent = layer,
	})
	Corner(18, card)
	Sheen(card, 18, z + 1)
	local rimHolder = Create("Frame", {
		Position = UDim2.new(0, 1, 0, 1), Size = UDim2.new(1, -2, 1, -2),
		BackgroundTransparency = 1, ZIndex = z + 2, Parent = card,
	})
	Corner(17, rimHolder)
	Rim(rimHolder)
	local scale = Create("UIScale", { Scale = 0.88, Parent = card })

	local content = Create("Frame", {
		Name = "Content",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = z + 3,
		Parent = card,
	})
	Padding(20, 18, 20, 20, content)
	List(content, 10)
	FollowHeight(card, content)

	local titleRow = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = 1, ZIndex = z + 3, Parent = content,
	})
	local tOff = 0
	if cfg.Icon and GetIcon(cfg.Icon) then
		IconImage(cfg.Icon, 22, { ZIndex = z + 3, Theme = { ImageColor3 = "Accent" }, Parent = titleRow })
		tOff = 32
	end
	Text({
		Text = cfg.Title or "", Font = "SemiBold", TextSize = 18, ZIndex = z + 3,
		Position = UDim2.new(0, tOff, 0, 0), Size = UDim2.new(1, -tOff, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true, Parent = titleRow,
	})
	if cfg.Content and cfg.Content ~= "" then
		Text({
			Text = tostring(cfg.Content), TextSize = 14, Font = "Regular", ZIndex = z + 3, LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextWrapped = true,
			Theme = { TextColor3 = "SubText" }, Parent = content,
		})
	end
	local row = Create("Frame", {
		Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = 3, ZIndex = z + 3, Parent = content,
	})
	List(row, 8, true, { HorizontalAlignment = Enum.HorizontalAlignment.Right })

	function D:Close()
		if D.Closed then return end
		D.Closed = true
		Spring(backdrop, { BackgroundTransparency = 1 }, 4, 1)
		Spring(scale, { Scale = 0.92 }, 5, 1)
		Tween(card, 0.15, { GroupTransparency = 1 })
		task.delay(0.25, function() layer:Destroy() end)
	end

	for i, b in ipairs(cfg.Buttons or {}) do
		local btn = PillButton(row, b, i)
		btn.ZIndex = z + 4
		for _, d in ipairs(btn:GetDescendants()) do
			if d:IsA("GuiObject") then d.ZIndex = z + 4 end
		end
		btn.MouseButton1Click:Connect(function()
			D:Close()
			task.spawn(SafeCall, b.Callback)
		end)
	end

	Spring(backdrop, { BackgroundTransparency = WindUI.Theme.BackdropT }, 4, 1)
	Spring(scale, { Scale = 1 }, 3.4, 0.62)
	Tween(card, 0.2, { GroupTransparency = 0 })
	return D
end

function WindUI:Popup(cfg)
	return ShowDialog(GetOverlay(), cfg or {}, 30)
end

local TabMethods = setmetatable({}, { __index = HostMethods })
local TabMT = { __index = TabMethods }
local WindowMethods = {}
local WindowMT = { __index = WindowMethods }

function WindUI:CreateWindow(cfg)
	cfg = cfg or {}
	if cfg.Theme and self.Themes[cfg.Theme] then
		self.Theme = self.Themes[cfg.Theme]
		self.CurrentThemeName = cfg.Theme
	end
	if cfg.Transparent == true then self.Transparency = 0.72 end
	if cfg.Acrylic then self.Acrylic = true end
	if cfg.Font then self:SetFont(cfg.Font) end

	local size = cfg.Size or UDim2.fromOffset(620, 460)
	local W = setmetatable({
		Title = cfg.Title or "LiquidGlass",
		Author = cfg.Author,
		Icon = cfg.Icon,
		Folder = cfg.Folder or cfg.Title or "LiquidGlass",
		Tabs = {},
		Flags = {},
		AllElements = {},
		Closed = false,
		Destroyed = false,
		IsFullscreen = false,
		Maximized = false,
		Resizable = cfg.Resizable ~= false,
		MinSize = cfg.MinSize or Vector2.new(460, 340),
		MaxSize = cfg.MaxSize or Vector2.new(1200, 860),
		ToggleKey = cfg.ToggleKey or Enum.KeyCode.RightShift,
		SideBarWidth = cfg.SideBarWidth or 190,
		UIElements = {},
		_open = {}, _close = {}, _destroy = {}, _conns = {},
		_sideOrder = 0,
	}, WindowMT)
	-- 侧边栏里标签 / 分隔线 / 分组按创建顺序排列
	local function NextSideOrder()
		W._sideOrder = W._sideOrder + 1
		return W._sideOrder
	end
	table.insert(self.Windows, W)
	self.Window = W
	local R = cfg.Radius or 18
	local sideW = W.SideBarWidth

	local gui = NewScreenGui("LiquidGlass", 10000)
	W.ScreenGui = gui

	local root = Create("Frame", {
		Name = "Window",
		BackgroundTransparency = 1,
		Size = size,
		Position = UDim2.new(0.5, -size.X.Offset / 2, 0.5, -size.Y.Offset / 2),
		Parent = gui,
	})
	local userScale = Create("UIScale", { Name = "UserScale", Scale = 1, Parent = root })
	local scaler = Create("Frame", {
		Name = "Scaler",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Parent = root,
	})
	-- 动画只缩放不含文字的玻璃外壳 (shell); 内容层 (canvas) 不在缩放节点下, 动画期间隐藏。
	-- 缩放会让所有文字每帧按新像素尺寸重新排版 / 光栅化, 内容一多就掉帧; 平移则很便宜。
	local shell = Create("Frame", {
		Name = "Shell",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 1,
		Parent = scaler,
	})
	local animScale = Create("UIScale", { Name = "AnimScale", Scale = 0, Parent = shell })
	local shadow = Shadow(shell, 110, 0)
	Bind(shadow, { ImageTransparency = function(t) return W.Closed and 1 or t.ShadowT end })

	-- 内容层: 普通 Frame (不用 CanvasGroup, 它每次变化都要整窗重绘贴图)
	local canvas = Create("Frame", {
		Name = "Canvas",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 2,
		Parent = scaler,
	})

	W.Root = root
	W.Size = root.Size
	W.Position = root.Position
	W.UIElements.Main = root
	W.UIElements.Canvas = canvas
	W.UIElements.Shell = shell

	-- 玻璃分层 (都在 shell 里, 没有文字)
	local bgImage = Create("ImageLabel", {
		Name = "BackgroundImage",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Image = cfg.Background and (GetIcon(cfg.Background) or tostring(cfg.Background)) or "",
		ImageTransparency = cfg.BackgroundImageTransparency or 0,
		ScaleType = Enum.ScaleType.Crop,
		Visible = cfg.Background ~= nil,
		ZIndex = 0,
		Parent = shell,
	})
	Corner(R, bgImage)
	local base = Create("Frame", {
		Name = "Glass",
		Size = UDim2.new(1, 0, 1, 0),
		BorderSizePixel = 0,
		ZIndex = 1,
		Theme = { BackgroundColor3 = "Glass", BackgroundTransparency = GlassT },
		Parent = shell,
	})
	Corner(R, base)
	-- 纵向明暗: 顶部亮、底部略暗, 玻璃更有厚度
	local shade = Create("UIGradient", { Rotation = 90, Parent = base })
	Bind(shade, { Color = function(t) return CS({ { 0, WHITE }, { 1, t.GlassShade } }) end })
	-- 环境光: 左上角透出主题色, 右下角透出渐变副色, 中间留空;
	-- 玻璃越透明 (透明度滑块 / 模糊) 光也跟着变淡, 不会盖住后面的画面
	do
		local glow = Create("Frame", {
			Name = "Glow",
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = shell,
		})
		Corner(R, glow)
		Bind(Create("UIGradient", { Rotation = 38, Parent = glow }), {
			Color = AccentSequence,
			Transparency = function(t)
				local k = 1 - GlassT(t) * 0.6
				local a, b = 1 - (1 - (t.GlowT or 1)) * k, 1 - (1 - (t.GlowT2 or 1)) * k
				return NS({ { 0, a }, { 0.44, 1 }, { 0.6, 1 }, { 1, b } })
			end,
		})
	end

	Noise(shell, R, 1)
	Sheen(shell, R, 2)
	local rimFrame = Create("Frame", {
		Name = "Rim",
		Position = UDim2.new(0, 1, 0, 1),
		Size = UDim2.new(1, -2, 1, -2),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = shell,
	})
	Corner(R - 1, rimFrame)
	Rim(rimFrame, "StrokeT", 1.2)
	-- 高光边内侧再压一道暗线, 形成玻璃边缘的折射厚度
	local innerEdge = Create("Frame", {
		Name = "InnerEdge",
		Position = UDim2.new(0, 2, 0, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = shell,
	})
	Corner(R - 2, innerEdge)
	Create("UIStroke", { Color = BLACK, Thickness = 1, Theme = { Transparency = "InnerT" }, Parent = innerEdge })

	------------------------------------------------------------------
	-- 顶栏
	------------------------------------------------------------------
	local topbar = Create("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, TOPBAR),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = canvas,
	})
	local mac = cfg.Topbar and cfg.Topbar.ButtonsType == "Mac"
	local titleHolder = Create("Frame", {
		Name = "TitleHolder",
		Position = UDim2.new(0, mac and 84 or 18, 0, 0),
		Size = UDim2.new(1, -(mac and 84 or 18) - 150, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = topbar,
	})
	List(titleHolder, 10, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
	local windowIcon
	if cfg.Icon and GetIcon(cfg.Icon) then
		if IsLucide(cfg.Icon) and cfg.IconThemed ~= false then
			-- 主题色渐变图标块
			local chip = Create("Frame", {
				Name = "IconChip",
				Size = UDim2.new(0, 30, 0, 30),
				BackgroundColor3 = WHITE,
				LayoutOrder = 1,
				ZIndex = 5,
				Parent = titleHolder,
			})
			Corner(9, chip)
			Bind(Create("UIGradient", { Rotation = 45, Parent = chip }), { Color = AccentSequence })
			Rim(chip, "StrokeT")
			windowIcon = IconImage(cfg.Icon, 17, {
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), ZIndex = 6,
				Theme = { ImageColor3 = "OnAccent" }, Parent = chip,
			})
		else
			local isz = cfg.IconSize or 26
			windowIcon = IconImage(cfg.Icon, isz, {
				LayoutOrder = 1, ZIndex = 5,
				Theme = { ImageColor3 = function() return WHITE end },
				Parent = titleHolder,
			})
			Corner(cfg.IconRadius or 8, windowIcon)
		end
	end
	local titles = Create("Frame", {
		Name = "Titles",
		Size = UDim2.new(0, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		ZIndex = 5,
		Parent = titleHolder,
	})
	List(titles, 1)
	local titleLabel = Text({
		Name = "Title", Text = W.Title, Font = "Bold", TextSize = 15, ZIndex = 5, LayoutOrder = 1,
		Size = UDim2.new(0, 0, 0, 18), AutomaticSize = Enum.AutomaticSize.X, Parent = titles,
		Theme = { TextColor3 = function() return WHITE end },
	})
	Bind(Create("UIGradient", { Parent = titleLabel }), { Color = TitleSequence })
	local authorLabel = Text({
		Name = "Author", Text = W.Author or "", Font = "Regular", TextSize = 12, ZIndex = 5, LayoutOrder = 2,
		Size = UDim2.new(0, 0, 0, 14), AutomaticSize = Enum.AutomaticSize.X, Visible = W.Author ~= nil and W.Author ~= "",
		Theme = { TextColor3 = "SubText" }, Parent = titles,
	})
	local tagHolder = Create("Frame", {
		Name = "Tags",
		Size = UDim2.new(0, 0, 0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		ZIndex = 5,
		Parent = titleHolder,
	})
	List(tagHolder, 6, true, { VerticalAlignment = Enum.VerticalAlignment.Center })

	local buttons = Create("Frame", {
		Name = "Buttons",
		AnchorPoint = mac and Vector2.new(0, 0.5) or Vector2.new(1, 0.5),
		Position = mac and UDim2.new(0, 18, 0.5, 0) or UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(0, 0, 0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = topbar,
	})
	List(buttons, mac and 8 or 6, true, {
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = mac and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right,
	})
	local customButtons = Create("Frame", {
		Name = "Custom",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = mac and UDim2.new(1, -14, 0.5, 0) or UDim2.new(1, -124, 0.5, 0),
		Size = UDim2.new(0, 0, 0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = topbar,
	})
	List(customButtons, 6, true, { VerticalAlignment = Enum.VerticalAlignment.Center, HorizontalAlignment = Enum.HorizontalAlignment.Right })
	W.TopbarButtons = {}

	local MacColors = { Close = RGB(255, 95, 87), Minimize = RGB(254, 188, 46), Fullscreen = RGB(40, 200, 64) }
	local function TopButton(parent, name, icon, order, callback, danger, macStyle)
		local st = { Hover = false }
		local bsize = macStyle and 13 or 30
		local b = Create("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(0, bsize, 0, bsize),
			LayoutOrder = order or 0,
			ZIndex = 6,
			Theme = macStyle and { BackgroundColor3 = function() return MacColors[name] or WHITE end } or {
				BackgroundColor3 = function(t) return (st.Hover and danger) and t.Error or t.Element end,
				BackgroundTransparency = function(t)
					if st.Hover then return danger and 0.1 or math.max(t.ElementT - 0.1, 0) end
					return t.ElementT
				end,
			},
			Parent = parent,
		})
		Corner(UDim.new(1, 0), b)
		if not macStyle then Rim(b, "ElementStrokeT") end
		local ic = IconImage(icon, macStyle and 9 or 15, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), ZIndex = 7,
			ImageTransparency = macStyle and 1 or 0,
			Theme = { ImageColor3 = function(t)
				if macStyle then return RGB(60, 30, 20) end
				return (st.Hover and danger) and WHITE or t.Text
			end },
			Parent = b,
		})
		b.MouseEnter:Connect(function()
			st.Hover = true
			Restyle(b, 6)
			Restyle(ic, 6)
			if macStyle then Spring(ic, { ImageTransparency = 0 }, 6, 1) end
		end)
		b.MouseLeave:Connect(function()
			st.Hover = false
			Restyle(b, 4)
			Restyle(ic, 4)
			if macStyle then Spring(ic, { ImageTransparency = 1 }, 6, 1) end
		end)
		PressScale(b)
		b.MouseButton1Click:Connect(function() SafeCall(callback) end)
		W.TopbarButtons[name] = b
		return b
	end

	------------------------------------------------------------------
	-- 侧边栏
	------------------------------------------------------------------
	local sidebar = Create("Frame", {
		Name = "Sidebar",
		Position = UDim2.new(0, 10, 0, TOPBAR),
		Size = UDim2.new(0, sideW, 1, -(TOPBAR + 10)),
		ZIndex = 3,
		Theme = { BackgroundColor3 = "Panel", BackgroundTransparency = "PanelT" },
		Parent = canvas,
	})
	Corner(14, sidebar)
	Rim(sidebar, "ElementStrokeT")
	Padding(8, 8, 8, 8, sidebar)
	W.UIElements.Sidebar = sidebar

	local yOff = 0
	local searchBox
	if not cfg.HideSearchBar then
		local sf = Field(sidebar, { Size = UDim2.new(1, 0, 0, 32), ZIndex = 3 })
		IconImage("search", 14, {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), ZIndex = 3,
			Theme = { ImageColor3 = "Placeholder" }, Parent = sf,
		})
		searchBox = Create("TextBox", {
			Name = "Search",
			Text = "",
			PlaceholderText = WindUI.Strings.Search,
			ClearTextOnFocus = false,
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 31, 0, 0),
			Size = UDim2.new(1, -38, 1, 0),
			TextSize = 13,
			Font = "Regular",
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 3,
			Theme = { TextColor3 = "Text", PlaceholderColor3 = "Placeholder" },
			Parent = sf,
		})
		yOff = 40
	end

	local userH = 0
	local userCfg = cfg.User or {}
	if userCfg.Enabled then
		userH = 56
		local card = Create("TextButton", {
			Name = "User",
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 48),
			ZIndex = 3,
			Theme = { BackgroundColor3 = "Element", BackgroundTransparency = "ElementT" },
			Parent = sidebar,
		})
		Corner(12, card)
		Rim(card, "ElementStrokeT")
		local avatar = Create("ImageLabel", {
			Name = "Avatar",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.new(0, 32, 0, 32),
			ZIndex = 3,
			Theme = { BackgroundColor3 = "Track", BackgroundTransparency = "TrackT" },
			Image = userCfg.Anonymous and (GetIcon("user") or "")
				or ("rbxthumb://type=AvatarHeadShot&id=" .. tostring(LocalPlayer.UserId) .. "&w=150&h=150"),
			Parent = card,
		})
		Corner(UDim.new(1, 0), avatar)
		Text({
			Text = userCfg.Anonymous and WindUI.Strings.Anonymous or LocalPlayer.DisplayName,
			Font = "SemiBold", TextSize = 13, ZIndex = 3, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.new(0, 48, 0, 8), Size = UDim2.new(1, -54, 0, 16), Parent = card,
		})
		Text({
			Text = userCfg.Anonymous and "@anonymous" or ("@" .. LocalPlayer.Name),
			Font = "Regular", TextSize = 12, ZIndex = 3, TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.new(0, 48, 0, 25), Size = UDim2.new(1, -54, 0, 14),
			Theme = { TextColor3 = "SubText" }, Parent = card,
		})
		card.MouseButton1Click:Connect(function() SafeCall(userCfg.Callback) end)
	end

	local tabScroll = Create("ScrollingFrame", {
		Name = "Tabs",
		Position = UDim2.new(0, 0, 0, yOff),
		Size = UDim2.new(1, 0, 1, -(yOff + userH)),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = 3,
		Parent = sidebar,
	})
	local indicator = Create("Frame", {
		Name = "Indicator",
		Size = UDim2.new(1, 0, 0, 0),
		Visible = false,
		ZIndex = 3,
		BackgroundColor3 = WHITE,
		Theme = { BackgroundTransparency = "IndicatorT" },
		Parent = tabScroll,
	})
	Corner(10, indicator)
	-- 中性玻璃胶囊 (浅色主题为白色浮起块), 主题色只留给左侧竖条和图标
	Rim(indicator, function(t) return math.max(t.ElementStrokeT - 0.3, 0) end)
	Sheen(indicator, 10, 3)
	local indBar = AccentFill(indicator, {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.new(0, 3, 0.5, 0),
		ZIndex = 4,
	})
	Corner(UDim.new(1, 0), indBar)
	local tabHolder = Create("Frame", {
		Name = "Holder",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = tabScroll,
	})
	List(tabHolder, 4)
	W.UIElements.TabHolder = tabHolder

	-- 液态指示器: 上下边缘用不同速度的弹簧, 移动时拉长再收拢
	local P = { Top = 0, Bottom = 0 }
	SpringHooks[P] = function(p)
		indicator.Position = UDim2.new(0, 0, 0, p.Top)
		indicator.Size = UDim2.new(1, 0, 0, math.max(p.Bottom - p.Top, 6))
	end
	local indTry = 0
	function W:_MoveIndicator(instant)
		local tab = W.SelectedTab
		if not tab or not tab.Frame.Visible then
			indicator.Visible = false
			return
		end
		local btn = tab.Frame
		if btn.AbsoluteSize.Y <= 0 then
			indTry = indTry + 1
			if indTry < 30 then task.delay(0.03, function() W:_MoveIndicator(instant) end) end
			return
		end
		indTry = 0
		local s = EffectiveScale(tabHolder)
		local top = (btn.AbsolutePosition.Y - tabHolder.AbsolutePosition.Y) / s
		local bottom = top + btn.AbsoluteSize.Y / s
		if instant or not indicator.Visible then
			indicator.Visible = true
			Set(P, { Top = top, Bottom = bottom })
			SpringHooks[P](P)
			return
		end
		if top > P.Top then
			Spring(P, { Bottom = bottom }, 5, 0.75)
			Spring(P, { Top = top }, 2.5, 0.9)
		else
			Spring(P, { Top = top }, 5, 0.75)
			Spring(P, { Bottom = bottom }, 2.5, 0.9)
		end
	end
	tabHolder:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(function() W:_MoveIndicator(false) end)
	end)

	------------------------------------------------------------------
	-- 内容区
	------------------------------------------------------------------
	local showTitle = cfg.ShowTabTitle ~= false
	local headerH = showTitle and 40 or 0
	local content = Create("Frame", {
		Name = "Content",
		Position = UDim2.new(0, sideW + 20, 0, TOPBAR - 4),
		Size = UDim2.new(1, -(sideW + 26), 1, -(TOPBAR + 6)),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = canvas,
	})
	W.UIElements.Content = content
	local pageTitle = Text({
		Name = "PageTitle",
		Text = "",
		Font = "Bold",
		TextSize = 21,
		Position = UDim2.new(0, 4, 0, 0),
		Size = UDim2.new(1, -12, 0, 32),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = showTitle,
		ZIndex = 3,
		Theme = { TextColor3 = function() return WHITE end },
		Parent = content,
	})
	Bind(Create("UIGradient", { Parent = pageTitle }), { Color = TitleSequence })

	-- 切换标签时一道斜向流光扫过内容区
	local function Sweep()
		local clip = Create("Frame", {
			Name = "Sweep",
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 20,
			Parent = content,
		})
		local band = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(-0.25, 0, 0.5, 0),
			Size = UDim2.new(0, 140, 1.6, 0),
			Rotation = 14,
			BorderSizePixel = 0,
			ZIndex = 20,
			Theme = { BackgroundColor3 = function(t) return t.Dark and WHITE or t.Accent end },
			BackgroundTransparency = 0.88,
			Parent = clip,
		}, {
			Create("UIGradient", { Transparency = NS({ { 0, 1 }, { 0.5, 0 }, { 1, 1 } }) }),
		})
		Tween(band, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			Position = UDim2.new(1.25, 0, 0.5, 0),
		})
		task.delay(0.75, function() clip:Destroy() end)
	end
	local pages = Create("Frame", {
		Name = "Pages",
		Position = UDim2.new(0, 0, 0, headerH),
		Size = UDim2.new(1, 0, 1, -headerH),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = content,
	})

	------------------------------------------------------------------
	-- 拖动 / 缩放
	------------------------------------------------------------------
	local dragStart, startPos
	OnDrag(topbar, function(input)
		if W.IsFullscreen then return false end
		dragStart, startPos = input.Position, root.Position
	end, function(input)
		local d = input.Position - dragStart
		local target = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		Spring(root, { Position = target }, 9, 1)
		W.Position = target
	end)

	local grip = Create("TextButton", {
		Name = "Resize",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.new(0, 18, 0, 18),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Visible = W.Resizable,
		Parent = canvas,
	})
	for i, len in ipairs({ 10, 5 }) do
		Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 11 + (i - 1) * 2, 0, 11 + (i - 1) * 2),
			Size = UDim2.new(0, len, 0, 2),
			Rotation = -45,
			BorderSizePixel = 0,
			ZIndex = 40,
			Theme = { BackgroundColor3 = "SubText" },
			BackgroundTransparency = 0.4,
			Parent = grip,
		})
	end
	local rsStart, rsSize
	OnDrag(grip, function(input)
		if W.IsFullscreen or not W.Resizable then return false end
		rsStart = input.Position
		rsSize = root.AbsoluteSize
	end, function(input)
		local s = math.max(userScale.Scale, 0.01)
		local w = math.clamp((rsSize.X + input.Position.X - rsStart.X) / s, W.MinSize.X, W.MaxSize.X)
		local h = math.clamp((rsSize.Y + input.Position.Y - rsStart.Y) / s, W.MinSize.Y, W.MaxSize.Y)
		root.Size = UDim2.fromOffset(w, h)
		W.Size = root.Size
	end)

	------------------------------------------------------------------
	-- 打开按钮 (隐藏后显示, 可拖动)
	------------------------------------------------------------------
	local openCfg = {
		Title = W.Title, Icon = cfg.Icon or "layers", Enabled = true, OnlyMobile = true,
		OnlyIcon = false, Draggable = true, StrokeThickness = 2, CornerRadius = UDim.new(1, 0),
	}
	for k, v in pairs(cfg.OpenButton or {}) do openCfg[k] = v end
	local openBtn
	-- 悬浮按钮单独一个忽略顶栏留白的 ScreenGui, 坐标从屏幕最顶端算起
	local openGui = NewScreenGui("LiquidGlass_OpenButton", 10005, true)
	W.OpenButtonGui = openGui
	local function BuildOpenButton()
		if openBtn then openBtn:Destroy() end
		local o = openCfg
		openBtn = Create("TextButton", {
			Name = "OpenButton",
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = o.Position or UDim2.new(0.5, 0, 0, 6),
			Size = UDim2.new(0, 0, 0, 44),
			AutomaticSize = Enum.AutomaticSize.X,
			Visible = false,
			ZIndex = 100,
			Theme = {
				BackgroundColor3 = "Glass",
				BackgroundTransparency = function(t) return math.min(GlassT(t), 0.2) end,
			},
			Parent = openGui,
		})
		Create("UICorner", { CornerRadius = o.CornerRadius or UDim.new(1, 0), Parent = openBtn })
		local stroke = Create("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = o.StrokeThickness or 2,
			Color = WHITE,
			Parent = openBtn,
		})
		local g = Create("UIGradient", { Parent = stroke })
		if typeof(o.Color) == "ColorSequence" then
			g.Color = o.Color
		elseif type(o.Color) == "table" and o.Color.Color then
			g.Color = o.Color.Color
		else
			Bind(g, { Color = AccentSequence })
		end
		W._openStrokeGrad = g
		Padding(0, 0, 14, o.OnlyIcon and 14 or 18, openBtn)
		List(openBtn, 8, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
		if GetIcon(o.Icon) then
			IconImage(o.Icon, 20, {
				LayoutOrder = 1, ZIndex = 101,
				Theme = { ImageColor3 = IsLucide(o.Icon) and "Text" or function() return WHITE end },
				Parent = openBtn,
			})
		end
		if not o.OnlyIcon then
			Text({
				Text = o.Title or W.Title, Font = "SemiBold", TextSize = 14, LayoutOrder = 2, ZIndex = 101,
				Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Parent = openBtn,
			})
		end
		local scale = Create("UIScale", { Scale = 1, Parent = openBtn })
		W._openScale = scale
		local moved, dStart, pStart = false, nil, nil
		OnDrag(openBtn, function(input)
			moved = false
			dStart, pStart = input.Position, openBtn.Position
			Spring(scale, { Scale = 0.94 }, 6, 1)
		end, function(input)
			if o.Draggable == false then return end
			local d = input.Position - dStart
			if math.abs(d.X) + math.abs(d.Y) > 6 then moved = true end
			if moved then
				Spring(openBtn, {
					Position = UDim2.new(pStart.X.Scale, pStart.X.Offset + d.X, pStart.Y.Scale, pStart.Y.Offset + d.Y),
				}, 9, 1)
			end
		end, function()
			Spring(scale, { Scale = 1 }, 4, 0.45)
			if not moved then W:Open() end
		end)
	end
	local function ShouldShowOpenButton()
		if openCfg.Enabled == false then return false end
		if openCfg.OnlyMobile ~= false and not IsTouch() then return false end
		return true
	end
	BuildOpenButton()

	------------------------------------------------------------------
	-- 窗口方法
	------------------------------------------------------------------
	local hintShown = false
	local animToken = 0

	-- 悬浮按钮中心相对窗口中心的偏移 (窗口本地坐标); 最小化时窗口缩进按钮, 打开时从按钮弹出
	local function BubbleOffset()
		if not (openBtn and openBtn.Visible) then return nil end
		local gs = openGui.AbsoluteSize
		-- 图层刚创建时可能还没算出尺寸, 退回用视口尺寸 (悬浮按钮图层本就覆盖整个视口)
		if gs.X <= 0 and workspace.CurrentCamera then gs = workspace.CurrentCamera.ViewportSize end
		local rs = root.AbsoluteSize
		if gs.X <= 0 or rs.X <= 0 then return nil end
		local p = openBtn.Position
		local inset = GetInset()
		-- 悬浮按钮图层覆盖顶栏, 主界面不覆盖, 换算到主界面坐标
		local bx = gs.X * p.X.Scale + p.X.Offset - inset.X
		local by = gs.Y * p.Y.Scale + p.Y.Offset + 22 - inset.Y
		local rp = root.AbsolutePosition
		local s = math.max(userScale.Scale, 0.01)
		return (bx - (rp.X + rs.X / 2)) / s, (by - (rp.Y + rs.Y / 2)) / s
	end

	-- 动画只用 UIScale 缩放 + 位移, 不做整体透明度渐变 (那需要 CanvasGroup, 代价高)
	function W:Open()
		if W.Destroyed then return end
		animToken = animToken + 1
		if W.Closed then
			local dx, dy = BubbleOffset()
			if dx then Set(scaler, { Position = UDim2.new(0.5, dx, 0.5, dy) }) end
		end
		W.Closed = false
		root.Visible = true
		-- 内容等外壳展开到 85% 再显示 (见 _Step)
		if not canvas.Visible then W._reveal = true end
		Spring(animScale, { Scale = 1 }, 3, 0.7)
		Spring(scaler, { Position = UDim2.new(0.5, 0, 0.5, 0) }, 3, 0.85)
		Restyle(shadow, 4)
		if openBtn then openBtn.Visible = false end
		for _, fn in ipairs(W._open) do task.spawn(SafeCall, fn) end
	end

	function W:Close()
		if W.Destroyed or W.Closed then return end
		W.Closed = true
		animToken = animToken + 1
		local my = animToken
		-- 先藏起内容, 只让空的玻璃外壳缩进悬浮按钮
		W._reveal = false
		canvas.Visible = false
		local bubble = ShouldShowOpenButton() and openBtn
		if bubble then
			openBtn.Visible = true
			Set(W._openScale, { Scale = 0.5 })
			Spring(W._openScale, { Scale = 1 }, 3.4, 0.55)
		end
		local dx, dy = BubbleOffset()
		Spring(animScale, { Scale = 0 }, 4.2, 1)
		if dx then Spring(scaler, { Position = UDim2.new(0.5, dx, 0.5, dy) }, 4.2, 1) end
		Restyle(shadow, 6)
		task.delay(0.3, function()
			if my == animToken and W.Closed and not W.Destroyed then root.Visible = false end
		end)
		if not bubble and not hintShown and W.ToggleKey then
			hintShown = true
			WindUI:Notify({
				Title = WindUI.Strings.Hidden,
				Content = string.format(WindUI.Strings.Reopen, W.ToggleKey.Name),
				Duration = 3,
			})
		end
		for _, fn in ipairs(W._close) do task.spawn(SafeCall, fn) end
		return W
	end
	W.Minimize = W.Close

	function W:Toggle()
		if W.Closed then W:Open() else W:Close() end
	end

	function W:Destroy()
		if W.Destroyed then return end
		for _, fn in ipairs(W._destroy) do SafeCall(fn) end
		W.Destroyed = true
		W:_SetAcrylic(false)
		W._reveal = false
		canvas.Visible = false
		Spring(animScale, { Scale = 0 }, 4.2, 1)
		task.delay(0.3, function()
			gui:Destroy()
			openGui:Destroy()
		end)
		for _, c in ipairs(W._conns) do pcall(function() c:Disconnect() end) end
		local i = Find(WindUI.Windows, W)
		if i then table.remove(WindUI.Windows, i) end
		if WindUI.Window == W then WindUI.Window = WindUI.Windows[#WindUI.Windows] end
	end

	function W:OnOpen(fn) table.insert(W._open, fn) end
	function W:OnClose(fn) table.insert(W._close, fn) end
	function W:OnDestroy(fn) table.insert(W._destroy, fn) end

	function W:SetToggleKey(key)
		W.ToggleKey = key
	end

	function W:SetTitle(t)
		W.Title = t
		titleLabel.Text = t or ""
	end

	function W:SetAuthor(a)
		W.Author = a
		authorLabel.Text = a or ""
		authorLabel.Visible = a ~= nil and a ~= ""
	end

	function W:SetIcon(icon)
		if windowIcon then windowIcon.Image = GetIcon(icon) or "" end
	end

	function W:SetSize(s)
		Spring(root, { Size = s }, 3.5, 0.85)
		W.Size = s
	end

	function W:SetBackgroundImage(img)
		bgImage.Image = img and (GetIcon(img) or tostring(img)) or ""
		bgImage.Visible = img ~= nil and img ~= ""
	end

	function W:SetBackgroundImageTransparency(t)
		bgImage.ImageTransparency = t
	end

	function W:SetBackgroundTransparency(t)
		WindUI:SetTransparency(t)
	end

	function W:ToggleTransparency(on)
		WindUI:SetTransparency(on and 0.72 or 0.5)
	end

	function W:GetUIScale() return userScale.Scale end

	function W:SetUIScale(s)
		s = math.clamp(tonumber(s) or 1, 0.3, 2)
		Spring(userScale, { Scale = s }, 3.5, 0.9)
	end

	function W:SetToTheCenter()
		local s = userScale.Scale
		local sz = root.AbsoluteSize
		local target = UDim2.new(0.5, -sz.X / 2, 0.5, -sz.Y / 2)
		if sz.X <= 0 then target = UDim2.new(0.5, -root.Size.X.Offset * s / 2, 0.5, -root.Size.Y.Offset * s / 2) end
		Spring(root, { Position = target }, 3.5, 0.85)
		W.Position = target
	end

	local restoreSize, restorePos
	function W:ToggleFullscreen()
		if not W.IsFullscreen then
			restoreSize, restorePos = root.Size, root.Position
			local vp = gui.AbsoluteSize
			local s = userScale.Scale
			W.IsFullscreen = true
			W.Maximized = true
			Spring(root, {
				Position = UDim2.new(0, 8, 0, 8),
				Size = UDim2.fromOffset((vp.X - 16) / s, (vp.Y - 16) / s),
			}, 3.2, 0.82)
		else
			W.IsFullscreen = false
			W.Maximized = false
			Spring(root, { Position = restorePos, Size = restoreSize }, 3.2, 0.82)
		end
	end

	function W:IsResizable(v)
		W.Resizable = v and true or false
		grip.Visible = W.Resizable
	end

	function W:LockAll()
		for _, E in ipairs(W.AllElements) do if E.Lock then E:Lock() end end
	end
	function W:UnlockAll()
		for _, E in ipairs(W.AllElements) do if E.Unlock then E:Unlock() end end
	end
	function W:GetLocked()
		local t = {}
		for _, E in ipairs(W.AllElements) do if E.Locked then table.insert(t, E) end end
		return t
	end
	function W:GetUnlocked()
		local t = {}
		for _, E in ipairs(W.AllElements) do if not E.Locked then table.insert(t, E) end end
		return t
	end

	function W:DisableTopbarButtons(list)
		for _, name in ipairs(list or {}) do
			local b = W.TopbarButtons[name]
			if b then b.Visible = false end
		end
	end

	function W:CreateTopbarButton(name, icon, callback, order)
		return TopButton(customButtons, name or "Custom", icon, order or 0, callback, false, false)
	end

	function W:EditOpenButton(o)
		for k, v in pairs(o or {}) do openCfg[k] = v end
		local wasVisible = openBtn and openBtn.Visible
		BuildOpenButton()
		openBtn.Visible = wasVisible or false
	end

	function W:Tag(t)
		t = t or {}
		local col = ResolveColor(t.Color)
		local function c(th) return col or th.Accent end
		local tag = Create("Frame", {
			Name = "Tag",
			Size = UDim2.new(0, 0, 0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0.82,
			ZIndex = 5,
			Theme = { BackgroundColor3 = c },
			Parent = tagHolder,
		})
		Create("UICorner", { CornerRadius = t.Radius and UDim.new(0, t.Radius) or UDim.new(1, 0), Parent = tag })
		Create("UIStroke", { Transparency = 0.55, Theme = { Color = c }, Parent = tag })
		Padding(0, 0, 8, 9, tag)
		List(tag, 4, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
		local icon
		if t.Icon and GetIcon(t.Icon) then
			icon = IconImage(t.Icon, 12, { LayoutOrder = 1, ZIndex = 5, Theme = { ImageColor3 = c }, Parent = tag })
		end
		local label = Text({
			Text = t.Title or "Tag", Font = "SemiBold", TextSize = 12, LayoutOrder = 2, ZIndex = 5,
			Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Theme = { TextColor3 = c }, Parent = tag,
		})
		local T = {}
		function T:SetTitle(s) label.Text = s or "" end
		function T:SetColor(newColor)
			col = ResolveColor(newColor)
			Restyle(tag, 5)
			Restyle(label, 5)
			if icon then Restyle(icon, 5) end
		end
		function T:Destroy() tag:Destroy() end
		return T
	end

	function W:Dialog(d)
		return ShowDialog(canvas, d or {}, 60, R)
	end

	function W:Notify(n)
		return WindUI:Notify(n)
	end

	function W:Divider()
		local holder = Create("Frame", {
			Name = "Divider",
			Size = UDim2.new(1, 0, 0, 9),
			BackgroundTransparency = 1,
			LayoutOrder = NextSideOrder(),
			Parent = tabHolder,
		})
		Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.new(1, -16, 0, 1),
			BorderSizePixel = 0,
			BackgroundTransparency = 0.85,
			Theme = { BackgroundColor3 = "Text" },
			Parent = holder,
		})
		return { Destroy = function() holder:Destroy() end }
	end

	-- 侧边栏分组 (Window:Section)
	function W:Section(s)
		s = type(s) == "string" and { Title = s } or s or {}
		local order = NextSideOrder()
		local group = Create("Frame", {
			Name = "SidebarSection",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			ZIndex = 4,
			Parent = tabHolder,
		})
		List(group, 4)
		local head = Create("TextButton", {
			Name = "Header",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 26),
			LayoutOrder = 1,
			ZIndex = 4,
			Parent = group,
		})
		local chev = IconImage("chevron-down", 14, {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), ZIndex = 4,
			Theme = { ImageColor3 = "Placeholder" }, Parent = head,
		})
		local hOff = 8
		if s.Icon and GetIcon(s.Icon) then
			IconImage(s.Icon, 14, {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), ZIndex = 4,
				Theme = { ImageColor3 = "Placeholder" }, Parent = head,
			})
			hOff = 28
		end
		local headLabel = Text({
			Text = s.Title or "", Font = "SemiBold", TextSize = 12, ZIndex = 4,
			Position = UDim2.new(0, hOff, 0, 0), Size = UDim2.new(1, -(hOff + 26), 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd, Theme = { TextColor3 = "Placeholder" }, Parent = head,
		})
		local container = Create("Frame", {
			Name = "Tabs",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			ZIndex = 4,
			Parent = group,
		})
		List(container, 4)
		local SS = { Opened = s.Opened ~= false, Tabs = {} }
		local function apply()
			container.Visible = SS.Opened
			Spring(chev, { Rotation = SS.Opened and 0 or -90 }, 4.5, 0.65)
			task.defer(function() W:_MoveIndicator(false) end)
		end
		head.MouseButton1Click:Connect(function()
			SS.Opened = not SS.Opened
			apply()
		end)
		function SS:Tab(c) local t = W:Tab(c, nil, container) table.insert(SS.Tabs, t) return t end
		function SS:Open() SS.Opened = true apply() end
		function SS:Close() SS.Opened = false apply() end
		function SS:SetTitle(t) headLabel.Text = t or "" end
		function SS:Destroy() group:Destroy() end
		container.Visible = SS.Opened
		chev.Rotation = SS.Opened and 0 or -90
		return SS
	end

	------------------------------------------------------------------
	-- Tab
	------------------------------------------------------------------
	function W:Tab(a, b, parentContainer)
		local tcfg = NormalizeArgs(a, b)
		local index = #W.Tabs + 1
		local tab = NewHost(W, nil, nil, {
			__type = "Tab",
			Title = tcfg.Title or ("Tab " .. index),
			Icon = tcfg.Icon,
			Desc = tcfg.Desc,
			Index = index,
			Locked = false,
			Selected = false,
			Elements = {},
			SubTabs = {},
			UIElements = {},
			_PageY = 0,
		})
		setmetatable(tab, TabMT)
		local st = { Hover = false }

		local btn = Create("Frame", {
			Name = "Tab",
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundTransparency = 1,
			LayoutOrder = NextSideOrder(),
			ZIndex = 4,
			Parent = parentContainer or tabHolder,
		})
		local hover = Create("Frame", {
			Name = "Hover",
			Size = UDim2.new(1, 0, 1, 0),
			ZIndex = 4,
			Theme = {
				BackgroundColor3 = "Element",
				BackgroundTransparency = function(t)
					if st.Hover and not tab.Selected then return t.Dark and 0.94 or 0.6 end
					return 1
				end,
			},
			Parent = btn,
		})
		Corner(10, hover)
		local tOff = 14
		local icon
		if tcfg.Icon and GetIcon(tcfg.Icon) then
			icon = IconImage(tcfg.Icon, 17, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 14, 0.5, 0),
				ZIndex = 5,
				Theme = { ImageColor3 = function(t)
					if not IsLucide(tcfg.Icon) then return WHITE end
					if not tab.Selected then return t.SubText end
					return t.Dark and Mix(t.Accent, WHITE, 0.35) or t.Accent
				end },
				Parent = btn,
			})
			tOff = 40
		end
		local label = Text({
			Name = "Title",
			Text = tab.Title,
			TextSize = 14,
			Position = UDim2.new(0, tOff, 0, 0),
			Size = UDim2.new(1, -(tOff + 8), 1, 0),
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 5,
			Theme = {
				TextColor3 = function(t) return tab.Selected and t.Text or t.SubText end,
				TextTransparency = function() return tab.Locked and 0.5 or 0 end,
			},
			Parent = btn,
		})
		local click = Create("TextButton", {
			Name = "Click",
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, 0),
			ZIndex = 6,
			Parent = btn,
		})
		click.MouseEnter:Connect(function() st.Hover = true Restyle(hover, 6) end)
		click.MouseLeave:Connect(function() st.Hover = false Restyle(hover, 4) end)
		click.MouseButton1Click:Connect(function() W:SelectTab(tab) end)

		local function restyleButton()
			Restyle(hover, 5)
			Restyle(label, 5)
			if icon then Restyle(icon, 5) end
		end
		tab._Restyle = restyleButton

		-- 内容页 (含 meyyUI 风格的固定子标签栏)
		local tabFrame = Create("Frame", {
			Name = "TabPage",
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 3,
			Parent = pages,
		})
		local subBar = Create("ScrollingFrame", {
			Name = "SubTabBar",
			Size = UDim2.new(1, -8, 0, SUBBAR - 6),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 0,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.X,
			Visible = false,
			ZIndex = 30,
			Parent = tabFrame,
		})
		List(subBar, 6, true, { VerticalAlignment = Enum.VerticalAlignment.Center })
		Padding(0, 0, 2, 2, subBar)
		local page = Create("ScrollingFrame", {
			Name = "Page",
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			ScrollBarImageTransparency = 0.45,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ZIndex = 3,
			Theme = { ScrollBarImageColor3 = "Accent" },
			Parent = tabFrame,
		})
		Padding(4, 16, 2, 10, page)
		List(page, 8)

		tab.Frame = btn
		tab.Container = page
		tab.UIElements.Main = btn
		tab.UIElements.Page = page
		tab.UIElements.Container = tabFrame
		tab.UIElements.SubTabBar = subBar
		tab._SubBar = subBar
		table.insert(W.Tabs, tab)

		if tcfg.Locked then tab:Lock() end
		if index == 1 then W:SelectTab(tab) end
		return tab
	end
	W.AddTab = W.Tab
	W.CreateTab = W.Tab

	function W:SelectTab(t)
		local tab = type(t) == "number" and W.Tabs[t] or t
		if type(tab) ~= "table" or tab.Locked then return end
		local same = W.SelectedTab == tab
		W.SelectedTab = tab
		W.CurrentTab = tab.Index
		for _, other in ipairs(W.Tabs) do
			other.Selected = other == tab
			other.UIElements.Container.Visible = other == tab
			other._Restyle()
		end
		if not same then
			local page = tab.UIElements.Page
			Set(page, { Position = UDim2.new(0, 0, 0, tab._PageY + 22) })
			Spring(page, { Position = UDim2.new(0, 0, 0, tab._PageY) }, 3, 0.72)
			pageTitle.Text = tab.Title
			Set(pageTitle, { TextTransparency = 1, Position = UDim2.new(0, 14, 0, 0) })
			Spring(pageTitle, { TextTransparency = 0 }, 3, 1)
			Spring(pageTitle, { Position = UDim2.new(0, 4, 0, 0) }, 3, 0.8)
			if W._hasSelected then Sweep() end
		end
		W._hasSelected = true
		W:_MoveIndicator(false)
		if W._onTab then task.spawn(SafeCall, W._onTab, tab.Index) end
	end

	function W:OnTabChange(fn) W._onTab = fn end
	W.OnChange = W.OnTabChange

	function W:_SetPageTitle(tab)
		if W.SelectedTab == tab then pageTitle.Text = tab.Title end
	end

	-- 搜索: 过滤标签 + 当前标签下的元素
	function W:_Search(q)
		q = (q or ""):lower()
		for _, tab in ipairs(W.Tabs) do
			local titleHit = q == "" or tab.Title:lower():find(q, 1, true) ~= nil
			local anyHit = false
			for _, E in ipairs(tab.Elements) do
				local hit = q == ""
					or tostring(E.Title or ""):lower():find(q, 1, true) ~= nil
					or tostring(E.Desc or ""):lower():find(q, 1, true) ~= nil
				if hit then anyHit = true end
				E._SearchHit = hit
			end
			for _, E in ipairs(tab.Elements) do
				local show = E._SearchHit or (titleHit and not anyHit)
				E.ElementFrame.Visible = show and E.Visible ~= false
			end
			tab.Frame.Visible = titleHit or anyHit
		end
		task.defer(function() W:_MoveIndicator(false) end)
	end
	if searchBox then
		searchBox:GetPropertyChangedSignal("Text"):Connect(function() W:_Search(searchBox.Text) end)
	end

	------------------------------------------------------------------
	-- 背景模糊
	------------------------------------------------------------------
	function W:_SetAcrylic(on)
		if on and not W._blurPart and not W.Destroyed then
			local ok = pcall(function()
				local part, mesh = Acrylic.New()
				part.Parent = workspace.CurrentCamera or workspace
				W._blurPart, W._blurMesh = part, mesh
			end)
			if ok then
				Acrylic.Users = Acrylic.Users + 1
				pcall(Acrylic.EnableDOF)
			end
		elseif not on and W._blurPart then
			pcall(function() W._blurPart:Destroy() end)
			W._blurPart, W._blurMesh = nil, nil
			Acrylic.Users = math.max(Acrylic.Users - 1, 0)
			if Acrylic.Users == 0 then pcall(Acrylic.DisableDOF) end
		end
	end

	------------------------------------------------------------------
	-- 每帧: 内容显现 / 高光跟随鼠标 / 模糊跟随
	------------------------------------------------------------------
	function W:_Step(dt)
		if W.Destroyed then return end
		local visible = root.Visible and not W.Closed
		if visible then
			-- 外壳快展开完时显示内容, 再做一个只平移的小入场 (平移不触发文字重排)
			if W._reveal and animScale.Scale >= 0.85 then
				W._reveal = false
				Set(canvas, { Position = UDim2.new(0, 0, 0, 8) })
				canvas.Visible = true
				Spring(canvas, { Position = UDim2.new(0, 0, 0, 0) }, 4, 0.8)
			end
		end
		if W._blurPart then
			W._blurPart.Transparency = visible and 0.98 or 1
			if visible then pcall(Acrylic.Update, W._blurPart, W._blurMesh, shell) end
		end
		if openBtn and openBtn.Visible and W._openStrokeGrad then
			W._openStrokeGrad.Rotation = (W._openStrokeGrad.Rotation + dt * 90) % 360
		end
	end

	------------------------------------------------------------------
	-- 顶栏按钮
	------------------------------------------------------------------
	local closeFn = function()
		W:Dialog({
			Title = WindUI.Strings.CloseTitle,
			Content = WindUI.Strings.CloseContent,
			Icon = "alert-triangle",
			Buttons = {
				{ Title = WindUI.Strings.Cancel, Variant = "Secondary" },
				{ Title = WindUI.Strings.Close, Variant = "Primary", Callback = function() W:Destroy() end },
			},
		})
	end
	if mac then
		TopButton(buttons, "Close", "x", 1, closeFn, true, true)
		TopButton(buttons, "Minimize", "minus", 2, function() W:Close() end, false, true)
		TopButton(buttons, "Fullscreen", "maximize-2", 3, function() W:ToggleFullscreen() end, false, true)
	else
		TopButton(buttons, "Minimize", "minus", 1, function() W:Close() end)
		TopButton(buttons, "Fullscreen", "maximize-2", 2, function() W:ToggleFullscreen() end)
		TopButton(buttons, "Close", "x", 3, closeFn, true)
	end

	table.insert(W._conns, Connect(UserInputService.InputBegan, function(input)
		if W.Destroyed or not W.ToggleKey then return end
		if UserInputService:GetFocusedTextBox() then return end
		if input.KeyCode == W.ToggleKey then W:Toggle() end
	end))

	W.ConfigManager = WindUI._NewConfigManager(W)

	-- 小屏自适应缩放 + 居中
	task.defer(function()
		local vp = gui.AbsoluteSize
		if (vp.X <= 0 or vp.Y <= 0) and workspace.CurrentCamera then vp = workspace.CurrentCamera.ViewportSize end
		local w, h = size.X.Offset, size.Y.Offset
		if cfg.AutoScale ~= false and vp.X > 0 and w > 0 then
			local s = math.min(1, (vp.X - 24) / w, (vp.Y - 24) / h)
			userScale.Scale = math.max(s, 0.45)
		end
		local s = userScale.Scale
		root.Position = UDim2.new(0.5, -w * s / 2, 0.5, -h * s / 2)
		W.Position = root.Position
	end)

	if WindUI.Acrylic then W:_SetAcrylic(true) end
	ApplyTheme(true)
	W:Open()
	task.delay(1.5, function()
		if not W.Destroyed and W.ConfigManager then pcall(function() W.ConfigManager:LoadAutoLoad() end) end
	end)
	return W
end

function WindUI:ToggleAcrylic(on)
	self.Acrylic = on and true or false
	for _, W in ipairs(self.Windows) do W:_SetAcrylic(self.Acrylic) end
	ApplyTheme(false)
end

function WindUI:Destroy()
	for i = #self.Windows, 1, -1 do self.Windows[i]:Destroy() end
	for _, c in ipairs(self.Connections) do pcall(function() c:Disconnect() end) end
	if Overlay then Overlay:Destroy() end
	self.Unloaded = true
end

--------------------------------------------------------------------------
-- Tab 方法 + SubTab (meyyUI 效果)
--------------------------------------------------------------------------
function TabMethods:Select()
	self.Window:SelectTab(self)
end

function TabMethods:SetTitle(t)
	self.Title = t or ""
	local label = self.Frame:FindFirstChild("Title")
	if label then label.Text = self.Title end
	self.Window:_SetPageTitle(self)
end

function TabMethods:SetIcon(icon)
	local img = self.Frame:FindFirstChild("Icon")
	if img then img.Image = GetIcon(icon) or "" end
end

function TabMethods:Lock()
	self.Locked = true
	self._Restyle()
end

function TabMethods:Unlock()
	self.Locked = false
	self._Restyle()
end

function TabMethods:ScrollToTop()
	Spring(self.UIElements.Page, { CanvasPosition = Vector2.new(0, 0) }, 3, 1)
end

-- 子标签栏固定在内容区顶部 (不随页面滚动); 添加第一个子标签时页面整体下移让位;
-- 所有子页面共用一个容器叠放在页面最上方, 只显示当前选中的那个
function TabMethods:SubTab(a, b)
	local cfg = NormalizeArgs(a, b)
	local tab = self
	local W = tab.Window
	local page = tab.UIElements.Page
	if #tab.SubTabs == 0 then
		tab._PageY = SUBBAR
		tab._SubBar.Visible = true
		Set(page, { Position = UDim2.new(0, 0, 0, SUBBAR), Size = UDim2.new(1, 0, 1, -SUBBAR) })
		tab._SubHolder = Create("Frame", {
			Name = "SubPagesHolder",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = -50,
			Parent = page,
		})
		List(tab._SubHolder, 0)
	end

	local index = #tab.SubTabs + 1
	local subPage = Create("Frame", {
		Name = "SubPage",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = index == 1,
		LayoutOrder = index,
		Parent = tab._SubHolder,
	})
	List(subPage, 8)

	local sub = NewHost(W, tab, subPage, {
		__type = "SubTab",
		Title = cfg.Title or "Tab",
		Index = index,
		Selected = index == 1,
		Page = subPage,
	})

	local btn = Create("TextButton", {
		Name = "SubTab",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(0, cfg.Width or 96, 1, -4),
		LayoutOrder = index,
		ZIndex = 30,
		Theme = {
			BackgroundColor3 = function(t) return sub.Selected and t.Accent or t.Element end,
			BackgroundTransparency = function(t)
				if sub.Selected then return 0.15 end
				return t.ElementT
			end,
		},
		Parent = tab._SubBar,
	})
	Corner(8, btn)
	Rim(btn, "ElementStrokeT", 1.2)
	local tOff = 0
	if cfg.Icon and GetIcon(cfg.Icon) then
		IconImage(cfg.Icon, 14, {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), ZIndex = 31,
			Theme = { ImageColor3 = function(t) return sub.Selected and t.OnAccent or t.Text end },
			Parent = btn,
		})
		tOff = 18
	end
	local label = Text({
		Name = "Title",
		Text = sub.Title,
		Font = "Bold",
		TextSize = 12,
		Position = UDim2.new(0, 4 + tOff, 0, 0),
		Size = UDim2.new(1, -(8 + tOff), 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 31,
		Theme = { TextColor3 = function(t) return sub.Selected and t.OnAccent or t.Text end },
		Parent = btn,
	})
	-- 注意: 不能用 sub.Button 作字段名, 会盖住 HostMethods.Button (控件方法)
	sub.UIElements = { Button = btn, Page = subPage }

	local function restyle(s)
		Restyle(s.UIElements.Button, 3.5)
		for _, d in ipairs(s.UIElements.Button:GetDescendants()) do
			if Bindings[d] then Restyle(d, 3.5) end
		end
	end

	function sub:Select()
		for _, s in ipairs(tab.SubTabs) do
			s.Selected = s == sub
			s.Page.Visible = s == sub
			restyle(s)
		end
		tab.SelectedSubTab = sub
	end

	function sub:SetTitle(t)
		sub.Title = t or ""
		label.Text = sub.Title
	end

	function sub:Destroy()
		btn:Destroy()
		subPage:Destroy()
		local i = Find(tab.SubTabs, sub)
		if i then table.remove(tab.SubTabs, i) end
	end

	btn.MouseButton1Click:Connect(function() sub:Select() end)
	PressScale(btn)
	table.insert(tab.SubTabs, sub)
	if index == 1 then tab.SelectedSubTab = sub end
	return sub
end
TabMethods.AddSubTab = TabMethods.SubTab
TabMethods.CreateSubTab = TabMethods.SubTab

function TabMethods:SelectSubTab(i)
	local s = type(i) == "number" and self.SubTabs[i] or i
	if s then s:Select() end
end

--------------------------------------------------------------------------
-- 配置系统 (Window.ConfigManager)
--------------------------------------------------------------------------
local function Sanitize(name)
	return (tostring(name):gsub("[^%w%-_ ]", "_"))
end

local function Serialize(E)
	local t = E.__type
	if t == "Toggle" or t == "Input" or t == "Keybind" then
		return { __type = t, value = E.Value }
	elseif t == "Slider" then
		return { __type = t, value = E.Value.Default }
	elseif t == "Dropdown" then
		local v = E.Value
		if E.Multi then
			local out = {}
			for _, x in ipairs(v) do table.insert(out, ItemKey(x)) end
			v = out
		elseif v ~= nil then
			v = ItemKey(v)
		end
		return { __type = t, value = v }
	elseif t == "Colorpicker" then
		return { __type = t, value = ColorToHex(E.Value), transparency = E.Transparency }
	end
	return nil
end

local function Apply(E, entry)
	local t = E.__type
	if t == "Colorpicker" then
		local ok, c = pcall(Color3.fromHex, entry.value)
		if ok and c then E:Update(c, entry.transparency) end
	elseif t == "Dropdown" then
		E:Select(entry.value)
	elseif E.Set then
		E:Set(entry.value)
	end
end

function WindUI._NewConfigManager(W)
	local CM = { Window = W, Configs = {} }
	CM.Path = "WindUI/" .. Sanitize(W.Folder) .. "/config"
	pcall(function()
		if not isfolder("WindUI") then makefolder("WindUI") end
		if not isfolder("WindUI/" .. Sanitize(W.Folder)) then makefolder("WindUI/" .. Sanitize(W.Folder)) end
		if not isfolder(CM.Path) then makefolder(CM.Path) end
	end)

	function CM:CreateConfig(name)
		name = Sanitize(name or "default")
		if CM.Configs[name] then return CM.Configs[name] end
		local C = { Name = name, Elements = {} }
		local file = CM.Path .. "/" .. name .. ".json"
		function C:Register(flag, element) C.Elements[flag] = element end
		function C:GetData()
			local data = {}
			for flag, E in pairs(W.Flags) do data[flag] = Serialize(E) end
			for flag, E in pairs(C.Elements) do data[flag] = Serialize(E) end
			return { __version = 1, __elements = data }
		end
		function C:Save()
			local ok = pcall(function() writefile(file, HttpService:JSONEncode(C:GetData())) end)
			return ok
		end
		function C:Load()
			local ok, data = pcall(function() return HttpService:JSONDecode(readfile(file)) end)
			if not ok or type(data) ~= "table" then return false end
			for flag, entry in pairs(data.__elements or {}) do
				local E = C.Elements[flag] or W.Flags[flag]
				if E and type(entry) == "table" then pcall(Apply, E, entry) end
			end
			return true
		end
		function C:Delete()
			CM.Configs[name] = nil
			return pcall(function() delfile(file) end)
		end
		function C:SetAsCurrent() W.CurrentConfig = C end
		function C:SetAutoLoad(v)
			pcall(function() writefile(CM.Path .. "/autoload.txt", v and name or "") end)
		end
		CM.Configs[name] = C
		return C
	end
	CM.Config = CM.CreateConfig

	function CM:GetConfig(name) return CM.Configs[Sanitize(name)] end

	function CM:AllConfigs()
		local out = {}
		pcall(function()
			for _, f in ipairs(listfiles(CM.Path)) do
				local n = tostring(f):match("([^/\\]+)%.json$")
				if n then table.insert(out, n) end
			end
		end)
		table.sort(out)
		return out
	end

	function CM:DeleteConfig(name)
		return CM:CreateConfig(name):Delete()
	end

	function CM:GetAutoLoad()
		local ok, n = pcall(function() return readfile(CM.Path .. "/autoload.txt") end)
		if ok and type(n) == "string" and n ~= "" then return n end
		return nil
	end

	function CM:LoadAutoLoad()
		local n = CM:GetAutoLoad()
		if n then return CM:CreateConfig(n):Load() end
		return false
	end

	return CM
end

function WindowMethods:SetCurrentConfig(C)
	self.CurrentConfig = C
end

--------------------------------------------------------------------------
-- 内置设置页: 主题 / 透明度 / 模糊 / 缩放 / 快捷键 / 配置管理
--------------------------------------------------------------------------
function WindowMethods:CreateSettingsTab(opts)
	opts = opts or {}
	local W = self
	local CM = W.ConfigManager
	local tab = W:Tab({ Title = opts.Title or "设置", Icon = opts.Icon or "settings" })

	local look = tab:Section({ Title = "外观", Icon = "palette" })
	look:Dropdown({
		Title = "主题配色",
		Desc = "共 " .. #WindUI.ThemeOrder .. " 套, 切换时平滑过渡",
		Values = WindUI.ThemeOrder,
		Value = WindUI.CurrentThemeName,
		SearchBarEnabled = true,
		Callback = function(v) WindUI:SetTheme(v) end,
	})
	look:Slider({
		Title = "玻璃透明度",
		Value = { Min = 0, Max = 100, Default = math.floor(WindUI.Transparency * 100 + 0.5) },
		Step = 1,
		Callback = function(v) WindUI:SetTransparency(v / 100) end,
	})
	look:Toggle({
		Title = "背景模糊 (Acrylic)",
		Desc = "真实模糊游戏画面, 需要画质 ≥ 8",
		Value = WindUI.Acrylic,
		Callback = function(v) WindUI:ToggleAcrylic(v) end,
	})
	look:Slider({
		Title = "界面缩放 (%)",
		Value = { Min = 50, Max = 150, Default = math.floor(W:GetUIScale() * 100 + 0.5) },
		Step = 5,
		Callback = function(v) W:SetUIScale(v / 100) end,
	})
	look:Keybind({
		Title = "显示 / 隐藏快捷键",
		Value = W.ToggleKey and W.ToggleKey.Name or "RightShift",
		ChangedCallback = function(k)
			pcall(function() W:SetToggleKey(Enum.KeyCode[k]) end)
		end,
	})

	if CM then
		local cfgSec = tab:Section({ Title = "配置", Icon = "folder" })
		local nameInput = cfgSec:Input({ Title = "配置名", Placeholder = "default", InputIcon = "file" })
		local list = cfgSec:Dropdown({ Title = "已保存的配置", Values = CM:AllConfigs(), AllowNone = true })
		local function selected()
			local n = nameInput.Value
			if n == nil or n == "" then n = list.Value end
			return n
		end
		local function refresh() list:Refresh(CM:AllConfigs()) end
		local row1 = cfgSec:Group()
		row1:Button({ Title = "保存", Icon = "save", Callback = function()
			local n = selected()
			if not n or n == "" then
				WindUI:Notify({ Title = "配置", Content = "请先输入或选择配置名", Type = "Warning" })
				return
			end
			local ok = CM:CreateConfig(n):Save()
			refresh()
			WindUI:Notify({ Title = "配置", Content = ok and ("已保存: " .. n) or "保存失败 (执行器不支持文件读写?)", Type = ok and "Success" or "Error" })
		end })
		row1:Button({ Title = "加载", Icon = "download", Callback = function()
			local n = selected()
			if not n or n == "" then return end
			local ok = CM:CreateConfig(n):Load()
			WindUI:Notify({ Title = "配置", Content = ok and ("已加载: " .. n) or "加载失败", Type = ok and "Success" or "Error" })
		end })
		local row2 = cfgSec:Group()
		row2:Button({ Title = "删除", Icon = "trash-2", Callback = function()
			local n = selected()
			if not n or n == "" then return end
			CM:DeleteConfig(n)
			refresh()
			WindUI:Notify({ Title = "配置", Content = "已删除: " .. n })
		end })
		row2:Button({ Title = "刷新列表", Icon = "refresh-cw", Callback = refresh })
		cfgSec:Toggle({
			Title = "自动加载",
			Desc = "下次执行脚本时自动加载所选配置",
			Value = CM:GetAutoLoad() ~= nil,
			Callback = function(v)
				local n = selected()
				if n and n ~= "" then CM:CreateConfig(n):SetAutoLoad(v) end
			end,
		})
	end
	return tab
end

--------------------------------------------------------------------------
-- 主循环
--------------------------------------------------------------------------
Connect(RunService.RenderStepped, function(dt)
	StepSprings(dt)
	local wins = WindUI.Windows
	for i = #wins, 1, -1 do
		local W = wins[i]
		if W and W._Step then W:_Step(dt) end
	end
end)

return WindUI
end)()

local cfg = {
	Weapon = "Combat",
	Interval = 0.2,
	AttackInterval = 0.1,
	Height = 9,
}

local farm = { Enabled = false, Gacha = false, Config = cfg }
local controls = {}
local alive = true
local conns = {}

pcall(function()
	for _, c in ipairs(getconnections(lp.Idled)) do
		if c.Disable then c:Disable() end
	end
end)
table.insert(conns, lp.Idled:Connect(function()
	pcall(function()
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end))

local Lang = {
	Order = { "en", "zh", "es", "th", "vi" },
	Names = { en = "English", zh = "中文", es = "Español", th = "ไทย", vi = "Tiếng Việt" },
	Column = { en = 1, es = 2, th = 3, vi = 4 },
	Rows = {
		["公告"] = { "Announcement", "Anuncios", "ประกาศ", "Thông báo" },
		["刷怪"] = { "Farming", "Farmeo", "ฟาร์ม", "Cày" },
		["玩家"] = { "Player", "Jugador", "ผู้เล่น", "Người chơi" },
		["其他"] = { "Others", "Otros", "อื่น ๆ", "Khác" },
		["语言已切换并保存"] = { "Language switched and saved", "Idioma cambiado y guardado", "เปลี่ยนภาษาและบันทึกแล้ว", "Đã đổi và lưu ngôn ngữ" },
		["自动刷级"] = { "Auto Farm Level", "Farmeo de nivel automático", "ฟาร์มเลเวลอัตโนมัติ", "Tự cày cấp" },
		["选择添加的点数"] = { "Select Stats", "Elegir estadísticas", "เลือกสเตตัส", "Chọn chỉ số" },
		["自动加点"] = { "Auto Stats", "Estadísticas automáticas", "อัปสเตตัสอัตโนมัติ", "Tự cộng chỉ số" },
		["飞行"] = { "Fly", "Volar", "บิน", "Bay" },
		["飞行速度"] = { "Fly Speed", "Velocidad de vuelo", "ความเร็วบิน", "Tốc độ bay" },
		["防水伤害"] = { "No Water Damage", "Sin daño por agua", "กันดาเมจจากน้ำ", "Chống sát thương nước" },
		["自动武装色"] = { "Auto Buso", "Buso automático", "เปิด Buso อัตโนมัติ", "Tự bật Buso" },
		["自动开宝箱"] = { "Auto Chest", "Cofres automáticos", "เก็บหีบอัตโนมัติ", "Tự nhặt rương" },
		["自动Saber任务"] = { "Auto Saber Quest", "Misión Saber automática", "เควส Saber อัตโนมัติ", "Tự làm nhiệm vụ Saber" },
		["Saber 任务完成"] = { "Saber quest complete", "Misión Saber completada", "เควส Saber เสร็จแล้ว", "Đã xong nhiệm vụ Saber" },
		["商店"] = { "Shop", "Tienda", "ร้านค้า", "Cửa hàng" },
		["购买霸气"] = { "Buy Haki", "Comprar Haki", "ซื้อฮาคิ", "Mua Haki" },
		["月步 (Geppo)"] = { "Sky Jump (Geppo)", "Salto aéreo (Geppo)", "กระโดดกลางอากาศ (Geppo)", "Nhảy trên không (Geppo)" },
		["武装色 (Buso)"] = { "Buso", "Buso", "ฮาคิเกราะ (Buso)", "Haki vũ trang (Buso)" },
		["瞬步 (Flash Step)"] = { "Flash Step", "Paso rápido (Flash Step)", "ก้าวสายฟ้า (Flash Step)", "Bước nhanh (Flash Step)" },
		["格斗方式"] = { "Fighting Styles", "Estilos de pelea", "สไตล์การต่อสู้", "Võ thuật" },
		["购买成功"] = { "Purchased", "Comprado", "ซื้อสำเร็จ", "Mua thành công" },
		["已经学会了"] = { "Already learned", "Ya lo aprendiste", "เรียนรู้แล้ว", "Đã học rồi" },
		["钱不够"] = { "Not enough Beli", "No tienes suficiente Beli", "Beli ไม่พอ", "Không đủ Beli" },
		["刀剑"] = { "Swords", "Espadas", "ดาบ", "Kiếm" },
		["刷怪武器"] = { "Farm Weapon", "Arma para farmear", "อาวุธที่ใช้ฟาร์ม", "Vũ khí farm" },
		["自动购买2倍经验"] = { "Auto Buy 2x EXP", "Comprar 2x EXP automático", "ซื้อ EXP 2 เท่าอัตโนมัติ", "Tự mua 2x EXP" },
		["技能无限释放"] = { "Spam Skills", "Spam de habilidades", "ใช้สกิลไม่จำกัด", "Spam chiêu" },
		["技能武器"] = { "Skill Weapon", "Arma de habilidades", "อาวุธที่ใช้สกิล", "Vũ khí dùng chiêu" },
		["选择技能"] = { "Select Skills", "Elegir habilidades", "เลือกสกิล", "Chọn chiêu" },
		["自动黑刀 V2"] = { "Auto Dark Blade V2", "Dark Blade V2 automático", "Dark Blade V2 อัตโนมัติ", "Tự làm Dark Blade V2" },
		["黑刀 V2 已解锁"] = { "Dark Blade V2 unlocked", "Dark Blade V2 desbloqueada", "ปลดล็อก Dark Blade V2 แล้ว", "Đã mở Dark Blade V2" },
		["你还没有黑刀"] = { "You don't own Dark Blade", "No tienes Dark Blade", "คุณยังไม่มี Dark Blade", "Bạn chưa có Dark Blade" },
		["选择 Boss"] = { "Select Boss", "Elegir jefe", "เลือกบอส", "Chọn Boss" },
		["刷选定的 Boss"] = { "Farm Selected Boss", "Farmear jefe elegido", "ฟาร์มบอสที่เลือก", "Farm Boss đã chọn" },
		["刷所有已刷新的 Boss"] = { "Farm All Spawned Bosses", "Farmear todos los jefes", "ฟาร์มบอสทั้งหมดที่เกิด", "Farm tất cả Boss đã xuất hiện" },
		["自动捡果实"] = { "Auto Collect Fruits", "Recoger frutas", "เก็บผลไม้อัตโนมัติ", "Tự nhặt trái" },
		["自动存果实"] = { "Auto Store Fruits", "Guardar frutas", "เก็บผลไม้เข้าคลัง", "Tự cất trái" },
		["果实已存入"] = { "Fruit stored", "Fruta guardada", "เก็บผลไม้แล้ว", "Đã cất trái" },
		["自动见闻色"] = { "Auto Observation (Ken)", "Ken automático", "เปิด Ken อัตโนมัติ", "Tự bật Ken" },
		["见闻色 (Ken)"] = { "Observation (Ken)", "Observación (Ken)", "ฮาคิสังเกต (Ken)", "Haki quan sát (Ken)" },
		["需要先完成 Saber 任务"] = { "Finish the Saber quest first", "Completa la misión de Saber primero", "ทำเควส Saber ก่อน", "Hãy làm nhiệm vụ Saber trước" },
		["配件"] = { "Accessories", "Accesorios", "เครื่องประดับ", "Phụ kiện" },
		["2倍经验 (50 candy)"] = { "2x EXP (50 Candy)", "2x EXP (50 Candy)", "EXP 2 เท่า (50 Candy)", "2x EXP (50 Candy)" },
		["2倍经验已开启"] = { "2x EXP activated", "2x EXP activado", "เปิด EXP 2 เท่าแล้ว", "Đã bật 2x EXP" },
		["2倍经验已经在生效"] = { "2x EXP already active", "2x EXP ya activo", "EXP 2 เท่าทำงานอยู่แล้ว", "2x EXP đang hoạt động" },
		["candy 不够"] = { "Not enough Candy", "No tienes suficientes Candy", "Candy ไม่พอ", "Không đủ Candy" },
		["需要 300 剑术"] = { "Requires 300 Sword stat", "Requiere 300 de Espada", "ต้องมีดาบ 300", "Cần 300 điểm Kiếm" },
		["已有的刀"] = { "Owned Swords", "Espadas tuyas", "ดาบที่มี", "Kiếm đã có" },
		["已有的枪"] = { "Owned Guns", "Armas tuyas", "ปืนที่มี", "Súng đã có" },
		["装备已有的刀枪"] = { "Equip Owned Weapons", "Equipar armas", "สวมอาวุธที่มี", "Trang bị vũ khí đã có" },
		["装备刀"] = { "Equip Sword", "Equipar espada", "สวมดาบ", "Trang bị kiếm" },
		["装备枪"] = { "Equip Gun", "Equipar arma", "สวมปืน", "Trang bị súng" },
		["装备失败"] = { "Equip failed", "No se pudo equipar", "สวมไม่สำเร็จ", "Trang bị thất bại" },
		["刷新"] = { "Refresh", "Actualizar", "รีเฟรช", "Làm mới" },
		["传送"] = { "Teleport", "Teletransporte", "วาร์ป", "Dịch chuyển" },
		["岛屿"] = { "Island", "Isla", "เกาะ", "Đảo" },
		["传送到岛屿"] = { "Teleport to Island", "Ir a la isla", "วาร์ปไปเกาะ", "Dịch chuyển tới đảo" },
		["传送到 NPC"] = { "Teleport to NPC", "Ir al NPC", "วาร์ปไป NPC", "Dịch chuyển tới NPC" },
		["传送到玩家"] = { "Teleport to Player", "Ir al jugador", "วาร์ปไปผู้เล่น", "Dịch chuyển tới người chơi" },
		["自定义移速"] = { "Custom WalkSpeed", "Velocidad personalizada", "ปรับความเร็วเดิน", "Tùy chỉnh tốc độ" },
		["移速"] = { "WalkSpeed", "Velocidad", "ความเร็วเดิน", "Tốc độ" },
		["自定义跳跃"] = { "Custom JumpPower", "Salto personalizado", "ปรับแรงกระโดด", "Tùy chỉnh nhảy" },
		["跳跃力"] = { "JumpPower", "Fuerza de salto", "แรงกระโดด", "Lực nhảy" },
		["穿墙"] = { "Noclip", "Atravesar paredes", "ทะลุกำแพง", "Xuyên tường" },
		["水上行走"] = { "Walk on Water", "Caminar sobre el agua", "เดินบนน้ำ", "Đi trên nước" },
		["换服"] = { "Server", "Servidor", "เซิร์ฟเวอร์", "Máy chủ" },
		["重新加入"] = { "Rejoin", "Volver a entrar", "เข้าใหม่", "Vào lại" },
		["随机换服"] = { "Server Hop", "Cambiar servidor", "ย้ายเซิร์ฟ", "Đổi máy chủ" },
		["换到人少的服"] = { "Hop to Low-Player Server", "Servidor con pocos jugadores", "ย้ายไปเซิร์ฟคนน้อย", "Đổi sang máy chủ ít người" },
		["正在找服务器"] = { "Finding a server...", "Buscando servidor...", "กำลังหาเซิร์ฟ...", "Đang tìm máy chủ..." },
		["没找到服务器"] = { "No server found", "No se encontró servidor", "ไม่พบเซิร์ฟ", "Không tìm thấy máy chủ" },
		["枪"] = { "Guns", "Armas de fuego", "ปืน", "Súng" },
		["已经拥有"] = { "Already owned", "Ya lo tienes", "มีอยู่แล้ว", "Đã sở hữu" },
		["已经在用了"] = { "Already in use", "Ya está en uso", "ใช้อยู่แล้ว", "Đang dùng rồi" },
		["已换上"] = { "Equipped", "Equipado", "สวมใส่แล้ว", "Đã trang bị" },
		["执行失败"] = { "Failed", "Falló", "ล้มเหลว", "Thất bại" },
		["近战"] = { "Melee", "Lucha", "หมัด", "Cận chiến" },
		["防御"] = { "Defense", "Defensa", "ป้องกัน", "Phòng thủ" },
		["剑术"] = { "Sword", "Espada", "ดาบ", "Kiếm" },
		["枪械"] = { "Gun", "Pistola", "ปืน", "Súng" },
		["恶魔果实"] = { "Blox Fruit", "Fruta Blox", "ผลปีศาจ", "Trái Blox" },
		["自动用candy抽果"] = { "Auto Random Fruit (Candy)", "Fruta aleatoria automática (Candy)", "สุ่มผลไม้อัตโนมัติ (Candy)", "Tự quay trái (Candy)" },
		["用candy抽果失败, 已停止"] = {
			"Candy fruit roll failed, stopped",
			"Falló la tirada con Candy, detenido",
			"สุ่มผลไม้ด้วย Candy ไม่สำเร็จ หยุดแล้ว",
			"Quay trái bằng Candy thất bại, đã dừng",
		},
		["自动抽果"] = { "Auto Random Fruit", "Fruta aleatoria automática", "สุ่มผลไม้อัตโนมัติ", "Tự quay trái" },
		["抽到果实了"] = { "Got a random fruit", "Obtuviste una fruta aleatoria", "ได้ผลไม้สุ่มแล้ว", "Đã nhận trái ngẫu nhiên" },
		["自动赏金"] = { "Auto Bounty", "Recompensa automática", "ล่าค่าหัวอัตโนมัติ", "Săn tiền thưởng tự động" },
		["等级下限"] = { "Min Level", "Nivel mínimo", "เลเวลขั้นต่ำ", "Cấp tối thiểu" },
		["等级上限"] = { "Max Level", "Nivel máximo", "เลเวลสูงสุด", "Cấp tối đa" },
		["最大等级差"] = { "Max Level Diff (0=off)", "Diferencia máx. de nivel (0=off)", "ส่วนต่างเลเวลสูงสุด (0=ปิด)", "Chênh lệch cấp tối đa (0=tắt)" },
		["赏金武器"] = { "Bounty Weapon", "Arma de recompensa", "อาวุธล่าค่าหัว", "Vũ khí săn thưởng" },
		["技能按键"] = { "Skill Keys", "Teclas de habilidad", "ปุ่มสกิล", "Phím kỹ năng" },
		["近战技能按键"] = { "Melee Skill Keys", "Teclas de puño", "ปุ่มสกิลหมัด", "Phím chiêu cận chiến" },
		["剑术技能按键"] = { "Sword Skill Keys", "Teclas de espada", "ปุ่มสกิลดาบ", "Phím chiêu kiếm" },
		["恶魔果实技能按键"] = { "Fruit Skill Keys", "Teclas de fruta", "ปุ่มสกิลผลไม้", "Phím chiêu trái" },
		["枪械技能按键"] = { "Gun Skill Keys", "Teclas de pistola", "ปุ่มสกิลปืน", "Phím chiêu súng" },
		["仅 PvP 目标"] = { "PvP Targets Only", "Solo objetivos PvP", "เป้าหมายที่เปิด PvP เท่านั้น", "Chỉ mục tiêu PvP" },
		["自动跳过打不了的人"] = { "Skip Unhittable Players", "Saltar jugadores inatacables", "ข้ามคนที่ตีไม่ได้อัตโนมัติ", "Tự bỏ qua người không đánh được" },
		["调试 PvP 检测"] = { "Debug PvP Check", "Depurar PvP", "ตรวจสถานะ PvP (debug)", "Kiểm tra PvP (debug)" },
		["瞬移距离"] = { "Warp Distance", "Distancia de teletransporte", "ระยะวาป", "Khoảng cách dịch chuyển" },
		["低血量逃跑 (%)"] = { "Flee HP (%)", "Huir con vida (%)", "หนีเมื่อเลือดต่ำ (%)", "Chạy khi máu thấp (%)" },
		["被反击时逃跑"] = { "Flee when hit back", "Huir al recibir daño", "หนีเมื่อโดนสวน", "Chạy khi bị đánh trả" },
		["无目标等待(秒)"] = { "No-target wait (s)", "Espera sin objetivo (s)", "รอเมื่อไม่มีเป้า (วิ)", "Chờ khi không có mục tiêu (giây)" },
		["无目标自动换服"] = { "Auto Server Hop", "Cambio de servidor automático", "เปลี่ยนเซิร์ฟเมื่อไม่มีเป้า", "Tự đổi máy chủ khi hết mục tiêu" },
		["立即换服"] = { "Hop Now", "Cambiar ahora", "เปลี่ยนเซิร์ฟเดี๋ยวนี้", "Đổi máy chủ ngay" },
		["NoCooldown"] = { "NoCooldown", "NoCooldown", "ไม่มีคูลดาวน์", "NoCooldown" },
		["技能间隔(秒)"] = { "Skill rate (s)", "Intervalo de habilidad (s)", "ยิงสกิลทุก (วิ)", "Nhịp chiêu (giây)" },
		["没有目标，换服中"] = { "No target, hopping server", "Sin objetivo, cambiando de servidor", "ไม่มีเป้า กำลังเปลี่ยนเซิร์ฟ", "Không có mục tiêu, đang đổi máy chủ" },
		["没有可用的武器"] = { "No weapon available", "No hay arma disponible", "ไม่มีอาวุธให้ใช้", "Không có vũ khí" },
		["自动锁敌"] = { "Aimbot", "Aimbot", "ออโต้เล็ง", "Tự ngắm" },
		["目标方式"] = { "Target Mode", "Modo de objetivo", "โหมดเป้า", "Kiểu mục tiêu" },
		["最近"] = { "Nearest", "Más cercano", "ใกล้สุด", "Gần nhất" },
		["血量最低"] = { "Lowest HP", "Menor vida", "เลือดน้อยสุด", "Máu thấp nhất" },
		["手动选择"] = { "Manual", "Manual", "เลือกเอง", "Thủ công" },
		["目标玩家"] = { "Target Player", "Jugador objetivo", "ผู้เล่นเป้า", "Người chơi mục tiêu" },
		["锁敌范围"] = { "Lock Range", "Alcance de bloqueo", "ระยะล็อกเป้า", "Tầm khóa" },
		["追踪目标"] = { "Chase Target", "Perseguir objetivo", "วิ่งตามเป้า", "Bám mục tiêu" },
		["绕背(防被打)"] = { "Teleport Behind", "Ir por detrás", "วาปไปด้านหลัง", "Dịch sau lưng" },
		["追踪距离"] = { "Chase Distance", "Distancia de persecución", "ระยะวิ่งตาม", "Khoảng cách bám" },
		["朝向目标"] = { "Face Target", "Mirar al objetivo", "หันไปทางเป้า", "Quay về mục tiêu" },
		["镜头锁定"] = { "Lock Camera", "Bloquear cámara", "ล็อกกล้อง", "Khóa camera" },
		["武器类型"] = { "Weapon Types", "Tipos de arma", "ประเภทอาวุธ", "Loại vũ khí" },
		["换武器"] = { "Swap Weapon", "Cambiar arma", "เปลี่ยนอาวุธ", "Đổi vũ khí" },
		["换武器间隔"] = { "Swap Interval (s)", "Intervalo de cambio (s)", "เปลี่ยนอาวุธทุก (วิ)", "Nhịp đổi vũ khí (giây)" },
		["轮换技能按键"] = { "Rotate Skill Keys", "Rotar teclas de skill", "วนปุ่มสกิล", "Xoay phím chiêu" },
		["连续释放技能 M1"] = { "Spam Skills + M1", "Spam de habilidades + M1", "ยิงสกิล + M1 ต่อเนื่อง", "Spam chiêu + M1" },
		["自动保存设置"] = { "Auto-save Settings", "Guardar ajustes automáticamente", "บันทึกการตั้งค่าอัตโนมัติ", "Tự lưu cài đặt" },
		["自动运行脚本"] = { "Auto Run Script", "Ejecutar script automáticamente", "รันสคริปต์อัตโนมัติ", "Tự chạy script" },
		["保存设置"] = { "Save Settings", "Guardar ajustes", "บันทึกการตั้งค่า", "Lưu cài đặt" },
		["设置已保存"] = { "Settings saved", "Ajustes guardados", "บันทึกการตั้งค่าแล้ว", "Đã lưu cài đặt" },
		["保存失败"] = { "Save failed", "Error al guardar", "บันทึกไม่สำเร็จ", "Lưu thất bại" },
		["自动选择阵营"] = { "Auto Pick Faction", "Elegir facción automáticamente", "เลือกฝ่ายอัตโนมัติ", "Tự chọn phe" },
		["选择阵营"] = { "Choose Faction", "Elegir facción", "เลือกฝ่าย", "Chọn phe" },
		["海盗"] = { "Pirate", "Pirata", "โจรสลัด", "Hải tặc" },
		["海军"] = { "Marine", "Marina", "ทหารเรือ", "Hải quân" },
		["立即选择阵营"] = { "Choose Faction Now", "Elegir facción ahora", "เลือกฝ่ายตอนนี้", "Chọn phe ngay" },
		["调试阵营"] = { "Debug Faction", "Depurar facción", "ตรวจฝ่าย (debug)", "Kiểm tra phe (debug)" },
		["见闻色按键"] = { "Ken Key", "Tecla Ken", "ปุ่ม Ken (E)", "Phím Ken" },
		["武装色按键"] = { "Buso Key", "Tecla Buso", "ปุ่ม Buso (J)", "Phím Buso" },
		["霸气"] = { "Haki", "Haki", "ฮาคิ", "Haki" },
		["立即开启见闻色"] = { "Turn On Ken Now", "Activar Ken ahora", "เปิด Ken ทันที", "Bật Ken ngay" },
		["立即开启武装色"] = { "Turn On Buso Now", "Activar Buso ahora", "เปิด Buso ทันที", "Bật Buso ngay" },
		["已尝试选择阵营"] = { "Tried to pick faction", "Se intentó elegir facción", "ลองเลือกฝ่ายแล้ว", "Đã thử chọn phe" },
		["没找到阵营按钮"] = { "No faction button found", "No se encontró el botón de facción", "ไม่พบปุ่มเลือกฝ่าย", "Không thấy nút chọn phe" },
		["已打印阵营调试信息到控制台"] = { "Faction debug printed to console", "Depuración de facción impresa en consola", "พิมพ์ข้อมูลฝ่ายไปที่คอนโซลแล้ว", "Đã in debug phe ra console" },
		["定时换服(秒)"] = { "Timed Server Hop (s)", "Cambio de servidor (s)", "ย้ายเซิร์ฟอัตโนมัติทุก (วิ)", "Đổi server định kỳ (giây)" },
		["定时换服中"] = { "Timed server hop...", "Cambiando de servidor...", "ถึงเวลาย้ายเซิร์ฟ", "Đang đổi server..." },
		["跳过打不了的人"] = { "Skip unhittable player", "Saltar jugador inatacable", "ข้ามเป้าที่ตีไม่ได้", "Bỏ qua người không đánh được" },
	},
}

function Lang.Read()
	local code = env.ChinrakLanguage
	if type(code) ~= "string" then
		local ok, raw = pcall(function() return readfile("ChinrakHub/language.txt") end)
		code = ok and type(raw) == "string" and raw:match("^%s*(%a+)%s*$") or nil
	end
	if code and Lang.Names[code] then return code end
end

function Lang.Save(code)
	Lang.Code = code
	env.ChinrakLanguage = code
	pcall(function()
		if makefolder and isfolder and not isfolder("ChinrakHub") then makefolder("ChinrakHub") end
		writefile("ChinrakHub/language.txt", code)
	end)
end

function Lang.Labels()
	local out = {}
	for i, code in ipairs(Lang.Order) do out[i] = Lang.Names[code] end
	return out
end

function Lang.CodeOf(label)
	for code, name in pairs(Lang.Names) do
		if name == label then return code end
	end
end

Lang.Code = Lang.Read() or "zh"

local function T(text)
	local column = Lang.Column[Lang.Code]
	local row = column and Lang.Rows[text]
	return row and row[column] or text
end

local function notify(msg)
	pcall(function()
		WindUI:Notify({ Title = "Chinrak Hub", Content = T(msg), Type = "Info", Duration = 3 })
	end)
end

local CANDY_COST = 100
local gachaRunning = false
local function gachaLoop()
	gachaRunning = true
	local TE = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TestingEvent")
	while farm.Gacha and alive do
		local ok, have = pcall(function() return TE:InvokeServer("CandyFruit", "Check") end)
		if not ok or type(have) ~= "number" then task.wait(5) continue end
		if have < CANDY_COST then task.wait(10) continue end
		local ok2, res = pcall(function() return TE:InvokeServer("CandyFruit", "Buy", 1, 1) end)
		if not ok2 or res ~= 1 then break end
		task.wait(1)
	end
	gachaRunning = false
	if farm.Gacha and alive then
		farm.Gacha = false
		notify("用candy抽果失败, 已停止")
		if controls.Gacha then pcall(function() controls.Gacha:Set(false) end) end
	end
end

function farm.SetGacha(on)
	farm.Gacha = on
	if on and not gachaRunning then task.spawn(gachaLoop) end
end

farm.RandomFruit = false
local randomRunning = false
local function randomFruitLoop()
	randomRunning = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BFRandom")
	while farm.RandomFruit and alive do
		local ok, res = pcall(function() return remote:InvokeServer("Buy") end)
		local status = ok and type(res) == "table" and res.Status
		if status == "Success" then
			notify("抽到果实了")
			task.wait(5)
		elseif status == "NoMoney" then
			task.wait(30)
		else
			task.wait(60)
		end
	end
	randomRunning = false
end

function farm.SetRandomFruit(on)
	farm.RandomFruit = on
	if on and not randomRunning then task.spawn(randomFruitLoop) end
end

local STAT_MAX = 750
local StatMap = { ["近战"] = "Melee", ["防御"] = "Defense", ["剑术"] = "Sword", ["枪械"] = "Gun", ["恶魔果实"] = "Blox Fruit" }
farm.AutoStat = false
farm.StatPoints = { "近战" }

local function tickAutoStat()
	local pts = lp:FindFirstChild("AvailablePoints")
	local points = pts and math.floor(pts.Value) or 0
	if points <= 0 then return end
	local stats = {}
	for _, name in ipairs(farm.StatPoints) do
		local stat = StatMap[name]
		local cur = stat and lp:FindFirstChild(stat)
		if cur and cur.Value < STAT_MAX then stats[#stats + 1] = { stat, STAT_MAX - cur.Value } end
	end
	if #stats == 0 then return end
	local per = math.floor(points / #stats)
	local rest = points - per * #stats
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RequestAddStat")
	for i, s in ipairs(stats) do
		local amount = math.min(per + (i <= rest and 1 or 0), s[2])
		if amount > 0 then
			remote:FireServer(s[1], amount)
			task.wait(0.1)
		end
	end
end

task.spawn(function()
	while alive do
		if farm.AutoStat then pcall(tickAutoStat) end
		task.wait(1)
	end
end)

local target, waitPos
local quest, lastAccept = nil, 0

local function parts()
	local c = lp.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart")
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if hrp and hum and hum.Health > 0 then return c, hrp, hum end
end

local function mobRoot(mob)
	if not mob or not mob.Parent then return end
	local h = mob:FindFirstChildOfClass("Humanoid")
	local r = mob:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r end
end

local function nearest(from, name)
	local best, bestDist
	local folder = workspace:FindFirstChild("Enemies")
	if not folder then return end
	local set = type(name) == "table" and name
	for _, mob in ipairs(folder:GetChildren()) do
		local r = (set and set[mob.Name] or mob.Name == name) and mobRoot(mob)
		if r then
			local d = (r.Position - from).Magnitude
			if not bestDist or d < bestDist then
				best, bestDist = mob, d
			end
		end
	end
	return best
end

local function spawnPos(name, from)
	local origin = workspace:FindFirstChild("_WorldOrigin")
	local folder = origin and origin:FindFirstChild("EnemySpawns")
	if not folder then return end
	local best, bestDist
	for _, p in ipairs(folder:GetChildren()) do
		if p:IsA("BasePart") and p.Name:gsub("%s*%[.*", "") == name then
			local d = (p.Position - from).Magnitude
			if not bestDist or d < bestDist then
				best, bestDist = p.Position, d
			end
		end
	end
	return best, bestDist
end

local function activeMob()
	local main = lp.PlayerGui:FindFirstChild("Main")
	local frame = main and main:FindFirstChild("Quest")
	if not (frame and frame.Visible) then return end
	local text = frame.Container.QuestTitle.Title.Text
	local body, need = text:match("^Defeat (.-) %(%d+/(%d+)%)")
	if not body then return "" end
	body = body:gsub("^%d+ ", "")
	if tonumber(need) > 1 then body = body:gsub("s$", "") end
	return body
end

local questData
local rejected = {}
local function pickQuest(from)
	if not questData then
		local modules = ReplicatedStorage:FindFirstChild("Modules")
		local mod = modules and modules:FindFirstChild("Quests")
		local ok, data = pcall(require, mod)
		questData = ok and type(data) == "table" and data or require(ReplicatedStorage:WaitForChild("QuestData"))
	end
	local level = lp:FindFirstChild("Level")
	if not level then return end
	local current = activeMob()
	local best, bestReq, bestDist = nil, -1, math.huge
	for tableName, list in pairs(questData) do
		for number, q in ipairs(type(list) == "table" and list or {}) do
			local mob, count = next(type(q) == "table" and type(q.Task) == "table" and q.Task or {})
			count = tonumber(count) or 0
			local banned = rejected[tableName .. number]
			if banned and os.clock() - banned > 300 then rejected[tableName .. number], banned = nil, nil end
			local req = tonumber(q.LevelReq) or math.huge
			if mob and not banned and mob ~= "SpecificPlayer" and count > 1 and count < 20 and req <= level.Value and req >= bestReq then
				local _, dist = spawnPos(mob, from)
				dist = dist and (mob == current and -1 or dist)
				if dist and (req > bestReq or dist < bestDist) then
					best = { Table = tableName, Number = number, Mob = mob }
					bestReq, bestDist = req, dist
				end
			end
		end
	end
	return best
end

local function syncQuest(from)
	quest = pickQuest(from)
	if not quest then return end
	if activeMob() == quest.Mob then return true end
	if os.clock() - lastAccept < 2 then return end
	lastAccept = os.clock()
	local res = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("QuestRequest")
		:InvokeServer("StartQuest", { Number = quest.Number, Table = quest.Table })
	if res ~= "Accepted" and res ~= true then
		rejected[quest.Table .. quest.Number] = os.clock()
		lastAccept = 0
	end
end

local attackInfo = setmetatable({}, { __mode = "k" })
local function watchConfig(tool)
	local info = attackInfo[tool]
	if info then
		if info.Name and not info.Ready and os.clock() - info.Asked > 2 then
			info.Asked = os.clock()
			pcall(info.Remote.FireServer, info.Remote, "RequestConfig")
		end
		return info
	end
	local old = tool:FindFirstChild("M1Remote")
	if old then
		info = { Remote = old, Max = 4 }
		local ev = tool:FindFirstChild("M1Config")
		if ev then
			table.insert(conns, ev.OnClientEvent:Connect(function(data)
				local n = type(data) == "table" and type(data.Animations) == "table" and #data.Animations
				if n and n > 0 then info.Max = n end
			end))
		end
	else
		local re = tool:FindFirstChild("RemoteEvent")
		if not re then return end
		info = { Remote = re, Name = tool.ToolTip == "Sword" and "SM1" or "CM1", Max = 3, Asked = os.clock() }
		table.insert(conns, re.OnClientEvent:Connect(function(kind, data)
			if kind ~= "Config" or type(data) ~= "table" then return end
			if type(data.Animations) == "table" and #data.Animations > 0 then info.Max = #data.Animations end
			if type(data.M1Name) == "string" then info.Name = data.M1Name end
			info.Ready = true
		end))
		pcall(re.FireServer, re, "RequestConfig")
	end
	attackInfo[tool] = info
	return info
end

local forceMob

local BOSSES = {
	"The Gorilla King", "Bobby", "The Saw", "Yeti", "Mob Leader", "Vice Admiral", "Saber Expert",
	"Warden", "Chief Warden", "Swan", "Magma Admiral", "Fishman Lord", "Wysper", "Thunder God",
	"Cyborg", "Ice Admiral", "Greybeard",
}
local bossSet = {}
for _, n in ipairs(BOSSES) do bossSet[n] = true end
farm.Boss, farm.AllBosses, farm.BossName = false, false, BOSSES[1]

local function bossMob(from)
	if farm.AllBosses then
		local mob = nearest(from, bossSet)
		if mob then return mob.Name end
	end
	if farm.Boss then return farm.BossName end
end

local function farming()
	return farm.Enabled or forceMob or farm.Boss or farm.AllBosses
end

local function holdGoal()
	if not farming() then return end
	local r = mobRoot(target)
	return r and r.Position or waitPos
end

local noclipped = {}
local function restoreCollide()
	for p in pairs(noclipped) do p.CanCollide = true end
	table.clear(noclipped)
end

table.insert(conns, RunService.Stepped:Connect(function()
	local c = parts()
	if not (c and (holdGoal() or farm.Noclip)) then
		restoreCollide()
		return
	end
	for _, p in ipairs(c:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			noclipped[p] = true
			p.CanCollide = false
		end
	end
end))

local FACE_DOWN = CFrame.Angles(-math.pi / 2, 0, 0)
local rotateOff
local function release()
	if not rotateOff then return end
	if rotateOff.Parent then
		rotateOff.AutoRotate = true
		local hrp = rotateOff.Parent:FindFirstChild("HumanoidRootPart")
		if hrp then
			local flat = hrp.CFrame.UpVector * Vector3.new(1, 0, 1)
			if flat.Magnitude < 0.1 then flat = hrp.CFrame.LookVector * Vector3.new(1, 0, 1) end
			if flat.Magnitude < 0.1 then flat = Vector3.new(0, 0, -1) end
			hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
		end
	end
	rotateOff = nil
end

table.insert(conns, RunService.Heartbeat:Connect(function()
	local _, hrp, hum = parts()
	local goal = holdGoal()
	if hrp and goal then
		if hum.AutoRotate then hum.AutoRotate, rotateOff = false, hum end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(goal + Vector3.new(0, cfg.Height, 0)) * FACE_DOWN
	else
		release()
	end
end))

function farm.SetEnabled(on)
	farm.Enabled = on
	if on and farm.Aimbot and farm.Aimbot.On then farm.SetAimbot(false) end
	target, waitPos = nil, nil
end

farm.Fly = false
farm.FlySpeed = 500

local fly = {}

local function flyControls()
	if fly.controls == nil then
		local ok, c = pcall(function()
			return require(lp.PlayerScripts:WaitForChild("PlayerModule")):GetControls()
		end)
		fly.controls = ok and c or false
	end
	return fly.controls
end

local function flyStop()
	if fly.att then pcall(function() fly.att:Destroy() end) end
	fly.att, fly.vel, fly.orient = nil, nil, nil
	if fly.hum and fly.hum.Parent then pcall(function() fly.hum.PlatformStand = false end) end
	fly.hum = nil
	for _, track in ipairs(fly.tracks or {}) do pcall(function() track:AdjustSpeed(1) end) end
	fly.tracks = nil
	if fly.animate then pcall(function() fly.animate.Disabled = false end) end
	fly.animate = nil
end

local function flySetup(c, hrp, hum)
	flyStop()
	fly.animate = c:FindFirstChild("Animate")
	if fly.animate then fly.animate.Disabled = true end
	fly.tracks = {}
	for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
		track:AdjustSpeed(0)
		fly.tracks[#fly.tracks + 1] = track
	end
	hum.PlatformStand = true
	fly.hum = hum
	local att = Instance.new("Attachment")
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.MaxForce = 9e9
	lv.VectorVelocity = Vector3.zero
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.Parent = att
	local ao = Instance.new("AlignOrientation")
	ao.MaxTorque = 9e9
	ao.Responsiveness = 200
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.Parent = att
	fly.att, fly.vel, fly.orient = att, lv, ao
end

table.insert(conns, RunService.RenderStepped:Connect(function()
	local c, hrp, hum = parts()
	local cam = workspace.CurrentCamera
	if not (farm.Fly and c and cam) or holdGoal() then
		if fly.att then flyStop() end
		return
	end
	if not (fly.att and fly.att.Parent == hrp and fly.hum == hum) then flySetup(c, hrp, hum) end
	local dir = Vector3.zero
	local controls = flyControls()
	if controls then
		local ok, move = pcall(function() return controls:GetMoveVector() end)
		if ok and move and move.Magnitude > 0 then
			local raw = cam.CFrame.LookVector * -move.Z + cam.CFrame.RightVector * move.X
			if raw.Magnitude > 0.001 then dir = raw.Unit end
		end
	end
	local v = dir * math.clamp(tonumber(farm.FlySpeed) or 500, 500, 2000)
	fly.vel.VectorVelocity = v
	hrp.AssemblyLinearVelocity = v
	fly.orient.CFrame = cam.CFrame
end))

function farm.SetFly(on)
	farm.Fly = on
	if not on then flyStop() end
end

local SHOP_MSG = {
	Success = "购买成功",
	Already = "已经学会了",
	NoMoney = "钱不够",
	Equipped = "已经在用了",
	EquippedAgain = "已换上",
}

local function shopNotify(res)
	local status = type(res) == "table" and res.Status
	notify(SHOP_MSG[status] or "执行失败")
end

function farm.BuyAbility(name)
	local ok, res = pcall(function()
		return ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AbilityTeacherRequest"):InvokeServer("Buy", name)
	end)
	shopNotify(ok and res)
	return ok and res
end

function farm.BuyStyle(name)
	local ok, res = pcall(function()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("FightStyleRequest")
		local info = remote:InvokeServer("Info", name)
		if type(info) == "table" and info.Equipped then return { Status = "Equipped" } end
		if type(info) == "table" and info.Owned then return remote:InvokeServer("Equip", name) end
		return remote:InvokeServer("Buy", name)
	end)
	shopNotify(ok and res)
	return ok and res
end

local SWORDS = {
	{ "Katana", 1000 }, { "Cutlass", 1000 }, { "Dual Katana", 12000 },
	{ "Iron Mace", 25000 }, { "Triple Katana", 60000 }, { "Pipe", 100000 },
	{ "Dual-Headed Blade", 400000 }, { "Soul Cane", 750000 }, { "Bisento", 1000000 },
}
local GUNS = {
	{ "Slingshot", 5000 }, { "Musket", 8000 }, { "Flintlock", 10500 },
	{ "Refined Slingshot", 30000 }, { "Refined Flintlock", 65000 }, { "Cannon", 100000 },
}

local function money(n)
	return "$" .. tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

function farm.BuyWeapon(remoteName, name)
	local ok, res = pcall(function()
		return ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(remoteName):InvokeServer("Buy", name)
	end)
	local status = ok and type(res) == "table" and res.Status
	if status == "Already" then notify("已经拥有") else shopNotify(ok and res) end
	return ok and res
end

farm.AutoBuso = false
task.spawn(function()
	while alive do
		if farm.AutoBuso and parts() and farm.EnsureHaki then pcall(farm.EnsureHaki, "Buso") end
		task.wait(0.4)
	end
end)

farm.AutoChest = false
local CHEST_ORDER = { "Chest3", "Chest2", "Chest1" }

local function pickChest(from)
	local folder = workspace:FindFirstChild("Chests")
	if not folder then return end
	for _, name in ipairs(CHEST_ORDER) do
		local best, bestDist
		for _, c in ipairs(folder:GetChildren()) do
			if c.Name == name and c:IsA("BasePart") then
				local d = (c.Position - from).Magnitude
				if not bestDist or d < bestDist then best, bestDist = c, d end
			end
		end
		if best then return best end
	end
end

task.spawn(function()
	while alive do
		if farm.AutoChest and firetouchinterest then
			local _, hrp = parts()
			local chest = hrp and pickChest(hrp.Position)
			if chest then
				pcall(function()
					firetouchinterest(hrp, chest, 0)
					firetouchinterest(hrp, chest, 1)
				end)
			end
		end
		task.wait(0.1)
	end
end)

farm.NoWater = false
local waterHook

function farm.SetNoWater(on)
	farm.NoWater = on
	if not on or waterHook or not hookmetamethod then return end
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ServerDataSSS")
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if farm.NoWater and self == remote and getnamecallmethod() == "FireServer" then return end
		return old(self, ...)
	end))
	waterHook = old
end

task.spawn(function()
	while alive do
		task.wait(cfg.Interval)
		if not (alive and farming()) then continue end
		local c, hrp = parts()
		if not c then target, waitPos = nil, nil continue end

		local mobName = forceMob or bossMob(hrp.Position)
		if not mobName then
			if not farm.Enabled then target, waitPos = nil, nil continue end
			local ok, active = pcall(syncQuest, hrp.Position)
			if not ok then warn("[自动刷级] 接任务失败: " .. tostring(active)) end
			if not (ok and active) then target, waitPos = nil, nil continue end
			mobName = quest.Mob
		end
		if not mobRoot(target) or target.Name ~= mobName then
			target = nearest(hrp.Position, mobName)
		end
		waitPos = not target and spawnPos(mobName, hrp.Position) or nil
	end
end)

farm.WeaponType = "近战"
local WEAPON_TIP = { ["近战"] = "Melee", ["剑术"] = "Sword", ["恶魔果实"] = "Blox Fruit", ["枪械"] = "Gun" }

farm.SkillSpam, farm.SpamWeapon, farm.SpamKeys = false, "近战", { "Z", "X", "C" }

local function findFarmTool(c, kind)
	kind = kind or farm.WeaponType
	if kind == "近战" then
		local style = lp:FindFirstChild("PlayerData") and lp.PlayerData:FindFirstChild("FightStyle")
		local name = style and style.Value ~= "" and style.Value or cfg.Weapon
		return c:FindFirstChild(name), lp.Backpack:FindFirstChild(name)
	end
	local tip = WEAPON_TIP[kind]
	local function match(t)
		return t:IsA("Tool") and t.ToolTip == tip and not t:GetAttribute("FruitId") and not t.Name:find(" Fruit$")
	end
	for _, t in ipairs(c:GetChildren()) do
		if match(t) then return t end
	end
	for _, t in ipairs(lp.Backpack:GetChildren()) do
		if match(t) then return nil, t end
	end
end

local skillReady = setmetatable({}, { __mode = "k" })
local function castFruitSkill(c, hrp, tool, aim)
	local okS, setup = pcall(require, tool:FindFirstChild("SkillSetup"))
	local skills = okS and type(setup) == "table" and type(setup.Skills) == "table" and setup.Skills
	if not skills then return end
	local ready = skillReady[tool] or {}
	skillReady[tool] = ready
	local mastery = tool:FindFirstChild("Mastery")
	mastery = mastery and tonumber(mastery.Value) or 0
	local hand = (c:FindFirstChild("RightHand") or hrp).Position
	local look = (aim - hand).Magnitude > 0.1 and (aim - hand).Unit or hrp.CFrame.LookVector
	for _, key in ipairs({ "X", "C", "V", "Z", "F" }) do
		local sk = skills[key]
		if type(sk) == "table" and not tostring(sk.Name):find("Transform") and mastery >= (tonumber(sk.RequiredMastery) or 0)
			and (ready[key] or 0) <= os.clock() then
			local re = type(sk.Remote) == "string" and tool:FindFirstChild(sk.Remote) or tool:FindFirstChild("Remote")
			if re and re:IsA("RemoteEvent") then
				ready[key] = os.clock() + 2
				local id = sk.Identifier or key
				if sk.Holdable then
					local mode = sk.RemoteMode or "Release"
					if mode == "Start" or mode == "Both" then pcall(re.FireServer, re, id, true, look, hand) end
					task.wait(0.1)
					if mode == "Release" or mode == "Both" then pcall(re.FireServer, re, id, false, look, hand) end
				else
					pcall(re.FireServer, re, id, look, hand)
				end
				return true
			end
		end
	end
end

task.spawn(function()
	local combo, lastTool = 0, nil
	while alive do
		task.wait(cfg.AttackInterval or cfg.Interval)
		if not (alive and farming()) then continue end
		local c, hrp, hum = parts()
		if not c then continue end
		if farm.SkillSpam and farm.SpamWeapon ~= farm.WeaponType then continue end

		local tool, bp = findFarmTool(c)
		if not tool then
			if bp then hum:EquipTool(bp) end
			continue
		end
		local r = mobRoot(target)
		if farm.WeaponType == "枪械" then
			local re = tool:FindFirstChild("Remote")
			if re and r then pcall(re.FireServer, re, "Z", false, r.Position) end
			continue
		end
		if farm.WeaponType == "恶魔果实" then
			if r then castFruitSkill(c, hrp, tool, r.Position) end
			continue
		end
		local info = watchConfig(tool)
		if info then
			if tool ~= lastTool then combo, lastTool = 0, tool end
			combo = combo % info.Max + 1
			if info.Name then
				info.Remote:FireServer(info.Name, combo)
			else
				info.Remote:FireServer(combo)
			end
		end
	end
end)

local SKILL_KEYS = { "Z", "X", "C", "V", "F" }

-- NoCooldown: zero out the client-side cooldown / cast-time fields of a tool
local noCoolPatched = setmetatable({}, { __mode = "k" })

local function applyNoCooldown(tool)
	if not tool or noCoolPatched[tool] then return end
	noCoolPatched[tool] = true
	local okS, setup = pcall(require, tool:FindFirstChild("SkillSetup"))
	local skills = okS and type(setup) == "table" and type(setup.Skills) == "table" and setup.Skills
	if skills then
		for _, sk in pairs(skills) do
			if type(sk) == "table" then
				for k, v in pairs(sk) do
					if type(k) == "string" and type(v) == "number" then
						local lk = k:lower()
						if lk:find("cool") or lk:find("delay") or (lk:find("action") and lk:find("time")) then
							sk[k] = 0
						end
					end
				end
			end
		end
	end
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("NumberValue") and d.Name:lower():find("cool") then
			pcall(function() d.Value = 0 end)
		end
	end
end

local function styleTool(c, hum)
	local tool, bp = findFarmTool(c, farm.SpamWeapon)
	if not tool and bp then
		pcall(hum.EquipTool, hum, bp)
		task.wait(0.3)
		tool = bp.Parent == c and bp or nil
	end
	return tool
end

task.spawn(function()
	while alive do
		if not farm.SkillSpam then task.wait(0.5) continue end
		local c, hrp, hum = parts()
		local tool = c and styleTool(c, hum)
		local okS, setup = pcall(require, tool and tool:FindFirstChild("SkillSetup"))
		local skills = okS and type(setup) == "table" and type(setup.Skills) == "table" and setup.Skills
		if not skills then task.wait(1) continue end
		local mastery = tool:FindFirstChild("Mastery")
		mastery = mastery and tonumber(mastery.Value) or 0
		local noCool = farm.Bounty and farm.Bounty.NoCooldown
		if noCool then applyNoCooldown(tool) end
		local cast = false
		for _, key in ipairs(SKILL_KEYS) do
			local sk = skills[key]
			if farm.SkillSpam and table.find(farm.SpamKeys, key) and tool.Parent == c and type(sk) == "table" and mastery >= (tonumber(sk.RequiredMastery) or 0) then
				local re = tool:FindFirstChild(type(sk.Remote) == "string" and sk.Remote or "RemoteEvent") or tool:FindFirstChild("Remote")
				if re and re:IsA("RemoteEvent") then
					local r = mobRoot(target)
					local hand = (c:FindFirstChild("RightHand") or hrp).Position
					local look = r and (r.Position - hand).Magnitude > 0.1 and (r.Position - hand).Unit or hrp.CFrame.LookVector
					local id = sk.Identifier or key
					local mode = sk.RemoteMode or "Release"
					if sk.Holdable then
						if mode == "Start" or mode == "Both" then pcall(re.FireServer, re, id, true, look, hand) if not noCool then task.wait(0.1) end end
						if mode == "Release" or mode == "Both" then pcall(re.FireServer, re, id, false, look, hand) end
					else
						pcall(re.FireServer, re, id, look, hand)
					end
					cast = true
					if noCool then
						task.wait(tonumber(farm.Bounty.NoCoolRate) or 0.01)
					else
						task.wait(math.max(tonumber(sk.ActionTime) or 0, 0.3) + 0.1)
					end
				end
			end
		end
		if not cast then task.wait(1) end
	end
end)

farm.Saber = false
local saberRunning = false

local function hasTool(name)
	local c = lp.Character
	return lp.Backpack:FindFirstChild(name) or (c and c:FindFirstChild(name))
end

local function holdAt(getPos, secs, done)
	local t0 = os.clock()
	while farm.Saber and alive and os.clock() - t0 < secs do
		if done and done() then return true end
		local _, hrp = parts()
		local pos = hrp and getPos(hrp)
		if pos then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(pos)
		end
		task.wait()
	end
	return done and done() or false
end

local function touchWith(toolName, part, secs, done)
	local tool = hasTool(toolName)
	local _, _, hum = parts()
	if not (tool and hum) then return false end
	if tool.Parent ~= lp.Character then
		hum:EquipTool(tool)
		task.wait(0.3)
	end
	local handle = tool:FindFirstChild("Handle")
	if not handle then return false end
	return holdAt(function(hrp)
		pcall(firetouchinterest, handle, part, 0)
		pcall(firetouchinterest, handle, part, 1)
		return part.Position + (hrp.Position - handle.Position)
	end, secs, done)
end

local function saberPuzzle()
	local map = workspace:FindFirstChild("Map")
	local jungle = map and map:FindFirstChild("Jungle")
	local desert = map and map:FindFirstChild("Desert")
	local ice = map and map:FindFirstChild("Ice")
	if not (jungle and desert and ice) then return end
	if not hasTool("Cup") then
		if not hasTool("Torch") then
			local plates = jungle:FindFirstChild("QuestPlates")
			for i = 1, 5 do
				local plate = plates and plates:FindFirstChild("Plate" .. i)
				local button = plate and plate:FindFirstChild("Button")
				if button then holdAt(function() return button.Position + Vector3.new(0, 3, 0) end, 1) end
			end
			local torch = jungle:FindFirstChild("Torch")
			if torch then
				holdAt(function() return torch.Position + Vector3.new(0, 1, 0) end, 3, function() return hasTool("Torch") end)
			end
		end
		local burn = desert:FindFirstChild("Burn")
		local fire = burn and burn:FindFirstChild("Fire")
		if fire and hasTool("Torch") then
			local fx = burn:FindFirstChild("Particles", true)
			touchWith("Torch", fire, 4, function() return fx and fx.Enabled end)
		end
		local cup = desert:FindFirstChild("Cup")
		if cup then
			holdAt(function() return cup.Position + Vector3.new(0, 1, 0) end, 3, function() return hasTool("Cup") end)
		end
	end
	local cupTool = hasTool("Cup")
	local drop = ice:FindFirstChild("ParticleDrop")
	local water = drop and drop:FindFirstChild("Water")
	if cupTool and water and not cupTool:GetAttribute("HasWater") then
		touchWith("Cup", water, 4, function() return cupTool:GetAttribute("HasWater") end)
	end
	local remote = ReplicatedStorage.Remotes:FindFirstChild("ShankPuzzleRequest")
	if remote then pcall(remote.InvokeServer, remote) end
end

local function richTalk()
	local remote = ReplicatedStorage.Remotes:FindFirstChild("RichManRequest")
	if not remote then return end
	local ok, res = pcall(remote.InvokeServer, remote, "Talk")
	return ok and res
end

local function killBoss(name, done, timeout)
	forceMob = name
	target, waitPos = nil, nil
	local t0 = os.clock()
	while farm.Saber and alive and not done() and os.clock() - t0 < timeout do
		task.wait(1)
	end
	forceMob = nil
	target, waitPos = nil, nil
end

local function saberLoop()
	saberRunning = true
	local wasFarm = farm.Enabled
	farm.Enabled = false
	target, waitPos = nil, nil
	while farm.Saber and alive do
		if lp:GetAttribute("KilledSaberExpert") then
			notify("Saber 任务完成")
			break
		end
		local state = richTalk()
		if state == "NoShankPuzzle2" then
			saberPuzzle()
		elseif state == "NeedKillMobLeader" then
			local last = 0
			killBoss("Mob Leader", function()
				if os.clock() - last < 3 then return false end
				last = os.clock()
				return richTalk() ~= "NeedKillMobLeader"
			end, 900)
		elseif not lp:GetAttribute("ShanksPuzzleComplete") and (state == "Rewarded" or state == "AlreadyRewarded") then
			local map = workspace:FindFirstChild("Map")
			local final = map and map:FindFirstChild("Jungle") and map.Jungle:FindFirstChild("Final")
			local invis = final and final:FindFirstChild("Invis", true)
			if invis and hasTool("Relic") then
				touchWith("Relic", invis, 5, function() return lp:GetAttribute("ShanksPuzzleComplete") end)
			end
		else
			killBoss("Saber Expert", function() return lp:GetAttribute("KilledSaberExpert") end, 900)
		end
		task.wait(1)
	end
	forceMob = nil
	if farm.Saber then
		farm.Saber = false
		if controls.Saber then pcall(function() controls.Saber:Set(false) end) end
	end
	farm.Enabled = wasFarm or farm.Enabled
	saberRunning = false
end

function farm.SetSaber(on)
	farm.Saber = on
	if on and not saberRunning then task.spawn(saberLoop) end
end

local function remote(name)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	return folder and folder:FindFirstChild(name)
end

------------------------------------------------------------------
-- HAKI (Ken / Buso): remote first, key-press fallback (E / J)
------------------------------------------------------------------
farm.KenKey = farm.KenKey or "E"
farm.BusoKey = farm.BusoKey or "J"

local function keyPress(name, hold)
	hold = hold or 0.06
	if type(name) ~= "string" or name == "" then return false end
	local kc = Enum.KeyCode[name]
	if not kc then return false end
	local genv = (getgenv and getgenv()) or _G
	local envs = {}
	local function addEnv(envT)
		if type(envT) ~= "table" then return end
		if type(envT.keypress) == "function" then
			envs[#envs + 1] = { envT.keypress, envT.keyrelease }
		end
	end
	addEnv(genv)
	if _G ~= genv then addEnv(_G) end
	for _, pair in ipairs(envs) do
		for _, arg in ipairs({ kc, kc.Value, name }) do
			if pcall(pair[1], arg) then
				task.wait(hold)
				if type(pair[2]) == "function" then pcall(pair[2], arg) else pcall(pair[1], arg) end
				return true
			end
		end
	end
	local okV, vim = pcall(function() return game:GetService("VirtualInputManager") end)
	if okV and vim then
		if pcall(function() vim:SendKeyEvent(true, kc, false, game) end) then
			task.wait(hold)
			pcall(function() vim:SendKeyEvent(false, kc, false, game) end)
			return true
		end
	end
	return false
end

local function hakiActive(kind)
	local ch = lp.Character
	if kind == "Ken" then
		local a = lp:GetAttribute("KenActive")
		if type(a) == "boolean" then return a end
		local a2 = lp:GetAttribute("Ken")
		if type(a2) == "boolean" then return a2 end
		if ch then
			local a3 = ch:GetAttribute("KenActive")
			if type(a3) == "boolean" then return a3 end
			if ch:FindFirstChild("KenActive") or ch:FindFirstChild("KenEffect") then return true end
		end
		local v = lp:FindFirstChild("KenActive") or lp:FindFirstChild("Ken")
		if v then
			local ok, val = pcall(function() return v.Value end)
			if ok and type(val) == "boolean" then return val end
			return true
		end
		return false
	end
	local a = lp:GetAttribute("BusoActive")
	if type(a) == "boolean" then return a end
	local a2 = lp:GetAttribute("Buso")
	if type(a2) == "boolean" then return a2 end
	local b = lp:FindFirstChild("Buso")
	if b then
		local ok, val = pcall(function() return b.Value end)
		if ok and type(val) == "boolean" then return val end
		if b:IsA("Folder") then return true end
	end
	if ch then
		local a3 = ch:GetAttribute("BusoActive")
		if type(a3) == "boolean" then return a3 end
		if ch:FindFirstChild("Buso") or ch:FindFirstChild("BusoActive") then return true end
	end
	return false
end

local function kenUnlocked()
	local a = lp:GetAttribute("KenUnlocked")
	if type(a) == "boolean" then return a end
	local v = lp:FindFirstChild("KenUnlocked") or lp:FindFirstChild("HasKen")
	if v then
		local ok, val = pcall(function() return v.Value end)
		if ok and type(val) == "boolean" then return val end
	end
	return true
end

local hakiState = {
	last = { Ken = 0, Buso = 0 },
	keyAt = { Ken = 0, Buso = 0 },
	fails = { Ken = 0, Buso = 0 },
	mode = { Ken = "remote", Buso = "remote" },
}

local function ensureHaki(kind, force)
	local now = os.clock()
	if not force and now - (hakiState.last[kind] or 0) < 1.2 then return false end
	hakiState.last[kind] = now
	if hakiActive(kind) then
		hakiState.fails[kind] = 0
		return true
	end
	if kind == "Ken" then
		if not kenUnlocked() then return false end
		local ch = lp.Character
		if ch and (ch:FindFirstChild("KenDisabled") or ch:FindFirstChild("InRaid")) then return false end
	end
	if hakiState.mode[kind] == "remote" then
		if kind == "Ken" then
			local ev = remote("CommE")
			if ev then pcall(ev.FireServer, ev, "Ken", true) end
		else
			local re = remote("EquipBuso")
			if re then pcall(re.FireServer, re) end
		end
		task.wait(0.18)
		if hakiActive(kind) then
			hakiState.fails[kind] = 0
			return true
		end
		hakiState.fails[kind] = (hakiState.fails[kind] or 0) + 1
		if hakiState.fails[kind] >= 2 then
			hakiState.mode[kind] = "key"
		end
		return false
	end
	if now - (hakiState.keyAt[kind] or 0) >= 1.5 then
		hakiState.keyAt[kind] = now
		keyPress(kind == "Ken" and (farm.KenKey or "E") or (farm.BusoKey or "J"))
		task.wait(0.18)
		if hakiActive(kind) then
			hakiState.fails[kind] = 0
			return true
		end
	end
	return false
end

farm.EnsureHaki = ensureHaki

function farm.ForceHaki(kind)
	if hakiState.mode[kind] == nil then return false end
	hakiState.mode[kind] = "remote"
	hakiState.fails[kind] = 0
	hakiState.last[kind] = 0
	local ok = ensureHaki(kind, true)
	if not ok and not hakiActive(kind) then
		hakiState.mode[kind] = "key"
		hakiState.keyAt[kind] = 0
		hakiState.last[kind] = 0
		ok = ensureHaki(kind, true)
	end
	return ok
end

------------------------------------------------------------------
-- FACTION AUTO CHOICE (Pirate / Marine)
------------------------------------------------------------------
farm.Faction = {
	Auto = true,
	Choice = "Pirate",
	LastAt = 0,
	Done = false,
}

local FACTION_WORDS = {
	Pirate = { "pirate", "pirata", "piratas", "โจรสลัด", "海盗", "海賊", "hải tặc" },
	Marine = { "marine", "marines", "marina", "marinos", "ทหารเรือ", "海军", "海軍", "hải quân" },
}

local function factionMatch(text, choice)
	text = tostring(text or ""):lower()
	local words = FACTION_WORDS[choice]
	if not words then return false end
	for _, w in ipairs(words) do
		if text:find(w, 1, true) then return true end
	end
	return false
end

local function factionCurrent()
	local team = lp.Team
	if team then
		local tn = tostring(team.Name):lower()
		if tn:find("pirate", 1, true) or tn:find("โจรสลัด", 1, true) then return "Pirate" end
		if tn:find("marine", 1, true) or tn:find("ทหารเรือ", 1, true) then return "Marine" end
	end
	for _, k in ipairs({ "Team", "Faction", "Side", "Allegiance" }) do
		local v = lp:GetAttribute(k)
		if v ~= nil then
			local s = tostring(v):lower()
			if s:find("pirate", 1, true) then return "Pirate" end
			if s:find("marine", 1, true) then return "Marine" end
		end
	end
	local ch = lp.Character
	if ch then
		for _, d in ipairs(ch:GetChildren()) do
			local n = tostring(d.Name):lower()
			if n:find("pirate", 1, true) then return "Pirate" end
			if n:find("marine", 1, true) then return "Marine" end
		end
		if not team then
			local hrp = ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				if (hrp.Position - Vector3.new(-1088, 45, 4148)).Magnitude < 150 then return "Pirate" end
				if (hrp.Position - Vector3.new(-2942, 42, 2023)).Magnitude < 150 then return "Marine" end
			end
		end
	end
	return nil
end

local function factionClick(btn)
	local fired = false
	for _, sig in ipairs({ "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }) do
		local okS, sigObj = pcall(function() return btn[sig] end)
		if okS and sigObj then
			if type(firesignal) == "function" then
				if pcall(firesignal, sigObj) then fired = true end
			end
			local okC, conns = pcall(getconnections, sigObj)
			if okC and type(conns) == "table" then
				for _, c in ipairs(conns) do
					if c and c.Fire then
						if pcall(c.Fire, c) then fired = true end
					end
				end
			end
		end
	end
	if not fired then pcall(function() btn:Activate() end) end
	local okP, abs = pcall(function() return btn.AbsolutePosition end)
	local okZ, sz = pcall(function() return btn.AbsoluteSize end)
	if okP and okZ and abs and sz and type(mouse1click) == "function" then
		pcall(mouse1click, abs.X + sz.X / 2, abs.Y + sz.Y / 2)
		fired = true
	end
	return fired
end

local function factionBtnText(btn)
	local text = ""
	pcall(function() text = tostring(btn.Text or "") .. " " .. tostring(btn.Name or "") end)
	for _, ch in ipairs(btn:GetChildren()) do
		if ch:IsA("TextLabel") or ch:IsA("TextButton") then
			pcall(function() text = text .. " " .. tostring(ch.Text or "") .. " " .. tostring(ch.Name or "") end)
		end
	end
	return text
end

local function factionTryGui(choice)
	local pg = lp:FindFirstChild("PlayerGui")
	if not pg then return false end
	local other = choice == "Pirate" and "Marine" or "Pirate"
	local okD, descs = pcall(function() return pg:GetDescendants() end)
	if not okD or type(descs) ~= "table" then return false end
	local clicked = false
	for _, d in ipairs(descs) do
		local isBtn = false
		pcall(function() isBtn = d:IsA("TextButton") or d:IsA("ImageButton") end)
		if isBtn then
			local txt = factionBtnText(d)
			if factionMatch(txt, choice) and not factionMatch(txt, other) then
				if factionClick(d) then clicked = true end
			end
		end
	end
	return clicked
end

local function factionTryPrompts(choice)
	local other = choice == "Pirate" and "Marine" or "Pirate"
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local found = false
	local function checkPrompt(inst)
		if not inst:IsA("ProximityPrompt") then return false end
		local txt = tostring(inst.ActionText or "") .. " " .. tostring(inst.ObjectText or "") .. " "
			.. tostring(inst.Parent and inst.Parent.Name or "")
		if factionMatch(txt, choice) and not factionMatch(txt, other) then
			found = true
			if type(fireproximityprompt) == "function" then
				pcall(fireproximityprompt, inst)
			else
				pcall(function()
					inst:InputHoldBegin()
					task.wait(0.15)
					inst:InputHoldEnd()
				end)
			end
			return true
		end
		return false
	end
	local npcs = workspace:FindFirstChild("NPCs")
	if npcs then
		for _, m in ipairs(npcs:GetChildren()) do
			local name = tostring(m.Name):lower()
			if factionMatch(name, choice) or name:find("choose", 1, true) or name:find("select", 1, true)
				or name:find("faction", 1, true) then
				for _, d in ipairs(m:GetDescendants()) do
					checkPrompt(d)
				end
			end
		end
	end
	if hrp then
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") then
				local root = m:FindFirstChild("HumanoidRootPart")
				if root and (root.Position - hrp.Position).Magnitude < 60 then
					for _, d in ipairs(m:GetDescendants()) do
						checkPrompt(d)
					end
				end
			end
		end
	end
	return found
end

local function factionRemote(name)
	local ok, r = pcall(function()
		local a = ReplicatedStorage:FindFirstChild(name)
		if a then return a end
		local folder = ReplicatedStorage:FindFirstChild("Remotes")
		return folder and folder:FindFirstChild(name)
	end)
	if ok and r and (r:IsA("RemoteEvent") or r:IsA("RemoteFunction")) then return r end
	return nil
end

local function factionCall(r, ...)
	if not r then return end
	if r:IsA("RemoteFunction") then
		pcall(r.InvokeServer, r, ...)
	else
		pcall(r.FireServer, r, ...)
	end
end

local function factionTryRemotes(choice)
	local tried = false
	local lower = string.lower(choice)
	local ev = factionRemote("CommE")
	if ev then
		factionCall(ev, choice)
		factionCall(ev, lower)
		factionCall(ev, "Choose" .. choice)
		tried = true
	end
	for _, name in ipairs({ "CommF_", "CommF", "ChooseFaction", "FactionSelect", "ChooseTeam" }) do
		local r = factionRemote(name)
		if r then
			factionCall(r, "Choose", choice)
			factionCall(r, "SetTeam", choice)
			factionCall(r, "ChooseFaction", choice)
			tried = true
		end
	end
	return tried
end

local function factionAttempt(choice)
	local a = factionTryGui(choice)
	local b = factionTryPrompts(choice)
	local c = factionTryRemotes(choice)
	return (a or b or c), { gui = a, prompt = b, remote = c }
end

function farm.FactionChooseNow()
	local choice = farm.Faction.Choice == "Marine" and "Marine" or "Pirate"
	local ok, detail = factionAttempt(choice)
	farm.Faction.LastDetail = detail
	notify(ok and "已尝试选择阵营" or "没找到阵营按钮")
	return ok
end

function farm.FactionDebug()
	local lines = {}
	lines[#lines + 1] = "Team=" .. tostring(lp.Team and lp.Team.Name) .. " current=" .. tostring(factionCurrent())
	local attrs = {}
	pcall(function()
		for k, v in pairs(lp:GetAttributes()) do attrs[#attrs + 1] = tostring(k) .. "=" .. tostring(v) end
	end)
	lines[#lines + 1] = "attrs{" .. table.concat(attrs, ",") .. "}"
	local pg = lp:FindFirstChild("PlayerGui")
	if pg then
		local n = 0
		for _, d in ipairs(pg:GetDescendants()) do
			local isBtn = false
			pcall(function() isBtn = d:IsA("TextButton") or d:IsA("ImageButton") end)
			if isBtn and n < 80 then
				local txt = factionBtnText(d)
				if #txt > 1 then
					n = n + 1
					lines[#lines + 1] = "gui: " .. tostring(d.Name) .. " | " .. txt
				end
			end
		end
	end
	print("[Faction debug]\n" .. table.concat(lines, "\n"))
	notify("已打印阵营调试信息到控制台")
end

task.spawn(function()
	while alive do
		local F = farm.Faction
		if not F or not F.Auto then
			task.wait(0.5)
			continue
		end
		local choice = F.Choice == "Marine" and "Marine" or "Pirate"
		local cur = factionCurrent()
		if cur == choice then
			F.Done, F.Attempts = true, 0
			task.wait(0.5)
			continue
		end
		F.Done = false
		if cur ~= nil then
			local lvObj = lp:FindFirstChild("Level")
			local lv = lvObj and tonumber(lvObj.Value) or tonumber(lp:GetAttribute("Level")) or 0
			if lv > 10 then
				task.wait(1)
				continue
			end
		end
		local now = os.clock()
		local every = (F.Attempts or 0) > 15 and 10 or 1.5
		if now - (F.LastAt or 0) >= every then
			F.LastAt = now
			F.Attempts = (F.Attempts or 0) + 1
			factionAttempt(choice)
		end
		task.wait(0.4)
	end
end)

local function isFruit(t)
	return t:IsA("Tool") and (t:GetAttribute("PhysicalFruit") == true or t:GetAttribute("WorldFruit") == true
		or t:GetAttribute("FruitId") ~= nil or t.Name:find(" Fruit$") ~= nil)
end

farm.AutoFruit, farm.AutoStore = false, false
local fruitTries = setmetatable({}, { __mode = "k" })

local function worldFruits()
	local out = {}
	for _, root in ipairs({ workspace, workspace:FindFirstChild("_WorldOrigin"), workspace:FindFirstChild("Fruits") }) do
		for _, v in ipairs(root and root:GetChildren() or {}) do
			if isFruit(v) then table.insert(out, v) end
		end
	end
	return out
end

task.spawn(function()
	while alive do
		local _, hrp = parts()
		if farm.AutoFruit and hrp and firetouchinterest then
			for _, fruit in ipairs(worldFruits()) do
				local touched = false
				for _, d in ipairs(fruit:GetDescendants()) do
					if d:IsA("TouchTransmitter") and d.Parent:IsA("BasePart") then
						pcall(firetouchinterest, hrp, d.Parent, 0)
						pcall(firetouchinterest, hrp, d.Parent, 1)
						touched = true
					end
				end
				fruitTries[fruit] = (fruitTries[fruit] or 0) + 1
				local handle = fruit:FindFirstChild("Handle")
				if handle and (not touched or fruitTries[fruit] > 3) and not farming() then
					hrp.CFrame = handle.CFrame + Vector3.new(0, 2, 0)
				end
				task.wait(0.2)
			end
		end
		task.wait(0.5)
	end
end)

local storeWait = {}
local function storeFruits()
	local fs = remote("FruitStorage")
	if not fs then return end
	for _, cont in ipairs({ lp.Character, lp:FindFirstChild("Backpack") }) do
		for _, t in ipairs(cont and cont:GetChildren() or {}) do
			local id = isFruit(t) and tostring(t:GetAttribute("FruitId") or t.Name)
			if id and (storeWait[id] or 0) < os.clock() then
				local ok, res = pcall(fs.InvokeServer, fs, "Store", id)
				local good = ok and (res == true or res == "Stored" or (type(res) == "table" and res.Status == "Success"))
				if good then notify("果实已存入") else storeWait[id] = os.clock() + 30 end
			end
		end
	end
end

task.spawn(function()
	while alive do
		if farm.AutoStore then pcall(storeFruits) end
		task.wait(2)
	end
end)

farm.AutoKen = false
task.spawn(function()
	while alive do
		if farm.AutoKen and lp.Character and farm.EnsureHaki then pcall(farm.EnsureHaki, "Ken") end
		task.wait(0.4)
	end
end)

function farm.BuyKen()
	local comm = remote("COMMMMMM")
	if not comm then return notify("执行失败") end
	local ok, chk = pcall(comm.InvokeServer, comm, "KenTalk", "Start")
	if ok and chk == 0 then return notify("已经学会了") end
	if not ok or chk ~= 1 then return notify("需要先完成 Saber 任务") end
	local ok2, res = pcall(comm.InvokeServer, comm, "KenTalk", "Buy")
	notify(ok2 and res == 0 and "购买成功" or "钱不够")
end

farm.Yoru = false
local yoruRunning = false
local function yoruLoop()
	yoruRunning = true
	local rm = remote("Robloxmega")
	while farm.Yoru and alive and rm do
		local _, req = pcall(rm.InvokeServer, rm, "CheckYoruRequirements")
		local _, state = pcall(rm.InvokeServer, rm, "GetYoruPuzzle")
		req = type(req) == "table" and req or {}
		if state == "Completed" or req.HasYoruV2 then
			notify("黑刀 V2 已解锁")
			local inv = remote("InventoryRequest1")
			if inv then
				pcall(inv.InvokeServer, inv, "Open")
				pcall(inv.InvokeServer, inv, "Load", "Dark Blade")
				pcall(inv.InvokeServer, inv, "Exit")
			end
			break
		end
		if req.HasDarkBlade == false then
			notify("你还没有黑刀")
			break
		end
		local lv = tonumber(req.Level) or (lp:FindFirstChild("Level") and lp.Level.Value) or 0
		if lv >= 350 then
			if state == "NotStarted" then
				pcall(rm.InvokeServer, rm, "StartYoruPuzzle")
			elseif state == "Started" then
				for i = 1, 3 do
					pcall(rm.InvokeServer, rm, "LoveLetter", i)
					task.wait(0.25)
				end
			elseif state == "LettersComplete" then
				pcall(rm.InvokeServer, rm, "CompleteYoruPuzzle")
			end
			task.wait(1)
		else
			task.wait(10)
		end
	end
	if farm.Yoru then
		farm.Yoru = false
		if controls.Yoru then pcall(function() controls.Yoru:Set(false) end) end
	end
	yoruRunning = false
end

function farm.SetYoru(on)
	farm.Yoru = on
	if on and not yoruRunning then task.spawn(yoruLoop) end
end

local ACCESSORIES = {
	{ "Black Cape", 50000, "AccessoryRequest1", "Black Cape" },
	{ "Swordsman Hat", 150000, "SwordsmanHatRequest" },
	{ "Tomoe Ring", 500000, "AccessoryRequest" },
}

function farm.BuyAccessory(item)
	local r = remote(item[3])
	if not r then return notify("执行失败") end
	local ok, res = pcall(function()
		if item[4] then return r:InvokeServer("Buy", item[4]) end
		return r:InvokeServer("Buy")
	end)
	local st = ok and (type(res) == "table" and res.Status or res)
	if st == "Already" then notify("已经拥有")
	elseif st == "NeedSwordStat" then notify("需要 300 剑术")
	else shopNotify({ Status = st }) end
end

function farm.BuyDoubleExp(silent)
	local te = remote("TestingEvent")
	local ok, res = pcall(function() return te:InvokeServer("Candy", "Buy", 1, 1) end)
	if ok and res == 1 then notify("2倍经验已开启")
	elseif silent then
	elseif ok and res == 3 then notify("2倍经验已经在生效")
	elseif ok and res == 2 then notify("candy 不够")
	else notify("执行失败") end
	return ok and res
end

farm.AutoExp = false
task.spawn(function()
	while alive do
		if farm.AutoExp then
			local res = farm.BuyDoubleExp(true)
			task.wait(res == 1 and 60 or 30)
		else
			task.wait(1)
		end
	end
end)

function farm.Inventory()
	local inv = remote("InventoryRequest1")
	if not inv then return {}, {} end
	local ok, data = pcall(inv.InvokeServer, inv, "Open")
	pcall(inv.InvokeServer, inv, "Exit")
	local swords, guns = {}, {}
	if ok and type(data) == "table" then
		if type(data.Current) == "string" and data.Current ~= "" then table.insert(swords, data.Current) end
		for _, s in ipairs(type(data.Stored) == "table" and data.Stored or {}) do table.insert(swords, s) end
		if type(data.CurrentGun) == "string" and data.CurrentGun ~= "" then table.insert(guns, data.CurrentGun) end
		for _, g in ipairs(type(data.Guns) == "table" and data.Guns or {}) do table.insert(guns, g) end
	end
	return swords, guns
end

function farm.EquipOwned(name, isGun)
	if not name or name == "" then return end
	local function find()
		local c = lp.Character
		return (c and c:FindFirstChild(name)) or lp.Backpack:FindFirstChild(name)
	end
	if not find() then
		local inv = remote("InventoryRequest1")
		if inv then
			pcall(inv.InvokeServer, inv, "Open")
			pcall(inv.InvokeServer, inv, isGun and "LoadGun" or "Load", name)
			pcall(inv.InvokeServer, inv, "Exit")
			task.wait(0.4)
		end
	end
	local tool = find()
	local _, _, hum = parts()
	if tool and hum then
		pcall(hum.EquipTool, hum, tool)
		notify("已换上")
	else
		notify("装备失败")
	end
end

local ISLANDS = {
	{ "Jungle", Vector3.new(-1369, 62, -57) }, { "Pirate", Vector3.new(-1088, 45, 4148) },
	{ "Desert", Vector3.new(1216, 32, 4367) }, { "Town", Vector3.new(-832, 35, 1621) },
	{ "Windmill", Vector3.new(1068, 35, 1443) }, { "MarineStart", Vector3.new(-2942, 42, 2023) },
	{ "Ice", Vector3.new(1254, 7, -1465) }, { "MarineBase", Vector3.new(-4934, 165, 4324) },
	{ "Sky", Vector3.new(-5018, 358, -2391) }, { "SkyArea1", Vector3.new(-4663, 907, -1778) },
	{ "SkyArea2", Vector3.new(-7822, 5646, -1458) }, { "Prison", Vector3.new(5271, 70, 748) },
	{ "Colosseum", Vector3.new(-1651, 57, -3170) }, { "Magma", Vector3.new(-5563, 118, 8657) },
	{ "Fishmen", Vector3.new(61376, 144, 1416) }, { "Fountain", Vector3.new(5714, 282, 4392) },
	{ "MobBoss", Vector3.new(-2834, 37, 5465) },
}

local function teleportTo(pos)
	local _, hrp = parts()
	if not (hrp and pos) then return end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
end

function farm.TeleportIsland(name)
	for _, isl in ipairs(ISLANDS) do
		if isl[1] == name then return teleportTo(isl[2]) end
	end
end

function farm.NPCList()
	local out = {}
	local npcs = workspace:FindFirstChild("NPCs")
	for _, m in ipairs(npcs and npcs:GetChildren() or {}) do
		if m:IsA("Model") and not table.find(out, m.Name) then table.insert(out, m.Name) end
	end
	table.sort(out)
	return out
end

function farm.TeleportNPC(name)
	local npcs = workspace:FindFirstChild("NPCs")
	local m = npcs and name and npcs:FindFirstChild(name)
	if not m then return notify("执行失败") end
	local p = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
	teleportTo(p and p.Position or m:GetPivot().Position)
end

function farm.PlayerList()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then table.insert(out, p.Name) end
	end
	table.sort(out)
	return out
end

function farm.TeleportPlayer(name)
	local p = name and Players:FindFirstChild(name)
	local r = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if not r then return notify("执行失败") end
	teleportTo(r.Position)
end

farm.Speed, farm.WalkSpeed = false, 100
farm.Jump, farm.JumpPower = false, 100
farm.Noclip, farm.WaterWalk = false, false
local waterFloor

local function dropFloor()
	if waterFloor then pcall(function() waterFloor:Destroy() end) waterFloor = nil end
end

table.insert(conns, RunService.Stepped:Connect(function()
	local _, hrp, hum = parts()
	if not hum then return end
	if farm.Speed and hum.WalkSpeed ~= farm.WalkSpeed then hum.WalkSpeed = farm.WalkSpeed end
	if farm.Jump then
		hum.UseJumpPower = true
		if hum.JumpPower ~= farm.JumpPower then hum.JumpPower = farm.JumpPower end
	end
	if farm.WaterWalk then
		local sf = hrp:FindFirstChild("SwimmingForce")
		if sf then pcall(function() sf:Destroy() end) end
		pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Swimming, false)
		if not (waterFloor and waterFloor.Parent) then
			waterFloor = Instance.new("Part")
			waterFloor.Size = Vector3.new(2048, 2, 2048)
			waterFloor.Anchored, waterFloor.CanTouch, waterFloor.Transparency = true, false, 1
			waterFloor.Parent = workspace
		end
		waterFloor.CFrame = CFrame.new(hrp.Position.X, -0.75, hrp.Position.Z)
		waterFloor.CanCollide = not holdGoal()
	elseif waterFloor then
		dropFloor()
		pcall(hum.SetStateEnabled, hum, Enum.HumanoidStateType.Swimming, true)
	end
end))

local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

function farm.Rejoin()
	if farm.QueueAutoRun then pcall(farm.QueueAutoRun) end
	TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, lp)
end

function farm.ServerHop(low)
	notify("正在找服务器")
	task.spawn(function()
		local list = {}
		local ok, body = pcall(game.HttpGet, game, string.format(
			"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&limit=100&excludeFullGames=true",
			game.PlaceId, low and "Asc" or "Desc"))
		local ok2, data = pcall(HttpService.JSONDecode, HttpService, ok and body or "")
		for _, s in ipairs(ok2 and type(data) == "table" and data.data or {}) do
			if s.id ~= game.JobId and (tonumber(s.playing) or 0) < (tonumber(s.maxPlayers) or 0) then
				table.insert(list, s)
			end
		end
		if #list == 0 then return notify("没找到服务器") end
		local pick
		if low then
			table.sort(list, function(a, b) return a.playing < b.playing end)
			pick = list[1]
		else
			pick = list[math.random(#list)]
		end
		if farm.QueueAutoRun then pcall(farm.QueueAutoRun) end
		pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, pick.id, lp)
	end)
end

------------------------------------------------------------------
-- AUTO BOUNTY
------------------------------------------------------------------
farm.Bounty = {
	On = false,
	MinLv = 500,
	MaxLv = 750,
	DiffMax = 0,
	Weapon = "近战",
	Weapons = { "近战", "剑术", "恶魔果实", "枪械" },
	Rotate = true,
	SwapEvery = 0.6,
	RotateKeys = true,
	Keys = { "Z", "X" },
	KeysByKind = {
		["近战"] = { "Z", "X" },
		["剑术"] = { "Z", "X" },
		["恶魔果实"] = { "Z", "X" },
		["枪械"] = { "Z" },
	},
	Ken = true,
	Buso = true,
	OnlyPvp = true,
	SkipNoPvp = true,
	NoDmgWait = 6,
	HopEvery = 120,
	Speed = 700,
	WarpDist = 350,
	LowHp = 45,
	FleeHit = true,
	HopWait = 8,
	AutoHop = true,
	NoCooldown = true,
	NoCoolRate = 0.01,
}

local bountyst = {
	target = nil,
	weaponIdx = 0,
	swapAt = 0,
	nodmg = {},
	tgTgt = nil,
	tgHp = nil,
	tgSince = nil,
	hopCycle = 0,
	fleeUntil = 0,
	lastHp = nil,
	hitAt = 0,
	noTargetSince = nil,
	hopAt = 0,
	lastPick = 0,
	lastKen = 0,
	lastBuso = 0,
	warned = false,
}

local function bountyLevel(p)
	local v = p:FindFirstChild("Level")
	if v then return tonumber(v.Value) end
	local pd = p:FindFirstChild("PlayerData")
	local v2 = pd and pd:FindFirstChild("Level")
	if v2 then return tonumber(v2.Value) end
	local ls = p:FindFirstChild("leaderstats")
	local v3 = ls and (ls:FindFirstChild("Level") or ls:FindFirstChild("Lv"))
	if v3 then return tonumber(v3.Value) end
	local a = p:GetAttribute("Level")
	if type(a) == "number" then return a end
end

local function bountyRoot(p)
	local ch = p and p.Character
	if not ch then return end
	local hum = ch:FindFirstChildOfClass("Humanoid")
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then return hrp, hum end
end

local function bountyEligible(p, myLv)
	local B = farm.Bounty
	if p == lp then return end
	local hrp, hum = bountyRoot(p)
	if not (hrp and hum) then return end
	local lv = bountyLevel(p)
	if lv then
		if lv < B.MinLv or lv > B.MaxLv then return end
		if B.DiffMax > 0 and myLv > 0 and math.abs(lv - myLv) > B.DiffMax then return end
	end
	if B.OnlyPvp ~= false then
		local flag = farm.PlayerPvp and farm.PlayerPvp(p) or nil
		if flag == false then return end
	end
	return hrp, hum, lv
end

local function bountyPick(myPos)
	local myLv = bountyLevel(lp) or 0
	local now = os.clock()
	local best, bestScore
	for _, p in ipairs(Players:GetPlayers()) do
		local banned = bountyst.nodmg[p]
		if banned and banned > now then continue end
		local hrp, _, lv = bountyEligible(p, myLv)
		if hrp then
			local score = (hrp.Position - myPos).Magnitude + (lv and math.abs(lv - myLv) or 0) * 0.8
			if not best or score < bestScore then best, bestScore = p, score end
		end
	end
	return best
end

-- logic: auto Ken/Buso, health & flee, target picking, server hop
task.spawn(function()
	while alive do
		local B = farm.Bounty
		if not B.On then
			bountyst.target, bountyst.noTargetSince, bountyst.fleeUntil = nil, nil, 0
			bountyst.lastHp, bountyst.hitAt = nil, 0
			task.wait(0.2)
			continue
		end
		local c, hrp, hum = parts()
		if not (c and hrp and hum) then task.wait(0.2) continue end
		local now = os.clock()

		if B.Ken and farm.EnsureHaki then pcall(farm.EnsureHaki, "Ken") end
		if B.Buso and farm.EnsureHaki then pcall(farm.EnsureHaki, "Buso") end

		if bountyst.lastHp and hum.Health < bountyst.lastHp - 0.5 then bountyst.hitAt = now end
		bountyst.lastHp = hum.Health
		local ratio = hum.Health / math.max(hum.MaxHealth, 1)
		if ratio * 100 < B.LowHp or (B.FleeHit and now - bountyst.hitAt < 0.5) then
			bountyst.fleeUntil = math.max(bountyst.fleeUntil, now + 3)
		end

		local tgt = bountyst.target
		if tgt and not bountyRoot(tgt) then tgt = nil end
		if tgt and bountyst.nodmg[tgt] and bountyst.nodmg[tgt] > now then tgt = nil end
		if not tgt or now - bountyst.lastPick > 1.5 then
			bountyst.lastPick = now
			tgt = bountyPick(hrp.Position) or tgt
		end

		-- skip targets that never lose HP (PvP flag unknown / can't hit)
		if tgt then
			local _, thum = bountyRoot(tgt)
			if thum then
				if bountyst.tgTgt ~= tgt then
					bountyst.tgTgt, bountyst.tgHp, bountyst.tgSince = tgt, thum.Health, now
				elseif thum.Health < (bountyst.tgHp or 0) - 0.5 then
					bountyst.tgHp, bountyst.tgSince = thum.Health, now
				elseif B.SkipNoPvp ~= false and now - (bountyst.tgSince or now) > (tonumber(B.NoDmgWait) or 6) then
					bountyst.nodmg[tgt] = now + 30
					notify("跳过打不了的人")
					bountyst.tgTgt, bountyst.tgSince, bountyst.tgHp = nil, nil, nil
					tgt = nil
					bountyst.lastPick = 0
				end
			end
		else
			bountyst.tgTgt, bountyst.tgSince, bountyst.tgHp = nil, nil, nil
		end
		bountyst.target = tgt

		if tgt then
			bountyst.noTargetSince = nil
		elseif not bountyst.noTargetSince then
			bountyst.noTargetSince = now
		elseif B.AutoHop and now - bountyst.noTargetSince >= B.HopWait and now - bountyst.hopAt > 20 then
			bountyst.hopAt = now
			bountyst.noTargetSince = nil
			bountyst.hopCycle = 0
			notify("没有目标，换服中")
			farm.ServerHop(false)
		end

		-- timed server hop (0 = off)
		local hopEvery = tonumber(B.HopEvery) or 0
		if hopEvery > 0 then
			if (bountyst.hopCycle or 0) <= 0 then
				bountyst.hopCycle = now + hopEvery
			elseif now >= bountyst.hopCycle then
				bountyst.hopCycle = 0
				bountyst.noTargetSince = nil
				notify("定时换服中")
				farm.ServerHop(false)
			end
		else
			bountyst.hopCycle = 0
		end
		task.wait(0.2)
	end
end)

-- movement: tween-fly / warp to target, flee when needed
table.insert(conns, RunService.RenderStepped:Connect(function(dt)
	local B = farm.Bounty
	if not B.On then return end
	local c, hrp, hum = parts()
	if not (c and hrp and hum) then return end
	local now = os.clock()
	local tr = bountyRoot(bountyst.target)

	if bountyst.fleeUntil > now then
		local away = Vector3.new(0, 0, 1)
		local dist = 0
		if tr then
			dist = (hrp.Position - tr.Position).Magnitude
			local d = hrp.Position - tr.Position
			d = Vector3.new(d.X, 0, d.Z)
			if d.Magnitude > 1 then away = d.Unit end
		end
		if dist < 260 then
			local step = math.min(B.Speed * 1.5 * dt, 260 - dist)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(hrp.Position + away * step + Vector3.new(0, 25 * dt, 0))
		end
		return
	end

	if not tr then return end
	local goal = tr.Position + Vector3.new(0, 2, 0)
	local cur = hrp.Position
	local delta = goal - cur
	local dist = delta.Magnitude
	if dist > B.WarpDist then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = CFrame.lookAt(goal - delta.Unit * 5, goal)
	else
		local pos = cur
		if dist > 4 then pos = cur + delta.Unit * math.min(dist, B.Speed * dt) end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		local flat = Vector3.new(goal.X, pos.Y, goal.Z)
		if (flat - pos).Magnitude > 0.5 then
			hrp.CFrame = CFrame.lookAt(pos, flat)
		else
			hrp.CFrame = CFrame.new(pos)
		end
	end
end))

local bountySkillCache = setmetatable({}, { __mode = "k" })

local function bountyKeyList(kind)
	local B = farm.Bounty
	local byKind = B.KeysByKind and kind and B.KeysByKind[kind]
	if type(byKind) == "table" and #byKind > 0 then return byKind end
	return B.Keys or {}
end

local function bountySkills(tool, kind)
	local keyList = bountyKeyList(kind)
	local keys = table.concat(keyList, ",")
	local hit = bountySkillCache[tool]
	if hit and hit.keys == keys then return hit.list end
	local list = {}
	local okS, setup = pcall(require, tool:FindFirstChild("SkillSetup"))
	local skills = okS and type(setup) == "table" and type(setup.Skills) == "table" and setup.Skills
	if skills then
		local mastery = tool:FindFirstChild("Mastery")
		mastery = mastery and tonumber(mastery.Value) or 0
		for _, key in ipairs(SKILL_KEYS) do
			local sk = skills[key]
			if table.find(keyList, key) and type(sk) == "table" and not tostring(sk.Name):find("Transform")
				and mastery >= (tonumber(sk.RequiredMastery) or 0) then
				local re = tool:FindFirstChild(type(sk.Remote) == "string" and sk.Remote or "RemoteEvent") or tool:FindFirstChild("Remote")
				if re and re:IsA("RemoteEvent") then
					list[#list + 1] = { Skill = sk, Remote = re, Id = sk.Identifier or key }
				end
			end
		end
	end
	bountySkillCache[tool] = { keys = keys, list = #list > 0 and list or false }
	return bountySkillCache[tool].list
end

local function fireBountySkill(it, look, hand)
	local sk = it.Skill
	local mode = sk.RemoteMode or "Release"
	if sk.Holdable then
		if mode == "Start" or mode == "Both" then pcall(it.Remote.FireServer, it.Remote, it.Id, true, look, hand) end
		if mode == "Release" or mode == "Both" then pcall(it.Remote.FireServer, it.Remote, it.Id, false, look, hand) end
	else
		pcall(it.Remote.FireServer, it.Remote, it.Id, look, hand)
	end
end

local function bountyKinds()
	local B = farm.Bounty
	local list = type(B.Weapons) == "table" and B.Weapons or nil
	if not list or #list == 0 then return { B.Weapon or "近战" } end
	return list
end

local function bountyPickWeapon(c)
	local B = farm.Bounty
	local kinds = bountyKinds()
	local now = os.clock()
	if not B.Rotate then
		bountyst.weaponIdx = 1
	elseif bountyst.weaponIdx == 0 or now - (bountyst.swapAt or 0) > (tonumber(B.SwapEvery) or 0.6) then
		bountyst.weaponIdx = (bountyst.weaponIdx or 0) % #kinds + 1
		bountyst.swapAt = now
	end
	local start = bountyst.weaponIdx
	for i = 0, #kinds - 1 do
		local idx = ((start - 1 + i) % #kinds) + 1
		local kind = kinds[idx]
		local tool, bp = findFarmTool(c, kind)
		if tool or bp then
			bountyst.weaponIdx = idx
			return kind, tool, bp
		end
	end
	return nil
end

-- attack loop: multi-weapon swap + per-weapon skill keys + M1 combo
task.spawn(function()
	local combo, lastTool, skillIdx = 0, nil, 0
	while alive do
		local B = farm.Bounty
		local t = bountyst.target
		if not (B.On and t) or bountyst.fleeUntil > os.clock() then
			task.wait(0.05)
			continue
		end
		local c, hrp, hum = parts()
		local tr = bountyRoot(t)
		if not (c and hrp and hum and tr) then task.wait(0.05) continue end
		if (tr.Position - hrp.Position).Magnitude > 30 then task.wait(0.03) continue end

		local kind, tool, toolBp = bountyPickWeapon(c)
		if not kind then
			if not bountyst.warned then
				bountyst.warned = true
				notify("没有可用的武器")
			end
			task.wait(0.2)
			continue
		end
		if not tool and toolBp then
			pcall(hum.EquipTool, hum, toolBp)
			local t0 = os.clock()
			repeat
				task.wait(0.01)
				tool = (toolBp.Parent == c) and toolBp or c:FindFirstChild(toolBp.Name)
			until tool or os.clock() - t0 > 0.3
			if not tool then
				tool = findFarmTool(c, kind)
			end
		end
		if not tool then
			task.wait(0.05)
			continue
		end
		bountyst.warned = false
		if B.NoCooldown then applyNoCooldown(tool) end

		local hand = (c:FindFirstChild("RightHand") or hrp).Position
		local look = (tr.Position - hand).Magnitude > 0.1 and (tr.Position - hand).Unit or hrp.CFrame.LookVector

		if kind == "枪械" then
			local re = tool:FindFirstChild("Remote")
			if re then pcall(re.FireServer, re, "Z", false, tr.Position) end
		else
			local list = bountySkills(tool, kind)
			if list then
				if B.NoCooldown then
					-- fire every enabled skill every tick, start point rotates so all skills get used
					for i = 1, #list do
						skillIdx = skillIdx % #list + 1
						fireBountySkill(B.RotateKeys ~= false and list[skillIdx] or list[i], look, hand)
					end
				else
					skillIdx = skillIdx % #list + 1
					fireBountySkill(list[skillIdx], look, hand)
				end
			end
			local info = watchConfig(tool)
			if info then
				if tool ~= lastTool then combo, lastTool = 0, tool end
				combo = combo % info.Max + 1
				if info.Name then
					pcall(info.Remote.FireServer, info.Remote, info.Name, combo)
				else
					pcall(info.Remote.FireServer, info.Remote, combo)
				end
			end
		end
		task.wait(B.NoCooldown and (tonumber(B.NoCoolRate) or 0.01) or 0.03)
	end
end)

function farm.SetBounty(on)
	farm.Bounty.On = on
	bountyst.weaponIdx, bountyst.swapAt = 0, 0
	bountyst.nodmg, bountyst.tgTgt, bountyst.tgHp, bountyst.tgSince = {}, nil, nil, nil
	bountyst.hopCycle = 0
	bountyst.target, bountyst.noTargetSince, bountyst.fleeUntil = nil, nil, 0
	bountyst.lastHp, bountyst.hitAt, bountyst.warned = nil, 0, false
	bountyst.hopAt, bountyst.lastPick = 0, 0
	if on then
		if farm.Aimbot and farm.Aimbot.On then farm.SetAimbot(false) end
		farm.SetEnabled(false)
		farm.Boss, farm.AllBosses = false, false
		forceMob = nil
		if farm.Fly then farm.SetFly(false) end
		farm.SkillSpam = false
	end
end

------------------------------------------------------------------
-- AIMBOT: auto target + macro skill spam
------------------------------------------------------------------
farm.Aimbot = {
	On = false,
	Mode = "near",
	Target = nil,
	Range = 800,
	Follow = false,
	FollowDist = 12,
	FollowBack = true,
	Face = true,
	LockCam = true,
	Weapons = { "近战", "剑术", "恶魔果实", "枪械" },
	Keys = { "Z", "X", "C", "V", "F" },
	KeysByKind = {
		["近战"] = { "Z", "X", "C", "V", "F" },
		["剑术"] = { "Z", "X", "C", "V", "F" },
		["恶魔果实"] = { "Z", "X", "C", "V", "F" },
		["枪械"] = { "Z", "X", "C", "V", "F" },
	},
	OnlyPvp = true,
	SkipNoPvp = true,
	Rotate = true,
	RotateKeys = true,
	M1 = true,
	NoCooldown = true,
	Interval = 0.02,
	SwapEvery = 0.5,
	Ken = true,
	Buso = true,
}

local aimst = { target = nil, lastPick = 0, lastKen = 0, lastBuso = 0, swapAt = 0, weaponIdx = 0, warned = false, nodmg = {}, watch = nil }

local function aimRoot(p)
	if not p or p == lp then return end
	local ch = p.Character
	if not ch then return end
	local hu = ch:FindFirstChildOfClass("Humanoid")
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	if hu and hrp and hu.Health > 0 then return hrp, hu end
end

local function pvpFromAttrs(inst)
	if not inst then return nil end
	local ok, attrs = pcall(function() return inst:GetAttributes() end)
	if ok and type(attrs) == "table" then
		for k, v in pairs(attrs) do
			local lk = tostring(k):lower()
			if lk:find("pvp", 1, true) then
				if type(v) == "boolean" then return v end
				if type(v) == "number" then return v ~= 0 end
				if type(v) == "string" then
					local s = v:lower()
					return not (s == "" or s == "false" or s == "0" or s == "off" or s == "none")
				end
			end
		end
	end
	return nil
end

local function pvpFromKids(rootObj, deep)
	if not rootObj then return nil end
	local ok, kids = pcall(function() return rootObj:GetChildren() end)
	if not ok or type(kids) ~= "table" then return nil end
	for _, o in ipairs(kids) do
		local ln = tostring(o.Name):lower()
		if ln:find("pvp", 1, true) then
			local okv, val = pcall(function() return o.Value end)
			if okv then
				if type(val) == "boolean" then return val end
				if type(val) == "number" then return val ~= 0 end
				if type(val) == "string" then
					local s = val:lower()
					return not (s == "" or s == "false" or s == "0" or s == "off" or s == "none")
				end
			end
		end
		if deep then
			local r = pvpFromKids(o, false)
			if r ~= nil then return r end
		end
	end
	return nil
end

local pvpCache = setmetatable({}, { __mode = "k" })

local function pvpFromGui(p)
	local ok, gui = pcall(function() return p:FindFirstChild("PlayerGui") end)
	if not ok or not gui then return nil end
	local found
	pcall(function()
		local obj = gui:FindFirstChild("PvP", true)
			or gui:FindFirstChild("PvPEnabled", true)
			or gui:FindFirstChild("Pvp", true)
			or gui:FindFirstChild("PVP", true)
		if obj then
			local okv, val = pcall(function() return obj.Value end)
			if okv and type(val) == "boolean" then
				found = val
			elseif okv and type(val) == "number" then
				found = val ~= 0
			else
				local oke, en = pcall(function() return obj.Enabled end)
				if oke and type(en) == "boolean" then found = en end
			end
		end
	end)
	return found
end

local function playerPvp(p)
	if not p then return nil end
	local now = os.clock()
	local hit = pvpCache[p]
	if hit and now - hit.t < 0.35 then return hit.v end
	local ch = p.Character
	local v = pvpFromAttrs(p)
	if v == nil then v = pvpFromKids(p, true) end
	if v == nil and ch then v = pvpFromAttrs(ch) end
	if v == nil and ch then v = pvpFromKids(ch, true) end
	if v == nil then v = pvpFromGui(p) end
	pvpCache[p] = { v = v, t = now }
	return v
end

farm.PlayerPvp = playerPvp

local function aimPick(myPos)
	local A = farm.Aimbot
	local maxD = tonumber(A.Range) or 800
	local onlyPvp = A.OnlyPvp ~= false
	if A.Mode == "manual" then
		local p = A.Target and Players:FindFirstChild(A.Target)
		if p == lp then return end
		if p and aimst.nodmg[p] and aimst.nodmg[p] > os.clock() then return end
		local r = aimRoot(p)
		if not r or (r.Position - myPos).Magnitude > maxD then return end
		if onlyPvp then
			local flag = playerPvp(p)
			if flag == false then return end
		end
		return p
	end
	local cand, anyKnown = {}, false
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and not (aimst.nodmg[p] and aimst.nodmg[p] > os.clock()) then
			local r, h = aimRoot(p)
			if r then
				local d = (r.Position - myPos).Magnitude
				if d <= maxD then
					local flag = onlyPvp and playerPvp(p) or nil
					if flag ~= nil then anyKnown = true end
					cand[#cand + 1] = { p = p, d = d, hp = h.Health, flag = flag }
				end
			end
		end
	end
	if onlyPvp then
		local keep = {}
		for _, e in ipairs(cand) do
			if e.flag == true or (e.flag == nil and not anyKnown) then
				keep[#keep + 1] = e
			end
		end
		cand = keep
	end
	local best, bestD, bestHp
	for _, e in ipairs(cand) do
		if A.Mode == "lowhp" then
			if not bestHp or e.hp < bestHp then best, bestD, bestHp = e.p, e.d, e.hp end
		elseif not best or e.d < bestD then
			best, bestD, bestHp = e.p, e.d, e.hp
		end
	end
	return best
end

local aimSkillCache = setmetatable({}, { __mode = "k" })

local function aimKeyList(kind)
	local A = farm.Aimbot
	local byKind = A.KeysByKind and kind and A.KeysByKind[kind]
	if byKind and #byKind > 0 then return byKind end
	return A.Keys or {}
end

local function aimSkills(tool, kind)
	local keyList = aimKeyList(kind)
	local keys = table.concat(keyList, ",")
	local hit = aimSkillCache[tool]
	if hit and hit.keys == keys then return hit.list end
	local list = {}
	local okS, setup = pcall(require, tool:FindFirstChild("SkillSetup"))
	local skills = okS and type(setup) == "table" and type(setup.Skills) == "table" and setup.Skills
	if skills then
		local m = tool:FindFirstChild("Mastery")
		m = m and tonumber(m.Value) or 0
		for _, key in ipairs(SKILL_KEYS) do
			local sk = skills[key]
			if table.find(keyList, key) and type(sk) == "table"
				and not tostring(sk.Name):find("Transform") and m >= (tonumber(sk.RequiredMastery) or 0) then
				local re = tool:FindFirstChild(type(sk.Remote) == "string" and sk.Remote or "RemoteEvent") or tool:FindFirstChild("Remote")
				if re and re:IsA("RemoteEvent") then
					list[#list + 1] = { Skill = sk, Remote = re, Id = sk.Identifier or key }
				end
			end
		end
	end
	aimSkillCache[tool] = { keys = keys, list = list }
	return list
end

local function fireAimSkill(it, look, hand)
	local sk, re = it.Skill, it.Remote
	local mode = sk.RemoteMode or "Release"
	if sk.Holdable then
		if mode == "Start" or mode == "Both" then pcall(re.FireServer, re, it.Id, true, look, hand) end
		if mode == "Release" or mode == "Both" then pcall(re.FireServer, re, it.Id, false, look, hand) end
	else
		pcall(re.FireServer, re, it.Id, look, hand)
	end
end

-- tracking: pick target + Ken / Buso upkeep
task.spawn(function()
	while alive do
		local A = farm.Aimbot
		if not A.On then
			aimst.target, aimst.warned, aimst.weaponIdx, aimst.swapAt = nil, false, 0, 0
			task.wait(0.2)
			continue
		end
		local c, hrp, hum = parts()
		if not (c and hrp and hum) then task.wait(0.2) continue end
		local now = os.clock()
		if A.Ken and farm.EnsureHaki then pcall(farm.EnsureHaki, "Ken") end
		if A.Buso and farm.EnsureHaki then pcall(farm.EnsureHaki, "Buso") end
		local t = aimst.target
		if t and not aimRoot(t) then t = nil end
		if t and aimst.nodmg[t] and aimst.nodmg[t] > now then t = nil end
		if not t or now - aimst.lastPick > 0.25 then
			aimst.lastPick = now
			t = aimPick(hrp.Position) or t
		end
		aimst.target = t
		task.wait(0.1)
	end
end)

-- movement: face / camera lock / chase behind the target
table.insert(conns, RunService.RenderStepped:Connect(function()
	local A = farm.Aimbot
	if not A.On then return end
	local tr = aimRoot(aimst.target)
	if not tr then return end
	local c, hrp, hum = parts()
	if not (c and hrp and hum) then return end
	if A.Follow then
		local goal = tr.Position + Vector3.new(0, 1.5, 0)
		local dist = (goal - hrp.Position).Magnitude
		local follow = tonumber(A.FollowDist) or 12
		if dist > follow + 2 then
			local np
			if A.FollowBack then
				np = tr.Position - tr.CFrame.LookVector * (follow + 4) + Vector3.new(0, 1.5, 0)
			else
				local step = math.min(dist - follow, math.max(dist * 0.5, 50))
				np = hrp.Position + (goal - hrp.Position).Unit * step
			end
			local lookAt = Vector3.new(goal.X, np.Y, goal.Z)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			if (lookAt - np).Magnitude > 1 then
				hrp.CFrame = CFrame.lookAt(np, lookAt)
			else
				hrp.CFrame = CFrame.new(np)
			end
		end
	end
	if A.Face then
		local flat = Vector3.new(tr.Position.X, hrp.Position.Y, tr.Position.Z)
		if (flat - hrp.Position).Magnitude > 1.5 then
			hrp.CFrame = CFrame.lookAt(hrp.Position, flat)
		end
	end
	if A.LockCam then
		local cam = workspace.CurrentCamera
		if cam and (cam.CFrame.Position - tr.Position).Magnitude > 1 then
			pcall(function() cam.CFrame = CFrame.lookAt(cam.CFrame.Position, tr.Position) end)
		end
	end
end))

-- attack loop: weapon swap + skill rotation + M1 combo
task.spawn(function()
	local combos, lastTool, keyIdx = 0, nil, 0
	while alive do
		local A = farm.Aimbot
		local t = aimst.target
		if not (A.On and t) then task.wait(0.05) continue end
		local c, hrp, hum = parts()
		local tr, thum = aimRoot(t)
		if not (c and hrp and hum and tr) then task.wait(0.05) continue end
		if (tr.Position - hrp.Position).Magnitude > (tonumber(A.Range) or 800) + 60 then task.wait(0.05) continue end

		local w = aimst.watch
		if not w or w.p ~= t then
			w = { p = t, hp = thum and thum.Health or 0, busy = 0 }
			aimst.watch = w
		elseif thum then
			if thum.Health < (w.hp or 0) - 0.01 then
				w.hp = thum.Health
				w.busy = 0
				aimst.nodmg[t] = nil
			elseif thum.Health > (w.hp or 0) + 0.01 then
				w.hp = thum.Health
			end
		end

		local kinds = #A.Weapons > 0 and A.Weapons or { "近战" }
		local kind = kinds[1]
		if A.Rotate then
			local now = os.clock()
			if aimst.weaponIdx == 0 or now - aimst.swapAt > (tonumber(A.SwapEvery) or 1.5) then
				aimst.weaponIdx = aimst.weaponIdx % #kinds + 1
				aimst.swapAt = now
			end
			kind = kinds[aimst.weaponIdx] or kinds[1]
		end

		local tool, toolBp = findFarmTool(c, kind)
		if not tool and toolBp then
			pcall(hum.EquipTool, hum, toolBp)
			local t0 = os.clock()
			repeat
				task.wait(0.01)
				tool = (toolBp.Parent == c) and toolBp or c:FindFirstChild(toolBp.Name)
			until tool or os.clock() - t0 > 0.35
			if not tool then
				tool = findFarmTool(c, kind)
			end
		end
		if not tool then
			if not aimst.warned then
				aimst.warned = true
				notify("没有可用的武器")
			end
			task.wait(0.05)
			continue
		end
		aimst.warned = false
		if A.NoCooldown then applyNoCooldown(tool) end

		local hand = (c:FindFirstChild("RightHand") or hrp).Position
		local look = (tr.Position - hand).Magnitude > 0.1 and (tr.Position - hand).Unit or hrp.CFrame.LookVector

		local list = aimSkills(tool, kind)
		if #list > 0 then
			if A.RotateKeys then
				local n = A.NoCooldown and #list or 1
				for _ = 1, n do
					keyIdx = keyIdx % #list + 1
					fireAimSkill(list[keyIdx], look, hand)
				end
			else
				for i = 1, #list do fireAimSkill(list[i], look, hand) end
			end
		elseif tool.ToolTip == "Gun" then
			local re = tool:FindFirstChild("Remote") or tool:FindFirstChild("RemoteEvent")
			if re then pcall(re.FireServer, re, "Z", false, tr.Position) end
		end
		if A.M1 then
			local info = watchConfig(tool)
			if info and info.Remote then
				if tool ~= lastTool then combos, lastTool = 0, tool end
				combos = combos % (info.Max or 3) + 1
				if info.Name then
					pcall(info.Remote.FireServer, info.Remote, info.Name, combos)
				else
					pcall(info.Remote.FireServer, info.Remote, combos)
				end
			end
		end
		if aimst.watch and thum and A.SkipNoPvp ~= false then
			aimst.watch.busy = (aimst.watch.busy or 0) + (tonumber(A.Interval) or 0.02)
			if aimst.watch.busy >= 2.5 and thum.Health >= (aimst.watch.hp or 0) - 0.001 then
				local nowS = os.clock()
				aimst.nodmg[t] = nowS + 20
				aimst.target, aimst.watch, aimst.lastPick = nil, nil, 0
				if not aimst.lastSkipNote or nowS - aimst.lastSkipNote > 10 then
					aimst.lastSkipNote = nowS
					notify("跳过打不了的人: " .. tostring(t.Name))
				end
			end
		end
		task.wait(tonumber(A.Interval) or 0.02)
	end
end)

function farm.SetAimbot(on)
	farm.Aimbot.On = on
	aimst.target, aimst.warned, aimst.weaponIdx, aimst.swapAt = nil, false, 0, 0
	if on then
		if farm.Bounty.On then farm.SetBounty(false) end
		if farm.Enabled then farm.SetEnabled(false) end
		farm.Boss, farm.AllBosses = false, false
		farm.SkillSpam = false
		if farm.Fly then farm.SetFly(false) end
	end
end

local Window
local STAT_OPTIONS = { "近战", "防御", "剑术", "枪械", "恶魔果实" }
local CREDIT = "钦 chin rak meena"

local function pick(v)
	if type(v) == "table" then return v[1] end
	return v
end

local HAKI_KEY_OPTIONS = { "E", "J", "R", "T", "Y", "U", "I", "F", "G", "H", "Q", "K", "L", "Z", "X", "C", "V", "B", "N", "M" }

------------------------------------------------------------------
-- SETTINGS AUTO-SAVE / AUTO-LOAD / AUTO-RUN
------------------------------------------------------------------
farm.AutoSave = true
farm.AutoRun = true

local Settings = {}
Settings.File = "ChinrakHub/settings.json"

local SETTINGS_KEYS = {
	"Enabled", "Gacha", "Fly", "FlySpeed", "Saber", "Yoru", "RandomFruit", "NoWater",
	"AutoChest", "AutoExp", "AutoFruit", "AutoStore", "AutoStat",
	"AutoBuso", "AutoKen", "Speed", "WalkSpeed", "Jump", "JumpPower", "Noclip", "WaterWalk",
	"WeaponType", "SpamWeapon", "SkillSpam", "BossName", "Boss", "AllBosses",
	"AutoSave", "AutoRun", "KenKey", "BusoKey",
}

local function settingsClean(v)
	local t = type(v)
	if t == "number" or t == "string" or t == "boolean" then return v end
	if t == "table" then
		local out = {}
		for k, val in pairs(v) do
			if type(k) == "string" or type(k) == "number" then
				local val2 = settingsClean(val)
				if val2 ~= nil then out[k] = val2 end
			end
		end
		return out
	end
	return nil
end

function Settings.Snapshot()
	local data = { version = 2, farm = {}, bounty = {}, aimbot = {}, faction = {} }
	for _, k in ipairs(SETTINGS_KEYS) do
		local v = settingsClean(farm[k])
		if v ~= nil then data.farm[k] = v end
	end
	data.farm.StatPoints = settingsClean(farm.StatPoints)
	data.farm.SpamKeys = settingsClean(farm.SpamKeys)
	data.bounty = settingsClean(farm.Bounty)
	data.aimbot = settingsClean(farm.Aimbot)
	data.faction = {
		Auto = farm.Faction and farm.Faction.Auto,
		Choice = farm.Faction and farm.Faction.Choice,
	}
	return data
end

function Settings.Save()
	local okE, encoded = pcall(function() return HttpService:JSONEncode(Settings.Snapshot()) end)
	if not okE or type(encoded) ~= "string" then return false end
	local ok = pcall(function()
		if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("ChinrakHub") then
			makefolder("ChinrakHub")
		end
		writefile(Settings.File, encoded)
	end)
	if ok then Settings.Last = encoded end
	return ok
end

local function settingsKeyList(list, allowEmpty)
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, key in ipairs(SKILL_KEYS) do
		if table.find(list, key) then out[#out + 1] = key end
	end
	if #out == 0 and not allowEmpty then return nil end
	return out
end

local function settingsWeaponList(list)
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		if table.find(list, name) then out[#out + 1] = name end
	end
	if #out == 0 then return nil end
	return out
end

function Settings.Load()
	local okRead, raw = pcall(function() return readfile(Settings.File) end)
	if not okRead or type(raw) ~= "string" or raw == "" then return false end
	local okDec, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not okDec or type(data) ~= "table" then return false end

	local df = type(data.farm) == "table" and data.farm or {}
	for _, k in ipairs(SETTINGS_KEYS) do
		local v = df[k]
		if v ~= nil and type(farm[k]) == type(v) and type(v) ~= "table" then
			farm[k] = v
		end
	end
	if type(df.StatPoints) == "table" then
		local out = {}
		for _, name in ipairs(STAT_OPTIONS) do
			if table.find(df.StatPoints, name) then out[#out + 1] = name end
		end
		if #out > 0 then farm.StatPoints = out end
	end
	local spk = settingsKeyList(df.SpamKeys)
	if spk then farm.SpamKeys = spk end

	local db = type(data.bounty) == "table" and data.bounty or {}
	local B = farm.Bounty
	for k, v in pairs(db) do
		if type(k) == "string" and B[k] ~= nil and type(B[k]) ~= "table" and type(v) == type(B[k]) then
			B[k] = v
		end
	end
	local bw = settingsWeaponList(db.Weapons)
	if bw then B.Weapons = bw end
	if type(db.KeysByKind) == "table" then
		for _, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
			local list = settingsKeyList(db.KeysByKind[name], true)
			if list and #list > 0 then B.KeysByKind[name] = list end
		end
	end
	local bk = settingsKeyList(db.Keys)
	if bk then B.Keys = bk end

	local da = type(data.aimbot) == "table" and data.aimbot or {}
	local A = farm.Aimbot
	for k, v in pairs(da) do
		if type(k) == "string" and A[k] ~= nil and type(A[k]) ~= "table" and type(v) == type(A[k]) then
			A[k] = v
		end
	end
	local aw = settingsWeaponList(da.Weapons)
	if aw then A.Weapons = aw end
	if type(da.KeysByKind) == "table" then
		for _, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
			local list = settingsKeyList(da.KeysByKind[name], true)
			if list and #list > 0 then A.KeysByKind[name] = list end
		end
	end
	local ak = settingsKeyList(da.Keys)
	if ak then A.Keys = ak end

	local dfa = type(data.faction) == "table" and data.faction or {}
	if type(dfa.Auto) == "boolean" then farm.Faction.Auto = dfa.Auto end
	if dfa.Choice == "Pirate" or dfa.Choice == "Marine" then farm.Faction.Choice = dfa.Choice end
	return true
end

function Settings.AutoResume()
	if farm.Enabled then pcall(farm.SetEnabled, true) end
	if farm.Bounty and farm.Bounty.On then pcall(farm.SetBounty, true) end
	if farm.Aimbot and farm.Aimbot.On then pcall(farm.SetAimbot, true) end
	if farm.Fly then pcall(farm.SetFly, true) end
	if farm.Saber then pcall(farm.SetSaber, true) end
	if farm.Yoru then pcall(farm.SetYoru, true) end
	if farm.Gacha then pcall(farm.SetGacha, true) end
	if farm.RandomFruit then pcall(farm.SetRandomFruit, true) end
	if farm.NoWater then pcall(farm.SetNoWater, true) end
end

function farm.QueueAutoRun()
	if type(queue_on_teleport) ~= "function" then return false end
	local src
	local okInfo, info = pcall(function()
		if type(debug.getinfo) == "function" then return debug.getinfo(1, "s") end
		return debug.info(1, "s")
	end)
	if okInfo and type(info) == "table" and type(info.source) == "string" then
		local s = info.source
		if s:sub(1, 1) == "@" then
			local okR, content = pcall(readfile, s:sub(2))
			if okR and type(content) == "string" and #content > 500 then src = content end
		end
	end
	if not src then
		for _, path in ipairs({ "ChinrakHub.lua", "ChinrakHub_fixed.lua", "ChinrakHub_v4.lua" }) do
			local okR, content = pcall(readfile, path)
			if okR and type(content) == "string" and #content > 500 then
				src = content
				break
			end
		end
	end
	if not src then return false end
	return pcall(queue_on_teleport, src)
end

task.spawn(function()
	task.wait(2)
	while alive do
		if farm.AutoSave then
			local okE, encoded = pcall(function() return HttpService:JSONEncode(Settings.Snapshot()) end)
			if okE and type(encoded) == "string" then
				if Settings.Last == nil or encoded ~= Settings.Last then
					Settings.Save()
				end
			end
		end
		task.wait(2)
	end
end)

local PHOTO_B64 = {
	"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"
}

local function decodeB64(s)
	local map = {}
	local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #abc do map[abc:byte(i)] = i - 1 end
	local buf, k, n = {}, 0, #s
	local i = 1
	while i <= n do
		local a, b, c, d = s:byte(i, i + 3)
		if not a or a == 61 then break end
		local n1, n2 = map[a], b and map[b]
		if not n1 or not n2 then break end
		local n3 = c and c ~= 61 and map[c] or nil
		local n4 = d and d ~= 61 and map[d] or nil
		k = k + 1
		buf[k] = string.char(n1 * 4 + math.floor(n2 / 16))
		if n3 then
			k = k + 1
			buf[k] = string.char((n2 % 16) * 16 + math.floor(n3 / 4))
			if n4 then
				k = k + 1
				buf[k] = string.char((n3 % 4) * 64 + n4)
			end
		end
		i = i + 4
	end
	return table.concat(buf)
end

local BG_ASSETS = {}
do
	local asset = getcustomasset or getsynasset
	if writefile and asset then
		local function resolve(fname)
			local tries = { fname, "workspace/" .. fname, "ChinrakHub/" .. fname }
			pcall(function()
				local ws = getworkspace and getworkspace()
				if type(ws) == "string" then
					table.insert(tries, ws .. "/" .. fname)
					table.insert(tries, ws .. "\\" .. fname)
				end
			end)
			for _, p in ipairs(tries) do
				local okc, res = pcall(asset, p)
				if okc and type(res) == "string" and #res > 0 then return res end
			end
		end
		for i = 1, #PHOTO_B64 do
			local fname = "chinrak_bg_" .. i .. ".jpg"
			local ok = pcall(function()
				writefile(fname, decodeB64(PHOTO_B64[i]))
			end)
			if ok then
				local res = resolve(fname)
				if res then BG_ASSETS[#BG_ASSETS + 1] = res end
			end
		end
	end
end
local BG_ASSET = BG_ASSETS[1]

local function buildUI()
	local win = WindUI:CreateWindow({
		Title = "Chinrak Hub",
		Author = "@chinkubb",
		Folder = "ChinrakHub",
		Size = UDim2.fromOffset(640, 480),
		MinSize = Vector2.new(480, 340),
		Theme = _G.UiTheme or "Sakura",
		Acrylic = false,
		SideBarWidth = 180,
		Background = BG_ASSETS[1] or BG_ASSET,
		BackgroundImageTransparency = 0.35,
		Font = "ComicNeueAngular",
		ToggleKey = Enum.KeyCode[_G.UIToggleKey or "G"] or Enum.KeyCode.G,
		User = { Enabled = true },
		OpenButton = {
			Title = "Chinrak Hub",
			CornerRadius = UDim.new(1, 0),
			StrokeThickness = 2,
			Enabled = true,
			OnlyMobile = false,
			Draggable = true,
		},
	})

	local AnnounceTab = win:Tab({ Title = T("公告") })
	local Farming = win:Tab({ Title = T("刷怪") })
	local FarmTab = Farming:SubTab({ Title = T("刷怪") })
	local Player = win:Tab({ Title = T("玩家") })
	local LocalPlayerTab = Player:SubTab({ Title = T("玩家") })
	local Teleport = win:Tab({ Title = T("传送") })
	local TeleportTab = Teleport:SubTab({ Title = T("传送") })
	local Shop = win:Tab({ Title = T("商店") })
	local ShopTab = Shop:SubTab({ Title = T("商店") })
	local Misc = win:Tab({ Title = T("其他") })
	local OtherTab = Misc:SubTab({ Title = T("其他") })
	local Bounty = win:Tab({ Title = T("自动赏金") })
	local BountyTab = Bounty:SubTab({ Title = T("自动赏金") })

	local loveCardCfg = {
		Title = "Chinrak Hub ❤️",
		Desc = "credit: " .. CREDIT,
		Buttons = {
			{
				Title = "❤️ " .. CREDIT,
				Callback = function() notify(CREDIT) end,
			},
		},
	}
	if BG_ASSET then
		loveCardCfg.Thumbnail = BG_ASSET
		loveCardCfg.ThumbnailSize = 150
	end
	local LoveCard = AnnounceTab:Paragraph(loveCardCfg)

	AnnounceTab:Dropdown({
		Title = "语言 / Language",
		Values = Lang.Labels(),
		Value = Lang.Names[Lang.Code],
		Callback = function(v)
			local code = Lang.CodeOf(type(v) == "table" and v[1] or v)
			if code and code ~= Lang.Code then task.delay(0.2, farm.SetLanguage, code) end
		end,
	})

	local weaponShown, weaponBack = {}, {}
	for i, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		weaponShown[i] = T(name)
		weaponBack[weaponShown[i]] = name
	end
	FarmTab:Dropdown({
		Title = T("刷怪武器"),
		Values = weaponShown,
		Value = T(farm.WeaponType),
		Callback = function(v)
			local name = weaponBack[pick(v)] or pick(v)
			if WEAPON_TIP[name] then farm.WeaponType = name end
		end,
	})

	FarmTab:Toggle({
		Title = T("自动刷级"),
		Value = farm.Enabled,
		Callback = function(v) farm.SetEnabled(v) end,
	})

	FarmTab:Toggle({
		Title = T("自动开宝箱"),
		Value = farm.AutoChest,
		Callback = function(v) farm.AutoChest = v end,
	})

	controls.Saber = FarmTab:Toggle({
		Title = T("自动Saber任务"),
		Value = farm.Saber,
		Callback = function(v) farm.SetSaber(v) end,
	})

	FarmTab:Toggle({
		Title = T("自动购买2倍经验"),
		Value = farm.AutoExp,
		Callback = function(v) farm.AutoExp = v end,
	})

	local spamShown, spamBack = {}, {}
	for i, name in ipairs({ "近战", "恶魔果实", "剑术" }) do
		spamShown[i] = T(name)
		spamBack[spamShown[i]] = name
	end
	FarmTab:Dropdown({
		Title = T("技能武器"),
		Values = spamShown,
		Value = T(farm.SpamWeapon),
		Callback = function(v)
			local name = spamBack[pick(v)] or pick(v)
			if WEAPON_TIP[name] then farm.SpamWeapon = name end
		end,
	})

	FarmTab:Dropdown({
		Title = T("选择技能"),
		Values = SKILL_KEYS,
		Value = farm.SpamKeys,
		Multi = true,
		Callback = function(v)
			local list = type(v) == "table" and v or { v }
			local out = {}
			for _, key in ipairs(SKILL_KEYS) do
				if table.find(list, key) then table.insert(out, key) end
			end
			farm.SpamKeys = out
		end,
	})

	FarmTab:Toggle({
		Title = T("技能无限释放"),
		Value = farm.SkillSpam,
		Callback = function(v) farm.SkillSpam = v end,
	})

	controls.Yoru = FarmTab:Toggle({
		Title = T("自动黑刀 V2"),
		Value = farm.Yoru,
		Callback = function(v) farm.SetYoru(v) end,
	})

	FarmTab:Dropdown({
		Title = T("选择 Boss"),
		Values = BOSSES,
		Value = farm.BossName,
		Callback = function(v) farm.BossName = pick(v) or farm.BossName end,
	})

	FarmTab:Toggle({
		Title = T("刷选定的 Boss"),
		Value = farm.Boss,
		Callback = function(v) farm.Boss = v target, waitPos = nil, nil end,
	})

	FarmTab:Toggle({
		Title = T("刷所有已刷新的 Boss"),
		Value = farm.AllBosses,
		Callback = function(v) farm.AllBosses = v target, waitPos = nil, nil end,
	})

	FarmTab:Toggle({
		Title = T("自动捡果实"),
		Value = farm.AutoFruit,
		Callback = function(v) farm.AutoFruit = v end,
	})

	FarmTab:Toggle({
		Title = T("自动存果实"),
		Value = farm.AutoStore,
		Callback = function(v) farm.AutoStore = v end,
	})

	local shown, back = {}, {}
	for i, name in ipairs(STAT_OPTIONS) do
		shown[i] = T(name)
		back[shown[i]] = name
	end
	local selected = {}
	for i, name in ipairs(farm.StatPoints) do selected[i] = T(name) end
	LocalPlayerTab:Dropdown({
		Title = T("选择添加的点数"),
		Values = shown,
		Value = selected,
		Multi = true,
		Callback = function(v)
			local list = type(v) == "table" and v or { v }
			local out = {}
			for i, x in ipairs(list) do out[i] = back[x] or x end
			farm.StatPoints = out
		end,
	})

	LocalPlayerTab:Toggle({
		Title = T("自动加点"),
		Value = farm.AutoStat,
		Callback = function(v) farm.AutoStat = v end,
	})

	LocalPlayerTab:Toggle({
		Title = T("飞行"),
		Value = farm.Fly,
		Callback = function(v) farm.SetFly(v) end,
	})

	LocalPlayerTab:Slider({
		Title = T("飞行速度"),
		Value = { Min = 500, Max = 2000, Default = farm.FlySpeed },
		Step = 50,
		Callback = function(v) farm.FlySpeed = tonumber(v) or farm.FlySpeed end,
	})

	LocalPlayerTab:Toggle({
		Title = T("防水伤害"),
		Value = farm.NoWater,
		Callback = function(v) farm.SetNoWater(v) end,
	})

	LocalPlayerTab:Toggle({
		Title = T("自动武装色"),
		Value = farm.AutoBuso,
		Callback = function(v) farm.AutoBuso = v end,
	})

	LocalPlayerTab:Toggle({
		Title = T("自动见闻色"),
		Value = farm.AutoKen,
		Callback = function(v) farm.AutoKen = v end,
	})

	LocalPlayerTab:Toggle({
		Title = T("自定义移速"),
		Value = farm.Speed,
		Callback = function(v) farm.Speed = v end,
	})

	LocalPlayerTab:Slider({
		Title = T("移速"),
		Value = { Min = 16, Max = 300, Default = farm.WalkSpeed },
		Step = 1,
		Callback = function(v) farm.WalkSpeed = tonumber(v) or farm.WalkSpeed end,
	})

	LocalPlayerTab:Toggle({
		Title = T("自定义跳跃"),
		Value = farm.Jump,
		Callback = function(v) farm.Jump = v end,
	})

	LocalPlayerTab:Slider({
		Title = T("跳跃力"),
		Value = { Min = 50, Max = 500, Default = farm.JumpPower },
		Step = 5,
		Callback = function(v) farm.JumpPower = tonumber(v) or farm.JumpPower end,
	})

	LocalPlayerTab:Toggle({
		Title = T("穿墙"),
		Value = farm.Noclip,
		Callback = function(v) farm.Noclip = v end,
	})

	LocalPlayerTab:Toggle({
		Title = T("水上行走"),
		Value = farm.WaterWalk,
		Callback = function(v) farm.WaterWalk = v end,
	})

	ShopTab:Paragraph({
		Title = T("购买霸气"),
		Buttons = {
			{ Title = T("月步 (Geppo)") .. " $10,000", Callback = function() farm.BuyAbility("Geppo") end },
			{ Title = T("武装色 (Buso)") .. " $25,000", Callback = function() farm.BuyAbility("Buso") end },
			{ Title = T("瞬步 (Flash Step)") .. " $100,000", Callback = function() farm.BuyAbility("FlashStep") end },
			{ Title = T("见闻色 (Ken)") .. " $750,000", Callback = function() farm.BuyKen() end },
		},
	})

	ShopTab:Paragraph({
		Title = T("格斗方式"),
		Buttons = {
			{ Title = "Black Leg $150,000", Callback = function() farm.BuyStyle("Black Leg") end },
			{ Title = "Electric $500,000", Callback = function() farm.BuyStyle("Electric") end },
			{ Title = "Water Kung Fu $750,000", Callback = function() farm.BuyStyle("Water Kung Fu") end },
		},
	})

	local function weaponButtons(list, remoteName)
		local buttons = {}
		for _, item in ipairs(list) do
			local name = item[1]
			table.insert(buttons, {
				Title = name .. " " .. money(item[2]),
				Callback = function() farm.BuyWeapon(remoteName, name) end,
			})
		end
		return buttons
	end

	ShopTab:Paragraph({ Title = T("刀剑"), Buttons = weaponButtons(SWORDS, "SwordDealerRequest") })
	ShopTab:Paragraph({ Title = T("枪"), Buttons = weaponButtons(GUNS, "GunDealerRequest") })

	local accButtons = {}
	for _, item in ipairs(ACCESSORIES) do
		table.insert(accButtons, {
			Title = item[1] .. " " .. money(item[2]),
			Callback = function() farm.BuyAccessory(item) end,
		})
	end
	table.insert(accButtons, { Title = T("2倍经验 (50 candy)"), Callback = function() farm.BuyDoubleExp() end })
	ShopTab:Paragraph({ Title = T("配件"), Buttons = accButtons })

	local ownedSword, ownedGun
	local swordDrop = ShopTab:Dropdown({
		Title = T("已有的刀"),
		Values = {},
		Callback = function(v) ownedSword = pick(v) end,
	})
	local gunDrop = ShopTab:Dropdown({
		Title = T("已有的枪"),
		Values = {},
		Callback = function(v) ownedGun = pick(v) end,
	})
	local function refreshOwned()
		local swords, guns = farm.Inventory()
		pcall(function() swordDrop:Refresh(swords) end)
		pcall(function() gunDrop:Refresh(guns) end)
	end
	ShopTab:Paragraph({
		Title = T("装备已有的刀枪"),
		Buttons = {
			{ Title = T("装备刀"), Callback = function() farm.EquipOwned(ownedSword, false) end },
			{ Title = T("装备枪"), Callback = function() farm.EquipOwned(ownedGun, true) end },
			{ Title = T("刷新"), Callback = refreshOwned },
		},
	})
	task.spawn(refreshOwned)

	local islandNames = {}
	for i, isl in ipairs(ISLANDS) do islandNames[i] = isl[1] end
	local island, npc, player = islandNames[1], nil, nil
	TeleportTab:Dropdown({
		Title = T("岛屿"),
		Values = islandNames,
		Value = island,
		Callback = function(v) island = pick(v) or island end,
	})
	TeleportTab:Button({ Title = T("传送到岛屿"), Callback = function() farm.TeleportIsland(island) end })

	local npcDrop = TeleportTab:Dropdown({
		Title = "NPC",
		Values = farm.NPCList(),
		Callback = function(v) npc = pick(v) end,
	})
	TeleportTab:Paragraph({
		Title = T("传送到 NPC"),
		Buttons = {
			{ Title = T("传送"), Callback = function() farm.TeleportNPC(npc) end },
			{ Title = T("刷新"), Callback = function() pcall(function() npcDrop:Refresh(farm.NPCList()) end) end },
		},
	})

	local playerDrop = TeleportTab:Dropdown({
		Title = T("玩家"),
		Values = farm.PlayerList(),
		Callback = function(v) player = pick(v) end,
	})
	TeleportTab:Paragraph({
		Title = T("传送到玩家"),
		Buttons = {
			{ Title = T("传送"), Callback = function() farm.TeleportPlayer(player) end },
			{ Title = T("刷新"), Callback = function() pcall(function() playerDrop:Refresh(farm.PlayerList()) end) end },
		},
	})

	OtherTab:Paragraph({
		Title = T("换服"),
		Buttons = {
			{ Title = T("重新加入"), Callback = function() farm.Rejoin() end },
			{ Title = T("随机换服"), Callback = function() farm.ServerHop(false) end },
			{ Title = T("换到人少的服"), Callback = function() farm.ServerHop(true) end },
		},
	})

	OtherTab:Toggle({
		Title = T("自动保存设置"),
		Value = farm.AutoSave,
		Callback = function(v) farm.AutoSave = v end,
	})

	OtherTab:Toggle({
		Title = T("自动运行脚本"),
		Value = farm.AutoRun,
		Callback = function(v)
			farm.AutoRun = v
			if v then pcall(farm.QueueAutoRun) end
		end,
	})

	OtherTab:Button({
		Title = T("保存设置"),
		Callback = function()
			local ok = Settings.Save()
			notify(ok and "设置已保存" or "保存失败")
		end,
	})

	OtherTab:Toggle({
		Title = T("自动选择阵营"),
		Value = farm.Faction.Auto,
		Callback = function(v) farm.Faction.Auto = v end,
	})

	local factionShown, factionBack = {}, {}
	for i, pair in ipairs({ { "Pirate", "海盗" }, { "Marine", "海军" } }) do
		local label = T(pair[2])
		factionShown[i] = label
		factionBack[label] = pair[1]
	end
	OtherTab:Dropdown({
		Title = T("选择阵营"),
		Values = factionShown,
		Value = T(farm.Faction.Choice == "Marine" and "海军" or "海盗"),
		Callback = function(v)
			local name = factionBack[pick(v)] or pick(v)
			if name == "Pirate" or name == "Marine" then farm.Faction.Choice = name end
		end,
	})

	OtherTab:Paragraph({
		Title = T("立即选择阵营"),
		Buttons = {
			{ Title = T("立即选择阵营"), Callback = function() farm.FactionChooseNow() end },
			{ Title = T("调试阵营"), Callback = function() farm.FactionDebug() end },
		},
	})

	OtherTab:Toggle({
		Title = T("自动抽果"),
		Value = farm.RandomFruit,
		Callback = function(v) farm.SetRandomFruit(v) end,
	})

	controls.Gacha = OtherTab:Toggle({
		Title = T("自动用candy抽果"),
		Value = farm.Gacha,
		Callback = function(v) farm.SetGacha(v) end,
	})

	controls.Bounty = BountyTab:Toggle({
		Title = T("自动赏金"),
		Value = farm.Bounty.On,
		Callback = function(v) farm.SetBounty(v) end,
	})

	BountyTab:Slider({
		Title = T("等级下限"),
		Value = { Min = 1, Max = 2600, Default = farm.Bounty.MinLv },
		Step = 10,
		Callback = function(v) farm.Bounty.MinLv = tonumber(v) or farm.Bounty.MinLv end,
	})

	BountyTab:Slider({
		Title = T("等级上限"),
		Value = { Min = 1, Max = 2600, Default = farm.Bounty.MaxLv },
		Step = 10,
		Callback = function(v) farm.Bounty.MaxLv = tonumber(v) or farm.Bounty.MaxLv end,
	})

	BountyTab:Slider({
		Title = T("最大等级差"),
		Value = { Min = 0, Max = 1000, Default = farm.Bounty.DiffMax },
		Step = 10,
		Callback = function(v) farm.Bounty.DiffMax = tonumber(v) or farm.Bounty.DiffMax end,
	})

	local bwShown, bwBack = {}, {}
	for i, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		bwShown[i] = T(name)
		bwBack[bwShown[i]] = name
	end
	local bwValue = {}
	for _, name in ipairs(farm.Bounty.Weapons or {}) do
		bwValue[#bwValue + 1] = T(name)
	end
	BountyTab:Dropdown({
		Title = T("赏金武器"),
		Values = bwShown,
		Value = bwValue,
		Multi = true,
		Callback = function(v)
			local list = type(v) == "table" and v or { v }
			local out = {}
			for _, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
				if table.find(list, bwBack[name]) or table.find(list, T(name)) or table.find(list, name) then
					out[#out + 1] = name
				end
			end
			if #out > 0 then farm.Bounty.Weapons = out end
		end,
	})

	BountyTab:Toggle({
		Title = T("换武器"),
		Value = farm.Bounty.Rotate,
		Callback = function(v) farm.Bounty.Rotate = v end,
	})

	BountyTab:Slider({
		Title = T("换武器间隔"),
		Value = { Min = 0.05, Max = 5, Default = farm.Bounty.SwapEvery },
		Step = 0.05,
		Callback = function(v) farm.Bounty.SwapEvery = tonumber(v) or farm.Bounty.SwapEvery end,
	})

	BountyTab:Toggle({
		Title = T("轮换技能按键"),
		Value = farm.Bounty.RotateKeys,
		Callback = function(v) farm.Bounty.RotateKeys = v end,
	})

	local BOUNTY_KIND_LABEL = {
		["近战"] = "近战技能按键",
		["剑术"] = "剑术技能按键",
		["恶魔果实"] = "恶魔果实技能按键",
		["枪械"] = "枪械技能按键",
	}
	if type(farm.Bounty.KeysByKind) ~= "table" then farm.Bounty.KeysByKind = {} end
	for _, kindName in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		local kn = kindName
		if type(farm.Bounty.KeysByKind[kn]) ~= "table" then
			farm.Bounty.KeysByKind[kn] = { "Z", "X" }
		end
		BountyTab:Dropdown({
			Title = T(BOUNTY_KIND_LABEL[kn]),
			Values = SKILL_KEYS,
			Value = farm.Bounty.KeysByKind[kn],
			Multi = true,
			Callback = function(v)
				local list = type(v) == "table" and v or { v }
				local out = {}
				for _, key in ipairs(SKILL_KEYS) do
					if table.find(list, key) then out[#out + 1] = key end
				end
				farm.Bounty.KeysByKind[kn] = out
			end,
		})
	end

	BountyTab:Toggle({
		Title = T("自动见闻色"),
		Value = farm.Bounty.Ken,
		Callback = function(v) farm.Bounty.Ken = v end,
	})

	BountyTab:Toggle({
		Title = T("自动武装色"),
		Value = farm.Bounty.Buso,
		Callback = function(v) farm.Bounty.Buso = v end,
	})

	BountyTab:Toggle({
		Title = T("仅 PvP 目标"),
		Value = farm.Bounty.OnlyPvp,
		Callback = function(v) farm.Bounty.OnlyPvp = v end,
	})

	BountyTab:Toggle({
		Title = T("自动跳过打不了的人"),
		Value = farm.Bounty.SkipNoPvp,
		Callback = function(v) farm.Bounty.SkipNoPvp = v end,
	})

	BountyTab:Slider({
		Title = T("定时换服(秒)"),
		Value = { Min = 0, Max = 600, Default = farm.Bounty.HopEvery },
		Step = 10,
		Callback = function(v)
			farm.Bounty.HopEvery = tonumber(v) or farm.Bounty.HopEvery
			bountyst.hopCycle = 0
		end,
	})

	BountyTab:Dropdown({
		Title = T("见闻色按键"),
		Values = HAKI_KEY_OPTIONS,
		Value = farm.KenKey,
		Callback = function(v) farm.KenKey = pick(v) or farm.KenKey end,
	})

	BountyTab:Dropdown({
		Title = T("武装色按键"),
		Values = HAKI_KEY_OPTIONS,
		Value = farm.BusoKey,
		Callback = function(v) farm.BusoKey = pick(v) or farm.BusoKey end,
	})

	BountyTab:Paragraph({
		Title = T("霸气"),
		Buttons = {
			{ Title = T("立即开启见闻色"), Callback = function() farm.ForceHaki("Ken") end },
			{ Title = T("立即开启武装色"), Callback = function() farm.ForceHaki("Buso") end },
		},
	})

	BountyTab:Slider({
		Title = T("飞行速度"),
		Value = { Min = 100, Max = 2000, Default = farm.Bounty.Speed },
		Step = 50,
		Callback = function(v) farm.Bounty.Speed = tonumber(v) or farm.Bounty.Speed end,
	})

	BountyTab:Slider({
		Title = T("瞬移距离"),
		Value = { Min = 50, Max = 1000, Default = farm.Bounty.WarpDist },
		Step = 50,
		Callback = function(v) farm.Bounty.WarpDist = tonumber(v) or farm.Bounty.WarpDist end,
	})

	BountyTab:Slider({
		Title = T("低血量逃跑 (%)"),
		Value = { Min = 5, Max = 90, Default = farm.Bounty.LowHp },
		Step = 5,
		Callback = function(v) farm.Bounty.LowHp = tonumber(v) or farm.Bounty.LowHp end,
	})

	BountyTab:Toggle({
		Title = T("被反击时逃跑"),
		Value = farm.Bounty.FleeHit,
		Callback = function(v) farm.Bounty.FleeHit = v end,
	})

	BountyTab:Slider({
		Title = T("无目标等待(秒)"),
		Value = { Min = 3, Max = 60, Default = farm.Bounty.HopWait },
		Step = 1,
		Callback = function(v) farm.Bounty.HopWait = tonumber(v) or farm.Bounty.HopWait end,
	})

	BountyTab:Toggle({
		Title = T("无目标自动换服"),
		Value = farm.Bounty.AutoHop,
		Callback = function(v) farm.Bounty.AutoHop = v end,
	})

	BountyTab:Toggle({
		Title = T("NoCooldown"),
		Value = farm.Bounty.NoCooldown,
		Callback = function(v) farm.Bounty.NoCooldown = v end,
	})

	BountyTab:Slider({
		Title = T("技能间隔(秒)"),
		Value = { Min = 0.01, Max = 0.2, Default = farm.Bounty.NoCoolRate },
		Step = 0.01,
		Callback = function(v) farm.Bounty.NoCoolRate = tonumber(v) or farm.Bounty.NoCoolRate end,
	})

	BountyTab:Button({
		Title = T("立即换服"),
		Callback = function() farm.ServerHop(false) end,
	})

	local Aimbot = win:Tab({ Title = T("自动锁敌") })
	local AimbotTab = Aimbot:SubTab({ Title = T("自动锁敌") })

	controls.Aimbot = AimbotTab:Toggle({
		Title = T("自动锁敌"),
		Value = farm.Aimbot.On,
		Callback = function(v) farm.SetAimbot(v) end,
	})

	local aimModeKeys = { near = "最近", lowhp = "血量最低", manual = "手动选择" }
	local aimModeShown, aimModeBack = {}, {}
	for i, k in ipairs({ "near", "lowhp", "manual" }) do
		local lbl = T(aimModeKeys[k])
		aimModeShown[i] = lbl
		aimModeBack[lbl] = k
	end
	AimbotTab:Dropdown({
		Title = T("目标方式"),
		Values = aimModeShown,
		Value = T(aimModeKeys[farm.Aimbot.Mode] or aimModeKeys.near),
		Callback = function(v)
			local k = aimModeBack[pick(v)]
			if k then farm.Aimbot.Mode = k end
		end,
	})

	local aimPlayerDrop = AimbotTab:Dropdown({
		Title = T("目标玩家"),
		Values = farm.PlayerList(),
		Callback = function(v) farm.Aimbot.Target = pick(v) end,
	})
	AimbotTab:Button({
		Title = T("刷新"),
		Callback = function() pcall(function() aimPlayerDrop:Refresh(farm.PlayerList()) end) end,
	})

	AimbotTab:Slider({
		Title = T("锁敌范围"),
		Value = { Min = 50, Max = 5000, Default = farm.Aimbot.Range },
		Step = 50,
		Callback = function(v) farm.Aimbot.Range = tonumber(v) or farm.Aimbot.Range end,
	})

	AimbotTab:Toggle({
		Title = T("追踪目标"),
		Value = farm.Aimbot.Follow,
		Callback = function(v) farm.Aimbot.Follow = v end,
	})
	AimbotTab:Toggle({
		Title = T("绕背(防被打)"),
		Value = farm.Aimbot.FollowBack,
		Callback = function(v) farm.Aimbot.FollowBack = v end,
	})
	AimbotTab:Slider({
		Title = T("追踪距离"),
		Value = { Min = 3, Max = 40, Default = farm.Aimbot.FollowDist },
		Step = 1,
		Callback = function(v) farm.Aimbot.FollowDist = tonumber(v) or farm.Aimbot.FollowDist end,
	})
	AimbotTab:Toggle({
		Title = T("朝向目标"),
		Value = farm.Aimbot.Face,
		Callback = function(v) farm.Aimbot.Face = v end,
	})
	AimbotTab:Toggle({
		Title = T("镜头锁定"),
		Value = farm.Aimbot.LockCam,
		Callback = function(v) farm.Aimbot.LockCam = v end,
	})

	local aimWeaponShown, aimWeaponBack = {}, {}
	for i, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		aimWeaponShown[i] = T(name)
		aimWeaponBack[aimWeaponShown[i]] = name
	end
	local aimWeaponValue = {}
	for _, name in ipairs(farm.Aimbot.Weapons) do
		table.insert(aimWeaponValue, T(name))
	end
	AimbotTab:Dropdown({
		Title = T("武器类型"),
		Values = aimWeaponShown,
		Value = aimWeaponValue,
		Multi = true,
		Callback = function(v)
			local list = type(v) == "table" and v or { v }
			local out = {}
			for _, name in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
				if table.find(list, aimWeaponBack[name]) or table.find(list, T(name)) then table.insert(out, name) end
			end
			if #out > 0 then farm.Aimbot.Weapons = out end
		end,
	})

	local AIM_KIND_LABEL = {
		["近战"] = "近战技能按键",
		["剑术"] = "剑术技能按键",
		["恶魔果实"] = "恶魔果实技能按键",
		["枪械"] = "枪械技能按键",
	}
	if type(farm.Aimbot.KeysByKind) ~= "table" then
		farm.Aimbot.KeysByKind = {}
	end
	for _, kindName in ipairs({ "近战", "剑术", "恶魔果实", "枪械" }) do
		local kn = kindName
		if type(farm.Aimbot.KeysByKind[kn]) ~= "table" then
			farm.Aimbot.KeysByKind[kn] = { "Z", "X", "C", "V", "F" }
		end
		AimbotTab:Dropdown({
			Title = T(AIM_KIND_LABEL[kn]),
			Values = SKILL_KEYS,
			Value = farm.Aimbot.KeysByKind[kn],
			Multi = true,
			Callback = function(v)
				local list = type(v) == "table" and v or { v }
				local out = {}
				for _, key in ipairs(SKILL_KEYS) do
					if table.find(list, key) then
						table.insert(out, key)
					elseif table.find(list, T(AIM_KIND_LABEL[kn])) then
						table.insert(out, key)
					end
				end
				farm.Aimbot.KeysByKind[kn] = out
			end,
		})
	end

	AimbotTab:Toggle({
		Title = T("仅 PvP 目标"),
		Value = farm.Aimbot.OnlyPvp,
		Callback = function(v) farm.Aimbot.OnlyPvp = v end,
	})

	AimbotTab:Toggle({
		Title = T("自动跳过打不了的人"),
		Value = farm.Aimbot.SkipNoPvp,
		Callback = function(v) farm.Aimbot.SkipNoPvp = v end,
	})

	AimbotTab:Button({
		Title = T("调试 PvP 检测"),
		Callback = function()
			local lines = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= lp then
					local attrs = {}
					pcall(function()
						for k, v in pairs(p:GetAttributes()) do
							attrs[#attrs + 1] = tostring(k) .. "=" .. tostring(v)
						end
					end)
					lines[#lines + 1] = p.Name .. " pvp=" .. tostring(playerPvp(p))
						.. " gui=" .. tostring(pvpFromGui(p))
						.. " attrs{" .. table.concat(attrs, ",") .. "}"
				end
			end
			print("[PvP debug]\n" .. table.concat(lines, "\n"))
			notify("已打印 PvP 调试信息到控制台")
		end,
	})

	AimbotTab:Toggle({
		Title = T("换武器"),
		Value = farm.Aimbot.Rotate,
		Callback = function(v) farm.Aimbot.Rotate = v end,
	})
	AimbotTab:Slider({
		Title = T("换武器间隔"),
		Value = { Min = 0.05, Max = 5, Default = farm.Aimbot.SwapEvery },
		Step = 0.05,
		Callback = function(v) farm.Aimbot.SwapEvery = tonumber(v) or farm.Aimbot.SwapEvery end,
	})
	AimbotTab:Toggle({
		Title = T("轮换技能按键"),
		Value = farm.Aimbot.RotateKeys,
		Callback = function(v) farm.Aimbot.RotateKeys = v end,
	})
	AimbotTab:Toggle({
		Title = T("连续释放技能 M1"),
		Value = farm.Aimbot.M1,
		Callback = function(v) farm.Aimbot.M1 = v end,
	})
	AimbotTab:Toggle({
		Title = T("NoCooldown"),
		Value = farm.Aimbot.NoCooldown,
		Callback = function(v) farm.Aimbot.NoCooldown = v end,
	})
	AimbotTab:Slider({
		Title = T("技能间隔(秒)"),
		Value = { Min = 0.01, Max = 0.2, Default = farm.Aimbot.Interval },
		Step = 0.01,
		Callback = function(v) farm.Aimbot.Interval = tonumber(v) or farm.Aimbot.Interval end,
	})
	AimbotTab:Toggle({
		Title = T("自动见闻色"),
		Value = farm.Aimbot.Ken,
		Callback = function(v) farm.Aimbot.Ken = v end,
	})
	AimbotTab:Toggle({
		Title = T("自动武装色"),
		Value = farm.Aimbot.Buso,
		Callback = function(v) farm.Aimbot.Buso = v end,
	})

	return win
end

function farm.RebuildUI()
	if not alive then return end
	if Window then pcall(function() Window:Destroy() end) end
	controls.Gacha, controls.Saber, controls.Yoru, controls.Bounty, controls.Aimbot = nil, nil, nil, nil, nil
	local ok, res = pcall(buildUI)
	if ok then Window = res else warn("[自动刷级] 界面重建失败: " .. tostring(res)) end
end

function farm.SetLanguage(code)
	if not Lang.Names[code] then return end
	Lang.Save(code)
	farm.RebuildUI()
	notify("语言已切换并保存")
end

if Settings.Load() and farm.AutoRun == false then
	farm.Enabled, farm.Gacha, farm.Saber, farm.Yoru, farm.RandomFruit, farm.NoWater = false, false, false, false, false, false
	farm.Bounty.On, farm.Aimbot.On = false, false
	farm.Fly, farm.AutoChest, farm.AutoFruit, farm.AutoStore, farm.AutoExp = false, false, false, false, false
end
Window = buildUI()

task.spawn(function()
	task.wait(1.5)
	if farm.AutoRun ~= false then
		Settings.AutoResume()
		pcall(farm.QueueAutoRun)
	end
end)

task.spawn(function()
	local idx = 1
	while alive do
		task.wait(5)
		if alive and #BG_ASSETS > 1 and Window then
			idx = idx % #BG_ASSETS + 1
			pcall(function()
				Window:SetBackgroundImage(BG_ASSETS[idx])
				Window:SetBackgroundImageTransparency(0.35)
			end)
		end
	end
end)

function farm.Destroy()
	pcall(Settings.Save)
	farm.Enabled, farm.Gacha, farm.Fly, farm.NoWater, farm.AutoChest, alive = false, false, false, false, false, false
	farm.RandomFruit, farm.AutoBuso, farm.Saber = false, false, false
	farm.Boss, farm.AllBosses, farm.AutoFruit, farm.AutoStore, farm.AutoKen, farm.Yoru = false, false, false, false, false, false
	farm.Speed, farm.Jump, farm.Noclip, farm.WaterWalk, farm.SkillSpam = false, false, false, false, false
	farm.AutoExp = false
	farm.Bounty.On = false
	bountyst.target, bountyst.fleeUntil, bountyst.noTargetSince = nil, 0, nil
	farm.Aimbot.On = false
	dropFloor()
	forceMob = nil
	if waterHook then pcall(hookmetamethod, game, "__namecall", waterHook) end
	target, waitPos = nil, nil
	restoreCollide()
	release()
	flyStop()
	for _, c in ipairs(conns) do c:Disconnect() end
	if Window then pcall(function() Window:Destroy() end) end
	env.remasterizado = nil
end

env.remasterizado = farm
print("[Chinrak Hub] 已加载 — credit: 钦 chin rak meena")
