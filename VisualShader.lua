-- Visual Shader + Freecam (client-side, untuk executor)
local Lighting = game:GetService("Lighting")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("RunService")
local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

local uiDrag = false -- true saat slider sedang digeser

-- Satu instance saja: kalau script dijalankan ulang, instance lama dibersihkan dulu
local env = (getgenv and getgenv()) or _G
if env.__VisualShaderCleanup then pcall(env.__VisualShaderCleanup) end
local alive = true

local function get(cls, parent)
    local o = parent:FindFirstChildOfClass(cls) or Instance.new(cls)
    o.Parent = parent
    return o
end

-- Catat efek mana yang memang sudah ada dari game (dipakai tombol Reset)
local had = {
    cc     = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") ~= nil,
    bloom  = Lighting:FindFirstChildOfClass("BloomEffect") ~= nil,
    rays   = Lighting:FindFirstChildOfClass("SunRaysEffect") ~= nil,
    atm    = Lighting:FindFirstChildOfClass("Atmosphere") ~= nil,
    clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") ~= nil,
}

local cc     = get("ColorCorrectionEffect", Lighting)
local bloom  = get("BloomEffect", Lighting)
local dof = Lighting:FindFirstChild("TestDOF")
    or (cam and cam:FindFirstChild("TestDOF"))
    or Instance.new("DepthOfFieldEffect")
dof.Name = "TestDOF"
dof.Parent = dof.Parent or Lighting
local rays   = get("SunRaysEffect", Lighting)
local atm    = get("Atmosphere", Lighting)
local clouds = get("Clouds", workspace.Terrain)

-- Pastikan efek aktif, dan matikan efek duplikat bawaan game yang bisa menimpa
for _, e in ipairs(Lighting:GetChildren()) do
    if (e:IsA("ColorCorrectionEffect") and e ~= cc)
    or (e:IsA("BloomEffect") and e ~= bloom)
    or (e:IsA("SunRaysEffect") and e ~= rays) then
        e.Enabled = false
    end
end
cc.Enabled, bloom.Enabled, rays.Enabled = true, true, true

-- DOF: instance sendiri, nilai awal langsung terlihat (dekat tajam, jauh blur)
local DOF_DEF = {far = 0.8, near = 0, focus = 20, radius = 10}
local dofParentMode = (dof.Parent == Lighting) and "Lighting" or "Camera"
local dofLock = true

local function dofTarget()
    return dofParentMode == "Camera" and workspace.CurrentCamera or Lighting
end

local dofVals = {far = DOF_DEF.far, near = DOF_DEF.near, focus = DOF_DEF.focus, radius = DOF_DEF.radius}

local function setDOF(far, near, focus, radius)
    dofVals.far, dofVals.near, dofVals.focus, dofVals.radius = far, near, focus, radius
    dof.Enabled = true
    dof.FarIntensity = far
    dof.NearIntensity = near
    dof.FocusDistance = focus
    dof.InFocusRadius = radius
end

local function otherDOFs()
    local list = {}
    for _, p in ipairs({Lighting, workspace.CurrentCamera}) do
        for _, e in ipairs(p:GetChildren()) do
            if e:IsA("DepthOfFieldEffect") and e ~= dof then
                table.insert(list, e)
            end
        end
    end
    return list
end

local function killOtherDOFs()
    for _, e in ipairs(otherDOFs()) do e.Enabled = false end
end

setDOF(DOF_DEF.far, DOF_DEF.near, DOF_DEF.focus, DOF_DEF.radius)
killOtherDOFs()

-- Mode kunci: terapkan ulang tiap frame kalau game menimpa efek
RS.Heartbeat:Connect(function()
    if not alive or not dofLock then return end
    if dof.Parent ~= dofTarget() then dof.Parent = dofTarget() end
    setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
    killOtherDOFs()
end)

local S = {}
local keyOf, orig = {}, {}
local saved = {} -- nilai slider yang sudah kamu atur (dipakai ulang setelah ganti map)

-- Objek diambil saat dipakai (bukan disimpan), supaya tetap benar kalau efeknya dibuat ulang
local getObj = {
    cc     = function() return cc end,
    bloom  = function() return bloom end,
    rays   = function() return rays end,
    atm    = function() return atm end,
    clouds = function() return clouds end,
    light  = function() return Lighting end,
}

local function add(name, min, max, key, p)
    local f = getObj[key]
    keyOf[name] = key
    table.insert(S, {name, min, max, function() return f()[p] end, function(v) f()[p] = v end})
end

-- Warna
add("Saturation", -1, 2, "cc", "Saturation")
add("Contrast", -1, 1, "cc", "Contrast")
add("Brightness", -1, 1, "cc", "Brightness")
for _, ch in ipairs({"R", "G", "B"}) do
    keyOf["Tint " .. ch] = "cc"
    table.insert(S, {"Tint " .. ch, 0, 1,
        function() return cc.TintColor[ch] end,
        function(v)
            local c = cc.TintColor
            cc.TintColor = Color3.new(ch == "R" and v or c.R, ch == "G" and v or c.G, ch == "B" and v or c.B)
        end})
end

