-- I SO GOD | Car Wash Farm v5
local Players=game:GetService("Players")
local PFS=game:GetService("PathfindingService")
local VIM=game:GetService("VirtualInputManager")
local RS=game:GetService("ReplicatedStorage")
local player=Players.LocalPlayer
local V3=Vector3.new

local JOB,BANK=V3(290,13,-24),V3(345,13,-73)
local CARS={V3(296,13,71),V3(308,13,105),V3(334,13,103),V3(294,13,44),V3(295,13,19),V3(296,13,-8)}
local BANK_AT=2000
local SPEED,PATH_RADIUS=14,4 -- ความเร็วลอย, รัศมีคำนวณเส้นทาง
local WASH_MAX=8 -- วินาทีสูงสุดต่อคราบหนึ่งจุด

local running,status,washed,earned,seconds=false,"หยุดอยู่",0,0,0
local skip=setmetatable({},{__mode="k"})
local dumped,jobByPrompt,patrol=false,false,1

local function char()
	local c=player.Character
	local h=c and c:FindFirstChildOfClass("Humanoid")
	local r=c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health>0 then return c,h,r end
end
local function flat(a,b) return ((a-b)*V3(1,0,1)).Magnitude end

local RunService=game:GetService("RunService")
local old=workspace:FindFirstChild("CarWashTrail"); if old then old:Destroy() end
local trail=Instance.new("Folder"); trail.Name,trail.Parent="CarWashTrail",workspace

local function drawArrows(from,points) -- ลูกศรเหลืองติดพื้น
	trail:ClearAllChildren()
	local rp=RaycastParams.new(); rp.FilterType=Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances={trail,player.Character}
	local function chevron(p,dir)
		local hit=workspace:Raycast(p+V3(0,2,0),V3(0,-12,0),rp)
		local at=V3(p.X,(hit and hit.Position.Y or p.Y-2.8)+0.06,p.Z)
		local side=V3(-dir.Z,0,dir.X)
		for _,k in ipairs({-1,1}) do
			local tip,tail=at+dir*0.6,at-dir*0.4+side*(0.8*k)
			local a=Instance.new("Part")
			a.Material,a.Color,a.Size=Enum.Material.Neon,Color3.fromRGB(255,210,0),V3(0.3,0.08,(tip-tail).Magnitude+0.15)
			a.CFrame,a.Anchored,a.CanCollide,a.CanTouch,a.CanQuery,a.CastShadow,a.Parent=CFrame.lookAt((tip+tail)/2,tip),true,false,false,false,false,trail
		end
	end
	local prev,left=from,2
	for _,wp in ipairs(points) do
		local v=(wp.Position-prev)*V3(1,0,1); local len=v.Magnitude
		if len>0.1 then
			local t=left
			while t<=len do chevron(prev:Lerp(wp.Position,t/len),v.Unit); t+=3 end
			left=t-len
		end
		prev=wp.Position
	end
end

local readyAt=0
player.CharacterAdded:Connect(function(c)
	-- เกิดใหม่: ล้างสถานะเก่า แล้วคำนวณเส้นทางใหม่จากจุดเกิด
	readyAt=math.huge; jobByPrompt,patrol=false,1; table.clear(skip)
	trail:ClearAllChildren(); workspace.CurrentCamera.CameraType=Enum.CameraType.Custom
	status="เกิดใหม่ รอโหลดตัวละคร"
	c:WaitForChild("HumanoidRootPart",20); c:WaitForChild("Humanoid",20)
	readyAt=os.clock()+3
end)

local function findPath(a,b)
	for _,r in ipairs({PATH_RADIUS,2,1}) do
		local path=PFS:CreatePath({AgentRadius=r,AgentHeight=5,AgentCanJump=true,AgentCanClimb=true})
		local ok=pcall(path.ComputeAsync,path,a,b)
		if ok and path.Status==Enum.PathStatus.Success then return path:GetWaypoints() end
	end
	local gap=b-a
	if gap.Magnitude>120 then
		local mid=a+gap.Unit*100
		local path=PFS:CreatePath({AgentRadius=2,AgentCanJump=true})
		local ok=pcall(path.ComputeAsync,path,a,mid)
		if ok and path.Status==Enum.PathStatus.Success then return path:GetWaypoints() end
	end
	return {{Position=b}}
end

