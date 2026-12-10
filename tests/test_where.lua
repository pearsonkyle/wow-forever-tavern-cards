-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- "How to get it": where a card comes from on this character (Sources/Where.lua over Sources/Quests.lua and
-- Sources/Rewards.lua), as the collection tooltip, its menu, its search and the deck import preview show it.
local T = {}
-- Init drops every class map but the player's: keep the generated tables for each test.
local REWARDS, QUESTS = TavernCards_NS.RewardMap, TavernCards_NS.QuestMap

local function setup(TC, opts)
    opts = opts or {}
    time = time or os.time
    strsplit = strsplit or function(sep, s)
        local out = {}
        for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
        return unpack(out)
    end
    TC.RewardMap, TC.QuestMap = REWARDS, QUESTS
    dofile("Collection/Collection.lua")
    TC.db = { collection = {}, dust = 0, ledger = {}, unlocks = {}, decks = {} }
    TC.char = { granted = {} }
    TC.handlers = {}
    TC.printed = {}
    function TC:On(event, fn) self.handlers[event] = fn end
    function TC:Print(fmt, ...) self.printed[#self.printed + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
    TC.Collection:Subscribe(function() end)
    UnitClass = function() return "Warrior", "WARRIOR" end
    UnitLevel = function() return opts.level or 10 end
    UnitFactionGroup = function() return opts.faction end
    C_Map = { GetAreaInfo = function(id) return "Area " .. id end }
    C_QuestLog = nil
    LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior", PRIEST = "Priest", DEATHKNIGHT = "Death Knight" }
    RAID_CLASS_COLORS = nil
    dofile("Sources/Quests.lua")
    dofile("Sources/Rewards.lua")
    dofile("Sources/Where.lua")
    TC.Quests:Init()
    TC.Rewards:Init()
    return TC.Where
end

-- A tooltip that keeps its lines.
local function mockTip()
    local tip = { lines = {} }
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    function tip:Text() return table.concat(self.lines, "\n") end
    return tip
end

local function findCard(map, pred)
    local ids = {}
    for k in pairs(map) do ids[#ids + 1] = k end
    table.sort(ids)
    for _, k in ipairs(ids) do
        if pred(k, map[k]) then return k, map[k] end
    end
end

-- How many sources of the map pay each card.
local function payCounts(questMap, rewardMap)
    local n = {}
    for _, id in pairs(questMap) do n[id] = (n[id] or 0) + 1 end
    for _, list in pairs(rewardMap) do
        for _, id in pairs(list) do n[id] = (n[id] or 0) + 1 end
    end
    return n
end

T.quest_card_names_the_quest_its_zone_and_giver = function(TC)
    local W = setup(TC)
    -- Quest 7, Kobold Camp Cleanup, from Marshal McBride.
    local card = QUESTS.WARRIOR[7]
    assert(card, "quest 7 pays a Warrior card")
    local w = W:For(card)
    local s
    for _, src in ipairs(w.sources) do if src.questID == 7 then s = src end end
    assert(s, "quest 7 is one of the card's sources")
    assert(s.label:find("Quest: Kobold Camp Cleanup", 1, true) and s.label:find("(level 2)", 1, true), s.label)
    assert(s.detail and s.detail:find("Area 9", 1, true) and s.detail:find("Marshal McBride", 1, true), tostring(s.detail))
    assert(not s.done, "not earned yet")
    assert(W:Summary(card):find("^Quest: "), "the one-liner leads with a source")
end

T.boss_card_names_the_dungeon = function(TC)
    local W = setup(TC)
    local vancleef
    for id, info in pairs(TC.BossInfo) do
        if info:match("^Edwin VanCleef\t") then vancleef = id end
    end
    local card = REWARDS.WARRIOR.b[vancleef]
    assert(card, "VanCleef pays a Warrior card")
    local found
    for _, s in ipairs(W:For(card).sources) do
        if s.key == "b:" .. vancleef then found = s end
    end
    assert(found and found.label == "Boss: Edwin VanCleef", "the boss is a source")
    assert(found.detail == "Deadmines (dungeon)", tostring(found.detail))
    assert(W:SearchText(card):find("deadmines", 1, true), "searching the dungeon finds its cards")
end

T.every_source_is_listed_open_ones_first = function(TC)
    local W = setup(TC)
    local counts = payCounts(QUESTS.WARRIOR, REWARDS.WARRIOR)
    local card = findCard(counts, function(_, n) return n >= 3 end)
    assert(card, "some Warrior card has three or more sources")
    local w = W:For(card)
    assert(#w.sources == counts[card], ("all %d sources, got %d"):format(counts[card], #w.sources))
    -- Earn the first one: it moves to the end and leaves the open list.
    local first = w.sources[1]
    TC.char.granted[first.key] = true
    assert(TC.Collection:HasGranted(first.key), "the test marks it earned")
    w = W:For(card)
    assert(#w.open == counts[card] - 1, "an earned source isn't open")
    assert(w.sources[#w.sources].key == first.key and w.sources[#w.sources].done, "earned sources sort last")
    for i = 2, #w.sources do
        local a, b = w.sources[i - 1], w.sources[i]
        if not a.done and not b.done and a.kind == b.kind and a.kind == "quest" then
            assert(math.abs((a.level or 0) - 10) <= math.abs((b.level or 0) - 10), "quests nearest the player's level first")
        end
    end
end

T.tooltip_shows_three_sources_then_the_rest_and_crafting = function(TC)
    local W = setup(TC)
    local counts = payCounts(QUESTS.WARRIOR, REWARDS.WARRIOR)
    local card = findCard(counts, function(_, n) return n >= 4 end)
    assert(card, "some Warrior card has four or more sources")
    local tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    local text = tip:Text()
    assert(text:find("How to get it", 1, true), "a header")
    assert(text:find(("+%d more"):format(counts[card] - 3), 1, true), "the rest are counted: " .. text)
    local price = TC.Collection.CRAFT[TC.Cards[card].rarity]
    assert(text:find(("Or craft for %d dust"):format(price), 1, true), "and crafting: " .. text)
    -- All earned: says so.
    for _, s in ipairs(W:For(card).sources) do TC.char.granted[s.key] = true end
    tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    assert(tip:Text():find("Already earned on this character", 1, true), tip:Text())
end

T.another_class_card_says_which_class_earns_it = function(TC)
    local W = setup(TC)
    local _, card = findCard(QUESTS.MAGE, function(_, id) return TC.Cards[id].family == "MAGE" end)
    assert(card, "a Mage quest pays a Mage card")
    local w = W:For(card)
    assert(#w.sources == 0, "a Warrior can't earn it")
    assert(w.elsewhere and #w.elsewhere == 1 and w.elsewhere[1].class == "MAGE", "the Mage maps pay it")
    local tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    assert(tip:Text():find("Earned on a Mage character (", 1, true), tip:Text())
    assert(tip:Text():find("Craft for", 1, true), "crafting is the way here")
    assert(not w.random, "another class's card is no random Warrior reward")
    assert(W.ElsewhereText({ { class = "MAGE", quests = 1, bosses = 0, achievements = 0, levels = 0 },
        { class = "PRIEST", quests = 2, bosses = 0, achievements = 0, levels = 0 } }) == "Earned on Mage or Priest characters")
end

T.hero_class_card_says_how_it_unlocks = function(TC)
    local W = setup(TC)
    local card = findCard(TC.Cards, function(_, c) return c.family == "DEATHKNIGHT" and c.rarity == "RARE" end)
    assert(card, "a Death Knight card")
    local tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    assert(tip:Text():find("Death Knight decks unlock (any character reaching level 40)", 1, true), tip:Text())
end

T.quest_copies_list_every_giver = function(TC)
    local W = setup(TC)
    -- A Warrior quest Forever gives from more than one place (QuestCanon copies with their own giver).
    local quest
    for canon, card in pairs(QUESTS.WARRIOR) do
        for _, copy in ipairs(TC.Quests:Copies(canon)) do
            local a, b = TC.Quests:Info(canon), TC.Quests:Info(copy)
            if b.giver and b.giver ~= a.giver and (not quest or canon < quest) then quest = canon end
        end
    end
    assert(quest, "a quest with copies")
    local card = QUESTS.WARRIOR[quest]
    local s
    for _, src in ipairs(W:For(card).sources) do if src.questID == quest then s = src end end
    assert(s and s.more and #s.more > 0, "the other givers are listed")
    local giver = s.more[1].giver
    local tip = mockTip()
    W:AddSourceLines(tip, s)
    assert(tip:Text():find("or ", 1, true) and tip:Text():find(giver, 1, true), tip:Text())
    assert(W:SearchText(card):find(giver:lower(), 1, true), "searchable by the other giver")
    W:Print(card, s)
    assert(TC.printed[#TC.printed]:find(giver, 1, true), TC.printed[#TC.printed])
end

T.summary_offers_crafting_once_every_source_paid = function(TC)
    local W = setup(TC)
    local card = QUESTS.WARRIOR[7]
    for _, s in ipairs(W:For(card).sources) do TC.char.granted[s.key] = { c = card } end
    assert(W:Summary(card):find("^Already earned here"), W:Summary(card))
end

-- The sources of a card that are quest questID, if listed.
local function questSourceOf(W, card, questID)
    for _, s in ipairs(W:For(card).sources) do if s.questID == questID then return s end end
end

T.other_factions_quests_are_left_out = function(TC)
    local W = setup(TC, { faction = "Alliance" })
    local card = QUESTS.WARRIOR[7]
    assert(TC.Quests:Faction(7) == 1, "Kobold Camp Cleanup is Alliance only")
    local s = questSourceOf(W, card, 7)
    assert(s and s.label:find(W.CREST[1], 1, true) == 1, "listed for the Alliance, with its crest")
    W = setup(TC, { faction = "Horde" })
    assert(not questSourceOf(W, card, 7), "not listed for the Horde")
    assert(not W:SearchText(card):find("kobold camp cleanup", 1, true), "nor found by search")
end

T.a_copied_quest_leads_with_this_factions_giver = function(TC)
    -- A Warrior quest whose copies belong to the other faction (Forever's per-starting-zone copies).
    TC.RewardMap, TC.QuestMap = REWARDS, QUESTS
    local W = setup(TC, { faction = "Horde" })
    local quest, copy
    for canon in pairs(QUESTS.WARRIOR) do
        if TC.Quests:Faction(canon) == 1 then
            for _, c in ipairs(TC.Quests:Copies(canon)) do
                if TC.Quests:Faction(c) == 2 and TC.Quests:Info(c).giver and (not quest or canon < quest) then
                    quest, copy = canon, c
                end
            end
        end
    end
    assert(quest, "an Alliance quest with a Horde copy")
    local s = questSourceOf(W, QUESTS.WARRIOR[quest], quest)
    assert(s, "listed through its Horde copy")
    assert(s.giver == TC.Quests:Info(copy).giver and s.faction == 2, tostring(s.giver))
    for _, m in ipairs(s.more or {}) do
        assert(m.giver ~= TC.Quests:Info(quest).giver, "the Alliance giver isn't an option")
    end
end

T.a_card_only_the_other_faction_earns_says_so = function(TC)
    local W = setup(TC, { faction = "Horde" })
    -- A Warrior card paid only by Alliance-only quests with no Horde copy, and nothing else.
    local rewards = {}
    for _, list in pairs(REWARDS.WARRIOR) do for _, id in pairs(list) do rewards[id] = true end end
    local quests = {}
    for q, id in pairs(QUESTS.WARRIOR) do quests[id] = quests[id] or {}; table.insert(quests[id], q) end
    local card
    for id, qs in pairs(quests) do
        local ok = not rewards[id]
        for _, q in ipairs(qs) do
            if TC.Quests:Faction(q) ~= 1 then ok = false end
            for _, c in ipairs(TC.Quests:Copies(q)) do if TC.Quests:Faction(c) ~= 1 then ok = false end end
        end
        if ok and (not card or id < card) then card = id end
    end
    assert(card, "an Alliance-only card")
    local w = W:For(card)
    assert(#w.sources == 0 and w.otherFaction and w.otherFaction.faction == 1, "nothing for the Horde")
    assert(W:Summary(card):find("Only from Alliance quests", 1, true), W:Summary(card))
    local tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    assert(tip:Text():find("Only from Alliance quests", 1, true), tip:Text())
end

T.basic_cards_get_no_section = function(TC)
    local W = setup(TC)
    local card = findCard(TC.Cards, function(id) return TC.Collection:IsBasic(id) end)
    assert(card, "a basic card")
    local tip = mockTip()
    W:AddTooltipLines(tip, card, 3)
    assert(#tip.lines == 0, "nothing to get")
    assert(W:Summary(card) == nil)
end

T.print_puts_sources_in_chat = function(TC)
    local W = setup(TC)
    local card = QUESTS.WARRIOR[7]
    W:Print(card)
    assert(#TC.printed == #W:For(card).sources, "one line per source")
    assert(table.concat(TC.printed, "\n"):find("Kobold Camp Cleanup", 1, true))
end

return T