-- Matahari & cahaya
add("Time of Day", 0, 24, "light", "ClockTime")
add("Sun Brightness", 0, 10, "light", "Brightness")
add("Exposure", -3, 3, "light", "ExposureCompensation")
add("Sun Glare", 0, 10, "atm", "Glare")
add("Sun Rays", 0, 1, "rays", "Intensity")
add("Rays Spread", 0, 1, "rays", "Spread")
add("Bloom", 0, 3, "bloom", "Intensity")
add("Bloom Size", 0, 56, "bloom", "Size")
add("Bloom Threshold", 0, 4, "bloom", "Threshold")

-- DOF
local function addDOF(name, min, max, key, prop)
    table.insert(S, {name, min, max,
        function() return dof[prop] end,
        function(v)
            dofVals[key] = v
            dof.Enabled = true
            dof[prop] = v
        end})
end
addDOF("DOF Far", 0, 1, "far", "FarIntensity")
addDOF("DOF Near", 0, 1, "near", "NearIntensity")
addDOF("DOF Focus Dist", 0, 300, "focus", "FocusDistance")
addDOF("DOF Radius", 0, 100, "radius", "InFocusRadius")

-- Fog & awan
add("Fog Density", 0, 1, "atm", "Density")
add("Fog Haze", 0, 10, "atm", "Haze")
add("Fog Offset", 0, 1, "atm", "Offset")
add("Cloud Cover", 0, 1, "clouds", "Cover")
add("Cloud Density", 0, 1, "clouds", "Density")

-- ===== Lantai basah (Reflectance) - hanya terlihat di layarmu =====
local wet, wetMat, wetTex = 0, true, true
local wetScanned, needScan, needUpdate, needRescan = false, false, false, false
local wetAll = false -- false = hanya lantai, true = semua part besar
local floors = setmetatable({}, {__mode = "k"}) -- part -> {Reflectance asli, Material asli}
local pendingParts = {}

-- Mode "Lantai": part yang salah satu sumbunya tegak, dengan sisi datar >= 4 stud
-- (boleh tebal sampai 60 stud, dan boleh diputar).
-- Mode "Semua": semua part solid yang cukup besar (>= 4 stud di sisi terpanjang).
local function floorReason(p)
    if not p:IsA("BasePart") or p:IsA("Terrain") then return false, "bukan part biasa" end
    if p.Transparency >= 0.95 then return false, "hampir transparan" end
    local m = p:FindFirstAncestorOfClass("Model")
    if m and Players:GetPlayerFromCharacter(m) then return false, "bagian karakter" end
    local cf, s = p.CFrame, p.Size
    if wetAll then
        if math.max(s.X, s.Y, s.Z) < 4 then return false, "terlalu kecil" end
        return true, "ok (mode semua)"
    end
    local axes = {
        {cf.RightVector, s.X, s.Y, s.Z},
        {cf.UpVector, s.Y, s.X, s.Z},
        {cf.LookVector, s.Z, s.X, s.Y},
    }
    local flat = false
    for _, a in ipairs(axes) do
        if math.abs(a[1].Y) > 0.9 then
            flat = a[3] >= 4 and a[4] >= 4 and a[2] <= 60
            if not flat then return false, "ukuran tidak cocok sebagai lantai" end
        end
    end
    if not flat then return false, "miring (tidak datar)" end
    return true, "ok"
end

local function isFloor(p)
    return (floorReason(p))
end

local function applyWet(p, o)
    p.Reflectance = wet
    p.Material = wetMat and Enum.Material.SmoothPlastic or o[2]
    for c, t0 in pairs(o[3]) do
        if c.Parent then
            c.Transparency = wetTex and (t0 + (1 - t0) * wet * 0.8) or t0
        end
    end
end

local function wetPart(p)
    if not isFloor(p) then return end
    local o = floors[p]
    if not o then
        o = {p.Reflectance, p.Material, {}}
        floors[p] = o
    end
    for _, c in ipairs(p:GetChildren()) do
        if (c:IsA("Texture") or c:IsA("Decal")) and o[3][c] == nil then
            o[3][c] = c.Transparency
        end
    end
    applyWet(p, o)
end

local function setWet(v)
    if v == wet then return end
    wet = v
    if v > 0 and not wetScanned then needScan = true end
    needUpdate = true
end

local function wetRestore()
    for p, o in pairs(floors) do
        if p.Parent then
            p.Reflectance = o[1]
            p.Material = o[2]
        end
        for c, t0 in pairs(o[3]) do
            if c.Parent then c.Transparency = t0 end
        end
    end
    table.clear(floors)
    wetScanned = false
end

table.insert(S, {"Lantai Basah", 0, 1, function() return wet end, setWet})

