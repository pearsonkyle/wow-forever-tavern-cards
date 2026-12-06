-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).

local TC = TavernCards_NS

local HELP = {
    "/tc        - open the card book (also: minimap button)",
    "/tc play   - return to your match, or open the Play tab",
    "/tc channel [on|off] - the tavern chat channel",
    "/tc who    - other Tavern Cards players online",
    "/tc duel [Name] - challenge a player (your target if no name) with your Play-tab deck",
    "/tc settings - all settings and commands (also Options > AddOns > Tavern Cards)",
    "/tc sound  - turn the card game's sounds on or off",
    "/tc models - turn the 3D creatures and heroes on or off",
    "/tc pad [on|off|log] - controller support: turn it on or off, or log the buttons the game sends",
    "/tc status - card data and engine build",
    "/tc minimap - show or hide the minimap button (reports its state)",
    "/tc probe  - report which UI templates, atlases, events and APIs this client has",
    "/tc rng    - run the RNG self-test (must match the reference engine)",
    "/tc collection - collection progress and dust",
    "/tc preview [cardId] - show a card toast without granting anything",
    "/tc reset  - start the collection over (asks to confirm)",
    "/tc perf   - how long the addon takes to load and draw, and the memory it uses",
}

local commands = {}
TC.Commands, TC.CommandHelp = commands, HELP   -- the Options > AddOns page (UI/Settings.lua) uses them

function commands.pad(arg)
    local settings = TC.db.settings
    arg = (arg or ""):lower()
    if arg == "on" then
        settings.gamepad = true
    elseif arg == "off" then
        settings.gamepad = false
        TC.Pad:Deactivate()
    elseif arg == "log" then
        TC.Pad.log = not TC.Pad.log
        TC:Print("Controller log %s: every button and stick the game sends to the card windows is printed here.",
            TC.Pad.log and "on" or "off")
        return
    end
    TC:Print("Controller support is %s. (/tc pad on, off or log)", settings.gamepad == false and "off" or "on")
end

function commands.status()
    local total, playable, ready = #TC.CardOrder, 0, 0
    for id, card in pairs(TC.Cards) do
        if bit.band(card.flags, 8) ~= 0 then
            playable = playable + 1
            if TC.PlayableNow[id] then
                ready = ready + 1
            end
        end
    end
    TC:Print("v%s, rules %s: %d cards known, %d collectible, %d playable in this build.",
        TC.VERSION, TC.RULES_VERSION, total, playable, ready)
end

function commands.play()
    if TC.Match:Active() then
        TC.Board:Open()
    else
        TC:ShowWindow("play")
    end
end

function commands.channel(arg)
    TC.Channel:Command(arg)
end

function commands.duel(arg)
    local name = arg ~= "" and arg or nil
    if not name and UnitIsPlayer and UnitIsPlayer("target") then
        local n, realm = UnitName("target")
        name = (realm and realm ~= "") and (n .. "-" .. realm) or n
    end
    TC.Duel:Challenge(name)
end

