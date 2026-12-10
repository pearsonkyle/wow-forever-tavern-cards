-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Kyle Pearson. Part of Tavern Cards (https://github.com/pearsonkyle/wow-forever-tavern-cards).
--
-- Where a card comes from on this character: every quest, boss, achievement and level that pays it (Sources/Quests.lua,
-- Sources/Rewards.lua), else which classes earn it, else crafting. The collection's tooltip, its "Where to find" menu
-- and its search read this; so does the deck import preview.
--   TC.Where:For(id)                         the data: { basic, sources, open, elsewhere, hero, random, craft }
--   TC.Where:AddTooltipLines(tip, id, max)   the "How to get it" block of a card tooltip
--   TC.Where:Summary(id)                     one line
--   TC.Where:SearchText(id)                  lower-case names and places, for the collection search

local TC = TavernCards_NS

local Where = {}
TC.Where = Where

local KIND_ORDER = { quest = 1, boss = 2, achievement = 3, level = 4 }
local WHITE, GREY, DIM, BLUE = { 1, 1, 1 }, { 0.65, 0.65, 0.65 }, { 0.5, 0.5, 0.5 }, { 0.5, 0.75, 1 }

local function className(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class])
        or (class:sub(1, 1) .. class:sub(2):lower():gsub("knight", " Knight"):gsub("hunter", " Hunter"))
end

