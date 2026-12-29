-- Equip Set Bar: one button for each set in the game's Equipment Manager.
--
-- The buttons are secure, so a click in combat still swaps what the game allows
-- (weapons). The price is that the bar can't be moved, resized or rebuilt in
-- combat; Update() waits for combat to end.
--
-- Don't call C_EquipmentSet.GetItemLocations here: it can crash the WoW Forever client.

local QUESTION_MARK = 134400
local SPACING = 4
local SIZES = { { "Small", 28 }, { "Medium", 36 }, { "Large", 46 } }
local DEFAULTS = { locked = false, vertical = false, showNames = true, size = 36 }

local db
local buttons = {}
local numShown = 0
local pendingSetID   -- set clicked in combat, finished once combat ends
local needsUpdate    -- a rebuild was asked for in combat
local moving

local function Print(text)
    print("|cff33ccffEquip Set Bar:|r " .. text)
end

local bar = CreateFrame("Frame", "EquipSetBarFrame", UIParent)
bar:SetMovable(true)
bar:SetClampedToScreen(true)
bar:SetFrameStrata("MEDIUM")
bar:Hide()

-- Lies over the buttons while the bar is unlocked. Not a child of the bar, so it
-- can be shown and hidden in combat.
local mover = CreateFrame("Frame", nil, UIParent)
mover:SetFrameStrata("HIGH")
mover:SetAllPoints(bar)
mover:EnableMouse(true)
mover:RegisterForDrag("LeftButton")
mover:Hide()

local moverFill = mover:CreateTexture(nil, "BACKGROUND")
moverFill:SetAllPoints()
moverFill:SetColorTexture(0.2, 0.8, 1, 0.35)

local moverText = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
moverText:SetPoint("BOTTOM", mover, "TOP", 0, 4)
moverText:SetText("Equip Set Bar\nDrag to move, right-click to lock")

-------------------------------------------------------------------------------
-- Position
-------------------------------------------------------------------------------

local function RestorePosition()
    bar:ClearAllPoints()
    if db.left and db.top then
        bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.left, db.top)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    end
end

local function StopMoving()
    if not moving then return end
    moving = false
    bar:StopMovingOrSizing()
    bar:SetUserPlaced(false)
    -- Kept by the top left corner, so the bar stays put when sets are added.
    db.left, db.top = bar:GetLeft(), bar:GetTop()
    RestorePosition()
end

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------

-- Slots whose items can trade places and still be the same set.
local PAIRED_SLOTS = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }

-- Whether every item of a set is worn. The game's own isEquipped flag is only true
-- for the set put on last, so sets worn together (armor and weapons) are found by
-- comparing items. Slots the set ignores don't count.
local function IsSetWorn(setID)
    local _, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setID)
    if isEquipped then return true end
    local items = C_EquipmentSet.GetItemIDs(setID)
    if not items then return false end
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID) or {}

    local function Wants(slot)
        local itemID = items[slot]
        if itemID and itemID > 0 and not ignored[slot] then return itemID end
    end
    local function Matches(slot, wornSlot)
        local itemID = Wants(slot)
        return not itemID or GetInventoryItemID("player", wornSlot) == itemID
    end

    local hasItems = false
    for slot in pairs(items) do
        if Wants(slot) then
            hasItems = true
            local other = PAIRED_SLOTS[slot]
            if not Matches(slot, slot) or (other and not Matches(other, other)) then
                if not (other and Matches(slot, other) and Matches(other, slot)) then
                    return false
                end
            end
        end
    end
    return hasItems
end

-- What the buttons look like: allowed at any time, combat included.
local function RefreshState()
    for i = 1, numShown do
        local button = buttons[i]
        local name, icon, _, _, _, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(button.setID)
        if name then
            local isWorn = IsSetWorn(button.setID)
            button.icon:SetTexture(icon or QUESTION_MARK)
            if numLost and numLost > 0 then
                button.icon:SetVertexColor(1, 0.4, 0.4)
            else
                button.icon:SetVertexColor(1, 1, 1)
            end
            button.equipped:SetShown(isWorn)
            button.pending:SetShown(button.setID == pendingSetID and not isWorn)
        end
    end
end

