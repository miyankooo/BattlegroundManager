-- A small WoW Forever client mock for Battleground Manager's tests (Lua 5.1).
-- It models the rules that matter here: secret values, secure frames frozen in combat, chat-box taint and the APIs the addon calls.
local M = { chat = {}, taint = {}, blocked = {}, timers = {}, tickers = {}, sounds = {}, frames = {}, loaders = {} }
M.state = {
  time = 100, combat = false, instanceType = "none", raid = false, numGroup = 0, units = {},
  scores = {}, myFaction = 0, queues = {}, mouseOver = {}, dialogShown = false,
}

-- Secrets: any use but type(), issecretvalue and passing them on raises.
local SECRET_MT = {}
local function boom() error("attempt to use a secret value", 2) end
for _, key in ipairs({ "__index", "__newindex", "__concat", "__len", "__lt", "__le", "__call", "__eq" }) do SECRET_MT[key] = boom end
local SECRET_KIND = setmetatable({}, { __mode = "k" })
RAWTYPE = RAWTYPE or type
local rawtype = RAWTYPE
function M.secret(kind)
  local value = setmetatable({}, SECRET_MT)
  SECRET_KIND[value] = kind or "string"
  return value
end
local function isSecret(value) return rawtype(value) == "table" and SECRET_KIND[value] ~= nil end
type = function(value) if isSecret(value) then return SECRET_KIND[value] end return rawtype(value) end
function issecretvalue(value) return isSecret(value) end
function canaccessvalue(value) return not isSecret(value) end

-- Frames
local Frame = {}
Frame.__index = Frame
local function newFrame(kind, name, parent, template)
  local frame = setmetatable({ kind = kind, name = name, parent = parent, template = template or "",
    scripts = {}, hooks = {}, shown = true, text = "", events = {}, children = {}, attributes = {},
    secure = (template or ""):find("Secure", 1, true) ~= nil }, Frame)
  if parent then table.insert(parent.children, frame) end
  return frame
end
local function protectedTree(frame)
  if frame.secure then return true end
  for _, child in ipairs(frame.children) do if protectedTree(child) then return true end end
  return false
end
function Frame:SetScript(script, fn) self.scripts[script] = fn end
function Frame:GetScript(script) return self.scripts[script] end
function Frame:HookScript(script, fn) self.hooks[script] = self.hooks[script] or {}; table.insert(self.hooks[script], fn) end
function Frame:Fire(script, ...)
  if self.scripts[script] then self.scripts[script](self, ...) end
  for _, hook in ipairs(self.hooks[script] or {}) do hook(self, ...) end
end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:RegisterUnitEvent(event, ...)
  self.events[event] = true
  self.unitFilter = self.unitFilter or {}
  local units = {}
  for _, unit in ipairs({ ... }) do units[unit] = true end
  self.unitFilter[event] = units
end
function Frame:SetText(text) self.text = text or "" end
function Frame:GetText() return self.text end
function Frame:GetStringWidth() return 20 end
function Frame:SetPoint(...) self.point = { ... } end
function Frame:GetPoint() return unpack(self.point or {}) end
function Frame:ClearAllPoints() self.point = nil end
function Frame:SetSize(width, height) self.width, self.height = width, height end
function Frame:SetHeight(height) self.height = height end
function Frame:SetAttribute(key, value) self.attributes[key] = value end
function Frame:GetAttribute(key) return self.attributes[key] end
function Frame:SetAlpha(alpha) self.alpha = alpha end
function Frame:SetMinMaxValues(low, high) self.min, self.max = low, high end
function Frame:SetValue(value) self.value = value end
function Frame:SetStatusBarColor(r, g, b) self.color = { r, g, b } end
function Frame:SetAtlas(atlas) self.atlas = atlas end
function Frame:GetFrameLevel() return 1 end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:CreateTexture() return newFrame("Texture", nil, self) end
function Frame:CreateFontString() return newFrame("FontString", nil, self) end
function Frame:SetFillPercent(percent) self.fill = percent end
function Frame:SetFillTextureByColorType(colorType) self.fillColor = colorType end
for _, method in ipairs({ "SetMovable", "SetClampedToScreen", "SetAllPoints", "SetFrameLevel", "EnableMouse",
  "RegisterForDrag", "RegisterForClicks", "SetTexture", "SetStatusBarTexture", "SetJustifyH", "SetWordWrap",
  "SetFrameStrata" }) do
  Frame[method] = function() end
