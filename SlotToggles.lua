-- Checkboxes on the character window's gear slots while a set is being made or
-- edited in the Equipment Manager: checked slots belong to the set, unchecked ones
-- are ignored. Does the same as the "ignore this slot" choice in each slot's flyout.

local SLOT_NAMES = {
    "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist",
    "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1",
    "MainHand", "SecondaryHand", "Ranged",
}

-- The dropdown's choices. Shirt and tabard don't count towards "All slots" being
-- checked, because the game leaves them out of new sets.
local GROUPS = {
    { text = "All slots", slots = SLOT_NAMES, optional = { Shirt = true, Tabard = true } },
    { text = "Trinkets", slots = { "Trinket0", "Trinket1" } },
    { text = "Weapon, shield and ranged", slots = { "MainHand", "SecondaryHand", "Ranged" } },
}

local pane = PaperDollFrame and PaperDollFrame.EquipmentManagerPane
local popup = GearManagerPopupFrame
if not (pane and popup) then return end

local checks = {} -- gear slot button -> its checkbox

-- Shown and hidden with the Equipment Manager.
local overlay = CreateFrame("Frame", nil, pane)
overlay:SetAllPoints()
overlay:Hide()

local function SetSlotUsed(slot, used)
    if used then
        C_EquipmentSet.UnignoreSlotForSave(slot:GetID())
    else
        C_EquipmentSet.IgnoreSlotForSave(slot:GetID())
    end
    -- What the game's own flyout reads and draws.
    slot.ignored = not used or nil
    if slot.ignoreTexture then slot.ignoreTexture:SetShown(not used) end
    checks[slot]:SetChecked(used)
    if pane.selectedSetID then pane.SaveSet:Enable() end
end

local function GetSlot(name)
    return _G["Character" .. name .. "Slot"]
end

local function IsGroupUsed(group)
    for _, name in ipairs(group.slots) do
        local slot = GetSlot(name)
        if slot and slot.ignored and not (group.optional and group.optional[name]) then
            return false
        end
    end
    return true
end

local function ToggleGroup(group)
    if not overlay:IsShown() then return end
    local used = not IsGroupUsed(group)
    for _, name in ipairs(group.slots) do
        local slot = GetSlot(name)
        if slot then SetSlotUsed(slot, used) end
    end
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self:GetChecked() then
        GameTooltip:SetText("In this set", 1, 1, 1)
        GameTooltip:AddLine("Click to ignore this slot")
    else
        GameTooltip:SetText("Ignored", 1, 1, 1)
        GameTooltip:AddLine("Click to use this slot in the set")
    end
    GameTooltip:Show()
end

local function CreateCheck(slot)
    local check = CreateFrame("CheckButton", nil, overlay)
    check:SetSize(20, 20)
    check:SetPoint("TOPLEFT", slot, "TOPLEFT", -3, 3)
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetScript("OnClick", function(self)
        SetSlotUsed(slot, self:GetChecked())
        ShowTooltip(self)
    end)
    check:SetScript("OnEnter", ShowTooltip)
    check:SetScript("OnLeave", GameTooltip_Hide)
    return check
end

for _, name in ipairs(SLOT_NAMES) do
    local slot = GetSlot(name)
    if slot then checks[slot] = CreateCheck(slot) end
end

-- The dropdown, at the right end of the level and class line.
local menuButton = CreateFrame("DropdownButton", nil, overlay)
menuButton:SetSize(24, 24)
menuButton:SetPoint("BOTTOMRIGHT", CharacterHandsSlot, "TOPRIGHT", -18, 28)
menuButton:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
menuButton:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
menuButton:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
local checkMark = menuButton:CreateTexture(nil, "OVERLAY")
checkMark:SetAllPoints()
checkMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
menuButton:SetMenuAnchor(AnchorUtil.CreateAnchor("TOPRIGHT", menuButton, "BOTTOMRIGHT", 0, -2))
menuButton:SetupMenu(function(_, root)
    root:CreateTitle("Slots in this set")
    for _, group in ipairs(GROUPS) do
        root:CreateCheckbox(group.text, IsGroupUsed, ToggleGroup, group)
    end
end)
menuButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Slots in this set", 1, 1, 1)
    GameTooltip:AddLine("Include or ignore several slots at once")
    GameTooltip:Show()
end)
menuButton:HookScript("OnLeave", GameTooltip_Hide)
overlay:HookScript("OnHide", function() menuButton:CloseMenu() end)

-- Lines up with the right-hand column of slots, or sits beside the game's arrow that
-- hides the details pane when that is on the same line. Other addons may move all three.
local function PlaceMenuButton()
    local right, slotTop = CharacterHandsSlot:GetRight(), CharacterHandsSlot:GetTop()
    local center = CharacterLevelText and CharacterLevelText:GetCenter()
    if not (right and slotTop and center) then return end
    local arrow = CharacterFrame.RightPaneToggleButton
    if arrow and arrow:IsShown() and (arrow:GetTop() or 0) > slotTop then
        right = arrow:GetLeft() - 2
    end
    menuButton:ClearAllPoints()
    menuButton:SetPoint("RIGHT", CharacterLevelText, "CENTER", right - center, 0)
end

local function RaiseAbove(frame, slot)
    frame:SetFrameStrata(slot:GetFrameStrata())
    frame:SetFrameLevel(slot:GetFrameLevel() + 10)
end

-- Only while a set is selected or a new one is being made, like the flyout's choice.
local function UpdateShown()
    local editing = pane.selectedSetID ~= nil or popup:IsShown()
    if editing then
        for slot, check in pairs(checks) do
            RaiseAbove(check, slot)
            check:SetChecked(not slot.ignored)
        end
        RaiseAbove(menuButton, CharacterHandsSlot)
        PlaceMenuButton()
    end
    overlay:SetShown(editing)
end

hooksecurefunc("PaperDollEquipmentManagerPane_Update", UpdateShown)
popup:HookScript("OnShow", UpdateShown)
popup:HookScript("OnHide", UpdateShown)

-- The game calls this after each change to a slot's ignored state.
hooksecurefunc("PaperDollItemSlotButton_Update", function(slot)
    local check = checks[slot]
    if check then check:SetChecked(not slot.ignored) end
end)
