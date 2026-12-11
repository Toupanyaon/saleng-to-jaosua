# ถ่ายรูปปก

**ขนาดที่ Roblox ต้องการ:** 1920 × 1080 (16:9) ไฟล์ jpg หรือ png ไม่เกิน 3 MB ใส่ได้สูงสุด 10 รูป
อัปโหลดที่ Creator Hub > เกม > Thumbnails ถ้ามีระบบเลือกรูปให้แต่ละคน (Thumbnail personalization) ให้เปิดใช้ 2–5 รูป แล้วดูว่ารูปไหนคนกดมากสุด

## 5 รูปที่ต้องถ่าย

ต้องถ่ายหลังปั้นแมพจริงเสร็จ (แมพทดสอบตอนนี้เป็นบล็อกเปล่า ๆ)

| # | รูป | จัดฉากยังไง |
|---|---|---|
| 1 | เจอสร้อยทอง แสงทองพุ่ง | ถ่ายตอนฉากตำนานเล่น (วิธีเรียกอยู่ข้างล่าง) |
| 2 | สิบล้อของพูนบนถนน | ใส่ `DebugVehicle` = `tenWheeler` แล้วคุ้ยจนของเต็มรถ |
| 3 | โรงงานรีไซเคิลบนแปลง | ใส่ `DebugCash` แล้วอัปอาณาจักรถึงระดับ 3 |
| 4 | โดนขโมยกลางตลาดกลางคืน | เปิดทดสอบ 2 ผู้เล่น (Test > Clients and Servers) |
| 5 | แก๊ง 4 คนบนกระบะ | เปิดทดสอบ 4 ผู้เล่น |

## วิธีถ่าย

**1. ตั้งมุมกล้อง** (ตอนยังไม่กด Play) เลื่อนกล้องใน Studio ไปมุมที่ชอบ แล้ววางในช่อง Command Bar เปลี่ยนเลข `1` เป็นเลขรูป

```lua
local n=1 local s=game.ServerStorage local f=s:FindFirstChild("ThumbnailCams") or Instance.new("Folder",s) f.Name="ThumbnailCams" local p=Instance.new("Part") p.Name="Cam"..n p.Anchored=true p.Size=Vector3.one p.CFrame=workspace.CurrentCamera.CFrame p:AddTag("ThumbnailCam") p.Parent=f
```

มุมกล้องเก็บใน ServerStorage ผู้เล่นจริงไม่เห็นและไม่โหลด เซฟไฟล์เกมด้วย

**2. กด Play แล้วย้ายกล้องไปมุมนั้น** สลับเป็นมุมมอง Server ก่อน (ปุ่มกลางแถบบน) แล้ววาง

```lua
workspace.CurrentCamera.CameraType=Enum.CameraType.Scriptable workspace.CurrentCamera.CFrame=game.ServerStorage.ThumbnailCams.Cam1.CFrame
```

**3. เรียกฉากตำนาน (รูป 1)** ยืนหน้ากองขยะ มุมมอง Server แล้ววาง ถ้าจะเอามุมกล้องตัวเองให้ถ่ายจากหน้าต่าง Server

```lua
local p=game.Players:GetPlayers()[1] game.ReplicatedStorage.Remotes.LootFound:FireClient(p,"goldNecklace",nil,p.Character.HumanoidRootPart.Position-Vector3.new(0,3,0))
```

**4. ถ่าย** กด `Win + Shift + S` ลากเฉพาะภาพเกม แล้วย่อหรือขยายเป็น 1920 × 1080

## เคล็ดลับ

- รูปแรกสำคัญสุด ใช้รูป 1 หน้าตัวละครต้องเห็นชัดแม้ย่อเล็กเท่าแสตมป์
- ใส่คำได้ไม่เกิน 3 คำ ตัวใหญ่ ขอบหนา เช่น "เจอทอง!!"