-- GUI
local sg = Instance.new("ScreenGui")
sg.ResetOnSpawn = false
local ok = pcall(function() sg.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not ok or not sg.Parent then
    sg.Parent = plr:WaitForChild("PlayerGui")
end

local sf = Instance.new("ScrollingFrame")
sf.Size = UDim2.new(0, 240, 0, 320)
sf.Position = UDim2.new(0, 20, 0.2, 0)
sf.CanvasSize = UDim2.new(0, 0, 0, #S * 44 + 10)
sf.ScrollBarThickness = 4
sf.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
sf.Parent = sg

local function mkBtn(text, x, y, w)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, w or 36, 0, 36)
    b.Position = UDim2.new(x[1], x[2], y[1], y[2])
    b.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 16
    b.Text = text
    b.Parent = sg
    return b
end

-- Tombol sembunyi/tampilkan menu
local tbtn = mkBtn("☰", {0, 20}, {0.2, -42})
tbtn.TextSize = 20
tbtn.MouseButton1Click:Connect(function() sf.Visible = not sf.Visible end)
UIS.InputBegan:Connect(function(input, gpe)
    if not gpe and input.KeyCode == Enum.KeyCode.RightShift then
        sf.Visible = not sf.Visible
    end
end)

-- Slider
local refreshers = {}
for i, s in ipairs(S) do
    local name, min, max, getv, setv = unpack(s)
    local y = 10 + (i - 1) * 44

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 0, 16)
    label.Position = UDim2.new(0, 10, 0, y)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextSize = 13
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = sf

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -30, 0, 14)
    bar.Position = UDim2.new(0, 10, 0, y + 20)
    bar.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    bar.Parent = sf

    local fill = Instance.new("Frame")
    fill.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
    fill.BorderSizePixel = 0
    fill.Parent = bar

    local function set(alpha, apply)
        alpha = math.clamp(alpha, 0, 1)
        local v = min + (max - min) * alpha
        if apply then
            setv(v)
            saved[name] = v
        end
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        label.Text = string.format("%s: %.2f", name, v)
    end
    set((getv() - min) / (max - min), false)
    table.insert(refreshers, function() set((getv() - min) / (max - min), false) end)

    local dragging = false
    local function fromInput(input)
        set((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, true)
    end
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            uiDrag = true
            sf.ScrollingEnabled = false
            fromInput(input)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            fromInput(input)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            uiDrag = false
            sf.ScrollingEnabled = true
        end
    end)
end

-- Tombol DOF (di bagian bawah menu)
local function refreshAll()
    for _, f in ipairs(refreshers) do f() end
end

local function mkPanelBtn(text, x, y, w)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, w, 0, 30)
    b.Position = UDim2.new(0, x, 0, y)
    b.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 12
    b.Text = text
    b.Parent = sf
    return b
end

local by = #S * 44 + 14
local hdr = Instance.new("TextLabel")
hdr.Size = UDim2.new(1, -20, 0, 16)
hdr.Position = UDim2.new(0, 10, 0, by)
hdr.BackgroundTransparency = 1
hdr.TextColor3 = Color3.fromRGB(180, 220, 255)
hdr.TextSize = 12
hdr.TextXAlignment = Enum.TextXAlignment.Left
hdr.Text = "Pengaturan DOF"
hdr.Parent = sf

local testBtn = mkPanelBtn("Tes Blur MAX", 10, by + 22, 100)
testBtn.MouseButton1Click:Connect(function()
    setDOF(1, 1, 0, 0)
    refreshAll()
end)

local resetBtn = mkPanelBtn("Reset DOF", 118, by + 22, 100)
resetBtn.MouseButton1Click:Connect(function()
    setDOF(DOF_DEF.far, DOF_DEF.near, DOF_DEF.focus, DOF_DEF.radius)
    refreshAll()
end)

local parentBtn = mkPanelBtn("Parent: " .. dofParentMode, 10, by + 58, 100)
parentBtn.MouseButton1Click:Connect(function()
    dofParentMode = (dofParentMode == "Lighting") and "Camera" or "Lighting"
    dof.Parent = dofTarget()
    setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
    parentBtn.Text = "Parent: " .. dofParentMode
end)

local lockBtn = mkPanelBtn("Kunci: ON", 118, by + 58, 100)
lockBtn.BackgroundColor3 = Color3.fromRGB(0, 120, 60)
lockBtn.MouseButton1Click:Connect(function()
    dofLock = not dofLock
    lockBtn.Text = "Kunci: " .. (dofLock and "ON" or "OFF")
    lockBtn.BackgroundColor3 = dofLock and Color3.fromRGB(0, 120, 60) or Color3.fromRGB(50, 50, 50)
end)

local killBtn = mkPanelBtn("Matikan DOF lain", 10, by + 94, 208)
killBtn.MouseButton1Click:Connect(function()
    killOtherDOFs()
    setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
end)

local matBtn = mkPanelBtn("Material kilap: ON", 10, by + 130, 208)
matBtn.MouseButton1Click:Connect(function()
    wetMat = not wetMat
    matBtn.Text = "Material kilap: " .. (wetMat and "ON" or "OFF")
    needUpdate = true
end)

local texBtn = mkPanelBtn("Tekstur tembus: ON", 10, by + 166, 208)
texBtn.MouseButton1Click:Connect(function()
    wetTex = not wetTex
    texBtn.Text = "Tekstur tembus: " .. (wetTex and "ON" or "OFF")
    needUpdate = true
end)

local scopeBtn = mkPanelBtn("Cakupan: Lantai", 10, by + 202, 208)
scopeBtn.MouseButton1Click:Connect(function()
    wetAll = not wetAll
    scopeBtn.Text = "Cakupan: " .. (wetAll and "Semua part" or "Lantai")
    needRescan = true
end)