end
-- Secure frames and frames that hold them refuse these in combat, as ADDON_ACTION_BLOCKED.
for _, method in ipairs({ "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetSize", "SetHeight", "StartMoving", "SetAttribute" }) do
  local original = Frame[method]
  Frame[method] = function(self, ...)
    local refused = M.state.combat and (method == "SetAttribute" and self.secure or method ~= "SetAttribute" and protectedTree(self))
    if refused then
      table.insert(M.blocked, method .. " on " .. tostring(self.name or self.kind))
      return
    end
    return original(self, ...)
  end
end

function CreateFrame(kind, name, parent, template)
  local frame = newFrame(kind, name, parent, template)
  if name then _G[name] = frame end
  table.insert(M.frames, frame)
  return frame
end

function M.fireEvent(event, ...)
  local unit = ...
  for _, frame in ipairs(M.frames) do
    local filter = frame.unitFilter and frame.unitFilter[event]
    if frame.events[event] and (not filter or filter[unit]) then frame:Fire("OnEvent", event, ...) end
  end
end

-- Addon loading
EventUtil = { ContinueOnAddOnLoaded = function(addon, fn) M.loaders[addon] = M.loaders[addon] or {}; table.insert(M.loaders[addon], fn) end }
function M.loadAddOn(addon) for _, fn in ipairs(M.loaders[addon] or {}) do fn() end end
C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Title" then return "Battleground Manager" end end }
SlashCmdList = {}
tinsert = table.insert
wipe = function(t) for key in pairs(t) do t[key] = nil end return t end

-- Colours
local Color = {}
Color.__index = Color
local function color(r, g, b, hex) return setmetatable({ r = r, g = g, b = b, hex = hex }, Color) end
function Color:WrapTextInColorCode(text) return "|c" .. self.hex .. text .. "|r" end
function Color:GetRGB() return self.r, self.g, self.b end
NORMAL_FONT_COLOR = color(1, 0.82, 0, "ffffd200")
HIGHLIGHT_FONT_COLOR = color(1, 1, 1, "ffffffff")
RAID_CLASS_COLORS = {}
for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
  RAID_CLASS_COLORS[class] = color(0.5, 0.5, 0.5, "ff" .. class:lower())
end
PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, ENERGY = { r = 1, g = 1, b = 0 } }

-- Strings
WHISPER, UNKNOWN, SPECIALIZATION = "Whisper", "Unknown", "Specialization"
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
function GetPlayerLink(name, text) return "|Hplayer:" .. name .. "|h" .. text .. "|h" end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) table.insert(M.chat, message) end }

-- Tooltip
M.tooltip = {}
GameTooltip = { SetOwner = function() M.tooltip = {} end, Show = function() end, Hide = function() end }
function GameTooltip_SetTitle(_, text) table.insert(M.tooltip, text) end
function GameTooltip_AddInstructionLine(_, text) table.insert(M.tooltip, text) end
function GameTooltip_AddColoredDoubleLine(_, left, right) table.insert(M.tooltip, left .. ": " .. right) end
function GameTooltip_Hide() end
function GetIconForRole(role) return "UI-LFG-RoleIcon-" .. role end

-- Units: { name, surname, class, enemy, secretIdentity, npc }
local function U(unit) return M.state.units[unit] end
function UnitExists(unit) return U(unit) ~= nil end
function UnitIsPlayer(unit) return U(unit) ~= nil and not U(unit).npc end
function UnitIsUnit(a, b) return a == b end
function UnitClass(unit) local u = U(unit); if u then return u.class, u.class end end
function UnitNameUnmodified(unit)
  local u = U(unit)
  if not u then return nil end
  if u.secretIdentity then return M.secret(), M.secret() end
  return u.name, u.surname or ""
end
C_Secrets = { ShouldUnitIdentityBeSecret = function(unit) local u = U(unit); return u ~= nil and u.secretIdentity == true end }
function RegionalUniqueNamesEnabled() return true end
LE_REALM_RELATION_SAME = 1
function UnitRealmRelationship() return LE_REALM_RELATION_SAME end
function IsInRaid() return M.state.raid end
function GetNumGroupMembers() return M.state.numGroup end
function IsInInstance() return M.state.instanceType ~= "none", M.state.instanceType end
-- Enemy health and power are secret; a token marked restricted raises, as UnitTokenPvPRestrictedForAddOns may.
local function Stat(unit)
  local u = U(unit)
  if u and u.restricted then error("restricted unit token") end
  return M.secret("number")
end
UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax = Stat, Stat, Stat, Stat

