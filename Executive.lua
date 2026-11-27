-- Executive.lua
-- Runtime: Roblox executor (Synapse X, Script-Ware, KRNL, etc.)
-- Purpose: loads OllieLib + Dumper, wires example UI + features
-- FILL: replace loadstring URLs with your own raw host / loadfile paths

-- ─────────────────────────────────────────────
-- Load modules
-- (swap to loadfile("path") if running locally)
-- ─────────────────────────────────────────────
local OllieLib = loadstring(game:HttpGet("FILL: raw URL to OllieLib.lua"))()
local Dumper   = loadstring(game:HttpGet("FILL: raw URL to Dumper.lua"))()

-- ─────────────────────────────────────────────
-- Services
-- ─────────────────────────────────────────────
local RS   = game:GetService("RunService")
local UIS  = game:GetService("UserInputService")
local plr  = game.Players.LocalPlayer
local char = plr.Character or plr.CharacterAdded:Wait()
local hum  = char:WaitForChild("Humanoid")

-- ─────────────────────────────────────────────
-- State
-- ─────────────────────────────────────────────
local State = {
    esp         = false,
    noclip      = false,
    walkspeed   = 16,
    jumppower   = 50,
    spyEnabled  = false,
    spyLines    = {},
}

-- ─────────────────────────────────────────────
-- Build UI
-- ─────────────────────────────────────────────
local win = OllieLib.new("Executive  |  olliE v1", Vector2.new(120, 80), Vector2.new(440, 500))

local t1 = win:addTab("Combat")
local t2 = win:addTab("World")
local t3 = win:addTab("Dumper")
local t4 = win:addTab("Spy")

-- ── Combat ──────────────────────────────────
win:label(t1, "Movement", nil)
win:separator(t1)

local wsSlider = win:slider(t1, "Walk Speed", 1, 500, 16, function(v)
    State.walkspeed = v
    local h = (plr.Character or char):FindFirstChildOfClass("Humanoid")
    if h then h.WalkSpeed = v end
end)

local jpSlider = win:slider(t1, "Jump Power", 1, 500, 50, function(v)
    State.jumppower = v
    local h = (plr.Character or char):FindFirstChildOfClass("Humanoid")
    if h then h.JumpPower = v end
end)

win:separator(t1)
win:label(t1, "Abilities", nil)

local noclipToggle = win:toggle(t1, "Noclip", false, function(v)
    State.noclip = v
end)

local espToggle = win:toggle(t1, "ESP (placeholder)", false, function(v)
    State.esp = v
end)

-- ── World ────────────────────────────────────
win:label(t2, "World Tools", nil)
win:separator(t2)

win:button(t2, "Print Local Position", function()
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then
        print(("[Executive] Position: %s"):format(tostring(root.Position)))
    end
end)

win:button(t2, "Rejoin Server", function()
    local TS = game:GetService("TeleportService")
    TS:Teleport(game.PlaceId, plr)
end)

win:button(t2, "Reset Character", function()
    hum.Health = 0
end)

-- ── Dumper ───────────────────────────────────
win:label(t3, "Dump Targets", nil)
win:separator(t3)

win:button(t3, "Dump Workspace Tree", function()
    local out = Dumper.dumpTree(game.Workspace, 5)
    Dumper.printAndCopy(out)
    print("[Dumper] Workspace tree copied.")
end)

win:button(t3, "Dump All Remotes", function()
    local out = Dumper.dumpRemotes(game)
    Dumper.printAndCopy(out)
    print("[Dumper] Remotes copied.")
end)

win:button(t3, "Dump Local Player Props", function()
    local out = Dumper.dumpProps(plr)
    Dumper.printAndCopy(out)
    print("[Dumper] Player props copied.")
end)

win:button(t3, "Dump Char Props", function()
    local root = char:FindFirstChild("HumanoidRootPart")
    if root then
        local out = Dumper.dumpProps(root)
        Dumper.printAndCopy(out)
    end
end)

-- ── Spy ──────────────────────────────────────
win:label(t4, "Remote Spy", nil)
win:separator(t4)

win:toggle(t4, "Spy Active", false, function(v)
    State.spyEnabled = v
    if v then
        Dumper.startSpy(function(entry)
            local argStr = ""
            for _, a in ipairs(entry.args) do
                argStr = argStr .. tostring(a) .. ", "
            end
            local line = ("[SPY][%.2f] %s(%s)"):format(entry.time, entry.remote, argStr)
            print(line)
            State.spyLines[#State.spyLines+1] = line
        end)
    else
        Dumper.stopSpy()
    end
end)

win:button(t4, "Copy Spy Log", function()
    local log = Dumper.getSpyLog()
    local lines = {}
    for _, e in ipairs(log) do
        local argStr = ""
        for _, a in ipairs(e.args) do argStr = argStr .. tostring(a) .. ", " end
        lines[#lines+1] = ("[%.2f] %s %s(%s)"):format(e.time, e.type, e.remote, argStr)
    end
    local out = table.concat(lines, "\n")
    Dumper.toClipboard(out)
    print(("[Spy] %d entries copied."):format(#log))
end)

win:button(t4, "Clear Spy Log", function()
    Dumper.clearSpyLog()
    print("[Spy] Log cleared.")
end)

-- ─────────────────────────────────────────────
-- Noclip loop
-- ─────────────────────────────────────────────
RS.Stepped:Connect(function()
    if State.noclip then
        local c = plr.Character
        if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                p.CanCollide = false
            end
        end
    end
end)

-- ─────────────────────────────────────────────
-- Render loop
-- ─────────────────────────────────────────────
RS.RenderStepped:Connect(function()
    win:render()
end)

-- ─────────────────────────────────────────────
-- Hotkey: INSERT to toggle window
-- ─────────────────────────────────────────────
UIS.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.Insert then
        win:toggle_visible()
    end
end)

-- ─────────────────────────────────────────────
-- Character respawn: re-grab humanoid
-- ─────────────────────────────────────────────
plr.CharacterAdded:Connect(function(newChar)
    char = newChar
    hum  = newChar:WaitForChild("Humanoid")
    hum.WalkSpeed = State.walkspeed
    hum.JumpPower = State.jumppower
end)

print("[Executive] loaded — INSERT to toggle UI")
