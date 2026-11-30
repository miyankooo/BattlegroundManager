-- A left click on group members' dots on the battlefield map (Shift+M) opens a small menu at the cursor.
-- Every button in it is a link on InlineHyperlinkFrameTemplate, so the click runs Blizzard's own link handler
-- and opens the whisper box untainted, even in a battleground's chat lockdown. Addon code never opens the box or
-- sends: ChatFrameUtil.SendTell from here would taint the box, and C_ChatInfo.SendChatMessage is refused in a
-- battleground (ADDON_ACTION_BLOCKED, seen on 1.60.1).
-- Whisper lists the players under the cursor. Each name is a player link, whose handler opens a whisper to them
-- (ItemRefHandlers.lua HandlePlayerLink).
-- Send Message lists the current battleground's messages while one player is under the cursor. Each is a
-- channel link, whose handler opens the chat box on its text (ItemRefHandlersShared.lua, the Channel handler,
-- OpenChat("/" .. chatType)), here the whisper command Blizzard's own SendTell writes: the box shows the whisper
-- with the message typed, and Enter sends it.

-- Messages per battleground, keyed by GetInstanceInfo's instanceID (the Map table's ID). Place names are each
-- battleground's own areas in AreaTable, checked on 1.60.1.71139. No colons: the Channel handler splits its link
-- data at them.
local MESSAGES = {
  [489] = { -- Warsong Gulch
    "Go to Silverwing Hold.",
    "Go to Warsong Lumber Mill.",
    "Go to midfield.",
    "Escort our flag carrier.",
  },
  [529] = { -- Arathi Basin
    "Go to Stables.",
    "Go to Blacksmith.",
    "Go to Lumber Mill.",
    "Go to Gold Mine.",
    "Go to Farm.",
  },
  [30] = { -- Alterac Valley
    "Go to Dun Baldar.",
    "Go to Stormpike Graveyard.",
    "Go to Stonehearth Graveyard.",
    "Go to Snowfall Graveyard.",
    "Go to Field of Strife.",
    "Go to Iceblood Graveyard.",
    "Go to Frostwolf Graveyard.",
    "Go to Frostwolf Keep.",
  },
  [2997] = { -- Darkspear Islands
    "Go to Ruins.",
    "Go to Camp.",
    "Go to Shipwreck Cove.",
    "Go to Abandoned Tower.",
  },
}

local PAD, GAP, ROW, HEADING, SECTION = 8, 8, 24, 16, 24
local surnameSeparator = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
-- The forced character whisper (/cw on 1.60.1) without its slash, which the Channel handler puts back.
local whisperCommand = SLASH_WHISPER1:sub(2)

local function CanAccess(value)
  if type(value) == "nil" then return true end
  local ok, accessible = pcall(canaccessvalue, value)
  return ok and accessible == true
end

-- The unit's name in Blizzard's own whisper form (Mainline/UnitPopupUtils.lua GetFullPlayerName), or nil when
-- the client hides it.
local function UnitFullName(unit)
  if C_Secrets.ShouldUnitIdentityBeSecret(unit) then return nil end

  local name, second = UnitNameUnmodified(unit)
  if not CanAccess(name) or not CanAccess(second) then return nil end
  if not name or name == "" then return nil end
  if not second or second == "" then return name end
  if RegionalUniqueNamesEnabled() then return name .. surnameSeparator .. second end
  if UnitRealmRelationship(unit) ~= LE_REALM_RELATION_SAME then return name .. "-" .. second end
  return name
end

local popup, whisperTitle, messageTitle
local whisperButtons, messageButtons, names = {}, {}, {}

local function HidePopup()
  popup:Hide()
end

local function ShowTooltip(button, title, note, instruction)
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  GameTooltip_SetTitle(GameTooltip, title)
  if note then GameTooltip_AddNormalLine(GameTooltip, note) end
  GameTooltip_AddInstructionLine(GameTooltip, instruction)
  GameTooltip:Show()
end

-- A link catches clicks on its own text only, so a clear copy of it in Game30Font covers the whole face.
local function CreateLinkButton(onEnter)
  local button = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate, InlineHyperlinkFrameTemplate")
  button:SetHeight(ROW)
  button:SetScript("OnHyperlinkEnter", nil)
  button:SetScript("OnHyperlinkLeave", nil)
  button:SetScript("OnEnter", onEnter)
  button:SetScript("OnLeave", GameTooltip_Hide)
  -- Only a left click reaches the link: any other press closes the menu before its release, since a right click
  -- on a channel link opens Blizzard's channel menu, which errors on a chat type it does not know
  -- (ChatFrameUtil.lua GetColoredChatName). A left click hides it a frame later, after the link's own handler.
  button:HookScript("OnMouseDown", function(_, mouseButton)
    if mouseButton ~= "LeftButton" then HidePopup() end
  end)
  button:HookScript("OnMouseUp", function() C_Timer.After(0, HidePopup) end)

  button.cover = button:CreateFontString(nil, "OVERLAY", "Game30Font")
  button.cover:SetPoint("CENTER")
  button.cover:SetAlpha(0)
  button.cover:SetText("M")
  button.coverCharWidth = math.max(1, button.cover:GetStringWidth())
  return button
