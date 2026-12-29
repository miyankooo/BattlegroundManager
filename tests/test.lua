-- Run: python3 run_tests.py (Lua 5.1 through lupa)
local ADDON_DIR = "../"
local results = { pass = 0, fail = 0, lines = {} }

local function tocFiles()
  local files = {}
  for line in io.lines(ADDON_DIR .. "BattlegroundManager.toc") do
    if line:match("%.lua%s*$") then table.insert(files, line:match("^%s*(.-)%s*$")) end
  end
  return files
end

local function fresh()
  for _, key in ipairs({ "BattlegroundManagerDB", "BattlegroundManagerMates", "BattlegroundManagerEnemies",
    "BattlegroundManagerQueue", "BattlefieldMapFrame", "SLASH_BATTLEGROUNDMANAGER1" }) do _G[key] = nil end
  local M = dofile("wowmock.lua")
  local ns = {}
  for _, file in ipairs(tocFiles()) do assert(loadfile(ADDON_DIR .. file))("BattlegroundManager", ns) end
  M.loadAddOn("BattlegroundManager")
  M.makeBattlefieldMap()
  M.loadAddOn("Blizzard_BattlefieldMap")
  return M, ns
end

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    results.pass = results.pass + 1
    table.insert(results.lines, "PASS  " .. name)
  else
    results.fail = results.fail + 1
    table.insert(results.lines, "FAIL  " .. name .. "\n      " .. tostring(err))
  end
end

local function eq(actual, expected, message)
  if actual ~= expected then error((message or "") .. " expected [" .. tostring(expected) .. "] got [" .. tostring(actual) .. "]", 2) end
end
local function ok(value, message) if not value then error(message or "expected true", 2) end end
local function clean(M)
  if #M.taint > 0 then error("taint: " .. table.concat(M.taint, ", "), 2) end
  if #M.blocked > 0 then error("blocked: " .. table.concat(M.blocked, ", "), 2) end
end

local function setGroup(M, players)
  M.state.units, M.state.raid = {}, true
  for index, player in ipairs(players) do M.state.units["raid" .. index] = player end
  M.state.numGroup = #players
end

local function enterBattleground(M)
  M.state.instanceType = "pvp"
  M.fireEvent("PLAYER_ENTERING_WORLD")
end

local function clickMap(M, units)
  M.state.mouseOver = units
  return BattlefieldMapFrame.handlers[1](BattlefieldMapFrame, "LeftButton")
end

