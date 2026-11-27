-- Dumper.lua
-- Runtime: Roblox Luau (executor)
-- Purpose: dumps instances, properties, remotes to console + clipboard
-- Dependencies: none (pure Luau)

local Dumper = {}

-- ─────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────
local function safeGet(inst, prop)
    local ok, v = pcall(function() return inst[prop] end)
    return ok and v or nil
end

local function typeStr(v)
    local t = typeof(v)
    if t == "Instance" then return ("Instance<%s>"):format(v.ClassName) end
    if t == "CFrame"   then return ("CFrame(%.2f,%.2f,%.2f)"):format(v.X, v.Y, v.Z) end
    if t == "Vector3"  then return ("V3(%.2f,%.2f,%.2f)"):format(v.X, v.Y, v.Z) end
    if t == "Color3"   then return ("RGB(%.0f,%.0f,%.0f)"):format(v.R*255, v.G*255, v.B*255) end
    return tostring(v)
end

-- ─────────────────────────────────────────────
-- Instance tree dump
-- ─────────────────────────────────────────────
---@param root Instance
---@param maxDepth number  default 4
---@param filter string?   className filter, nil = all
---@return string
function Dumper.dumpTree(root, maxDepth, filter)
    maxDepth = maxDepth or 4
    local lines = {}
    local function recurse(inst, depth)
        if depth > maxDepth then return end
        local pad = string.rep("  ", depth)
        local pass = not filter or inst.ClassName == filter
        if pass then
            lines[#lines+1] = ("%s[%s] %s"):format(pad, inst.ClassName, inst.Name)
        end
        local ok, children = pcall(function() return inst:GetChildren() end)
        if ok then
            for _, child in ipairs(children) do
                recurse(child, depth + 1)
            end
        end
    end
    recurse(root, 0)
    local result = table.concat(lines, "\n")
    return result
end

-- ─────────────────────────────────────────────
-- Property dump for one instance
-- ─────────────────────────────────────────────
local COMMON_PROPS = {
    "Name","ClassName","Parent","Archivable",
    -- BasePart
    "Position","Size","CFrame","Anchored","CanCollide","Massless",
    "Material","BrickColor","Color","Transparency","Reflectance",
    "Velocity","AssemblyLinearVelocity","AssemblyAngularVelocity",
    -- Model
    "PrimaryPart","ModelLod","LevelOfDetail",
    -- Humanoid
    "Health","MaxHealth","WalkSpeed","JumpPower","JumpHeight",
    "DisplayDistanceType","NameDisplayDistance","HealthDisplayDistance",
    -- Script
    "Disabled","Source",
    -- RemoteEvent / RemoteFunction
    "AbsolutePosition","AbsoluteSize",
}

---@param inst Instance
---@return string
function Dumper.dumpProps(inst)
    local lines = {
        ("=== %s [%s] ==="):format(inst.Name, inst.ClassName),
        ("Path: %s"):format(inst:GetFullName()),
    }
    for _, prop in ipairs(COMMON_PROPS) do
        local v = safeGet(inst, prop)
        if v ~= nil then
            lines[#lines+1] = ("  .%-28s = %s"):format(prop, typeStr(v))
        end
    end
    return table.concat(lines, "\n")
end

-- ─────────────────────────────────────────────
-- Remote dump (events + functions)
-- ─────────────────────────────────────────────
---@param root Instance  default game
---@return string, {events: table, funcs: table}
function Dumper.dumpRemotes(root)
    root = root or game
    local events = {}
    local funcs  = {}

    local function scan(inst)
        local ok, children = pcall(function() return inst:GetDescendants() end)
        if not ok then return end
        for _, d in ipairs(children) do
            if d:IsA("RemoteEvent")    then events[#events+1] = d:GetFullName() end
            if d:IsA("RemoteFunction") then funcs[#funcs+1]   = d:GetFullName() end
        end
    end
    scan(root)

    local lines = {
        "=== REMOTES ===",
        ("Events [%d]:"):format(#events),
    }
    for _, e in ipairs(events) do lines[#lines+1] = "  " .. e end
    lines[#lines+1] = ("Functions [%d]:"):format(#funcs)
    for _, f in ipairs(funcs) do lines[#lines+1] = "  " .. f end

    return table.concat(lines, "\n"), {events=events, funcs=funcs}
end

-- ─────────────────────────────────────────────
-- Remote spy — hooks FireServer / InvokeServer
-- ─────────────────────────────────────────────
local spyActive  = false
local spyLog     = {}
local origFire   = {}
local origInvoke = {}

function Dumper.startSpy(onLog)
    if spyActive then return end
    spyActive = true

    local function hookRemote(re)
        if origFire[re] then return end
        local oldFire = re.FireServer
        origFire[re]  = oldFire
        re.FireServer = function(self, ...)
            local args = {...}
            local entry = {
                type   = "FireServer",
                remote = re:GetFullName(),
                args   = args,
                time   = tick(),
            }
            spyLog[#spyLog+1] = entry
            if onLog then onLog(entry) end
            return oldFire(self, ...)
        end
    end

    local function hookFunc(rf)
        if origInvoke[rf] then return end
        local oldInv    = rf.InvokeServer
        origInvoke[rf]  = oldInv
        rf.InvokeServer = function(self, ...)
            local args = {...}
            local entry = {
                type   = "InvokeServer",
                remote = rf:GetFullName(),
                args   = args,
                time   = tick(),
            }
            spyLog[#spyLog+1] = entry
            if onLog then onLog(entry) end
            return oldInv(self, ...)
        end
    end

    for _, d in ipairs(game:GetDescendants()) do
        if d:IsA("RemoteEvent")    then hookRemote(d) end
        if d:IsA("RemoteFunction") then hookFunc(d)   end
    end

    game.DescendantAdded:Connect(function(d)
        if not spyActive then return end
        if d:IsA("RemoteEvent")    then hookRemote(d) end
        if d:IsA("RemoteFunction") then hookFunc(d)   end
    end)
end

function Dumper.stopSpy()
    spyActive = false
    for re, orig in pairs(origFire) do
        re.FireServer = orig
    end
    for rf, orig in pairs(origInvoke) do
        rf.InvokeServer = orig
    end
    origFire   = {}
    origInvoke = {}
end

function Dumper.getSpyLog()
    return spyLog
end

function Dumper.clearSpyLog()
    spyLog = {}
end

-- ─────────────────────────────────────────────
-- Output helpers
-- ─────────────────────────────────────────────
function Dumper.print(str)
    print(str)
end

function Dumper.toClipboard(str)
    -- executor must expose setclipboard / toclipboard
    local fn = setclipboard or toclipboard
    if fn then fn(str) end
end

function Dumper.printAndCopy(str)
    Dumper.print(str)
    Dumper.toClipboard(str)
end

return Dumper
