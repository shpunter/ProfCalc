-- The Filter menu of the professions window: only recipes with a red, yellow or green
-- chance of a skill-up. None ticked shows them all; several ticked add up. Works
-- together with the game's own filters, and the cross on the button resets it too.
-- Below them "Sort by profit", ticked from the start: one list without categories, the
-- highest profit on top.
-- The profit is the one Auction Magic shows; without that addon there is no such line.
-- The game loads that window when you first open it.
local Difficulty = Enum.TradeskillRelativeDifficulty
local CHANCES = {
    { difficulty = Difficulty.Optimal, text = "Red chance", color = DIFFICULT_DIFFICULTY_COLOR },
    { difficulty = Difficulty.Medium, text = "Yellow chance", color = FAIR_DIFFICULTY_COLOR },
    { difficulty = Difficulty.Easy, text = "Green chance", color = EASY_DIFFICULTY_COLOR },
}
local MENU_PLACE = 3     -- below "Has skill up" and "Have Materials"

local wanted = {}        -- difficulty -> true
local byProfit = true    -- whether "Sort by profit" is ticked
local list               -- the game's recipe list

-- What we took out of the list on screen, to put it back without the game's help:
-- line of the tree -> all the lines below it
local filtered, whole = nil, {}

-- the profit comes from Auction Magic
local function Sorting()
    return byProfit and AuctionMagic_CraftProfit ~= nil
end

local function Active()
    return Sorting() or next(wanted) ~= nil
end

-- whether our lines in the menu are as they were from the start
local function IsDefault()
    return byProfit and next(wanted) == nil
end

local function Matches(recipeInfo)
    -- the arrows of a line are those of the highest rank you know
    local info = Professions.GetHighestLearnedRecipe(recipeInfo) or recipeInfo
    return info.canSkillUp and wanted[info.relativeDifficulty] or false
end