end

local function CreateWhisperButton()
  return CreateLinkButton(function(self) ShowTooltip(self, self.name, nil, "Click to whisper.") end)
end

local function CreateMessageButton()
  return CreateLinkButton(function(self)
    ShowTooltip(self, self.message, "Opens a whisper to " .. self.name .. " with this text.",
      "Click, then press Enter to send.")
  end)
end

local function PlayerLink(name)
  return function(display) return GetPlayerLink(name, display) end
end

local function MessageLink(name, message)
  local command = whisperCommand .. " " .. name .. " " .. message
  return function(display) return LinkUtil.FormatLink(LinkTypes.Channel, display, command) end
end

-- Stacks one titled column of link buttons from y down. setup(button, i) returns the button's label and its link
-- maker. Returns the new y and the widest button fit to text: the text plus UIPanelButtonTemplate's 40
-- (SecureUIPanelTemplates.xml:42), on the grid.
local function StackColumn(title, buttons, create, count, setup, y)
  title:SetPoint("TOPLEFT", PAD, -y)
  title:Show()
  y = y + HEADING
  local width = 64
  for i = 1, count do
    local button = buttons[i] or create()
    buttons[i] = button
    local label, makeLink = setup(button, i)
    button.makeLink = makeLink
    button:SetText(makeLink(label))
    button:SetPoint("TOPLEFT", PAD, -(y + GAP))
    button:Show()
    y = y + GAP + ROW
    width = math.max(width, math.ceil((button:GetFontString():GetStringWidth() + 40) / 8) * 8)
  end
  for i = count + 1, #buttons do
    buttons[i]:Hide()
  end
  return y, width
end

local function FitCovers(buttons, count, width)
  for i = 1, count do
    local button = buttons[i]
    button:SetWidth(width)
    button.cover:SetText(button.makeLink(("M"):rep(math.ceil(width / button.coverCharWidth))))
  end
end

-- A whisper goes to one player, so the messages show while one player is under the cursor.
local function ShowPopup()
  local messages = #names == 1 and MESSAGES[select(8, GetInstanceInfo())] or {}

  local y, width = StackColumn(whisperTitle, whisperButtons, CreateWhisperButton, #names, function(button, i)
    button.name = names[i]
    return names[i], PlayerLink(names[i])
  end, PAD)

  messageTitle:Hide()
  for _, button in ipairs(messageButtons) do
    button:Hide()
  end
  if #messages > 0 then
    local messageWidth
    y, messageWidth = StackColumn(messageTitle, messageButtons, CreateMessageButton, #messages, function(button, i)
      button.name, button.message = names[1], messages[i]
      return messages[i], MessageLink(names[1], messages[i])
    end, y + SECTION)
    width = math.max(width, messageWidth)
  end

  FitCovers(whisperButtons, #names, width)
  FitCovers(messageButtons, #messages, width)

  popup:SetSize(width + 2 * PAD, y + PAD)
  local x, cursorY = GetCursorPosition()
  local scale = popup:GetEffectiveScale()
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, cursorY / scale)
  popup:Show()
end

local function CreatePopup()
  popup = CreateFrame("Frame", "mBGPopup", BattlefieldMapFrame, "TooltipBackdropTemplate")
  popup:SetFrameStrata("DIALOG")
  popup:SetToplevel(true)
  popup:SetClampedToScreen(true)
  popup:EnableMouse(true)
  popup:Hide()
  tinsert(UISpecialFrames, "mBGPopup")

  whisperTitle = popup:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  whisperTitle:SetHeight(HEADING)
  whisperTitle:SetText(WHISPER)
  messageTitle = popup:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  messageTitle:SetHeight(HEADING)
  messageTitle:SetText(SEND_MESSAGE)

  -- A click anywhere outside closes the menu, as Blizzard's context menus do.
  popup:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
  popup:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
  popup:SetScript("OnEvent", function(self)
    if not self:IsMouseOver() then self:Hide() end
  end)
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_BattlefieldMap", function()
  CreatePopup()

  BattlefieldMapFrame:AddCanvasClickHandler(function(_, button)
    if button ~= "LeftButton" then return false end

    -- The dots are one GroupMembersPinTemplate frame, which tracks the units under the cursor, as Blizzard's
    -- right-click Report AFK menu reads them (GroupMembersDataProvider.lua OnCanvasClicked).
    local pin = BattlefieldMapFrame.groupMembersDataProvider.pin
    wipe(names)
    for unit in pairs(pin:GetCurrentMouseOverUnits()) do
      if not pin:IsMouseOverUnitExcluded(unit) then
        local name = UnitFullName(unit)
        if name then tinsert(names, name) end
      end
    end
    if #names == 0 then return false end

    table.sort(names)
    ShowPopup()
    return true
  end)
end)
