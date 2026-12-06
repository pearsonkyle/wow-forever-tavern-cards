-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- Controller support: a focus ring that the D-pad or left stick moves between the buttons of a window,
-- with the face buttons mapped to what the mouse already does. Nothing here plays the game itself: A clicks
-- the focused button (so every rule check in the click handlers still applies), and moving the focus fires
-- the button's own OnEnter, so the same tooltips appear.
--
--   TC.Pad.Nearest(items, cur, dir)   pure: the item nearest to cur in a direction (items: { {x=, y=}, ... })
--   TC.Pad:Attach(host, spec)         spec = { candidates = fn -> frames, default = fn -> frame,
--                                              back = fn -> handled, keys = { PAD3 = fn, ... },
--                                              hints = fn -> text, hintY = pixels up from the bottom }
-- A host is a frame that takes the pad's buttons while it is shown (the card book, the tavern table).

local TC = TavernCards_NS

local Pad = { active = false, current = nil, host = nil }
TC.Pad = Pad

local DPAD = { PADDUP = "UP", PADDDOWN = "DOWN", PADDLEFT = "LEFT", PADDRIGHT = "RIGHT" }
local VEC = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local STICK_ON, STICK_OFF = 0.55, 0.3
local REPEAT_FIRST, REPEAT_NEXT = 0.32, 0.17

-- The button's colour in the hint line, like the face buttons of a controller.
local GLYPH = {
    PAD1 = { "A", "4cd964" }, PAD2 = { "B", "ff5a4d" }, PAD3 = { "X", "4da6ff" }, PAD4 = { "Y", "ffd60a" },
    PADLSHOULDER = { "LB", "ffffff" }, PADRSHOULDER = { "RB", "ffffff" },
    PADLTRIGGER = { "LT", "ffffff" }, PADRTRIGGER = { "RT", "ffffff" },
    PADFORWARD = { "Start", "ffffff" }, PADBACK = { "Select", "ffffff" },
    DPAD = { "D-pad", "ffffff" }, RSTICK = { "Right stick", "ffffff" },
}

function Pad.Glyph(button)
    local g = GLYPH[button]
    if not g then return button end
    return ("|cff%s%s|r"):format(g[2], g[1])
end

function Pad:Enabled()
    local s = TC.db and TC.db.settings
    return not (s and s.gamepad == false)
end

-- ---- geometry (pure) ---------------------------------------------------------------------------

-- Nearest item from cur in dir. Along the direction counts once, off to the side twice, so "right" prefers the
-- card beside you to a card a row away. Returns nil when nothing lies that way.
function Pad.Nearest(items, cur, dir)
    local v = VEC[dir]
    if not v or not cur then return nil end
    local best, bestScore
    for _, it in ipairs(items) do
        if it ~= cur then
            local dx, dy = it.x - cur.x, it.y - cur.y
            local along = dx * v[1] + dy * v[2]
            if along > 1 then
                local side = math.abs(dx * v[2] - dy * v[1])
                local score = along + 2 * side
                if not bestScore or score < bestScore then
                    best, bestScore = it, score
                end
            end
        end
    end
    return best
end

-- Frames to {x, y, frame} (centres, in screen units so frames at different scales compare).
local function placed(frames)
    local items = {}
    for _, f in ipairs(frames) do
        local x, y = f:GetCenter()
        if x and y then
            local s = f:GetEffectiveScale() or 1
            items[#items + 1] = { x = x * s, y = y * s, frame = f }
        end
    end
    return items
end

-- ---- the ring and the hint line ----------------------------------------------------------------

local function buildRing()
    local r = CreateFrame("Frame", nil, UIParent)
    r:SetFrameStrata("TOOLTIP")
    r:SetFrameLevel(1)
    r.edges = {}
    for i = 1, 4 do
        local t = r:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.82, 0.1, 0.95)
        r.edges[i] = t
    end
    r.edges[1]:SetPoint("TOPLEFT") r.edges[1]:SetPoint("TOPRIGHT") r.edges[1]:SetHeight(3)
    r.edges[2]:SetPoint("BOTTOMLEFT") r.edges[2]:SetPoint("BOTTOMRIGHT") r.edges[2]:SetHeight(3)
    r.edges[3]:SetPoint("TOPLEFT") r.edges[3]:SetPoint("BOTTOMLEFT") r.edges[3]:SetWidth(3)
    r.edges[4]:SetPoint("TOPRIGHT") r.edges[4]:SetPoint("BOTTOMRIGHT") r.edges[4]:SetWidth(3)
    r:Hide()
    return r
end

local function showRing(frame)
    Pad.ring = Pad.ring or buildRing()
    local r = Pad.ring
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", frame, "TOPLEFT", -5, 5)
    r:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 5, -5)
    r:Show()
end

