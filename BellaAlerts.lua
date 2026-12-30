-- BellaAlerts: native game-error type filtering. No polling or frame replacement.
-- The game itself handles messages, including repeat flashing and vocal errors.
local BUILD_FLAVOR = "Forever" -- substituted when packaging the Forever edition
local IS_FOREVER = BUILD_FLAVOR == "Forever"
local ADDON = ...
if type(ADDON) ~= "string" then ADDON = "BellaAlerts" end
local function readable(v)
    return not issecretvalue or not issecretvalue(v)
end
local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end
local function announce(message)
    print("|cfff1dba1BellaAlerts:|r "..message)
end

local entries, byID, byKey, unavailableIDs = {}, {}, {}, {}
local knownKeys, pendingObserved = {}, {}
local db, baselineHidden, actuallyHidden = nil, {}, {}
local appliedSelection, applyFailed, scanned = {}, 0, false
local panel, category, refresh
local isReady = false
-- An ERR_* constant only identifies a game-message type, not where it
-- is delivered. Seed the catalog from the native UIErrorsFrame's explicit
-- throttled/blacklisted types (Forever and Retail), plus corroborated red
-- alerts. Other types must actually arrive on UI_ERROR_MESSAGE to qualify.
-- Sources:
-- https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua
-- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.lua
-- https://warcraft.wiki.gg/wiki/UI_ERROR_MESSAGE (inventory-full and range examples)
-- https://github.com/Jaecko/wanderer/blob/main/Screen.lua (targeting/facing red errors)
local categories = {
    "All alerts", "Selected to hide", "Combat & abilities", "Resources",
    "Targeting & movement", "Items & interaction", "Other observed alerts"
}
local seedGroups = {
    ["Combat & abilities"] = {
        "ERR_ABILITY_COOLDOWN", "ERR_SPELL_COOLDOWN",
        "ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS", "ERR_SPELL_FAILED_TOTEMS",
        "ERR_SPELL_ALREADY_KNOWN_S", "ERR_SPELL_FAILED_SHAPESHIFT_FORM_S",
        "ERR_SPELL_FAILED_S", "ERR_SPELL_UNLEARNED_S",
        "ERR_SPELL_FAILED_REAGENTS", "ERR_SPELL_FAILED_REAGENTS_GENERIC",
        "ERR_SPELL_FAILED_NOTUNSHEATHED"
    },
    ["Resources"] = {
        "ERR_OUT_OF_MANA", "ERR_OUT_OF_HOLY_POWER", "ERR_OUT_OF_POWER_DISPLAY",
        "ERR_OUT_OF_SOUL_SHARDS", "ERR_OUT_OF_FOCUS", "ERR_OUT_OF_COMBO_POINTS",
        "ERR_OUT_OF_CHI", "ERR_OUT_OF_PAIN", "ERR_OUT_OF_HEALTH", "ERR_OUT_OF_RAGE",
        "ERR_OUT_OF_ARCANE_CHARGES", "ERR_OUT_OF_ENERGY", "ERR_OUT_OF_LUNAR_POWER",
        "ERR_OUT_OF_RUNIC_POWER", "ERR_OUT_OF_INSANITY", "ERR_OUT_OF_RUNES",
        "ERR_OUT_OF_FURY", "ERR_OUT_OF_MAELSTROM", "ERR_OUT_OF_ESSENCE",
        "ERR_SPELL_FAILED_ALREADY_AT_FULL_MANA",
        "ERR_SPELL_FAILED_ALREADY_AT_FULL_POWER_S",
        "ERR_SPELL_FAILED_ALREADY_AT_FULL_HEALTH"
    },
    ["Targeting & movement"] = {
        "ERR_SPELL_OUT_OF_RANGE", "ERR_OUT_OF_RANGE", "ERR_GENERIC_NO_VALID_TARGETS",
        "ERR_NO_ATTACK_TARGET", "ERR_GENERIC_NO_TARGET", "ERR_INVALID_ATTACK_TARGET",
        "ERR_BADATTACKFACING", "ERR_BADATTACKPOS", "ERR_WRONG_DIRECTION_FOR_ATTACK",
        "ERR_SPELL_FAILED_CANT_FLY_HERE"
    },
    ["Items & interaction"] = {
        "ERR_ITEM_COOLDOWN", "ERR_CANT_USE_ITEM", "ERR_INV_FULL",
        "ERR_SPELL_FAILED_EQUIPPED_ITEM", "ERR_SPELL_FAILED_EQUIPPED_SPECIFIC_ITEM",
        "ERR_SPELL_FAILED_EQUIPPED_ITEM_CLASS_S"
    }
}
local seedCategory = {}
for categoryName, group in pairs(seedGroups) do
    for _, key in ipairs(group) do seedCategory[key]=categoryName end
