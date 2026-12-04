--[[
  LootRollWindow for WoW 3.3.5
  Fenêtre de rolls calquée sur la fenêtre de butin.
  Quatre objets visibles, puis défilement.
  La croix passe sur tout et ferme la fenêtre.
  /lrw reset
  /lrw test
]]

local ADDON = "LootRollWindow"

local ROW_H = 46
local ROW_W = 348
local VIEW_H = ROW_H * 4
local PAD_X = 16
local PAD_TOP = 58
local PAD_BOT = 16
local BAR_W = 16

local function AllTip(base)
  if GetLocale() == "frFR" then
    return (base or "") .. " sur tout"
  end
  return (base or "") .. " on all"
end

local window, scroll, child, scrollbar, titleText
local rows = {}
local rolls = {}
local RemoveRoll
local pending = {}
local busy = false

local driver = CreateFrame("Frame")

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00" .. ADDON .. "|r: " .. tostring(msg))
end

local function Trim(s)
  if not s then return "" end
  return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function DefaultDB()
  return { point = "LEFT", relPoint = "LEFT", x = 80, y = 40 }
end

local function InitDB()
  if type(LootRollWindowDB) ~= "table" then
    LootRollWindowDB = DefaultDB()
  end
  local db = LootRollWindowDB
  if type(db.point) ~= "string" then db.point = "LEFT" end
  if type(db.relPoint) ~= "string" then db.relPoint = "LEFT" end
  if type(db.x) ~= "number" then db.x = 80 end
  if type(db.y) ~= "number" then db.y = 40 end
end

local function ApplyPosition()
  if not window then return end
  InitDB()
  local db = LootRollWindowDB
  window:ClearAllPoints()
  window:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

local function SavePosition()
  if not window then return end
  InitDB()
  local point, _, relPoint, x, y = window:GetPoint(1)
  if not point then return end
  LootRollWindowDB.point = point
  LootRollWindowDB.relPoint = relPoint or point
  LootRollWindowDB.x = x or 0
  LootRollWindowDB.y = y or 0
end

local function FindRoll(id)
  for i = 1, #rolls do
    if rolls[i].id == id then
      return i
    end
  end
end

local function ReasonText(enabled, reasonIndex, extra)
  if enabled or not reasonIndex then return nil end
  local pattern = _G["LOOT_ROLL_INELIGIBLE_REASON" .. reasonIndex]
  if not pattern then return nil end
  if extra then
    return string.format(pattern, extra)
  end
  return pattern
end

local function SetRollEnabled(button, enabled, reason)
  button.reason = reason
  if enabled then
    button:Enable()
    button:SetAlpha(1)
    local tex = button:GetNormalTexture()
    if tex then SetDesaturation(tex, false) end
  else
    button:Disable()
    button:SetAlpha(0.4)
    local tex = button:GetNormalTexture()
    if tex then SetDesaturation(tex, true) end
  end
end

local function ShowRollTip(button)
  GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
  if button.newbie then
    GameTooltip_AddNewbieTip(button, button.tip, 1, 1, 1, button.newbie)
  else
    GameTooltip:SetText(button.tip)
  end
  if button:IsEnabled() ~= 1 and button.reason then
    GameTooltip:AddLine(button.reason, 1, 0.15, 0.15, true)
    GameTooltip:Show()
  end
end

local function ShowItemTip(owner, row)
  if not row then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if row.preview then
    if row.link then
      GameTooltip:SetHyperlink(row.link)
    else
      GameTooltip:SetText(row.nameText and row.nameText:GetText() or "")
    end
  elseif row.rollID then
    GameTooltip:SetLootRollItem(row.rollID)
  else
    return
  end
  GameTooltip:Show()
end

local function OnMouseWheel(_, delta)
  if not scrollbar or not scrollbar:IsShown() then return end
  local minV, maxV = scrollbar:GetMinMaxValues()
  if not maxV or maxV <= 0 then return end
  local value = (scrollbar:GetValue() or 0) - (delta * ROW_H)
  if value < minV then value = minV end
  if value > maxV then value = maxV end
  scrollbar:SetValue(value)