sf.CanvasSize = UDim2.new(0, 0, 0, by + 242)

-- Worker lantai basah: scan sekali, lalu hanya memproses part baru (misalnya map baru)
workspace.DescendantAdded:Connect(function(d)
    if alive and wet > 0 and d:IsA("BasePart") then table.insert(pendingParts, d) end
end)

task.spawn(function()
    while sg.Parent do
        pcall(function()
            if needRescan then
                needRescan = false
                wetRestore()
                if wet > 0 then needScan = true end
            end
            if wet <= 0 then
                if wetScanned then wetRestore() end
                needScan, needUpdate = false, false
            elseif needScan then
                needScan, needUpdate, wetScanned = false, false, true
                local n = 0
                for _, d in ipairs(workspace:GetDescendants()) do
                    if d:IsA("BasePart") then wetPart(d) end
                    n = n + 1
                    if n % 500 == 0 then task.wait() end
                end
            elseif needUpdate then
                needUpdate = false
                for p, o in pairs(floors) do
                    if p.Parent then applyWet(p, o) end
                end
            end
            if wet > 0 and #pendingParts > 0 then
                local list = pendingParts
                pendingParts = {}
                for _, p in ipairs(list) do
                    if p.Parent then wetPart(p) end
                end
            end
        end)
        task.wait(0.5)
    end
end)

-- ===== Preset, Reset, Skybox =====
local NEUTRAL = {
    Saturation = 0, Contrast = 0, Brightness = 0,
    ["Tint R"] = 1, ["Tint G"] = 1, ["Tint B"] = 1,
    Bloom = 0, ["Bloom Size"] = 24, ["Bloom Threshold"] = 2,
    ["Sun Rays"] = 0, ["Rays Spread"] = 1, ["Sun Glare"] = 0,
    ["Fog Density"] = 0, ["Fog Haze"] = 0, ["Fog Offset"] = 0,
    ["Cloud Cover"] = 0, ["Cloud Density"] = 0.5,
    ["DOF Far"] = 0, ["DOF Near"] = 0, ["DOF Focus Dist"] = 20, ["DOF Radius"] = 10,
    ["Lantai Basah"] = 0,
}

-- Nilai awal (sebelum kamu mengubah apa pun) untuk tombol Reset
local byName = {}
for _, sl in ipairs(S) do
    orig[sl[1]] = sl[4]()
    byName[sl[1]] = sl
end
local origAtm = {Color = atm.Color, Decay = atm.Decay}

local function resetValue(name)
    local k = keyOf[name]
    if k == nil then return NEUTRAL[name] end
    if k == "light" or had[k] then return orig[name] end
    return NEUTRAL[name] -- efek ini dibuat oleh script, jadi "semula" = netral
end

-- Skybox
local skyFaces = {"SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp"}
local skyStars, skyFacesCfg = nil, nil
local skyOrig, mySky = nil, nil
local atmCfg = nil

local function snapshotSky(sk)
    local t = {StarCount = sk.StarCount}
    for _, f in ipairs(skyFaces) do t[f] = sk[f] end
    return t
end

local function restoreSky()
    local sk = Lighting:FindFirstChildOfClass("Sky")
    if type(skyOrig) == "table" and sk then
        sk.StarCount = skyOrig.StarCount
        for _, f in ipairs(skyFaces) do sk[f] = skyOrig[f] end
    elseif skyOrig == false and mySky and mySky.Parent then
        mySky:Destroy()
    end
    skyOrig, mySky = nil, nil
end

local function refreshSky()
    if skyStars == nil and skyFacesCfg == nil then
        if skyOrig ~= nil then restoreSky() end
        return
    end
    local sk = Lighting:FindFirstChildOfClass("Sky")
    if skyOrig == nil then skyOrig = sk and snapshotSky(sk) or false end
    if not sk then
        sk = Instance.new("Sky")
        sk.Parent = Lighting
        mySky = sk
    end
    if skyStars ~= nil then
        sk.StarCount = skyStars
    elseif type(skyOrig) == "table" then
        sk.StarCount = skyOrig.StarCount
    end
    for i, f in ipairs(skyFaces) do
        if skyFacesCfg then
            sk[f] = skyFacesCfg[i]
        elseif type(skyOrig) == "table" then
            sk[f] = skyOrig[f]
        end
    end
end

-- Dipanggil berkala oleh loop pemulihan (warna atmosfer + skybox)
local function reapplyExtras()
    pcall(function()
        if atmCfg then
            atm.Color = atmCfg.Color
            atm.Decay = atmCfg.Decay
        end
        if skyStars ~= nil or skyFacesCfg ~= nil then refreshSky() end
    end)
end