local function classColor(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

local function plural(n, word)
    return ("%d %s%s"):format(n, word, n == 1 and "" or (word:sub(-1) == "s" and "es" or "s"))
end

-- Where to go for one copy of a quest, and who gives it: the giver's zone, named after the quest's own zone when
-- that differs (Northshire Valley in Elwynn Forest). A category ("Warrior") isn't a place: it goes on the label.
local function questPlace(info)
    local where = not info.category and info.zone or nil
    if info.giverZone and info.giverZone ~= where then
        where = where and (where .. " (" .. info.giverZone .. ")") or info.giverZone
    end
    local detail
    if where and info.giver then detail = where .. " - " .. info.giver else detail = where or info.giver end
    return where, detail
end

-- The crests beside a one-faction quest, and the faction numbers Data/QuestFaction.lua uses.
local FACTIONS = { Alliance = 1, Horde = 2 }
local FACTION_NAME = { "Alliance", "Horde" }
local CREST = { "|TInterface\\FriendsFrame\\PlusManz-Alliance:14:14|t ", "|TInterface\\FriendsFrame\\PlusManz-Horde:14:14|t " }
Where.CREST = CREST

local function playerFaction()
    return FACTIONS[UnitFactionGroup and UnitFactionGroup("player") or ""]
end

-- One quest as a source, or nil (and the faction that can take it) when no copy of it is for this character's faction.
-- Forever gives some quests from several places (one per starting zone or faction), all paying as this one: the copy
-- this faction can take leads, and each other giver it can use is an "or".
local function questSource(questID, mine)
    local usable = {}
    for _, q in ipairs({ questID, unpack(TC.Quests.Copies and TC.Quests:Copies(questID) or {}) }) do
        local f = TC.Quests.Faction and TC.Quests:Faction(q)
        if not (f and mine and f ~= mine) then usable[#usable + 1] = { id = q, faction = f } end
    end
    if #usable == 0 then
        return nil, TC.Quests.Faction and TC.Quests:Faction(questID)
    end
    local info = TC.Quests:Info(questID)
    local lead = usable[1]
    local where, detail = questPlace(lead.id == questID and info or TC.Quests:Info(lead.id))
    local label = "Quest: " .. info.name
    local tags = {}
    if info.level and info.level > 0 then tags[#tags + 1] = "level " .. info.level end
    if info.category then tags[#tags + 1] = info.category .. " quest" end
    if #tags > 0 then label = ("%s  (%s)"):format(label, table.concat(tags, ", ")) end
    if lead.faction then label = CREST[lead.faction] .. label end
    local s = { kind = "quest", key = "q:" .. questID, questID = questID, name = info.name, label = label,
        short = "Quest: " .. info.name, detail = detail, level = info.level, zone = where,
        giver = (lead.id == questID and info or TC.Quests:Info(lead.id)).giver, category = info.category,
        faction = lead.faction }
    local seen = { [detail or ""] = true }
    for i = 2, #usable do
        local copy = TC.Quests:Info(usable[i].id)
        local cw, cd = questPlace(copy)
        if cd and not seen[cd] then
            seen[cd] = true
            s.more = s.more or {}
            s.more[#s.more + 1] = { zone = cw, giver = copy.giver, detail = cd }
        end
    end
    return s
end

local function rewardSource(key)
    local info = TC.Rewards:Info(key)
    if not info then return nil end
    local s = { kind = info.kind, key = key, name = info.name }
    if info.kind == "boss" then
        s.label = "Boss: " .. info.name
        s.short = info.where and ("Boss: %s (%s)"):format(info.name, info.where) or s.label
        s.detail = info.where and (info.where .. (info.raid and " (raid)" or " (dungeon)"))
        s.zone = info.where
    elseif info.kind == "achievement" then
        s.label = "Achievement: " .. info.name
        s.short = s.label
    else
        s.label = "Reach level " .. info.id
        s.short = s.label
        s.level = info.id
    end
    return s
end

-- The cards a quest the maps don't know can pay: this class's and neutral playable cards (Quests:Fallback).
local function randomReward(card, myClass)
    return bit.band(card.flags or 0, 8) ~= 0 and (card.family == "NEUTRAL" or card.family == myClass)
end

function Where:For(id)
    local card = TC.Cards[id]
    if not card then return nil end
    local C = TC.Collection
    local out = { id = id, basic = C:IsBasic(id), sources = {}, open = {}, craft = C.CRAFT[card.rarity] or 0 }
    if out.basic then return out end

    -- Quests only the other faction can take aren't listed; they're counted, for "Horde quests only".
    local mine = playerFaction()
    for _, questID in ipairs(TC.Quests and TC.Quests:SourcesFor(id) or {}) do
        local s, theirs = questSource(questID, mine)
        if s then
            out.sources[#out.sources + 1] = s
        elseif theirs then
            out.otherFaction = out.otherFaction or { faction = theirs, quests = 0 }
            out.otherFaction.quests = out.otherFaction.quests + 1
        end
    end
    for _, key in ipairs(TC.Rewards and TC.Rewards:SourcesFor(id) or {}) do
        out.sources[#out.sources + 1] = rewardSource(key)
    end
    local level = UnitLevel and UnitLevel("player") or 1
    for i, s in ipairs(out.sources) do
        s.done = C:HasGranted(s.key)
        s.order = i
    end
    -- Not yet earned first; quests nearest the player's level, then bosses, achievements, levels.
    table.sort(out.sources, function(a, b)
        if a.done ~= b.done then return not a.done end
        if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
        if a.kind == "quest" then
            local da, db = math.abs((a.level or 0) - level), math.abs((b.level or 0) - level)
            if da ~= db then return da < db end
        end
        return a.order < b.order
    end)
    for _, s in ipairs(out.sources) do
        if not s.done then out.open[#out.open + 1] = s end
    end

    local _, myClass = UnitClass("player")
    if #out.sources == 0 then
        -- Which other classes earn it, and from how much.
        local byClass = {}
        local function count(class)
            byClass[class] = byClass[class] or { class = class, quests = 0, bosses = 0, achievements = 0, levels = 0 }
            return byClass[class]
        end
        for class, n in pairs(TC.Quests and TC.Quests:Elsewhere(id) or {}) do
            count(class).quests = n
        end
        for class, kinds in pairs(TC.Rewards and TC.Rewards:Elsewhere(id) or {}) do
            local c = count(class)
            c.bosses, c.achievements, c.levels = kinds.b or 0, kinds.a or 0, kinds.l or 0
        end
        local list = {}
        for _, c in pairs(byClass) do list[#list + 1] = c end
        table.sort(list, function(a, b) return a.class < b.class end)
        if #list > 0 then out.elsewhere = list end
    end
    local unlock = TC.HeroUnlock and TC.HeroUnlock[card.family]
    if unlock and not (TC.Rewards and TC.Rewards:IsUnlocked(card.family)) then
        out.hero = { class = card.family, level = unlock }
    elseif randomReward(card, myClass) or (unlock and bit.band(card.flags or 0, 8) ~= 0) then
        out.random = true
    end
    return out
end

-- "Earned on a Mage character (12 quests, 2 bosses)", or for several classes "Earned on Mage or Priest characters".
local function elsewhereText(list)
    if #list == 1 then
        local c = list[1]
        local parts = {}
        if c.quests > 0 then parts[#parts + 1] = plural(c.quests, "quest") end
        if c.bosses > 0 then parts[#parts + 1] = plural(c.bosses, "boss") end
        if c.achievements > 0 then parts[#parts + 1] = plural(c.achievements, "achievement") end
        if c.levels > 0 then parts[#parts + 1] = plural(c.levels, "level milestone") end
        local name = className(c.class)
        local article = name:match("^[AEIOU]") and "an" or "a"
        return ("Earned on %s %s character%s"):format(article, name,
            #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "")
    end
    local names = {}
    for i, c in ipairs(list) do names[i] = className(c.class) end
    local last = table.remove(names)
    return ("Earned on %s or %s characters"):format(table.concat(names, ", "), last)
end
Where.ElsewhereText = elsewhereText

-- "Only from Horde quests (3)": every quest that pays the card here is the other faction's.
local function otherFactionText(o)
    return ("%sOnly from %s quests (%d)"):format(CREST[o.faction], FACTION_NAME[o.faction], o.quests)
end

local function heroText(hero)
    return ("Turns up as a reward once %s decks unlock (any character reaching level %d)"):format(className(hero.class), hero.level)
end

-- The tooltip lines of one source (its menu entry's tooltip): what it is, where, who.
function Where:AddSourceLines(tip, s)
    tip:AddLine(s.label, 1, 0.82, 0)
    if s.detail then tip:AddLine(s.detail, 1, 1, 1, true) end
    for _, m in ipairs(s.more or {}) do tip:AddLine("or " .. m.detail, 0.8, 0.8, 0.8, true) end
    if s.done then tip:AddLine("Already earned on this character.", unpack(DIM)) end
    tip:AddLine("Click: print it in chat", unpack(BLUE))
end

function Where:AddTooltipLines(tip, id, max)
    local w = self:For(id)
    if not w or w.basic then return end
    max = max or 3
    tip:AddLine(" ")
    tip:AddLine("How to get it", 1, 0.82, 0)
    local shown = 0
    for _, s in ipairs(w.open) do
        if shown >= max then break end
        tip:AddLine("  " .. s.label, unpack(WHITE))
        if s.detail then tip:AddLine("     " .. s.detail, unpack(GREY)) end
        if s.more then
            tip:AddLine("     or " .. s.more[1].detail, unpack(GREY))
            if #s.more > 1 then tip:AddLine(("     or %d other places"):format(#s.more - 1), unpack(GREY)) end
        end
        shown = shown + 1
    end
    if #w.open > shown then
        tip:AddLine(("  +%d more (right-click: Where to find)"):format(#w.open - shown), unpack(BLUE))
    end
    if #w.sources > 0 and #w.open == 0 then
        tip:AddLine("  Already earned on this character", unpack(DIM))
    end
    if w.otherFaction and #w.sources == 0 then
        tip:AddLine("  " .. otherFactionText(w.otherFaction), unpack(GREY))
    end
    if w.elsewhere then
        local r, g, b = 0.8, 0.8, 0.8
        if #w.elsewhere == 1 then r, g, b = classColor(w.elsewhere[1].class) end
        tip:AddLine("  " .. elsewhereText(w.elsewhere), r, g, b, true)
    end
    if w.hero then
        tip:AddLine("  " .. heroText(w.hero), unpack(GREY))
    elseif w.random and #w.open == 0 then
        tip:AddLine("  Can turn up as a reward from a quest or boss the addon doesn't map yet", unpack(GREY))
    end
    if w.craft > 0 then
        tip:AddLine(("  %s for %d dust"):format(shown > 0 and "Or craft" or "Craft", w.craft), unpack(GREY))
    end
end

-- One line: the best way to get it on this character.
function Where:Summary(id)
    local w = self:For(id)
    if not w or w.basic then return nil end
    local s = w.open[1]
    if s then return s.short end
    if #w.sources > 0 then
        -- Its sources here have all paid already: crafting is what's left.
        return w.craft > 0 and ("Already earned here; craft for %d dust"):format(w.craft) or "Already earned on this character"
    end
    if w.otherFaction then return otherFactionText(w.otherFaction) end
    if w.elsewhere then return elsewhereText(w.elsewhere) end
    if w.craft > 0 then return ("Craft for %d dust"):format(w.craft) end
end

function Where:SearchText(id)
    local w = self:For(id)
    if not w then return "" end
    local parts = {}
    for _, s in ipairs(w.sources) do
        parts[#parts + 1] = s.name
        if s.zone then parts[#parts + 1] = s.zone end
        if s.category then parts[#parts + 1] = s.category end
        if s.giver then parts[#parts + 1] = s.giver end
        for _, m in ipairs(s.more or {}) do
            if m.zone then parts[#parts + 1] = m.zone end
            if m.giver then parts[#parts + 1] = m.giver end
        end
    end
    return table.concat(parts, " "):lower()
end

-- Chat: one source, or (s nil) every one.
function Where:Print(id, s)
    local card = TC.Cards[id]
    if not card then return end
    if s then
        local places = { s.detail }
        for _, m in ipairs(s.more or {}) do places[#places + 1] = m.detail end
        TC:Print("%s: |cffffd100%s|r%s", card.name, s.label, #places > 0 and (" - " .. table.concat(places, "; or ")) or "")
        return
    end
    local w = self:For(id)
    for _, src in ipairs(w and w.sources or {}) do self:Print(id, src) end
end
