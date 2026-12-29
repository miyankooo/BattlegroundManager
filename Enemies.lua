local _, ns = ...

-- Enemy healers and rogues as raid-frame rows: left-click targets, right-click focuses.
-- On 1.60.1 the scoreboard keeps name, class and faction readable in a match (PVPScoreInfo NeverSecret), only the spec turns secret.
-- UnitName stays readable for players in PvP, so target and focus match their row by name.
-- Secure buttons can't change in combat, so a new list waits for PLAYER_REGEN_ENABLED.
local Enemies = {}
tinsert(ns.modules, Enemies)

local CLASS_ORDER = { PRIEST = 1, PALADIN = 2, SHAMAN = 3, DRUID = 4, ROGUE = 5 }
local POWER_TYPE = { ROGUE = "ENERGY" }
local MAX_ROWS = 15
local DIM_AFTER = 10

-- design.md row size. Inside it CompactUnitFrame's own geometry: 1 px inset and 8 px for the power bar (CompactUnitFrame.lua:1902-1907).
local ROW_WIDTH, ROW_HEIGHT, INSET, POWER_HEIGHT = 128, 24, 1, 8
local ICON, TIGHT = 16, 4

local SAMPLE = {
  { name = "Mira Dawn", class = "PRIEST", spec = "Holy" }, { name = "Tok Stone", class = "SHAMAN", spec = "Restoration" },
  { name = "Ana Light", class = "PALADIN" }, { name = "Bram Oak", class = "DRUID", spec = "Feral" },
  { name = "Sel Night", class = "ROGUE", spec = "Combat" },
}

local container, ticker
local rows, known, order, rowByName = {}, {}, {}, {}
local dirty = false

-- Spec names come localized from the scoreboard, so the role comes from the client's own spec list.
local roleBySpec
local function SpecRole(classFile, spec)
  if not spec then return nil end
  if not roleBySpec then
    roleBySpec = {}
    for classID = 1, GetNumClasses() do
      local _, file = GetClassInfo(classID)
      for index = 1, GetNumSpecializationsForClassID(classID) do
        local _, name, _, _, role = GetSpecializationInfoForClassID(classID, index)
        roleBySpec[file .. ":" .. name] = role
      end
    end
  end
  return roleBySpec[classFile .. ":" .. spec]
end

local function SetLive(row, live)
  row.health:SetAlpha(live and 1 or 0.4)
  row.power:SetAlpha(live and 1 or 0.4)
  row.live = live
end

local function OnEnter(self)
  local info = self.info
  if not info then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip_SetTitle(GameTooltip, info.name, ns.ClassColor(info.class))
  GameTooltip_AddColoredDoubleLine(GameTooltip, SPECIALIZATION, info.spec or UNKNOWN, HIGHLIGHT_FONT_COLOR, HIGHLIGHT_FONT_COLOR)
  GameTooltip_AddInstructionLine(GameTooltip, "Left-click to target.")
  GameTooltip_AddInstructionLine(GameTooltip, "Right-click to focus.")
  GameTooltip:Show()
end

local function CreateBar(row, texture)
  local bar = CreateFrame("StatusBar", nil, row)
  bar:SetStatusBarTexture(texture)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(1)
  return bar
end