-- Data preset
local C = Color3.fromRGB
local PRESETS = {
    {name = "Sinematik",
     v = {Saturation = -0.05, Contrast = 0.25, Brightness = -0.02,
          ["Tint R"] = 1, ["Tint G"] = 0.95, ["Tint B"] = 0.88,
          Bloom = 0.5, ["Bloom Size"] = 30, ["Bloom Threshold"] = 1.2, ["Sun Rays"] = 0.1,
          ["DOF Far"] = 0.5, ["DOF Focus Dist"] = 60, ["DOF Radius"] = 30}},
    {name = "Cerah Vivid",
     v = {Saturation = 0.5, Contrast = 0.15, Brightness = 0.03,
          Bloom = 0.4, ["Bloom Threshold"] = 1.5, ["Sun Rays"] = 0.15,
          ["Time of Day"] = 14, ["Sun Brightness"] = 3}},
    {name = "Sore Hangat",
     v = {["Time of Day"] = 17.3, Saturation = 0.2, Contrast = 0.2, Exposure = 0.2,
          ["Tint R"] = 1, ["Tint G"] = 0.9, ["Tint B"] = 0.78,
          Bloom = 0.6, ["Bloom Size"] = 36, ["Bloom Threshold"] = 1.1,
          ["Sun Rays"] = 0.3, ["Rays Spread"] = 0.9, ["Sun Glare"] = 2,
          ["Fog Density"] = 0.3, ["Fog Haze"] = 1.5,
          ["Cloud Cover"] = 0.4, ["Cloud Density"] = 0.5},
     atm = {C(255, 190, 140), C(255, 150, 90)}, skyId = 82796424171704},
    {name = "Malam Hujan",
     v = {["Time of Day"] = 0, Saturation = -0.25, Contrast = 0.3, Brightness = -0.05,
          ["Tint R"] = 0.8, ["Tint G"] = 0.88, ["Tint B"] = 1,
          Bloom = 0.9, ["Bloom Size"] = 40, ["Bloom Threshold"] = 0.9,
          ["Fog Density"] = 0.45, ["Fog Haze"] = 3, ["Lantai Basah"] = 0.55,
          ["Cloud Cover"] = 0.8, ["Cloud Density"] = 0.8,
          ["DOF Far"] = 0.4, ["DOF Focus Dist"] = 50, ["DOF Radius"] = 30},
     atm = {C(90, 100, 130), C(60, 70, 110)}, stars = 800},
    {name = "Pagi Berkabut",
     v = {["Time of Day"] = 7, Saturation = -0.15, Contrast = -0.05, Brightness = 0.05,
          ["Tint R"] = 0.92, ["Tint G"] = 0.97, ["Tint B"] = 1,
          ["Fog Density"] = 0.5, ["Fog Haze"] = 4, ["Fog Offset"] = 0.2,
          Bloom = 0.5, ["Bloom Size"] = 40, ["Bloom Threshold"] = 1.5, ["Sun Rays"] = 0.25,
          ["Lantai Basah"] = 0.3, ["Cloud Cover"] = 0.6, ["Cloud Density"] = 0.5},
     atm = {C(200, 210, 220), C(190, 200, 215)}},
    {name = "Horor Gelap",
     v = {["Time of Day"] = 23, Saturation = -0.5, Contrast = 0.4, Brightness = -0.12, Exposure = -1,
          ["Tint R"] = 0.8, ["Tint G"] = 0.95, ["Tint B"] = 0.85,
          ["Fog Density"] = 0.6, ["Fog Haze"] = 5, Bloom = 0.3,
          ["DOF Far"] = 0.9, ["DOF Focus Dist"] = 25, ["DOF Radius"] = 12,
          ["Cloud Cover"] = 0.7, ["Cloud Density"] = 0.6},
     atm = {C(70, 90, 80), C(40, 60, 50)}, stars = 2500, skyId = 113516433845691},
    {name = "Hitam Putih (Noir)",
     v = {Saturation = -1, Contrast = 0.45, Bloom = 0.3, ["Bloom Threshold"] = 1.5, ["Sun Rays"] = 0.1}},
    {name = "Pastel Anime",
     v = {["Time of Day"] = 15, Saturation = 0.35, Contrast = -0.1, Brightness = 0.08, Exposure = 0.3,
          ["Tint R"] = 1, ["Tint G"] = 0.92, ["Tint B"] = 0.97,
          Bloom = 0.9, ["Bloom Size"] = 48, ["Bloom Threshold"] = 0.85, ["Sun Rays"] = 0.2,
          ["Cloud Cover"] = 0.5, ["Cloud Density"] = 0.4},
     atm = {C(255, 214, 235), C(240, 190, 225)}, skyId = 8202961731},
    {name = "Cyberpunk Neon",
     v = {["Time of Day"] = 0, Saturation = 0.6, Contrast = 0.35,
          ["Tint R"] = 0.85, ["Tint G"] = 0.75, ["Tint B"] = 1,
          Bloom = 1.3, ["Bloom Size"] = 48, ["Bloom Threshold"] = 0.7,
          ["Fog Density"] = 0.35, ["Fog Haze"] = 2, ["Lantai Basah"] = 0.6},
     atm = {C(120, 60, 200), C(90, 40, 160)}, skyId = 97217807432993},
    {name = "Gurun Terik",
     v = {["Time of Day"] = 13, Saturation = 0.25, Contrast = 0.2, ["Sun Brightness"] = 3,
          ["Tint R"] = 1, ["Tint G"] = 0.95, ["Tint B"] = 0.8,
          Bloom = 0.5, ["Bloom Size"] = 30, ["Bloom Threshold"] = 1.3,
          ["Sun Rays"] = 0.25, ["Sun Glare"] = 1.5, ["Fog Density"] = 0.15, ["Fog Haze"] = 1.5},
     atm = {C(240, 210, 160), C(230, 190, 130)}, skyId = 138907351102721},
    {name = "Senja Dramatis",
     v = {["Time of Day"] = 18, Saturation = 0.3, Contrast = 0.3, Exposure = 0.1,
          ["Tint R"] = 1, ["Tint G"] = 0.85, ["Tint B"] = 0.75,
          Bloom = 0.8, ["Bloom Size"] = 40, ["Bloom Threshold"] = 1,
          ["Sun Rays"] = 0.4, ["Rays Spread"] = 0.9, ["Sun Glare"] = 3,
          ["Fog Density"] = 0.25, ["Fog Haze"] = 2},
     atm = {C(255, 160, 110), C(220, 110, 80)}, skyId = 3017752195},
}