-- Specs
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local SPECS = {
  PRIEST = { { "Discipline", "HEALER" }, { "Holy", "HEALER" }, { "Shadow", "DAMAGER" } },
  PALADIN = { { "Holy", "HEALER" }, { "Protection", "TANK" }, { "Retribution", "DAMAGER" } },
  SHAMAN = { { "Elemental", "DAMAGER" }, { "Enhancement", "DAMAGER" }, { "Restoration", "HEALER" } },
  DRUID = { { "Balance", "DAMAGER" }, { "Feral", "DAMAGER" }, { "Restoration", "HEALER" } },
  ROGUE = { { "Assassination", "DAMAGER" }, { "Combat", "DAMAGER" }, { "Subtlety", "DAMAGER" } },
}
function GetNumClasses() return #CLASSES end
function GetClassInfo(id) return CLASSES[id], CLASSES[id], id end
function GetNumSpecializationsForClassID(id) return SPECS[CLASSES[id]] and #SPECS[CLASSES[id]] or 0 end
function GetSpecializationInfoForClassID(id, index) local spec = SPECS[CLASSES[id]][index]; return id * 10 + index, spec[1], "", 0, spec[2] end

-- Scoreboard: name, class and faction stay readable; talentSpec turns secret in a match.
function GetNumBattlefieldScores() return #M.state.scores end
function RequestBattlefieldScoreData() M.state.scoreRequests = (M.state.scoreRequests or 0) + 1 end
function GetBattlefieldArenaFaction() return M.state.myFaction end
C_PvP = { GetScoreInfo = function(index)
  local score = M.state.scores[index]
  if not score then return nil end
  local info = {}
  for key, value in pairs(score) do info[key] = value end
  if score.secretSpec then info.talentSpec = M.secret() end
  return info
end }

-- Queues
function GetMaxBattlefieldID() return 3 end
function GetBattlefieldStatus(index) local q = M.state.queues[index]; if q then return q.status, q.map end return "none" end
function GetBattlefieldPortExpiration(index) local q = M.state.queues[index]; return q and q.port or 0 end
SOUNDKIT = { RAID_WARNING = 8959 }
function PlaySound(kit, channel) table.insert(M.sounds, { kit, channel }) end
function FlashClientIcon() M.state.flashed = (M.state.flashed or 0) + 1 end
ColoredProgressBarMixin = { ColorType = { Red = 1, Green = 2, Blue = 3, White = 4 } }

function GetTime() return M.state.time end
function InCombatLockdown() return M.state.combat end
C_Timer = {
  After = function(_, fn) table.insert(M.timers, fn) end,
  NewTicker = function(_, fn) local t = { fn = fn, Cancel = function(self) self.cancelled = true end }; table.insert(M.tickers, t); return t end,
}
function M.flushTimers() local timers = M.timers; M.timers = {}; for _, fn in ipairs(timers) do fn() end end
function M.runTickers() for _, t in ipairs(M.tickers) do if not t.cancelled then t.fn() end end end

UIParent = newFrame("Frame", "UIParent")
PVPReadyDialog = newFrame("Frame", "PVPReadyDialog")
PVPReadyDialog.IsShown = function() return M.state.dialogShown end

-- The battlefield map's group pin and canvas click handlers.
function M.makeBattlefieldMap()
  local map = newFrame("Frame", "BattlefieldMapFrame")
  map.handlers = {}
  function map:AddCanvasClickHandler(fn) table.insert(self.handlers, fn) end
  local pin = newFrame("Frame", "GroupPin")
  function pin:GetCurrentMouseOverUnits() local units = {}; for _, unit in ipairs(M.state.mouseOver) do units[unit] = true end; return units end
  function pin:IsMouseOverUnitExcluded(unit) return unit == "player" end
  map.groupMembersDataProvider = { pin = pin }
  BattlefieldMapFrame = map
  return map
end

-- Calling any of these from addon code taints the chat box or acts on a protected action.
local function forbidden(name) return function() table.insert(M.taint, name) end end
ChatFrameUtil = { SendTell = forbidden("ChatFrameUtil.SendTell"), OpenChat = forbidden("ChatFrameUtil.OpenChat") }
hooksecurefunc = forbidden("hooksecurefunc")

-- A hardware click on a secure row runs its macro.
M.state.enemyUnitsByName = {}
function M.secureClick(row, button)
  local text = row:GetAttribute("macrotext" .. (button == "RightButton" and "2" or "1"))
  for line in text:gmatch("[^\n]+") do
    local name = line:match("^/targetexact (.+)$")
    if name then
      M.state.lastTarget = M.state.units.target
      M.state.units.target = M.state.enemyUnitsByName[name]
      M.fireEvent("PLAYER_TARGET_CHANGED")
    elseif line == "/focus" then
      M.state.units.focus = M.state.units.target
      M.fireEvent("PLAYER_FOCUS_CHANGED")
    elseif line == "/targetlasttarget" then
      M.state.units.target = M.state.lastTarget
      M.fireEvent("PLAYER_TARGET_CHANGED")
    end
  end
end

return M
