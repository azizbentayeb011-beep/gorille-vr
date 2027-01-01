--[[
    MANGO RUSH - le coureur
    Une copie locale de ton avatar, placee a la main a chaque image.
]]
local Runner = {}
Runner.__index = Runner

-- Secours si le script Animate de l'avatar est introuvable
local FALLBACK = {
    R15 = { idle = "rbxassetid://507766388", run = "rbxassetid://507767714", jump = "rbxassetid://507765000", fall = "rbxassetid://507767968" },
    R6 = { idle = "rbxassetid://180435571", run = "rbxassetid://180426354", jump = "rbxassetid://125750702", fall = "rbxassetid://180436148" },
}

local function gadget(size, color, material)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.Size, p.Color, p.Material = size, color, material or Enum.Material.SmoothPlastic
    return p
end

function Runner.new(player, parent)
    local self = setmetatable({}, Runner)
    self.parent = parent
    self.lean, self.tilt, self.slide, self.spinTime = 0, 0, 0, 0

    -- skate : planche, grip, bouts releves, roues
    local wood, grip, steel = Color3.fromRGB(150, 104, 62), Color3.fromRGB(30, 30, 32), Color3.fromRGB(150, 154, 160)
    self.skate, self.jet = {}, {}
    local function add(list, p, x, y, z, angles)
        table.insert(list, { part = p, offset = CFrame.new(x, y, z) * (angles or CFrame.new()) })
        return p
    end
    local flat = CFrame.Angles(0, 0, math.pi / 2)
    add(self.skate, gadget(Vector3.new(1.9, 0.14, 4.6), wood, Enum.Material.Wood), 0, 0, 0)
    add(self.skate, gadget(Vector3.new(1.85, 0.05, 4.6), grip, Enum.Material.Asphalt), 0, 0.09, 0)
    for side = -1, 1, 2 do
        add(self.skate, gadget(Vector3.new(1.9, 0.14, 1.1), wood, Enum.Material.Wood), 0, 0.17, side * 2.75, CFrame.Angles(-side * 0.35, 0, 0))
        add(self.skate, gadget(Vector3.new(1.3, 0.18, 0.3), steel, Enum.Material.Metal), 0, -0.2, side * 1.6)
        for wheel = -1, 1, 2 do
            local w = add(self.skate, gadget(Vector3.new(0.35, 0.55, 0.55), Color3.fromRGB(222, 214, 196)), wheel * 0.75, -0.28, side * 1.6)
            w.Shape = Enum.PartType.Cylinder
        end
        -- jetpack : reservoir, tuyere, flamme
        local tank = add(self.jet, gadget(Vector3.new(2, 0.85, 0.85), Color3.fromRGB(176, 180, 184), Enum.Material.Metal), side * 0.5, 0.3, 1, flat)
        tank.Shape = Enum.PartType.Cylinder
        tank.Reflectance = 0.15
        local cap = add(self.jet, gadget(Vector3.new(0.85, 0.85, 0.85), Color3.fromRGB(156, 40, 34), Enum.Material.Metal), side * 0.5, 1.3, 1)
        cap.Shape = Enum.PartType.Ball
        local nozzle = add(self.jet, gadget(Vector3.new(0.5, 0.6, 0.6), grip, Enum.Material.Metal), side * 0.5, -0.9, 1, flat)
        nozzle.Shape = Enum.PartType.Cylinder
        local fire = Instance.new("Fire")
        fire.Size, fire.Heat = 3, -12
        fire.Parent = nozzle
    end
    add(self.jet, gadget(Vector3.new(1.3, 1.1, 0.3), grip, Enum.Material.Leather), 0, 0.2, 0.65)

    local function use(character)
        task.spawn(function()
            local limit = os.clock() + 10
            while not player:HasAppearanceLoaded() and os.clock() < limit do
                task.wait(0.1)
            end
            if player.Character == character then
                self:copy(character)
            end
        end)
    end
    player.CharacterAdded:Connect(use)
    if player.Character then
        use(player.Character)
    end
    return self
end