local statusLbl -- diisi saat UI preset dibuat

-- Skybox dari Creator Store: ID aset biasanya berupa Model yang berisi objek Sky,
-- jadi dimuat lewat GetObjects lalu 6 gambar sisinya dipakai.
local SKYBOXES = {
    {"Galaxy Night", 97217807432993},
    {"Cells Sky", 131695405187978},
    {"Dark Nebula", 113516433845691},
    {"Simple Sunset", 82796424171704},
    {"Pink Sky", 8202961731},
    {"Dune Sky", 138907351102721},
    {"Sunset Skybox", 3017752195},
}
local skyCache = {}

local function loadSkyFaces(id)
    if skyCache[id] then return skyCache[id] end

    -- Coba beberapa cara memuat aset (tergantung dukungan executor)
    local objs
    local errs = {}
    local function try(name, fn)
        if objs then return end
        local okk, r = pcall(fn)
        if okk and typeof(r) == "Instance" then r = {r} end
        if okk and type(r) == "table" and #r > 0 then
            objs = r
        else
            table.insert(errs, name .. ": " .. (okk and "kosong" or string.sub(tostring(r), 1, 60)))
        end
    end
    try("GetObjects", function() return game:GetObjects("rbxassetid://" .. id) end)
    try("LoadAsset", function() return game:GetService("InsertService"):LoadAsset(id) end)
    if not objs then return nil, table.concat(errs, " | ") end

    -- Cari objek Sky di dalam aset
    local found
    local kinds = {}
    for _, o in ipairs(objs) do
        if #kinds < 6 then table.insert(kinds, o.ClassName) end
        if o:IsA("Sky") then found = o break end
        local d = o:FindFirstChildWhichIsA("Sky", true)
        if d then found = d break end
        for _, c in ipairs(o:GetDescendants()) do
            if #kinds < 6 then table.insert(kinds, c.ClassName) end
        end
    end

    local faces
    if found then
        faces = {}
        for i, f in ipairs(skyFaces) do faces[i] = found[f] end
    end
    for _, o in ipairs(objs) do pcall(function() o:Destroy() end) end

    if not faces then
        return nil, "aset termuat tapi tidak ada Sky. Isinya: " .. table.concat(kinds, ", ")
    end
    skyCache[id] = faces
    return faces
end

local function applySkyId(id, label)
    if statusLbl then statusLbl.Text = "Memuat skybox " .. label .. "..." end
    task.spawn(function()
        local faces, err = loadSkyFaces(id)
        if faces then
            skyFacesCfg = faces
            refreshSky()
            if statusLbl then statusLbl.Text = "Skybox: " .. label end
        elseif statusLbl then
            statusLbl.Text = "Gagal (" .. label .. "): " .. err
        end
    end)
end

local function setSlider(name, v, persist)
    local sl = byName[name]
    if not sl then return end
    pcall(sl[5], v)
    saved[name] = persist and v or nil
end

local function applyPreset(p)
    for _, sl in ipairs(S) do
        local name = sl[1]
        local v = p.v[name]
        if v ~= nil then
            setSlider(name, v, true)
        elseif name == "Time of Day" then
            saved[name] = nil -- jam tidak diubah, biarkan game yang mengatur
        else
            local rv = resetValue(name)
            if rv ~= nil then setSlider(name, rv, false) end
        end
    end
    if p.atm then
        atmCfg = {Color = p.atm[1], Decay = p.atm[2]}
    else
        atmCfg = nil
        pcall(function() atm.Color = origAtm.Color; atm.Decay = origAtm.Decay end)
    end
    skyStars = p.stars
    skyFacesCfg = nil
    refreshSky()
    reapplyExtras()
    refreshAll()
    if statusLbl then statusLbl.Text = "Aktif: " .. p.name end
    if p.skyId then applySkyId(p.skyId, p.name) end
end

local function resetAll()
    for _, sl in ipairs(S) do
        local name = sl[1]
        saved[name] = nil
        local rv = resetValue(name)
        if rv ~= nil then pcall(sl[5], rv) end
    end
    atmCfg = nil
    pcall(function() atm.Color = origAtm.Color; atm.Decay = origAtm.Decay end)
    skyStars, skyFacesCfg = nil, nil
    refreshSky()
    refreshAll()
    if statusLbl then statusLbl.Text = "Semua dikembalikan ke awal" end