end
-- Never learn social/chat-tab messages or progress/reward announcements,
-- even if a client emits a duplicate error notification for such a type.
-- Unrelated real red errors can still be learned from the native event.
local excludedPrefixes = {
    "ERR_CHAT_", "ERR_GUILD_", "ERR_BN_", "ERR_BATTLETAG_", "ERR_CHANNEL_",
    "ERR_FRIEND_", "ERR_IGNORE_", "ERR_COMMUNITY_", "ERR_WHISPER_",
    "ERR_VOICE_", "ERR_WHO_", "ERR_SYSTEM", "ERR_ACHIEVEMENT_",
    "ERR_REPUTATION_", "ERR_CURRENCY_", "ERR_LOOT_", "ERR_HONOR_",
    "ERR_XP_", "ERR_SKILL_UP", "ERR_MONEY_", "ERR_QUEST_ADD_",
    "ERR_QUEST_OBJECTIVE_", "ERR_QUEST_COMPLETE", "ERR_QUEST_ACCEPTED",
    "ERR_QUEST_FAILED_S", "ERR_ZONE_EXPLORED", "ERR_LEARN_SPELL"
}
-- These native IDs use a bare "%s" template rather than an identifiable
-- alert sentence (verified in the GlobalString tables). Hiding them would
-- hide an unspecified group of actual errors, so exclude in both editions.
local ambiguousKeys = {
    ERR_SPELL_FAILED_TOTEMS=true, ERR_SPELL_FAILED_REAGENTS=true,
    ERR_SPELL_FAILED_S=true, ERR_SPELL_FAILED_SHAPESHIFT_FORM_S=true,
    ERR_SPELL_FAILED_EQUIPPED_ITEM_CLASS_S=true,
    ERR_SPELL_FAILED_OPTIONAL_REAGENTS=true, ERR_TAME_FAILED=true
}
-- Forever uses the Classic nine classes. Its mana/rage/energy/combo-point
-- resources, hunter pet focus, and physical soul shards remain relevant.
-- Modern resource bars from absent classes/specs, and flying, do not.
local foreverExcluded = {
    ERR_OUT_OF_CHI=true, ERR_OUT_OF_RUNES=true, ERR_OUT_OF_RUNIC_POWER=true,
    ERR_OUT_OF_HOLY_POWER=true, ERR_OUT_OF_ARCANE_CHARGES=true,
    ERR_OUT_OF_INSANITY=true, ERR_OUT_OF_LUNAR_POWER=true,
    ERR_OUT_OF_MAELSTROM=true, ERR_OUT_OF_FURY=true, ERR_OUT_OF_PAIN=true,
    ERR_OUT_OF_ESSENCE=true, ERR_SPELL_FAILED_CANT_FLY_HERE=true
}
local modernResourceTokens = {
    "CHI", "RUNES", "RUNIC_POWER", "HOLY_POWER", "ARCANE_CHARGES",
    "INSANITY", "LUNAR_POWER", "MAELSTROM", "FURY", "PAIN", "ESSENCE"
}
local function editionExcluded(key)
    if ambiguousKeys[key] then return true end
    if not IS_FOREVER then return false end
    if foreverExcluded[key] or key:find("CANT_FLY",1,true)
        or key:find("CANNOT_FLY",1,true) or key:find("NO_FLYING",1,true)
        or key:find("FLYING_NOT_ALLOWED",1,true) then return true end
    -- Also reject future learned aliases explicitly about missing/filled
    -- modern-only resources, without excluding unrelated abilities which
    -- coincidentally contain names (e.g. Shadow Word: Pain or warrior Fury).
    if key:find("OUT_OF_",1,true) or key:find("NOT_ENOUGH_",1,true)
        or key:find("INSUFFICIENT_",1,true) or key:find("ALREADY_AT_FULL_",1,true)
        or key:find("SPELL_FAILED_NO_",1,true) then
        for _,token in ipairs(modernResourceTokens) do
            if key:find("_"..token.."_",1,true) or key:sub(-#token-1)=="_"..token then
                return true
            end
        end
    end
    return false
end
local function mayLearn(key)
    if type(key)~="string" or not key:match("^ERR_[%w_]+$") or editionExcluded(key) then return false end
    for _, prefix in ipairs(excludedPrefixes) do
        if key:sub(1,#prefix)==prefix then return false end
    end
    return not key:match("_MAX$") and key~="ERR_MAX" and key~="ERR_NUM_GAME_ERRORS"
end
local function classify(key)
    if seedCategory[key] then return seedCategory[key] end
    if key:find("OUT_OF_",1,true) then return "Resources" end
    if key:find("ATTACK",1,true) or key:find("RANGE",1,true) or key:find("TARGET",1,true)
        or key:find("MOVING",1,true) or key:find("FACING",1,true) then return "Targeting & movement" end
    if key:find("SPELL",1,true) or key:find("ABILITY",1,true) then return "Combat & abilities" end
    if key:find("ITEM",1,true) or key:find("EQUIP",1,true) or key:find("INV_",1,true)
        or key:find("BAG_",1,true) or key:find("BANK_",1,true) or key:find("OBJECT",1,true) then
        return "Items & interaction"
    end
    return "Other observed alerts"
end
local presetKeys = {
    ERR_ABILITY_COOLDOWN=true, ERR_SPELL_COOLDOWN=true, ERR_ITEM_COOLDOWN=true,
    ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS=true, ERR_SPELL_FAILED_NOT_READY=true,
    ERR_OUT_OF_MANA=true, ERR_OUT_OF_ENERGY=true, ERR_OUT_OF_RAGE=true,
    ERR_OUT_OF_FOCUS=true, ERR_OUT_OF_RUNIC_POWER=true, ERR_OUT_OF_RUNES=true,
    ERR_OUT_OF_HOLY_POWER=true, ERR_OUT_OF_COMBO_POINTS=true, ERR_OUT_OF_CHI=true,
    ERR_OUT_OF_SOUL_SHARDS=true, ERR_OUT_OF_POWER_DISPLAY=true,
    ERR_OUT_OF_ARCANE_CHARGES=true, ERR_OUT_OF_LUNAR_POWER=true, ERR_OUT_OF_INSANITY=true,
    ERR_OUT_OF_FURY=true, ERR_OUT_OF_MAELSTROM=true, ERR_OUT_OF_ESSENCE=true, ERR_OUT_OF_PAIN=true
}
local function templateFor(key)
    local value = _G[key]
    if readable(value) and type(value) == "string" and #value > 0 and value ~= key then
        return value
    end
end
local function replacementFor(key, spec)
    if spec ~= "s" and spec ~= "q" and spec ~= "c" then return "[number]" end
    if key:find("PLAYER",1,true) or key:find("CHARACTER",1,true) then return "[player]"
    elseif key:find("GUILD",1,true) then return "[guild]"
    elseif key:find("ITEM",1,true) or key:find("LOOT",1,true) then return "[item]"
    elseif key:find("SPELL",1,true) or key:find("ABILITY",1,true) then return "[ability]"
    elseif key:find("QUEST",1,true) then return "[quest]"
    elseif key:find("TARGET",1,true) then return "[target]"
    elseif key:find("ZONE",1,true) then return "[zone]"
    elseif key:find("NAME",1,true) then return "[name]"
    end
    return "[text]"
end
local function readableLabel(key, message)
    if not message then
        local label = key:gsub("^ERR_", ""):gsub("_[SIDFQ]+$", ""):gsub("_", " "):lower()
        return label:sub(1,1):upper()..label:sub(2)
    end
    -- WoW localized templates include printf placeholders, positional argument
    -- indices, and client grammar markup. Preserve the actual sentence rather
    -- than filling it with guessed player/item names or exposing raw codes.
    local result=message:gsub("%%%%", "\001")
    result=result:gsub("%%(%d+)%$[-+.#0-9]*([cdeEfgGiosuxXq])",function(_,spec)
        return replacementFor(key,spec)
    end)
    result=result:gsub("%%[-+.#0-9]*([cdeEfgGiosuxXq])",function(spec)
        return replacementFor(key,spec)
    end)
    result=result:gsub("\001", "%%")
    result=result:gsub("|4([^:;]*):([^;]*);",function(singular,plural)
        return singular==plural and singular or singular.."/"..plural
    end)
    result=result:gsub("|3%-?%d+%(([^()]*)%)","%1")
    result=result:gsub("|[cC]%x%x%x%x%x%x%x%x",""):gsub("|r","")
    result=result:gsub("[%c]+"," "):gsub("%s+"," ")
    return result
end
local function placeholderOnly(label)
    local remainder=label:gsub("%[[%a]+%]",""):gsub("[%s%p%c]","")
    -- Common non-ASCII punctuation may surround placeholders in localized
    -- strings; punctuation alone does not make an alert identifiable.
    for _, mark in ipairs({"。","、","！","？","；","：","…","—","–","·",
        "«","»","“","”","‘","’","„","（","）","【","】","％","؟","¡","¿"}) do
        remainder=remainder:gsub(mark,"")
    end
    return remainder==""
end
local function genuinelyAmbiguous(key)
    if editionExcluded(key) then return true end
    local template=templateFor(key)
    return template~=nil and placeholderOnly(readableLabel(key,template))
end
local function addEntry(id, key, verified)
    if not readable(id) or not readable(key) or type(id) ~= "number" or id < 1 or not mayLearn(key)
        or unavailableIDs[id] or not (verified or seedCategory[key] or db.learned[key]) then
        return nil
    end
    if genuinelyAmbiguous(key) then
        unavailableIDs[id]=true
        db.learned[key]=nil
        return nil
    end
    local old = byID[id] or byKey[key]
    if old then
        byKey[key] = old
        return old
    end
    local template = templateFor(key)
    local message = readableLabel(key, template)
    if placeholderOnly(message) then return nil end
    local entry = {id=id,key=key,label=message,category=classify(key),
        search=(message.." "..(template or "").." "..key.." "..key:gsub("_"," ")):lower()}
    entries[#entries+1], byID[id], byKey[key] = entry, entry, entry
    return entry
end
local function sortEntries()
    table.sort(entries, function(a,b)
        local al, bl = a.label:lower(), b.label:lower()
        if al == bl then return a.key < b.key end
        return al < bl
    end)
end
local function errorName(id)
    if inCombat() or type(GetGameMessageInfo) ~= "function" then return nil end
    local ok, name = pcall(GetGameMessageInfo, id)
    if ok and readable(name) and type(name) == "string" and name:match("^ERR_[%w_]+$") then
        return name
    end
end
local function scanCatalog()
    if scanned then return end
    scanned = true
    local constants, maxID, wanted = {}, 0, {}
    for key in pairs(seedCategory) do
        if mayLearn(key) and not genuinelyAmbiguous(key) then wanted[key]=true end
    end
    for key,value in pairs(db.learned) do
        if value==true and mayLearn(key) and not genuinelyAmbiguous(key) then wanted[key]=true end
    end
    -- Remember names internally so observed events can resolve even in combat,
    -- without calling GetGameMessageInfo on a restricted/secret event value.
    for constant,id in pairs(_G) do
        if type(constant)=="string" and constant:match("^LE_GAME_ERR_[%w_]+$") and readable(id)
            and type(id)=="number" and id>0 and id<10000 then
            constants[#constants+1]=constant
            if id>maxID then maxID=id end
        end
    end
    table.sort(constants)
    -- If two client constants alias the same numeric message ID, a generic
    -- argument-only ID or an edition-excluded one is blocked under all names.
    for _,constant in ipairs(constants) do
        local id=_G[constant]
        local key=constant:gsub("^LE_GAME_", "")
        if genuinelyAmbiguous(key) then unavailableIDs[id]=true end
    end
    for _,constant in ipairs(constants) do
        local id = _G[constant]
        local key = constant:gsub("^LE_GAME_", "")
        if not unavailableIDs[id] and mayLearn(key) and (not knownKeys[id] or wanted[key]) then knownKeys[id]=key end
        if not unavailableIDs[id] and wanted[key] then
            local actualKey = not templateFor(key) and errorName(id) or nil
            local entry=addEntry(id,actualKey or key,true)
            if entry then
                byKey[key]=entry
                knownKeys[id]=entry.key
                wanted[key]=nil
                wanted[entry.key]=nil
            end
        end
    end
    -- Rare builds can publish a stable message name through metadata but not
    -- export the corresponding LE_GAME_ERR constant. Resolve wanted names only.
    if type(GetGameMessageInfo)=="function" and not inCombat() and next(wanted) then
        local missingStreak=0
        for id=1,math.min(math.max(maxID+40, 2000), 10000) do
            if not knownKeys[id] and not unavailableIDs[id] then
                local name=errorName(id)
                if name then
                    if genuinelyAmbiguous(name) then unavailableIDs[id]=true end
                    knownKeys[id]=mayLearn(name) and not unavailableIDs[id] and name or nil
                    missingStreak=0
                    if not unavailableIDs[id] and wanted[name] then
                        local entry=addEntry(id,name,true)
                        if entry then wanted[name]=nil end
                    end
                    if not next(wanted) then break end
                else
                    missingStreak=missingStreak+1
                    if id>maxID and missingStreak>=32 then break end
                end
            else
                missingStreak=0
            end
        end
    end
    sortEntries()
end
local function hiddenByBlizzard(id)
    local blacklist = BLACK_LISTED_MESSAGE_TYPES
    if type(blacklist) == "table" then
        local v = blacklist[id]
        if readable(v) then return v == true end
    end
    local frame = UIErrorsFrame
    if frame and frame.ShouldDisplayMessageType and not inCombat() then
        -- Probe impossible text so a repeated-message flash isn't triggered.
        local ok, shown=pcall(frame.ShouldDisplayMessageType, frame, id, "\0")
        if ok and readable(shown) then return shown==false end
    end
    return false
end
local function applyOnLogin()
    if isReady or inCombat() then return end
    local frame=UIErrorsFrame
    if not frame or type(frame.SetMessageTypeEnabled)~="function" then return end
    isReady=true
    for _, entry in ipairs(entries) do
        baselineHidden[entry.key]=hiddenByBlizzard(entry.id)
    end
    for key, enabled in pairs(db.hidden) do
        local entry=byKey[key]
        if enabled==true and entry then
            appliedSelection[entry.key]=true
            if not baselineHidden[entry.key] and not actuallyHidden[entry.id] then
                local ok=pcall(frame.SetMessageTypeEnabled, frame, entry.id, false)
                if ok then actuallyHidden[entry.id]=true else applyFailed=applyFailed+1 end
            end
        end
    end
end
local function changed()
    for _,entry in ipairs(entries) do
        if (db.hidden[entry.key]==true)~=(appliedSelection[entry.key]==true) then return true end
    end
    return false
end
local function countHidden()
    local n=0
    for _,entry in ipairs(entries) do if db.hidden[entry.key]==true then n=n+1 end end
    return n
end
local function newButton(parent, text, width)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,24)
    b:SetText(text)
    return b
end
local function tooltipLine(text)
    -- Avoid optional tooltip color/wrap arguments: their C signatures differ
    -- between current WoW clients. One text argument is safe in both.
    local line = ""
    for word in text:gmatch("%S+") do
        if #line>0 and #line+#word+1>62 then
            GameTooltip:AddLine(line)
            line=word
        else
            line=line=="" and word or line.." "..word
        end
    end
    if #line>0 then GameTooltip:AddLine(line) end
end
local function showTooltip(owner,title,detail)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if detail then tooltipLine(detail) end
    GameTooltip:Show()
end
local function tooltip(obj, title, detail)
    obj:SetScript("OnEnter",function(self) showTooltip(self,title,detail) end)
    obj:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
end
local function openSettings()
    if inCombat() then announce("Open Settings after combat."); return end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    elseif panel and InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
    elseif panel then panel:Show() end
end
local function buildPanel()
    if panel then return end
    panel=CreateFrame("Frame", "BellaAlertsOptionsPanel", UIParent)
    panel.name="Bella's Alerts"
    panel:Hide()
    local categoryName="Bella's Alerts"
    local backdrop=panel:CreateTexture(nil,"BACKGROUND",nil,-8)
    backdrop:SetAllPoints(panel); backdrop:SetColorTexture(25/255,25/255,25/255,1)
    local title=panel:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
    title:SetPoint("TOPLEFT",panel,"TOPLEFT",20,-13)
    title:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-20,-13)
    title:SetJustifyH("LEFT");title:SetTextColor(241/255,210/255,150/255)
    title:SetText("Bella's Alerts · "..BUILD_FLAVOR.." |TInterface\\AddOns\\BellaAlerts\\BellaMoonStars.tga:32:32|t")
    local divider=panel:CreateTexture(nil,"ARTWORK")
    divider:SetPoint("TOPLEFT",panel,"TOPLEFT",20,-51)
    divider:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-20,-51)
    divider:SetHeight(1);divider:SetColorTexture(241/255,210/255,150/255,.24)
    local subtitle=panel:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT",panel,"TOPLEFT",18,-58)
    subtitle:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-18,-58)
    subtitle:SetHeight(29)
    subtitle:SetJustifyH("LEFT"); subtitle:SetTextColor(172/255,163/255,180/255)
    subtitle:SetText("Hide unwanted on-screen error alerts. Chat and progress messages are excluded. Visible respects Blizzard's defaults. Reload to apply.")
    local search=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
    search:SetSize(235,26); search:SetAutoFocus(false); search:SetMaxLetters(120)
    search:SetPoint("TOPLEFT",panel,"TOPLEFT",22,-88)
    local searchHint=search:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
    searchHint:SetPoint("LEFT",search,"LEFT",3,0)
    searchHint:SetText("Search message text..."); searchHint:SetTextColor(172/255,163/255,180/255)
    local catIndex,page=1,1
    local catButton=newButton(panel,categories[catIndex],167)
    catButton:SetPoint("LEFT",search,"RIGHT",11,0)
    tooltip(catButton,"Message category","Click to cycle through categories. Search also works within the selected category.")
    local preset=newButton(panel,"Hide combat spam",130)
    preset:SetPoint("TOPLEFT",panel,"TOPLEFT",18,-125)
    tooltip(preset,"Hide combat spam","Selects cooldown and resource messages only. Existing individual choices stay selected.")
    local clear=newButton(panel,"Keep all",85); clear:SetPoint("LEFT",preset,"RIGHT",7,0)
    tooltip(clear,"Keep all","Removes every BellaAlerts filter. Blizzard's own default-hidden messages may still remain hidden.")
    local apply=newButton(panel,"Apply & Reload",127); apply:SetPoint("LEFT",clear,"RIGHT",7,0)
    tooltip(apply,"Apply & Reload","Saves your choices and reloads the interface. BellaAlerts does not overwrite native filters during combat or re-enable previously suppressed entries mid-session.")
    local status=panel:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    status:SetPoint("TOPLEFT",panel,"TOPLEFT",18,-157)
    status:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-16,-157)
    status:SetJustifyH("LEFT"); status:SetTextColor(122/255,183/255,255/255)
    local pageLabel=panel:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall")
    pageLabel:SetPoint("BOTTOM",panel,"BOTTOM",0,25); pageLabel:SetTextColor(172/255,163/255,180/255)
    local prev=newButton(panel,"Previous",91)
    prev:SetPoint("RIGHT",pageLabel,"LEFT",-10,0)
    local nextButton=newButton(panel,"Next",91)
    nextButton:SetPoint("LEFT",pageLabel,"RIGHT",10,0)

    local rows={}
    for i=1,12 do
        local row=CreateFrame("Frame",nil,panel)
        row:SetPoint("TOPLEFT",panel,"TOPLEFT",18,-191-(i-1)*46)
        row:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-18,-191-(i-1)*46)
        row:SetHeight(46)
        local bg=row:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints(); bg:SetColorTexture(36/255,33/255,43/255,(i%2==0) and 1 or .55)
        local button=newButton(row,"Visible",92)
        button:SetPoint("RIGHT",row,"RIGHT",-5,3)
        local label=row:CreateFontString(nil,"ARTWORK","GameFontHighlight")
        label:SetPoint("TOPLEFT",row,"TOPLEFT",6,-4)
        label:SetPoint("TOPRIGHT",row,"TOPRIGHT",-103,-4)
        label:SetHeight(29)
        label:SetJustifyH("LEFT"); label:SetJustifyV("TOP"); label:SetTextColor(215/255,199/255,232/255)
        if label.SetMaxLines then label:SetMaxLines(2) end
        local sub=row:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
        sub:SetPoint("BOTTOMLEFT",row,"BOTTOMLEFT",6,2)
        sub:SetPoint("BOTTOMRIGHT",row,"BOTTOMRIGHT",-103,2)
        sub:SetHeight(11)
        sub:SetJustifyH("LEFT"); sub:SetTextColor(172/255,163/255,180/255)
        if sub.SetMaxLines then sub:SetMaxLines(1) end
        row.btn,row.label,row.sub=button,label,sub
        button:SetScript("OnClick",function()
            local e=row.entry
            if not e then return end
            if db.hidden[e.key] then db.hidden[e.key]=nil else db.hidden[e.key]=true end
            refresh()
        end)
        row:EnableMouse(true)
        row:SetScript("OnEnter",function(self)
            local e=self.entry
            if not e or not GameTooltip then return end
            local detail = e.category.." — "..(db.hidden[e.key] and "Hidden by BellaAlerts after reload." or "Visible means BellaAlerts leaves this alert to the game.")
            if baselineHidden[e.key] then detail=detail.." — already hidden by the game or another addon." end
            showTooltip(self,e.label,detail)
        end)
        row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        rows[i]=row
    end
    function refresh()
        if not db then return end
        searchHint:SetShown(search:GetText()=="")
        local term=search:GetText():lower()
        local list={}
        for _,e in ipairs(entries) do
            local matchCategory=catIndex==1 or (catIndex==2 and db.hidden[e.key]==true) or categories[catIndex]==e.category
            if matchCategory and (term=="" or e.search:find(term,1,true)) then list[#list+1]=e end
        end
        local h=panel:GetHeight()
        if not h or h<1 then h=600 end
        local visible=math.max(1, math.min(#rows, math.floor((h-239)/46)))
        local pages=math.max(1,math.ceil(#list/visible))
        page=math.max(1,math.min(page,pages))
        for i,row in ipairs(rows) do
            local e=(i<=visible) and list[(page-1)*visible+i] or nil
            row.entry=e
            if e then
                row.label:SetText(e.label)
                row.sub:SetText(e.category..(baselineHidden[e.key] and "  •  hidden by game" or ""))
                local hide=db.hidden[e.key]==true
                row.btn:SetText(hide and "|cffffb284Hidden|r" or "|cffbce6cbVisible|r")
                row:Show()
            else row:Hide() end
        end
        pageLabel:SetText("Page "..page.." / "..pages.."  •  "..#list.." matches")
        prev:SetEnabled(page>1); nextButton:SetEnabled(page<pages)
        local pending=changed()
        status:SetText(#entries.." on-screen alerts  •  "..countHidden().." selected to hide"..
            (pending and "  |cffffd77cReload needed|r" or "")..
            (not isReady and "  |cffffa96cWaiting for game UI|r" or "")..
            (applyFailed>0 and "  |cffffa96cSome filters could not apply|r" or ""))
        apply:SetEnabled(pending and not inCombat())
    end
    search:SetScript("OnTextChanged",function() page=1;refresh() end)
    search:SetScript("OnEscapePressed",function(self)self:ClearFocus() end)
    catButton:SetScript("OnClick",function(self)
        catIndex=catIndex%#categories+1;self:SetText(categories[catIndex]); page=1;refresh()
    end)
    preset:SetScript("OnClick",function()
        for key in pairs(presetKeys) do
            local entry=byKey[key]; if entry then db.hidden[entry.key]=true end
        end
        refresh()
    end)
    clear:SetScript("OnClick",function() db.hidden={};refresh() end)
    apply:SetScript("OnClick",function()
        if inCombat() then announce("Reload after combat.");return end
        if ReloadUI then ReloadUI() elseif C_UI and C_UI.Reload then C_UI.Reload() else announce("Type /reload to apply.") end
    end)
    prev:SetScript("OnClick",function() page=page-1;refresh() end)
    nextButton:SetScript("OnClick",function() page=page+1;refresh() end)
    panel:SetScript("OnShow",refresh);panel:SetScript("OnSizeChanged",refresh)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category=Settings.RegisterCanvasLayoutCategory(panel,categoryName)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then panel.name=categoryName; InterfaceOptions_AddCategory(panel) end
end
local events=CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:SetScript("OnEvent",function(_,event,a)
    if event=="ADDON_LOADED" and a==ADDON then
        if type(BellaAlertsDB)~="table" then BellaAlertsDB={} end
        db=BellaAlertsDB
        if type(db.hidden)~="table" then db.hidden={} end
        if type(db.learned)~="table" then db.learned={} end
        buildPanel()
    elseif not db then return
    elseif event=="PLAYER_LOGIN" then
        scanCatalog()
        -- Normalize aliases so the profile survives clients with different enum spellings.
        local normalized={}
        for key, value in pairs(db.hidden) do
            if type(key)=="string" and value==true then
                local entry=byKey[key]
                -- Explicit migration: do not reapply any old chat-only filter.
                if entry then normalized[entry.key]=true end
            end
        end
        db.hidden=normalized
        for key in pairs(db.learned) do
            if not mayLearn(key) or genuinelyAmbiguous(key) then db.learned[key]=nil end
        end
        applyOnLogin()
        if panel and panel:IsShown() and refresh then refresh() end
    elseif event=="ADDON_LOADED" and a=="Blizzard_UIErrorsFrame" and scanned then
        applyOnLogin()
    elseif event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_REGEN_DISABLED" then
        if event=="PLAYER_REGEN_ENABLED" and scanned then
            applyOnLogin()
            for id in pairs(pendingObserved) do
                local key=knownKeys[id] or errorName(id)
                if key and mayLearn(key) and not unavailableIDs[id] then
                    local entry=byID[id] or addEntry(id,key,true)
                    if entry then
                        db.learned[entry.key]=true
                        baselineHidden[entry.key]=hiddenByBlizzard(id)
                    else unavailableIDs[id]=true end
                else unavailableIDs[id]=true end
            end
            pendingObserved={}
            sortEntries()
        end
        if panel and panel:IsShown() and refresh then refresh() end
    elseif event=="UI_ERROR_MESSAGE" and scanned and readable(a) and type(a)=="number"
        and a>0 and not byID[a] and not unavailableIDs[a] then
        -- Red native UIErrorsFrame events are positive delivery evidence, unlike
        -- the general ERR_* registry or chat. Never inspect or store message text.
        local key=knownKeys[a]
        if not key and inCombat() then
            pendingObserved[a]=true
            return
        end
        key=key or errorName(a)
        if key and mayLearn(key) then
            local entry=addEntry(a,key,true)
            if entry then
                db.learned[entry.key]=true
                knownKeys[a]=entry.key
                -- Reading baseline or refreshing the Options canvas is deferred
                -- while in combat; only stable metadata is recorded.
                if not inCombat() then
                    baselineHidden[entry.key]=hiddenByBlizzard(a)
                    sortEntries()
                    if panel and panel:IsShown() and refresh then refresh() end
                else pendingObserved[a]=true end
            else unavailableIDs[a]=true end
        else unavailableIDs[a]=true end
    end
end)
SLASH_BELLAALERTS1="/bellaalerts"
SlashCmdList.BELLAALERTS=function() openSettings() end
