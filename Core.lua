local addonName, ns = ...

ns.title = C_AddOns.GetAddOnMetadata(addonName, "Title")
ns.modules = {}

local surnameSeparator = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

-- canaccessvalue raises for tainted callers, so the pcall reads a raise as no access.
function ns.CanAccess(value)
  if type(value) == "nil" then return true end
  local ok, accessible = pcall(canaccessvalue, value)
  return ok and accessible == true
end

-- A chat line reads "[Battleground Manager]: Sentence." with the title in Blizzard's link gold.
function ns.Print(message)
  DEFAULT_CHAT_FRAME:AddMessage(NORMAL_FONT_COLOR:WrapTextInColorCode("[" .. ns.title .. "]") .. ": " .. message)
end

function ns.ClassColor(classFile)
  return classFile and RAID_CLASS_COLORS[classFile] or NORMAL_FONT_COLOR
end

function ns.InBattleground()
  local _, instanceType = IsInInstance()
  return instanceType == "pvp"
end

-- We join the name as Blizzard's unit menu does (UnitPopupUtils.lua GetFullPlayerName) because a whisper needs the surname or realm to reach the right player.
function ns.UnitFullName(unit)
  if C_Secrets.ShouldUnitIdentityBeSecret(unit) then return nil end
  local name, second = UnitNameUnmodified(unit)
  if not name or name == "" then return nil end
  if not second or second == "" then return name end
  if RegionalUniqueNamesEnabled() then return name .. surnameSeparator .. second end
  if UnitRealmRelationship(unit) ~= LE_REALM_RELATION_SAME then return name .. "-" .. second end
  return name
end

-- { name, class } for a player unit other than you, or nil.
function ns.UnitPlayer(unit)
  if not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return nil end
  local name = ns.UnitFullName(unit)
  if not name then return nil end
  local _, classFile = UnitClass(unit)
  return { name = name, class = classFile }
end

local function ByName(a, b) return a.name < b.name end

-- Your group without you, sorted by name.
function ns.Roster()
  local players = {}
  local prefix = IsInRaid() and "raid" or "party"
  for index = 1, GetNumGroupMembers() do
    local player = ns.UnitPlayer(prefix .. index)
    if player then tinsert(players, player) end
  end
  table.sort(players, ByName)
  return players
end

-- A click on a player link opens the whisper in Blizzard's own code (SetItemRef, HandlePlayerLink), untainted.
function ns.PrintWhisperLinks(players)
  table.sort(players, ByName)
  local links = {}
  for index, player in ipairs(players) do
    links[index] = GetPlayerLink(player.name, "[" .. ns.ClassColor(player.class):WrapTextInColorCode(player.name) .. "]")
  end
  ns.Print(WHISPER .. " " .. table.concat(links, ", ") .. ".")
end

-- A clear frame over a bar takes the drag while the sample bars show. It never moves a bar in combat, because the enemy bar holds secure buttons.
function ns.MakeMovable(frame, key, default)
  local position = BattlegroundManagerDB[key] or default
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
  local mover = CreateFrame("Frame", nil, frame)
  mover:SetAllPoints()
  mover:SetFrameLevel(frame:GetFrameLevel() + 20)
  mover:EnableMouse(true)
  mover:RegisterForDrag("LeftButton")
  mover:SetScript("OnDragStart", function()
    if not InCombatLockdown() then frame:StartMoving() end
  end)
  mover:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    BattlegroundManagerDB[key] = { point, relativePoint, x, y }
  end)
  mover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip, ns.title)
    GameTooltip_AddInstructionLine(GameTooltip, "Drag to move this bar.")
    GameTooltip:Show()
  end)
  mover:SetScript("OnLeave", GameTooltip_Hide)
  mover:Hide()
  frame.mover = mover
end

function ns.Refresh()
  for _, module in ipairs(ns.modules) do module:Refresh() end
end

EventUtil.ContinueOnAddOnLoaded(addonName, function()
  BattlegroundManagerDB = BattlegroundManagerDB or {}
  for _, module in ipairs(ns.modules) do module:Init() end

  SLASH_BATTLEGROUNDMANAGER1 = "/bgm"
  SlashCmdList.BATTLEGROUNDMANAGER = function()
    ns.preview = not ns.preview
    ns.Print(ns.preview and "Showing sample bars. Drag them into place, then type /bgm again." or "Sample bars hidden.")
    ns.Refresh()
  end
end)