end

local function AlignPassIcon(button)
  local function place(tex, x, y)
    if not tex then return end
    tex:ClearAllPoints()
    tex:SetWidth(18)
    tex:SetHeight(18)
    tex:SetPoint("CENTER", button, "CENTER", x, y)
  end
  place(button:GetNormalTexture(), 0, 2)
  place(button:GetPushedTexture(), 1, 1)
  place(button:GetHighlightTexture(), 0, 2)
end

local function MakeRollButton(parent, rollType, tip, newbie, up, down, highlight)
  local button = CreateFrame("Button", nil, parent)
  button:SetWidth(26)
  button:SetHeight(26)
  button:SetMotionScriptsWhileDisabled(true)
  button:RegisterForClicks("LeftButtonUp")
  button:SetNormalTexture(up)
  button:SetPushedTexture(down)
  button:SetHighlightTexture(highlight, "ADD")
  button.rollType = rollType
  button.tip = tip
  button.newbie = newbie
  button:SetScript("OnClick", function(self)
    local row = self:GetParent()
    if not row.rollID or self:IsEnabled() ~= 1 then return end
    if row.preview then
      RemoveRoll(row.rollID)
      return
    end
    RollOnLoot(row.rollID, self.rollType)
  end)
  button:SetScript("OnEnter", ShowRollTip)
  button:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  if rollType == 0 then
    AlignPassIcon(button)
  end
  return button
end

local function CreateRow(index)
  local row = CreateFrame("Frame", "LRWRow" .. index, child)
  row:SetWidth(ROW_W)
  row:SetHeight(ROW_H)

  local icon = CreateFrame("Button", "LRWRow" .. index .. "Icon", row, "ItemButtonTemplate")
  icon:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.icon = icon

  local nameBG = row:CreateTexture(nil, "BACKGROUND")
  nameBG:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
  nameBG:SetHeight(44)
  row.nameBG = nameBG

  local nameHit = CreateFrame("Button", nil, row)
  nameHit:SetHeight(14)
  row.nameHit = nameHit

  local nameText = nameHit:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  nameText:SetPoint("TOPLEFT", nameHit, "TOPLEFT", 0, 0)
  nameText:SetPoint("BOTTOMRIGHT", nameHit, "BOTTOMRIGHT", 0, 0)
  nameText:SetJustifyH("LEFT")
  nameText:SetJustifyV("MIDDLE")
  nameText:SetWordWrap(true)
  row.nameText = nameText

  local timer = CreateFrame("StatusBar", nil, row)
  timer:SetHeight(6)
  timer:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  timer:SetMinMaxValues(0, 1)
  timer:SetValue(1)
  local timerBG = timer:CreateTexture(nil, "BACKGROUND")
  timerBG:SetAllPoints(timer)
  timerBG:SetTexture(0, 0, 0, 0.55)
  row.timer = timer

  row.need = MakeRollButton(row, 1, NEED, NEED_NEWBIE,
    "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    "Interface\\Buttons\\UI-GroupLoot-Dice-Down",
    "Interface\\Buttons\\UI-GroupLoot-Dice-Highlight")
  row.greed = MakeRollButton(row, 2, GREED, GREED_NEWBIE,
    "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    "Interface\\Buttons\\UI-GroupLoot-Coin-Down",
    "Interface\\Buttons\\UI-GroupLoot-Coin-Highlight")
  row.disenchant = MakeRollButton(row, 3, ROLL_DISENCHANT, ROLL_DISENCHANT_NEWBIE,
    "Interface\\Buttons\\UI-GroupLoot-DE-Up",
    "Interface\\Buttons\\UI-GroupLoot-DE-Down",
    "Interface\\Buttons\\UI-GroupLoot-DE-Highlight")
  row.pass = MakeRollButton(row, 0, PASS, nil,
    "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    "Interface\\Buttons\\UI-GroupLoot-Pass-Down",
    "Interface\\Buttons\\UI-GroupLoot-Pass-Highlight")

  row.pass:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  row.disenchant:SetPoint("RIGHT", row.pass, "LEFT", -4, 0)
  row.greed:SetPoint("RIGHT", row.disenchant, "LEFT", -4, 0)
  row.need:SetPoint("RIGHT", row.greed, "LEFT", -4, 0)

  nameBG:SetPoint("LEFT", icon, "RIGHT", -2, 0)
  nameBG:SetPoint("RIGHT", row.need, "LEFT", -8, 0)
  nameHit:SetPoint("LEFT", nameBG, "LEFT", 18, 1)
  nameHit:SetPoint("RIGHT", nameBG, "RIGHT", -24, 1)
  timer:SetPoint("TOPLEFT", nameHit, "BOTTOMLEFT", 0, -1)
  timer:SetPoint("TOPRIGHT", nameHit, "BOTTOMRIGHT", 0, -1)

  local function ClickItem(self)
    if IsModifiedClick() and row.link then
      HandleModifiedItemClick(row.link)
    end
  end

  icon:SetScript("OnClick", ClickItem)
  nameHit:SetScript("OnClick", ClickItem)
  icon:SetScript("OnEnter", function(self)
    ShowItemTip(self, row)
    CursorUpdate(self)
  end)
  icon:SetScript("OnLeave", function(self)
    GameTooltip:Hide()
    ResetCursor()
  end)
  icon:SetScript("OnUpdate", function(self)
    if not GameTooltip:IsOwned(self) then return end
    if row.preview then
      CursorOnUpdate(self)
    elseif row.rollID then
      GameTooltip:SetLootRollItem(row.rollID)
      CursorOnUpdate(self)
    end
  end)
  nameHit:SetScript("OnEnter", function(self)
    ShowItemTip(self, row)
  end)
  nameHit:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  nameHit:EnableMouseWheel(true)
  nameHit:SetScript("OnMouseWheel", OnMouseWheel)
  icon:EnableMouseWheel(true)
  icon:SetScript("OnMouseWheel", OnMouseWheel)

  row:EnableMouseWheel(true)
  row:SetScript("OnMouseWheel", OnMouseWheel)
  return row
