-- The Filter menu of the professions window: only recipes with a red, yellow or green
-- chance of a skill-up. None ticked shows them all; several ticked add up. Works
-- together with the game's own filters, and the cross on the button resets it too.
-- The game loads that window when you first open it.
local Difficulty = Enum.TradeskillRelativeDifficulty
local CHANCES = {
    { difficulty = Difficulty.Optimal, text = "Red chance", color = DIFFICULT_DIFFICULTY_COLOR },
    { difficulty = Difficulty.Medium, text = "Yellow chance", color = FAIR_DIFFICULTY_COLOR },
    { difficulty = Difficulty.Easy, text = "Green chance", color = EASY_DIFFICULTY_COLOR },
}
local MENU_PLACE = 3     -- below "Has skill up" and "Have Materials"

local wanted = {}        -- difficulty -> true
local list               -- the game's recipe list

-- What we took out of the list on screen, to put it back without the game's help:
-- line of the tree -> all the lines below it
local filtered, whole = nil, {}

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

-- The list got its lines, from the game or from Refilter, and is about to draw them.
local function Filter()
    local provider = list.ScrollBox:GetDataProvider()
    if provider == filtered then
        for node, nodes in pairs(whole) do node.nodes = nodes end
    end
    local changed = provider == filtered
    filtered, whole = nil, {}
    if provider and next(wanted) then
        Prune(provider:GetRootNode())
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
    Menu.ModifyMenu("MENU_PROFESSIONS_FILTER", AddToMenu)

    -- the cross that resets the filters
    hooksecurefunc(list.FilterDropdown, "ValidateResetState", function(dropdown)
        if next(wanted) then dropdown.ResetButton:Show() end
    end)
    hooksecurefunc(Professions, "SetDefaultFilters", function()
        if not next(wanted) then return end
        wipe(wanted)
        Refilter()
    end)
end)
