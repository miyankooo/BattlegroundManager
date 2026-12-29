local _, ns = ...

-- A countdown under Blizzard's Enter Battle dialog. Entering stays a click on Blizzard's button, which is protected.
local Queue = {}
tinsert(ns.modules, Queue)

-- design.md Progress bar: ColoredProgressBarTemplate is 29 tall (ColoredProgressBar.xml:4).
local BAR_WIDTH, BAR_HEIGHT, GAP = 256, 29, 8
local WARN_SECONDS = 10

local bar, expiresAt, total, mapName, warned, anchoredToDialog

local function Anchor()
  anchoredToDialog = PVPReadyDialog:IsShown()
  bar:ClearAllPoints()
  if anchoredToDialog then
    bar:SetPoint("TOP", PVPReadyDialog, "BOTTOM", 0, -GAP)
  else
    -- The dialog was minimised: stay in sight at the top of the screen.
    bar:SetPoint("TOP", UIParent, "TOP", 0, -144)
  end
end

local function Stop()
  expiresAt = nil
  bar:Hide()
end

local function Start(seconds, name)
  if not expiresAt then
    total, warned = math.max(seconds, 1), false
    bar:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Green)
    FlashClientIcon()
  end
  expiresAt, mapName = GetTime() + seconds, name
  Anchor()
  bar:Show()
end

local function OnUpdate()
  local left = expiresAt - GetTime()
  if left <= 0 then Stop() return end
  if PVPReadyDialog:IsShown() ~= anchoredToDialog then Anchor() end
  bar:SetFillPercent(left / total)
  local seconds = math.ceil(left)
  bar:SetText(("%s %d:%02d"):format(mapName, math.floor(seconds / 60), seconds % 60))
  if not warned and left <= WARN_SECONDS then
    warned = true
    bar:SetFillTextureByColorType(ColoredProgressBarMixin.ColorType.Red)
    -- The Master channel, so the warning sounds even with effects muted.
    PlaySound(SOUNDKIT.RAID_WARNING, "Master")
  end
end

-- The queue with the least time left of all that wait for you to enter.
function Queue:Scan()
  local best, bestName
  for index = 1, GetMaxBattlefieldID() do
    local status, name = GetBattlefieldStatus(index)
    if status == "confirm" then
      local seconds = GetBattlefieldPortExpiration(index)
      if seconds > 0 and (not best or seconds < best) then best, bestName = seconds, name end
    end
  end
  if best then Start(best, bestName) else Stop() end
end

function Queue:Refresh()
  if ns.preview then Start(40, "Arathi Basin") else self:Scan() end
end

function Queue:Init()
  bar = CreateFrame("Frame", "BattlegroundManagerQueue", UIParent, "ColoredProgressBarTemplate")
  bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
  bar:SetFrameStrata("DIALOG")
  bar:Hide()
  bar:SetScript("OnUpdate", OnUpdate)
  local events = CreateFrame("Frame")
  events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:SetScript("OnEvent", function() Queue:Scan() end)
  self.bar = bar
end
