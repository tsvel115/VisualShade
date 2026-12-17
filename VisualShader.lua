-- Visual Shader + Freecam + Clone Avatar (client-side, untuk executor)
-- Isi: 1) Efek visual & lantai basah  2) Preset & skybox  3) Freecam
--      4) Avatar (ganti langsung / salinan, katalog, pratinjau 3D, item)  5) UI bertab
-- ===== Sistem log (error, peringatan, info) =====
local rawpcall = pcall
local Log = {
    entries = {}, index = {}, counts = {INFO = 0, WARN = 0, ERROR = 0},
    verbose = false, t0 = os.clock(), max = 400, dirty = false,
}

function Log.add(level, src, msg)
    msg = tostring(msg)
    src = tostring(src)
    local now = os.clock() - Log.t0
    Log.counts[level] = (Log.counts[level] or 0) + 1
    local key = level .. "|" .. src .. "|" .. string.sub(msg, 1, 240)
    local e = Log.index[key]
    if e and level ~= "INFO" then
        e.count = e.count + 1
        e.t = now
    else
        e = {t = now, level = level, src = src, msg = msg, count = 1}
        table.insert(Log.entries, e)
        if level ~= "INFO" then Log.index[key] = e end
        if #Log.entries > Log.max then
            local old = table.remove(Log.entries, 1)
            for k, v in pairs(Log.index) do
                if v == old then Log.index[k] = nil end
            end
        end
    end
    Log.dirty = true
    if Log.onAdd then rawpcall(Log.onAdd, level, e) end
end