local function ShowTooltip(button)
    local name, _, _, _, numItems, numEquipped, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(button.setID)
    if not name then return end
    local isWorn = IsSetWorn(button.setID)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(name, 1, 1, 1)
    if isWorn then
        GameTooltip:AddLine("Equipped", 0.2, 1, 0.2)
    else
        GameTooltip:AddLine(("%d of %d items equipped"):format(numEquipped or 0, numItems or 0))
    end
    if numLost and numLost > 0 then
        GameTooltip:AddLine(("%d missing (maybe in your bank)"):format(numLost), 1, 0.3, 0.3)
    end
    if button.setID == pendingSetID and not isWorn then
        GameTooltip:AddLine("Will be equipped after combat", 1, 0.8, 0)
    end
    GameTooltip:AddLine("Click to equip, right-click for options", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local ShowMenu

local function OnPostClick(self, mouseButton)
    if mouseButton == "RightButton" then
        ShowMenu(self)
    elseif mouseButton == "LeftButton" then
        -- The secure click has already equipped what it could.
        pendingSetID = InCombatLockdown() and self.setID or nil
        RefreshState()
    end
end

local function CreateBorder(button, r, g, b)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    border:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    border:SetBlendMode("ADD")
    border:SetVertexColor(r, g, b)
    border:Hide()
    return border
end

local function CreateButton(index)
    local button = CreateFrame("Button", "EquipSetBarButton" .. index, bar, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type1", "equipmentset")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.8)

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("TOPLEFT", 1, -1)
    button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    button.equipped = CreateBorder(button, 0.3, 1, 0.3)
    button.pending = CreateBorder(button, 1, 0.7, 0)

    button.name = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    button.name:SetPoint("BOTTOMLEFT", 1, 2)
    button.name:SetPoint("BOTTOMRIGHT", -1, 2)
    button.name:SetWordWrap(false)

    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    button:SetScript("PostClick", OnPostClick)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

-- Rebuilds the bar from the Equipment Manager's sets and the options.
local function Update()
    if not db then return end
    if InCombatLockdown() then
        needsUpdate = true
        RefreshState()
        return
    end
    needsUpdate = false

    numShown = 0
    for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
        local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
        if name then
            numShown = numShown + 1
            local button = buttons[numShown]
            if not button then
                button = CreateButton(numShown)
                buttons[numShown] = button
            end
            local offset = (numShown - 1) * (db.size + SPACING)
            button.setID = setID
            button:SetAttribute("equipmentset", name)
            button:SetSize(db.size, db.size)
            button:ClearAllPoints()
            if db.vertical then
                button:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -offset)
            else
                button:SetPoint("TOPLEFT", bar, "TOPLEFT", offset, 0)
            end
            button.name:SetText(name)
            button.name:SetShown(db.showNames)
            button:Show()
        end
    end
    for i = numShown + 1, #buttons do
        buttons[i]:Hide()
    end

    -- With no sets the bar keeps room for one button, so it can still be placed.
    local count = math.max(numShown, 1)
    local length = count * db.size + (count - 1) * SPACING
    if db.vertical then
        bar:SetSize(db.size, length)
    else
        bar:SetSize(length, db.size)
    end
    bar:SetShown(numShown > 0)
    mover:SetShown(not db.locked)
    RefreshState()
end

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------

local function SetOption(key, value)
    db[key] = value
    if InCombatLockdown() then
        Print("the bar will change when combat ends.")
    end
    Update()
end

local function ToggleLock()
    SetOption("locked", not db.locked)
end

function ShowMenu(owner)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Equip Set Bar")
        root:CreateCheckbox("Lock position", function() return db.locked end, ToggleLock)
        root:CreateCheckbox("Vertical", function() return db.vertical end,
            function() SetOption("vertical", not db.vertical) end)
        root:CreateCheckbox("Show set names", function() return db.showNames end,
            function() SetOption("showNames", not db.showNames) end)
        local sizes = root:CreateButton("Button size")
        for _, entry in ipairs(SIZES) do
            sizes:CreateRadio(entry[1], function(size) return db.size == size end,
                function(size) SetOption("size", size) end, entry[2])
        end
    end)
end

mover:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    moving = true
    bar:StartMoving()
end)
mover:SetScript("OnDragStop", StopMoving)
mover:SetScript("OnMouseUp", function(_, mouseButton)
    if mouseButton == "RightButton" then
        ToggleLock()
        Print("locked. Right-click a button for options, or type /esb to unlock.")
    end
end)

SLASH_EQUIPSETBAR1 = "/esb"
SLASH_EQUIPSETBAR2 = "/equipsetbar"
SlashCmdList.EQUIPSETBAR = function(message)
    if not db then return end
    local command = strtrim(message or ""):lower()
    if command == "" or command == "lock" or command == "unlock" then
        if command == "" then
            ToggleLock()
        else
            SetOption("locked", command == "lock")
        end
        Print(db.locked and "locked." or "unlocked. Drag it, then right-click it to lock.")
    elseif command == "options" then
        ShowMenu(UIParent)
    elseif command == "reset" then
        if InCombatLockdown() then
            Print("can't be moved in combat.")
            return
        end
        db.left, db.top = nil, nil
        RestorePosition()
        Print("position reset.")
    else
        Print("/esb (lock or unlock), /esb options, /esb reset")
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local function EquipPending()
    local setID = pendingSetID
    pendingSetID = nil
    if not setID then return end
    if C_EquipmentSet.GetEquipmentSetInfo(setID) and not IsSetWorn(setID) then
        C_EquipmentSet.UseEquipmentSet(setID)
    end
end

local handlers = {}

function handlers.ADDON_LOADED(addonName)
    if addonName ~= "EquipSetBar" then return end
    bar:UnregisterEvent("ADDON_LOADED")
    EquipSetBarDB = EquipSetBarDB or {}
    db = EquipSetBarDB
    for key, value in pairs(DEFAULTS) do
        if db[key] == nil then db[key] = value end
    end
end

function handlers.PLAYER_LOGIN()
    RestorePosition()
    Update()
end

-- Fires just before the combat lockdown starts, so the bar can still be let go.
function handlers.PLAYER_REGEN_DISABLED()
    StopMoving()
    mover:Hide()
end

function handlers.PLAYER_REGEN_ENABLED()
    EquipPending()
    if needsUpdate then
        Update()
    else
        mover:SetShown(not db.locked)
        RefreshState()
    end
end

handlers.PLAYER_ENTERING_WORLD = Update
handlers.EQUIPMENT_SETS_CHANGED = Update
handlers.EQUIPMENT_SWAP_FINISHED = RefreshState
handlers.PLAYER_EQUIPMENT_CHANGED = RefreshState
handlers.BAG_UPDATE_DELAYED = RefreshState

for event in pairs(handlers) do
    bar:RegisterEvent(event)
end
bar:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
