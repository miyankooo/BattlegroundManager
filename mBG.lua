local surnameSeparator = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR

-- We join the name as Blizzard's unit menu does (UnitPopupUtils.lua GetFullPlayerName) because a whisper needs the surname or realm to reach the right player.
local function UnitFullName(unit)
  if C_Secrets.ShouldUnitIdentityBeSecret(unit) then return nil end
  local name, second = UnitNameUnmodified(unit)
  if not second or second == "" then return name end
  if RegionalUniqueNamesEnabled() then return name .. surnameSeparator .. second end
  if UnitRealmRelationship(unit) ~= LE_REALM_RELATION_SAME then return name .. "-" .. second end
  return name
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_BattlefieldMap", function()

  -- We read the pin's mouseover units because the dots are one frame that tracks them, as Blizzard's Report AFK menu does (GroupMembersDataProvider.lua), to whisper the dot under the cursor.
  BattlefieldMapFrame:AddCanvasClickHandler(function(_, button)
    if button ~= "LeftButton" then return false end
    local pin = BattlefieldMapFrame.groupMembersDataProvider.pin
    local names = {}
    for unit in pairs(pin:GetCurrentMouseOverUnits()) do
      local name = not pin:IsMouseOverUnitExcluded(unit) and UnitFullName(unit)
      if name then tinsert(names, name) end
    end

    -- We list stacked dots in Blizzard's own menu because one click can cover several players, to let you pick one.
    if #names == 1 then
      ChatFrameUtil.SendTell(names[1])
    elseif #names > 1 then
      table.sort(names)
      MenuUtil.CreateContextMenu(pin, function(_, root)
        root:CreateTitle(WHISPER)
        for _, name in ipairs(names) do
          root:CreateButton(name, function() ChatFrameUtil.SendTell(name) end)
        end
      end)
    end
    return #names > 0
  end)
end)