-- Penangan error: pesan + traceback singkat (baris pertama menyebut nomor baris script)
function Log.handler(e)
    local tb = ""
    if debug and debug.traceback then
        local okt, t = rawpcall(debug.traceback, "", 2)
        if okt and type(t) == "string" then tb = t end
    end
    local lines, n = {}, 0
    for line in string.gmatch(tb, "[^\n]+") do
        n = n + 1
        if n > 8 then break end
        table.insert(lines, line)
    end
    return tostring(e) .. ((#lines > 0) and ("\n" .. table.concat(lines, "\n")) or "")
end

function Log.envInfo()
    local parts = {}
    local function add(k, fn)
        local okv, v = rawpcall(fn)
        table.insert(parts, k .. "=" .. tostring(okv and v or "?"))
    end
    add("executor", function() return (identifyexecutor and (select(1, identifyexecutor()))) or "tidak diketahui" end)
    add("PlaceId", function() return game.PlaceId end)
    add("pencahayaan", function() return tostring(game:GetService("Lighting").Technology) end)
    add("clipboard", function() return ((setclipboard or toclipboard) and "ya") or "tidak" end)
    add("writefile", function() return (writefile and "ya") or "tidak" end)
    add("gethui", function() return (gethui and "ya") or "tidak" end)
    return table.concat(parts, " | ")
end

-- Pengganti pcall: kalau mode verbose aktif, kegagalan dicatat sebagai peringatan
local function lpcall(f, ...)
    local r = table.pack(rawpcall(f, ...))
    if not r[1] and Log.verbose then Log.add("WARN", "pcall", r[2]) end
    return table.unpack(r, 1, r.n)
end

-- Pengganti Connect / task.spawn / task.defer: error dicatat ke log, tidak hilang diam-diam
local function LogConnect(signal, tag, fn)
    return signal:Connect(function(...)
        local okc, err = xpcall(fn, Log.handler, ...)
        if not okc then Log.add("ERROR", tag, err) end
    end)
end

local function LogSpawn(tag, fn, ...)
    return task.spawn(function(...)
        local okc, err = xpcall(fn, Log.handler, ...)
        if not okc then Log.add("ERROR", tag, err) end
    end, ...)
end

local function LogDefer(tag, fn, ...)
    return task.defer(function(...)
        local okc, err = xpcall(fn, Log.handler, ...)
        if not okc then Log.add("ERROR", tag, err) end
    end, ...)
end

local __VS_ok, __VS_err = xpcall(function()
local applyStructure, restoreStructure, scanAvatar, structState
local Lighting, UIS, RS, Players, plr, cam, env, alive, get, had
local cc, bloom, dof, rays, atm, clouds, blur, DOF_DEF, dofParentMode, dofLock
local dofTarget, dofVals, setDOF, killOtherDOFs, S, keyOf, orig, saved, getObj, add
local wet, wetMat, wetScanned, needScan, needUpdate, needRescan, wetAll, setWet, wetRestore, hooks
local EXTRA_DISPLAY, refreshers, refreshAll, byName, origAtm, resetValue, skyStars, skyFacesCfg, skyExtra, atmCfg
local origShadows, shadowsOverride, skyFxOn, refreshSky, reapplyExtras, skyGet, setSkyExtra, SKY_SLIDERS, PRESETS, statusLbl
local SKYBOXES, loadSkyPack, setSlider, applySkyId, SKY_PACKS, applySkyPack, applyPreset, resetAll, setStatus, logLbl
local testAllSkies, fcOn, pos, yaw, pitch, up, down, camSpeed, lookInput, onFreecamUI
local setFreecam, avatarConns, swaps, avatarAuto, avatarMethod, short, directState, restoreDirect, resolveUserId, stopSwap
local equippedItems, addItem, removeItem, applyAvatar, sg, C_BG, C_SURF, C_SURF2, C_TRACK, C_TEXT
local C_MUTED, C_ACCENT, C_DANGER, FONT, FONT_B, orders, new, corner, stroke, mkHeader
local mkNote, mkButton, mkGrid, mkToggle, mkBox, swatchUpdaters, mkSlider, win, pages, tabBtns
local tabBars, showTab, mainGroup, catGroup, itemGroup, showSub, apage, doApply, selectedTarget, selectedSource
local srcMode, avatarLogLbl, setAvatarLog, mkPlayerList, userGroup, playerGroup, renderMode, clearPreview
do
Lighting = game:GetService("Lighting")
UIS = game:GetService("UserInputService")
RS = game:GetService("RunService")
Players = game:GetService("Players")
plr = Players.LocalPlayer
cam = workspace.CurrentCamera

-- Satu instance saja: kalau script dijalankan ulang, instance lama dibersihkan dulu
env = (getgenv and getgenv()) or _G
if env.__VisualShaderCleanup then lpcall(env.__VisualShaderCleanup) end
alive = true

function get(cls, parent)
    local o = parent:FindFirstChildOfClass(cls) or Instance.new(cls)
    o.Parent = parent
    return o
end

-- Catat efek mana yang memang sudah ada dari game (dipakai tombol Reset)
had = {
    cc     = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") ~= nil,
    bloom  = Lighting:FindFirstChildOfClass("BloomEffect") ~= nil,
    rays   = Lighting:FindFirstChildOfClass("SunRaysEffect") ~= nil,
    atm    = Lighting:FindFirstChildOfClass("Atmosphere") ~= nil,
    clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") ~= nil,
    blur   = Lighting:FindFirstChildOfClass("BlurEffect") ~= nil,
    cam    = true,
    terrain = true,
}

cc     = get("ColorCorrectionEffect", Lighting)
bloom  = get("BloomEffect", Lighting)
dof = Lighting:FindFirstChild("TestDOF")
    or (cam and cam:FindFirstChild("TestDOF"))
    or Instance.new("DepthOfFieldEffect")
dof.Name = "TestDOF"
dof.Parent = dof.Parent or Lighting
rays   = get("SunRaysEffect", Lighting)
atm    = get("Atmosphere", Lighting)
clouds = get("Clouds", workspace.Terrain)
blur   = get("BlurEffect", Lighting)
if not had.blur then blur.Size = 0 end -- efek buatan script tidak boleh mengaburkan layar

-- Pastikan efek aktif, dan matikan efek duplikat bawaan game yang bisa menimpa
for _, e in ipairs(Lighting:GetChildren()) do
    if (e:IsA("ColorCorrectionEffect") and e ~= cc)
    or (e:IsA("BloomEffect") and e ~= bloom)
    or (e:IsA("SunRaysEffect") and e ~= rays) then
        e.Enabled = false
    end
end
cc.Enabled, bloom.Enabled, rays.Enabled, blur.Enabled = true, true, true, true

-- DOF: instance sendiri, nilai awal langsung terlihat (dekat tajam, jauh blur)
DOF_DEF = {far = 0.8, near = 0, focus = 20, radius = 10}
dofParentMode = (dof.Parent == Lighting) and "Lighting" or "Camera"
dofLock = true

function dofTarget()
    return dofParentMode == "Camera" and workspace.CurrentCamera or Lighting
end

dofVals = {far = DOF_DEF.far, near = DOF_DEF.near, focus = DOF_DEF.focus, radius = DOF_DEF.radius}

function setDOF(far, near, focus, radius)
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

function killOtherDOFs()
    for _, e in ipairs(otherDOFs()) do e.Enabled = false end
end

setDOF(DOF_DEF.far, DOF_DEF.near, DOF_DEF.focus, DOF_DEF.radius)
killOtherDOFs()

-- Mode kunci: terapkan ulang tiap frame kalau game menimpa efek
LogConnect(RS.Heartbeat, "L206 Heartbeat", function()
    if not alive or not dofLock then return end
    if dof.Parent ~= dofTarget() then dof.Parent = dofTarget() end
    setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
    killOtherDOFs()
end)

S = {}
keyOf, orig = {}, {}
saved = {} -- nilai slider yang sudah kamu atur (dipakai ulang setelah ganti map)

-- Objek diambil saat dipakai (bukan disimpan), supaya tetap benar kalau efeknya dibuat ulang
getObj = {
    cc     = function() return cc end,
    bloom  = function() return bloom end,
    rays   = function() return rays end,
    atm    = function() return atm end,
    clouds = function() return clouds end,
    light  = function() return Lighting end,
    blur   = function() return blur end,
    cam    = function() return cam end,
    terrain = function() return workspace.Terrain end,
}

function add(name, min, max, key, p)
    local f = getObj[key]
    keyOf[name] = key
    table.insert(S, {name, min, max, function() return f()[p] end, function(v) f()[p] = v end})
end

end
do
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
wet, wetMat = 0, true
local wetKeep = 0.7 -- seberapa banyak tekstur/decal asli part dipertahankan (1 = tidak diubah)
wetScanned, needScan, needUpdate, needRescan = false, false, false, false
wetAll = false -- false = hanya lantai, true = semua part besar
local floors = env.__VS_FLOORS or {} -- part -> {Reflectance asli, Material asli, {tekstur}}
env.__VS_FLOORS = floors -- dibagi antar instance supaya nilai asli tidak hilang saat script dijalankan ulang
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
            c.Transparency = 1 - (1 - t0) * wetKeep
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

function setWet(v)
    if v == wet then return end
    wet = v
    if v > 0 and not wetScanned then needScan = true end
    needUpdate = true
end

function wetRestore()
    for p, o in pairs(floors) do
        lpcall(function()
            if p.Parent then
                p.Reflectance = o[1]
                p.Material = o[2]
            end
            for c, t0 in pairs(o[3]) do
                if c.Parent then c.Transparency = t0 end
            end
        end)
        floors[p] = nil
    end
    wetScanned = false
end

table.insert(S, {"Lantai Basah", 0, 1, function() return wet end, setWet})

local function setWetKeep(v)
    if v == wetKeep then return end
    wetKeep = v
    needUpdate = true
end
table.insert(S, {"Tekstur Dipertahankan", 0, 1, function() return wetKeep end, setWetKeep})

-- ===== Opsi lanjutan (properti Lighting, Atmosphere, Clouds, Terrain, kamera) =====
hooks = {}
EXTRA_DISPLAY = {}
local CH_NAME = {R = "merah", G = "hijau", B = "biru"}

local function addColor(prefix, key, prop, label)
    local f = getObj[key]
    for _, ch in ipairs({"R", "G", "B"}) do
        local name = prefix .. " " .. ch
        keyOf[name] = key
        EXTRA_DISPLAY[name] = label .. " " .. CH_NAME[ch]
        table.insert(S, {name, 0, 1,
            function() return f()[prop][ch] end,
            function(v)
                if key == "atm" and hooks.onAtmColor then hooks.onAtmColor() end
                local obj = f()
                local c = obj[prop]
                obj[prop] = Color3.new(ch == "R" and v or c.R, ch == "G" and v or c.G, ch == "B" and v or c.B)
            end})
    end
end

local function addX(name, label, min, max, key, prop)
    add(name, min, max, key, prop)
    EXTRA_DISPLAY[name] = label
end

addColor("Ambient", "light", "Ambient", "Ambient")
addColor("Outdoor", "light", "OutdoorAmbient", "Outdoor")
addColor("Shift Atas", "light", "ColorShift_Top", "Cahaya matahari")
addColor("Shift Bawah", "light", "ColorShift_Bottom", "Cahaya pantulan")
addColor("Fog Warna", "light", "FogColor", "Kabut")
addColor("Warna Atmosfer", "atm", "Color", "Atmosfer")
addColor("Decay", "atm", "Decay", "Horizon")
addColor("Warna Awan", "clouds", "Color", "Awan")
addColor("Warna Air", "terrain", "WaterColor", "Air")
addX("Latitude", "Lintang geografis", 0, 90, "light", "GeographicLatitude")
addX("Env Diffuse", "Cahaya lingkungan (diffuse)", 0, 1, "light", "EnvironmentDiffuseScale")
addX("Env Specular", "Pantulan lingkungan (specular)", 0, 1, "light", "EnvironmentSpecularScale")
addX("Shadow Softness", "Kelembutan bayangan", 0, 1, "light", "ShadowSoftness")
addX("Fog Start", "Kabut klasik: mulai", 0, 2000, "light", "FogStart")
addX("Fog End", "Kabut klasik: akhir", 10, 5000, "light", "FogEnd")
addX("Blur Size", "Blur layar", 0, 56, "blur", "Size")
addX("FOV", "Sudut pandang (FOV)", 1, 120, "cam", "FieldOfView")
addX("Air Reflectance", "Pantulan air", 0, 1, "terrain", "WaterReflectance")
addX("Air Transparency", "Transparansi air", 0, 1, "terrain", "WaterTransparency")
addX("Air Wave Size", "Ukuran gelombang air", 0, 1, "terrain", "WaterWaveSize")
addX("Air Wave Speed", "Kecepatan gelombang air", 0, 100, "terrain", "WaterWaveSpeed")

-- Daftar penyegar slider (diisi oleh UI)
refreshers = {}
function refreshAll()
    for _, f in ipairs(refreshers) do lpcall(f) end
end

-- Worker lantai basah: scan sekali, lalu hanya memproses part baru (misalnya map baru)
LogConnect(workspace.DescendantAdded, "L440 DescendantAdded", function(d)
    if alive and wet > 0 and d:IsA("BasePart") then table.insert(pendingParts, d) end
end)

local wetCycle = 0
LogSpawn("L445", function()
    while alive do
        lpcall(function()
            if needRescan then
                needRescan = false
                wetRestore()
                if wet > 0 then needScan = true end
            end
            if wet <= 0 then
                if wetScanned or next(floors) ~= nil then wetRestore() end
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
                    if p.Parent then applyWet(p, o) else floors[p] = nil end
                end
            end
            wetCycle = wetCycle + 1
            if wetCycle % 20 == 0 then
                for p in pairs(floors) do
                    if not p.Parent then floors[p] = nil end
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
    ["Lantai Basah"] = 0, ["Tekstur Dipertahankan"] = 0.7, ["Blur Size"] = 0,
}

-- Nilai awal (sebelum kamu mengubah apa pun) untuk tombol Reset
byName = {}
for _, sl in ipairs(S) do
    local okv, v0 = lpcall(sl[4])
    orig[sl[1]] = okv and v0 or nil
    byName[sl[1]] = sl
end
origAtm = {Color = atm.Color, Decay = atm.Decay}

function resetValue(name)
    local k = keyOf[name]
    if k == nil then return NEUTRAL[name] end
    if k == "light" or had[k] then return orig[name] end
    return NEUTRAL[name] -- efek ini dibuat oleh script, jadi "semula" = netral
end

end
do
-- Skybox
local skyFaces = {"SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp"}
local SKY_PROPS = {"StarCount", "SunTextureId", "MoonTextureId", "SunAngularSize", "MoonAngularSize",
                   "CelestialBodiesShown", "SkyboxOrientation"}
skyStars, skyFacesCfg, skyExtra = nil, nil, nil
local skyOrig, mySky = nil, nil
atmCfg = nil
origShadows = Lighting.GlobalShadows
shadowsOverride = nil
skyFxOn = true -- ikut terapkan efek bawaan aset skybox (bloom, atmosfer, dll)

local function setSkyProp(sk, k, v)
    lpcall(function() sk[k] = v end)
end

local function snapshotSky(sk)
    local t = {}
    for _, f in ipairs(skyFaces) do t[f] = sk[f] end
    for _, p in ipairs(SKY_PROPS) do
        local okp, v = lpcall(function() return sk[p] end)
        if okp then t[p] = v end
    end
    return t
end

local function restoreSky()
    local sk = Lighting:FindFirstChildOfClass("Sky")
    if type(skyOrig) == "table" and sk then
        for _, f in ipairs(skyFaces) do sk[f] = skyOrig[f] end
        for _, p in ipairs(SKY_PROPS) do
            if skyOrig[p] ~= nil then setSkyProp(sk, p, skyOrig[p]) end
        end
    elseif skyOrig == false and mySky and mySky.Parent then
        mySky:Destroy()
    end
    skyOrig, mySky = nil, nil
end

local function skyWanted()
    return skyStars ~= nil or skyFacesCfg ~= nil or skyExtra ~= nil
end

function refreshSky()
    if not skyWanted() then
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
    local want = {}
    if skyExtra then
        for k, v in pairs(skyExtra) do want[k] = v end
    end
    if skyStars ~= nil then want.StarCount = skyStars end
    for _, p in ipairs(SKY_PROPS) do
        if want[p] ~= nil then
            setSkyProp(sk, p, want[p])
        elseif type(skyOrig) == "table" and skyOrig[p] ~= nil then
            setSkyProp(sk, p, skyOrig[p])
        end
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
function reapplyExtras()
    lpcall(function()
        if atmCfg then
            atm.Color = atmCfg.Color
            atm.Decay = atmCfg.Decay
        end
        if skyWanted() then refreshSky() end
        if shadowsOverride ~= nil then Lighting.GlobalShadows = shadowsOverride end
    end)
end

-- Saat warna atmosfer diubah lewat slider, pindahkan nilai preset ke penyimpanan slider
hooks.onAtmColor = function()
    if atmCfg then
        local c, d = atmCfg.Color, atmCfg.Decay
        saved["Warna Atmosfer R"], saved["Warna Atmosfer G"], saved["Warna Atmosfer B"] = c.R, c.G, c.B
        saved["Decay R"], saved["Decay G"], saved["Decay B"] = d.R, d.G, d.B
        atmCfg = nil
    end
end

-- Pengaturan langit (Sky) langsung dari slider
function skyGet(prop, default)
    local sk = Lighting:FindFirstChildOfClass("Sky")
    if sk then
        local okp, v = lpcall(function() return sk[prop] end)
        if okp then return v end
    end
    return default
end

function setSkyExtra(k, v)
    local t = {}
    if skyExtra then
        for kk, vv in pairs(skyExtra) do t[kk] = vv end
    end
    if t[k] == v then return end
    t[k] = v
    skyExtra = t
    refreshSky()
end

local function setSkyStars(v)
    v = math.floor(v + 0.5)
    if skyStars == v then return end
    skyStars = v
    refreshSky()
end

local function setOrient(axis, v)
    local o = (skyExtra and skyExtra.SkyboxOrientation) or skyGet("SkyboxOrientation", Vector3.zero)
    setSkyExtra("SkyboxOrientation", Vector3.new(axis == "X" and v or o.X, axis == "Y" and v or o.Y, axis == "Z" and v or o.Z))
end

SKY_SLIDERS = {
    {"Jumlah Bintang", 0, 5000, function() return skyGet("StarCount", 0) end, setSkyStars},
    {"Ukuran Matahari", 0, 21, function() return skyGet("SunAngularSize", 21) end, function(v) setSkyExtra("SunAngularSize", v) end},
    {"Ukuran Bulan", 0, 11, function() return skyGet("MoonAngularSize", 11) end, function(v) setSkyExtra("MoonAngularSize", v) end},
    {"Putar Skybox X", -180, 180, function() return skyGet("SkyboxOrientation", Vector3.zero).X end, function(v) setOrient("X", v) end},
    {"Putar Skybox Y", -180, 180, function() return skyGet("SkyboxOrientation", Vector3.zero).Y end, function(v) setOrient("Y", v) end},
    {"Putar Skybox Z", -180, 180, function() return skyGet("SkyboxOrientation", Vector3.zero).Z end, function(v) setOrient("Z", v) end},
}

-- Data preset
local C = Color3.fromRGB
PRESETS = {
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
     atm = {C(255, 190, 140), C(255, 150, 90)}},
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
     atm = {C(70, 90, 80), C(40, 60, 50)}, stars = 2500},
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
     atm = {C(240, 210, 160), C(230, 190, 130)}},
    {name = "Senja Dramatis",
     v = {["Time of Day"] = 18, Saturation = 0.3, Contrast = 0.3, Exposure = 0.1,
          ["Tint R"] = 1, ["Tint G"] = 0.85, ["Tint B"] = 0.75,
          Bloom = 0.8, ["Bloom Size"] = 40, ["Bloom Threshold"] = 1,
          ["Sun Rays"] = 0.4, ["Rays Spread"] = 0.9, ["Sun Glare"] = 3,
          ["Fog Density"] = 0.25, ["Fog Haze"] = 2},
     atm = {C(255, 160, 110), C(220, 110, 80)}, skyId = 3017752195},
    {name = "Luar Angkasa",
     v = {["Time of Day"] = 0, Saturation = 0.2, Contrast = 0.3, Brightness = -0.03,
          ["Tint R"] = 0.9, ["Tint G"] = 0.9, ["Tint B"] = 1,
          Bloom = 0.9, ["Bloom Size"] = 40, ["Bloom Threshold"] = 0.9},
     atm = {C(40, 50, 90), C(25, 30, 70)}, skyPack = "Space Sky"},
    {name = "Malam Nightly",
     v = {["Time of Day"] = 0, Saturation = 0.1, Contrast = 0.3,
          ["Tint R"] = 0.85, ["Tint G"] = 0.9, ["Tint B"] = 1,
          Bloom = 0.8, ["Bloom Size"] = 36, ["Bloom Threshold"] = 1,
          ["Fog Density"] = 0.2, ["Fog Haze"] = 1.5},
     atm = {C(70, 90, 140), C(45, 60, 110)}, skyPack = "Nightly"},
    {name = "Dua Bulan",
     v = {["Time of Day"] = 0, Saturation = 0.3, Contrast = 0.25,
          ["Tint R"] = 0.95, ["Tint G"] = 0.9, ["Tint B"] = 1,
          Bloom = 1, ["Bloom Size"] = 44, ["Bloom Threshold"] = 0.85, ["Fog Density"] = 0.15},
     atm = {C(120, 90, 170), C(80, 60, 130)}, skyPack = "Second Moon"},
    {name = "Nebula Galaksi",
     v = {["Time of Day"] = 0, Saturation = 0.5, Contrast = 0.3,
          ["Tint R"] = 0.9, ["Tint G"] = 0.8, ["Tint B"] = 1,
          Bloom = 1.2, ["Bloom Size"] = 48, ["Bloom Threshold"] = 0.8, ["Fog Density"] = 0.1},
     atm = {C(110, 70, 180), C(70, 40, 140)}, skyPack = "Nebula Galaxy"},
}

-- diisi saat UI preset dibuat

-- Skybox dari Creator Store: ID aset biasanya berupa Model yang berisi objek Sky,
-- jadi dimuat lewat GetObjects lalu 6 gambar sisinya dipakai.
SKYBOXES = {
    {"Galaxy Night", 97217807432993},
    {"Cells Sky", 131695405187978},
    {"Pink Sky", 8202961731},
    {"Sunset Skybox", 3017752195},
}
local skyCache = {}

-- Baca efek (bloom, atmosfer, dll) yang ikut ada di dalam aset skybox
local function readFx(pack, inst, seen)
    local v = pack.fx.values
    local function note(n) table.insert(pack.fx.names, n) end
    if inst:IsA("BloomEffect") and not seen.bloom then
        seen.bloom = true
        note("Bloom")
        v["Bloom"], v["Bloom Size"], v["Bloom Threshold"] = inst.Intensity, inst.Size, inst.Threshold
    elseif inst:IsA("ColorCorrectionEffect") and not seen.cc then
        seen.cc = true
        note("ColorCorrection")
        local t = inst.TintColor
        v["Saturation"], v["Contrast"], v["Brightness"] = inst.Saturation, inst.Contrast, inst.Brightness
        v["Tint R"], v["Tint G"], v["Tint B"] = t.R, t.G, t.B
    elseif inst:IsA("SunRaysEffect") and not seen.rays then
        seen.rays = true
        note("SunRays")
        v["Sun Rays"], v["Rays Spread"] = inst.Intensity, inst.Spread
    elseif inst:IsA("DepthOfFieldEffect") and not seen.dof then
        seen.dof = true
        note("DepthOfField")
        v["DOF Far"], v["DOF Near"] = inst.FarIntensity, inst.NearIntensity
        v["DOF Focus Dist"], v["DOF Radius"] = inst.FocusDistance, inst.InFocusRadius
    elseif inst:IsA("Atmosphere") and not seen.atm then
        seen.atm = true
        note("Atmosphere")
        v["Fog Density"], v["Fog Haze"], v["Fog Offset"], v["Sun Glare"] = inst.Density, inst.Haze, inst.Offset, inst.Glare
        pack.fx.atm = {Color = inst.Color, Decay = inst.Decay}
    elseif inst:IsA("Clouds") and not seen.clouds then
        seen.clouds = true
        note("Clouds")
        v["Cloud Cover"], v["Cloud Density"] = inst.Cover, inst.Density
    end
end

-- Muat aset skybox: 6 gambar sisi + pengaturan Sky (matahari, bulan, bintang) + efek di dalamnya
function loadSkyPack(id)
    if skyCache[id] then return skyCache[id] end

    -- Coba beberapa cara memuat aset (tergantung dukungan executor)
    local objs
    local errs = {}
    local function try(name, fn)
        if objs then return end
        local okk, r = lpcall(fn)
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

    local pack = {faces = nil, sky = {}, fx = {values = {}, names = {}}}
    local seen, kinds, foundSky = {}, {}, nil
    for _, o in ipairs(objs) do
        local list = {o}
        for _, d in ipairs(o:GetDescendants()) do table.insert(list, d) end
        for _, inst in ipairs(list) do
            if #kinds < 6 then table.insert(kinds, inst.ClassName) end
            if inst:IsA("Sky") and not foundSky then
                foundSky = inst
            else
                lpcall(readFx, pack, inst, seen)
            end
        end
    end

    if foundSky then
        pack.faces = {}
        for i, f in ipairs(skyFaces) do pack.faces[i] = foundSky[f] end
        for _, p in ipairs(SKY_PROPS) do
            local okp, v = lpcall(function() return foundSky[p] end)
            if okp then pack.sky[p] = v end
        end
    end
    for _, o in ipairs(objs) do lpcall(function() o:Destroy() end) end

    if not pack.faces then
        return nil, "aset termuat tapi tidak ada Sky. Isinya: " .. table.concat(kinds, ", ")
    end
    skyCache[id] = pack
    return pack
end

function setSlider(name, v, persist)
    local sl = byName[name]
    if not sl then return end
    lpcall(sl[5], v)
    saved[name] = persist and v or nil
end

end
do
-- Pasang skybox dari aset Creator Store.
-- withFx: ikut terapkan efek di dalam aset (bloom, atmosfer, dll); keepStars: pakai jumlah bintang dari preset
function applySkyId(id, label, withFx, keepStars)
    if withFx == nil then withFx = skyFxOn end
    if statusLbl then statusLbl.Text = "Memuat skybox " .. label .. "..." end
    LogSpawn("L863", function()
        local pack, err = loadSkyPack(id)
        if not pack then
            if statusLbl then statusLbl.Text = "Gagal (" .. label .. "): " .. tostring(err) end
            return
        end
        skyFacesCfg = pack.faces
        skyExtra = pack.sky
        if not keepStars then skyStars = nil end
        refreshSky()
        local fxNote = ""
        if withFx and #pack.fx.names > 0 then
            for name, v in pairs(pack.fx.values) do setSlider(name, v, true) end
            if pack.fx.atm then atmCfg = pack.fx.atm end
            reapplyExtras()
            refreshAll()
            fxNote = " + " .. table.concat(pack.fx.names, ", ")
        end
        if statusLbl then statusLbl.Text = "Skybox: " .. label .. fxNote end
    end)
end

-- Skybox tetap (6 gambar sisi sudah diketahui, tidak perlu memuat aset)
SKY_PACKS = {
    {name = "Space Sky",
     faces = {"16262356578", "16262358026", "16262360469", "16262362003", "16262363873", "16262366016"},
     sun = "rbxasset://sky/sun.jpg", moon = "rbxasset://sky/moon.jpg", stars = 3000},
    {name = "Nightly",
     faces = {"16553658937", "16553660713", "16553662144", "16553664042", "16553665766", "16553667750"},
     sun = "rbxasset://sky/sun.jpg", moon = "rbxasset://sky/moon.jpg", stars = 3000},
    {name = "Second Moon",
     faces = {"12173268397", "12173271252", "12173272214", "12173273102", "12173273903", "12173274627"},
     sun = "6196665106", moon = "6444320592", stars = 3000},
    {name = "Nebula Galaxy",
     faces = {"13581437029", "13581439832", "13581447312", "13581443463", "13581452875", "13581450222"},
     sun = "rbxasset://sky/sun.jpg", moon = "rbxasset://sky/moon.jpg", stars = 3000},
}

local function toAsset(v)
    v = tostring(v or "")
    if string.match(v, "^%d+$") then return "rbxassetid://" .. v end
    return v
end

function applySkyPack(pk, quiet)
    local faces = {}
    for i, id in ipairs(pk.faces) do faces[i] = toAsset(id) end
    skyFacesCfg = faces
    local extra = {}
    if pk.sun and pk.sun ~= "" then extra.SunTextureId = toAsset(pk.sun) end
    if pk.moon and pk.moon ~= "" then extra.MoonTextureId = toAsset(pk.moon) end
    skyExtra = next(extra) and extra or nil
    skyStars = pk.stars
    refreshSky()
    if not quiet and statusLbl then statusLbl.Text = "Skybox: " .. pk.name end
end

function applyPreset(p)
    for _, sl in ipairs(S) do
        local name = sl[1]
        local v = p.v[name]
        if v ~= nil then
            setSlider(name, v, true)
        elseif name == "Time of Day" then
            saved[name] = nil -- jam tidak diubah, biarkan game yang mengatur
        else
            if name ~= "FOV" then
                local rv = resetValue(name)
                if rv ~= nil then setSlider(name, rv, false) else saved[name] = nil end
            end
        end
    end
    if p.atm then
        atmCfg = {Color = p.atm[1], Decay = p.atm[2]}
    else
        atmCfg = nil
        lpcall(function() atm.Color = origAtm.Color; atm.Decay = origAtm.Decay end)
    end
    skyStars = p.stars
    skyFacesCfg = nil
    skyExtra = nil
    refreshSky()
    reapplyExtras()
    refreshAll()
    if statusLbl then statusLbl.Text = "Aktif: " .. p.name end
    if p.skyId then applySkyId(p.skyId, p.name, false, true) end
    if p.skyPack then
        for _, pk in ipairs(SKY_PACKS) do
            if pk.name == p.skyPack then applySkyPack(pk, true) end
        end
    end
end

function resetAll()
    needUpdate = true
    shadowsOverride = nil
    lpcall(function() Lighting.GlobalShadows = origShadows end)
    for _, sl in ipairs(S) do
        local name = sl[1]
        saved[name] = nil
        local rv = resetValue(name)
        if rv ~= nil then lpcall(sl[5], rv) end
    end
    atmCfg = nil
    lpcall(function() atm.Color = origAtm.Color; atm.Decay = origAtm.Decay end)
    skyStars, skyFacesCfg, skyExtra = nil, nil, nil
    refreshSky()
    refreshAll()
    if statusLbl then statusLbl.Text = "Semua dikembalikan ke awal" end
end

function setStatus(t)
    if statusLbl then statusLbl.Text = t end
end

-- Hasil tes skybox (diisi oleh UI)

local function setLog(t)
    if logLbl then
        logLbl.Text = t
        logLbl.Visible = (t ~= "")
    end
end

function testAllSkies()
    LogSpawn("L988", function()
        local lines = {}
        for _, sb in ipairs(SKYBOXES) do
            setLog(table.concat(lines, "\n") .. (#lines > 0 and "\n" or "") .. "Memeriksa " .. sb[1] .. "...")
            local pack, err = loadSkyPack(sb[2])
            if pack then
                local empty = 0
                for _, f in ipairs(pack.faces) do
                    if f == "" then empty = empty + 1 end
                end
                local info = "OK  " .. sb[1]
                if empty > 0 then info = info .. " (" .. empty .. " sisi kosong)" end
                if #pack.fx.names > 0 then info = info .. " | efek: " .. table.concat(pack.fx.names, ", ") end
                table.insert(lines, info)
            else
                table.insert(lines, "GAGAL  " .. sb[1] .. ": " .. tostring(err))
            end
        end
        setLog(table.concat(lines, "\n"))
        setStatus("Tes skybox selesai")
    end)
end

-- ===== Tahan banting saat ganti map =====
-- Game sering menghapus/mengganti efek di Lighting saat ganti map. Script ini
-- membuat ulang efeknya dan menerapkan lagi nilai slider yang sudah kamu atur.
local function ensureEffects()
    if not (cc and cc.Parent == Lighting) then cc = get("ColorCorrectionEffect", Lighting) end
    if not (bloom and bloom.Parent == Lighting) then bloom = get("BloomEffect", Lighting) end
    if not (rays and rays.Parent == Lighting) then rays = get("SunRaysEffect", Lighting) end
    if not (atm and atm.Parent == Lighting) then atm = get("Atmosphere", Lighting) end
    if not (blur and blur.Parent == Lighting) then
        blur = get("BlurEffect", Lighting)
        if saved["Blur Size"] == nil and not had.blur then blur.Size = 0 end
    end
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
    cc.Enabled, bloom.Enabled, rays.Enabled, blur.Enabled = true, true, true, true
end

local function reapplySaved()
    for _, s in ipairs(S) do
        local v = saved[s[1]]
        if v ~= nil then lpcall(s[5], v) end
    end
end

local function killDupes()
    for _, e in ipairs(Lighting:GetChildren()) do
        if (e:IsA("ColorCorrectionEffect") and e ~= cc)
        or (e:IsA("BloomEffect") and e ~= bloom)
        or (e:IsA("SunRaysEffect") and e ~= rays)
        or (e:IsA("BlurEffect") and e ~= blur) then
            e.Enabled = false
        end
    end
end

local busy = false
local function maintain()
    if busy or not alive then return end
    busy = true
    lpcall(function()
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

LogSpawn("L1073", function()
    while alive do
        maintain()
        task.wait(0.25)
    end
end)
LogConnect(Lighting.ChildRemoved, "L1079 ChildRemoved", function() LogDefer("L1079", maintain) end)
LogConnect(Lighting.ChildAdded, "L1080 ChildAdded", function() LogDefer("L1080", maintain) end)
LogConnect(workspace:GetPropertyChangedSignal("CurrentCamera"), "L1081 Text/Visible berubah", function()
    cam = workspace.CurrentCamera
    LogDefer("L1083", maintain)
end)

-- ===== FREECAM =====
fcOn = false
local rmbDown = false
local prevBehavior = Enum.MouseBehavior.Default
pos, yaw, pitch = Vector3.zero, 0, 0
up, down = false, false
camSpeed = 0.25 -- bisa diatur lewat slider di tab Kamera
lookInput = nil
-- diisi oleh UI

function setFreecam(on)
    fcOn = on
    local char = plr.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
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
    if onFreecamUI then onFreecamUI(on) end
end

-- Putar kamera di HP: geser jari di area kanan layar (lookInput diisi oleh UI)
LogConnect(UIS.InputChanged, "L1124 InputChanged", function(input)
    if fcOn and lookInput ~= nil and input == lookInput then
        yaw = yaw - input.Delta.X * 0.004
        pitch = math.clamp(pitch - input.Delta.Y * 0.004, -1.5, 1.5)
    end
end)
LogConnect(UIS.InputBegan, "L1130 InputBegan", function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rmbDown = true end
end)
LogConnect(UIS.InputEnded, "L1133 InputEnded", function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rmbDown = false end
    if input == lookInput then lookInput = nil end
end)

LogConnect(RS.RenderStepped, "L1138 RenderStepped", function(dt)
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
    pos = pos + (move + Vector3.new(0, v, 0)) * 50 * camSpeed * fast * dt
    cam.CFrame = CFrame.new(pos) * CFrame.fromOrientation(pitch, yaw, 0)
end)

-- ===== CLONE AVATAR (hanya terlihat di layarmu) =====
-- Cara kerja: membuat model avatar sumber, menyembunyikan karakter asli target di layarmu,
-- lalu model itu mengikuti posisi dan gerakan karakter target setiap frame.
avatarConns = {}
swaps = {}          -- [Player] = {clone, pairs, hidden, rhrp, offsetY, addConn}
avatarAuto = true   -- pasang ulang saat target respawn
avatarMethod = "struct" -- "struct" (ubah struktur), "clone" (visual), "direct" (langsung), "auto"

function short(x) return string.sub(tostring(x), 1, 70) end

end
do
-- ===== Metode "Ganti langsung" (terinspirasi script video: ApplyDescriptionClientServer) =====
directState = {}   -- [Player] = {desc, origDesc, origSig, snap}
local OUTFIT_CLASSES = {"Accessory", "Hat", "Shirt", "Pants", "ShirtGraphic", "BodyColors", "CharacterMesh"}

local function isOutfitPiece(c)
    for _, cls in ipairs(OUTFIT_CLASSES) do
        if c:IsA(cls) then return true end
    end
    return false
end

-- Tanda tangan outfit untuk memastikan perubahan benar-benar terjadi
local function outfitSig(char)
    local parts = {}
    for _, c in ipairs(char:GetChildren()) do
        if c:IsA("Shirt") then
            table.insert(parts, "S:" .. tostring(c.ShirtTemplate))
        elseif c:IsA("Pants") then
            table.insert(parts, "P:" .. tostring(c.PantsTemplate))
        elseif c:IsA("ShirtGraphic") then
            table.insert(parts, "G:" .. tostring(c.Graphic))
        elseif c:IsA("Accessory") or c:IsA("Hat") then
            table.insert(parts, "A:" .. c.Name)
        end
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

local function wipeOutfit(char)
    for _, c in ipairs(char:GetChildren()) do
        if isOutfitPiece(c) then c:Destroy() end
    end
end

-- Pasang aksesori ke karakter dengan weld baru. Aksesori hasil Clone masih membawa weld ke karakter sumber;
-- begitu sumber dihapus, weld itu putus dan aksesori tidak menempel (tampak seperti "tidak ikut dimuat").
-- Mengembalikan (berhasil?, alasan gagal) dan tidak pernah melempar error.
local function attachAccessory(hum, char, acc)
    local h = acc:FindFirstChild("Handle")
    if h then
        for _, d in ipairs(h:GetChildren()) do
            if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") then d:Destroy() end
        end
        lpcall(function()
            h.Anchored = false
            h.CanCollide = false
            h.CanTouch = false
            h.Massless = true
        end)
    end
    local oka, err = lpcall(function() hum:AddAccessory(acc) end)
    if not oka then return false, short(err) end
    if not h then return true end
    task.wait()
    local function welded()
        local w = h:FindFirstChildOfClass("Weld")
        return w ~= nil and w.Part1 ~= nil and w.Part1:IsDescendantOf(char)
    end
    if not welded() then
        local att = h:FindFirstChildOfClass("Attachment")
        local target
        if att then
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("Attachment") and d.Name == att.Name and d.Parent:IsA("BasePart") and not d:IsDescendantOf(acc) then
                    target = d
                    break
                end
            end
        end
        if not (att and target) then return false, "tidak ada titik tempel yang cocok di karakter" end
        local old = h:FindFirstChildOfClass("Weld")
        if old then old:Destroy() end
        local weld = Instance.new("Weld")
        weld.Name = "AccessoryWeld"
        weld.Part0 = h
        weld.Part1 = target.Parent
        weld.C0 = att.CFrame
        weld.C1 = target.CFrame
        weld.Parent = h
    end
    return true
end

-- Terapkan HumanoidDescription lewat API Roblox (coba ClientServer dulu, lalu ApplyDescription biasa)
local function applyDescViaApi(hum, desc)
    local ok1, e1 = lpcall(function() hum:ApplyDescriptionClientServer(desc) end)
    if ok1 then return true, "ApplyDescriptionClientServer" end
    local ok2, e2 = lpcall(function() hum:ApplyDescription(desc) end)
    if ok2 then return true, "ApplyDescription" end
    return false, "ClientServer: " .. short(e1) .. " | ApplyDescription: " .. short(e2)
end

local function applyBodyColors(char, desc)
    local bc = char:FindFirstChildOfClass("BodyColors")
    if not bc then
        bc = Instance.new("BodyColors")
        bc.Parent = char
    end
    lpcall(function()
        bc.HeadColor3 = desc.HeadColor
        bc.TorsoColor3 = desc.TorsoColor
        bc.LeftArmColor3 = desc.LeftArmColor
        bc.RightArmColor3 = desc.RightArmColor
        bc.LeftLegColor3 = desc.LeftLegColor
        bc.RightLegColor3 = desc.RightLegColor
    end)
end

local function restoreSnapshot(char, hum, st)
    wipeOutfit(char)
    for _, cl in ipairs(st.snap or {}) do
        local c2 = cl:Clone()
        if c2:IsA("Accessory") or c2:IsA("Hat") then
            attachAccessory(hum, char, c2)
        else
            lpcall(function() c2.Parent = char end)
        end
    end
end

-- Bandingkan deskripsi yang diinginkan dengan yang benar-benar terpasang di karakter
local BODY_KEYS = {"Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg", "Shirt", "Pants"}
local function descMismatch(hum, desc)
    local oka, applied = lpcall(function() return hum:GetAppliedDescription() end)
    if not oka or not applied then return nil end -- tidak bisa diverifikasi
    local bad = {}
    for _, k in ipairs(BODY_KEYS) do
        local okk, a, b = lpcall(function() return applied[k], desc[k] end)
        if okk and a ~= b then table.insert(bad, k) end
    end
    return bad
end

-- Mengembalikan (berhasil?, cara / alasan gagal, daftar bagian yang belum berubah)
local function applyDirect(target, kind, value)
    local char = target.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return false, "karakter target belum ada" end

    -- Ambil deskripsi sumber: pemain di server = tampilan live-nya, selain itu dari akun
    local desc, derr
    if kind == "player" then
        local sh = value.Character and value.Character:FindFirstChildOfClass("Humanoid")
        if sh then
            local okd, d = lpcall(function() return sh:GetAppliedDescription() end)
            if okd and d then desc = d end
        end
        if not desc then derr = "tidak bisa membaca tampilan pemain sumber" end
    else
        local okd, d = lpcall(function() return Players:GetHumanoidDescriptionFromUserId(value) end)
        if okd and d then desc = d else derr = "data avatar: " .. short(d) end
    end
    if not desc then return false, derr end

    -- Simpan kondisi awal (sekali) supaya bisa dikembalikan
    local st = directState[target]
    if not st then
        st = {snap = {}, origSig = outfitSig(char)}
        lpcall(function() st.origDesc = hum:GetAppliedDescription() end)
        for _, c in ipairs(char:GetChildren()) do
            if isOutfitPiece(c) then
                local okc, cl = lpcall(function() return c:Clone() end)
                if okc and cl then table.insert(st.snap, cl) end
            end
        end
        directState[target] = st
    end
    st.desc = desc

    wipeOutfit(char)
    local oka, how = applyDescViaApi(hum, desc)
    -- Pemasangan aset bisa selesai belakangan, jadi tunggu sampai pakaian/aksesori benar-benar muncul
    local deadline = os.clock() + 10
    while oka and outfitSig(char) == "" and os.clock() < deadline do
        task.wait(0.25)
    end
    if oka then applyBodyColors(char, desc) end

    -- Berhasil hanya kalau karakter benar-benar punya pakaian/aksesori baru
    if not oka or outfitSig(char) == "" then
        restoreSnapshot(char, hum, st)
        directState[target] = nil
        return false, oka and "tidak ada pakaian yang terpasang" or how
    end

    -- Badan dan pakaian bisa lebih lambat terpasang dibanding aksesori, jadi cek beberapa kali
    local bad = {}
    local t2 = os.clock() + 4
    repeat
        bad = descMismatch(hum, desc) or {}
        if #bad == 0 then break end
        task.wait(0.5)
    until os.clock() > t2
    return true, how, bad
end

function restoreDirect(target)
    local st = directState[target]
    if not st then return false end
    directState[target] = nil
    local char = target.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return true end
    wipeOutfit(char)
    local okk = false
    if st.origDesc then
        okk = applyDescViaApi(hum, st.origDesc)
        if okk then applyBodyColors(char, st.origDesc) end
    end
    if not okk or outfitSig(char) == "" then restoreSnapshot(char, hum, st) end
    return true
end

function resolveUserId(text)
    text = string.match(text or "", "^%s*(.-)%s*$")
    text = (string.gsub(text, "^@", ""))
    if text == "" then return nil, "Isi username atau User ID dulu" end
    local fromUrl = string.match(text, "/users/(%d+)")
    if fromUrl then return tonumber(fromUrl) end
    if string.match(text, "^%d+$") then return tonumber(text) end
    local okk, id = lpcall(function() return Players:GetUserIdFromNameAsync(text) end)
    if okk and id then return id end
    return nil, "Username tidak ditemukan"
end

-- Model avatar dari pemain yang ada di server (salinan persis karakternya)
local function modelFromPlayer(src)
    local ch = src.Character
    if not ch then return nil, "pemain sumber belum punya karakter" end
    lpcall(function() ch.Archivable = true end)
    local okc, c = lpcall(function() return ch:Clone() end)
    if not okc or not c then return nil, "gagal menyalin karakter (dilindungi game)" end
    return c
end

-- Model avatar dari akun mana pun di Roblox (tidak perlu ada di server)
local function modelFromUserId(userId, rigType, log)
    local okd, desc = lpcall(function() return Players:GetHumanoidDescriptionFromUserId(userId) end)
    if okd and desc then
        local okm, m = lpcall(function() return Players:CreateHumanoidModelFromDescription(desc, rigType) end)
        if okm and m then return m end
        table.insert(log, "Model dari deskripsi: " .. short(m))
    else
        table.insert(log, "Data avatar: " .. short(desc))
    end
    local okm2, m2 = lpcall(function() return Players:CreateHumanoidModelFromUserId(userId) end)
    if okm2 and m2 then return m2 end
    table.insert(log, "Model dari User ID: " .. short(m2))
    return nil
end

-- Siapkan model supaya hanya jadi "kulit": tanpa script, tanpa tabrakan, akar dikunci
local function prepareClone(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("LuaSourceContainer") then d:Destroy() end
    end
    for _, t in ipairs(model:GetChildren()) do
        if t:IsA("Tool") then t:Destroy() end
    end
    local hrp = model:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil, "model avatar tidak punya HumanoidRootPart" end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local hip = hum and hum.HipHeight or 0
    local rig = hum and hum.RigType
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = (d == hrp)
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
        end
    end
    if hum then hum:Destroy() end
    model.Name = "VSClone"
    return {model = model, hrp = hrp, rootH = hip + hrp.Size.Y / 2, rig = rig}
end

local function unhideReal(sw)
    for inst, old in pairs(sw.hidden or {}) do
        lpcall(function()
            if inst.Parent then
                if inst:IsA("BasePart") then inst.Transparency = old else inst.Enabled = old end
            end
        end)
    end
    sw.hidden = {}
    sw.parts, sw.emitters = {}, {}
    if sw.addConn then
        lpcall(function() sw.addConn:Disconnect() end)
        sw.addConn = nil
    end
end

-- Hubungkan model avatar ke karakter target saat ini
local function linkSwap(target, sw)
    local char = target.Character
    local rhum = char and char:FindFirstChildOfClass("Humanoid")
    local rhrp = char and char:FindFirstChild("HumanoidRootPart")
    if not (char and rhum and rhrp) then return false, "karakter target belum ada" end

    unhideReal(sw)
    sw.rhrp = rhrp
    sw.offsetY = sw.clone.rootH - (rhum.HipHeight + rhrp.Size.Y / 2)

    -- pasangkan sendi (Motor6D) berdasarkan nama supaya animasi ikut
    local cmap = {}
    for _, m in ipairs(sw.clone.model:GetDescendants()) do
        if m:IsA("Motor6D") then cmap[m.Name] = m end
    end
    sw.pairs = {}
    for _, m in ipairs(char:GetDescendants()) do
        if m:IsA("Motor6D") and cmap[m.Name] then
            table.insert(sw.pairs, {m, cmap[m.Name]})
        end
    end

    -- sembunyikan karakter asli di layarmu
    sw.parts, sw.emitters = {}, {}
    local function hide(d)
        if d == rhrp then return end
        lpcall(function()
            if d:IsA("BasePart") then
                if sw.hidden[d] == nil then sw.hidden[d] = d.Transparency end
                d.Transparency = 1
                table.insert(sw.parts, d)
            elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
                if sw.hidden[d] == nil then sw.hidden[d] = d.Enabled end
                d.Enabled = false
                table.insert(sw.emitters, d)
            end
        end)
    end
    for _, d in ipairs(char:GetDescendants()) do hide(d) end
    sw.addConn = LogConnect(char.DescendantAdded, "L1510 DescendantAdded", hide)
    return true
end

function stopSwap(target)
    local sw = swaps[target]
    if not sw then return false end
    swaps[target] = nil
    unhideReal(sw)
    lpcall(function() sw.clone.model:Destroy() end)
    return true
end

-- Satu loop untuk semua avatar: ikuti posisi dan gerakan karakter asli
LogConnect(RS.RenderStepped, "L1524 RenderStepped", function()
    if not alive then return end
    for _, sw in pairs(swaps) do
        local rhrp = sw.rhrp
        if rhrp and rhrp.Parent and sw.clone.model.Parent then
            sw.clone.hrp.CFrame = rhrp.CFrame * CFrame.new(0, sw.offsetY or 0, 0)
            for _, pr in ipairs(sw.pairs or {}) do
                local rm, cm = pr[1], pr[2]
                if rm.Parent and cm.Parent then cm.Transform = rm.Transform end
            end
            -- Tahan karakter asli tetap tersembunyi walau game atau Roblox mengembalikan transparansinya
            for _, p in ipairs(sw.parts or {}) do
                if p.Parent and p.Transparency ~= 1 then p.Transparency = 1 end
            end
            for _, e in ipairs(sw.emitters or {}) do
                if e.Parent and e.Enabled then e.Enabled = false end
            end
        end
    end
end)

-- Kembalikan (berhasil?, keterangan)
local function applySwap(target, kind, value)
    local char = target.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return false, "karakter target belum ada" end

    local log, model, label = {}, nil, nil
    if kind == "player" then
        local m, err = modelFromPlayer(value)
        if not m then return false, err end
        model, label = m, value.Name
    else
        model = modelFromUserId(value, hum.RigType, log)
        if not model then return false, table.concat(log, " | ") end
        label = "ID " .. tostring(value)
    end

    stopSwap(target)
    local prep, err = prepareClone(model)
    if not prep then
        lpcall(function() model:Destroy() end)
        return false, err
    end
    -- Muat dulu mesh dan tekstur supaya avatar tidak tampil sebagai balok polos
    do
        local done = false
        LogSpawn("L1571", function()
            lpcall(function()
                game:GetService("ContentProvider"):PreloadAsync(prep.model:GetDescendants())
            end)
            done = true
        end)
        local limit = os.clock() + 8
        while not done and os.clock() < limit do task.wait(0.1) end
    end
    prep.model.Parent = workspace
    local sw = {clone = prep, pairs = {}, hidden = {}}
    swaps[target] = sw
    local okl, lerr = linkSwap(target, sw)
    if not okl then
        stopSwap(target)
        return false, lerr
    end
    local note = ""
    if prep.rig and prep.rig ~= hum.RigType then
        note = " (tipe rig berbeda, gerakan bisa kurang pas)"
    end
    local jointNote = (#sw.pairs > 0) and (" | " .. #sw.pairs .. " sendi gerakan terhubung")
        or " | tidak ada sendi gerakan terhubung (avatar bisa kaku)"
    return true, label .. note .. " | " .. #sw.parts .. " bagian asli disembunyikan" .. jointNote
end

-- ===== Item / aksesori (hanya karakter sendiri, hanya terlihat di layarmu) =====
-- Di game sendiri, server memakai InsertService:LoadAsset. Di executor kita memakai GetObjects.
equippedItems = {}   -- [assetId] = Accessory yang sedang terpasang
local itemTemplates = {}   -- cache Accessory per asset

local function loadAccessoryTemplate(id)
    if itemTemplates[id] then return itemTemplates[id] end
    local objs
    local errs = {}
    local methods = {
        function() return game:GetObjects("rbxassetid://" .. id) end,
        function() return game:GetService("InsertService"):LoadAsset(id) end,
    }
    for _, m in ipairs(methods) do
        if not objs then
            local okk, r = lpcall(m)
            if okk and typeof(r) == "Instance" then r = {r} end
            if okk and type(r) == "table" and #r > 0 then
                objs = r
            else
                table.insert(errs, short(r))
            end
        end
    end
    if not objs then return nil, "gagal memuat aset: " .. table.concat(errs, " | ") end

    local found
    for _, o in ipairs(objs) do
        if o:IsA("Accessory") then found = o break end
        local d = o:FindFirstChildWhichIsA("Accessory", true)
        if d then found = d break end
    end
    local tpl = found and found:Clone()
    for _, o in ipairs(objs) do lpcall(function() o:Destroy() end) end
    if not tpl then return nil, "tidak ada Accessory di aset ini" end
    for _, d in ipairs(tpl:GetDescendants()) do
        if d:IsA("LuaSourceContainer") then d:Destroy() end
    end
    itemTemplates[id] = tpl
    return tpl
end

function addItem(id)
    if equippedItems[id] and equippedItems[id].Parent then return false, "item sudah terpasang" end
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false, "karakter belum ada" end
    local tpl, err = loadAccessoryTemplate(id)
    if not tpl then return false, err end
    local acc = tpl:Clone()
    local okk, e = attachAccessory(hum, char, acc)
    if not okk then
        acc:Destroy()
        return false, "AddAccessory gagal: " .. short(e)
    end
    equippedItems[id] = acc
    return true
end

function removeItem(id)
    local acc = equippedItems[id]
    equippedItems[id] = nil
    if acc then
        lpcall(function() acc:Destroy() end)
        return true
    end
    return false
end

-- Pasang ulang semua item (setelah respawn atau setelah avatar diganti)
local function reapplyItems()
    local ids = {}
    for id in pairs(equippedItems) do table.insert(ids, id) end
    equippedItems = {}
    for _, id in ipairs(ids) do addItem(id) end
end

-- ===== Metode "Struktur": baca data bagian avatar sumber, lalu ubah struktur karakter sendiri =====
-- Tidak memanggil ApplyDescription dan tidak membuat model tiruan: pakaian, warna, mesh, tekstur,
-- wajah, dan aksesori karakter kita diganti langsung mengikuti data sumber (cocok untuk R6).
structState = {}   -- [Player] = {snap, kind, value}
local APPEAR_CLASSES = {"SpecialMesh", "Decal", "Texture", "SurfaceAppearance", "FileMesh", "BlockMesh", "CylinderMesh"}

local function isAppearanceChild(d)
    for _, cls in ipairs(APPEAR_CLASSES) do
        if d:IsA(cls) then return true end
    end
    return false
end

local function fmtVec(v)
    return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

-- Daftar baris teks berisi semua data tampilan sebuah karakter / model avatar
local function scanModel(model)
    local out = {}
    local function add(t) table.insert(out, t) end
    local hum = model:FindFirstChildOfClass("Humanoid")
    add("Rig: " .. (hum and hum.RigType.Name or "tidak diketahui"))
    for _, c in ipairs(model:GetChildren()) do
        if c:IsA("BodyColors") then
            add(string.format("BodyColors: kepala=%s badan=%s tangan kiri=%s tangan kanan=%s kaki kiri=%s kaki kanan=%s",
                tostring(c.HeadColor3), tostring(c.TorsoColor3), tostring(c.LeftArmColor3),
                tostring(c.RightArmColor3), tostring(c.LeftLegColor3), tostring(c.RightLegColor3)))
        elseif c:IsA("Shirt") then
            add("Shirt: " .. tostring(c.ShirtTemplate))
        elseif c:IsA("Pants") then
            add("Pants: " .. tostring(c.PantsTemplate))
        elseif c:IsA("ShirtGraphic") then
            add("ShirtGraphic: " .. tostring(c.Graphic))
        elseif c:IsA("CharacterMesh") then
            add(string.format("CharacterMesh %s: MeshId=%s Base=%s Overlay=%s", tostring(c.BodyPart),
                tostring(c.MeshId), tostring(c.BaseTextureId), tostring(c.OverlayTextureId)))
        elseif c:IsA("Accessory") or c:IsA("Hat") then
            local line = "Aksesori " .. c.Name
            local h = c:FindFirstChild("Handle")
            if h then
                if h:IsA("MeshPart") then
                    line = line .. " | Handle MeshPart MeshId=" .. tostring(h.MeshId) .. " TextureID=" .. tostring(h.TextureID)
                end
                local sm = h:FindFirstChildOfClass("SpecialMesh")
                if sm then
                    line = line .. " | Handle SpecialMesh MeshId=" .. tostring(sm.MeshId) .. " TextureId=" .. tostring(sm.TextureId)
                        .. " Scale=" .. fmtVec(sm.Scale)
                end
            end
            add(line)
        elseif c:IsA("BasePart") and c.Name ~= "HumanoidRootPart" then
            local line = "[" .. c.Name .. "] warna=" .. tostring(c.Color)
            if c:IsA("MeshPart") then
                line = line .. " | MeshId=" .. tostring(c.MeshId) .. " | TextureID=" .. tostring(c.TextureID)
            end
            for _, d in ipairs(c:GetChildren()) do
                if d:IsA("SpecialMesh") then
                    line = line .. " | SpecialMesh(MeshId=" .. tostring(d.MeshId) .. ", TextureId=" .. tostring(d.TextureId)
                        .. ", MeshType=" .. tostring(d.MeshType.Name) .. ", Scale=" .. fmtVec(d.Scale)
                        .. ", Offset=" .. fmtVec(d.Offset) .. ")"
                elseif d:IsA("Decal") or d:IsA("Texture") then
                    line = line .. " | " .. d.ClassName .. " " .. d.Name .. "=" .. tostring(d.Texture)
                elseif d:IsA("SurfaceAppearance") then
                    line = line .. " | SurfaceAppearance(Color=" .. tostring(d.ColorMap) .. ", Normal=" .. tostring(d.NormalMap) .. ")"
                end
            end
            add(line)
        end
    end
    return out
end

-- Ambil model sumber: karakter pemain di server (live), atau model buatan dari akun mana pun
local function getSourceModel(kind, value, rigType, log)
    if kind == "player" then
        local ch = value.Character
        if not ch then return nil, "pemain sumber belum punya karakter" end
        return ch, false
    end
    local m = modelFromUserId(value, rigType, log)
    if not m then return nil, table.concat(log, " | ") end
    return m, true
end

-- Pindai data avatar sumber (dipanggil tombol Pindai): (daftar baris, label) atau (nil, alasan)
function scanAvatar(kind, value)
    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
    local rig = hum and hum.RigType or Enum.HumanoidRigType.R15
    local log = {}
    local model, generated = getSourceModel(kind, value, rig, log)
    if not model then return nil, generated end
    local okk, lines = lpcall(scanModel, model)
    if generated then lpcall(function() model:Destroy() end) end
    if not okk then return nil, "gagal memindai: " .. short(lines) end
    return lines, (kind == "player") and value.Name or ("ID " .. tostring(value))
end

-- Salinan kondisi awal karakter, untuk tombol Kembalikan
local function snapshotStructure(char)
    local snap = {outfit = {}, parts = {}}
    for _, c in ipairs(char:GetChildren()) do
        if isOutfitPiece(c) then
            local okc, cl = lpcall(function() return c:Clone() end)
            if okc and cl then table.insert(snap.outfit, cl) end
        end
    end
    for _, p in ipairs(char:GetChildren()) do
        if p:IsA("BasePart") then
            local rec = {part = p, color = p.Color, kids = {}}
            if p:IsA("MeshPart") then rec.meshId, rec.textureId = p.MeshId, p.TextureID end
            for _, d in ipairs(p:GetChildren()) do
                if isAppearanceChild(d) then
                    local okc, cl = lpcall(function() return d:Clone() end)
                    if okc and cl then table.insert(rec.kids, cl) end
                end
            end
            table.insert(snap.parts, rec)
        end
    end
    return snap
end

-- Samakan tampilan satu bagian tubuh: warna, mesh/tekstur, SpecialMesh, wajah, dll.
local function copyPartLook(src, dst)
    local srcHasLook = src:IsA("MeshPart")
    for _, d in ipairs(src:GetChildren()) do
        if isAppearanceChild(d) then srcHasLook = true end
    end
    lpcall(function() dst.Color = src.Color end)
    if src:IsA("MeshPart") and dst:IsA("MeshPart") then
        lpcall(function() dst.TextureID = src.TextureID end)
        lpcall(function() if dst.MeshId ~= src.MeshId then dst.MeshId = src.MeshId end end)
    end
    -- jangan hapus tampilan bagian ini kalau sumber tidak punya data tampilan sama sekali
    if not srcHasLook then return end
    local hasKids = false
    for _, d in ipairs(src:GetChildren()) do
        if isAppearanceChild(d) then hasKids = true end
    end
    if not hasKids then return end
    for _, d in ipairs(dst:GetChildren()) do
        if isAppearanceChild(d) then d:Destroy() end
    end
    for _, d in ipairs(src:GetChildren()) do
        if isAppearanceChild(d) then
            local okc, cl = lpcall(function() return d:Clone() end)
            if okc and cl then cl.Parent = dst end
        end
    end
end

-- Kembalikan (berhasil?, ringkasan / alasan gagal)
function restoreStructure(target)
    local st = structState[target]
    if not st then return false end
    structState[target] = nil
    local char = target.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return true end
    wipeOutfit(char)
    for _, cl in ipairs(st.snap.outfit) do
        local c2 = cl:Clone()
        if c2:IsA("Accessory") or c2:IsA("Hat") then
            attachAccessory(hum, char, c2)
        else
            c2.Parent = char
        end
    end
    for _, rec in ipairs(st.snap.parts) do
        local p = rec.part
        if p and p.Parent == char then
            lpcall(function() p.Color = rec.color end)
            if rec.meshId then
                lpcall(function() p.TextureID = rec.textureId end)
                lpcall(function() p.MeshId = rec.meshId end)
            end
            for _, d in ipairs(p:GetChildren()) do
                if isAppearanceChild(d) then d:Destroy() end
            end
            for _, kid in ipairs(rec.kids) do
                local k2 = kid:Clone()
                k2.Parent = p
            end
        end
    end
    return true
end

function applyStructure(target, kind, value)
    local char = target.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not (char and hum) then return false, "karakter target belum ada" end

    local log = {}
    local src, generated = getSourceModel(kind, value, hum.RigType, log)
    if not src then return false, generated end

    local st = structState[target]
    if not st then
        st = {snap = snapshotStructure(char)}
        structState[target] = st
    end
    st.kind, st.value = kind, value

    local srcHum = src:FindFirstChildOfClass("Humanoid")
    local rigNote = ""
    if srcHum and srcHum.RigType ~= hum.RigType then
        rigNote = " (rig berbeda: " .. srcHum.RigType.Name .. " ke " .. hum.RigType.Name .. ")"
    end

    wipeOutfit(char)
    local nCloth, nParts, nAcc, nSrcAcc, accFail = 0, 0, 0, 0, {}
    for _, c in ipairs(src:GetChildren()) do
        if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") or c:IsA("BodyColors") or c:IsA("CharacterMesh") then
            local okc, cl = lpcall(function() return c:Clone() end)
            if okc and cl then
                cl.Parent = char
                nCloth = nCloth + 1
            end
        elseif c:IsA("Accessory") or c:IsA("Hat") then
            nSrcAcc = nSrcAcc + 1
            local okc, cl = lpcall(function() return c:Clone() end)
            if okc and cl then
                local oka, why = attachAccessory(hum, char, cl)
                if oka then
                    nAcc = nAcc + 1
                else
                    lpcall(function() cl:Destroy() end)
                    table.insert(accFail, c.Name .. ": " .. tostring(why))
                end
            else
                table.insert(accFail, c.Name .. ": gagal Clone")
            end
        end
    end
    for _, sp in ipairs(src:GetChildren()) do
        if sp:IsA("BasePart") and sp.Name ~= "HumanoidRootPart" then
            local dp = char:FindFirstChild(sp.Name)
            if dp and dp:IsA("BasePart") then
                copyPartLook(sp, dp)
                nParts = nParts + 1
            end
        end
    end
    if generated then lpcall(function() src:Destroy() end) end

    if nCloth + nParts + nAcc == 0 then
        restoreStructure(target)
        return false, "tidak ada data yang cocok untuk disalin" .. rigNote
    end
    if #accFail > 0 then
        Log.add("WARN", "struktur", "Aksesori gagal dipasang: " .. table.concat(accFail, "; "))
    end
    local accNote = ""
    if nSrcAcc == 0 then accNote = " (sumber tidak punya aksesori)" end
    return true, string.format("%d pakaian/warna, %d bagian tubuh, %d dari %d aksesori%s%s", nCloth, nParts, nAcc, nSrcAcc, accNote, rigNote)
end

-- Pilih metode sesuai pengaturan: struktur, visual (model yang mengikuti), langsung, atau otomatis
function applyAvatar(target, kind, value)
    local log = {}
    local m = avatarMethod

    if m == "struct" or m == "auto" then
        stopSwap(target)
        restoreDirect(target)
        local oks, info = applyStructure(target, kind, value)
        if oks then
            if target == plr then reapplyItems() end
            return true, "struktur: " .. tostring(info)
        end
        table.insert(log, "Struktur: " .. tostring(info))
        if m == "struct" then return false, table.concat(log, " | ") end
    end

    if m == "direct" then
        stopSwap(target)
        restoreStructure(target)
        local okd, info, bad = applyDirect(target, kind, value)
        if okd then
            if target == plr then reapplyItems() end
            if bad and #bad > 0 then
                return true, "langsung, tapi sebagian belum berubah (" .. table.concat(bad, ", ") .. ")"
            end
            return true, "langsung: " .. tostring(info)
        end
        return false, "Langsung: " .. tostring(info)
    end

    -- Visual: model avatar yang mengikuti karakter (juga cadangan untuk Otomatis)
    restoreDirect(target)
    restoreStructure(target)
    local oks2, info2 = applySwap(target, kind, value)
    if oks2 then return true, "visual: " .. tostring(info2) end
    table.insert(log, "Visual: " .. tostring(info2))
    return false, table.concat(log, " | ")
end


-- Pasang ulang otomatis saat target respawn, dan bersihkan kalau pemain keluar
local function watchPlayer(p)
    table.insert(avatarConns, LogConnect(p.CharacterAdded, "L1976 CharacterAdded", function(char)
        if p == plr and alive and next(equippedItems) ~= nil then
            LogSpawn("L1978", function()
                char:WaitForChild("Humanoid", 10)
                task.wait(2)
                if alive then reapplyItems() end
            end)
        end
        local sw = swaps[p]
        local ds = directState[p]
        local ss = structState[p]
        if not alive or not (sw or ds or ss) then return end
        if not avatarAuto then
            stopSwap(p)
            directState[p] = nil
            structState[p] = nil
            return
        end
        LogSpawn("L1994", function()
            char:WaitForChild("Humanoid", 10)
            char:WaitForChild("HumanoidRootPart", 10)
            task.wait(1.2)
            local curSw = swaps[p]
            if alive and curSw then linkSwap(p, curSw) end
            local curSt = structState[p]
            if alive and curSt and curSt.kind then
                applyStructure(p, curSt.kind, curSt.value)
                if p == plr then reapplyItems() end
            end
            local curDs = directState[p]
            local hum = char:FindFirstChildOfClass("Humanoid")
            if alive and curDs and curDs.desc and hum then
                wipeOutfit(char)
                local oka = applyDescViaApi(hum, curDs.desc)
                if oka then applyBodyColors(char, curDs.desc) end
            end
        end)
    end))
end
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
table.insert(avatarConns, LogConnect(Players.PlayerAdded, "L2016 PlayerAdded", watchPlayer))
table.insert(avatarConns, LogConnect(Players.PlayerRemoving, "L2017 PlayerRemoving", function(p) stopSwap(p); directState[p] = nil; structState[p] = nil end))

-- ===== UI =====
sg = Instance.new("ScreenGui")
sg.Name = "VisualShaderUI"
sg.ResetOnSpawn = false
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
do
    local holder
    local okh = lpcall(function() holder = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not okh or not holder then holder = plr:WaitForChild("PlayerGui") end
    sg.Parent = holder
end

-- Warna & font
C_BG     = Color3.fromRGB(20, 21, 26)
C_SURF   = Color3.fromRGB(30, 31, 38)
C_SURF2  = Color3.fromRGB(43, 45, 55)
C_TRACK  = Color3.fromRGB(58, 60, 72)
local C_LINE   = Color3.fromRGB(62, 64, 78)
C_TEXT   = Color3.fromRGB(235, 236, 242)
C_MUTED  = Color3.fromRGB(145, 148, 164)
C_ACCENT = Color3.fromRGB(64, 148, 255)
C_DANGER = Color3.fromRGB(176, 62, 62)
FONT, FONT_B = Enum.Font.Gotham, Enum.Font.GothamBold

orders = setmetatable({}, {__mode = "k"})
function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then
        if o:IsA("GuiObject") then
            orders[parent] = (orders[parent] or 0) + 1
            o.LayoutOrder = orders[parent]
        end
        o.Parent = parent
    end
    return o
end
function corner(o, r) return new("UICorner", {CornerRadius = UDim.new(0, r or 6)}, o) end
function stroke(o, col) return new("UIStroke", {Color = col or C_LINE, Thickness = 1}, o) end

end
do
-- Komponen
function mkHeader(parent, text)
    return new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Text = text,
        TextColor3 = C_MUTED, TextSize = 11, Font = FONT_B,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom,
    }, parent)
end

function mkNote(parent, text)
    return new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        Text = text, TextColor3 = C_MUTED, TextSize = 11, Font = FONT, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
    }, parent)
end

function mkButton(parent, text, cb, kind)
    local col = (kind == "primary" and C_ACCENT) or (kind == "danger" and C_DANGER) or C_SURF2
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = col, Text = text,
        TextColor3 = C_TEXT, TextSize = 12, Font = FONT_B, TextWrapped = true,
    }, parent)
    corner(b, 6)
    LogConnect(b.MouseButton1Click, "Tombol: " .. tostring(text), cb)
    return b
end

function mkGrid(parent, cols)
    local g = new("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
    }, parent)
    new("UIGridLayout", {
        CellSize = UDim2.new(1 / cols, -(6 * (cols - 1)) / cols, 0, 30),
        CellPadding = UDim2.fromOffset(6, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, g)
    return g
end

function mkToggle(parent, text, init, cb)
    local row = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C_SURF2, Text = "", AutoButtonColor = false,
    }, parent)
    corner(row, 6)
    new("TextLabel", {
        Size = UDim2.new(1, -62, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
        Text = text, TextColor3 = C_TEXT, TextSize = 12, Font = FONT, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local sw = new("Frame", {
        Size = UDim2.fromOffset(34, 18), Position = UDim2.new(1, -44, 0.5, -9), BorderSizePixel = 0,
    }, row)
    corner(sw, 9)
    local knob = new("Frame", {
        Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    }, sw)
    corner(knob, 7)
    local state = init and true or false
    local function render()
        sw.BackgroundColor3 = state and C_ACCENT or C_TRACK
        knob.Position = state and UDim2.new(1, -16, 0.5, -7) or UDim2.new(0, 2, 0.5, -7)
    end
    render()
    LogConnect(row.MouseButton1Click, "Sakelar: " .. tostring(text), function()
        state = not state
        render()
        cb(state)
    end)
    return function(v) state = v and true or false; render() end
end

local function mkPage(content)
    local p = new("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = C_TRACK,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false,
    }, content)
    new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, p)
    new("UIPadding", {
        PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12),
        PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 12),
    }, p)
    return p