-- Keeps the recipes wanted and the categories that have any. Returns whether one is
-- left, and whether one of them is in a category of recipes not learned.
local function Prune(node)
    local kept, any, unlearned = {}, false, false
    for _, child in ipairs(node.nodes) do
        local data = child:GetData()
        local keep = true          -- the space around recipes, and the divider
        if data.recipeInfo then
            keep = Matches(data.recipeInfo)
            any = any or keep
        elseif data.categoryInfo then
            local below
            keep, below = Prune(child)
            any = any or keep
            unlearned = unlearned or below or (keep and data.categoryInfo.unlearned) or false
        end
        if keep then kept[#kept + 1] = child end
    end
    if not unlearned then
        for i = #kept, 1, -1 do
            if kept[i]:GetData().isDivider then table.remove(kept, i) end
        end
    end
    whole[node] = node.nodes
    node.nodes = any and kept or {}
    return any, unlearned
end

-- what a line's recipe brings; those without a known profit go last
local function Profit(node)
    local info = node:GetData().recipeInfo
    info = Professions.GetHighestLearnedRecipe(info) or info
    return AuctionMagic_CraftProfit(info.recipeID) or -math.huge
end

-- Puts all recipes right below the root, the highest profit first. Those not learned
-- stay below the divider.
local function Sort(root)
    local lines, recipes = {}, {}
    local function AddSorted()
        table.sort(recipes, function(a, b)
            if a.profit ~= b.profit then return a.profit > b.profit end
            return a.place < b.place
        end)
        for _, recipe in ipairs(recipes) do lines[#lines + 1] = recipe.node end
        recipes = {}
    end
    local function Collect(node)
        for _, child in ipairs(node.nodes) do
            local data = child:GetData()
            if data.recipeInfo then
                recipes[#recipes + 1] = { node = child, profit = Profit(child), place = #recipes }
            elseif data.categoryInfo then
                Collect(child)
            elseif data.isDivider then
                AddSorted()
                lines[#lines + 1] = child
            end
        end
    end
    Collect(root)
    AddSorted()
    whole[root] = whole[root] or root.nodes
    root.nodes = lines
end

-- whether the sorted list still is, at the prices of now
local function InOrder(root)
    local last = math.huge
    for _, node in ipairs(root.nodes) do
        local profit = node:GetData().recipeInfo and Profit(node) or math.huge   -- the divider
        if profit > last and profit ~= math.huge then return false end
        last = profit
    end
    return true
end

-- The list got its lines, from the game or from Refilter, and is about to draw them.
local function Filter()
    local provider = list.ScrollBox:GetDataProvider()
    if provider == filtered then
        for node, nodes in pairs(whole) do node.nodes = nodes end
    end
    local changed = provider == filtered
    filtered, whole = nil, {}
    if provider and Active() then
        local root = provider:GetRootNode()
        if next(wanted) then Prune(root) end
        if Sorting() then Sort(root) end
        filtered, changed = provider, true
    end
    if changed then provider.linearized = nil end   -- its copy of the visible lines
end

local function Refilter()
    local box = list.ScrollBox
    if not box:HasDataProvider() then return end
    local node = list.selectionBehavior:GetFirstSelectedElementData()
    local selected = node and node:GetData().recipeInfo or { recipeID = list:GetPreviousRecipeID() }
    box:Rebuild(ScrollBoxConstants.RetainScrollPosition)     -- calls Filter
    list.NoResultsText:SetShown(box:GetDataProvider():IsEmpty())
    -- that forgot the selection
    if selected.recipeID then list:SelectRecipe(selected) end
end

-- Auction Magic has new prices, or the game loaded an item. Sorting again only when the
-- order changed also keeps this from going round: a new list makes it tell us again.
local function FiguresChanged()
    local provider = Sorting() and list.ScrollBox:GetDataProvider()
    if provider and provider == filtered and not InOrder(provider:GetRootNode()) then Refilter() end
end

local function AddToMenu(dropdown, root)
    if not list or dropdown ~= list.FilterDropdown then return end
    local count = 0
    for _ in root:EnumerateElementDescriptions() do count = count + 1 end
    local place = math.min(MENU_PLACE, count + 1)
    for i, chance in ipairs(CHANCES) do
        local difficulty = chance.difficulty
        root:Insert(MenuUtil.CreateCheckbox(chance.color:WrapTextInColorCode(chance.text),
            function() return wanted[difficulty] == true end,
            function()
                wanted[difficulty] = not wanted[difficulty] or nil
                Refilter()
            end), place + i - 1)
    end
    if not AuctionMagic_CraftProfit then return end
    root:Insert(MenuUtil.CreateCheckbox("Sort by profit",
        function() return byProfit end,
        function()
            byProfit = not byProfit
            Refilter()
            list.ScrollBox:ScrollToBegin()
        end), place + #CHANCES)
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    list = page and page.RecipeList
    if not (list and list.ScrollBox and list.FilterDropdown) then
        list = nil
        print("ProfCalc: couldn't find the recipe list; the skill-up filter is off.")
        return
    end
    list.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnDataProviderReassigned, Filter, {})
    EventRegistry:RegisterCallback("AuctionMagic.CraftFiguresChanged", FiguresChanged, {})
    Menu.ModifyMenu("MENU_PROFESSIONS_FILTER", AddToMenu)

    -- With no recipe to show, as when none of a profession you switch to matches, the game
    -- empties the page but still waits for the item of the recipe before, and then fails
    -- with "attempt to index field 'currentRecipeInfo'". So stop that wait.
    local form = page.SchematicForm
    if form and form.Init then
        hooksecurefunc(form, "Init", function(self, recipeInfo)
            if not recipeInfo and self.loader then self.loader:Cancel() end
        end)
    end

    -- the cross that resets the filters
    hooksecurefunc(list.FilterDropdown, "ValidateResetState", function(dropdown)
        if not IsDefault() then dropdown.ResetButton:Show() end
    end)
    hooksecurefunc(Professions, "SetDefaultFilters", function()
        if IsDefault() then return end
        wipe(wanted)
        byProfit = true
        Refilter()
    end)
end)
