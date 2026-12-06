-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- Controller focus (UI/Gamepad.lua) headless: which neighbour a direction picks, how the first press, A, B,
-- the stick and the extra keys behave on a fake window of buttons.

local T = {}

local function fake(x, y)
    local f = { _x = x, _y = y, _shown = true, _enabled = true, scripts = {}, clicks = {}, kids = {} }
    function f:GetFrameLevel() return 1 end
    function f:SetHeight() end
    function f:SetWidth() end
    function f:GetStringWidth() return 100 end
    function f:GetCenter() return self._x, self._y end
    function f:GetEffectiveScale() return 1 end
    function f:IsShown() return self._shown end
    function f:IsVisible() return self._shown end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false if self.scripts.OnHide then self.scripts.OnHide(self) end end
    function f:IsEnabled() return self._enabled end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:HookScript(name, fn) self.scripts[name] = fn end
    function f:GetScript(name) return self.scripts[name] end
    function f:Click(button) self.clicks[#self.clicks + 1] = button end
    function f:IsObjectType(t) return t == "Button" end
    function f:IsMouseEnabled() return true end
    function f:GetChildren() return unpack(self.kids) end
    function f:SetPoint() end
    function f:ClearAllPoints() end
    function f:SetFrameStrata() end
    function f:SetFrameLevel() end
    function f:CreateTexture() return setmetatable({}, { __index = function() return function() end end }) end
    function f:CreateFontString()
        local fs = { text = "" }
        function fs:SetText(t) self.text = t end
        function fs:GetStringWidth() return 100 end
        function fs:SetPoint() end
        function fs:SetShadowOffset() end
        function fs:Show() self.shown = true end
        function fs:Hide() self.shown = false end
        return fs
    end
    function f:EnableGamePadButton() end
    function f:EnableGamePadStick() end
    function f:SetPropagateKeyboardInput(on) self.propagate = on end
    return f
end

local function setup()
    local TC = { db = { settings = {} } }
    TavernCards_NS = TC
    local now = 0
    GetTime = function() return now end
    CreateFrame = function() return fake(0, 0) end
    UIParent = fake(0, 0)
    InCombatLockdown = function() return false end
    dofile("UI/Gamepad.lua")
    return TC, function(dt) now = now + dt end
end

T.nearest_prefers_the_aligned_neighbour = function()
    local TC = setup()
    local cur = { x = 0, y = 0 }
    local right, farRight, high = { x = 50, y = 0 }, { x = 120, y = 0 }, { x = 40, y = 60 }
    local items = { cur, farRight, high, right }
    assert(TC.Pad.Nearest(items, cur, "RIGHT") == right)
    assert(TC.Pad.Nearest(items, cur, "UP") == high)
    assert(TC.Pad.Nearest(items, cur, "LEFT") == nil, "nothing lies to the left")
    assert(TC.Pad.Nearest(items, cur, "DOWN") == nil)
    assert(TC.Pad.Nearest(items, nil, "UP") == nil)
end

T.first_press_shows_the_focus_then_moves_and_clicks = function()
    local TC = setup()
    local host = fake(0, 0)
    local a, b, c = fake(0, 0), fake(100, 0), fake(200, 0)
    local backed, keyed = 0, nil
    TC.Pad:Attach(host, {
        candidates = function() return { a, b, c } end,
        back = function() backed = backed + 1 end,
        keys = { PAD3 = function(current) keyed = current end },
        hints = function() return "hint" end,
    })
    assert(TC.Pad:OnButton(host, "PAD1") == true)
    assert(#a.clicks == 0, "the first press only shows the focus")
    assert(TC.Pad.current == a and TC.Pad.active)
    TC.Pad:OnButton(host, "PADDRIGHT")
    assert(TC.Pad.current == b)
    TC.Pad:OnButton(host, "PADDRIGHT")
    TC.Pad:OnButton(host, "PADDRIGHT")
    assert(TC.Pad.current == c, "the last button stays put")
    TC.Pad:OnButton(host, "PAD1")
    assert(c.clicks[1] == "LeftButton")
    TC.Pad:OnButton(host, "PAD2")
    assert(backed == 1)
    TC.Pad:OnButton(host, "PAD3")
    assert(keyed == c)
    assert(host.padHint.text.text == "hint" and host.padHint._shown)
    assert(TC.Pad:OnButton(host, "PADLTRIGGER") == false, "unmapped buttons go on to the game")
end

T.a_vanished_focus_moves_to_a_candidate = function()
    local TC = setup()
    local host = fake(0, 0)
    local a, b = fake(0, 0), fake(100, 0)
    TC.Pad:Attach(host, { candidates = function() return { a, b } end })
    TC.Pad:OnButton(host, "PADDDOWN")
    TC.Pad:OnButton(host, "PADDRIGHT")
    assert(TC.Pad.current == b)
    b:Hide()
    TC.Pad:Validate(host)
    assert(TC.Pad.current == a)
    a:Hide()
    TC.Pad:Validate(host)
    assert(TC.Pad.current == nil)
end

T.stick_moves_with_a_dead_zone_and_repeat = function()
    local TC, tick = setup()
    local host = fake(0, 0)
    local a, b, c = fake(0, 0), fake(100, 0), fake(200, 0)
    TC.Pad:Attach(host, { candidates = function() return { a, b, c } end })
    TC.Pad:OnStick(host, 0.2, 0)
    assert(not TC.Pad.active, "inside the dead zone nothing happens")
    TC.Pad:OnStick(host, 0.9, 0)
    assert(TC.Pad.active and TC.Pad.current == a, "the first push shows the focus")
    TC.Pad:OnStick(host, 0.9, 0)
    assert(TC.Pad.current == a, "held: no repeat yet")
    tick(0.4)
    TC.Pad:OnStick(host, 0.9, 0)
    assert(TC.Pad.current == b)
    TC.Pad:OnStick(host, 0.9, 0)
    assert(TC.Pad.current == b, "repeats are paced")
    tick(0.2)
    TC.Pad:OnStick(host, 0.9, 0.1)
    assert(TC.Pad.current == c)
end

T.right_stick_steps_through_every_choice_in_reading_order = function()
    local TC, tick = setup()
    local host = fake(0, 0)
    -- Two rows: the top row (y 300) and the bottom (y 100). The D-pad could miss the far corners; the stick won't.
    local top1, top2, low1, low2 = fake(100, 300), fake(300, 300), fake(120, 100), fake(320, 100)
    TC.Pad:Attach(host, { candidates = function() return { low2, top2, low1, top1 } end })
    TC.Pad:OnStick(host, 0.9, 0, true)
    assert(TC.Pad.active and TC.Pad.current == top1, "the first push lands on the first choice")
    tick(0.4)
    TC.Pad:OnStick(host, 0.9, 0, true)
    assert(TC.Pad.current == top2)
    tick(0.4)
    TC.Pad:OnStick(host, 0.9, 0, true)
    assert(TC.Pad.current == low1, "the next row follows")
    tick(0.4)
    TC.Pad:OnStick(host, 0.9, 0, true)
    assert(TC.Pad.current == low2)
    tick(0.4)
    TC.Pad:OnStick(host, 0.9, 0, true)
    assert(TC.Pad.current == top1, "it wraps round")
    tick(0.4)
    TC.Pad:OnStick(host, -0.9, 0, true)
    assert(TC.Pad.current == low2, "left goes back")
end

T.the_setting_turns_it_off = function()
    local TC = setup()
    TC.db.settings.gamepad = false
    local host = fake(0, 0)
    TC.Pad:Attach(host, { candidates = function() return { fake(0, 0) } end })
    assert(TC.Pad:OnButton(host, "PAD1") == false)
    assert(not TC.Pad.active)
end

T.clickables_skip_what_the_mouse_cannot_reach = function()
    local TC = setup()
    local root = fake(0, 0)
    local btn, hidden, plain = fake(0, 0), fake(0, 0), fake(0, 0)
    btn.scripts.OnClick = function() end
    hidden.scripts.OnClick = function() end
    hidden._shown = false
    local inner = fake(0, 0)
    inner.scripts.OnClick = function() end
    btn.kids = { inner }
    local group = fake(0, 0)
    group.IsObjectType = function() return false end
    group.kids = { plain }
    plain.scripts.OnClick = function() end
    root.kids = { btn, hidden, group }
    local found = TC.Pad.Clickables(root)
    assert(#found == 2, "found " .. #found)
    assert(found[1] == btn and found[2] == plain, "a button's own children are left out")
end

T.modal_dialogs_take_the_pad = function()
    local TC = setup()
    TavernCardsConfirm, TavernCardsPrompt = nil, nil
    assert(TC.Pad.DialogFrames() == nil)
    local d = fake(0, 0)
    d.yes, d.no = fake(0, 0), fake(0, 0)
    TavernCardsConfirm = d
    local frames, dialog = TC.Pad.DialogFrames()
    assert(#frames == 2 and dialog == d)
    TavernCardsConfirm, TavernCardsPrompt = nil, nil
end

return T