function commands.who()
    local list = TC.Presence:Online()
    if TC.Presence:AskWho() then
        TC:Print("Asking the tavern who is around... try again in a few seconds for the full list.")
    end
    if #list == 0 then
        TC:Print("No other Tavern Cards players heard from yet.")
        return
    end
    TC:Print("%d Tavern Cards player(s) online:", #list)
    for i = 1, math.min(#list, 20) do
        local p = list[i]
        DEFAULT_CHAT_FRAME:AddMessage(("  %s  |cffaaaaaa%d cards, %d wins|r"):format(p.name, p.collected or 0, p.wins or 0))
    end
end

function commands.icons()
    local missing, cards = TC.Art:CheckIcons()
    TC:Print("%d cards have their own game icon; %d icon choices are missing in this client (saved for the next build).",
        cards, #missing)
end

function commands.mat()
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local layer, tiles = TC.Board.MapArt(id or 0)
    TC:Print("Map here: %s (%s). Play mat now: %s.", tostring(id),
        layer and ("%d tiles, %dx%d"):format(#tiles, layer.layerWidth, layer.layerHeight) or "no map art from the client",
        tostring(TC.Board.matShown or "plain felt"))
end

function commands.settings()
    TC:OpenSettings()
end

function commands.models()
    TC.db.settings.noModels = not TC.db.settings.noModels
    TC:Print("3D models %s. They change on the next refresh (turn a page, or a move on the table).",
        TC.db.settings.noModels and "off" or "on")
end

function commands.sound()
    TC.db.settings.mute = not TC.db.settings.mute
    TC:Print("Sounds %s.", TC.db.settings.mute and "off" or "on")
end

function commands.probe()
    TC.Compat:Probe()
    TC.Compat:Report()
    TC:Print("Saved to TavernCardsDB.probe (written on logout or /reload).")
end

function commands.rng()
    local ok, err = TC.Rng.selfTest()
    if ok then
        TC:Print("RNG self-test |cff40ff40ok|r (16 reference draws match).")
    else
        TC:Print("RNG self-test |cffff4040FAILED|r: %s", err)
    end
end

function commands.minimap(arg)
    local M = TC.MinimapButton
    if arg == "own" then
        -- Force the hand-made button (if the library one misbehaves).
        TC.db.settings.minimap.forceOwn = true
        TC:Print("Using the built-in minimap button after the next /reload.")
        return
    end
    M:SetHidden(not TC.db.settings.minimap.hide)
    TC:Print("Minimap button %s.", TC.db.settings.minimap.hide and "hidden" or "shown")
    M:Report()
end

function commands.collection()
    local _, _, copies, basics = TC.Collection:Stats()
    TC:Print("%s (%d copies), %d dust. Plus %d Basic cards everyone starts with. Shared by all your characters.",
        TC.Collection:ProgressText(), copies, TC.db.dust, basics)
    local ledger = TC.db.ledger
    for i = math.max(1, #ledger - 4), #ledger do
        local e = ledger[i]
        DEFAULT_CHAT_FRAME:AddMessage(("  %s  %s"):format(TC.Art:ColoredName(e.c), TC.Collection:EntrySource(e)))
    end
end

-- Load time, memory, and how long the card book and the table take to redraw (both opened if need be).
function commands.perf()
    local function ms(fn)
        if not debugprofilestop then return nil end
        local t = debugprofilestop()
        TC:Safe("perf", fn)
        return debugprofilestop() - t
    end
    local mem
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        UpdateAddOnMemoryUsage()
        mem = GetAddOnMemoryUsage(TC.ADDON)
    end
    TC:Print("Loaded in |cffffffff%s|r ms; memory |cffffffff%s|r MB; %d cards.",
        TC.loadMs and ("%.0f"):format(TC.loadMs) or "?", mem and ("%.1f"):format(mem / 1024) or "?", #TC.CardOrder)
    local book = ms(function()
        TC:ShowWindow("collection")
        TC:RefreshWindow()
    end)
    TC:Print("Card book page: |cffffffff%s|r ms.", book and ("%.1f"):format(book) or "?")
    if TC.Match and TC.Match:Engine() and TC.Board then
        local board = ms(function()
            TC.Board:Open()
            TC.Board:Refresh()
        end)
        TC:Print("Tavern table redraw: |cffffffff%s|r ms.", board and ("%.1f"):format(board) or "?")
    end
end

function commands.reset(arg)
    if arg ~= "confirm" then
        TC:Print("This wipes your whole card collection, dust and ledger, and every character re-earns its completed quests on its next login. Type |cffffffff/tc reset confirm|r to do it.")
        return
    end
    TC:ResetCollection()
    TC:Print("Collection reset. |cffffffff/reload|r to re-run your journey.")
end

function commands.preview(id)
    if id == "" then
        id = TC.CardOrder[math.random(#TC.CardOrder)]
    end
    if not TC.Cards[id] then
        TC:Print("Unknown card id '%s'.", id)
        return
    end
    TC.Toast:Preview(id)
end

SLASH_TAVERNCARDS1 = "/tc"
SLASH_TAVERNCARDS2 = "/tavern"
SlashCmdList.TAVERNCARDS = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        TC:ToggleWindow()
    elseif commands[cmd] then
        commands[cmd](rest)
    else
        TC:Print("v%s", TC.VERSION)
        for _, line in ipairs(HELP) do
            DEFAULT_CHAT_FRAME:AddMessage("  " .. line)
        end
    end
end