end

local function EnsureRow(index)
  if not rows[index] then
    rows[index] = CreateRow(index)
  end
  return rows[index]
end

local function FitWindow(n)
  local visibleRows = n
  if visibleRows > 4 then
    visibleRows = 4
  end
  if visibleRows < 1 then
    visibleRows = 1
  end
  local visibleH = visibleRows * ROW_H
  local contentH = n * ROW_H
  local gutter = 0
  if contentH > visibleH then
    gutter = 8 + BAR_W
  end
  local width = PAD_X + ROW_W + gutter + PAD_X
  local height = PAD_TOP + visibleH + PAD_BOT
  scroll:SetHeight(visibleH)

  local widthChanged = math.abs((window:GetWidth() or 0) - width) > 0.5
  local heightChanged = math.abs((window:GetHeight() or 0) - height) > 0.5
  if widthChanged or heightChanged then
    local left, top = window:GetLeft(), window:GetTop()
    window:SetWidth(width)
    window:SetHeight(height)
    if left and top then
      window:ClearAllPoints()
      window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
  end
  return visibleH, contentH
end

local function Refresh()
  if busy or not window then return end
  busy = true

  local n = #rolls
  if n == 0 then
    window:Hide()
    busy = false
    return
  end

  if n > 1 then
    titleText:SetFormattedText("%s (%d)", ITEMS, n)
  else
    titleText:SetText(ITEMS)
  end

  local visibleH, contentH = FitWindow(n)
  window:Show()

  for i = 1, n do
    local roll = rolls[i]
    local row = EnsureRow(i)
    row.rollID = roll.id
    row.link = roll.link
    row.preview = roll.preview
    row.rollTime = roll.time

    SetItemButtonTexture(row.icon, roll.texture)
    if roll.count and roll.count > 1 then
      SetItemButtonCount(row.icon, roll.count)
    else
      SetItemButtonCount(row.icon, 0)
    end

    row.nameText:SetText(roll.name or "")
    local color = ITEM_QUALITY_COLORS[roll.quality]
    if color then
      row.nameText:SetTextColor(color.r, color.g, color.b)
      row.timer:SetStatusBarColor(color.r, color.g, color.b)
    else
      row.nameText:SetTextColor(1, 0.82, 0)
      row.timer:SetStatusBarColor(1, 0.82, 0)
    end

    local maxTime = roll.time or 60000
    if maxTime < 1 then maxTime = 1 end
    row.timer:SetMinMaxValues(0, maxTime)
    local left
    if roll.preview then
      left = roll.left or maxTime
    else
      left = GetLootRollTimeLeft(roll.id) or maxTime
    end
    if left < 0 then left = 0 end
    if left > maxTime then left = maxTime end
    row.timer:SetValue(left)

    SetRollEnabled(row.need, roll.canNeed, roll.reasonNeed)
    SetRollEnabled(row.greed, roll.canGreed, roll.reasonGreed)
    SetRollEnabled(row.disenchant, roll.canDisenchant, roll.reasonDE)
    SetRollEnabled(row.pass, true, nil)

    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -((i - 1) * ROW_H))
    row:Show()
  end

  for i = n + 1, #rows do
    rows[i].rollID = nil
    rows[i].preview = nil
    rows[i].link = nil
    rows[i]:Hide()
  end

  child:SetWidth(ROW_W)
  if contentH < visibleH then
    child:SetHeight(visibleH)
  else
    child:SetHeight(contentH)
  end

  local maxScroll = contentH - visibleH
  if maxScroll < 1 then
    scrollbar:Hide()
    scrollbar:SetMinMaxValues(0, 0)
    scrollbar:SetValue(0)
    scroll:SetVerticalScroll(0)
  else
    scrollbar:Show()
    local value = scrollbar:GetValue() or 0
    if value < 0 then value = 0 end
    if value > maxScroll then value = maxScroll end
    scrollbar:SetMinMaxValues(0, maxScroll)
    scrollbar:SetValue(value)
    scroll:SetVerticalScroll(value)
  end

  if scroll.UpdateScrollChildRect then
    scroll:UpdateScrollChildRect()
  end

  busy = false