local function walk(pos,near) -- ลอยตัวไปตามเส้นทาง
	local mine,hum,hrp=char(); if not hrp then return false end
	near=near or 3
	if flat(hrp.Position,pos)<=near then return true end
	local points=findPath(hrp.Position,pos)
	drawArrows(hrp.Position,points)
	for _,wp in ipairs(points) do
		if wp.Action==Enum.PathWaypointAction.Jump then hum.Jump=true end
		local t,limit=os.clock(),flat(hrp.Position,wp.Position)/SPEED+2
		local startAt=hrp.Position
		while running and mine==player.Character and hum.Health>0 and flat(hrp.Position,wp.Position)>0.6 do
			local dt=math.min(RunService.Heartbeat:Wait(),0.1)
			local d=(wp.Position-hrp.Position)*V3(1,0,1)
			if d.Magnitude<=0.05 then break end
			local dir=d.Unit
			local np=hrp.Position+dir*math.min(d.Magnitude,SPEED*dt)
			hrp.CFrame=CFrame.lookAt(np,np+dir)
			local v=hrp.AssemblyLinearVelocity; hrp.AssemblyLinearVelocity=V3(0,v.Y,0)
			if os.clock()-t>1 and flat(hrp.Position,startAt)<1 then hum:MoveTo(wp.Position); status="ลอยไม่ขยับ ใช้เดินแทน"; task.wait(1.5); break end
			if os.clock()-t>limit then hum.Jump=true; trail:ClearAllChildren(); return false end -- ติด: คำนวณใหม่จากจุดนี้
		end
		if not running or mine~=player.Character or hum.Health<=0 then trail:ClearAllChildren(); return false end
		if flat(hrp.Position,pos)<=near then break end
	end
	trail:ClearAllChildren()
	return flat(hrp.Position,pos)<=near+2
end