end

function mkBox(parent, placeholder)
    local b = new("TextBox", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C_SURF2, Text = "", PlaceholderText = placeholder,
        PlaceholderColor3 = C_MUTED, TextColor3 = C_TEXT, TextSize = 12, Font = FONT,
        ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
    corner(b, 6)
    new("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, b)
    return b
end

-- Nama tampilan slider
local DISPLAY = {
    Saturation = "Saturasi", Contrast = "Kontras", Brightness = "Kecerahan",
    ["Tint R"] = "Tint merah", ["Tint G"] = "Tint hijau", ["Tint B"] = "Tint biru",
    ["Time of Day"] = "Jam (waktu)", ["Sun Brightness"] = "Kecerahan matahari", Exposure = "Eksposur",
    ["Sun Glare"] = "Kilau matahari", ["Sun Rays"] = "Sinar matahari", ["Rays Spread"] = "Sebaran sinar",
    Bloom = "Bloom (glow)", ["Bloom Size"] = "Ukuran bloom", ["Bloom Threshold"] = "Ambang bloom",
    ["DOF Far"] = "Blur jauh", ["DOF Near"] = "Blur dekat",
    ["DOF Focus Dist"] = "Jarak fokus", ["DOF Radius"] = "Radius fokus",
    ["Fog Density"] = "Kepadatan kabut", ["Fog Haze"] = "Haze", ["Fog Offset"] = "Jarak awal kabut",
    ["Cloud Cover"] = "Cakupan awan", ["Cloud Density"] = "Kepadatan awan",
    ["Lantai Basah"] = "Intensitas lantai basah", ["Tekstur Dipertahankan"] = "Tekstur asli dipertahankan",
}

for k, v in pairs(EXTRA_DISPLAY) do DISPLAY[k] = v end

local function fmt(v)
    local a = math.abs(v)
    if a >= 100 then return string.format("%.0f", v) end
    if a >= 10 then return string.format("%.1f", v) end
    return string.format("%.2f", v)
end

-- Slider (satu handler global untuk semua slider)
swatchUpdaters = {}
local activeDrag = nil
function mkSlider(page, sl)
    local name, min, max, getv, setv = sl[1], sl[2], sl[3], sl[4], sl[5]
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1}, page)
    new("TextLabel", {
        Size = UDim2.new(0.72, 0, 0, 16), BackgroundTransparency = 1, Text = DISPLAY[name] or name,
        TextColor3 = C_TEXT, TextSize = 12, Font = FONT, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local val = new("TextLabel", {
        Size = UDim2.new(0.28, 0, 0, 16), Position = UDim2.new(0.72, 0, 0, 0), BackgroundTransparency = 1,
        TextColor3 = C_MUTED, TextSize = 12, Font = FONT, TextXAlignment = Enum.TextXAlignment.Right,
    }, row)
    local hit = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, 18),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
    }, row)
    local track = new("Frame", {
        Size = UDim2.new(1, 0, 0, 6), Position = UDim2.new(0, 0, 0.5, -3),
        BackgroundColor3 = C_TRACK, BorderSizePixel = 0,
    }, hit)
    corner(track, 3)
    local fill = new("Frame", {Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C_ACCENT, BorderSizePixel = 0}, track)
    corner(fill, 3)
    local knob = new("Frame", {
        Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    }, track)
    corner(knob, 7)

    local function draw(alpha, shown)
        alpha = math.clamp(alpha, 0, 1)
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        val.Text = fmt(shown)
    end
    local function refresh()
        local okv, cur = lpcall(getv)
        if okv and type(cur) == "number" then draw((cur - min) / (max - min), cur) end
    end
    refresh()
    table.insert(refreshers, refresh)

    local function fromInput(input)
        local alpha = math.clamp((input.Position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        local v = min + (max - min) * alpha
        setv(v)
        saved[name] = v
        draw(alpha, v)
        for _, f in ipairs(swatchUpdaters) do lpcall(f) end
    end
    LogConnect(hit.InputBegan, "L2234 InputBegan", function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            activeDrag = {input = input, page = page, fn = fromInput}
            page.ScrollingEnabled = false
            fromInput(input)
        end
    end)
end

-- Jendela utama
local vp = cam.ViewportSize
local W = math.clamp(vp.X - 24, 270, 330)
local H = math.clamp(vp.Y - 100, 250, 390)
win = new("Frame", {
    Size = UDim2.fromOffset(W, H), Position = UDim2.fromOffset(12, 54),
    BackgroundColor3 = C_BG, BorderSizePixel = 0, ClipsDescendants = true,
}, sg)
corner(win, 10)
stroke(win)

local header = new("Frame", {Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = C_SURF, BorderSizePixel = 0}, win)
local titleBar = new("Frame", {Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, Active = true}, header)
new("TextLabel", {
    Size = UDim2.new(1, -50, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1,
    Text = "Visual Shader", TextColor3 = C_TEXT, TextSize = 13, Font = FONT_B,
    TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)
local minBtn = new("TextButton", {
    Size = UDim2.fromOffset(28, 22), Position = UDim2.new(1, -36, 0, 5), BackgroundColor3 = C_SURF2,
    Text = "–", TextColor3 = C_TEXT, TextSize = 14, Font = FONT_B,
}, titleBar)
corner(minBtn, 6)

local tabRow = new("Frame", {Size = UDim2.new(1, 0, 0, 28), Position = UDim2.new(0, 0, 0, 32), BackgroundTransparency = 1}, header)
local content = new("Frame", {
    Size = UDim2.new(1, 0, 1, -84), Position = UDim2.new(0, 0, 0, 62), BackgroundTransparency = 1, ClipsDescendants = true,
}, win)
statusLbl = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 1, -22), BackgroundTransparency = 1,
    Text = "Siap", TextColor3 = Color3.fromRGB(150, 200, 255), TextSize = 11, Font = FONT,
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
}, win)

pages, tabBtns, tabBars = {}, {}, {}
function showTab(name)
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for n, b in pairs(tabBtns) do
        b.TextColor3 = (n == name) and C_TEXT or C_MUTED
        tabBars[n].Visible = (n == name)
    end
end
local TABS = {"Visual", "Cahaya", "Preset", "Skybox", "Kamera", "Avatar", "Log"}
for i, name in ipairs(TABS) do
    pages[name] = mkPage(content)
    local b = new("TextButton", {
        Size = UDim2.new(1 / #TABS, 0, 1, 0), Position = UDim2.new((i - 1) / #TABS, 0, 0, 0),
        BackgroundTransparency = 1, Text = name, TextSize = 11, Font = FONT_B, TextColor3 = C_MUTED,
    }, tabRow)
    tabBtns[name] = b
    tabBars[name] = new("Frame", {
        Size = UDim2.new(0.5, 0, 0, 2), Position = UDim2.new(0.25, 0, 1, -2),
        BackgroundColor3 = C_ACCENT, BorderSizePixel = 0, Visible = false,
    }, b)
    LogConnect(b.MouseButton1Click, "L2298 MouseButton1Click", function() showTab(name) end)
end

local collapsed = false
LogConnect(minBtn.MouseButton1Click, "L2302 MouseButton1Click", function()
    collapsed = not collapsed
    win.Size = UDim2.fromOffset(W, collapsed and 32 or H)
    tabRow.Visible, content.Visible, statusLbl.Visible = not collapsed, not collapsed, not collapsed
    header.Size = UDim2.new(1, 0, 0, collapsed and 32 or 60)
    minBtn.Text = collapsed and "+" or "–"
end)

-- Tombol buka/tutup jendela
local toggleBtn = new("TextButton", {
    Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(12, 10), BackgroundColor3 = C_SURF,
    Text = "VS", TextColor3 = C_ACCENT, TextSize = 13, Font = FONT_B,
}, sg)
corner(toggleBtn, 18)
stroke(toggleBtn)
LogConnect(toggleBtn.MouseButton1Click, "L2317 MouseButton1Click", function() win.Visible = not win.Visible end)
Log.badge = new("TextLabel", {
    Size = UDim2.fromOffset(18, 18), Position = UDim2.new(1, -10, 0, -6), BackgroundColor3 = C_DANGER,
    Text = "0", TextColor3 = Color3.new(1, 1, 1), TextSize = 10, Font = FONT_B, Visible = false, ZIndex = 5,
}, toggleBtn)
corner(Log.badge, 9)
LogConnect(UIS.InputBegan, "L2323 InputBegan", function(input, gpe)
    if alive and not gpe and input.KeyCode == Enum.KeyCode.RightShift then win.Visible = not win.Visible end
end)

-- Geser jendela lewat bilah judul + handler global slider
local winDrag = nil
LogConnect(titleBar.InputBegan, "L2329 InputBegan", function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        winDrag = {input = input, start = input.Position, pos = win.Position}
    end
end)
LogConnect(UIS.InputChanged, "L2335 InputChanged", function(input)
    if not alive then return end
    local function matches(d)
        return input == d.input
            or (input.UserInputType == Enum.UserInputType.MouseMovement
                and d.input.UserInputType == Enum.UserInputType.MouseButton1)
    end
    if activeDrag and matches(activeDrag) then activeDrag.fn(input) end
    if winDrag and matches(winDrag) then
        local d = input.Position - winDrag.start
        win.Position = UDim2.new(winDrag.pos.X.Scale, winDrag.pos.X.Offset + d.X,
                                 winDrag.pos.Y.Scale, winDrag.pos.Y.Offset + d.Y)
    end
end)
LogConnect(UIS.InputEnded, "L2349 InputEnded", function(input)
    local function ends(d)
        return input == d.input
            or (input.UserInputType == Enum.UserInputType.MouseButton1
                and d.input.UserInputType == Enum.UserInputType.MouseButton1)
    end
    if activeDrag and ends(activeDrag) then
        activeDrag.page.ScrollingEnabled = true
        activeDrag = nil
    end
    if winDrag and ends(winDrag) then winDrag = nil end
end)

-- ===== Tab Visual =====
local vpage = pages["Visual"]
local SECTIONS = {
    {"Warna", {"Saturation", "Contrast", "Brightness", "Tint R", "Tint G", "Tint B"}},
    {"Matahari dan cahaya", {"Time of Day", "Sun Brightness", "Exposure", "Sun Glare", "Sun Rays",
                             "Rays Spread", "Bloom", "Bloom Size", "Bloom Threshold"}},
    {"Fokus (DOF)", {"DOF Far", "DOF Near", "DOF Focus Dist", "DOF Radius"}, function(p)
        local g = mkGrid(p, 2)
        mkButton(g, "Tes blur maksimal", function()
            setDOF(1, 1, 0, 0)
            refreshAll()
            setStatus("DOF diatur ke blur maksimal")
        end)
        mkButton(g, "Reset DOF", function()
            setDOF(DOF_DEF.far, DOF_DEF.near, DOF_DEF.focus, DOF_DEF.radius)
            refreshAll()
        end)
        mkToggle(p, "Kunci DOF (lawan reset dari game)", dofLock, function(v) dofLock = v end)
        mkToggle(p, "Pasang DOF di Camera", dofParentMode == "Camera", function(v)
            dofParentMode = v and "Camera" or "Lighting"
            dof.Parent = dofTarget()
            setDOF(dofVals.far, dofVals.near, dofVals.focus, dofVals.radius)
        end)
    end},
    {"Kabut dan awan", {"Fog Density", "Fog Haze", "Fog Offset", "Cloud Cover", "Cloud Density"}},
    {"Lantai basah", {"Lantai Basah", "Tekstur Dipertahankan"}, function(p)
        mkToggle(p, "Material kilap", wetMat, function(v) wetMat = v; needUpdate = true end)
        mkToggle(p, "Semua part (bukan hanya lantai)", wetAll, function(v) wetAll = v; needRescan = true end)
        mkNote(p, "Tekstur asli: 100% = garis/tekstur part tidak diubah, makin kecil makin pudar sehingga pantulan makin terlihat. Kalau garis berasal dari material part (bukan objek Texture), matikan Material kilap.")
        mkButton(p, "Pulihkan lantai sekarang", function()
            setWet(0)
            saved["Lantai Basah"] = nil
            needRescan = true
            refreshAll()
            setStatus("Lantai dipulihkan")
        end)
    end},
}
for _, sec in ipairs(SECTIONS) do
    mkHeader(vpage, sec[1])
    for _, nm in ipairs(sec[2]) do
        if byName[nm] then mkSlider(vpage, byName[nm]) end
    end
    if sec[3] then sec[3](vpage) end
end
mkHeader(vpage, "Lainnya")
mkButton(vpage, "Reset semua ke awal", resetAll, "danger")

end
do
-- ===== Tab Cahaya =====
local cpage = pages["Cahaya"]
local function mkColorGroup(page, title, prefix, getColor)
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1}, page)
    new("TextLabel", {
        Size = UDim2.new(1, -34, 1, 0), BackgroundTransparency = 1, Text = title, TextColor3 = C_TEXT,
        TextSize = 12, Font = FONT_B, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local sw = new("Frame", {Size = UDim2.fromOffset(24, 18), Position = UDim2.new(1, -26, 0.5, -9), BorderSizePixel = 0}, row)
    corner(sw, 4)
    stroke(sw)
    local function upd()
        local okc, c = lpcall(getColor)
        if okc and typeof(c) == "Color3" then sw.BackgroundColor3 = c end
    end
    upd()
    table.insert(swatchUpdaters, upd)
    table.insert(refreshers, upd)
    for _, ch in ipairs({"R", "G", "B"}) do
        mkSlider(page, byName[prefix .. " " .. ch])
    end
end
local function mkSliders(page, names)
    for _, nm in ipairs(names) do
        if byName[nm] then mkSlider(page, byName[nm]) end
    end
end

mkHeader(cpage, "Cahaya dan bayangan")
mkColorGroup(cpage, "Ambient (area teduh dan bayangan)", "Ambient", function() return Lighting.Ambient end)
mkColorGroup(cpage, "Outdoor ambient (area luar ruangan)", "Outdoor", function() return Lighting.OutdoorAmbient end)
mkColorGroup(cpage, "Warna cahaya matahari", "Shift Atas", function() return Lighting.ColorShift_Top end)
mkColorGroup(cpage, "Warna cahaya pantulan", "Shift Bawah", function() return Lighting.ColorShift_Bottom end)
mkSliders(cpage, {"Env Diffuse", "Env Specular", "Shadow Softness", "Latitude"})
mkToggle(cpage, "Bayangan global", Lighting.GlobalShadows, function(v)
    shadowsOverride = v
    Lighting.GlobalShadows = v
end)
mkNote(cpage, "Cahaya lingkungan, pantulan, dan kelembutan bayangan paling terasa kalau game memakai pencahayaan Future.")

mkHeader(cpage, "Atmosfer")
mkColorGroup(cpage, "Warna atmosfer", "Warna Atmosfer", function() return atm.Color end)
mkColorGroup(cpage, "Warna horizon (decay)", "Decay", function() return atm.Decay end)

mkHeader(cpage, "Kabut klasik")
mkColorGroup(cpage, "Warna kabut", "Fog Warna", function() return Lighting.FogColor end)
mkSliders(cpage, {"Fog Start", "Fog End"})
mkNote(cpage, "Kabut klasik baru terlihat kalau Kepadatan kabut (tab Visual) bernilai 0.")

mkHeader(cpage, "Efek layar")
mkSliders(cpage, {"Blur Size", "FOV"})

mkHeader(cpage, "Awan")
mkColorGroup(cpage, "Warna awan", "Warna Awan", function() return clouds.Color end)

mkHeader(cpage, "Air (Terrain)")
mkSliders(cpage, {"Air Reflectance", "Air Transparency", "Air Wave Size", "Air Wave Speed"})
mkColorGroup(cpage, "Warna air", "Warna Air", function() return workspace.Terrain.WaterColor end)

mkHeader(cpage, "Lainnya")
mkButton(cpage, "Reset semua ke awal", resetAll, "danger")

-- ===== Tab Preset =====
local ppage = pages["Preset"]
mkHeader(ppage, "Preset")
local pg = mkGrid(ppage, 2)
for _, pr in ipairs(PRESETS) do
    mkButton(pg, pr.name, function() applyPreset(pr) end)
end
mkButton(ppage, "Reset semua ke awal", resetAll, "danger")

-- ===== Tab Skybox =====
local spage = pages["Skybox"]
mkHeader(spage, "Skybox tetap (pasti jalan)")
local pgrid = mkGrid(spage, 2)
for _, pk in ipairs(SKY_PACKS) do
    mkButton(pgrid, pk.name, function() applySkyPack(pk) end)
end
mkHeader(spage, "Dari Creator Store (tergantung executor)")
local sgrid = mkGrid(spage, 2)
for _, sb in ipairs(SKYBOXES) do
    mkButton(sgrid, sb[1], function() applySkyId(sb[2], sb[1]) end)
end
mkToggle(spage, "Ikut pasang efek bawaan skybox", skyFxOn, function(v) skyFxOn = v end)
mkNote(spage, "Kalau aset skybox juga berisi pengaturan matahari, bulan, bintang, Bloom, ColorCorrection, SunRays, Atmosphere, awan, atau DOF, semuanya ikut dipasang otomatis dan slider ikut bergeser. Matikan sakelar ini kalau hanya mau langitnya.")
local sgrid2 = mkGrid(spage, 2)
mkButton(sgrid2, "Tes semua skybox", testAllSkies)
mkButton(sgrid2, "Hapus skybox", function()
    skyFacesCfg, skyExtra, skyStars = nil, nil, nil
    refreshSky()
    setStatus("Skybox dikembalikan")
end)
logLbl = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C_SURF,
    Text = "", TextColor3 = C_MUTED, TextSize = 11, Font = FONT, TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Visible = false,
}, spage)
corner(logLbl, 6)
new("UIPadding", {
    PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
}, logLbl)