-- The hint line sits inside the window's bottom edge on a dark strip, so it reads on parchment and
-- never touches the window's border.
local function hint(host)
    if not host.padHint then
        local strip = CreateFrame("Frame", nil, host)
        strip:SetFrameLevel(host:GetFrameLevel() + 100)
        strip:SetHeight(22)
        strip:SetPoint("BOTTOM", host, "BOTTOM", 0, host.padSpec.hintY or 34)
        strip.bg = strip:CreateTexture(nil, "BACKGROUND")
        strip.bg:SetAllPoints()
        strip.bg:SetColorTexture(0, 0, 0, 0.7)
        strip.text = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        strip.text:SetPoint("CENTER")
        host.padHint = strip
    end
    return host.padHint
end

function Pad:RefreshHints()
    local host = self.host
    if not host or not host.padSpec then return end
    local strip = hint(host)
    if self.active and host:IsShown() and host.padSpec.hints then
        local text = host.padSpec.hints()
        strip.text:SetText(text)
        strip:SetWidth((strip.text:GetStringWidth() or 400) + 24)
        strip:Show()
    else
        strip:Hide()
    end
end

-- ---- focus -------------------------------------------------------------------------------------

local function fire(frame, script)
    local fn = frame and frame.GetScript and frame:GetScript(script)
    if fn then pcall(fn, frame) end
end

function Pad:SetFocus(frame)
    if self.current and self.current ~= frame then fire(self.current, "OnLeave") end
    self.current = frame
    if frame then
        showRing(frame)
        fire(frame, "OnEnter")
    elseif self.ring then
        self.ring:Hide()
    end
end

function Pad:Deactivate()
    if not self.active then return end
    self.active = false
    if self.current then fire(self.current, "OnLeave") end
    self.current = nil
    if self.ring then self.ring:Hide() end
    self:RefreshHints()
end

