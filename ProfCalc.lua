-- Bag and bank slots: the material an item most likely disenchants into, as a
-- small icon in the corner, and how many, e.g. 1-2. That comes from the VendorPrice
-- addon (Auction Magic): its table, corrected by what your own disenchants gave.
local ADDON = ...

local ICON_SIZE = 14

local BAG_FRAMES = { ContainerFrameCombinedBags }
for i = 1, 13 do
    BAG_FRAMES[#BAG_FRAMES + 1] = _G["ContainerFrame" .. i]
end
local BANK_PANEL = BankFrame and BankFrame.BankPanel

local marks = {}   -- slot button -> { icon, text }

local function Mark(button)
    local mark = marks[button]
    if not mark then
        mark = {
            icon = button:CreateTexture(nil, "OVERLAY", nil, 1),   -- over the quality border
            text = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall"),
        }
        mark.icon:SetSize(ICON_SIZE, ICON_SIZE)
        mark.icon:SetPoint("BOTTOMLEFT", 2, 2)
        mark.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        mark.text:SetDrawLayer("OVERLAY", 2)
        mark.text:SetPoint("LEFT", mark.icon, "RIGHT", 1, 0)
        marks[button] = mark
    end
    return mark
end

-- The game hands its slot buttons out anew, so a slot with nothing to show is cleared.
local function Paint(button, bag, slot)
    local info = bag and slot and C_Container.GetContainerItemInfo(bag, slot)
    local material, low, high
    if info then material, low, high = AuctionMagic_Disenchant(info.hyperlink) end
    if not material then
        local mark = marks[button]
        if mark then
            mark.icon:Hide()
            mark.text:Hide()
        end
        return
    end
    local mark = Mark(button)
    mark.icon:SetTexture(C_Item.GetItemIconByID(material))
    mark.text:SetText(low == high and low or (low .. "-" .. high))
    mark.icon:Show()
    mark.text:Show()
end

local function Refresh()
    for _, frame in ipairs(BAG_FRAMES) do
        if frame:IsVisible() then
            for _, button in frame:EnumerateValidItems() do
                Paint(button, button:GetBagID(), button:GetID())
            end
        end
    end
    if BANK_PANEL and BANK_PANEL:IsVisible() then
        for button in BANK_PANEL:EnumerateValidItems() do
            Paint(button, button:GetBankTabID(), button:GetContainerSlotID())
        end
    end
end

-- Once per frame at most, after the game has finished updating its buttons.
local waiting = false
local function Queue()
    if waiting then return end
    waiting = true
    C_Timer.After(0, function()
        waiting = false
        Refresh()
    end)
end

for _, frame in ipairs(BAG_FRAMES) do frame:HookScript("OnShow", Queue) end
if BANK_PANEL then
    BANK_PANEL:HookScript("OnShow", Queue)
    EventRegistry:RegisterCallback("BankPanelMixin.PageSelected", Queue, ADDON)
end

-- the game calls this for every slot it redraws
if SetItemButtonQuality then
    hooksecurefunc("SetItemButtonQuality", function(button)
        if button and (button.GetBagID or button.GetBankTabID) then Queue() end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")   -- an item we had to ask for
events:SetScript("OnEvent", Queue)