mkHeader(spage, "Pengaturan langit")
for _, entry in ipairs(SKY_SLIDERS) do mkSlider(spage, entry) end
mkToggle(spage, "Tampilkan matahari dan bulan", skyGet("CelestialBodiesShown", true), function(v)
    setSkyExtra("CelestialBodiesShown", v)
end)

mkHeader(spage, "Skybox kustom (6 sisi)")
mkNote(spage, "Isi satu kotak untuk satu sisi. Urutannya sama seperti di Properties Studio: SkyboxBk, SkyboxDn, SkyboxFt, SkyboxLf, SkyboxRt, SkyboxUp. Kamu juga bisa menempel 6 ID sekaligus (dipisah spasi atau koma) di kotak mana saja, nanti terbagi ke 6 kotak sesuai urutan.")

local FACE_UI = {
    {"1. Belakang (Bk)", "Bk"},
    {"2. Bawah (Dn)", "Dn"},
    {"3. Depan (Ft)", "Ft"},
    {"4. Kiri (Lf)", "Lf"},
    {"5. Kanan (Rt)", "Rt"},
    {"6. Atas (Up)", "Up"},
}
local faceBoxes = {}

local function firstId(text)
    return string.match(text or "", "%d+")
end

local function mkField(parent, labelText, placeholder)
    local row = new("Frame", {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1}, parent)
    local lbl = new("TextLabel", {
        Size = UDim2.new(0.42, 0, 1, 0), BackgroundTransparency = 1, Text = labelText,
        TextColor3 = C_MUTED, TextSize = 12, Font = FONT, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local box = new("TextBox", {
        Size = UDim2.new(0.58, -6, 1, 0), Position = UDim2.new(0.42, 6, 0, 0), BackgroundColor3 = C_SURF2,
        Text = "", PlaceholderText = placeholder, PlaceholderColor3 = C_MUTED, TextColor3 = C_TEXT,
        TextSize = 12, Font = FONT, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    corner(box, 6)
    new("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)}, box)
    LogConnect(box:GetPropertyChangedSignal("Text"), "L2550 Text/Visible berubah", function()
        lbl.TextColor3 = firstId(box.Text) and C_ACCENT or C_MUTED
    end)
    return box
end

for i, f in ipairs(FACE_UI) do
    local box = mkField(spage, f[1], "asset ID")
    faceBoxes[i] = box
    LogConnect(box.FocusLost, "L2559 FocusLost", function()
        local nums = {}
        for n in string.gmatch(box.Text, "%d+") do table.insert(nums, n) end
        if #nums == 6 then
            for k = 1, 6 do faceBoxes[k].Text = nums[k] end
        elseif #nums >= 1 then
            box.Text = nums[1]
        end
    end)
end

mkHeader(spage, "Matahari dan bulan (opsional)")
local sunBox = mkField(spage, "Matahari", "asset ID")
local moonBox = mkField(spage, "Bulan", "asset ID")

local cgrid = mkGrid(spage, 2)
mkButton(cgrid, "Pasang kustom", function()
    local ids, missing = {}, {}
    for i, f in ipairs(FACE_UI) do
        local id = firstId(faceBoxes[i].Text)
        if id then ids[i] = "rbxassetid://" .. id else table.insert(missing, f[2]) end
    end
    local extra = {}
    local sunId, moonId = firstId(sunBox.Text), firstId(moonBox.Text)
    if sunId then extra.SunTextureId = "rbxassetid://" .. sunId end
    if moonId then extra.MoonTextureId = "rbxassetid://" .. moonId end

    if #missing > 0 and #missing < 6 then
        setStatus("Sisi belum diisi: " .. table.concat(missing, ", "))
        return
    end
    skyFacesCfg = (#missing == 0) and ids or nil
    skyExtra = next(extra) and extra or nil
    if skyFacesCfg == nil and skyExtra == nil then
        setStatus("Semua kotak masih kosong")
        return
    end
    refreshSky()
    setStatus("Skybox kustom dipasang")
end, "primary")
mkButton(cgrid, "Kosongkan kotak", function()
    for _, b in ipairs(faceBoxes) do b.Text = "" end
    sunBox.Text, moonBox.Text = "", ""
end)

-- ===== Tab Kamera =====
local kpage = pages["Kamera"]
local fcSet
mkHeader(kpage, "Freecam")
fcSet = mkToggle(kpage, "Aktifkan freecam", false, function(v) setFreecam(v) end)
mkHeader(kpage, "Kecepatan freecam")
mkSlider(kpage, {"Kecepatan Kamera", 0.02, 3, function() return camSpeed end, function(v) camSpeed = v end})
local spGrid = mkGrid(kpage, 5)
for _, sp in ipairs({0.1, 0.25, 0.5, 1, 2}) do
    mkButton(spGrid, sp .. "x", function()
        camSpeed = sp
        refreshAll()
    end)
end
mkNote(kpage, "PC: WASD untuk gerak, E/Q naik-turun, Shift ngebut, klik kanan + geser mouse untuk menengok.\nHP: joystick untuk gerak, geser jari di sisi kanan layar untuk menengok, tombol bulat di kanan untuk naik-turun.")

-- Kontrol layar untuk freecam
local function mkFloat(text, y)
    local b = new("TextButton", {
        Size = UDim2.fromOffset(46, 46), Position = UDim2.new(1, -62, 0.5, y), BackgroundColor3 = C_SURF,
        Text = text, TextColor3 = C_TEXT, TextSize = 18, Font = FONT_B, AutoButtonColor = false, Visible = false,
    }, sg)
    corner(b, 23)
    stroke(b)
    return b
end
local upBtn, dnBtn = mkFloat("▲", -52), mkFloat("▼", 6)
local function isPress(i)
    return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end
LogConnect(upBtn.InputBegan, "L2634 InputBegan", function(i) if isPress(i) then up = true end end)
LogConnect(upBtn.InputEnded, "L2635 InputEnded", function() up = false end)
LogConnect(dnBtn.InputBegan, "L2636 InputBegan", function(i) if isPress(i) then down = true end end)
LogConnect(dnBtn.InputEnded, "L2637 InputEnded", function() down = false end)

local pad = new("Frame", {
    Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.new(0.5, 0, 0, 0), BackgroundTransparency = 1,
    Active = true, ZIndex = 0, Visible = false,
}, sg)
LogConnect(pad.InputBegan, "L2643 InputBegan", function(input)
    if input.UserInputType == Enum.UserInputType.Touch and not lookInput then lookInput = input end
end)

onFreecamUI = function(on)
    upBtn.Visible, dnBtn.Visible, pad.Visible = on, on, on
    if fcSet then fcSet(on) end
end

-- ===== Tab Avatar =====
local avatarPage = pages["Avatar"]
local function mkGroup()
    local f = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, avatarPage)
    new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, f)
    return f
end
local subGrid = mkGrid(avatarPage, 3)
mainGroup, catGroup, itemGroup = mkGroup(), mkGroup(), mkGroup()
local subBtns = {}
function showSub(name)
    mainGroup.Visible = (name == "main")
    catGroup.Visible = (name == "cat")
    itemGroup.Visible = (name == "item")
    for k, b in pairs(subBtns) do
        b.BackgroundColor3 = (k == name) and C_ACCENT or C_SURF2
    end
end
subBtns.main = mkButton(subGrid, "Avatar", function() showSub("main") end)
subBtns.cat = mkButton(subGrid, "Katalog", function() showSub("cat") end)
subBtns.item = mkButton(subGrid, "Item", function() showSub("item") end)
apage = mainGroup
-- diisi di bawah, dipakai juga oleh Katalog
selectedTarget = plr
selectedSource = nil
srcMode = "user"


function setAvatarLog(t)
    if avatarLogLbl then
        avatarLogLbl.Text = t
        avatarLogLbl.Visible = (t ~= "")
    end
end

function mkPlayerList(parent, getSel, setSel)
    local frame = new("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
    }, parent)
    new("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, frame)
    local function refresh()
        if not alive then return end
        lpcall(function()
            for _, c in ipairs(frame:GetChildren()) do
                if c:IsA("TextButton") then c:Destroy() end
            end
            orders[frame] = 0
            local sel = getSel()
            if sel and not sel.Parent then
                sel = nil
                setSel(nil)
            end
            for _, p in ipairs(Players:GetPlayers()) do
                local label = (p == plr) and (p.Name .. " (kamu)") or (p.DisplayName .. " (@" .. p.Name .. ")")
                local b = new("TextButton", {
                    Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = (p == sel) and C_ACCENT or C_SURF2,
                    Text = label, TextColor3 = C_TEXT, TextSize = 12, Font = FONT,
                    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
                }, frame)
                corner(b, 6)
                new("UIPadding", {PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10)}, b)
                LogConnect(b.MouseButton1Click, "L2713 MouseButton1Click", function()
                    setSel(p)
                    refresh()
                end)
            end
        end)
    end
    refresh()
    table.insert(avatarConns, LogConnect(Players.PlayerAdded, "L2721 PlayerAdded", function() LogDefer("L2721", refresh) end))
    table.insert(avatarConns, LogConnect(Players.PlayerRemoving, "L2722 PlayerRemoving", function() LogDefer("L2722", refresh) end))
    return frame
end

mkHeader(apage, "Sumber avatar")
local modeGrid = mkGrid(apage, 2)
local modeBtns = {}

function renderMode()
    for k, b in pairs(modeBtns) do
        b.BackgroundColor3 = (k == srcMode) and C_ACCENT or C_SURF2
    end
    if userGroup then userGroup.Visible = (srcMode == "user") end
    if playerGroup then playerGroup.Visible = (srcMode == "player") end
end
modeBtns.user = mkButton(modeGrid, "Username / ID", function() srcMode = "user"; renderMode() end)
modeBtns.player = mkButton(modeGrid, "Pemain di server", function() srcMode = "player"; renderMode() end)

end
do
-- Mode 1: akun mana pun di Roblox
userGroup = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, apage)
new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, userGroup)
local srcBox = mkBox(userGroup, "Username, User ID, atau link profil")
mkNote(userGroup, "Akun sumber tidak harus ada di server ini dan tidak perlu join dulu.")
local checkSource
mkButton(userGroup, "Cek akun", function() if checkSource then checkSource() end end)
local previewRow = new("Frame", {Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = C_SURF, Visible = false}, userGroup)
corner(previewRow, 8)
local previewImg = new("ImageLabel", {
    Size = UDim2.fromOffset(44, 44), Position = UDim2.new(0, 6, 0.5, -22),
    BackgroundColor3 = C_SURF2, BorderSizePixel = 0, Image = "",
}, previewRow)
corner(previewImg, 8)
local previewTxt = new("TextLabel", {
    Size = UDim2.new(1, -62, 1, 0), Position = UDim2.new(0, 58, 0, 0), BackgroundTransparency = 1,
    Text = "", TextColor3 = C_TEXT, TextSize = 12, Font = FONT, TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
}, previewRow)
checkSource = function()
    LogSpawn("L2762", function()
        local userId, err = resolveUserId(srcBox.Text)
        if not userId then
            previewRow.Visible = false
            setStatus(err)
            return
        end
        setStatus("Memeriksa akun...")
        local okn, name = lpcall(function() return Players:GetNameFromUserIdAsync(userId) end)
        local okt, img = lpcall(function()
            return (Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size100x100))
        end)
        previewImg.Image = (okt and img) or ""
        previewTxt.Text = (okn and ("@" .. name) or "Nama tidak diketahui") .. "\nUser ID " .. userId
        previewRow.Visible = true
        setStatus(okn and ("Akun ditemukan: " .. name) or "Akun belum bisa dipastikan")
    end)