local function candidates(host)
    local out = {}
    for _, f in ipairs(host.padSpec.candidates() or {}) do
        if f:IsShown() then out[#out + 1] = f end
    end
    return out
end

-- Moves the focus one step; with nothing focused (or the focused frame gone) it lands on the default.
function Pad:Move(host, dir)
    local frames = candidates(host)
    if #frames == 0 then return end
    local items = placed(frames)
    local cur
    for _, it in ipairs(items) do
        if it.frame == self.current then cur = it break end
    end
    if not cur then
        return self:SetFocus(host.padSpec.default and host.padSpec.default(frames) or frames[1])
    end
    local nxt = Pad.Nearest(items, cur, dir)
    if nxt then self:SetFocus(nxt.frame) end
end

-- Reading order: the top row first, left to right inside a row.
function Pad.ReadingOrder(items)
    table.sort(items, function(a, b)
        local ra, rb = math.floor(a.y / 80), math.floor(b.y / 80)
        if ra ~= rb then return ra > rb end
        return a.x < b.x
    end)
    return items
end

-- One step through everything reachable in reading order, wrapping round: the right stick. It reaches every
-- choice even when the D-pad's nearest-neighbour steps would not.
function Pad:Cycle(host, step)
    local frames = candidates(host)
    if #frames == 0 then return end
    local items = Pad.ReadingOrder(placed(frames))
    local at
    for i, it in ipairs(items) do
        if it.frame == self.current then at = i break end
    end
    local nxt = at and items[(at - 1 + step) % #items + 1] or items[step > 0 and 1 or #items]
    self:SetFocus(nxt.frame)
end

function Pad:Focus(frame)
    if frame and frame:IsShown() then self:SetFocus(frame) end
end

-- A window that was reshaped (a refresh, a closed dialog) may have lost the focused frame.
function Pad:Validate(host)
    if not self.active or self.host ~= host then return end
    local cur = self.current
    local frames = candidates(host)
    for _, f in ipairs(frames) do
        if f == cur then
            showRing(cur)
            return
        end
    end
    -- The focused frame went away (a tab changed, a card was played): its tooltip goes with it.
    if cur then fire(cur, "OnLeave") end
    if #frames > 0 then
        self.current = nil
        self:SetFocus(host.padSpec.default and host.padSpec.default(frames) or frames[1])
    else
        self.current = nil
        if self.ring then self.ring:Hide() end
    end
end

-- ---- input -------------------------------------------------------------------------------------

local function click(frame)
    if frame and frame.Click and (not frame.IsEnabled or frame:IsEnabled()) then
        frame:Click("LeftButton")
    end
end

-- Returns true when the button was used (so it isn't passed on to the game).
function Pad:OnButton(host, button)
    local spec = host.padSpec
    if not spec or not self:Enabled() then return false end
    if self.host ~= host then
        if self.current then fire(self.current, "OnLeave") end
        self.host, self.current = host, nil
    end
    local dir = DPAD[button]
    local known = dir or button == "PAD1" or button == "PAD2" or (spec.keys and spec.keys[button])
    if not known then return false end
    if not self.active then
        -- The first press only shows where the focus is, so a stray press does nothing.
        self.active = true
        self:SetFocus(spec.default and spec.default(candidates(host)) or candidates(host)[1])
        self:RefreshHints()
        return true
    end
    if dir then
        self:Move(host, dir)
    elseif button == "PAD1" then
        if not self.current then
            self:SetFocus(spec.default and spec.default(candidates(host)) or candidates(host)[1])
        else
            click(self.current)
        end
    elseif button == "PAD2" then
        if spec.back then spec.back() end
    elseif spec.keys and spec.keys[button] then
        spec.keys[button](self.current)
    end
    -- What a press changed (a step finished, a dialog opened) may have moved the candidates.
    self:Validate(host)
    self:RefreshHints()
    return true
end

-- The sticks: the dominant direction past the dead zone, repeating while it is held. The left stick moves
-- the focus like the D-pad; the right stick steps through every choice in reading order.
function Pad:OnStick(host, x, y, right)
    if not host.padSpec or not self:Enabled() then return end
    local len = math.sqrt(x * x + y * y)
    host.padStick = host.padStick or {}
    local key = right and "R" or "L"
    local state = host.padStick[key] or {}
    host.padStick[key] = state
    if len < STICK_OFF then
        state.dir, state.nextAt = nil, nil
        return
    end
    if len < STICK_ON then return end
    local dir
    if math.abs(x) > math.abs(y) then dir = x > 0 and "RIGHT" or "LEFT" else dir = y > 0 and "UP" or "DOWN" end
    local now = GetTime()
    if dir ~= state.dir then
        state.dir, state.nextAt = dir, now + REPEAT_FIRST
    elseif now >= (state.nextAt or 0) then
        state.nextAt = now + REPEAT_NEXT
    else
        return
    end
    if not self.active then
        self:OnButton(host, "PADDUP")   -- the first push only shows where the focus is
        if right then
            -- ...which for the right stick is the first choice in reading order
            if self.current then fire(self.current, "OnLeave") end
            self.current = nil
            self:Cycle(host, 1)
        end
        return
    end
    if right then
        self:Cycle(host, (dir == "RIGHT" or dir == "DOWN") and 1 or -1)
    else
        self:Move(host, dir)
    end
    self:RefreshHints()
end

-- Using the mouse (or a touch) again puts the ring away. Made on first use, not at load.
local function watchMouse()
    if Pad.watcher then return end
    Pad.watcher = CreateFrame("Frame")
    for _, event in ipairs({ "GLOBAL_MOUSE_DOWN", "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
        pcall(Pad.watcher.RegisterEvent, Pad.watcher, event)
    end
    Pad.watcher:SetScript("OnEvent", function(_, event, addon, fn)
        if event == "GLOBAL_MOUSE_DOWN" then
            Pad:Deactivate()
        elseif addon == "TavernCards" then
            -- The game says an action was refused: name it, with the last pad button, so it can be fixed.
            TC:Print("The game blocked %s (last pad button: %s).", tostring(fn), tostring(Pad.lastButton))
        end
    end)
end

function Pad:Attach(host, spec)
    host.padSpec = spec
    if host.padAttached then return end
    host.padAttached = true
    watchMouse()
    if not (host.EnableGamePadButton and host.EnableGamePadStick) then return end
    pcall(host.EnableGamePadButton, host, true)
    pcall(host.EnableGamePadStick, host, true)
    host:SetScript("OnGamePadButtonDown", function(self, button)
        Pad.lastButton = button
        if Pad.log then TC:Print("pad button: %s", tostring(button)) end
        local handled = Pad:OnButton(self, button)
        if not (InCombatLockdown and InCombatLockdown()) and self.SetPropagateKeyboardInput then
            self:SetPropagateKeyboardInput(not handled)
        end
    end)
    host:SetScript("OnGamePadStick", function(self, stick, x, y)
        if Pad.log and (x or 0) ^ 2 + (y or 0) ^ 2 > 0.3 then
            TC:Print("pad stick: %s %.2f %.2f", tostring(stick), x or 0, y or 0)
        end
        if stick == "Left" or stick == "LEFT" then
            Pad:OnStick(self, x or 0, y or 0)
        elseif stick == "Right" or stick == "RIGHT" then
            Pad:OnStick(self, x or 0, y or 0, true)
        end
    end)
    host:HookScript("OnHide", function(self)
        if Pad.host == self then Pad:Deactivate() end
    end)
end

-- Everything the mouse could click inside a frame: visible buttons with a click handler. A clickable's own
-- children are left out (a card's inner pieces are the card's business).
function Pad.Clickables(root, out)
    out = out or {}
    if not root or not root.GetChildren then return out end
    for _, child in ipairs({ root:GetChildren() }) do
        local visible = child.IsVisible and child:IsVisible() or (child.IsShown and child:IsShown())
        if visible then
            local clickable = child.IsObjectType and child:IsObjectType("Button") and child.GetScript
                and child:GetScript("OnClick") and (not child.IsMouseEnabled or child:IsMouseEnabled())
            if clickable then
                out[#out + 1] = child
            else
                Pad.Clickables(child, out)
            end
        end
    end
    return out
end

-- Confirm and Prompt are separate frames on top of everything: while one is open the pad belongs to it.
function Pad.DialogFrames()
    for _, name in ipairs({ "TavernCardsConfirm", "TavernCardsPrompt" }) do
        local d = _G[name]
        if d and d:IsShown() then
            local out = {}
            if d.yes and d.yes:IsShown() then out[#out + 1] = d.yes end
            if d.no and d.no:IsShown() then out[#out + 1] = d.no end
            return out, d
        end
    end
end