-- Map
test("a click on one dot prints that player's whisper link with the surname", function()
  local M = fresh()
  setGroup(M, { { name = "Mira", surname = "Dawn", class = "PRIEST" } })
  eq(clickMap(M, { "raid1" }), true, "click consumed")
  eq(#M.chat, 1)
  ok(M.chat[1]:find("[Battleground Manager]", 1, true), "title prefix")
  ok(M.chat[1]:find("|Hplayer:Mira Dawn|h", 1, true), "link to the full name")
  ok(M.chat[1]:sub(-1) == ".", "sentence ends with a period")
  clean(M)
end)

test("stacked dots print every player sorted, and skip you", function()
  local M = fresh()
  setGroup(M, { { name = "Tok", surname = "Stone", class = "SHAMAN" }, { name = "Ana", surname = "Light", class = "PALADIN" } })
  M.state.units.player = { name = "Me", class = "MAGE" }
  clickMap(M, { "raid1", "player", "raid2" })
  local first, second = M.chat[1]:find("Ana Light", 1, true), M.chat[1]:find("Tok Stone", 1, true)
  ok(first and second and first < second, "sorted by name")
  ok(not M.chat[1]:find("Me", 1, true), "you are excluded")
end)

test("a click on no dot or a secret name leaves the map its click", function()
  local M = fresh()
  setGroup(M, { { name = "X", surname = "Y", class = "MAGE", secretIdentity = true } })
  eq(clickMap(M, {}), false)
  eq(clickMap(M, { "raid1" }), false)
  eq(BattlefieldMapFrame.handlers[1](BattlefieldMapFrame, "RightButton"), false, "right-click stays Blizzard's")
  eq(#M.chat, 0)
end)

-- Mates
test("the mates bar shows your team as whisper buttons only in a battleground", function()
  local M, ns = fresh()
  setGroup(M, { { name = "Tok", surname = "Stone", class = "SHAMAN" }, { name = "Ana", surname = "Light", class = "PALADIN" } })
  M.fireEvent("GROUP_ROSTER_UPDATE"); M.flushTimers()
  local frame = ns.modules[1].frame
  ok(not frame:IsShown(), "hidden outside a battleground")
  enterBattleground(M); M.flushTimers()
  ok(frame:IsShown(), "shown in a battleground")
  local first = frame.children[2]
  ok(first.template:find("InlineHyperlinkFrameTemplate", 1, true), "whisper button template")
  ok(first.link.text:find("|Hplayer:Ana Light|h", 1, true), "first button links Ana Light")
  eq(first.scripts.OnHyperlinkClick, nil, "Blizzard's own hyperlink click stays")
end)

test("the mates bar updates in combat", function()
  local M, ns = fresh()
  enterBattleground(M)
  M.state.combat = true
  setGroup(M, { { name = "Tok", surname = "Stone", class = "SHAMAN" } })
  M.fireEvent("GROUP_ROSTER_UPDATE"); M.flushTimers()
  ok(ns.modules[1].frame:IsShown())
  clean(M)
end)

-- Enemies
local function scoreboard(M)
  M.state.myFaction = 0
  M.state.scores = {
    { name = "Bram Oak", classToken = "DRUID", faction = 1, talentSpec = "Feral" },
    { name = "Mira Dawn", classToken = "PRIEST", faction = 1, talentSpec = "Holy" },
    { name = "Sel Night", classToken = "ROGUE", faction = 1, secretSpec = true },
    { name = "Ivo Grim", classToken = "WARLOCK", faction = 1, talentSpec = "Affliction" },
    { name = "Tok Stone", classToken = "SHAMAN", faction = 0, talentSpec = "Restoration" },
  }
end

local function enemyRows(ns)
  local rows = {}
  for index = 1, 15 do
    local row = _G["BattlegroundManagerEnemy" .. index]
    if row.shown then table.insert(rows, row) end
  end
  return rows
end

test("the enemy bar lists enemy healers and rogues, healers first", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  local rows = enemyRows(ns)
  eq(#rows, 3, "warlock and own team left out")
  eq(rows[1].info.name, "Mira Dawn", "healer first")
  ok(rows[1].role.shown, "healer icon")
  eq(rows[2].info.name, "Sel Night", "unknown spec before known damage")
  eq(rows[2].info.spec, nil, "secret spec reads as unknown")
  eq(rows[3].info.name, "Bram Oak")
  eq(rows[1]:GetAttribute("macrotext1"), "/targetexact Mira Dawn")
  ok(ns.modules[2].container:IsShown())
end)

test("a new list in combat waits for combat to end", function()
  local M = fresh()
  enterBattleground(M)
  M.state.combat = true
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  clean(M)
  eq(BattlegroundManagerEnemy1:GetAttribute("macrotext1"), nil, "nothing changed in combat")
  M.state.combat = false
  M.fireEvent("PLAYER_REGEN_ENABLED")
  eq(BattlegroundManagerEnemy1:GetAttribute("macrotext1"), "/targetexact Mira Dawn")
end)

test("targeting an enemy lights its row by name and marks it selected", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  M.state.enemyUnitsByName["Bram Oak"] = { name = "Bram", surname = "Oak", class = "DRUID", enemy = true }
  local row = enemyRows(ns)[3]
  M.secureClick(row, "LeftButton")
  ok(row.live, "row live")
  ok(issecretvalue(row.health.value), "secret health passed to the bar")
  ok(row.selection.shown, "selected")
  ok(not enemyRows(ns)[1].selection.shown, "others not selected")
end)

test("right-click focuses and keeps the focus row live", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  M.state.enemyUnitsByName["Mira Dawn"] = { name = "Mira", surname = "Dawn", class = "PRIEST", enemy = true }
  local row = enemyRows(ns)[1]
  M.secureClick(row, "RightButton")
  eq(M.state.units.focus.name, "Mira")
  ok(row.live)
end)

test("a refused unit token keeps the row as it was", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  M.state.enemyUnitsByName["Bram Oak"] = { name = "Bram", surname = "Oak", class = "DRUID", restricted = true }
  local row = enemyRows(ns)[3]
  M.secureClick(row, "LeftButton")
  ok(not row.live, "row stays dimmed")
  ok(row.selection.shown, "still marked as the target")
end)

test("a live row dims after 10 seconds without news", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  M.state.enemyUnitsByName["Bram Oak"] = { name = "Bram", surname = "Oak", class = "DRUID" }
  local row = enemyRows(ns)[3]
  M.secureClick(row, "LeftButton")
  M.state.time = M.state.time + 11
  M.runTickers()
  ok(not row.live)
end)

test("leaving the battleground clears the list", function()
  local M, ns = fresh()
  enterBattleground(M)
  scoreboard(M)
  M.fireEvent("UPDATE_BATTLEFIELD_SCORE")
  M.state.instanceType = "none"
  M.fireEvent("PLAYER_ENTERING_WORLD")
  eq(#enemyRows(ns), 0)
  ok(not ns.modules[2].container:IsShown())
end)

-- Queue
test("the queue bar counts down the queue with the least time left", function()
  local M, ns = fresh()
  M.state.dialogShown = true
  M.state.queues = { { status = "queued", map = "Warsong Gulch" }, { status = "confirm", map = "Arathi Basin", port = 80 }, { status = "confirm", map = "Alterac Valley", port = 60 } }
  M.fireEvent("UPDATE_BATTLEFIELD_STATUS")
  local bar = ns.modules[3].bar
  ok(bar:IsShown())
  eq(M.state.flashed, 1, "taskbar flash")
  M.state.time = M.state.time + 30
  bar:Fire("OnUpdate")
  eq(bar.text, "Alterac Valley 0:30")
  eq(bar.fill, 0.5)
  eq(select(2, bar:GetPoint()), PVPReadyDialog, "under the dialog")
end)

test("the warning sounds once at 10 seconds and the bar ends at 0", function()
  local M, ns = fresh()
  M.state.queues = { { status = "confirm", map = "Arathi Basin", port = 20 } }
  M.fireEvent("UPDATE_BATTLEFIELD_STATUS")
  local bar = ns.modules[3].bar
  eq(select(2, bar:GetPoint()), UIParent, "minimised dialog: top of the screen")
  M.state.time = M.state.time + 11
  bar:Fire("OnUpdate"); bar:Fire("OnUpdate")
  eq(#M.sounds, 1)
  eq(M.sounds[1][2], "Master")
  eq(bar.fillColor, ColoredProgressBarMixin.ColorType.Red)
  M.state.time = M.state.time + 10
  bar:Fire("OnUpdate")
  ok(not bar:IsShown())
end)

-- Preview
test("/bgm shows sample bars to drag and hides them again", function()
  local M, ns = fresh()
  SlashCmdList.BATTLEGROUNDMANAGER()
  ok(ns.modules[1].frame:IsShown() and ns.modules[1].frame.mover:IsShown(), "mates sample")
  ok(ns.modules[2].container:IsShown() and ns.modules[2].container.mover:IsShown(), "enemy sample")
  ok(ns.modules[3].bar:IsShown(), "queue sample")
  SlashCmdList.BATTLEGROUNDMANAGER()
  ok(not ns.modules[1].frame:IsShown() and not ns.modules[2].container:IsShown() and not ns.modules[3].bar:IsShown())
end)

test("a bar dragged out of combat keeps its new place", function()
  local M, ns = fresh()
  local mover = ns.modules[2].container.mover
  mover:Fire("OnDragStart")
  ok(ns.modules[2].container.moving)
  mover:Fire("OnDragStop")
  ok(BattlegroundManagerDB.enemies, "position saved")
  M.state.combat = true
  mover:Fire("OnDragStart")
  ok(not ns.modules[2].container.moving, "no drag in combat")
end)

-- Source rules
test("no file opens the chat box, acts on protected actions or hardcodes colours", function()
  local banned = { "SendTell", "OpenChat", "ChatEdit_", "ChatFrame1EditBox", "TargetUnit", "FocusUnit",
    "hooksecurefunc", "SetColorTexture", "|cff", "SendChatMessage" }
  for _, file in ipairs(tocFiles()) do
    local source = io.open(ADDON_DIR .. file):read("*a")
    local code = source:gsub("%-%-[^\n]*", "")
    for _, word in ipairs(banned) do ok(not code:find(word, 1, true), file .. " uses " .. word) end
  end
end)

return results
