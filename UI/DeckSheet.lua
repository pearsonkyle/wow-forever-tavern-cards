-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- The deck list written on the book's right page while a deck is edited: name, count, mana curve,
-- the cards (click one to take it out; cards you don't own are marked with a red X), and Remove all / Card back /
-- Auto-fill / Done.

local TC = TavernCards_NS
local Art = TC.Art
local Decks = TC.Decks

local DeckSheet = {}
TC.DeckSheet = DeckSheet

local INK = { 0.22, 0.14, 0.06 }

function DeckSheet:Create(page, onDone)
    local sheet = CreateFrame("Frame", nil, page)
    sheet:SetPoint("TOPLEFT", 34, -(TC.PAGE_BAND + 8))   -- on the parchment, below the page art's dark top
    sheet:SetPoint("BOTTOMRIGHT", -30, 22)

    sheet.classIcon = sheet:CreateTexture(nil, "ARTWORK")
    sheet.classIcon:SetSize(28, 28)
    sheet.classIcon:SetPoint("TOPLEFT", 0, 0)

    local name = CreateFrame("EditBox", nil, sheet, "InputBoxTemplate")
    name:SetSize(170, 22)
    name:SetPoint("LEFT", sheet.classIcon, "RIGHT", 12, 0)
    name:SetAutoFocus(false)
    name:SetMaxLetters(32)
    name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    name:SetScript("OnEscapePressed", function(self)
        self:SetText(sheet.deck and sheet.deck.name or "")
        self:ClearFocus()
    end)
    name:SetScript("OnEditFocusLost", function(self)
        local text = strtrim(self:GetText() or "")
        if sheet.deck and text ~= "" then
            sheet.deck.name = text
        end
    end)
    sheet.nameBox = name

    sheet.count = sheet:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    sheet.count:SetPoint("TOPRIGHT", 0, -4)

    -- Mana curve: eight little columns, 0 .. 7+.
    sheet.bars = {}
    for c = 0, 7 do
        local bar = sheet:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(0.2, 0.42, 0.85, 0.85)
        bar:SetWidth(16)
        bar:SetPoint("BOTTOMLEFT", sheet, "TOPLEFT", 4 + c * 22, -88)
        local label = sheet:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")
        label:SetPoint("TOP", bar, "BOTTOM", 0, -2)
        label:SetText(c == 7 and "7+" or c)
        bar.n = sheet:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")   -- how many, above the column
        bar.n:SetPoint("BOTTOM", bar, "TOP", 0, 1)
        sheet.bars[c] = bar
    end
    -- What the deck is made of: "18 minions · 10 spells · 2 weapons".
    sheet.kinds = sheet:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")
    sheet.kinds:SetPoint("TOPLEFT", sheet, "TOPLEFT", 4, -104)

    sheet.problems = sheet:CreateFontString(nil, "OVERLAY", "GameFontBlackSmall")
    sheet.problems:SetPoint("TOPLEFT", 190, -50)
    sheet.problems:SetPoint("RIGHT", -46, 0)

    -- The deck's card back: click it (or Card back below) to choose another.
    sheet.back = TC.CardBacks:Create(sheet, 34, 50)
    sheet.back:SetPoint("TOPRIGHT", -4, -34)
    local backBtn = CreateFrame("Button", nil, sheet)
    backBtn:SetAllPoints(sheet.back)
    backBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    backBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Card back: " .. TC.CardBacks:Name(sheet.back.backId), 1, 0.82, 0)
        GameTooltip:AddLine("Click to choose the back your opponents see.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    backBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function chooseBack()
        if sheet.deck then
            TC.CardBacks:Choose(sheet.deck, function(id) sheet.back:SetBack(id) end)
        end
    end
    backBtn:SetScript("OnClick", chooseBack)
    sheet.problems:SetJustifyH("LEFT")
    sheet.problems:SetJustifyV("TOP")

    local box = CreateFrame("Frame", nil, sheet, "WowScrollBoxList")
    box:SetPoint("TOPLEFT", 0, -118)
    box:SetPoint("BOTTOMRIGHT", -16, 34)
    local scrollBar = CreateFrame("EventFrame", nil, sheet, "MinimalScrollBar")
    scrollBar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
    scrollBar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)

    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(21)
    view:SetElementInitializer("BackdropTemplate", function(row, data)
        if not row.name then
            row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
            row.cost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.cost:SetPoint("LEFT", 4, 0)
            row.cost:SetWidth(18)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(17, 17)
            row.icon:SetPoint("LEFT", 26, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.name:SetPoint("RIGHT", -50, 0)
            row.name:SetJustifyH("LEFT")
            row.n = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.n:SetPoint("RIGHT", -6, 0)
            -- Copies you don't own: a red X beside the count.
            row.missing = row:CreateTexture(nil, "OVERLAY")
            row.missing:SetSize(14, 14)
            row.missing:SetPoint("RIGHT", row.n, "LEFT", -3, 0)
            row.missing:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
            row.hl = row:CreateTexture(nil, "HIGHLIGHT")
            row.hl:SetAllPoints()
            row.hl:SetColorTexture(1, 1, 1, 0.12)
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                TC:CardTooltip(self.id)
                if self.short and self.short > 0 then
                    GameTooltip:AddLine(("You're missing %d of the copies in this deck."):format(self.short), 1, 0.3, 0.3)
                end
                GameTooltip:AddLine("Click to remove one copy.", 0.5, 0.75, 1)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row:SetScript("OnMouseUp", function(self)
                if sheet.deck and Decks:Remove(sheet.deck, self.id) then
                    Art:Play("IG_MAINMENU_OPTION_CHECKBOX_OFF")
                    sheet:Refresh()
                    if sheet.onChange then sheet.onChange() end
                end
            end)
        end
        local card = TC.Cards[data.id]
        row.id = data.id
        local r, g, b = Art:RarityColor(card.rarity)
        local have = math.min(data.n, TC.Collection:Count(data.id))
        row.short = data.n - have
        row.cost:SetText(card.cost)
        row.icon:SetTexture(Art:Icon(data.id))
        row.name:SetText(card.name)
        row.name:SetTextColor(r, g, b)
        row.missing:SetShown(row.short > 0)
        if row.short > 0 then
            -- Not owned: a red row, and how many of the deck's copies you have ("0/2").
            row:SetBackdropColor(0.45, 0.06, 0.05, 0.9)
            row.n:SetText(("|cffff5040%d/%d|r"):format(have, data.n))
        else
            row:SetBackdropColor(r * 0.25, g * 0.25, b * 0.25, 0.85)
            row.n:SetText(card.rarity == "LEGENDARY" and "|cffff8000*|r" or (data.n > 1 and data.n or ""))
        end
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, scrollBar, view)
    sheet.box = box

    -- Four buttons across the page: Remove all (away from Done), Card back, Auto-fill, Done.
    local BTN_W, BTN_GAP = 86, 6
    local done = CreateFrame("Button", nil, sheet, "UIPanelButtonTemplate")
    done:SetSize(BTN_W, 24)
    done:SetPoint("BOTTOMRIGHT", 0, 0)
    done:SetText(DONE or "Done")
    done:SetScript("OnClick", function()
        name:ClearFocus()
        onDone()
    end)
    local fill = CreateFrame("Button", nil, sheet, "UIPanelButtonTemplate")
    fill:SetSize(BTN_W, 24)
    fill:SetPoint("RIGHT", done, "LEFT", -BTN_GAP, 0)
    fill:SetText("Auto-fill")
    local backButton = CreateFrame("Button", nil, sheet, "UIPanelButtonTemplate")
    backButton:SetSize(BTN_W, 24)
    backButton:SetPoint("RIGHT", fill, "LEFT", -BTN_GAP, 0)
    backButton:SetText("Card back")
    backButton:SetScript("OnClick", chooseBack)
    local clear = CreateFrame("Button", nil, sheet, "UIPanelButtonTemplate")
    clear:SetSize(BTN_W, 24)
    clear:SetPoint("RIGHT", backButton, "LEFT", -BTN_GAP, 0)
    clear:SetText("Remove all")
    clear:SetScript("OnClick", function()
        local deck = sheet.deck
        if not deck or Decks:Count(deck) == 0 then return end
        -- Only the deck the question names: the dialog stays open if the player moves on to another deck.
        TC:Confirm(("Remove all %d cards from %s?"):format(Decks:Count(deck), deck.name), function()
            if sheet.deck == deck then sheet:Clear() end
        end)
    end)
    sheet.clearButton = clear

    -- Empties the deck (name, class and card back stay).
    function sheet:Clear()
        if not self.deck then return end
        wipe(self.deck.cards)
        Art:Play("IG_MAINMENU_OPTION_CHECKBOX_OFF")
        self:Refresh()
        if self.onChange then self.onChange() end
    end
    fill:SetScript("OnClick", function()
        if not sheet.deck then return end
        local before = Decks:Count(sheet.deck)
        local after = Decks:Fill(sheet.deck)
        if after == before then
            UIErrorsFrame:AddMessage("No more playable cards you own fit this deck.", 1, 0.1, 0.1)
        end
        sheet:Refresh()
        if sheet.onChange then sheet.onChange() end
    end)
    fill:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Auto-fill")
        GameTooltip:AddLine("Complete the deck with playable cards you own, following a sensible mana curve.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fill:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function sheet:SetDeck(deck)
        self.deck = deck
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[deck.class]
        if coords then
            self.classIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            self.classIcon:SetTexCoord(unpack(coords))
        else
            self.classIcon:SetTexture(Art:Icon(TC.CardOrder[1]))
        end
        name:SetText(deck.name)
        self.back:SetBack(deck.back or TC.CardBacks.DEFAULT)
        self:Refresh()
    end

    function sheet:Refresh()
        local deck = self.deck
        if not deck then return end
        local n = Decks:Count(deck)
        self.clearButton:SetEnabled(n > 0)
        self.count:SetText(("%d / %d"):format(n, Decks.SIZE))
        self.count:SetTextColor(n == Decks.SIZE and 0.1 or 0.55, n == Decks.SIZE and 0.45 or 0.08, 0.05)
        local curve, top = Decks:Curve(deck), 1
        for c = 0, 7 do top = math.max(top, curve[c]) end
        for c = 0, 7 do
            self.bars[c]:SetHeight(math.max(1, 40 * curve[c] / top))
            self.bars[c]:SetAlpha(curve[c] > 0 and 1 or 0.25)
            self.bars[c].n:SetText(curve[c] > 0 and curve[c] or "")
        end
        local kinds = { MINION = 0, SPELL = 0, WEAPON = 0, LOCATION = 0 }
        for id, k in pairs(deck.cards) do
            local card = TC.Cards[id]
            if card and kinds[card.type] then kinds[card.type] = kinds[card.type] + k end
        end
        local parts = {}
        for _, kind in ipairs({ { "MINION", "minion" }, { "SPELL", "spell" }, { "WEAPON", "weapon" }, { "LOCATION", "location" } }) do
            local k = kinds[kind[1]]
            if k > 0 then parts[#parts + 1] = ("%d %s%s"):format(k, kind[2], k == 1 and "" or "s") end
        end
        self.kinds:SetText(table.concat(parts, "  ·  "))
        local problems = Decks:Problems(deck)
        if #problems == 0 then
            self.problems:SetText("|cff1a6610Ready to play|r")
        else
            self.problems:SetText(table.concat(problems, "\n"))
            self.problems:SetTextColor(INK[1], INK[2], INK[3])
        end
        local provider = CreateDataProvider()
        local seen = {}
        for _, id in ipairs(Decks:CardList(deck)) do
            if not seen[id] then
                seen[id] = true
                provider:Insert({ id = id, n = deck.cards[id] })
            end
        end
        self.box:SetDataProvider(provider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    end

    return sheet
end