end

-- Mode 2: salin persis dari pemain yang ada di server
playerGroup = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, apage)
new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, playerGroup)
mkNote(playerGroup, "Avatar disalin persis dari karakter pemain yang kamu pilih. Cara ini paling pasti berhasil.")
mkPlayerList(playerGroup, function() return selectedSource end, function(p) selectedSource = p end)
renderMode()

mkHeader(apage, "Dipakai oleh (target di server ini)")
mkPlayerList(apage, function() return selectedTarget end, function(p) selectedTarget = p end)

mkHeader(apage, "Metode")
local methodGrid = mkGrid(apage, 4)
local methodBtns = {}
local function renderMethod()
    for k, b in pairs(methodBtns) do
        b.BackgroundColor3 = (k == avatarMethod) and C_ACCENT or C_SURF2
    end
end
methodBtns.struct = mkButton(methodGrid, "Struktur", function() avatarMethod = "struct"; renderMethod() end)
methodBtns.clone = mkButton(methodGrid, "Visual", function() avatarMethod = "clone"; renderMethod() end)
methodBtns.direct = mkButton(methodGrid, "Langsung", function() avatarMethod = "direct"; renderMethod() end)
methodBtns.auto = mkButton(methodGrid, "Otomatis", function() avatarMethod = "auto"; renderMethod() end)
renderMethod()
mkNote(apage, "Struktur (disarankan untuk R6): membaca data bagian avatar sumber (pakaian, warna, mesh, tekstur, wajah, aksesori) lalu mengubah karakter kamu sendiri. Visual: model avatar utuh yang mengikuti karakter. Langsung: ApplyDescription. Otomatis: Struktur dulu, kalau gagal pakai Visual.")

