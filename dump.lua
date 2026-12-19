--=====================================================================
--  RBX Toolkit :: FULL GAME DUMPER  v1.0
--  ใช้กับ PC executor (Delta / Solara / Wave / Xeno / Synapse ฯลฯ)
--
--  ทำอะไร:
--   1) ไล่ทุก Service / ทุก Instance ทั้งเกม  → เก็บ Path + ClassName + Properties + Attributes
--   2) อ่าน Source ของ Script / LocalScript / ModuleScript ที่อ่านได้
--      ตัวที่อ่านไม่ได้ → เซฟ Bytecode ไว้ถอดข้างนอก
--   3) เก็บ Remote ทั้งหมด (RemoteEvent / RemoteFunction / UnreliableRemoteEvent)
--   4) เก็บ getnilinstances / getloadedmodules / ข้อมูล Place
--   5) ออกทั้งหน้าจอ (print) และไฟล์ (RbxDump/...)
--
--  วิธีใช้: วางทั้งไฟล์ใน executor แล้วกด Execute
--           รอจนขึ้น "DONE" แล้วไปเอาไฟล์ในโฟลเดอร์ RbxDump
--=====================================================================

local CONFIG = {
	OUT          = "RbxDump",   -- โฟลเดอร์ปลายทาง
	READ_SOURCE  = true,         -- อ่าน source สคริปต์
	SAVE_BC      = true,         -- เซฟ bytecode ของตัวที่อ่าน source ไม่ได้
	NIL_INSTANCE = true,         -- เก็บ instance ที่ Parent = nil
	GC_SCAN      = false,        -- สแกน getgc หา closure (หนัก-ช้า เปิดเองถ้าต้องการ)
	MAX_INST     = 400000,       -- เพดาน instance กันค้าง
	MAX_GC       = 60000,
	FLUSH        = 250,          -- เขียนไฟล์ทุกกี่รายการ
	PRINT_HEAD   = 25,           -- โชว์ source กี่ตัวแรกบนจอ (ที่เหลือลงไฟล์)
	PRINT_LINES  = 12,           -- โชว์ตัวละกี่บรรทัด
}

