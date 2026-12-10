-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- The card book: a native portrait window with bottom tabs, sized around the spellbook page art.
--   TC:ToggleWindow()          TC:ShowWindow("collection" | "decks" | "play" | "ledger")
-- Panels register with TC:RegisterPanel(key, title, builder); builder(parent) returns a frame
-- that may define :Refresh().

local TC = TavernCards_NS
local Art = TC.Art

local PAGE_HEIGHT = 580
-- The spellbook page art has a dark strip across its top before the parchment starts: panels put their toolbars
-- on it and their content below it.
TC.PAGE_BAND = 48
local TOOLBAR = 64   -- title bar + toolbar above the pages
local FOOTER = 42    -- paging + progress under the pages

local panels, order = {}, {}
local window

function TC:RegisterPanel(key, title, builder)
    panels[key] = { key = key, title = title, builder = builder }
    order[#order + 1] = key
end

-- The card book's size (Options > AddOns > Tavern Cards): a little bigger than the game's own windows by
-- default, so the cards and their text read comfortably.
TC.BOOK_SCALES = { 0.85, 0.95, 1.05, 1.15, 1.25, 1.35, 1.5 }
function TC:BookScale()
    local s = self.db and self.db.settings.bookScale
    return (type(s) == "number" and s >= 0.7 and s <= 1.6) and s or 1.05
end

function TC:SetBookScale(scale)
    self.db.settings.bookScale = scale
    if window then window:SetScale(scale) end
end

-- The page art decides the book's proportions; fall back to a sensible ratio if it is missing.
function TC:PageSize()
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("spellbook-Page-Left-C60")
    local width = PAGE_HEIGHT * 0.78
    if info and info.height and info.height > 0 then
        width = math.floor(info.width * PAGE_HEIGHT / info.height + 0.5)
        width = math.max(340, math.min(width, 460))
    end
    return width, PAGE_HEIGHT
end

-- A full open book behind a panel: the same spellbook pages the card book uses, so every tab has a
-- complete, readable parchment (the old quest-scroll texture left a dark band at the bottom).
function TC:BookPages(panel)
    local pages = {}
    for i, atlasName in ipairs({ "spellbook-Page-Left-C60", "spellbook-Page-Right-C60" }) do
        local t = panel:CreateTexture(nil, "BACKGROUND")
        if i == 1 then
            t:SetPoint("TOPLEFT", 2, -2)
            t:SetPoint("BOTTOMRIGHT", panel, "BOTTOM", 0, 2)
        else
            t:SetPoint("TOPLEFT", panel, "TOP", 0, -2)
            t:SetPoint("BOTTOMRIGHT", -2, 2)
        end
        if TC.Compat:HasAtlas(atlasName) then
            t:SetAtlas(atlasName)
        else
            t:SetTexture("Interface\\QuestFrame\\QuestBG")
            t:SetTexCoord(0, 0.6, 0, 0.75)
        end
        pages[i] = t
    end
    return pages
end

-- Where text goes on those pages: below the page's top edge, inside each page and clear of the
-- crease between them. Offsets are from the panel's top-left.
function TC:BookLayout()
    local pageW = self:PageSize()
    return { top = -72, left = 46, right = pageW + 36, width = pageW - 84 }
end

local function createFrame()
    local f
    for _, template in ipairs({ "PortraitFrameTemplate", "ButtonFrameTemplate" }) do
        local ok, frame = pcall(CreateFrame, "Frame", "TavernCardsFrame", UIParent, template)
        if ok and frame then
            f = frame
            break
        end
    end
    if not f then
        f = CreateFrame("Frame", "TavernCardsFrame", UIParent, "BackdropTemplate")
        f:SetBackdrop({ bgFile = "Interface\\FrameGeneral\\UI-Background-Rock",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", tile = true, tileSize = 256, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 } })
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -3, -3)
        f.CloseButton = close
    end
    if ButtonFrameTemplate_HidePortrait and f.Inset then
        -- ButtonFrameTemplate: keep its inset hidden, the pages are our inset.
        f.Inset:Hide()
    end
    return f
end

local function setTitle(f, text)
    if f.SetTitle then
        f:SetTitle(text)
    elseif f.TitleContainer and f.TitleContainer.TitleText then
        f.TitleContainer.TitleText:SetText(text)
    elseif f.TitleText then
        f.TitleText:SetText(text)
    end
end

local function setPortrait(f, texture)
    local portrait = (f.PortraitContainer and f.PortraitContainer.portrait) or f.portrait
    if not portrait then
        return
    end
    portrait:SetTexture(texture)
    if not f.tcPortraitMask then
        local mask = f:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(portrait)
        portrait:AddMaskTexture(mask)
        f.tcPortraitMask = mask
    end
end

local function selectTab(key, arg)
    window.active = key
    for i, k in ipairs(order) do
        local tab = window.tabs[i]
        local selected = k == key
        if PanelTemplates_SelectTab and PanelTemplates_DeselectTab then
            if selected then PanelTemplates_SelectTab(tab) else PanelTemplates_DeselectTab(tab) end
        end
        local panel = panels[k]
        if selected and not panel.frame then
            panel.frame = panel.builder(window.content)
            panel.frame:SetAllPoints(window.content)
        end
        if panel.frame then
            panel.frame:SetShown(selected)
        end
    end
    setTitle(window, "Tavern Cards - " .. panels[key].title)
    local frame = panels[key].frame
    if frame and frame.Open then
        frame:Open(arg)
    end
    if frame and frame.Refresh then
        frame:Refresh()
    end
    TC.Pad:Validate(window)
    TC.Pad:RefreshHints()
end

-- The card book with a controller: LB and RB turn the tabs, LT and RT the pages, A clicks, X crafts a
-- copy, Y disenchants one, B closes (or says no to a question). Everything clickable on the open tab is reachable.
local function attachPad(f)
    local Pad = TC.Pad
    local function tabStep(dir)
        for i, k in ipairs(order) do
            if k == f.active and order[i + dir] then
                Art:Play("IG_CHARACTER_INFO_TAB")
                return selectTab(order[i + dir])
            end
        end
    end
    local function pageStep(dir)
        local panel = f.active and panels[f.active].frame
        if panel and panel.TurnPage then panel:TurnPage(dir) end
    end
    Pad:Attach(f, {
        candidates = function()
            local dialog = Pad.DialogFrames()
            if dialog then return dialog end
            local out = {}
            local panel = f.active and panels[f.active].frame
            if panel then Pad.Clickables(panel, out) end
            for _, tab in ipairs(f.tabs) do out[#out + 1] = tab end
            if f.CloseButton then out[#out + 1] = f.CloseButton end
            return out
        end,
        default = function(frames)
            for _, w in ipairs(frames) do
                if w.id then return w end
            end
            return frames[1]
        end,
        back = function()
            local _, dialog = Pad.DialogFrames()
            if dialog then
                dialog.no:Click()
            else
                -- Closing the book from inside a controller press made the game refuse one of its own calls
                -- (SetPreferredGamepadInteractionMode), so the close waits for the next frame.
                C_Timer.After(0, function() f:Hide() end)
            end
        end,
        keys = {
            PADLSHOULDER = function() if not Pad.DialogFrames() then tabStep(-1) end end,
            PADRSHOULDER = function() if not Pad.DialogFrames() then tabStep(1) end end,
            PADLTRIGGER = function() if not Pad.DialogFrames() then pageStep(-1) end end,
            PADRTRIGGER = function() if not Pad.DialogFrames() then pageStep(1) end end,
            -- The card's right-click menu is the game's own, which a controller press can't open safely:
            -- its craft and disenchant are on X and Y instead.
            PAD3 = function(current)
                if current and current.id and not Pad.DialogFrames() then
                    TC.CardWidget.CraftOne(current.id)
                end
            end,
            PAD4 = function(current)
                if current and current.id and not Pad.DialogFrames() then
                    TC.CardWidget.DisenchantOne(current.id)
                end
            end,
        },
        hints = function()
            local G = Pad.Glyph
            if Pad.DialogFrames() then return ("%s Choose   %s No"):format(G("PAD1"), G("PAD2")) end
            return ("%s Select   %s Craft   %s Disenchant   %s/%s Tabs   %s/%s Pages   %s Close"):format(G("PAD1"),
                G("PAD3"), G("PAD4"), G("PADLSHOULDER"), G("PADRSHOULDER"), G("PADLTRIGGER"), G("PADRTRIGGER"),
                G("PAD2"))
        end,
    })
end

local function build()
    local pageW, pageH = TC:PageSize()
    local f = createFrame()
    window = f
    f:SetSize(pageW * 2 + 28, pageH + TOOLBAR + FOOTER + 30)
    f:SetPoint("CENTER", 0, 20)
    f:SetScale(TC:BookScale())
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    setPortrait(f, "Interface\\Icons\\INV_Misc_Ticket_Tarot_Stack_01")
    tinsert(UISpecialFrames, "TavernCardsFrame")
    -- HideUIPanel is blocked in combat; a plain Hide is always allowed for our frame.
    if f.CloseButton then
        f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    end
    f:SetScript("OnShow", function() Art:Play("IG_SPELLBOOK_OPEN") end)
    f:SetScript("OnHide", function() Art:Play("IG_SPELLBOOK_CLOSE") end)

    f.content = CreateFrame("Frame", nil, f)
    f.content:SetPoint("TOPLEFT", 12, -30)
    f.content:SetPoint("BOTTOMRIGHT", -12, 10)

    f.tabs = {}
    for i, key in ipairs(order) do
        local ok, tab = pcall(CreateFrame, "Button", "TavernCardsFrameTab" .. i, f, "PanelTabButtonTemplate")
        if not ok then
            tab = CreateFrame("Button", "TavernCardsFrameTab" .. i, f, "UIPanelButtonTemplate")
            tab:SetSize(110, 24)
        end
        tab:SetID(i)
        tab:SetText(panels[key].title)
        if PanelTemplates_TabResize then
            pcall(PanelTemplates_TabResize, tab, 0)
        end
        if i == 1 then
            tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
        else
            tab:SetPoint("TOPLEFT", f.tabs[i - 1], "TOPRIGHT", 3, 0)
        end
        tab:SetScript("OnClick", function()
            Art:Play("IG_CHARACTER_INFO_TAB")
            selectTab(key)
        end)
        f.tabs[i] = tab
    end
    if PanelTemplates_SetNumTabs then
        PanelTemplates_SetNumTabs(f, #order)
    end
    attachPad(f)
    return f
end

function TC:ShowWindow(key, arg)
    if not window then
        build()
    end
    window:Show()
    selectTab(panels[key] and key or window.active or order[1], arg)
end

function TC:ToggleWindow()
    if window and window:IsShown() then
        window:Hide()
    else
        self:ShowWindow(window and window.active or order[1])
    end
end

function TC:RefreshWindow()
    if window and window:IsShown() and window.active then
        local frame = panels[window.active].frame
        if frame and frame.Refresh then
            frame:Refresh()
        end
        TC.Pad:Validate(window)
    end
end

-- Toasts and links open the book on a card.
function TC:ShowCard(id)
    self:ShowWindow("collection")
    local frame = panels.collection and panels.collection.frame
    if frame and frame.FocusCard then
        frame:FocusCard(id)
    end
end

-- Opens the book as a deck editor: cards on the left page, the deck on the right.
function TC:EditDeck(deck)
    self:ShowWindow("collection")
    local frame = panels.collection.frame
    frame:EditDeck(deck)
end

-- The journey toast opens the book on what was just collected.
function TC:ShowCollected()
    self:ShowWindow("collection")
    local frame = panels.collection and panels.collection.frame
    if frame and frame.ShowOwned then
        frame:ShowOwned()
    end
end

TC.Collection:Subscribe(function()
    TC:RefreshWindow()
end)