mkHeader(apage, "Aksi")
local ag = mkGrid(apage, 2)
doApply = function()
    LogSpawn("L2809", function()
        local target = selectedTarget
        if not (target and target.Parent) then
            setStatus("Pilih target dulu")
            return
        end
        local kind, value
        if srcMode == "player" then
            if not (selectedSource and selectedSource.Parent) then
                setStatus("Pilih pemain sumber dulu")
                return
            end
            if selectedSource == target then
                setStatus("Sumber dan target adalah pemain yang sama")
                return
            end
            kind, value = "player", selectedSource
        else
            local userId, err = resolveUserId(srcBox.Text)
            if not userId then
                setStatus(err)
                return
            end
            if target.UserId == userId then
                setStatus("Sumber dan target adalah akun yang sama")
                setAvatarLog("Sumber avatar sama dengan akun target, jadi tidak ada yang berubah. Isi username lain.")
                return
            end
            kind, value = "user", userId
        end
        setStatus("Membuat avatar...")
        setAvatarLog("")
        local okk, info = applyAvatar(target, kind, value)
        if okk then
            setStatus("Avatar " .. tostring(info) .. " dipasang ke " .. target.Name)
        else
            setStatus("Gagal membuat avatar, lihat detail di bawah")
            setAvatarLog(tostring(info))
        end
    end)