local function CreateRow(index)
  local row = CreateFrame("Button", "BattlegroundManagerEnemy" .. index, container, "SecureActionButtonTemplate")
  row:SetSize(ROW_WIDTH, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
  row:RegisterForClicks("AnyUp")
  row:SetAttribute("type1", "macro")
  row:SetAttribute("type2", "macro")
  row:SetScript("OnEnter", OnEnter)
  row:SetScript("OnLeave", GameTooltip_Hide)

  local background = row:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints()
  background:SetTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Bg")

  row.health = CreateBar(row, "Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
  row.health:SetPoint("TOPLEFT", INSET, -INSET)
  row.health:SetPoint("BOTTOMRIGHT", -INSET, INSET + POWER_HEIGHT)
  row.power = CreateBar(row, "Interface\\RaidFrame\\Raid-Bar-Resource-Fill")
  row.power:SetPoint("TOPLEFT", row.health, "BOTTOMLEFT")
  row.power:SetPoint("BOTTOMRIGHT", -INSET, INSET)

  row.role = row.health:CreateTexture(nil, "OVERLAY")
  row.role:SetSize(ICON, ICON)
  row.role:SetPoint("LEFT", row, "LEFT", TIGHT, 0)
  row.role:SetAtlas(GetIconForRole("HEALER"))

  row.name = row.health:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.name:SetPoint("RIGHT", -TIGHT, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)

  -- CompactUnitFrame's selection highlight (CompactUnitFrame.xml:50).
  row.selection = row:CreateTexture(nil, "OVERLAY")
  row.selection:SetAllPoints()
  row.selection:SetAtlas("RaidFrame-TargetFrame")
  row.selection:Hide()

  row:Hide()
  rows[index] = row
end

local function Rank(info)
  if info.role == "HEALER" then return 0 end
  return info.role and 2 or 1
end

local function Sort()
  order = {}
  for _, info in pairs(known) do tinsert(order, info) end
  table.sort(order, function(a, b)
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    if a.class ~= b.class then return CLASS_ORDER[a.class] < CLASS_ORDER[b.class] end
    return a.name < b.name
  end)
end

function Enemies:Layout()
  if InCombatLockdown() then dirty = true return end
  dirty = false
  wipe(rowByName)
  local shown = math.min(#order, MAX_ROWS)
  for index = 1, shown do
    local info, row = order[index], rows[index]
    row.info = info
    rowByName[info.name] = row
    row:SetAttribute("macrotext1", "/targetexact " .. info.name)
    row:SetAttribute("macrotext2", "/targetexact " .. info.name .. "\n/focus\n/targetlasttarget")
    row.health:SetStatusBarColor(ns.ClassColor(info.class):GetRGB())
    row.health:SetMinMaxValues(0, 1)
    row.health:SetValue(1)
    local power = PowerBarColor[POWER_TYPE[info.class] or "MANA"]
    row.power:SetStatusBarColor(power.r, power.g, power.b)
    row.power:SetMinMaxValues(0, 1)
    row.power:SetValue(1)
    local healer = info.role == "HEALER"
    row.role:SetShown(healer)
    row.name:SetPoint("LEFT", healer and (TIGHT + ICON + TIGHT) or TIGHT, 0)
    row.name:SetText(info.name)
    row.selection:Hide()
    SetLive(row, false)
    row:Show()
  end
  for index = shown + 1, MAX_ROWS do
    rows[index].info = nil
    rows[index]:Hide()
  end
  container:SetHeight(math.max(1, shown) * ROW_HEIGHT)
  container.mover:SetShown(ns.preview)
  container:SetShown(shown > 0 and (ns.preview or ns.InBattleground()))
end

local function ReadScore(index)
  local info = C_PvP.GetScoreInfo(index)
  if not info then return nil end
  local spec = info.talentSpec
  if not ns.CanAccess(spec) or spec == "" then spec = nil end
  return info.name, info.classToken, info.faction, spec
end

function Enemies:ReadScoreboard()
  -- Your team's scoreboard faction index, as PVPMatchScoreboard.lua reads it.
  local mine, changed = GetBattlefieldArenaFaction(), false
  for index = 1, GetNumBattlefieldScores() do
    local ok, name, classFile, faction, spec = pcall(ReadScore, index)
    if ok and name and faction ~= mine and CLASS_ORDER[classFile] then
      local info = known[name]
      if not info then
        known[name] = { name = name, class = classFile, spec = spec, role = SpecRole(classFile, spec) }
        changed = true
      elseif spec and not info.spec then
        info.spec, info.role = spec, SpecRole(classFile, spec)
        changed = true
      end
    end
  end
  if changed then
    Sort()
    self:Layout()
  end
end

local function PaintBars(row, unit)
  row.health:SetMinMaxValues(0, UnitHealthMax(unit))
  row.health:SetValue(UnitHealth(unit))
  row.power:SetMinMaxValues(0, UnitPowerMax(unit))
  row.power:SetValue(UnitPower(unit))
end

-- Health and power are secret: they only pass to the bars. The game may refuse enemy tokens here (UnitTokenPvPRestrictedForAddOns), so the pcall keeps the row as it was.
function Enemies:UpdateUnit(unit)
  local name = UnitExists(unit) and ns.UnitFullName(unit)
  local row = name and rowByName[name]
  if row and pcall(PaintBars, row, unit) then
    row.seen = GetTime()
    if not row.live then SetLive(row, true) end
  end
  if unit == "target" then
    for _, each in ipairs(rows) do each.selection:SetShown(each == row) end
  end
end

local function Reset()
  known, order = {}, {}
end

local function Tick()
  RequestBattlefieldScoreData()
  local now = GetTime()
  for _, row in ipairs(rows) do
    if row.live and now - row.seen > DIM_AFTER then SetLive(row, false) end
  end
end

local function EnterWorld()
  Reset()
  if ticker then ticker:Cancel() end
  ticker = nil
  if ns.InBattleground() then
    RequestBattlefieldScoreData()
    ticker = C_Timer.NewTicker(5, Tick)
  end
  Enemies:Layout()
end

function Enemies:Refresh()
  if ns.preview then
    Reset()
    for _, sample in ipairs(SAMPLE) do
      known[sample.name] = { name = sample.name, class = sample.class, spec = sample.spec, role = SpecRole(sample.class, sample.spec) }
    end
    Sort()
  elseif not ns.InBattleground() then
    Reset()
  end
  self:Layout()
end

function Enemies:Init()
  container = CreateFrame("Frame", "BattlegroundManagerEnemies", UIParent)
  container:SetSize(ROW_WIDTH, ROW_HEIGHT)
  container:Hide()
  ns.MakeMovable(container, "enemies", { "TOPRIGHT", "TOPRIGHT", -248, -224 })
  for index = 1, MAX_ROWS do CreateRow(index) end

  local events = CreateFrame("Frame")
  for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_BATTLEFIELD_SCORE", "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT" }) do
    events:RegisterEvent(event)
  end
  -- Target and focus only: in a 40-player battleground the unfiltered unit events fire constantly.
  for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }) do
    events:RegisterUnitEvent(event, "target", "focus")
  end
  events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_ENTERING_WORLD" then
      EnterWorld()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
      if ns.InBattleground() then Enemies:ReadScoreboard() end
    elseif event == "PLAYER_REGEN_ENABLED" then
      if dirty then Enemies:Layout() end
    elseif not container:IsShown() then
      return
    elseif event == "PLAYER_TARGET_CHANGED" then
      Enemies:UpdateUnit("target")
    elseif event == "PLAYER_FOCUS_CHANGED" then
      Enemies:UpdateUnit("focus")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
      Enemies:UpdateUnit("mouseover")
    else
      Enemies:UpdateUnit(unit)
    end
  end)
  self.container = container
end