end

local function AddRoll(id, rollTime)
  if not id or FindRoll(id) then
    pending[id] = nil
    return
  end

  local texture, name, count, quality, _, canNeed, canGreed, canDisenchant, reasonNeed, reasonGreed, reasonDE, deSkill =
    GetLootRollItemInfo(id)
  if not name then
    pending[id] = rollTime or 60000
    return
  end

  pending[id] = nil
  rolls[#rolls + 1] = {
    id = id,
    time = rollTime or 60000,
    texture = texture,
    name = name,
    count = count,
    quality = quality,
    link = GetLootRollItemLink(id),
    canNeed = canNeed,
    canGreed = canGreed,
    canDisenchant = canDisenchant,
    reasonNeed = ReasonText(canNeed, reasonNeed),
    reasonGreed = ReasonText(canGreed, reasonGreed),
    reasonDE = ReasonText(canDisenchant, reasonDE, deSkill),
  }
  Refresh()
end

function RemoveRoll(id)
  pending[id] = nil
  local index = FindRoll(id)
  if not index then return end
  table.remove(rolls, index)
  Refresh()
end

local function FlushPending()
  local ids = {}
  for id in pairs(pending) do
    ids[#ids + 1] = id
  end
  for i = 1, #ids do
    AddRoll(ids[i], pending[ids[i]])
  end
end

local function RollChoice(roll, mode)
  if mode == 1 then
    if roll.canNeed then return 1 end
    if roll.canGreed then return 2 end
  elseif mode == 2 then
    if roll.canGreed then return 2 end
  elseif mode == 3 then
    if roll.canDisenchant then return 3 end
    if roll.canGreed then return 2 end
  end
  return 0
end

local function RollAll(mode)
  local ids = {}
  local choices = {}
  local i = 1
  while i <= #rolls do
    local roll = rolls[i]
    if roll.preview then
      table.remove(rolls, i)
    else
      ids[#ids + 1] = roll.id
      choices[#choices + 1] = RollChoice(roll, mode)
      i = i + 1
    end
  end
  if #ids == 0 and not next(pending) then
    Refresh()
    return
  end
  for id in pairs(pending) do
    ids[#ids + 1] = id
    choices[#choices + 1] = mode
  end
  for i = 1, #ids do
    RollOnLoot(ids[i], choices[i])
  end
end

local function SuppressBlizzardFrame(frame)
  if not frame or frame.LRWSuppressed then return end
  frame.LRWSuppressed = true
  frame:SetAlpha(0)
  frame:EnableMouse(false)
  frame:HookScript("OnShow", function(self)
    self:SetAlpha(0)
    self:EnableMouse(false)
    self:Hide()
  end)
  if frame:IsShown() then
    frame:Hide()
  end
end

local function SuppressBlizzardRolls()
  local n = NUM_GROUP_LOOT_FRAMES or 4
  if n < 4 then n = 4 end
  for i = 1, n do
    SuppressBlizzardFrame(_G["GroupLootFrame" .. i])
  end
end

local function CreateWindow()
  window = CreateFrame("Frame", "LootRollWindowFrame", UIParent)
  window:SetFrameStrata("HIGH")
  window:SetWidth(PAD_X + ROW_W + 8 + BAR_W + PAD_X)
  window:SetHeight(PAD_TOP + VIEW_H + PAD_BOT)
  window:EnableMouse(true)
  window:EnableMouseWheel(true)
  window:SetMovable(true)
  window:SetClampedToScreen(true)
  window:SetScript("OnMouseWheel", OnMouseWheel)
  window:SetBackdrop({
    bgFile = "Interface\\FrameGeneral\\UI-Background-Rock",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
    tile = true,
    tileSize = 256,
    edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  window:SetBackdropColor(1, 1, 1, 0.45)
  window:SetBackdropBorderColor(1, 1, 1, 0.6)
  window:Hide()

  local header = CreateFrame("Button", nil, window)
  header:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -18)
  header:SetPoint("TOPRIGHT", window, "TOPRIGHT", -210, -18)
  header:SetHeight(22)
  header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function()
    window:StartMoving()
  end)
  header:SetScript("OnDragStop", function()
    window:StopMovingOrSizing()
    SavePosition()
  end)

  titleText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  titleText:SetPoint("LEFT", header, "LEFT", 4, 0)
  titleText:SetJustifyH("LEFT")
  titleText:SetText(ITEMS)

  local function MakeAllButton(rollType, tip, up, down, highlight)
    local button = CreateFrame("Button", nil, window)
    button:SetWidth(26)
    button:SetHeight(26)
    button:SetNormalTexture(up)
    button:SetPushedTexture(down)
    button:SetHighlightTexture(highlight, "ADD")
    button:SetScript("OnClick", function()
      RollAll(rollType)
    end)
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    button:SetFrameLevel(window:GetFrameLevel() + 6)
    if rollType == 0 then
      AlignPassIcon(button)
    end
    return button
  end

  local needAll = MakeAllButton(1, AllTip(NEED),
    "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
    "Interface\\Buttons\\UI-GroupLoot-Dice-Down",
    "Interface\\Buttons\\UI-GroupLoot-Dice-Highlight")
  local greedAll = MakeAllButton(2, AllTip(GREED),
    "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    "Interface\\Buttons\\UI-GroupLoot-Coin-Down",
    "Interface\\Buttons\\UI-GroupLoot-Coin-Highlight")
  local deAll = MakeAllButton(3, AllTip(ROLL_DISENCHANT),
    "Interface\\Buttons\\UI-GroupLoot-DE-Up",
    "Interface\\Buttons\\UI-GroupLoot-DE-Down",
    "Interface\\Buttons\\UI-GroupLoot-DE-Highlight")

  local passAll = MakeAllButton(0, AllTip(PASS),
    "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    "Interface\\Buttons\\UI-GroupLoot-Pass-Down",
    "Interface\\Buttons\\UI-GroupLoot-Pass-Highlight")
  deAll:SetPoint("RIGHT", passAll, "LEFT", -4, 0)
  greedAll:SetPoint("RIGHT", deAll, "LEFT", -4, 0)
  needAll:SetPoint("RIGHT", greedAll, "LEFT", -4, 0)

  local allLabel = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  allLabel:SetPoint("RIGHT", needAll, "LEFT", -6, 0)
  if GetLocale() == "frFR" then
    allLabel:SetText("Tout")
  else
    allLabel:SetText("All")
  end

  scroll = CreateFrame("ScrollFrame", "LootRollWindowScroll", window)
  scroll:SetPoint("TOPLEFT", window, "TOPLEFT", PAD_X, -PAD_TOP)
  scroll:SetWidth(ROW_W)
  scroll:SetHeight(VIEW_H)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", OnMouseWheel)
  scroll:SetFrameLevel(window:GetFrameLevel() + 2)
  passAll:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -4, PAD_TOP - 16)

  child = CreateFrame("Frame", "LootRollWindowChild", scroll)
  child:SetWidth(ROW_W)
  child:SetHeight(VIEW_H)
  scroll:SetScrollChild(child)

  scrollbar = CreateFrame("Slider", "LootRollWindowScrollBar", window, "UIPanelScrollBarTemplate")
  scrollbar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, -2)
  scrollbar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 2)
  scrollbar:SetWidth(BAR_W)
  scrollbar:SetMinMaxValues(0, 0)
  scrollbar:SetValueStep(1)
  scrollbar:SetValue(0)
  scrollbar:Hide()
  scrollbar:SetScript("OnValueChanged", function(_, value)
    scroll:SetVerticalScroll(value or 0)
  end)

  local up = _G["LootRollWindowScrollBarScrollUpButton"]
  local down = _G["LootRollWindowScrollBarScrollDownButton"]
  if up then up:Hide() end
  if down then down:Hide() end

  local thumb = scrollbar:GetThumbTexture()
  if thumb then
    thumb:SetWidth(12)
    thumb:SetHeight(28)
  end

  ApplyPosition()
end

local previewSeq = 0

local PREVIEW_ITEMS = {
  { item = 19019, name = "Thunderfury, Blessed Blade of the Windseeker", quality = 5, texture = "Interface\\Icons\\INV_Sword_39", canNeed = true, canGreed = true, canDisenchant = false, reasonDE = true },
  { item = 16708, name = "Shadowcraft Spaulders", quality = 4, texture = "Interface\\Icons\\INV_Shoulder_25", canNeed = true, canGreed = true, canDisenchant = true },
  { item = 14152, name = "Robe of the Archmage", quality = 4, texture = "Interface\\Icons\\INV_Chest_Cloth_38", canNeed = false, canGreed = true, canDisenchant = true, reasonNeed = true },
  { item = 13446, name = "Major Healing Potion", quality = 1, texture = "Interface\\Icons\\INV_Potion_54", count = 5, canNeed = false, canGreed = true, canDisenchant = false, reasonNeed = true, reasonDE = true },
  { item = 17076, name = "Bonereaver's Edge", quality = 4, texture = "Interface\\Icons\\INV_Sword_12", canNeed = true, canGreed = true, canDisenchant = true },
  { item = 14047, name = "Runecloth", quality = 1, texture = "Interface\\Icons\\INV_Fabric_Purple_01", count = 20, canNeed = true, canGreed = true, canDisenchant = false, reasonDE = true },
}

local function PreviewReason(kind)
  if GetLocale() == "frFR" then
    if kind == "need" then
      return "Votre classe ne peut pas choisir Besoin sur cet objet."
    end
    return "Vous n'avez pas le niveau de désenchantement requis."
  end
  if kind == "need" then
    return "Your class may not roll Need on this item."
  end
  return "You do not have the required Enchanting skill."
end

local function HasPreview()
  for i = 1, #rolls do
    if rolls[i].preview then
      return true
    end
  end
end

local function HasRealRolls()
  for i = 1, #rolls do
    if not rolls[i].preview then
      return true
    end
  end
  return next(pending) ~= nil
end

local function ClearPreview()
  local i = 1
  while i <= #rolls do
    if rolls[i].preview then
      table.remove(rolls, i)
    else
      i = i + 1
    end
  end
  Refresh()
end

local function ShowPreview()
  if not window then
    CreateWindow()
  end
  if HasRealRolls() then
    Print("des rolls sont déjà en cours. Le test attend qu'ils soient finis.")
    return
  end
  if HasPreview() then
    ClearPreview()
    Print("aperçu fermé.")
    return
  end

  for i = 1, #PREVIEW_ITEMS do
    local sample = PREVIEW_ITEMS[i]
    local name, link, quality, _, _, _, _, _, _, texture = GetItemInfo(sample.item)
    previewSeq = previewSeq - 1
    local left = 60000 - ((i - 1) * 9000)
    rolls[#rolls + 1] = {
      id = previewSeq,
      preview = true,
      time = 60000,
      left = left,
      texture = texture or sample.texture,
      name = name or sample.name,
      count = sample.count,
      quality = quality or sample.quality,
      link = link,
      canNeed = sample.canNeed,
      canGreed = sample.canGreed,
      canDisenchant = sample.canDisenchant,
      reasonNeed = sample.reasonNeed and PreviewReason("need") or nil,
      reasonGreed = nil,
      reasonDE = sample.reasonDE and PreviewReason("de") or nil,
    }
  end
  Refresh()
  Print("aperçu affiché. Les clics retirent la ligne sans lancer de roll. /lrw test pour fermer.")
end

local function OnSlash(msg)
  msg = string.lower(Trim(msg))
  if msg == "reset" then
    LootRollWindowDB = DefaultDB()
    ApplyPosition()
    Print("position remise à gauche de l'écran.")
    return
  end
  if msg == "test" or msg == "preview" then
    ShowPreview()
    return
  end
  Print("/lrw test affiche un aperçu. /lrw reset remet la fenêtre à gauche.")
end

driver:SetScript("OnUpdate", function(_, elapsed)
  elapsed = elapsed or 0
  if window and window:IsShown() then
    for i = 1, #rolls do
      local row = rows[i]
      local roll = rolls[i]
      if row and row.timer and roll then
        local maxTime = roll.time or 60000
        local left
        if roll.preview then
          left = (roll.left or maxTime) - (elapsed * 1000)
          if left < 0 then left = 0 end
          roll.left = left
        else
          left = GetLootRollTimeLeft(roll.id) or 0
          if left < 0 then left = 0 end
          if left > maxTime then left = maxTime end
        end
        row.timer:SetValue(left)
      end
    end
  end

  if next(pending) then
    FlushPending()
  end

  if driver.LRWQueue then
    driver.LRWQueue = nil
    Refresh()
  end
end)

driver:SetScript("OnEvent", function(_, event, arg1, arg2)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    InitDB()
    return
  end

  if event == "PLAYER_LOGIN" then
    CreateWindow()
    SuppressBlizzardRolls()
    if type(GroupLootFrame_OpenNewFrame) == "function" then
      hooksecurefunc("GroupLootFrame_OpenNewFrame", SuppressBlizzardRolls)
    end
    Print("actif. /lrw test affiche un aperçu hors donjon. La croix passe sur tout.")
    return
  end

  if event == "START_LOOT_ROLL" then
    AddRoll(arg1, arg2)
    SuppressBlizzardRolls()
    return
  end

  if event == "CANCEL_LOOT_ROLL" then
    RemoveRoll(arg1)
  end
end)

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("START_LOOT_ROLL")
driver:RegisterEvent("CANCEL_LOOT_ROLL")

SLASH_LOOTROLLWINDOW1 = "/lrw"
SLASH_LOOTROLLWINDOW2 = "/lootroll"
SlashCmdList["LOOTROLLWINDOW"] = OnSlash
