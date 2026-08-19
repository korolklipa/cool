local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- ==== CONFIG ====
local STEP_DISTANCE = 15         -- studs per teleport hop
local STEP_DELAY = 0.08          -- seconds between hops
local FINAL_OFFSET = 2           -- how close to end up to the prompt
local BLACKLIST = {              -- prompt names/texts to ignore
	["Interact"] = true,
	["interact"] = true,
	[""] = true,
}

-- ==== HELPERS ====
local function isDirectlyInWorkspace(prompt)
	local current = prompt.Parent
	while current and current ~= workspace do
		if current:IsA("Folder") then return false end
		current = current.Parent
	end
	return true
end

local function getPromptName(prompt)
	if prompt.ObjectText ~= "" then return prompt.ObjectText end
	if prompt.ActionText ~= "" then return prompt.ActionText end
	return prompt.Name
end

local function isValidPrompt(prompt)
	if not prompt:IsA("ProximityPrompt") then return false end
	if not isDirectlyInWorkspace(prompt) then return false end
	local name = getPromptName(prompt)
	if BLACKLIST[name] then return false end
	-- Filter: skip if ObjectText AND ActionText are both empty (usually junk)
	if prompt.ObjectText == "" and prompt.ActionText == "" then return false end
	return true
end

local function getPromptPart(prompt)
	local parent = prompt.Parent
	if parent:IsA("BasePart") then return parent end
	if parent:IsA("Attachment") then return parent.Parent end
	return prompt:FindFirstAncestorWhichIsA("BasePart")
end

-- ==== INCREMENTAL TELEPORT ====
-- Hops toward target in small steps to avoid distance-based anti-cheat kicks
local function walkTeleport(targetCFrame)
	local character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")

	-- Temporarily disable humanoid state changes that could interfere
	if humanoid then
		humanoid.PlatformStand = false
	end

	local targetPos = targetCFrame.Position
	local startPos = root.Position
	local totalDist = (targetPos - startPos).Magnitude
	local steps = math.ceil(totalDist / STEP_DISTANCE)

	for i = 1, steps do
		if not root or not root.Parent then return false end
		local alpha = i / steps
		local newPos = startPos:Lerp(targetPos, alpha)
		root.CFrame = CFrame.new(newPos, targetPos)
		task.wait(STEP_DELAY)
	end

	-- Final placement facing target
	root.CFrame = targetCFrame
	task.wait(0.15)
	return true
end

-- ==== COLLECT LOGIC ====
local function collectPrompt(prompt)
	if not prompt or not prompt.Parent then return end
	local part = getPromptPart(prompt)
	if not part then return end

	local goal = part.CFrame * CFrame.new(0, 0, -FINAL_OFFSET)
	if walkTeleport(goal) then
		-- Some games require you to hold the prompt; fireproximityprompt handles both
		pcall(function()
			fireproximityprompt(prompt)
		end)
	end
end

-- Collect ALL valid prompts sequentially with pathing between each
local function collectAll()
	local character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
	local root = character:WaitForChild("HumanoidRootPart")

	local prompts = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if isValidPrompt(obj) then
			table.insert(prompts, obj)
		end
	end

	-- Sort by distance from player for efficient routing
	table.sort(prompts, function(a, b)
		local pa, pb = getPromptPart(a), getPromptPart(b)
		if not pa or not pb then return false end
		return (pa.Position - root.Position).Magnitude < (pb.Position - root.Position).Magnitude
	end)

	for _, prompt in ipairs(prompts) do
		if prompt and prompt.Parent then
			collectPrompt(prompt)
			task.wait(0.2)
		end
	end
end

-- ==== GUI ====
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PromptCollectorGui"
screenGui.ResetOnSpawn = false
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 240, 0, 340)
mainFrame.Position = UDim2.new(0, 20, 0.5, -170)
mainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
mainFrame.BackgroundTransparency = 0.1
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui

local corner = Instance.new("UICorner", mainFrame)
corner.CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 30)
title.BackgroundTransparency = 1
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.TextSize = 16
title.Font = Enum.Font.SourceSansBold
title.Text = "Prompt Collector"
title.Parent = mainFrame

local collectAllBtn = Instance.new("TextButton")
collectAllBtn.Size = UDim2.new(1, -20, 0, 30)
collectAllBtn.Position = UDim2.new(0, 10, 0, 32)
collectAllBtn.BackgroundColor3 = Color3.fromRGB(60, 120, 60)
collectAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
collectAllBtn.TextSize = 14
collectAllBtn.Font = Enum.Font.SourceSansBold
collectAllBtn.Text = "Collect All"
collectAllBtn.Parent = mainFrame
Instance.new("UICorner", collectAllBtn).CornerRadius = UDim.new(0, 6)

collectAllBtn.MouseButton1Click:Connect(function()
	collectAllBtn.Text = "Collecting..."
	collectAll()
	collectAllBtn.Text = "Collect All"
end)

local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Size = UDim2.new(1, -20, 1, -75)
scrollFrame.Position = UDim2.new(0, 10, 0, 70)
scrollFrame.BackgroundTransparency = 1
scrollFrame.ScrollBarThickness = 4
scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollFrame.Parent = mainFrame

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 6)
layout.Parent = scrollFrame

layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y)
end)

-- ==== DYNAMIC LIST ====
local buttons = {}

local function addEntry(prompt)
	if not isValidPrompt(prompt) then return end
	if buttons[prompt] then return end

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -6, 0, 30)
	btn.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.TextSize = 13
	btn.Font = Enum.Font.SourceSansSemibold
	btn.Text = getPromptName(prompt)
	btn.Parent = scrollFrame
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

	btn.MouseButton1Click:Connect(function()
		collectPrompt(prompt)
	end)

	buttons[prompt] = btn

	prompt.AncestryChanged:Connect(function(_, parent)
		if not parent then
			if buttons[prompt] then
				buttons[prompt]:Destroy()
				buttons[prompt] = nil
			end
		end
	end)
end

local function removeEntry(prompt)
	if buttons[prompt] then
		buttons[prompt]:Destroy()
		buttons[prompt] = nil
	end
end

for _, obj in ipairs(workspace:GetDescendants()) do
	if obj:IsA("ProximityPrompt") then
		addEntry(obj)
	end
end

workspace.DescendantAdded:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		task.wait(0.1)
		addEntry(d)
	end
end)

workspace.DescendantRemoving:Connect(function(d)
	if d:IsA("ProximityPrompt") then
		removeEntry(d)
	end
end)		if promptPart:IsA("Attachment") then
			promptPart = promptPart.Parent
		elseif targetPrompt:FindFirstAncestorWhichIsA("BasePart") then
			promptPart = targetPrompt:FindFirstAncestorWhichIsA("BasePart")
		end
	end
	
	if promptPart and promptPart:IsA("BasePart") then
		rootPart.CFrame = promptPart.CFrame * CFrame.new(0, 0, -3)
		task.wait(0.2)
		fireproximityprompt(targetPrompt)
	end
end

-- --- GUI SETUP ---
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PromptListGui"
screenGui.ResetOnSpawn = false
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Size = UDim2.new(0, 220, 0, 300)
mainFrame.Position = UDim2.new(0, 20, 0.5, -150)
mainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
mainFrame.BackgroundTransparency = 0.1
mainFrame.Parent = screenGui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 8)
frameCorner.Parent = mainFrame

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.Size = UDim2.new(1, 0, 0, 35)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLabel.TextSize = 16
titleLabel.Font = Enum.Font.SourceSansBold
titleLabel.Text = "Active Prompts"
titleLabel.Parent = mainFrame

local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.Name = "PromptList"
scrollFrame.Size = UDim2.new(1, -20, 1, -45)
scrollFrame.Position = UDim2.new(0, 10, 0, 35)
scrollFrame.BackgroundTransparency = 1
scrollFrame.ScrollBarThickness = 4
scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
scrollFrame.Parent = mainFrame

local listLayout = Instance.new("UIListLayout")
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = scrollFrame

-- Automatically resize canvas as entries are added/removed
listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y)
end)

-- --- DYNAMIC PROMPT MANAGEMENT ---
local promptButtons = {}

local function addPromptEntry(prompt)
	if not prompt:IsA("ProximityPrompt") then return end
	if not isDirectlyInWorkspace(prompt) then return end
	if promptButtons[prompt] then return end
	
	local buttonName = getPromptName(prompt)
	
	local entryButton = Instance.new("TextButton")
	entryButton.Name = buttonName
	entryButton.Size = UDim2.new(1, -6, 0, 32)
	entryButton.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	entryButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	entryButton.TextSize = 14
	entryButton.Font = Enum.Font.SourceSansSemibold
	entryButton.Text = buttonName
	entryButton.Parent = scrollFrame
	
	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = entryButton
	
	-- Connect Click Event
	entryButton.MouseButton1Click:Connect(function()
		teleportAndTrigger(prompt)
	end)
	
	promptButtons[prompt] = entryButton
	
	-- Clean up if prompt gets destroyed/removed from game
	prompt.AncestryChanged:Connect(function(_, parent)
		if not parent or not isDirectlyInWorkspace(prompt) then
			if promptButtons[prompt] then
				promptButtons[prompt]:Destroy()
				promptButtons[prompt] = nil
			end
		end
	end)
end

local function removePromptEntry(prompt)
	if promptButtons[prompt] then
		promptButtons[prompt]:Destroy()
		promptButtons[prompt] = nil
	end
end

-- Initialize existing prompts in workspace
for _, object in ipairs(workspace:GetDescendants()) do
	if object:IsA("ProximityPrompt") then
		addPromptEntry(object)
	end
end

-- Listen for new prompts or removed prompts dynamically
workspace.DescendantAdded:Connect(function(descendant)
	if descendant:IsA("ProximityPrompt") then
		task.wait(0.1) -- Brief pause to ensure parent structure settles
		addPromptEntry(descendant)
	end
end)

workspace.DescendantRemoving:Connect(function(descendant)
	if descendant:IsA("ProximityPrompt") then
		removePromptEntry(descendant)
	end
end)