end

-- UI preset (tombol ★)
local pf = Instance.new("ScrollingFrame")
pf.Size = UDim2.new(0, 200, 0, 320)
pf.Position = UDim2.new(0, 270, 0.2, 0)
pf.ScrollBarThickness = 4
pf.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
pf.Visible = false
pf.Parent = sg

local pbtn = mkBtn("★", {0, 172}, {0.2, -42})
pbtn.TextSize = 20
pbtn.MouseButton1Click:Connect(function() pf.Visible = not pf.Visible end)

local function pfLabel(text, y, h)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -20, 0, h)
    l.Position = UDim2.new(0, 10, 0, y)
    l.BackgroundTransparency = 1
    l.TextColor3 = Color3.fromRGB(180, 220, 255)
    l.TextSize = 12
    l.TextWrapped = true
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.Text = text
    l.Parent = pf
    return l
end

local function pfBtn(text, y, color, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 30)
    b.Position = UDim2.new(0, 10, 0, y)
    b.BackgroundColor3 = color or Color3.fromRGB(50, 50, 50)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 13
    b.Text = text
    b.Parent = pf
    b.MouseButton1Click:Connect(fn)
    return b
end

statusLbl = pfLabel("Pilih preset", 6, 44)
local py = 54
for _, p in ipairs(PRESETS) do
    pfBtn(p.name, py, nil, function() applyPreset(p) end)
    py = py + 36
end
pfBtn("↺ Reset Semua", py + 4, Color3.fromRGB(140, 40, 40), resetAll)
py = py + 50

pfLabel("Skybox cepat:", py, 16)
py = py + 20
for _, sb in ipairs(SKYBOXES) do
    pfBtn(sb[1], py, nil, function() applySkyId(sb[2], sb[1]) end)
    py = py + 36
end
py = py + 4

pfLabel("Skybox kustom: tempel 6 asset ID (Bk, Dn, Ft, Lf, Rt, Up)", py, 32)
py = py + 36
local skyBox = Instance.new("TextBox")
skyBox.Size = UDim2.new(1, -20, 0, 30)
skyBox.Position = UDim2.new(0, 10, 0, py)
skyBox.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
skyBox.TextColor3 = Color3.new(1, 1, 1)
skyBox.PlaceholderText = "6 ID, pisah spasi/koma"
skyBox.TextSize = 12
skyBox.ClearTextOnFocus = false
skyBox.Text = ""
skyBox.Parent = pf
py = py + 36

pfBtn("Pasang Skybox", py, nil, function()
    local ids = {}
    for id in string.gmatch(skyBox.Text, "%d+") do
        table.insert(ids, "rbxassetid://" .. id)
    end
    if #ids == 6 then
        skyFacesCfg = ids
        refreshSky()
        statusLbl.Text = "Skybox kustom dipasang"
    else
        statusLbl.Text = "Butuh 6 ID (kamu isi " .. #ids .. ")"
    end
end)
py = py + 36
pfBtn("Hapus Skybox Kustom", py, nil, function()
    skyFacesCfg = nil
    refreshSky()
    statusLbl.Text = "Skybox kustom dihapus"
end)
pf.CanvasSize = UDim2.new(0, 0, 0, py + 46)

-- ===== Tahan banting saat ganti map =====
-- Game sering menghapus/mengganti efek di Lighting saat ganti map. Script ini
-- membuat ulang efeknya dan menerapkan lagi nilai slider yang sudah kamu atur.
local function ensureEffects()
    if not (cc and cc.Parent == Lighting) then cc = get("ColorCorrectionEffect", Lighting) end
    if not (bloom and bloom.Parent == Lighting) then bloom = get("BloomEffect", Lighting) end
    if not (rays and rays.Parent == Lighting) then rays = get("SunRaysEffect", Lighting) end
    if not (atm and atm.Parent == Lighting) then atm = get("Atmosphere", Lighting) end
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if terrain and not (clouds and clouds.Parent == terrain) then
        clouds = get("Clouds", terrain)
    end
    if not (dof and dof.Parent == dofTarget()) then
        local c = workspace.CurrentCamera
        dof = Lighting:FindFirstChild("TestDOF")
            or (c and c:FindFirstChild("TestDOF"))
            or Instance.new("DepthOfFieldEffect")
        dof.Name = "TestDOF"
        dof.Parent = dofTarget()
    end
    cc.Enabled, bloom.Enabled, rays.Enabled = true, true, true
end

local function reapplySaved()
    for _, s in ipairs(S) do
        local v = saved[s[1]]
        if v ~= nil then pcall(s[5], v) end
    end
end

local function killDupes()
    for _, e in ipairs(Lighting:GetChildren()) do
        if (e:IsA("ColorCorrectionEffect") and e ~= cc)
        or (e:IsA("BloomEffect") and e ~= bloom)
        or (e:IsA("SunRaysEffect") and e ~= rays) then
            e.Enabled = false
        end
    end
end

