local _, ns = ...

-- Your team in a battleground as whisper buttons (design.md Whisper button). Plain buttons, so the bar updates in combat.
local Mates = {}
tinsert(ns.modules, Mates)

-- design.md Spacing: default button width, row height and gap.
local BUTTON_WIDTH, BUTTON_HEIGHT, GAP = 128, 24, 8
local COLUMNS = 5

local SAMPLE = {
  { name = "Mira Dawn", class = "PRIEST" }, { name = "Tok Stone", class = "SHAMAN" },
  { name = "Lena Vale", class = "MAGE" }, { name = "Bram Oak", class = "DRUID" },
  { name = "Sel Night", class = "ROGUE" }, { name = "Ivo Grim", class = "WARLOCK" },
}

local frame, letters
local buttons = {}
local queued = false

local function OnEnter(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip_SetTitle(GameTooltip, self.player.name, ns.ClassColor(self.player.class))
  GameTooltip_AddInstructionLine(GameTooltip, "Click to whisper.")
  GameTooltip:Show()
end

-- Blizzard's XML sets OnHyperlinkClick on InlineHyperlinkFrameTemplate, so a click on the link opens the whisper in Blizzard's own code, untainted.
local function CreateWhisperButton()
  local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate, InlineHyperlinkFrameTemplate")
  button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
  button:SetScript("OnHyperlinkEnter", nil)
  button:SetScript("OnHyperlinkLeave", nil)
  button:HookScript("OnEnter", OnEnter)
  button:HookScript("OnLeave", GameTooltip_Hide)
  -- A link catches clicks on its own text only, so a clear copy in Game30Font, taller than the button, covers the whole face.
  button.link = button:CreateFontString(nil, "OVERLAY", "Game30Font")
  button.link:SetPoint("CENTER")
  button.link:SetAlpha(0)
  if not letters then
    button.link:SetText("M")
    letters = ("M"):rep(math.ceil(BUTTON_WIDTH / math.max(1, button.link:GetStringWidth())))
  end
  return button
end

function Mates:Update()
  queued = false
  local players = ns.preview and SAMPLE or (ns.InBattleground() and ns.Roster() or {})
  for index, player in ipairs(players) do
    local button = buttons[index] or CreateWhisperButton()
    buttons[index] = button
    button.player = player
    button:SetText(ns.ClassColor(player.class):WrapTextInColorCode(player.name))
    button.link:SetText(GetPlayerLink(player.name, letters))
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", ((index - 1) % COLUMNS) * (BUTTON_WIDTH + GAP), -math.floor((index - 1) / COLUMNS) * (BUTTON_HEIGHT + GAP))
    button:Show()
  end
  for index = #players + 1, #buttons do buttons[index]:Hide() end
  local columns, rows = math.min(#players, COLUMNS), math.ceil(#players / COLUMNS)
  frame:SetSize(math.max(1, columns * (BUTTON_WIDTH + GAP) - GAP), math.max(1, rows * (BUTTON_HEIGHT + GAP) - GAP))
  frame.mover:SetShown(ns.preview)
  frame:SetShown(#players > 0)
end

-- A battleground fills the roster in bursts, so the bar redraws once per burst.
function Mates:Queue()
  if queued then return end
  queued = true
  C_Timer.After(0.2, function() Mates:Update() end)
end

function Mates:Refresh()
  self:Update()
end

function Mates:Init()
  frame = CreateFrame("Frame", "BattlegroundManagerMates", UIParent)
  frame:Hide()
  ns.MakeMovable(frame, "mates", { "TOPLEFT", "TOPLEFT", 24, -200 })
  local events = CreateFrame("Frame")
  events:RegisterEvent("GROUP_ROSTER_UPDATE")
  events:RegisterEvent("PLAYER_ENTERING_WORLD")
  events:RegisterEvent("UNIT_NAME_UPDATE")
  events:SetScript("OnEvent", function() Mates:Queue() end)
  self.frame = frame
end
