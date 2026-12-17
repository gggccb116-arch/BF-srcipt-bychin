--=====================================================================
--  RBX Toolkit :: REMOTE SPY  v1.0
--  PC executor (Delta / Solara / Wave / Xeno / Synapse ฯลฯ)
--
--  ความสามารถ
--   • ดักทุก RemoteEvent / RemoteFunction / UnreliableRemoteEvent ทั้งเกม
--   • GUI ในเกม: ค้นหา, ดู path, ดู args, ดูสคริปต์ที่เรียก
--   • Auto-record ทุกครั้งที่ถูกเรียก (เก็บย้อนหลังไว้ดูได้)
--   • Replay: แก้ args ก่อนยิงซ้ำได้ (กดครั้งเดียว)
--   • บันทึกลงไฟล์ .txt / .json + ปริ๊นลง console ได้
--
--  ปุ่มลัด: RightShift = เปิด/ปิด GUI
--  วางไฟล์ใน executor แล้ว Execute
--=====================================================================

local CONFIG = {
	MAX_PER_REMOTE = 300,     -- เก็บย้อนหลังต่อ 1 remote
	MAX_TOTAL      = 5000,    -- เก็บรวมทั้งเกม
	PRINT_CALLS    = true,    -- ปริ๊นลง console ด้วย
	AUTOSCAN       = true,    -- สแกนหา remote ทั้งเกมตอนเปิด
	KEY            = Enum.KeyCode.RightShift,
}

--=====================================================================
-- 0. helpers
--=====================================================================
local Players = game:GetService("Players")
local UIS     = game:GetService("UserInputService")
local LP      = Players.LocalPlayer

local unpack = table.unpack or unpack
local function q(s)
	return '"' .. s:gsub("[\0\1-\31\\\"]", function(c)
		if c == '"' then return '\\"' end
		if c == "\\" then return "\\\\" end
		return string.format("\\%03d", c:byte())
	end) .. '"'
end

local function jsonEsc(s)
	return (tostring(s):gsub("[\0\1-\31\\\"]", function(c)
		if c == '"' then return '\\"' end
		if c == "\\" then return "\\\\" end
		if c == "\n" then return "\\n" end
		if c == "\r" then return "\\r" end
		if c == "\t" then return "\\t" end
		return string.format("\\u%04x", c:byte())
	end))
end