end
mkButton(ag, "Terapkan", function() doApply() end, "primary")
mkButton(ag, "Kembalikan", function()
    local target = selectedTarget
    if not target then return end
    local had1 = stopSwap(target)
    local had2 = restoreDirect(target)
    if had1 or had2 then
        setStatus("Tampilan " .. target.Name .. " dikembalikan")
    else
        setStatus("Belum ada avatar yang diterapkan ke " .. target.Name)
    end
end, "danger")
mkButton(apage, "Pindai data avatar sumber (hasil di tab Log)", function()
    LogSpawn("pindai", function()
        local kind, value
        if srcMode == "player" then
            if not (selectedSource and selectedSource.Parent) then
                setStatus("Pilih pemain sumber dulu")
                return
            end
            kind, value = "player", selectedSource
        else
            local userId, err = resolveUserId(srcBox.Text)
            if not userId then
                setStatus(err)
                return
            end
            kind, value = "user", userId
        end
        setStatus("Memindai data avatar...")
        local lines, label = scanAvatar(kind, value)
        if not lines then
            setStatus("Gagal memindai: " .. tostring(label))
            return
        end
        Log.add("INFO", "pindai", "Data avatar " .. tostring(label) .. ":\n" .. table.concat(lines, "\n"))
        setStatus("Pindai selesai: " .. #lines .. " baris, lihat tab Log")
        showTab("Log")
    end)
end)
mkToggle(apage, "Pasang ulang saat respawn", avatarAuto, function(v) avatarAuto = v end)
mkNote(apage, "Hanya terlihat di layarmu. Pemain lain tetap melihat avatar aslinya. Avatar baru mengikuti posisi dan gerakan karakter target.")
avatarLogLbl = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C_SURF,
    Text = "", TextColor3 = C_MUTED, TextSize = 11, Font = FONT, TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Visible = false,
}, apage)
corner(avatarLogLbl, 6)
new("UIPadding", {
    PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
}, avatarLogLbl)

-- ===== Sub-tab Katalog =====
local HttpService = game:GetService("HttpService")
local CATALOG_FILE = "VisualShader_Katalog.json"
local catalog = {
    {cat = "Boys", name = "Boys 1", id = 9101259798},
    {cat = "Boys", name = "Boys 2", id = 682355868},
    {cat = "Boys", name = "Boys 3", id = 10032275675},
    {cat = "Girls", name = "Girls 1", id = 9181935703},
    {cat = "Girls", name = "Girls 2", id = 7843828496},
    {cat = "Girls", name = "Girls 3", id = 9539528004},
}
local catCurrent = "Boys"
local selectedEntry = nil

-- Simpanan katalog disimpan ke file kalau executor mendukung writefile
local function saveCatalog()
    local list = {}
    for _, e in ipairs(catalog) do
        if e.cat == "Simpanan" then table.insert(list, {name = e.name, id = e.id}) end
    end
    lpcall(function() writefile(CATALOG_FILE, HttpService:JSONEncode(list)) end)
end
lpcall(function()
    if isfile and readfile and isfile(CATALOG_FILE) then
        for _, e in ipairs(HttpService:JSONDecode(readfile(CATALOG_FILE))) do
            if type(e.id) == "number" then
                table.insert(catalog, {cat = "Simpanan", name = tostring(e.name), id = e.id})
            end
        end
    end
end)

mkHeader(catGroup, "Pratinjau 3D")
local previewVp = new("ViewportFrame", {Size = UDim2.new(1, 0, 0, 150), BackgroundColor3 = C_SURF, BorderSizePixel = 0}, catGroup)
corner(previewVp, 8)
local vpCam = Instance.new("Camera")
vpCam.Parent = previewVp
previewVp.CurrentCamera = vpCam
local vpWorld = Instance.new("WorldModel")
vpWorld.Parent = previewVp
local previewConn, previewToken = nil, 0

function clearPreview()
    if previewConn then
        previewConn:Disconnect()
        previewConn = nil
    end
    vpWorld:ClearAllChildren()
end

local function loadPreview(userId)
    clearPreview()
    previewToken = previewToken + 1
    local token = previewToken
    setStatus("Memuat pratinjau...")
    LogSpawn("L2957", function()
        local okk, model = lpcall(function() return Players:CreateHumanoidModelFromUserId(userId) end)
        if token ~= previewToken then
            if okk and model then lpcall(function() model:Destroy() end) end
            return
        end
        if not okk or not model then
            setStatus("Pratinjau gagal: " .. short(model))
            return
        end
        model.Parent = vpWorld
        local hrp = model:FindFirstChild("HumanoidRootPart")
        if not hrp then
            setStatus("Pratinjau gagal: model tanpa HumanoidRootPart")
            return
        end
        hrp.Anchored = true
        local size = model:GetExtentsSize()
        local dist = math.max(size.X, size.Y, size.Z) * 1.3
        vpCam.CFrame = CFrame.new(Vector3.new(0, size.Y / 2.5, dist), Vector3.new(0, size.Y / 2.5, 0))
        local angle = 0
        previewConn = LogConnect(RS.RenderStepped, "L2978 RenderStepped", function(dt)
            if not alive or not model.Parent or not hrp.Parent then
                if previewConn then previewConn:Disconnect(); previewConn = nil end
                return
            end
            if not (catGroup.Visible and win.Visible) then return end -- hemat tenaga saat tidak terlihat
            angle = angle + dt * 40
            hrp.CFrame = CFrame.Angles(0, math.rad(angle), 0)
        end)
        setStatus("Pratinjau dimuat")
    end)
end

mkHeader(catGroup, "Katalog avatar")
local catGrid = mkGrid(catGroup, 3)
local catBtns = {}
local cardFrame = new("Frame", {Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1}, catGroup)
new("UIGridLayout", {
    CellSize = UDim2.new(0.25, -6, 0, 90), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder,
}, cardFrame)

