local path = arg[1] or "Runtime/BellaAlerts.lua"
local flavor = arg[2] or "Forever"
local forever = flavor == "Forever"
local function run(previous)
  local widgets, errors, called, frames = {}, {}, {}, {}
  local reloaded, opened = false, false
  local hoverCalls=0
  local apiNames = {
    [1]="ERR_SYSTEM",[2]="ERR_SPELL_COOLDOWN",[3]="ERR_INV_FULL",
    [4]="ERR_OUT_OF_ENERGY",[5]="ERR_QUEST_OBJECTIVE_COMPLETE_S",
    [6]="ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS",[7]="ERR_METADATA_ONLY", [8]="ERR_GUILD_PLAYER_NOT_FOUND_S", [9]="ERR_SPELL_FAILED_ALREADY_AT_FULL_POWER_S", [10]="ERR_ACTUAL_ALIAS", [11]="ERR_LOOT_DIDNT_KNOW", [12]="ERR_CURRENCY_GAIN", [13]="ERR_BADATTACKFACING", [14]="ERR_NEW_WARNING"
  }
  LE_GAME_ERR_SYSTEM=1;ERR_SYSTEM=""
  LE_GAME_ERR_SPELL_COOLDOWN=2;ERR_SPELL_COOLDOWN="Spell is not ready yet."
  LE_GAME_ERR_INV_FULL=3;ERR_INV_FULL="Inventory is full."
  LE_GAME_ERR_OUT_OF_ENERGY=4;ERR_OUT_OF_ENERGY="Not enough energy"
  LE_GAME_ERR_QUEST_OBJECTIVE_COMPLETE_S=5;ERR_QUEST_OBJECTIVE_COMPLETE_S="Objective complete: %s"
  LE_GAME_ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS=6;ERR_SPELL_FAILED_ANOTHER_IN_PROGRESS="Another action is in progress"
  ERR_METADATA_ONLY="Metadata-only warning"
  LE_GAME_ERR_GUILD_PLAYER_NOT_FOUND_S=8;ERR_GUILD_PLAYER_NOT_FOUND_S='"%s" not found.'
  LE_GAME_ERR_SPELL_FAILED_ALREADY_AT_FULL_POWER_S=9;ERR_SPELL_FAILED_ALREADY_AT_FULL_POWER_S="Requires %2$d %1$s (100%%)"
  LE_GAME_ERR_LOOT_DIDNT_KNOW=11;ERR_LOOT_DIDNT_KNOW="You received loot."
  LE_GAME_ERR_CURRENCY_GAIN=12;ERR_CURRENCY_GAIN="Currency received."
  LE_GAME_ERR_BADATTACKFACING=13;ERR_BADATTACKFACING="You are facing the wrong way!"
  LE_GAME_ERR_ALIAS_MISSING=10;ERR_ACTUAL_ALIAS="Actual localized text from native metadata"
  local additions={
    {"ERR_SPELL_FAILED_TOTEMS","%s"},{"ERR_SPELL_FAILED_REAGENTS","%s"},
    {"ERR_SPELL_FAILED_S","%s"},{"ERR_SPELL_FAILED_SHAPESHIFT_FORM_S","%s"},
    {"ERR_SPELL_FAILED_EQUIPPED_ITEM_CLASS_S","%s"},
    {"ERR_OUT_OF_CHI","Not enough chi"},{"ERR_OUT_OF_RUNES","Not enough runes"},
    {"ERR_OUT_OF_RUNIC_POWER","Not enough runic power"},{"ERR_OUT_OF_HOLY_POWER","Not enough holy power"},
    {"ERR_OUT_OF_ARCANE_CHARGES","Not enough arcane charges"},{"ERR_OUT_OF_INSANITY","Not enough insanity"},
    {"ERR_OUT_OF_LUNAR_POWER","Not enough lunar power"},{"ERR_OUT_OF_MAELSTROM","Not enough maelstrom"},
    {"ERR_OUT_OF_FURY","Not enough fury"},{"ERR_OUT_OF_PAIN","Not enough pain"},
    {"ERR_OUT_OF_ESSENCE","Not enough essence"},{"ERR_SPELL_FAILED_CANT_FLY_HERE","You can't fly here"},
    {"ERR_OUT_OF_FOCUS","Not enough focus"},{"ERR_OUT_OF_SOUL_SHARDS","Not enough soul shards"},
    {"ERR_DYNAMIC_AMBIGUOUS","“%1$s”！"},{"ERR_DYNAMIC_REAL","This requires %s."}
  }
  local ids={}
  for i,row in ipairs(additions) do
    local id=20+i;ids[row[1]]=id
    _G["LE_GAME_"..row[1]]=id;_G[row[1]]=row[2];apiNames[id]=row[1]
  end
  GetGameMessageInfo=function(id) return apiNames[id] end
  InCombatLockdown=function() return false end
  BLACK_LISTED_MESSAGE_TYPES={[6]=true}
  local function forbiddenChat() error("BellaAlerts must not modify chat") end
  ChatFrame1=setmetatable({}, {__index=function() return forbiddenChat end})
  ChatFrame_AddMessageEventFilter=forbiddenChat
  ChatFrame_RemoveMessageEventFilter=forbiddenChat
  SetChatWindowMessages=forbiddenChat
  ChangeChatColor=forbiddenChat
  UIErrorsFrame={
    SetMessageTypeEnabled=function(self,id,en) assert(en==false,"only hide"); called[#called+1]=id;BLACK_LISTED_MESSAGE_TYPES[id]=not en end,
    ShouldDisplayMessageType=function(self,id,text) return not BLACK_LISTED_MESSAGE_TYPES[id] end
  }
  BellaAlertsDB=previous;SlashCmdList={};UIParent={}
  GameTooltip = {
    SetOwner=function(self,owner,anchor) assert(type(owner)=="table" and type(anchor)=="string") end,
    SetText=function(self,text,color,alpha,wrap,...)
      -- Live engine usage: self:SetText(text [, color, alpha, wrap]).
      -- The old (text,r,g,b,true) fails this strict signature, as in both live reports.
      assert(type(text)=="string" and (color==nil or type(color)=="table"),"bad SetText color")
      assert(alpha==nil or type(alpha)=="number","bad SetText alpha")
      assert(wrap==nil or type(wrap)=="boolean","bad SetText wrap")
      assert(select("#",...)==0,"extra SetText arguments")
      hoverCalls=hoverCalls+1
    end,
    AddLine=function(self,text,...) assert(type(text)=="string" and select("#",...)==0,"use safe one-text signature") end,
    Show=function()end,Hide=function()end,
  }
  local mt={}
  mt.__index=function(_,key)
      local funcs={
        SetText=function(self,t,...) assert(type(t)=="string" and select("#",...)==0);self.text=t end,
        GetText=function(self)return rawget(self,"text") or "" end,
        SetScript=function(self,event,fn)self.scripts[event]=fn end,
        RegisterEvent=function(self,event)self.registered[event]=true end,
        SetShown=function(self,show) self.visible=show end,
        Show=function(self) self.visible=true; if self.scripts.OnShow then self.scripts.OnShow(self) end end,
        Hide=function(self)self.visible=false end,
        IsShown=function(self)return self.visible end,
        SetSize=function(self,w,h) self.width,self.height=w,h end,
        SetHeight=function(self,h) self.height=h end,
        SetPoint=function(self,...)
          self.points=rawget(self,"points") or {};self.points[#self.points+1]={...}
        end,
        SetTexture=function(self,texture)self.texture=texture end,
        SetTextColor=function(self,r,g,b)self.rgb={r,g,b}end,
        SetColorTexture=function(self,r,g,b,a)self.rgba={r,g,b,a}end,
        GetHeight=function(self)return rawget(self,"height") or 600 end,
        SetEnabled=function(self,e)self.enabled=e end
      }
      return funcs[key] or function() end
  end
  local function make(kind,name,parent)
    local frame=setmetatable({kind=kind,name=name,parent=parent,scripts={},registered={},visible=true},mt)
    -- Explicitly assign methods which create child widgets.
    function frame:CreateFontString() return make("FontString",nil,self) end
    function frame:CreateTexture() return make("Texture",nil,self) end
    widgets[#widgets+1]=frame
    if name then frames[name]=frame end
    return frame
  end
  CreateFrame=make
  Settings={RegisterCanvasLayoutCategory=function(panel,name)
     assert(name=="Bella's Alerts" and panel.name=="Bella's Alerts"); return {GetID=function()return 42 end} end,
     RegisterAddOnCategory=function(cat)assert(cat:GetID()==42)end,
     OpenToCategory=function(id) assert(id==42);opened=true end}
  ReloadUI=function()reloaded=true end
  local f=assert(loadfile(path)); f("BellaAlerts")
  local ev=widgets[1]
  ev.scripts.OnEvent(ev,"ADDON_LOADED","BellaAlerts")
  ev.scripts.OnEvent(ev,"PLAYER_LOGIN")
  SlashCmdList.BELLAALERTS(); assert(opened,"slash opens settings")
  local p=frames.BellaAlertsOptionsPanel;p:Show()
  local function find(text)
    for _,w in ipairs(widgets) do if w.text==text then return w end end
    error("missing widget: "..text)
  end
  local function search(term)
    for _,w in ipairs(widgets) do if w.kind=="EditBox" then w:SetText(term);w.scripts.OnTextChanged(w);return end end
  end
  local function hasRow(text)
    for _,w in ipairs(widgets) do
      if w.kind=="FontString" and w.text==text and w.parent and rawget(w.parent,"entry") and w.parent.visible then
        return true
      end
    end
    return false
  end
  local function click(text)
    local w=find(text);assert(w.scripts.OnClick);w.scripts.OnClick(w)
  end
  return {db=BellaAlertsDB,called=called,find=find,click=click,search=search,
          getReloaded=function()return reloaded end,event=function(...)ev.scripts.OnEvent(ev,...)end,
          apiNames=apiNames, widgets=widgets, hoverCount=function()return hoverCalls end, hasRow=hasRow, ids=ids,
          blacklist=BLACK_LISTED_MESSAGE_TYPES, registered=ev.registered}
end
-- v1.1 selected hidden non-alert chat/quest/reward IDs in its saved profile.
-- Their previously applied native switches die with the old UI instance on reload.
-- The new Blizzard baseline table is recreated by run(), as it is by /reload.
local a=run({hidden={
   ERR_SPELL_COOLDOWN=true, ERR_GUILD_PLAYER_NOT_FOUND_S=true,
   ERR_QUEST_OBJECTIVE_COMPLETE_S=true,ERR_CURRENCY_GAIN=true,
   ERR_LOOT_DIDNT_KNOW=true,ERR_METADATA_ONLY=true
}})
assert(#a.called==1 and a.called[1]==2,"upgrade applies only retained ability filter")
assert(a.db.hidden.ERR_SPELL_COOLDOWN,"retained selection preserved")
assert(not a.db.hidden.ERR_GUILD_PLAYER_NOT_FOUND_S and not a.db.hidden.ERR_QUEST_OBJECTIVE_COMPLETE_S
    and not a.db.hidden.ERR_CURRENCY_GAIN and not a.db.hidden.ERR_LOOT_DIDNT_KNOW and not a.db.hidden.ERR_METADATA_ONLY,
    "v1.2 migrates away unverified options and old chat/progress filters")
assert(not a.blacklist[5] and not a.blacklist[8] and not a.blacklist[11] and not a.blacklist[12],
    "removed filters use native baseline after addon upgrade/reload")
assert(a.blacklist[6],"native originally hidden default preserved")
assert(a.registered.UI_ERROR_MESSAGE and not a.registered.UI_INFO_MESSAGE,
    "only native red alert discovery, not positive info or chat events")
a.click("Keep all"); assert(next(a.db.hidden)==nil)
local b=run(a.db)
assert(#b.called==0,"keep all restores default state at reload")
-- Actual shipped seed and corroborated red alert list.
b.search("Spell is not ready")
assert(b.hasRow("Spell is not ready yet."),"ability cooldown is listed")
b.search("facing the wrong way")
assert(b.hasRow("You are facing the wrong way!"),"targeting alert is listed")
b.search("inventory")
assert(b.hasRow("Inventory is full."),"actual inventory-full red alert is listed")
for _, sample in ipairs({
  {"ERR_GUILD_PLAYER_NOT_FOUND_S",'"[player]" not found.'},
  {"ERR_QUEST_OBJECTIVE_COMPLETE_S","Objective complete: [quest]"},
  {"ERR_LOOT_DIDNT_KNOW","You received loot."},
  {"ERR_CURRENCY_GAIN","Currency received."},
  {"ERR_METADATA_ONLY","Metadata-only warning"},
  {"ERR_ACTUAL_ALIAS","Actual localized text from native metadata"}
}) do
  b.search(sample[1]);assert(not b.hasRow(sample[2]),"unverified or chat-only message omitted: "..sample[1])
end
b.event("UI_INFO_MESSAGE",7,"metadata-only info")
b.search("Metadata-only");assert(not b.hasRow("Metadata-only warning"),"yellow info alone is not discovery evidence")
b.event("UI_ERROR_MESSAGE",8,"guild error")
b.event("UI_ERROR_MESSAGE",5,"quest objective")
b.event("UI_ERROR_MESSAGE",11,"loot message")
b.event("UI_ERROR_MESSAGE",12,"currency message")
assert(next(b.db.learned)==nil,"chat/progress duplicate alerts never learned")
-- Exercise every helper hover and many repeated row-hover calls.
for _,w in ipairs(b.widgets) do
  if w.scripts.OnEnter and w.visible then w.scripts.OnEnter(w);if w.scripts.OnLeave then w.scripts.OnLeave(w) end end
end
assert(b.hoverCount()>=4,"helper tooltips exercised")
b.search("ERR_SPELL_FAILED_ALREADY_AT_FULL_POWER_S")
local row=b.find("Requires [number] [ability] (100%)").parent
assert(not row.sub.text:find("ERR_",1,true),"friendly text instead of code")
for i=1,238 do row.scripts.OnEnter(row); row.scripts.OnLeave(row) end
-- Positive observation of a previously unverified red native alert.
b.event("UI_ERROR_MESSAGE",7,"metadata-only red error")
b.search("metadata-only");assert(b.hasRow("Metadata-only warning"),"native red observation adds legitimate non-chat alert")
assert(b.db.learned.ERR_METADATA_ONLY,"only stable key stored")
b.click("Hide combat spam")
assert(b.db.hidden.ERR_SPELL_COOLDOWN and b.db.hidden.ERR_OUT_OF_ENERGY)
assert(not b.db.hidden.ERR_INV_FULL and not b.db.hidden.ERR_QUEST_OBJECTIVE_COMPLETE_S)
assert(#b.called==0,"no native writes mid-session")
b.search("inventory")
local line=b.find("Inventory is full.").parent
line.btn.scripts.OnClick(line.btn)
assert(b.db.hidden.ERR_INV_FULL,"individual toggle")
b.search("Metadata-only")
line=b.find("Metadata-only warning").parent
line.btn.scripts.OnClick(line.btn)
assert(b.db.hidden.ERR_METADATA_ONLY,"observed alert may be selected")
b.click("Apply & Reload"); assert(b.getReloaded())
local c=run(b.db)
local got={}
for _,id in ipairs(c.called) do got[id]=true end
assert(got[2] and got[3] and got[4] and got[7],"seeded and learned selections applied after reload")
assert(not got[5] and not got[6] and not got[8] and not got[11] and not got[12],
    "unselected/excluded/native-hidden IDs unchanged")
c.search("Metadata-only");assert(c.hasRow("Metadata-only warning"),"learned stable key persists across reload")
local appliedCount=#c.called
c.click("Keep all");assert(next(c.db.hidden)==nil)
assert(#c.called==appliedCount,"no unsafe mid-session re-enable")
local d=run(c.db);assert(#d.called==0,"native baseline restored by fresh UI after reset")
d.apiNames[9901]="ERR_NEW_WARNING";ERR_NEW_WARNING="Brand new warning"
d.event("UI_ERROR_MESSAGE",9901,"untracked player content")
d.search("brand new");assert(d.hasRow("Brand new warning"),"new live metadata discovered only from red event")
print("BellaAlerts v1.2 tests passed: upgrade allowlist pruning/native baseline, actual alerts present, chat/quest/currency/loot exclusions, red-only discovery, learned metadata reload, strict tooltip signatures and 238 repeated hovers, preset/selection/reload/reset; no chat mutations.")

local exactFive={
 "ERR_SPELL_FAILED_TOTEMS","ERR_SPELL_FAILED_REAGENTS","ERR_SPELL_FAILED_S",
 "ERR_SPELL_FAILED_SHAPESHIFT_FORM_S","ERR_SPELL_FAILED_EQUIPPED_ITEM_CLASS_S"
}
local modern={
 "ERR_OUT_OF_CHI","ERR_OUT_OF_RUNES","ERR_OUT_OF_RUNIC_POWER","ERR_OUT_OF_HOLY_POWER",
 "ERR_OUT_OF_ARCANE_CHARGES","ERR_OUT_OF_INSANITY","ERR_OUT_OF_LUNAR_POWER",
 "ERR_OUT_OF_MAELSTROM","ERR_OUT_OF_FURY","ERR_OUT_OF_PAIN","ERR_OUT_OF_ESSENCE",
 "ERR_SPELL_FAILED_CANT_FLY_HERE"
}
local initial={hidden={},learned={ERR_DYNAMIC_AMBIGUOUS=true}}
for _,k in ipairs(exactFive) do initial.hidden[k]=true;initial.learned[k]=true end
for _,k in ipairs(modern) do initial.hidden[k]=true;initial.learned[k]=true end
initial.hidden.ERR_OUT_OF_FOCUS=true;initial.hidden.ERR_OUT_OF_SOUL_SHARDS=true
initial.hidden.ERR_DYNAMIC_AMBIGUOUS=true
local edition=run(initial)
assert(edition.find("Bella's Alerts · "..flavor.." |TInterface\\AddOns\\BellaAlerts\\BellaMoonStars.tga:32:32|t"),"edition-specific title")
for _,k in ipairs(exactFive) do
 assert(not edition.db.hidden[k] and not edition.db.learned[k],"exact generic key pruned: "..k)
 edition.event("UI_ERROR_MESSAGE",edition.ids[k],"generic argument content")
 assert(not edition.db.learned[k],"cannot rediscover generic key: "..k)
end
for _,k in ipairs(modern) do
 local id=edition.ids[k]
 edition.search(k)
 assert(edition.hasRow(_G[k])==not forever,"edition-specific catalog: "..k)
 assert((edition.db.hidden[k]==true)==not forever,"edition-specific migration: "..k)
 edition.event("UI_ERROR_MESSAGE",id,_G[k])
 assert((edition.db.learned[k]==true)==not forever,"edition-specific rediscovery: "..k)
 assert((edition.blacklist[id]==true)==not forever,"edition-specific native filtering: "..k)
end
for _,k in ipairs({"ERR_OUT_OF_FOCUS","ERR_OUT_OF_SOUL_SHARDS"}) do
 edition.search(k);assert(edition.hasRow(_G[k]),"relevant resources preserved in both: "..k)
 assert(edition.db.hidden[k] and edition.blacklist[edition.ids[k]])
end
assert(not edition.db.hidden.ERR_DYNAMIC_AMBIGUOUS and not edition.db.learned.ERR_DYNAMIC_AMBIGUOUS,
 "Unicode punctuation-only dynamic template removed")
edition.event("UI_ERROR_MESSAGE",edition.ids.ERR_DYNAMIC_AMBIGUOUS,"literal dynamic message")
assert(not edition.db.learned.ERR_DYNAMIC_AMBIGUOUS,"cannot rediscover an ambiguous template")
edition.event("UI_ERROR_MESSAGE",edition.ids.ERR_DYNAMIC_REAL,"This requires an item.")
edition.search("ERR_DYNAMIC_REAL");assert(edition.hasRow("This requires [text]."),"meaningful dynamic placeholder retained")
print("BellaAlerts "..flavor.." v1.3 exact exclusion, edition migration, anti-rediscovery, native filter and retained resources passed.")

local labels=run(nil)
labels.search("inventory")
local r=labels.find("Inventory is full.").parent
assert(r.btn.text=="|cffbce6cbVisible|r","initial button displays Visible")
r.btn.scripts.OnClick(r.btn)
assert(r.btn.text=="|cffffb284Hidden|r" and labels.db.hidden.ERR_INV_FULL,"toggle displays Hidden")
r.btn.scripts.OnClick(r.btn)
assert(r.btn.text=="|cffbce6cbVisible|r" and not labels.db.hidden.ERR_INV_FULL,"toggle back displays Visible")
assert(labels.find("Hide combat spam") and labels.find("Keep all"),"bulk labels unchanged")
assert(#labels.called==0,"individual label change does not alter reload-only filter behavior")
print("BellaAlerts "..flavor.." v1.4 exact Visible/Hidden labels, both toggle directions, unchanged bulk labels passed.")


local art=run(nil)
local portrait, search, subtitle
for _,w in ipairs(art.widgets) do
    if w.kind=="Texture" and type(rawget(w,"texture"))=="string" and w.texture:find("Portrait.tga",1,true) then portrait=w end
    if w.kind=="EditBox" then search=w end
    if w.kind=="FontString" and type(rawget(w,"text"))=="string" and w.text:find("Hide unwanted on-screen",1,true) then subtitle=w end
end
assert(not portrait,"settings portrait removed")
assert(subtitle and subtitle.points[2][4]==-18 and subtitle.height==29,"subtitle reclaims header width")
assert(search and search.points[1][5]<=subtitle.points[1][5]-subtitle.height-1,"search below subtitle")
local preset=art.find("Hide combat spam")
assert(preset.points[1][5] < search.points[1][5]-search.height,"bulk row below search")
local lastBottom,count=0,0
for _,w in ipairs(art.widgets) do
    if w.kind=="Frame" and rawget(w,"entry") and w.visible then
        count=count+1
        lastBottom=math.max(lastBottom,-w.points[1][5]+w.height)
    end
end
assert(count==7,"standardized header retains seven visible rows at 600px")
assert(lastBottom<=600-48,"visible rows do not overlap pager")
print("BellaAlerts "..flavor.." v1.6 no portrait, compact header layout, row count and pager clearance passed.")

local branded=run(nil)
local title,divider
for _,w in ipairs(branded.widgets) do
 if w.kind=="FontString" and rawget(w,"text")=="Bella's Alerts · "..flavor.." |TInterface\\AddOns\\BellaAlerts\\BellaMoonStars.tga:32:32|t" then title=w end
 if w.kind=="Texture" and rawget(w,"height")==1 then divider=w end
end
assert(title and title.rgb[1]==241/255 and title.rgb[2]==210/255 and title.rgb[3]==150/255)
assert(title.points[1][4]==20 and title.points[1][5]==-13 and title.points[2][4]==-20 and title.points[2][5]==-13)
assert(divider and divider.points[1][5]==-51)
print("BellaAlerts "..flavor.." v1.9 plain category, exact inline header moon and standardized anchors verified.")