function Runner:copy(character)
    if not character:WaitForChild("HumanoidRootPart", 10) or not character:WaitForChild("Humanoid", 10) then
        return
    end
    character.Archivable = true
    local rig = character:Clone()
    rig.Name = "Coureur"

    -- animations de l'avatar
    local humanoid = rig:FindFirstChildOfClass("Humanoid")
    local r15 = humanoid.RigType == Enum.HumanoidRigType.R15
    local animate = rig:FindFirstChild("Animate")
    local ids = table.clone(if r15 then FALLBACK.R15 else FALLBACK.R6)
    for name in ids do
        local holder = animate and animate:FindFirstChild(name)
        local anim = holder and holder:FindFirstChildWhichIsA("Animation")
        if anim and anim.AnimationId ~= "" then
            ids[name] = anim.AnimationId
        end
    end
    for _, item in rig:GetDescendants() do
        if item:IsA("LuaSourceContainer") or item:IsA("Sound") or item:IsA("ForceField") then
            item:Destroy()
        elseif item:IsA("BasePart") then
            item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
            item.Anchored = false
        end
    end
    local root = rig.HumanoidRootPart
    root.Anchored = true
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.EvaluateStateMachine = false

    self.hip = if r15 then humanoid.HipHeight + root.Size.Y / 2 else 3
    if self.rig then
        self.rig:Destroy()
    end
    self.rig, self.root = rig, root
    rig.Parent = self.parent

    local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
    self.tracks, self.playing = {}, nil
    for name, id in ids do
        local anim = Instance.new("Animation")
        anim.AnimationId = id
        local ok, track = pcall(animator.LoadAnimation, animator, anim)
        if ok then
            track.Looped = name ~= "jump"
            track.Priority = Enum.AnimationPriority.Action
            self.tracks[name] = track
        end
    end
end

function Runner:play(name, speed)
    local track = self.tracks[name]
    if self.playing ~= name then
        for other, t in self.tracks do
            if other ~= name then
                t:Stop(0.12)
            end
        end
        if track then
            track:Play(0.12)
        end
        self.playing = name
    end
    if track then
        track:AdjustSpeed(speed or 1)
    end
end

-- mode : "menu", "run", "pause", "over"
function Runner:update(dt, sim, worldZ, mode)
    if not self.rig or not self.rig.Parent then
        return
    end
    local flying = sim.powers.jet > 0
    local boarding = sim.board > 0 and not flying
    local function ease(from, to, rate)
        return from + (to - from) * math.min(1, dt * rate)
    end
    if mode ~= "pause" then
        self.lean = ease(self.lean, (sim.lane * 9 - sim.x) * 0.05, 14)
        self.tilt = ease(self.tilt, if sim.dead then 1 else 0, 9)
        self.slide = ease(self.slide, if sim.roll > 0 then 1 else 0, 22)
    end

    if mode == "menu" then
        self:play("idle")
    elseif mode == "pause" then
        self:play(self.playing or "idle", 0)
    elseif sim.dead or boarding then
        self:play("idle")
    elseif flying or not sim.grounded then
        self:play("fall")
    else
        self:play("run", 1 + sim.speed / 90)
    end

    local lift = if boarding then 0.9 else 0
    local height = self.hip + (1.2 - self.hip) * math.max(self.slide, self.tilt)
    local cf = CFrame.new(sim.x, sim.y + lift + height, worldZ)
        * CFrame.Angles(0, -self.lean, -self.lean * 0.6)
        * CFrame.Angles(self.slide * 1.3 + self.tilt * 1.5, 0, 0)
    if flying then
        cf *= CFrame.Angles(-0.7, 0, 0)
    elseif mode == "menu" then
        cf *= CFrame.Angles(0, math.pi, 0)
    elseif boarding then
        cf *= CFrame.Angles(0, -1.1, 0)
    end
    self.root.CFrame = cf

    -- clignote quand on est invincible
    local hidden = sim.invuln > 0 and not sim.dead and math.floor(os.clock() * 12) % 2 == 0
    if hidden ~= self.hidden then
        self.hidden = hidden
        for _, item in self.rig:GetDescendants() do
            if item:IsA("BasePart") then
                item.LocalTransparencyModifier = if hidden then 0.6 else 0
            end
        end
    end

    local function show(list, visible, base)
        for _, item in list do
            item.part.Parent = if visible then self.parent else nil
            if visible then
                item.part.CFrame = base * item.offset
            end
        end
    end
    show(self.skate, boarding, CFrame.new(sim.x, sim.y + 0.8, worldZ) * CFrame.Angles(0, -self.lean, -self.lean))
    show(self.jet, flying, cf)
end

return Runner