local function fullPath(inst)
	if not inst then return nil end
	if inst == game then return "game" end
	local parts, cur, guard = {}, inst, 0
	while cur and cur ~= game do
		guard = guard + 1
		if guard > 400 then return nil end
		parts[#parts + 1] = cur.Name
		cur = cur.Parent
	end
	if not cur then return nil end
	local svc = parts[#parts]
	parts[#parts] = nil
	local expr = 'game:GetService("' .. svc .. '")'
	for i = #parts, 1, -1 do
		expr = expr .. ':FindFirstChild(' .. q(parts[i]) .. ')'
	end
	return expr
end

local function shortPath(inst)
	if not inst then return "?" end
	local p = fullPath(inst)
	if p then return p end
	return tostring(inst.Name) .. " [detached]"
end

local NILMARK = "\0ZAKA_NIL\0"

local function ser(v, seen, depth)
	depth = depth or 0
	if depth > 8 then return "nil" end
	local t = type(v)
	if v == nil then return "nil" end
	-- Instance ต้องมาก่อน (ไม่ว่าจะมาเป็น userdata หรือ table)
	if t == "userdata" or t == "table" then
		local okT, ty = pcall(typeof, v)
		if okT and ty == "Instance" then
			local p = fullPath(v)
			if p then return p end
			local okC, cls = pcall(function() return v.ClassName end)
			return "Instance.new(" .. q(okC and cls or "Folder") .. ")"
		end
	end
	if t == "boolean" then return tostring(v) end
	if t == "number" then
		if v ~= v then return "(0/0)" end
		if v == math.huge then return "math.huge" end
		if v == -math.huge then return "-math.huge" end
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		return string.format("%.14g", v)
	end
	if t == "string" then
		if v == NILMARK then return q("<nil>") end
		if #v > 2000 then return q(v:sub(1, 2000)) end
		return q(v)
	end
	if t == "table" then
		seen = seen or {}
		if seen[v] then return '"<cycle>"' end
		seen[v] = true
		local ok, s = pcall(function()
			local n = #v
			local out = {}
			local isArray = n > 0
			if isArray then
				for i = 1, math.min(n, 300) do
					local e = v[i]
					if e == nil then out[i] = q(NILMARK) else out[i] = ser(e, seen, depth + 1) end
				end
				return "{" .. table.concat(out, ",") .. "}"
			end
			local keys = {}
			for k in pairs(v) do keys[#keys + 1] = k end
			if #keys > 200 then return '"<table too big>"' end
			for _, k in ipairs(keys) do
				local kk = type(k) == "string" and ("[" .. q(k) .. "]") or ("[" .. ser(k, seen, depth + 1) .. "]")
				out[#out + 1] = kk .. "=" .. ser(v[k], seen, depth + 1)
			end
			return "{" .. table.concat(out, ",") .. "}"
		end)
		seen[v] = nil
		if ok then return s end
		return '"<table>"'
	end
	if t == "userdata" then
		local ok, ty = pcall(typeof, v)
		ty = ok and ty or "userdata"
		if ty == "Instance" then
			local p = fullPath(v)
			if p then return p end
			local ok2, nm = pcall(function() return v.Name end)
			return 'Instance.new(' .. q(ok2 and v.ClassName or "Folder") .. ')' -- detached
		end
		if ty == "Vector3" then return string.format("Vector3.new(%.14g,%.14g,%.14g)", v.X, v.Y, v.Z) end
		if ty == "Vector2" then return string.format("Vector2.new(%.14g,%.14g)", v.X, v.Y) end
		if ty == "Color3" then
			return string.format("Color3.new(%.14g,%.14g,%.14g)", v.R, v.G, v.B)
		end
		if ty == "BrickColor" then
			local ok3, nm = pcall(function() return v.Name end)
			return "BrickColor.new(" .. q(ok3 and nm or "Medium stone grey") .. ")"
		end
		if ty == "CFrame" then
			local ok3, comps = pcall(function() return { v:GetComponents() } end)
			if ok3 and comps and #comps == 12 then
				local f = {}
				for i = 1, 12 do f[i] = string.format("%.14g", comps[i]) end
				return "CFrame.new(" .. table.concat(f, ",") .. ")"
			end
			return "CFrame.new()"
		end
		if ty == "UDim" then return string.format("UDim.new(%.14g,%.14g)", v.Scale, v.Offset) end
		if ty == "UDim2" then
			return string.format("UDim2.new(%.14g,%.14g,%.14g,%.14g)", v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset)
		end
		if ty == "Ray" then
			return "Ray.new(" .. ser(v.Origin, seen, depth + 1) .. "," .. ser(v.Direction, seen, depth + 1) .. ")"
		end
		if ty == "Rect" then
			return string.format("Rect.new(%.14g,%.14g,%.14g,%.14g)", v.Min.X, v.Min.Y, v.Max.X, v.Max.Y)
		end
		if ty == "NumberRange" then
			return string.format("NumberRange.new(%.14g,%.14g)", v.Min, v.Max)
		end
		if ty == "NumberSequence" then
			local kp = {}
			local ok3, list = pcall(function() return v.Keypoints end)
			if ok3 and list then
				for _, k in ipairs(list) do
					kp[#kp + 1] = string.format("NumberSequenceKeypoint.new(%.14g,%.14g)", k.Time, k.Value)
				end
			end
			return "NumberSequence.new({" .. table.concat(kp, ",") .. "})"
		end
		if ty == "ColorSequence" then
			local kp = {}
			local ok3, list = pcall(function() return v.Keypoints end)
			if ok3 and list then
				for _, k in ipairs(list) do
					kp[#kp + 1] = "ColorSequenceKeypoint.new(" .. string.format("%.14g", k.Time) .. "," .. ser(k.Value, seen, depth + 1) .. ")"
				end
			end
			return "ColorSequence.new({" .. table.concat(kp, ",") .. "})"
		end
		if ty == "EnumItem" then
			local ok3, en = pcall(function() return v.EnumType end)
			local ok4, nm = pcall(function() return v.Name end)
			if ok3 and en and ok4 then
				local ok5, enName = pcall(function() return en.Name end)
				if ok5 then return "Enum." .. enName .. "." .. nm end
			end
			return "nil"
		end
		if ty == "TweenInfo" then
			return string.format("TweenInfo.new(%.14g, %s, %s, %.14g, %s, %.14g)",
				v.Time, tostring(v.EasingStyle), tostring(v.EasingDirection),
				v.RepeatCount, tostring(v.Reverses), v.DelayTime)
		end
		if ty == "Faces" then return "Faces.new()" end
		if ty == "Axes" then return "Axes.new()" end
		return "nil"
	end
	return "nil"
end

local function preview(v, maxLen)
	local ok, s = pcall(ser, v)
	if not ok or not s then s = "<" .. type(v) .. ">" end
	maxLen = maxLen or 120
	s = s:gsub("%s+", " ")
	if #s > maxLen then s = s:sub(1, maxLen) .. "…" end
	return s
end

local function argsToString(args, n)
	local out = {}
	for i = 1, n do
		out[i] = ser(args[i])
	end
	return table.concat(out, ", ")
end

local function nowStamp()
	local t = os.date("*t")
	return string.format("%02d:%02d:%02d", t.hour, t.min, t.sec)
end

--=====================================================================
-- 1. data
--=====================================================================
local Remotes = {}   -- [instance] = record
local Order   = {}   -- list ของ instance
local selected = nil       -- remote ที่เลือกอยู่
local selectedCall = nil   -- call ที่เลือกอยู่
local Total   = 0
local Paused  = false
local PrintOn = CONFIG.PRINT_CALLS
local Replaying = false
local Dirty = { list = true, calls = true, status = true, editor = true }

local function newRecord(remote)
	local ok, cls = pcall(function() return remote.ClassName end)
	local r = {
		inst = remote,
		cls = ok and cls or "Remote",
		path = shortPath(remote),
		calls = {},
		count = 0,
		dirty = true,
	}
	Remotes[remote] = r
	Order[#Order + 1] = remote
	Dirty.list = true
	return r
end

local function getRecord(remote)
	return Remotes[remote] or newRecord(remote)
end

local function callerInfo()
	local s
	if getcallingscript then
		local ok, v = pcall(getcallingscript)
		if ok and v then s = v end
	end
	if not s and debug and debug.info then
		local ok, v = pcall(function() return debug.info(3, "s") end)
		if ok and type(v) == "string" then s = v end
	end
	if s and typeof(s) == "Instance" then
		return shortPath(s)
	end
	return tostring(s or "?")
end

local function record(remote, method, args, n)
	if Paused or Replaying then return end
	if Total >= CONFIG.MAX_TOTAL then return end
	local r = getRecord(remote)
	local call = {
		method = method,
		n = n,
		args = args,
		time = nowStamp(),
		caller = callerInfo(),
	}
	r.calls[#r.calls + 1] = call
	if #r.calls > CONFIG.MAX_PER_REMOTE then table.remove(r.calls, 1) end
	r.count = r.count + 1
	r.dirty = true
	Total = Total + 1
	Dirty.list = true
	if selected == remote then Dirty.calls = true end

	if PrintOn then
		print(string.format("[ZakaSpy] %s  %s %s(%s)  <- %s",
			call.time, r.cls, r.path, argsToString(args, n), call.caller))
	end
end

--=====================================================================
-- 2. hook
--=====================================================================
local hooked = false
local hookError

local function isRemote(inst)
	local ok, cls = pcall(function() return inst.ClassName end)
	if not ok or type(cls) ~= "string" then return false end
	return cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent"
end

local function installHook()
	local getmt = getrawmetatable
	local setro = setreadonly
	local gm    = getnamecallmethod
	local cc    = checkcaller
	local ncc   = newcclosure or function(f) return f end
	if not getmt then hookError = "executor ไม่รองรับ getrawmetatable"; return false end
	if not gm then hookError = "executor ไม่รองรับ getnamecallmethod"; return false end

	local mt = getmt(game)
	local old
	if mt.__namecall then
		old = mt.__namecall
	else
		hookError = "metatable ไม่มี __namecall"
		return false
	end
	if setro then pcall(setro, mt, false) end
	mt.__namecall = ncc(function(self, ...)
		local method = gm()
		if method == "FireServer" or method == "InvokeServer" or method == "Fire" then
			if isRemote(self) then
				if not Paused and not Replaying then
					local fromUs = false
					if cc then
						local ok, v = pcall(cc)
						fromUs = ok and v or false
					end
					if not fromUs then
						local n = select("#", ...)
						local args = { n = n }
						for i = 1, n do args[i] = select(i, ...) end
						pcall(record, self, method, args, n)
					end
				end
			end
		end
		return old(self, ...)
	end)
	if setro then pcall(setro, mt, true) end
	hooked = true
	return true
end

--=====================================================================
-- 3. remote scan
--=====================================================================
local function scanRemotes()
	local found = 0
	local ok, root = pcall(function() return game:GetDescendants() end)
	local list = ok and root or nil
	if not list then
		-- fallback: ไล่ทีละ service
		list = {}
		for _, svc in ipairs(game:GetChildren()) do
			local ok2, d = pcall(function() return svc:GetDescendants() end)
			if ok2 and d then
				for _, v in ipairs(d) do list[#list + 1] = v end
			end
		end
	end
	for i = 1, #list do
		local inst = list[i]
		if isRemote(inst) and not Remotes[inst] then
			newRecord(inst)
			found = found + 1
		end
		if i % 3000 == 0 then task.wait() end
	end
	return found
end

--=====================================================================
-- 4. GUI
--=====================================================================
local COL = {
	bg      = Color3.fromRGB(18, 18, 22),
	panel   = Color3.fromRGB(26, 26, 32),
	panel2  = Color3.fromRGB(34, 34, 42),
	stroke  = Color3.fromRGB(52, 52, 64),
	text    = Color3.fromRGB(232, 232, 238),
	dim     = Color3.fromRGB(150, 150, 165),
	accent  = Color3.fromRGB(88, 200, 255),
	green   = Color3.fromRGB(86, 220, 150),
	red     = Color3.fromRGB(255, 105, 105),
	yellow  = Color3.fromRGB(255, 200, 90),
}

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then o[k] = v end
	end
	if parent then o.Parent = parent end
	return o
end

local gui = Instance.new("ScreenGui")
gui.Name = "ZakaRemoteSpy"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 9999
local okGui = pcall(function() gui.Parent = game:GetService("CoreGui") end)
if not okGui or not gui.Parent then
	gui.Parent = LP:WaitForChild("PlayerGui")
end

local main = mk("Frame", {
	Name = "Main",
	Size = UDim2.new(0, 620, 0, 430),
	Position = UDim2.new(0.5, -310, 0.5, -215),
	BackgroundColor3 = COL.bg,
	BorderSizePixel = 0,
	Active = true,
	Draggable = false,
}, gui)
mk("UICorner", { CornerRadius = UDim.new(0, 10) }, main)
mk("UIStroke", { Color = COL.stroke, Thickness = 1 }, main)

-- title bar
local title = mk("Frame", {
	Name = "Title",
	Active = true,
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundColor3 = COL.panel,
	BorderSizePixel = 0,
}, main)
mk("UICorner", { CornerRadius = UDim.new(0, 10) }, title)

local titleLabel = mk("TextLabel", {
	Size = UDim2.new(1, -140, 1, 0),
	Position = UDim2.new(0, 12, 0, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = COL.accent,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "RBX Toolkit  •  REMOTE SPY",
}, title)

local closeBtn = mk("TextButton", {
	Size = UDim2.new(0, 30, 0, 22),
	Position = UDim2.new(1, -38, 0, 6),
	BackgroundColor3 = COL.panel2,
	Text = "✕",
	TextColor3 = COL.red,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	AutoButtonColor = true,
}, title)
mk("UICorner", { CornerRadius = UDim.new(0, 6) }, closeBtn)

local minBtn = mk("TextButton", {
	Size = UDim2.new(0, 30, 0, 22),
	Position = UDim2.new(1, -72, 0, 6),
	BackgroundColor3 = COL.panel2,
	Text = "–",
	TextColor3 = COL.dim,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
}, title)
mk("UICorner", { CornerRadius = UDim.new(0, 6) }, minBtn)

-- search
local search = mk("TextBox", {
	Size = UDim2.new(1, -24, 0, 28),
	Position = UDim2.new(0, 12, 0, 42),
	BackgroundColor3 = COL.panel,
	PlaceholderText = "ค้นหา remote (ชื่อ / path)...",
	PlaceholderColor3 = COL.dim,
	Text = "",
	TextColor3 = COL.text,
	TextSize = 13,
	Font = Enum.Font.Gotham,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
}, main)
mk("UICorner", { CornerRadius = UDim.new(0, 6) }, search)
mk("UIStroke", { Color = COL.stroke, Thickness = 1 }, search)
mk("UIPadding", { PaddingLeft = UDim.new(0, 8) }, search)

-- left list
local left = mk("ScrollingFrame", {
	Name = "RemoteList",
	Size = UDim2.new(0, 250, 1, -190),
	Position = UDim2.new(0, 12, 0, 78),
	BackgroundColor3 = COL.panel,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = COL.accent,
}, main)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, left)
mk("UIListLayout", {
	Padding = UDim.new(0, 2),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, left)
mk("UIPadding", {
	PaddingTop = UDim.new(0, 4),
	PaddingLeft = UDim.new(0, 4),
	PaddingRight = UDim.new(0, 4),
}, left)

-- right calls
local right = mk("ScrollingFrame", {
	Name = "CallList",
	Size = UDim2.new(1, -286, 1, -190),
	Position = UDim2.new(0, 274, 0, 78),
	BackgroundColor3 = COL.panel,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = COL.accent,
}, main)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, right)
mk("UIListLayout", {
	Padding = UDim.new(0, 2),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, right)
mk("UIPadding", {
	PaddingTop = UDim.new(0, 4),
	PaddingLeft = UDim.new(0, 4),
	PaddingRight = UDim.new(0, 4),
}, right)

-- editor
local editorWrap = mk("Frame", {
	Name = "Editor",
	Size = UDim2.new(1, -24, 0, 92),
	Position = UDim2.new(0, 12, 1, -104),
	BackgroundColor3 = COL.panel,
	BorderSizePixel = 0,
}, main)
mk("UICorner", { CornerRadius = UDim.new(0, 8) }, editorWrap)
mk("UIStroke", { Color = COL.stroke, Thickness = 1 }, editorWrap)

local editor = mk("TextBox", {
	Size = UDim2.new(1, -110, 1, -8),
	Position = UDim2.new(0, 6, 0, 4),
	BackgroundTransparency = 1,
	Text = "",
	PlaceholderText = "เลือก call ทางซ้าย แล้ว args จะมาโผล่ที่นี่ (แก้ได้ก่อน replay)",
	PlaceholderColor3 = COL.dim,
	TextColor3 = COL.text,
	TextSize = 12,
	Font = Enum.Font.Code,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true,
	MultiLine = true,
	ClearTextOnFocus = false,
}, editorWrap)

local btnCol = mk("Frame", {
	Size = UDim2.new(0, 98, 1, -8),
	Position = UDim2.new(1, -104, 0, 4),
	BackgroundTransparency = 1,
}, editorWrap)
mk("UIListLayout", { Padding = UDim.new(0, 4) }, btnCol)

local function smallBtn(text, color, parent, height)
	local b = mk("TextButton", {
		Size = UDim2.new(1, 0, 0, height or 24),
		BackgroundColor3 = COL.panel2,
		Text = text,
		TextColor3 = color,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		AutoButtonColor = true,
	}, parent)
	mk("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
	return b
end

local replayBtn = smallBtn("▶ REPLAY", COL.green, btnCol)
local copyBtn   = smallBtn("⧉ คัดลอก", COL.accent, btnCol)
local clearSel  = smallBtn("✕ ล้างที่เลือก", COL.red, btnCol)

-- bottom bar
local bottom = mk("Frame", {
	Name = "Bottom",
	Size = UDim2.new(1, -24, 0, 26),
	Position = UDim2.new(0, 12, 1, -34),
	BackgroundTransparency = 1,
}, main)
mk("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, bottom)

local status = mk("TextLabel", {
	Size = UDim2.new(0, 210, 0, 22),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = COL.dim,
	Font = Enum.Font.Code,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
}, bottom)

local function barBtn(text, color)
	local b = smallBtn(text, color, bottom, 22)
	b.Size = UDim2.new(0, 78, 0, 22)
	return b
end

local pauseBtn = barBtn("⏸ หยุดดัก", COL.yellow)
local printBtn = barBtn("🖨 console", COL.accent)
local saveBtn  = barBtn("💾 เซฟ", COL.green)
local scanBtn  = barBtn("⟳ สแกน", COL.dim)

--=====================================================================
-- 5. render
--=====================================================================
local remoteRows = {}      -- [instance] = button
local callRows = {}

local function makeRow(parent, height, order)
	local b = mk("TextButton", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = COL.panel2,
		BackgroundTransparency = 0,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 11,
		Font = Enum.Font.Code,
		TextColor3 = COL.text,
		AutoButtonColor = false,
		LayoutOrder = order,
	}, parent)
	mk("UICorner", { CornerRadius = UDim.new(0, 5) }, b)
	local lbl = mk("TextLabel", {
		Size = UDim2.new(1, -10, 1, 0),
		Position = UDim2.new(0, 6, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Enum.Font.Code,
		TextSize = 11,
		TextColor3 = COL.text,
	}, b)
	return b, lbl
end

local function filterText()
	local s = search.Text
	if s == "" then return nil end
	return s:lower()
end

local renderList
local renderCalls

function renderList()
	local f = filterText()
	-- ล้างของเก่า
	for _, b in pairs(remoteRows) do
		if b and b.Parent then b:Destroy() end
	end
	remoteRows = {}
	local shown = 0
	local sorted = {}
	for i = 1, #Order do
		local inst = Order[i]
		local r = Remotes[inst]
		if r then
			if not f or r.path:lower():find(f, 1, true) or r.cls:lower():find(f, 1, true) then
				sorted[#sorted + 1] = r
			end
		end
	end
	table.sort(sorted, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.path < b.path
	end)
	for i = 1, #sorted do
		local r = sorted[i]
		if i > 300 then break end
		local b, lbl = makeRow(left, 20, i)
		local clsShort = r.cls == "RemoteEvent" and "RE" or (r.cls == "RemoteFunction" and "RF" or "URE")
		lbl.Text = string.format("[%s] %s  (%d)", clsShort, r.path, r.count)
		lbl.TextColor3 = r.count > 0 and COL.text or COL.dim
		b.BackgroundColor3 = (selected == r.inst) and COL.accent or COL.panel2
		if selected == r.inst then lbl.TextColor3 = Color3.fromRGB(10, 20, 30) end
		b.MouseButton1Click:Connect(function()
			selected = r.inst
			selectedCall = nil
			Dirty.list = true
			Dirty.calls = true
		end)
		remoteRows[r.inst] = b
		shown = shown + 1
	end
	left.CanvasSize = UDim2.new(0, 0, 0, math.max(#sorted, 1) * 22 + 8)
	Dirty.list = false
end

function renderCalls()
	for _, b in pairs(callRows) do
		if b and b.Parent then b:Destroy() end
	end
	callRows = {}
	local r = selected and Remotes[selected]
	if not r then
		Dirty.calls = false
		return
	end
	local total = #r.calls
	for i = 1, math.min(total, CONFIG.MAX_PER_REMOTE) do
		local idx = total - i + 1
		local c = r.calls[idx]
		local b, lbl = makeRow(right, 20, i)
		local argsPrev = argsToString(c.args, c.n)
		if #argsPrev > 70 then argsPrev = argsPrev:sub(1, 70) .. "…" end
		lbl.Text = string.format("#%d %s %s(%s)", idx, c.time, c.method, argsPrev)
		if selectedCall == c then
			b.BackgroundColor3 = COL.accent
			lbl.TextColor3 = Color3.fromRGB(10, 20, 30)
		end
		b.MouseButton1Click:Connect(function()
			selectedCall = c
			editor.Text = argsToString(c.args, c.n)
			Dirty.calls = true
		end)
		callRows[idx] = b
	end
	right.CanvasSize = UDim2.new(0, 0, 0, math.max(total, 1) * 22 + 8)
	Dirty.calls = false
end

--=====================================================================
-- 6. buttons
--=====================================================================
closeBtn.MouseButton1Click:Connect(function()
	gui.Enabled = false
end)

minBtn.MouseButton1Click:Connect(function()
	if main.Size.Y.Offset > 100 then
		main.Size = UDim2.new(0, 620, 0, 34)
		search.Visible = false
		left.Visible = false
		right.Visible = false
		editorWrap.Visible = false
		bottom.Visible = false
	else
		main.Size = UDim2.new(0, 620, 0, 430)
		search.Visible = true
		left.Visible = true
		right.Visible = true
		editorWrap.Visible = true
		bottom.Visible = true
	end
end)

search:GetPropertyChangedSignal("Text"):Connect(function()
	Dirty.list = true
end)

local function doReplay()
	if not selected then
		status.Text = "ยังไม่ได้เลือก remote"
		return false
	end
	local text = editor.Text
	if text == "" or text == nil then
		status.Text = "ไม่มี args ให้ยิง"
		return false
	end
	local fn, err = loadstring("return " .. text)
	if not fn then
		status.Text = "args ผิดรูป: " .. tostring(err)
		return false
	end
	-- เก็บทุกค่าที่ loadstring คืนมา (ต้องห่อด้วย collect ไม่งั้นได้แค่ตัวแรก)
	local ok, packed = pcall(function()
		local function collect(...)
			return { n = select("#", ...), ... }
		end
		return collect(fn())
	end)
	if not ok or type(packed) ~= "table" then
		status.Text = "แปลง args ไม่ได้: " .. tostring(packed)
		return false
	end
	local listen = {}
	local n = packed.n or #packed
	for i = 1, n do
		local v = packed[i]
		if v == NILMARK then v = nil end
		listen[i] = v
	end
	local method = (selectedCall and selectedCall.method) or "FireServer"
	local target = selected
	local okc2, cls = pcall(function() return target.ClassName end)
	if okc2 and cls == "RemoteFunction" then method = "InvokeServer" end

	Replaying = true
	task.spawn(function()
		local okc, e
		if method == "InvokeServer" then
			okc, e = pcall(function() return target:InvokeServer(unpack(listen, 1, n)) end)
		else
			okc, e = pcall(function() return target:FireServer(unpack(listen, 1, n)) end)
		end
		Replaying = false
		if okc then
			status.Text = "ยิงแล้ว: " .. method .. " → " .. tostring(e)
			print("[ZakaSpy] REPLAY OK " .. method .. " " .. shortPath(target) .. "(" .. text .. ")")
		else
			status.Text = "ยิงพลาด: " .. tostring(e)
			print("[ZakaSpy] REPLAY FAIL " .. tostring(e))
		end
	end)
	return true
end

replayBtn.MouseButton1Click:Connect(doReplay)

copyBtn.MouseButton1Click:Connect(function()
	if setclipboard then
		pcall(setclipboard, editor.Text)
		status.Text = "คัดลอก args แล้ว"
	else
		status.Text = "executor นี้ไม่มี setclipboard"
	end
end)

clearSel.MouseButton1Click:Connect(function()
	local r = selected and Remotes[selected]
	if r then
		r.calls = {}
		r.count = 0
		selectedCall = nil
		editor.Text = ""
		Dirty.calls = true
		Dirty.list = true
	end
end)

pauseBtn.MouseButton1Click:Connect(function()
	Paused = not Paused
	pauseBtn.Text = Paused and "▶ ดักต่อ" or "⏸ หยุดดัก"
	pauseBtn.TextColor3 = Paused and COL.green or COL.yellow
	Dirty.status = true
end)

printBtn.MouseButton1Click:Connect(function()
	PrintOn = not PrintOn
	printBtn.TextColor3 = PrintOn and COL.accent or COL.dim
	Dirty.status = true
end)

scanBtn.MouseButton1Click:Connect(function()
	status.Text = "กำลังสแกน..."
	task.spawn(function()
		local n = scanRemotes()
		status.Text = "สแกนเจอ remote ใหม่ " .. n .. " ตัว"
		Dirty.list = true
	end)
end)

local function doSave()
	if not writefile then
		status.Text = "executor นี้เขียนไฟล์ไม่ได้"
		return false
	end
	pcall(makefolder, "ZakaSpy")
	local stamp = os.date("%Y%m%d_%H%M%S")
	local lines = {
		"# RBX Toolkit Remote Spy export",
		"# place: " .. tostring(game.PlaceId),
		"# time : " .. os.date("%Y-%m-%d %H:%M:%S"),
		"",
	}
	local jl = { "[" }
	local first = true
	for _, inst in ipairs(Order) do
		local r = Remotes[inst]
		if r and #r.calls > 0 then
			lines[#lines + 1] = "=== " .. r.cls .. " :: " .. r.path .. "  (" .. #r.calls .. " calls) ==="
			for i, c in ipairs(r.calls) do
				lines[#lines + 1] = string.format("  #%d [%s] %s(%s)  <- %s", i, c.time, c.method, argsToString(c.args, c.n), c.caller)
			end
			lines[#lines + 1] = ""
			local cl = {}
			for _, c in ipairs(r.calls) do
				local a = {}
				for k = 1, c.n do a[k] = ser(c.args[k]) end
				cl[#cl + 1] = string.format('{"t":"%s","method":"%s","caller":"%s","args":[%s]}',
					c.time, c.method, jsonEsc(c.caller), table.concat(a, ","))
			end
			if not first then jl[#jl] = jl[#jl] .. "," end
			first = false
			jl[#jl + 1] = string.format('{"class":"%s","path":"%s","calls":[%s]}', r.cls, jsonEsc(r.path), table.concat(cl, ","))
		end
	end
	jl[#jl + 1] = "]"
	local p1 = "ZakaSpy/spy_" .. stamp .. ".txt"
	local p2 = "ZakaSpy/spy_" .. stamp .. ".json"
	local ok1 = pcall(writefile, p1, table.concat(lines, "\n"))
	local ok2 = pcall(writefile, p2, table.concat(jl, "\n"))
	status.Text = ok1 and ("เซฟแล้ว: " .. p1) or "เซฟไฟล์ไม่สำเร็จ"
	print("[ZakaSpy] saved -> " .. p1 .. " (json " .. tostring(ok2) .. ")")
	return ok1
end

saveBtn.MouseButton1Click:Connect(doSave)

--=====================================================================
-- 7. drag + toggle
--=====================================================================
do
	local dragging, startPos, startInput = false, nil, nil
	title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startPos = main.Position
			startInput = input.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - startInput
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
end

UIS.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.KeyCode == CONFIG.KEY then
		gui.Enabled = not gui.Enabled
	end
end)

--=====================================================================
-- 8. run
--=====================================================================
local okHook, hookRes = pcall(installHook)
if not okHook or not hookRes then
	print("[ZakaSpy] hook ไม่สำเร็จ: " .. tostring(hookError or hookRes))
	print("[ZakaSpy] ลอง executor อื่น (Delta / Wave / Solara / Xeno)")
else
	print("[ZakaSpy] hook พร้อม — RightShift เปิด/ปิด GUI")
end

if CONFIG.AUTOSCAN then
	task.spawn(function()
		task.wait(1)
		local n = scanRemotes()
		print("[ZakaSpy] สแกนเจอ remote " .. n .. " ตัว")
		Dirty.list = true
	end)
end

-- render loop
local lastCallRender = 0
local lastStatus = 0
task.spawn(function()
	while true do
		task.wait(0.15)
		if gui.Enabled then
			if Dirty.list then pcall(renderList) end
			-- rebuild รายการ call ไม่เกินทุก 0.5 วิ (กันกระตุกตอน remote ยิงถี่)
			if Dirty.calls and (os.clock() - lastCallRender) > 0.5 then
				lastCallRender = os.clock()
				pcall(renderCalls)
			end
			if os.clock() - lastStatus > 0.5 then
				lastStatus = os.clock()
				status.Text = string.format("rec:%s  total:%d  remotes:%d", Paused and "OFF" or "ON", Total, #Order)
			end
		end
	end
end)