local busy = false
local function maintain()
    if busy or not alive then return end
    busy = true
    pcall(function()
        ensureEffects()
        reapplySaved()
        reapplyExtras()
        setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
        if dofLock then
            killOtherDOFs()
            killDupes()
        end
    end)
    busy = false
end

task.spawn(function()
    while sg.Parent do
        maintain()
        task.wait(0.25)
    end
end)
Lighting.ChildRemoved:Connect(function() task.defer(maintain) end)
Lighting.ChildAdded:Connect(function() task.defer(maintain) end)
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    cam = workspace.CurrentCamera
    task.defer(maintain)
end)

-- FREECAM
local fcOn = false
local rmbDown = false
local prevBehavior = Enum.MouseBehavior.Default
local pos, yaw, pitch = Vector3.zero, 0, 0
local up, down = false, false
local speeds = {0.5, 1, 2, 4}
local si = 2

local fcBtn  = mkBtn("🎥", {0, 62}, {0.2, -42})
local spdBtn = mkBtn("Spd 1x", {0, 104}, {0.2, -42}, 64)
local upBtn  = mkBtn("▲", {1, -60}, {0.5, -48})
local dnBtn  = mkBtn("▼", {1, -60}, {0.5, 0})
spdBtn.Visible, upBtn.Visible, dnBtn.Visible = false, false, false

-- Area putar kamera (setengah layar kanan, hanya aktif saat freecam menyala)
local lookInput = nil
local pad = Instance.new("Frame")
pad.Size = UDim2.new(0.5, 0, 1, 0)
pad.Position = UDim2.new(0.5, 0, 0, 0)
pad.BackgroundTransparency = 1
pad.Active = true
pad.ZIndex = 0
pad.Visible = false
pad.Parent = sg
pad.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch and not lookInput then
        lookInput = input
    end
end)

local function setFreecam(on)
    fcOn = on
    local char = plr.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    spdBtn.Visible, upBtn.Visible, dnBtn.Visible = on, on, on
    pad.Visible = on
    lookInput = nil
    if on then
        pos = cam.CFrame.Position
        prevBehavior = UIS.MouseBehavior
        pitch, yaw = cam.CFrame:ToOrientation()
        cam.CameraType = Enum.CameraType.Scriptable
        if hrp then hrp.Anchored = true end
    else
        up, down, rmbDown = false, false, false
        UIS.MouseBehavior = prevBehavior
        if hrp then hrp.Anchored = false end
        local function restore()
            cam = workspace.CurrentCamera
            cam.CameraType = Enum.CameraType.Custom
            if hum then cam.CameraSubject = hum end
        end
        restore()
        task.delay(0.1, function() if not fcOn then restore() end end)
    end
end

fcBtn.MouseButton1Click:Connect(function() setFreecam(not fcOn) end)
spdBtn.MouseButton1Click:Connect(function()
    si = si % #speeds + 1
    spdBtn.Text = "Spd " .. speeds[si] .. "x"
end)

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end
upBtn.InputBegan:Connect(function(i) if isPress(i) then up = true end end)
upBtn.InputEnded:Connect(function() up = false end)
dnBtn.InputBegan:Connect(function(i) if isPress(i) then down = true end end)
dnBtn.InputEnded:Connect(function() down = false end)

-- Putar kamera: klik kanan + geser (PC) / geser setengah layar kanan (HP)
UIS.InputChanged:Connect(function(input)
    if fcOn and lookInput ~= nil and input == lookInput then
        yaw = yaw - input.Delta.X * 0.004
        pitch = math.clamp(pitch - input.Delta.Y * 0.004, -1.5, 1.5)
    end
end)
UIS.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rmbDown = true end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rmbDown = false end
    if input == lookInput then lookInput = nil end
end)

RS.RenderStepped:Connect(function(dt)
    if not fcOn then return end
    cam.CameraType = Enum.CameraType.Scriptable

    -- Putar kamera di PC (klik kanan + geser, atau langsung kalau game sudah mengunci mouse)
    if rmbDown then
        UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
    else
        UIS.MouseBehavior = prevBehavior
    end
    if rmbDown or prevBehavior ~= Enum.MouseBehavior.Default then
        local d = UIS:GetMouseDelta()
        yaw = yaw - d.X * 0.004
        pitch = math.clamp(pitch - d.Y * 0.004, -1.5, 1.5)
    end

    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
    local move = hum and hum.MoveDirection or Vector3.zero
    local v = (up or UIS:IsKeyDown(Enum.KeyCode.E)) and 1 or 0
    v = v - ((down or UIS:IsKeyDown(Enum.KeyCode.Q)) and 1 or 0)
    local fast = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 3 or 1
    pos = pos + (move + Vector3.new(0, v, 0)) * 50 * speeds[si] * fast * dt
    cam.CFrame = CFrame.new(pos) * CFrame.fromOrientation(pitch, yaw, 0)
end)

-- Dipanggil otomatis kalau script ini dijalankan lagi (membersihkan instance lama)
env.__VisualShaderCleanup = function()
    alive = false
    pcall(resetAll)
    pcall(wetRestore)
    pcall(function() if fcOn then setFreecam(false) end end)
    pcall(function() sg:Destroy() end)
end