local function guiHas(words)
	for _,d in ipairs(player.PlayerGui:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible then
			local t=(d.Text.." "..d.ContentText):lower()
			for _,w in ipairs(words) do
				if t:find(w,1,true) then
					local p,shown=d,true
					while p and p~=player.PlayerGui do
						if (p:IsA("GuiObject") and not p.Visible) or (p:IsA("ScreenGui") and not p.Enabled) then shown=false; break end
						p=p.Parent
					end
					if shown then return true end
				end
			end
		end
	end
	return false
end
local function ownTag() -- ป้ายอาชีพบนหัวตัวเอง
	local c=player.Character; if not c then return false end
	local roots={c}
	for _,g in ipairs(player.PlayerGui:GetChildren()) do if g:IsA("BillboardGui") and g.Adornee and g.Adornee:IsDescendantOf(c) then table.insert(roots,g) end end
	for _,r in ipairs(roots) do
		for _,l in ipairs(r:GetDescendants()) do
			if l:IsA("TextLabel") then
				local t=(l.Text.." "..l.ContentText):lower()
				if t:find("lavacoches",1,true) or t:find("car wash",1,true) or t:find("ล้างรถ",1,true) then return true end
			end
		end
	end
	return false
end
local function hasJob()
	if not jobByPrompt and (ownTag() or guiHas({"เลิกงาน","quit job","renunciar","dejar trabajo","dejar el trabajo","dejar empleo"})) then jobByPrompt=true end
	return jobByPrompt
end

-- ข้อความสีเขียวบนจอ (เทียบก่อน/หลังกดรับงาน)
local function greenTexts()
	local list={}
	for _,d in ipairs(player.PlayerGui:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible and d.TextTransparency<0.9
			and #d.Text>8 and not d.Text:find("$",1,true) and not d:FindFirstAncestor("CarWashBar")
			and not (d:FindFirstAncestorWhichIsA("ScreenGui") and d:FindFirstAncestorWhichIsA("ScreenGui"):GetAttribute("MarioHubUI")) then
			local h,sat,v=d.TextColor3:ToHSV()
			local rich=d.Text:lower()
			if (h>0.22 and h<0.45 and sat>0.3 and v>0.4) or rich:find("<font color=\"#[0-7]%x[a-f]%x") then
				local p,shown=d,true
				while p and p~=player.PlayerGui do
					if (p:IsA("GuiObject") and not p.Visible) or (p:IsA("ScreenGui") and not p.Enabled) then shown=false; break end
					p=p.Parent
				end
				if shown then list[d]=d.Text end
			end
		end
	end
	return list
end

local holdTime=setmetatable({},{__mode="k"})
local function pressPrompt(p,try)
	holdTime[p]=holdTime[p] or p.HoldDuration
	local hold=math.max(holdTime[p],0.5)
	local key=p.KeyboardKeyCode~=Enum.KeyCode.Unknown and p.KeyboardKeyCode or Enum.KeyCode.E
	if try>=2 and fireproximityprompt then pcall(fireproximityprompt,p); task.wait(hold); return end
	pcall(function() p.HoldDuration=hold; p:InputHoldBegin() end)
	VIM:SendKeyEvent(true,key,false,game)
	task.wait(hold+0.35)
	pcall(function() p:InputHoldEnd() end)
	VIM:SendKeyEvent(false,key,false,game)
end

local function jobPrompt()
	local best,bd
	for _,p in ipairs(workspace:GetDescendants()) do
		if p:IsA("ProximityPrompt") and p.Enabled and p.Parent then
			local part=p.Parent
			local pos=part:IsA("Attachment") and part.WorldPosition or part:IsA("BasePart") and part.Position or part:IsA("Model") and part:GetPivot().Position
			local d=pos and flat(pos,JOB)
			if d and d<16 and (not bd or d<bd) then best,bd=p,d end
		end
	end
	return best
end

local function takeJob()
	status="ไปสมัครงาน"
	walk(JOB,1.5)
	for try=1,2 do
		if not running or hasJob() then return end
		local p=jobPrompt()
		if not p then status="ไม่เจอปุ่มสมัครงานที่จุด #1"; task.wait(1); return end
		local before=p.ActionText..p.ObjectText
		if before:find("จบงาน",1,true) then jobByPrompt=true; return end
		local green=greenTexts()
		status="กดรับงานครั้งที่ "..try
		pressPrompt(p,try)
		local t=os.clock()
		while os.clock()-t<3 do
			if hasJob() then return end
			-- ปุ่มเปลี่ยนข้อความ = รับงานแล้ว (กดซ้ำจะกลายเป็นจบงาน)
			if p.Parent and p.ActionText..p.ObjectText~=before then jobByPrompt=true; return end
			for label,text in pairs(greenTexts()) do
				if green[label]~=text then jobByPrompt=true; status="รับงานแล้ว"; return end
			end
			task.wait(0.15)
		end
	end
	status="ยังไม่เห็นว่าได้งาน (ถ้าได้แล้ว แตะแถบนี้)"; task.wait(4)
end

local function money()
	local best,bx
	for _,d in ipairs(player.PlayerGui:GetDescendants()) do
		if d:IsA("TextLabel") and d.Visible then
			local s=d.Text:match("^%s*%$%s*([%d,]+)%s*$")
			if s and d.AbsolutePosition.Y<120 and d.AbsolutePosition.X>(bx or -1) then bx,best=d.AbsolutePosition.X,tonumber((s:gsub(",",""))) end
		end
	end
	return best
end

local function deposit(amount)
	status="เดินไปฝากเงิน"
	if not walk(BANK,4) then return end
	status="ฝากเงิน $"..amount
	pcall(function() RS.Remotes.Request:InvokeServer("bank.transfer",{op="deposit",amount=amount}) end)
	task.wait(1.5)
end

-- หารถที่มีป้าย "Coche sucio" ใกล้จุดล้าง
local function guiPos(l)
	local g=l:FindFirstAncestorWhichIsA("BillboardGui") or l:FindFirstAncestorWhichIsA("SurfaceGui")
	local a=g and (g.Adornee or g.Parent)
	if not a then return end
	if a:IsA("Attachment") then return a.WorldPosition end
	if a:IsA("BasePart") then return a.Position end
	if a:IsA("Model") then return a:GetPivot().Position end
end
local function findCar(from)
	local best,bd
	for _,root in ipairs({workspace,player.PlayerGui}) do
		for _,l in ipairs(root:GetDescendants()) do
			if l:IsA("TextLabel") then
				local t=(l.Text.." "..l.ContentText):lower()
				if t:find("coche sucio",1,true) or t:find("dirty car",1,true) or t:find("รถสกปรก",1,true) then
					local pos=guiPos(l)
					if pos then
						for _,pin in ipairs(CARS) do
							if flat(pos,pin)<30 then
								local d=flat(pos,from)
								if not bd or d<bd then best,bd={pos=pos},d end
								break
							end
						end
					end
				end
			end
		end
	end
	return best
end

local function isDirt(p)
	local n=(p.Name.." "..(p.Parent and p.Parent.Name or "")):lower()
	for _,w in ipairs({"dirt","mud","stain","sucie","mancha","barro","grime","splat"}) do
		if n:find(w,1,true) then return true end
	end
	local h,s,v=p.Color:ToHSV()
	return h>0.04 and h<0.13 and s>0.35 and v>0.3 and p.Size.Magnitude<9 -- สีน้ำตาลของคราบ
end

local function findDirt(car,from)
	local best,bd,near=nil,nil,{}
	for _,p in ipairs(workspace:GetDescendants()) do
		if p:IsA("BasePart") and flat(p.Position,car.pos)<11 and math.abs(p.Position.Y-car.pos.Y)<9 and p.Transparency<0.95
			and not (player.Character and p:IsDescendantOf(player.Character)) and not p:FindFirstAncestorOfClass("Tool") then
			table.insert(near,p)
			if not p:IsDescendantOf(trail) and isDirt(p) and (skip[p] or 0)<os.clock() then
				local d=(p.Position-from).Magnitude
				if not bd or d<bd then best,bd=p,d end
			end
		end
	end
	if not best and not dumped then -- พิมพ์รายชื่อชิ้นส่วนรอบรถไว้ให้ตรวจ
		dumped=true
		print("[CarWash] ไม่เจอคราบ ชิ้นส่วนรอบรถ:")
		for i=1,math.min(#near,60) do
			local p=near[i]; print(p:GetFullName(),p.ClassName,tostring(p.Color),p.Transparency)
		end
	end
	return best
end

local function equipWasher()
	local c=char(); if not c then return end
	local tool=c:FindFirstChildOfClass("Tool")
	local n=tool and tool.Name:lower() or ""
	if not tool or n:find("fist",1,true) or n:find("punch",1,true) or n:find("หมัด",1,true) then
		VIM:SendKeyEvent(true,Enum.KeyCode.Four,false,game); task.wait(0.05)
		VIM:SendKeyEvent(false,Enum.KeyCode.Four,false,game); task.wait(0.4)
	end
	return c:FindFirstChildOfClass("Tool")
end

local function wash(car,dirt)
	local mine,_,hrp=char(); if not hrp then return end
	local out=(dirt.Position-car.pos)*V3(1,0,1)
	if out.Magnitude<1 then out=(hrp.Position-car.pos)*V3(1,0,1) end -- คราบบนหลังคา
	out=out.Magnitude>0.1 and out.Unit or V3(1,0,0)
	local stand=V3(dirt.Position.X,hrp.Position.Y,dirt.Position.Z)+out*5
	status="เดินไปข้างรถ"
	walk(stand,2)
	local tool=equipWasher()
	local cam=workspace.CurrentCamera
	local function aim()
		local head=hrp.Position+V3(0,2.5,0)
		hrp.CFrame=CFrame.lookAt(hrp.Position,V3(dirt.Position.X,hrp.Position.Y,dirt.Position.Z))
		cam.CameraType=Enum.CameraType.Scriptable
		cam.CFrame=CFrame.lookAt(head-(dirt.Position-head).Unit*5,dirt.Position) -- คราบอยู่กลางเป้า
	end
	status="กำลังล้างรถ"
	aim(); task.wait(0.1)
	local mid=cam.ViewportSize/2
	VIM:SendMouseButtonEvent(mid.X,mid.Y,0,true,game,0)
	if tool then tool:Activate() end
	local t=os.clock()
	while running and char()==mine and dirt.Parent and dirt.Transparency<0.95 and dirt.Size.Magnitude>0.2 and os.clock()-t<WASH_MAX do
		aim(); task.wait(0.05)
	end
	VIM:SendMouseButtonEvent(mid.X,mid.Y,0,false,game,0)
	if tool then tool:Deactivate() end
	cam.CameraType=Enum.CameraType.Custom
	if not dirt.Parent or dirt.Transparency>=0.95 or dirt.Size.Magnitude<=0.2 then washed+=1
	else skip[dirt]=os.clock()+20 end
end

local function step()
	local _,_,hrp=char()
	if not hrp or os.clock()<readyAt then status="รอเกิดใหม่"; task.wait(1); return end
	if not hasJob() then takeJob(); return end
	local m=money()
	if m and m>=BANK_AT then deposit(m); return end
	local car=findCar(hrp.Position)
	if not car then
		status="ไม่เจอรถ เดินตรวจจุดที่ "..(patrol+1)
		if walk(CARS[patrol],6) then patrol=patrol%#CARS+1 end
		task.wait(1); return
	end
	local dirt=findDirt(car,hrp.Position)
	if not dirt then status="เจอรถ แต่ไม่เจอคราบ"; walk(car.pos,9); task.wait(1); return end
	wash(car,dirt)
end

local function setRunning(v)
	running=v
	if not v then trail:ClearAllChildren() end
	if not v then status="หยุดอยู่"; workspace.CurrentCamera.CameraType=Enum.CameraType.Custom end
end

-- ===== UI: Mario Hub (ถ้าโหลดหรือเรียกไม่ได้ ใช้ป้ายสำรอง) =====
local setText
local ok,err=pcall(function()
	local Library=loadstring(game:HttpGet("https://raw.githubusercontent.com/xDTaraZz/Roblox-Scripts/refs/heads/main/ui.lua"))()
	local window=Library:CreateWindow({Title="I SO GOD",SubTitle="Car Wash"})
	local tab=window:AddTab("ฟาร์มล้างรถ")
	local box=tab:AddLeftGroupbox("ควบคุม")
	box:AddToggle("CarWashFarm",{Text="เริ่มฟาร์มล้างรถ",Default=false,Callback=setRunning})
	local labels={}
	for i=1,4 do labels[i]=box:AddLabel("-"); assert(labels[i].SetText,"label ไม่มี SetText") end
	setText=function(lines) for i,l in ipairs(labels) do l:SetText(lines[i]) end end
end)
if not ok then
	warn("[CarWash] Mario UI: "..tostring(err))
	local gui=Instance.new("ScreenGui"); gui.Name,gui.ResetOnSpawn,gui.Parent="CarWashUI",false,player.PlayerGui
	local btn=Instance.new("TextButton")
	btn.AnchorPoint,btn.Position,btn.Size=Vector2.new(0.5,0),UDim2.new(0.5,0,0,4),UDim2.fromOffset(280,90)
	btn.BackgroundColor3,btn.TextColor3,btn.TextSize=Color3.fromRGB(20,22,30),Color3.new(1,1,1),13
	btn.Parent=gui
	btn.Activated:Connect(function() setRunning(not running) end)
	setText=function(lines) btn.Text=table.concat(lines,"\n").."\n(แตะเพื่อเริ่ม/หยุด)" end
end

local oldBar=player.PlayerGui:FindFirstChild("CarWashBar"); if oldBar then oldBar:Destroy() end
local bar=Instance.new("ScreenGui"); bar.Name,bar.ResetOnSpawn,bar.DisplayOrder,bar.Parent="CarWashBar",false,100,player.PlayerGui
local info=Instance.new("TextButton")
info.AnchorPoint,info.Position,info.Size=Vector2.new(0.5,0),UDim2.new(0.5,0,0,48),UDim2.fromOffset(320,28)
info.BackgroundColor3,info.BackgroundTransparency,info.TextColor3=Color3.fromRGB(20,22,30),0.2,Color3.new(1,1,1)
info.TextScaled,info.Text,info.Parent=true,"v5 รอเปิดฟาร์ม",bar
info.Activated:Connect(function() if running then jobByPrompt=true; status="ข้ามการรับงาน" end end)

task.spawn(function()
	local last=money()
	while true do
		task.wait(0.5)
		local m=money()
		if running then
			seconds+=0.5
			if m and last and m>last then earned+=m-last end
		end
		last=m or last
		info.Text="v5 | "..status
		pcall(setText,{
			"ตอนนี้: "..status,
			"เงินที่ฟาร์มได้: $"..earned,
			("เวลาฟาร์ม: %02d:%02d:%02d"):format(seconds//3600,seconds//60%60,math.floor(seconds%60)),
			"ล้างคราบแล้ว: "..washed.." จุด",
		})
	end
end)

task.spawn(function()
	while true do
		if running then
			local good,e=pcall(step)
			if not good then
				warn("[CarWash] "..tostring(e)); status="ผิดพลาด: "..tostring(e):sub(-90)
				workspace.CurrentCamera.CameraType=Enum.CameraType.Custom
				task.wait(2)
			end
		end
		task.wait(0.1)
	end
end)