--=====================================================================
-- 0. API layer (รองรับหลาย executor)
--=====================================================================
local function pick(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if v ~= nil then return v end
	end
	return nil
end

local FS = {
	write  = pick(writefile, syn and syn.write_file, fluxus and fluxus.write_file),
	append = pick(appendfile, syn and syn.append_file, fluxus and fluxus.append_file),
	read   = pick(readfile, syn and syn.read_file, fluxus and fluxus.read_file),
	mkdir  = pick(makefolder, syn and syn.make_folder, fluxus and fluxus.create_folder),
	isdir  = pick(isfolder, syn and syn.is_folder, fluxus and fluxus.is_folder),
	isfile = pick(isfile, syn and syn.is_file, fluxus and fluxus.is_file),
	list   = pick(listfiles, syn and syn.list_files, fluxus and fluxus.list_files),
}

local EXEC = {
	namecall   = pick(hookmetamethod, nil),
	rawmt      = pick(getrawmetatable, nil),
	setro      = pick(setreadonly, nil),
	caller     = pick(checkcaller, nil),
	bytecode   = pick(getscriptbytecode, syn and syn.get_script_bytecode),
	decompile  = pick(decompile, syn and syn.decompile),
	scriptsrc  = pick(getscriptsource, getscriptcode),
	scripts    = pick(getscripts, getrunningscripts),
	modules    = pick(getloadedmodules, nil),
	nilinst    = pick(getnilinstances, nil),
	gc         = pick(getgc, nil),
	getprops   = pick(getproperties, nil),
	executor   = pick(identifyexecutor, getexecutorname),
	placeid    = game.PlaceId,
	jobid      = game.JobId,
}

local function safePrint(...)
	pcall(print, ...)
end

local function ts()
	return os.date("%H:%M:%S")
end

--=====================================================================
-- 1. Utils
--=====================================================================
local function esc(s)
	s = tostring(s)
	s = s:gsub("[\0\1-\31\\\"]", function(c)
		if c == '"' then return '\\"' end
		if c == "\\" then return "\\\\" end
		if c == "\n" then return "\\n" end
		if c == "\r" then return "\\r" end
		if c == "\t" then return "\\t" end
		return string.format("\\u%04x", c:byte())
	end)
	return s
end

local function jv(v, depth)
	depth = depth or 0
	local t = type(v)
	if t == "nil" then return "null" end
	if t == "boolean" then return tostring(v) end
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "null" end
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		return string.format("%.12g", v)
	end
	if t == "string" then return '"' .. esc(v) .. '"' end
	if t == "table" and depth < 6 then
		local n = #v
		local out = {}
		if n > 0 then
			for i = 1, math.min(n, 200) do out[i] = jv(v[i], depth + 1) end
			return "[" .. table.concat(out, ",") .. "]"
		end
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for i = 1, math.min(#keys, 120) do
			local k = keys[i]
			out[#out + 1] = '"' .. esc(k) .. '":' .. jv(v[k], depth + 1)
		end
		return "{" .. table.concat(out, ",") .. "}"
	end
	return '"' .. esc(tostring(v)) .. '"'
end

local function jrec(pairsList)
	local out = {}
	for i = 1, #pairsList, 2 do
		out[#out + 1] = '"' .. esc(pairsList[i]) .. '":' .. jv(pairsList[i + 1])
	end
	return "{" .. table.concat(out, ",") .. "}"
end

-- path ที่เอาไปรันต่อในเกมได้จริง
local function fullPath(inst)
	if inst == game then return "game" end
	local parts, cur, guard = {}, inst, 0
	while cur and cur ~= game do
		guard = guard + 1
		if guard > 400 then return nil end
		parts[#parts + 1] = cur.Name
		cur = cur.Parent
	end
	if not cur then return nil end -- detached จากเกม
	-- parts = [leaf ... service]
	local svc = parts[#parts]
	parts[#parts] = nil
	local head = 'game:GetService("' .. svc .. '")'
	-- rebuild from service down
	local segs = {}
	for i = #parts, 1, -1 do segs[#segs + 1] = parts[i] end
	local expr = head
	for i = 1, #segs do
		expr = expr .. ':FindFirstChild("' .. segs[i] .. '")'
	end
	return expr
end

local function shortPath(inst)
	local p = fullPath(inst)
	if not p then return "<detached>" end
	return p
end

--=====================================================================
-- 2. File sink (buffer + flush)
--=====================================================================
local Buf = {}
local BufN = 0

local function openFile(path)
	Buf[path] = Buf[path] or {}
	BufN = BufN + 0
end

local function push(path, line)
	openFile(path)
	local b = Buf[path]
	b[#b + 1] = line
	if #b >= CONFIG.FLUSH then
		local data = table.concat(b, "\n") .. "\n"
		Buf[path] = {}
		if FS.append then
			pcall(FS.append, path, data)
		elseif FS.write and FS.read and FS.isfile and FS.isfile(path) then
			local ok, old = pcall(FS.read, path)
			pcall(FS.write, path, (ok and old or "") .. data)
		elseif FS.write then
			pcall(FS.write, path, data)
		end
	end
end

local function flushAll()
	for path, b in pairs(Buf) do
		if #b > 0 then
			local data = table.concat(b, "\n") .. "\n"
			Buf[path] = {}
			if FS.append then
				pcall(FS.append, path, data)
			elseif FS.write and FS.read and FS.isfile and FS.isfile(path) then
				local ok, old = pcall(FS.read, path)
				pcall(FS.write, path, (ok and old or "") .. data)
			elseif FS.write then
				pcall(FS.write, path, data)
			end
		end
	end
end

local function reset(path)
	if FS.write then pcall(FS.write, path, "") end
	Buf[path] = {}
end

--=====================================================================
-- 3. Properties (อ่านเท่าที่ executor ทำได้)
--=====================================================================
local DEFAULT_PROPS = { "Name", "ClassName", "Archivable" }

local PROP_MAP = {
	BasePart            = { "Position", "Size", "CFrame", "Anchored", "CanCollide", "Transparency", "Material", "Color", "CanTouch" },
	MeshPart            = { "Position", "Size", "Anchored", "Transparency", "MeshId", "TextureID" },
	Model               = { "PrimaryPart" },
	ValueBase           = { "Value" },
	StringValue         = { "Value" },
	NumberValue         = { "Value" },
	BoolValue           = { "Value" },
	IntValue            = { "Value" },
	ObjectValue         = { "Value" },
	CFrameValue         = { "Value" },
	Vector3Value        = { "Value" },
	Color3Value         = { "Value" },
	BrickColorValue     = { "Value" },
	Player              = { "DisplayName", "UserId", "Team", "Character", "AccountAge" },
	Humanoid            = { "Health", "MaxHealth", "WalkSpeed", "JumpPower", "HipHeight", "DisplayName" },
	Camera              = { "CFrame", "FieldOfView", "CameraType" },
	Light               = { "Brightness", "Color", "Enabled", "Range" },
	PointLight          = { "Brightness", "Color", "Enabled", "Range" },
	SpotLight           = { "Brightness", "Color", "Enabled", "Range", "Angle" },
	SurfaceGui          = { "Adornee", "Face", "Enabled" },
	BillboardGui        = { "Adornee", "Enabled", "Size" },
	GuiObject           = { "Visible", "Size", "Position", "AnchorPoint", "BackgroundTransparency", "ZIndex" },
	TextLabel           = { "Text", "TextColor3", "TextSize", "Font", "Visible", "BackgroundTransparency", "TextTransparency" },
	TextButton          = { "Text", "TextColor3", "TextSize", "Visible" },
	TextBox             = { "Text", "PlaceholderText", "TextColor3", "Visible" },
	ImageLabel          = { "Image", "ImageTransparency", "Visible", "Size" },
	Frame               = { "Visible", "Size", "Position", "BackgroundColor3", "BackgroundTransparency" },
	Sound               = { "SoundId", "Volume", "Playing", "Looped", "TimeLength" },
	Animation           = { "AnimationId" },
	AnimationTrack      = { "Animation", "Speed", "IsPlaying", "WeightCurrent" },
	Decal               = { "Texture", "Transparency", "Face" },
	Texture             = { "Texture", "Transparency", "StudsPerTileU", "StudsPerTileV", "Face" },
	SpecialMesh         = { "MeshType", "MeshId", "TextureId", "Scale" },
	ParticleEmitter     = { "Texture", "Rate", "Enabled", "Lifetime" },
	Tool                = { "CanBeDropped", "RequiresHandle", "ToolTip", "Grip" },
	Team                = { "TeamColor", "AutoAssignable" },
	Terrain             = { "WaterColor", "WaterWaveSize" },
	RemoteEvent         = { "Name" },
	RemoteFunction      = { "Name" },
	ModuleScript        = { "Name" },
}

local function propList(inst)
	local cls = inst.ClassName
	local list = PROP_MAP[cls]
	if list then return list end
	local ok, isa = pcall(function() return inst:IsA("BasePart") end)
	if ok and isa then return PROP_MAP.BasePart end
	local ok2, isv = pcall(function() return inst:IsA("ValueBase") end)
	if ok2 and isv then return PROP_MAP.ValueBase end
	local ok3, isg = pcall(function() return inst:IsA("GuiObject") end)
	if ok3 and isg then return PROP_MAP.GuiObject end
	local ok4, isl = pcall(function() return inst:IsA("Light") end)
	if ok4 and isl then return PROP_MAP.Light end
	return DEFAULT_PROPS
end

local function readValue(v)
	local t = type(v)
	if t == "string" then
		if #v > 300 then return v:sub(1, 300) .. "...<+" .. (#v - 300) .. ">" end
		return v
	end
	if t == "number" or t == "boolean" or t == "nil" then return v end
	if t == "table" then
		local out, n = {}, 0
		for k, val in pairs(v) do
			n = n + 1
			if n > 40 then break end
			out[tostring(k)] = tostring(val)
		end
		return out
	end
	local ok, s = pcall(tostring, v)
	return ok and s or ("<" .. t .. ">")
end

local function readProps(inst)
	local out = {}
	if EXEC.getprops then
		local ok, props = pcall(EXEC.getprops, inst)
		if ok and type(props) == "table" then
			local n = 0
			for k, v in pairs(props) do
				n = n + 1
				if n > 200 then break end
				out[k] = readValue(v)
			end
			return out
		end
	end
	for _, name in ipairs(propList(inst)) do
		local ok, val = pcall(function() return inst[name] end)
		if ok and val ~= nil then
			out[name] = readValue(val)
		end
	end
	return out
end

--=====================================================================
-- 4. Script source
--=====================================================================
local SCRIPT_CLASSES = {
	Script = true, LocalScript = true, ModuleScript = true,
}

local scriptCount = 0
local scriptOk, scriptBC, scriptFail = 0, 0, 0

local function safeName(s, i)
	s = tostring(s or "script"):gsub("[^%w%-_%.]", "_")
	if #s > 60 then s = s:sub(1, 60) end
	return string.format("%05d_%s", i, s)
end

local function grabScript(inst, idx)
	local path = fullPath(inst) or "<detached>"
	local res = { path = path, cls = inst.ClassName, name = inst.Name }

	-- 1) source ตรง ๆ
	if CONFIG.READ_SOURCE then
		local ok, src = pcall(function() return inst.Source end)
		if ok and type(src) == "string" and #src > 0 then
			res.source, res.how = src, "Source"
		end
	end
	-- 2) getscriptsource / getscriptcode
	if not res.source and CONFIG.READ_SOURCE and EXEC.scriptsrc then
		local ok, src = pcall(EXEC.scriptsrc, inst)
		if ok and type(src) == "string" and #src > 0 then
			res.source, res.how = src, "getscriptsource"
		end
	end
	-- 3) decompile
	if not res.source and CONFIG.READ_SOURCE and EXEC.decompile then
		local ok, src = pcall(EXEC.decompile, inst)
		if ok and type(src) == "string" and #src > 0 then
			res.source, res.how = src, "decompile"
		end
	end
	-- 4) bytecode
	if not res.source and CONFIG.SAVE_BC and EXEC.bytecode then
		local ok, bc = pcall(EXEC.bytecode, inst)
		if ok and type(bc) == "string" and #bc > 0 then
			res.bytecode, res.how = bc, "bytecode"
		end
	end

	local base = CONFIG.OUT .. "/scripts/" .. safeName(inst.Name, idx)
	if res.source then
		if FS.write then pcall(FS.write, base .. ".lua", res.source) end
		scriptOk = scriptOk + 1
	elseif res.bytecode then
		if FS.write then pcall(FS.write, base .. ".luac", res.bytecode) end
		scriptBC = scriptBC + 1
	else
		scriptFail = scriptFail + 1
		res.note = "อ่านไม่ได้ (executor ไม่มีสิทธิ์)"
	end

	push(CONFIG.OUT .. "/scripts_index.jsonl", jrec({
		"path", res.path, "class", res.cls, "name", res.name,
		"how", res.how or "none",
		"bytes", res.source and #res.source or (res.bytecode and #res.bytecode or 0),
		"file", res.source and (base .. ".lua") or (res.bytecode and (base .. ".luac") or nil),
	}))

	-- โชว์บนจอบ้าง
	if res.source and idx <= CONFIG.PRINT_HEAD then
		safePrint("")
		safePrint("───────── [" .. idx .. "] " .. res.cls .. "  " .. res.name)
		safePrint("path: " .. res.path)
		local lines = 0
		for line in res.source:gmatch("[^\n]*") do
			lines = lines + 1
			if lines > CONFIG.PRINT_LINES then break end
			safePrint("  " .. line)
		end
		safePrint("  ... (" .. #res.source .. " bytes, saved to " .. base .. ".lua)")
	end

	return res
end

--=====================================================================
-- 5. Walk the whole game
--=====================================================================
local function dirExists(p)
	if FS.isdir then
		local ok, v = pcall(FS.isdir, p)
		return ok and v
	end
	return false
end

local function main()
	local t0 = os.clock()

	print("══════════════════════════════════════════════")
	print(" RBX Toolkit FULL DUMPER  v1.0")
	print("══════════════════════════════════════════════")
	print("executor : " .. tostring(EXEC.executor and select(2, pcall(EXEC.executor)) or "unknown"))
	print("place    : " .. tostring(game.PlaceId))
	print("job      : " .. tostring(game.JobId))
	print("เขียนไฟล์: " .. tostring(FS.write ~= nil))
	print("")

	if dirExists(CONFIG.OUT) and FS.write == nil then
		print("ไม่สามารถเขียนไฟล์ได้ (executor ไม่รองรับ writefile) — จะแสดงบนจออย่างเดียว")
	end

	-- โฟลเดอร์
	if FS.mkdir then
		pcall(FS.mkdir, CONFIG.OUT)
		pcall(FS.mkdir, CONFIG.OUT .. "/scripts")
	end

	local fTree   = CONFIG.OUT .. "/tree.txt"
	local fJSON   = CONFIG.OUT .. "/instances.jsonl"
	local fRemote = CONFIG.OUT .. "/remotes.txt"
	local fInfo   = CONFIG.OUT .. "/info.txt"
	local fIndex  = CONFIG.OUT .. "/scripts_index.jsonl"
	reset(fTree); reset(fJSON); reset(fRemote); reset(fIndex)

	-- info header
	local info = {
		"place_id=" .. tostring(game.PlaceId),
		"job_id=" .. tostring(game.JobId),
		"game_name=" .. tostring(game:GetService("MarketplaceService") and "?" or "?"),
		"executor=" .. tostring(select(2, pcall(function() return identifyexecutor() end))),
		"time=" .. os.date("%Y-%m-%d %H:%M:%S"),
	}
	if FS.write then pcall(FS.write, fInfo, table.concat(info, "\n") .. "\n") end

	-- ── 5.1 walk
	print("[1/5] ไล่ทุก Instance ทั้งเกม...")
	local stack = { { inst = game, depth = 0 } }
	local total, capped = 0, false
	local remotes = {}
	local scriptIdx = 0
	local services = {}

	while #stack > 0 do
		local node = table.remove(stack)
		local inst, depth = node.inst, node.depth
		total = total + 1

		if total > CONFIG.MAX_INST then capped = true; break end

		local okName, name = pcall(function() return inst.Name end)
		if not okName then name = "?" end
		local okCls, cls = pcall(function() return inst.ClassName end)
		if not okCls then cls = "?" end

		-- tree.txt
		push(fTree, string.rep("  ", math.min(depth, 60)) .. name .. " [" .. cls .. "]")

		-- jsonl
		local okPath, path = pcall(fullPath, inst)
		if not okPath then path = nil end
		push(fJSON, jrec({
			"path", path or "<detached>",
			"name", name,
			"class", cls,
			"depth", depth,
			"props", readProps(inst),
		}))

		-- remotes
		if cls == "RemoteEvent" or cls == "RemoteFunction" or cls == "UnreliableRemoteEvent" then
			local rp = path or "<detached>"
			remotes[#remotes + 1] = cls .. "\t" .. rp
			push(fRemote, cls .. "\t" .. rp)
		end

		-- scripts
		if SCRIPT_CLASSES[cls] and (CONFIG.READ_SOURCE or CONFIG.SAVE_BC) then
			scriptIdx = scriptIdx + 1
			pcall(grabScript, inst, scriptIdx)
		end

		-- children
		local okKids, kids = pcall(function() return inst:GetChildren() end)
		if okKids and kids then
			for i = #kids, 1, -1 do
				stack[#stack + 1] = { inst = kids[i], depth = depth + 1 }
			end
		end

		if total % 2000 == 0 then
			if FS.write then flushAll() end
			task.wait()
		end
	end

	print(string.format("      เจอ %d instances%s", total, capped and " (ถึงเพดานแล้ว)" or ""))
	print(string.format("      เจอ %d remotes, %d scripts", #remotes, scriptIdx))

	-- ── 5.2 services list
	print("[2/5] เก็บรายชื่อ Service...")
	local svcList = {}
	if FS.write then
		for _, name in ipairs({ "Workspace","Players","Lighting","ReplicatedStorage","ReplicatedFirst",
			"ServerScriptService","ServerStorage","StarterGui","StarterPack","StarterPlayer","SoundService",
			"Chat","TextChatService","Teams","PathfindingService","PhysicsService","TweenService",
			"RunService","UserInputService","ContextActionService","MarketplaceService","TeleportService",
			"HttpService","DataStoreService","MemoryStoreService","MessagingService","ContentProvider",
			"CollectionService","LocalizationService","GuiService","VRService","SocialService",
			"TestService","LogService","PolicyService","GroupService" }) do
			local ok, svc = pcall(function() return game:GetService(name) end)
			if ok and svc then svcList[#svcList + 1] = name end
		end
		pcall(FS.write, CONFIG.OUT .. "/services.txt", table.concat(svcList, "\n") .. "\n")
	end

	-- ── 5.3 nil instances
	if CONFIG.NIL_INSTANCE and EXEC.nilinst and FS.write then
		print("[3/5] เก็บ instance ที่ไม่มี Parent (getnilinstances)...")
		local fNil = CONFIG.OUT .. "/nil_instances.jsonl"
		reset(fNil)
		local ok, list = pcall(EXEC.nilinst)
		if ok and type(list) == "table" then
			local n = 0
			for _, inst in ipairs(list) do
				n = n + 1
				if n > 50000 then break end
				local ok2, cls = pcall(function() return inst.ClassName end)
				if ok2 then
					push(fNil, jrec({
						"class", cls,
						"name", select(2, pcall(function() return inst.Name end)),
						"props", readProps(inst),
					}))
				end
			end
			print(string.format("      เจอ %d ตัว", n))
		else
			print("      executor นี้ไม่รองรับ getnilinstances")
		end
	else
		print("[3/5] ข้าม nil instances")
	end

	-- ── 5.4 loaded modules
	print("[4/5] เก็บ loaded modules...")
	if EXEC.modules and FS.write then
		local ok, mods = pcall(EXEC.modules)
		if ok and type(mods) == "table" then
			local lines = {}
			for _, m in ipairs(mods) do
				local ok2, nm = pcall(function() return m.Name end)
				lines[#lines + 1] = tostring(ok2 and nm or "?") .. "\t" .. tostring(fullPath(m) or "<detached>")
			end
			pcall(FS.write, CONFIG.OUT .. "/loaded_modules.txt", table.concat(lines, "\n") .. "\n")
			print(string.format("      เจอ %d modules", #mods))
		end
	end

	-- ── 5.5 gc scan (optional)
	if CONFIG.GC_SCAN and EXEC.gc and FS.write then
		print("[5/5] สแกน getgc (อาจใช้เวลา)...")
		local ok, gc = pcall(EXEC.gc, false, true)
		if ok and type(gc) == "table" then
			local f = CONFIG.OUT .. "/gc_closures.txt"
			reset(f)
			local n = 0
			for _, v in ipairs(gc) do
				if type(v) == "function" then
					local ok2, info = pcall(function() return debug.info(v, "s") end)
					n = n + 1
					if n > CONFIG.MAX_GC then break end
					push(f, tostring(n) .. "\t" .. tostring(ok2 and info or "?"))
				end
			end
			print(string.format("      เจอ %d closures", n))
		end
	else
		print("[5/5] ข้าม gc scan (ปิดไว้)")
	end

	flushAll()

	-- ── สรุป
	local elapsed = os.clock() - t0
	print("")
	print("══════════════════════════════════════════════")
	print(" DONE  ใช้เวลา " .. string.format("%.1f", elapsed) .. " วินาที")
	print(" อ่าน source ได้ : " .. scriptOk .. " ตัว")
	print(" ได้ bytecode   : " .. scriptBC .. " ตัว")
	print(" อ่านไม่ได้     : " .. scriptFail .. " ตัว")
	print(" remotes        : " .. #remotes)
	print(" ไฟล์อยู่ใน     : " .. CONFIG.OUT .. "/")
	print("   tree.txt / instances.jsonl / remotes.txt / scripts_index.jsonl / scripts/")
	print("══════════════════════════════════════════════")

	if #remotes > 0 then
		print("")
		print("REMOTES (ทั้งหมด):")
		for i = 1, math.min(#remotes, 80) do
			print("  " .. remotes[i])
		end
		if #remotes > 80 then print("  ... อีก " .. (#remotes - 80) .. " ตัว (ดูในไฟล์)") end
	end
end

local ok, err = pcall(main)
if not ok then
	print("ERROR: " .. tostring(err))
	print("ถ้าเป็นเพราะ writefile ไม่มี ให้ลอง executor ตัวอื่น (Delta / Wave / Solara)")
end
