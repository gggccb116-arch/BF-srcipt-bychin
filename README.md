# RBX Toolkit — Roblox Dumper + Remote Spy

ชุดเครื่องมือสำหรับ **PC executor** (Delta / Solara / Wave / Xeno / Synapse ฯลฯ)
แตกไฟล์แล้วจะได้ 3 ไฟล์

```
dump.lua          ← ตัว dump ทั้งเกม
remote_spy.lua    ← ตัวดัก remote + GUI + replay
README.md         ← ไฟล์นี้
```

โหลดทีละไฟล์ อย่าโหลดพร้อมกันตอนแรก (ตัว dump กินแรง)
ถ้าจะใช้ทั้งคู่: โหลด `remote_spy.lua` ก่อน แล้วค่อยโหลด `dump.lua`

---

## 1) dump.lua — โครงเกมทั้งหมด

**วิธีใช้**: เปิด executor → วางโค้ดทั้งไฟล์ → Execute → รอจนขึ้น `DONE`

**ผลลัพธ์** อยู่ในโฟลเดอร์ `RbxDump/` (ดูได้จาก File Explorer ของ executor หรือ `listfiles("RbxDump")`)

| ไฟล์ | คืออะไร |
|---|---|
| `tree.txt` | โครงทั้งเกม แบบย่อหน้าให้ดูง่าย |
| `instances.jsonl` | ทุก instance: path / ชื่อ / class / properties (JSON ต่อบรรทัด) |
| `remotes.txt` | Remote ทุกตัวในเกม (path เอาไปใช้ต่อได้เลย) |
| `scripts/*.lua` | source ของสคริปต์ที่อ่านได้ |
| `scripts/*.luac` | bytecode ของตัวที่อ่าน source ไม่ได้ |
| `scripts_index.jsonl` | ดัชนีว่าสคริปต์ไหนอยู่ path ไหน เซฟเป็นไฟล์อะไร |
| `nil_instances.jsonl` | instance ที่ไม่มี Parent (บางทีมีของดีซ่อนอยู่) |
| `loaded_modules.txt` | module ที่โหลดอยู่ |
| `services.txt` | service ที่เรียกได้ |

**ปรับได้ที่บล็อก CONFIG ด้านบนไฟล์**

```lua
MAX_INST    = 400000  -- เพดานจำนวน instance (เกมใหญ่จัด ลดได้ถ้าเครื่องอืด)
GC_SCAN     = false   -- true = สแกน closure ทั้งเกม (ช้ามาก เปิดเมื่อจำเป็น)
PRINT_HEAD  = 25      -- โชว์ source กี่ตัวแรกบนจอ
```

**อ่าน source ได้แค่ไหน**: ขึ้นกับ executor
- ตัวที่ดี (Synapse / Wave / Delta บางเวอร์ชัน) → `getscriptbytecode` + decompile ได้
- ตัวฟรีทั่วไป → ได้เฉพาะสคริปต์ที่เกมปล่อยมาฝั่ง client จริง ๆ
- สคริปต์ฝั่ง server ล้วน ๆ **ไม่มีทางอ่านได้จาก client** (ไม่ใช่โค้ดพัง — เป็นข้อจำกัดของเกม)
- ตัวที่อ่านไม่ได้จะถูกเซฟเป็น `.luac` ไว้ เอาไปถอดด้วยเครื่องมือแยกได้

---

## 2) remote_spy.lua — ดัก remote + replay

**วิธีใช้**: วางทั้งไฟล์ → Execute → จะมีหน้าต่างขึ้นกลางจอ
**ปุ่มลัด**: `RightShift` เปิด/ปิดหน้าต่าง

### หน้าต่างแบ่งเป็น
- **ซ้าย** = ลิสต์ remote ทั้งเกม (ตัวที่ถูกเรียกบ่อยจะอยู่บนสุด + มีเลขจำนวนครั้ง)
  พิมพ์ในช่องค้นหาเพื่อกรองได้ (ค้นจากชื่อหรือ path)
- **ขวา** = ประวัติการเรียกของ remote ที่เลือก (เวลา + args)
- **ล่าง** = ช่อง args ที่แก้ได้ + ปุ่ม `▶ REPLAY`

### ปุ่มล่าง
| ปุ่ม | ทำอะไร |
|---|---|
| `⏸ หยุดดัก` | หยุดบันทึกชั่วคราว (remote ยังทำงานปกติ) |
| `🖨 console` | เปิด/ปิดการปริ๊นลง console |
| `💾 เซฟ` | เซฟเป็น `ZakaSpy/spy_<วันเวลา>.txt` + `.json` |
| `⟳ สแกน` | ไล่หา remote ใหม่ทั้งเกม (ทำอัตโนมัติตอนเปิดอยู่แล้ว) |

### การ replay (สำคัญ)
1. คลิก call ทางขวา → args จะเด้งลงช่องล่าง
2. แก้ args ได้ตามใจ (เป็นโค้ด Lua: `"ข้อความ", 123, {a=1}, true`)
3. กด `▶ REPLAY` → ยิงเข้าตัว remote นั้นทันที

args รองรับทั้ง table / string / number / bool / nil / Instance (`game:GetService(...)...`) /
Vector3 / CFrame / Color3 / UDim2 / Enum

### ข้อจำกัด (พูดตรง ๆ)
- ดักได้เฉพาะการเรียกแบบ `remote:FireServer(...)` / `:InvokeServer(...)` ซึ่งคือ 99% ของเกม
  (ถ้าเกมเรียกแบบ `remote.FireServer(remote, ...)` แบบนั้นจะไม่ติด — หายากมาก)
- `:FireAllClients` / `:FireClient` เป็นของฝั่ง server ดักจาก client ไม่ได้
- ถ้า executor ไม่มี `getrawmetatable` / `getnamecallmethod` จะ hook ไม่ติด (จะขึ้นข้อความบอก)
- เก็บย้อนหลัง 300 ครั้ง/remote และรวม 5000 ครั้ง (ปรับได้ที่ CONFIG ด้านบน)

---

## ปรับแต่งเร็ว ๆ

```lua
-- remote_spy.lua
MAX_PER_REMOTE = 300      -- เก็บกี่ครั้งต่อ 1 remote
MAX_TOTAL      = 5000     -- เก็บรวมทั้งเกม
PRINT_CALLS    = true     -- ปริ๊นลง console ตั้งแต่เปิด
KEY            = Enum.KeyCode.RightShift  -- ปุ่มเปิด/ปิด GUI
```

---

## หมายเหตุ
- ทุกอย่างทำงานในเครื่องคุณ ไม่ส่งข้อมูลออกไปไหน
- ใช้กับเกมที่คุณมีสิทธิ์ทดสอบเท่านั้น
