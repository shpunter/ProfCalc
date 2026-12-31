-- Below the minimap: how long your campfire and your tanning rack still stand, each a
-- line with an icon and the time left. The game doesn't tell when they vanish, so the time
-- counts from the moment you placed them. A new one starts the time again.
-- It goes on counting after a reload or a new login.
local MINUTE = 60
local ICON_SIZE = 20
local LINE_GAP = 2
local COORDS_SPACE = 22      -- the game's coordinates are right below the map

-- in the order of the lines
local KINDS = { "fire", "rack" }

-- The spells that place one. Crafting its kit is another spell of the same name.
local SPELLS = {
    [818] = { kind = "fire", lasts = 10 * MINUTE },          -- Basic Campfire
    [1307252] = { kind = "fire", lasts = 15 * MINUTE },      -- Journeyman Campfire
    [1307395] = { kind = "rack", lasts = 15 * MINUTE },      -- Tanning Rack
}
-- The items that place one, for a spell not listed above: the game knows what they cast
local ITEMS = {
    [279981] = { kind = "fire", lasts = 15 * MINUTE },       -- Basic Campfire Kit
    [279961] = { kind = "fire", lasts = 15 * MINUTE },       -- Journeyman Campfire Kit
    [279974] = { kind = "fire", lasts = 15 * MINUTE },       -- Expert Campfire Kit
    [279941] = { kind = "rack", lasts = 15 * MINUTE },       -- Tanning Rack
}

local lines = {}             -- kind -> its line on screen
local column = CreateFrame("Frame", nil, Minimap)
column:SetPoint("TOP", Minimap, "BOTTOM", 0, -COORDS_SPACE)
column:SetSize(70, 1)
column:Hide()

local function PlacedBy(spellID)
    if SPELLS[spellID] then return SPELLS[spellID] end
    for itemID, placed in pairs(ITEMS) do
        local _, itemSpell = C_Item.GetItemSpell(itemID)
        if itemSpell == spellID then return placed end
    end
end

local function Line(kind)
    local line = lines[kind]
    if not line then
        line = CreateFrame("Frame", nil, column)
        line:SetSize(70, ICON_SIZE)
        line.icon = line:CreateTexture(nil, "ARTWORK")
        line.icon:SetSize(ICON_SIZE, ICON_SIZE)
        line.icon:SetPoint("LEFT")
        line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)        -- without the icon's border
        line.time = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line.time:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
        lines[kind] = line
    end
    return line
end

local function Update()
    local now, shown = GetServerTime(), 0
    for _, kind in ipairs(KINDS) do
        local camp = ProfCalcCamp[kind]
        local left = camp and camp.ends - now or 0
        if left > 0 then
            local line = Line(kind)
            line.icon:SetTexture(camp.icon)
            line.time:SetFormattedText("%d:%02d", math.floor(left / 60), left % 60)
            line:SetPoint("TOP", 0, -shown * (ICON_SIZE + LINE_GAP))
            line:Show()
            shown = shown + 1
        else
            ProfCalcCamp[kind] = nil
            if lines[kind] then lines[kind]:Hide() end
        end
    end
    column:SetShown(shown > 0)
end

-- runs only while the column is shown
local wait = 0
column:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = 0.2
    Update()
end)

EventUtil.ContinueOnAddOnLoaded("ProfCalc", function()
    ProfCalcCamp = ProfCalcCamp or {}
    local events = CreateFrame("Frame")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:SetScript("OnEvent", function(_, _, _, _, spellID)
        -- the game may hide it from addons in combat; nothing can be placed then
        if issecretvalue and issecretvalue(spellID) then return end
        local placed = PlacedBy(spellID)
        if not placed then return end
        ProfCalcCamp[placed.kind] = {
            ends = GetServerTime() + placed.lasts,
            icon = C_Spell.GetSpellTexture(spellID),
        }
        Update()
    end)
    Update()
end)
