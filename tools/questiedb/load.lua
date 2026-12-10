-- SPDX-License-Identifier: GPL-3.0-or-later
-- Loads an installed QuestieDB (baked Forever build) outside the game, for the data generators in tools/.
-- Stubs just enough of the client for it to load; C_EncodingUtil comes from encoding.lua.
--   local lib = dofile("tools/questiedb/load.lua")(path_to_AddOns/QuestieDB)
return function(root)
    dofile((debug.getinfo(1, "S").source:sub(2):gsub("load%.lua$", "encoding.lua")))
    local meta, files = {}, {}
    for line in io.lines(root .. "/QuestieDB_Forever.toc") do
        local k, v = line:match("^## ([^:]+): ?(.*)$")
        if k then meta[k] = v
        elseif line ~= "" and not line:match("^#") then files[#files + 1] = (line:gsub("\\", "/"):gsub("%s+$", "")) end
    end
    C_AddOns = { GetAddOnMetadata = function(_, k) return meta[k] end }
    GetAddOnMetadata = C_AddOns.GetAddOnMetadata
    WOW_PROJECT_ID, WOW_PROJECT_CLASSIC = 1, 2
    GetBuildInfo = function() return "1.16.1", "1", "", 11601 end
    GetLocale = function() return "enUS" end
    UnitFactionGroup = function() return "Alliance", "Alliance" end
    UnitRace = function() return "Human", "Human", 1 end
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    UnitClassBase = function() return "WARRIOR", 1 end
    UnitLevel = function() return 10 end
    IsSpellKnown = function() return false end
    bit = bit or require("bit")
    strsplit = function(d, s)
        local t = {}
        for p in (s .. d):gmatch("(.-)" .. d:gsub("%p", "%%%0")) do t[#t + 1] = p end
        return unpack(t)
    end
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    tinsert, format = table.insert, string.format
    local ns = {}
    for _, f in ipairs(files) do
        if f:match("%.lua$") then
            local chunk = assert(loadfile(root .. "/" .. f))
            chunk("QuestieDB", ns)
        end
    end
    return assert(GetLibQuestieDB(6, "TavernCards"))
end