local selectEntry
local function renderCatalog()
    for k, b in pairs(catBtns) do
        b.BackgroundColor3 = (k == catCurrent) and C_ACCENT or C_SURF2
    end
    for _, c in ipairs(cardFrame:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    orders[cardFrame] = 0
    for _, e in ipairs(catalog) do
        if e.cat == catCurrent then
            local card = new("TextButton", {
                BackgroundColor3 = (e == selectedEntry) and C_ACCENT or C_SURF2, Text = "", AutoButtonColor = false,
            }, cardFrame)
            corner(card, 8)
            local img = new("ImageLabel", {
                Size = UDim2.new(1, -8, 0, 58), Position = UDim2.new(0, 4, 0, 4), BackgroundColor3 = C_TRACK,
                BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop, Image = "",
            }, card)
            corner(img, 6)
            new("TextLabel", {
                Size = UDim2.new(1, -6, 0, 24), Position = UDim2.new(0, 3, 0, 64), BackgroundTransparency = 1,
                Text = e.name, TextColor3 = C_TEXT, TextSize = 10, Font = FONT, TextWrapped = true,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, card)
            LogSpawn("L3024", function()
                local okt, tex = lpcall(function()
                    return (Players:GetUserThumbnailAsync(e.id, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100))
                end)
                if okt and tex and img.Parent then img.Image = tex end
            end)
            LogConnect(card.MouseButton1Click, "L3030 MouseButton1Click", function() selectEntry(e) end)
        end
    end
end

selectEntry = function(e)
    selectedEntry = e
    srcMode = "user"
    srcBox.Text = tostring(e.id)
    renderMode()
    renderCatalog()
    loadPreview(e.id)
    setStatus("Dipilih: " .. e.name)
end

for _, name in ipairs({"Boys", "Girls", "Simpanan"}) do
    catBtns[name] = mkButton(catGrid, name, function()
        catCurrent = name
        renderCatalog()
    end)
end
renderCatalog()

local catActions = mkGrid(catGroup, 2)
mkButton(catActions, "Terapkan avatar ini", function()
    if not selectedEntry then
        setStatus("Pilih avatar dari katalog dulu")
        return
    end
    doApply()
end, "primary")
mkButton(catActions, "Simpan dari kotak", function()
    LogSpawn("L3062", function()
        local userId, err = resolveUserId(srcBox.Text)
        if not userId then
            setStatus(err)
            return
        end
        local okn, name = lpcall(function() return Players:GetNameFromUserIdAsync(userId) end)
        table.insert(catalog, {cat = "Simpanan", name = okn and name or tostring(userId), id = userId})
        saveCatalog()
        catCurrent = "Simpanan"
        renderCatalog()
        setStatus("Disimpan ke katalog: " .. (okn and name or tostring(userId)))
    end)
end)
mkButton(catGroup, "Hapus pilihan dari Simpanan", function()
    if selectedEntry and selectedEntry.cat == "Simpanan" then
        for i, e in ipairs(catalog) do
            if e == selectedEntry then
                table.remove(catalog, i)
                break
            end
        end
        selectedEntry = nil
        saveCatalog()
        renderCatalog()
        setStatus("Dihapus dari katalog")
    else
        setStatus("Pilih entri di kategori Simpanan dulu")
    end
end, "danger")
mkNote(catGroup, "Pilih kartu untuk melihat pratinjau 3D, lalu tekan Terapkan avatar ini. Target dan metode diatur di sub-tab Avatar.")

-- ===== Sub-tab Item =====
local ITEMS = {
    {name = "Crown 8 Bit", id = 10159600649},
    {name = "8-Bit Extra Life", id = 10159606132},
    {name = "8-Bit HP Bar", id = 10159610478},
    {name = "8-Bit Roblox Coin", id = 10159622004},
    {name = "8-Bit Tabby Cat", id = 10159617728},
}
mkHeader(itemGroup, "Item (aksesori)")
mkNote(itemGroup, "Hanya untuk karakter kamu sendiri dan hanya terlihat di layarmu. Item dimuat dari asset ID, jadi butuh executor yang mendukung GetObjects.")
local itemGrid = mkGrid(itemGroup, 2)
local itemBtns = {}
local function renderItems()
    for id, b in pairs(itemBtns) do
        b.BackgroundColor3 = equippedItems[id] and Color3.fromRGB(60, 160, 100) or C_SURF2
    end
end
for _, it in ipairs(ITEMS) do
    itemBtns[it.id] = mkButton(itemGrid, it.name, function()
        LogSpawn("L3113", function()
            if equippedItems[it.id] then
                removeItem(it.id)
                setStatus("Dilepas: " .. it.name)
            else
                setStatus("Memuat " .. it.name .. "...")
                local okk, err = addItem(it.id)
                setStatus(okk and ("Dipasang: " .. it.name) or ("Gagal: " .. tostring(err)))
            end
            renderItems()
        end)
    end)
end
renderItems()

mkHeader(itemGroup, "Asset ID kustom")
local itemBox = mkBox(itemGroup, "Asset ID aksesori")
local itemActions = mkGrid(itemGroup, 2)
mkButton(itemActions, "Tambah", function()
    LogSpawn("L3132", function()
        local idText = string.match(itemBox.Text or "", "%d+")
        if not idText then
            setStatus("Isi asset ID dulu")
            return
        end
        setStatus("Memuat item...")
        local okk, err = addItem(tonumber(idText))
        setStatus(okk and "Item dipasang" or ("Gagal: " .. tostring(err)))
        renderItems()
    end)
end, "primary")
mkButton(itemActions, "Lepas semua", function()
    for id in pairs(equippedItems) do removeItem(id) end
    renderItems()
    setStatus("Semua item dilepas")
end, "danger")

-- ===== Tab Log =====
local lpage = pages["Log"]
local logFilter = "all"
local autoOpenLog = false
local logBox, logHead

local function fmtTime(t)
    return string.format("%02d:%04.1f", math.floor(t / 60), t % 60)
end

local function buildLogText(full)
    local allowAll = {INFO = true, WARN = true, ERROR = true}
    local allowWarn = {WARN = true, ERROR = true}
    local allowErr = {ERROR = true}
    local allow = full and allowAll or ((logFilter == "error" and allowErr) or (logFilter == "warn" and allowWarn) or allowAll)
    local list = {}
    for _, e in ipairs(Log.entries) do
        if allow[e.level] then table.insert(list, e) end
    end
    local first = full and 1 or math.max(1, #list - 120)
    local out = {}
    for i = first, #list do
        local e = list[i]
        table.insert(out, string.format("[%s] %s %s%s: %s", fmtTime(e.t), e.level, e.src,
            (e.count > 1) and (" x" .. e.count) or "", e.msg))
    end
    if #out == 0 then return "(log kosong)" end
    return table.concat(out, "\n")
end

local function countKinds()
    local n = {INFO = 0, WARN = 0, ERROR = 0}
    for _, e in ipairs(Log.entries) do n[e.level] = (n[e.level] or 0) + 1 end
    return n
end

local function updateBadge()
    local n = countKinds().ERROR
    if Log.badge then
        Log.badge.Visible = n > 0
        Log.badge.Text = tostring(math.min(n, 99))
    end
end

local function refreshLog()
    if not (logBox and lpage.Visible) then return end
    if logBox:IsFocused() then return end
    logBox.Text = buildLogText(false)
    local n = countKinds()
    logHead.Text = string.format("Error: %d | Peringatan: %d | Info: %d (jenis pesan, bukan jumlah kejadian)", n.ERROR, n.WARN, n.INFO)
end

Log.header = "Visual Shader log | " .. Log.envInfo()
Log.onAdd = function(level)
    if level == "ERROR" then
        updateBadge()
        if autoOpenLog then
            win.Visible = true
            showTab("Log")
        end
    end
end

mkHeader(lpage, "Log kesalahan")
logHead = mkNote(lpage, "")
local lf = mkGrid(lpage, 3)
local filterBtns = {}
local function renderFilter()
    for k, b in pairs(filterBtns) do
        b.BackgroundColor3 = (k == logFilter) and C_ACCENT or C_SURF2
    end
    Log.dirty = true
    refreshLog()
end
filterBtns.all = mkButton(lf, "Semua", function() logFilter = "all"; renderFilter() end)
filterBtns.warn = mkButton(lf, "Peringatan+", function() logFilter = "warn"; renderFilter() end)
filterBtns.error = mkButton(lf, "Error", function() logFilter = "error"; renderFilter() end)

local function fullLogText()
    return Log.header .. "\n" .. buildLogText(true)
end

local la = mkGrid(lpage, 2)
mkButton(la, "Salin log", function()
    local clip = setclipboard or toclipboard
    if clip then
        local okc, err = rawpcall(clip, fullLogText())
        setStatus(okc and "Log disalin ke clipboard" or ("Gagal menyalin: " .. tostring(err)))
    else
        setStatus("Executor tidak punya clipboard. Tekan lama kotak log di bawah lalu salin manual.")
    end
end)
mkButton(la, "Bersihkan", function()
    Log.entries, Log.index = {}, {}
    Log.counts = {INFO = 0, WARN = 0, ERROR = 0}
    updateBadge()
    Log.dirty = true
    refreshLog()
end, "danger")
local lb = mkGrid(lpage, 2)
mkButton(lb, "Simpan ke file", function()
    if not writefile then
        setStatus("Executor tidak punya writefile")
        return
    end
    local okw, err = rawpcall(writefile, "VisualShader_log.txt", fullLogText())
    setStatus(okw and "Log disimpan: VisualShader_log.txt" or ("Gagal menyimpan: " .. tostring(err)))
end)

local function runDiagnostics()
    LogSpawn("diagnostik", function()
        local pass, fail = 0, 0
        Log.add("INFO", "diag", "=== Diagnostik dimulai ===")
        local function check(name, fn)
            local okc, res = rawpcall(fn)
            if okc then
                pass = pass + 1
                Log.add("INFO", "diag", "PASS " .. name .. ((res ~= nil) and (" -> " .. tostring(res)) or ""))
            else
                fail = fail + 1
                Log.add("ERROR", "diag", "FAIL " .. name .. ": " .. tostring(res))
            end
        end
        local function feat(name, present)
            Log.add(present and "INFO" or "WARN", "diag", name .. ": " .. (present and "ada" or "TIDAK ADA"))
        end

        feat("fungsi executor gethui", gethui ~= nil)
        feat("fungsi executor setclipboard", (setclipboard or toclipboard) ~= nil)
        feat("fungsi executor writefile", writefile ~= nil)
        feat("fungsi executor readfile", readfile ~= nil)
        feat("fungsi executor getgenv", getgenv ~= nil)

        local char = plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        check("karakter dan Humanoid ada", function()
            assert(hum, "Humanoid tidak ditemukan")
            return hum.RigType.Name .. ", HipHeight " .. tostring(hum.HipHeight)
        end)
        check("jumlah Motor6D karakter", function()
            local n = 0
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("Motor6D") then n = n + 1 end
            end
            return n
        end)
        check("jumlah aksesori terpasang", function()
            local n = 0
            for _, c in ipairs(char:GetChildren()) do
                if c:IsA("Accessory") then n = n + 1 end
            end
            return n
        end)
        check("Humanoid:GetAppliedDescription", function()
            local d = hum:GetAppliedDescription()
            return d.ClassName
        end)
        check("Humanoid.ApplyDescriptionClientServer tersedia", function()
            return typeof(hum.ApplyDescriptionClientServer)
        end)
        check("Humanoid.ApplyDescription tersedia", function()
            return typeof(hum.ApplyDescription)
        end)

        local desc
        check("Players:GetHumanoidDescriptionFromUserId", function()
            desc = Players:GetHumanoidDescriptionFromUserId(plr.UserId)
            return desc.ClassName
        end)
        check("Players:CreateHumanoidModelFromDescription", function()
            assert(desc, "tidak ada deskripsi dari tes sebelumnya")
            local m = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
            local n = #m:GetDescendants()
            m:Destroy()
            return n .. " objek"
        end)
        check("Players:CreateHumanoidModelFromUserId", function()
            local m = Players:CreateHumanoidModelFromUserId(plr.UserId)
            local n = #m:GetDescendants()
            m:Destroy()
            return n .. " objek"
        end)
        check("Players:GetCharacterAppearanceAsync", function()
            local m = Players:GetCharacterAppearanceAsync(plr.UserId)
            local n = #m:GetChildren()
            m:Destroy()
            return n .. " item"
        end)
        check("game:GetObjects tersedia", function() return typeof(game.GetObjects) end)
        check("ViewportFrame + WorldModel", function()
            local v = Instance.new("ViewportFrame")
            local w = Instance.new("WorldModel")
            w.Parent = v
            v:Destroy()
            return "ok"
        end)
        check("pengaturan grafis", function()
            return tostring(Lighting.Technology) .. ", kualitas " .. tostring(settings().Rendering.QualityLevel)
        end)
        check("jumlah slider terdaftar", function() return #S end)

        Log.add("INFO", "diag", string.format("=== Diagnostik selesai: %d lulus, %d gagal ===", pass, fail))
    end)
end
mkButton(lb, "Diagnostik", runDiagnostics, "primary")

mkToggle(lpage, "Catat detail pcall (verbose)", false, function(v) Log.verbose = v end)
mkToggle(lpage, "Buka tab Log otomatis saat error", false, function(v) autoOpenLog = v end)
mkNote(lpage, "Log mencatat error dari tombol, loop, dan thread script ini, plus pesan status. Tekan Diagnostik untuk menguji fitur executor dan API avatar, lalu salin atau kirim isi log ke saya. Angka L123 pada pesan = baris di file script.")

logBox = new("TextBox", {
    Size = UDim2.new(1, 0, 0, 60), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C_SURF,
    Text = "", TextColor3 = C_MUTED, TextSize = 11, Font = Enum.Font.Code, TextWrapped = true,
    MultiLine = true, ClearTextOnFocus = false,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
}, lpage)
corner(logBox, 6)
new("UIPadding", {
    PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6),
}, logBox)
renderFilter()

-- Catat pesan status dan keterangan avatar/skybox ke log
LogConnect(statusLbl:GetPropertyChangedSignal("Text"), "status", function()
    local t = statusLbl.Text
    Log.add(string.find(string.lower(t), "gagal") and "WARN" or "INFO", "status", t)
end)
if avatarLogLbl then
    LogConnect(avatarLogLbl:GetPropertyChangedSignal("Text"), "avatar", function()
        if avatarLogLbl.Text ~= "" then Log.add("WARN", "avatar", avatarLogLbl.Text) end
    end)
end
if logLbl then
    LogConnect(logLbl:GetPropertyChangedSignal("Text"), "tes-skybox", function()
        if logLbl.Text ~= "" then Log.add("INFO", "tes-skybox", logLbl.Text) end
    end)
end
LogConnect(lpage:GetPropertyChangedSignal("Visible"), "log-tab", function()
    Log.dirty = true
    refreshLog()
end)
LogSpawn("log-refresh", function()
    while alive do
        if Log.dirty and lpage.Visible then
            Log.dirty = false
            refreshLog()
        end
        task.wait(0.5)
    end
end)
Log.add("INFO", "boot", "Script dimuat. " .. Log.envInfo())

showSub("main")
showTab("Visual")

end
-- Dipanggil otomatis kalau script ini dijalankan lagi (membersihkan instance lama)
env.__VisualShaderCleanup = function()
    alive = false
    lpcall(resetAll)
    lpcall(wetRestore)
    lpcall(function() for p in pairs(swaps) do stopSwap(p) end end)
    lpcall(function() for p in pairs(directState) do restoreDirect(p) end end)
    lpcall(function() for p in pairs(structState) do restoreStructure(p) end end)
    lpcall(function() for id in pairs(equippedItems) do removeItem(id) end end)
    lpcall(clearPreview)
    for _, c in ipairs(avatarConns) do lpcall(function() c:Disconnect() end) end
    lpcall(function() if fcOn then setFreecam(false) end end)
    lpcall(function() sg:Destroy() end)
end

end, function(e)
    local tb = (debug and debug.traceback) and debug.traceback("", 2) or ""
    return tostring(e) .. tb
end)

if not __VS_ok then
    Log.add("ERROR", "boot", __VS_err)
    warn("[VisualShader] gagal dimuat: " .. tostring(__VS_err))
    pcall(function()
        local holder = (gethui and gethui()) or game:GetService("CoreGui")
        local g = Instance.new("ScreenGui")
        g.Name = "VisualShaderError"
        g.ResetOnSpawn = false
        g.Parent = holder
        local t = Instance.new("TextLabel")
        t.Size = UDim2.new(1, -20, 0, 130)
        t.Position = UDim2.new(0, 10, 0, 50)
        t.BackgroundColor3 = Color3.fromRGB(60, 20, 20)
        t.TextColor3 = Color3.new(1, 1, 1)
        t.TextWrapped = true
        t.TextSize = 12
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.TextYAlignment = Enum.TextYAlignment.Top
        t.Text = "Visual Shader gagal dimuat:\n" .. string.sub(tostring(__VS_err), 1, 420)
        t.Parent = g
        task.delay(40, function() g:Destroy() end)
    end)
end
