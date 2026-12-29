local _, ns = ...

-- A click prints the clicked players as links rather than opening the chat box: ChatFrameUtil.SendTell from addon code taints the box until /reload, and in a battleground the game then blocks every message typed into it.
EventUtil.ContinueOnAddOnLoaded("Blizzard_BattlefieldMap", function()

  -- We read the pin's mouseover units because the dots are one frame that tracks them, as Blizzard's Report AFK menu does (GroupMembersDataProvider.lua), to find the dots under the cursor.
  BattlefieldMapFrame:AddCanvasClickHandler(function(_, button)
    if button ~= "LeftButton" then return false end
    local pin = BattlefieldMapFrame.groupMembersDataProvider.pin
    local players = {}
    for unit in pairs(pin:GetCurrentMouseOverUnits()) do
      local player = ns.UnitPlayer(unit)
      if player then tinsert(players, player) end
    end
    if #players == 0 then return false end
    ns.PrintWhisperLinks(players)
    return true
  end)
end)
