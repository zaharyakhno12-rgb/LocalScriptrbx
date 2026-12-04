import sys
from pathlib import Path

from lupa.lua54 import LuaRuntime

SOURCE=(Path(__file__).resolve().parents[1] / 'main.luau').read_text(encoding='utf-8')
LOADER=(Path(__file__).resolve().parents[1] / 'loader.luau').read_text(encoding='utf-8')
HARNESS=r'''
clock=0; jobs={}; calls={}; messages={}; requestDelay=0
os.clock=function() return clock end
warn=function(s) messages[#messages+1]=s end
math.clamp=function(n,a,b) return math.max(a,math.min(b,n)) end
task={}
task.spawn=function(fn,...)
    local args=table.pack(...)
    jobs[#jobs+1]={co=coroutine.create(function() fn(table.unpack(args,1,args.n)) end),at=clock}
end
task.wait=function(seconds) coroutine.yield(seconds or 0.05) end
function step()
    clock=clock+0.05
    local count=#jobs
    for i=1,count do
        local job=jobs[i]
        if not job.done and job.at<=clock then
            local ok,delay=coroutine.resume(job.co)
            assert(ok,delay)
            if coroutine.status(job.co)=='dead' then job.done=true else job.at=clock+(delay or 0.05) end
        end
    end
end
function tick(n) for _=1,n do step() end end
function untilTrue(fn,n) for _=1,n do if fn() then return true end step() end return fn() end
function typeof(x) return type(x)=='table' and x.__type or type(x) end
local cfmt={__mul=function(a,b) return a end}
CFrame={new=function() return setmetatable({__type='CFrame',Position={}},cfmt) end}
local pad={Size={Y=0},CFrame=CFrame.new()}
function pad:IsA(class) return class=='BasePart' end
local machines={}
function machines:FindFirstChild(name)
    local m={}
    function m:FindFirstChild() return pad end
    return m
end
local interactable={FindFirstChild=function() return machines end}
plotModel={Parent=true}
function plotModel:FindFirstChild(name)
    if name=='Interactable' then return interactable end
    return pad
end
humanoid={Health=100,WalkSpeed=16}
function humanoid:MoveTo() end
character={}
function character:FindFirstChildOfClass() return humanoid end
function character:FindFirstChild() return {Position={}} end
function character:PivotTo() end
player={Character=character,Name='Tester',UserId=1}
save={Inventory={Lootbox={a={id='MysteryStore Box 1',_am=153}, b={id='MysteryStore Box 2',_am=143},c={id='MysteryStore Box 3',_am=9},d={id='MysteryStore Box 4',_am=3}}}}
baseLevel=1; tiers={}; booth={}; held={}
instance={GetSavedValue=function(_,key) if key=='BoxLocks' then return held end end}
plot={Id=70}
function plot:GetModel() return plotModel end
function plot:Save(key) if key=='Level' then return baseLevel elseif key=='Booth' then return booth end return {} end
modules={}
modules['Client/MysteryStoreCmds']={Feature=function() return {Plot=function() return plot end} end,Instance=function() return instance end}
modules['Client/Save']={Get=function() return save end}
modules['Client/Network']={
    Fire=function() end,
    Invoke=function(name,id,command,uid,count)
        calls[#calls+1]={command=command,uid=uid,count=count}
        if requestDelay>0 then task.wait(requestDelay) end
        if command=='BX_Merge' then
            local record=save.Inventory.Lootbox[uid]
            assert(record and record._am>=count*5,'invalid batch')
            local tier=tonumber(record.id:match('(%d+)$'))
            record._am=record._am-count*5
            local targetId='MysteryStore Box '..(tier+1)
            local found=false
            for _,r in pairs(save.Inventory.Lootbox) do if r.id==targetId then r._am=r._am+count; found=true; break end end
            if not found then save.Inventory.Lootbox['new'..tier]={id=targetId,_am=count} end
            if renameUid then save.Inventory.Lootbox[uid..'x']=record; save.Inventory.Lootbox[uid]=nil end
        elseif command=='GL_Ascend' then baseLevel=uid
        elseif command=='BX_Hold' then held[tostring(uid)]=count
        elseif command=='BX_Recall' then
            local record=booth[tostring(uid)]
            if not record then return false,'empty slot' end
            save.Inventory.Lootbox['recalled'..uid]={id=record.Id,_am=1}
            booth[tostring(uid)]=nil
        end
        return true
    end,
}
modules['Util/MysteryStoreCombine']={Ratio=function(tier) return tier<5 and 5 or 0 end}
modules['Types/MysteryStore/Upgrades']={
    ROWS={CoinYield={},BoxDrops={},PadSpeed={},BoothSlots={},CustomerFlow={}},
    Id=function(t) return 'MysteryStore'..t end, MaxTier=function() return 10 end,
    Price=function() return 1 end,CURRENCY='MysteryStoreCoins',MACHINE='MysteryStoreUpgradeMachine',
}
modules['Util/MysteryStoreButtons']={Level=function(n) return type(n)=='number' and math.clamp(math.floor(n),1,5) or 1 end,CanBuy=function() return true,nil,{},1 end,ResolvedSpot=function() return CFrame.new() end}
modules['Types/MysteryStore/Decor']={PlinthCount=function() return 0 end}
modules['Client/EventUpgradeCmds']={GetTier=function(id) return tiers[id] or 0 end,Purchase=function(id)
    calls[#calls+1]={command='Upgrade',uid=id}; tiers[id]=(tiers[id] or 0)+1; return true
end}
modules['Client/CurrencyCmds']={Get=function() return 100000 end}
modules['Signal']={Fire=function() end}
modules['Client/BreakableCmds']={}
openTab=nil; menuCloses=0
modules['Client/TabController']={Get=function() return openTab end,CloseTab=function() openTab=nil; menuCloses=menuCloses+1 end}
modules['Client/BreakableFrontend']={Get=function() return nil end}
local node={}
node.__index={WaitForChild=function(self,name) return setmetatable({path=self.path=='' and name or self.path..'/'..name},node) end}
Library=setmetatable({path=''},node)
local replicated={WaitForChild=function() return Library end}
game={GetService=function(_,name)
    if name=='Players' then return {LocalPlayer=player} end
    if name=='ReplicatedStorage' then return replicated end
    return {}
end}
require=function(item) assert(modules[item.path],item.path); return modules[item.path] end
Config={Enabled=false,UI={Enabled=false},Farming={Enabled=false},Crafting={ConfirmationTimeout=1},Selling={Enabled=false},Decor={Enabled=false},Progression={Enabled=false},Movement={Mode='Teleport'},Timing={ActionDelay=0.1,CycleDelay=0.2,RequestTimeout=1,ReplicationTimeout=1}}
Config.BigBuyers={Enabled=false}
Config.Selling.ProtectRarities=false
Config.Selling.BulkSaleEvery=0
Config.Farming.AutoFarm=false
events={}
function emit(name,...)
    for _,entry in ipairs(events[name] or {}) do if entry.connected then entry.fn(...) end end
end
modules['Client/Network'].Fired=function(name)
    return {Connect=function(_,fn)
        local entry={fn=fn,connected=true}
        events[name]=events[name] or {}; table.insert(events[name],entry)
        return {Disconnect=function() entry.connected=false end}
    end}
end
workspace={GetServerTimeNow=function() return clock end}
environment={Config=Config}; getgenv=function() return environment end
'''

def setup(extra=''):
    lua=LuaRuntime(unpack_returned_tuples=True)
    lua.execute(HARNESS)
    lua.execute(extra)
    lua.execute("if Config.Crafting.MythicalFromBaseLevel==nil then Config.Crafting.MythicalFromBaseLevel=1 end")
    lua.globals().SOURCE=SOURCE
    lua.globals().LOADER=LOADER
    lua.execute("controller=assert(load(SOURCE,'main.luau'))()")
    return lua

def test(name, extra, assertions):
    lua=setup(extra)
    lua.execute(assertions)
    print('PASS',name)

test('reserve and all recipe tiers','',r'''
controller:Start(); tick(200)
assert(save.Inventory.Lootbox.a._am==23)
assert(#calls==4)
assert(calls[1].uid=='a' and calls[1].count==26)
assert(save.Inventory.Lootbox.new4._am==2)
controller:Stop(); tick(5)
local old=#calls; tick(30); assert(#calls==old)
''')
test('reserve across multiple stacks',"save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=3},b={id='MysteryStore Box 1',_am=153}}",r'''
controller:Start(); tick(200)
assert(save.Inventory.Lootbox.a._am+save.Inventory.Lootbox.b._am==21)
assert(calls[1].uid=='b' and calls[1].count==27)
''')
test('fresh UID after every batch','renameUid=true; Config.Crafting={MaxPerRequest=2,MaxRequestsPerCycle=3}',r'''
controller:Start(); tick(150)
assert(calls[1].uid=='a' and calls[2].uid=='ax' and calls[3].uid=='axx')
''')
test('locked boxes never spent',"save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=153,_lk=true}}",r'''
controller:Start(); tick(200)
assert(#calls==0 and save.Inventory.Lootbox.a._am==153)
''')
test('15 Basic with reserve20 reports why no craft',"save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=15},b={id='MysteryStore Box 2',_am=3}}",r'''
controller:Start(); tick(80)
assert(#calls==0)
assert(controller.Stats.CraftReason:find('Basic 15',1,true))
assert(controller.Stats.CraftReason:find('20',1,true))
''')
test('machine menus close after approaching',r'''
modules['Client/Network'].Fire=function() openTab='MysteryStoreCombineMachine' end
''',r'''
controller:Start(); tick(80)
assert(menuCloses>0 and openTab==nil)
assert(controller.Stats.CraftedBoxes>0)
''')
test('timeout stops without retry','requestDelay=100',r'''
controller:Start(); tick(100)
assert(not controller.Enabled and controller.Pending)
assert(#calls==1 and not controller:Start())
''')
test('stop with in-flight request','requestDelay=2; Config.Timing.RequestTimeout=10',r'''
controller:Start()
assert(untilTrue(function() return #calls==1 end,100))
controller:Stop(); tick(2)
assert(not controller:Start())
tick(100)
assert(#calls==1 and not controller.Pending)
''')
test('upgrade order and max-base stop',"Config.Progression={Enabled=true,MaxBaseLevel=2}; Config.Crafting={Enabled=false}",r'''
controller:Start(); tick(300)
assert(baseLevel==2 and not controller.Enabled)
assert(#calls==6)
assert(calls[1].uid=='MysteryStoreCoinYield')
assert(calls[5].uid=='MysteryStoreCustomerFlow')
assert(calls[6].command=='GL_Ascend')
''')
test('missing replication confirmation stops','modules["Client/Network"].Invoke=function() calls[#calls+1]={}; return true end',r'''
controller:Start(); tick(150)
assert(#calls==1 and not controller.Enabled)
''')
test('absent saved level is base1, then buys level2',"baseLevel=nil; Config.Progression={Enabled=true,MaxBaseLevel=2}; Config.Crafting={Enabled=false}",r'''
controller:Start(); tick(300)
assert(baseLevel==2 and #calls==6 and not controller.Enabled)
assert(calls[6].command=='GL_Ascend')
''')
test('walking speed is applied and restored on stop',r'''
Config.Movement={Mode='MoveTo',WalkSpeed=48}
humanoid.Parent=character
Vector2={new=function() return {Magnitude=0} end}
local pos=setmetatable({}, {__sub=function() return {X=0,Y=0,Z=0} end})
character.FindFirstChild=function() return {Position=pos} end
''',r'''
controller:Start()
assert(untilTrue(function() return humanoid.WalkSpeed==48 end,100))
controller:Stop(); tick(5)
assert(humanoid.WalkSpeed==16)
''')
test('teleport arrives with no travel delay',r'''
character.PivotTo=function() teleportedAt=clock end
modules['Client/Network'].Fire=function() approachedAt=clock end
''',r'''
controller:Start()
assert(untilTrue(function() return approachedAt~=nil end,100))
assert(teleportedAt==approachedAt and humanoid.WalkSpeed==16)
''')
test('craft confirmation tolerates new loot refilling input',r'''
Config.Crafting={MaxRequestsPerCycle=1}
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(...)
    local response=invoke(...)
    save.Inventory.Lootbox.a._am=save.Inventory.Lootbox.a._am+200
    return response
end
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.CraftedBoxes>0 end,100))
assert(controller.Stats.LastCraft.State=='Confirmed')
assert(controller.Stats.LastCraft.SourceSpent<0)
controller:Stop()
''')
test('uncertain craft blocks duplicates and later reconciles',r'''
modules['Client/Network'].Invoke=function() calls[#calls+1]={}; return true end
''',r'''
controller:Start(); tick(100)
assert(not controller.Enabled and controller.UnresolvedCraft and #calls==1)
assert(not controller:Start() and #calls==1)
local op=controller.Stats.LastCraft
assert(op.State=='Uncertain')
local report=controller:GetReport()
assert(report:find('SourceBefore: 153',1,true) and report:find('OutputRequested: 26',1,true))
save.Inventory.Lootbox.b._am=save.Inventory.Lootbox.b._am+op.OutputRequested
save.Inventory.Lootbox.a._am=save.Inventory.Lootbox.a._am-op.OutputRequested*op.Ratio
assert(controller:RecheckCraft())
assert(not controller.UnresolvedCraft and #calls==1 and op.State=='Confirmed')
''')

FARM_SETUP=r'''
Config.Farming={Enabled=true,Duration=1,ScanInterval=0.2,TargetMode="All",AttackInterval=0.125}
Config.Crafting={Enabled=false}
local vecmt={__sub=function(a,b) return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z,Magnitude=0} end}
local position=setmetatable({X=0,Y=0,Z=0},vecmt)
local targetPart={Position=position}
local target={Parent=true}
function target:IsA() return false end
function target:FindFirstChildWhichIsA() return targetPart end
function target:GetAttribute(key) if key=='BreakableUID' then return 'target' end end
local targetRecord={uid='target',health=100,modifier={Owner='Tester'}}
modules['Client/BreakableFrontend'].Get=function(uid) if uid=='target' then return targetRecord end end
modules['Client/BreakableCmds'].AllByInstanceAndClass=function() return {target=target} end
local damageCallback
modules['Client/BreakableCmds'].DamageDealt={Connect=function(_,callback)
    damageCallback=callback; return {Disconnect=function() end}
end}
modules['Client/Network'].UnreliableFire=function(name,uid)
    assert(name=='Breakables_PlayerDealDamage' and uid=='target')
    calls[#calls+1]={command=name,uid=uid}
    damageCallback(targetRecord,90,10,false,player)
end
modules['Client/MysteryStoreCmds'].Feature=function()
    return {Plot=function() return plot end,ZoneLanding=function() return CFrame.new() end}
end
local zone={Size={X=50,Y=1,Z=50},CFrame={PointToObjectSpace=function(_,p) return p end}}
function zone:IsA() return true end
local zones={GetDescendants=function() return {zone} end}
local area={FindFirstChild=function() return zones end}
local find=plotModel.FindFirstChild
function plotModel:FindFirstChild(name) if name=='BreakArea' then return area end return find(self,name) end
character.FindFirstChild=function() return {Position=position} end
workspace={FindFirstChild=function() return nil end,GetServerTimeNow=function() return clock end}
'''
test('direct farm attacks and confirmed damage counters',FARM_SETUP,r'''
controller:Start(); tick(80)
assert(controller.Stats.Targets==1)
assert(controller.Stats.AttackAttempts>0)
assert(controller.Stats.AttackAttempts==controller.Stats.DamageConfirmations)
assert(#calls==controller.Stats.AttackAttempts)
controller:Stop(); tick(5)
local sent=#calls; tick(20); assert(#calls==sent)
''')
test('farm filters targets owned by another player',FARM_SETUP+r'''
modules['Client/BreakableFrontend'].Get=function() return {uid='target',health=100,modifier={Owner='SomeoneElse'}} end
''',r'''
controller:Start(); tick(80)
assert(controller.Stats.Targets==0 and controller.Stats.AttackAttempts==0 and #calls==0)
''')

FAIR_FARM=FARM_SETUP+r'''
Config.Timing.CycleDelay=60
Config.Farming.SpeedMultiplier=10; Config.Farming.MaxBurst=8
local second={Parent=true,IsA=target.IsA,FindFirstChildWhichIsA=target.FindFirstChildWhichIsA}
function second:GetAttribute(key) if key=='BreakableUID' then return 'other' end end
local secondRecord={uid='other',health=100,modifier={Owner='Tester'}}
local get=modules['Client/BreakableFrontend'].Get
modules['Client/BreakableFrontend'].Get=function(uid) if uid=='other' then return secondRecord end return get(uid) end
modules['Client/BreakableCmds'].AllByInstanceAndClass=function() return {target=target,other=second} end
modules['Client/Network'].UnreliableFire=function(name,uid)
    calls[#calls+1]={command=name,uid=uid}
    damageCallback(modules['Client/BreakableFrontend'].Get(uid),90,10,false,player)
end
'''
test('all-target scheduler is fair and stays within global80 per sec',FAIR_FARM,r'''
controller:Start(); tick(60)
assert(#calls>=75 and #calls<=81)
local a,b=0,0
for _,call in ipairs(calls) do if call.uid=='target' then a=a+1 else b=b+1 end end
assert(a>0 and b>0 and math.abs(a-b)<=1)
assert(controller.Stats.AttackAttempts==#calls)
''')
test('multiplier1 retains the original8 per sec budget',FAIR_FARM+r'''
Config.Farming.SpeedMultiplier=1
''',r'''
controller:Start(); tick(60)
assert(#calls>=7 and #calls<=9)
''')

test('base2 stops at Legendary and base3 allows Mythical',r'''
baseLevel=2; Config.Crafting.MythicalFromBaseLevel=3
''',r'''
controller:Start(); tick(200)
assert(not save.Inventory.Lootbox.new4)
assert(save.Inventory.Lootbox.d._am>=5)
baseLevel=3; tick(200)
assert(save.Inventory.Lootbox.new4._am>=1)
''')

POLICY=r'''
Config.Crafting.Enabled=false
Config.Crafting.MythicalFromBaseLevel=3
Config.Selling={Enabled=true,Duration=0,ProtectRarities=true,RecallHeldBoxes=true,RestoreLocksOnStop=true,BulkSaleEvery=0}
'''
test('sale policy preserves chain and opens Mythical from base3',POLICY,r'''
controller:Start(); tick(60)
assert(held['2'] and held['3'] and held['4'] and held['5'])
baseLevel=3; tick(60)
assert(held['2'] and held['3'] and held['4'] and held['5']==false)
for _,call in ipairs(calls) do assert(call.command~='BX_Hold' or call.uid~=1) end
controller:Stop(); tick(60)
assert(not controller.RestoringLocks and not controller.RestorationError)
for tier=2,5 do assert(not held[tostring(tier)]) end
''')
test('restoration respects original locks and independent changes',POLICY+r'''
held['2']=true; held['3']=false
''',r'''
controller:Start(); tick(50)
held['3']=false
controller:Stop(); tick(50)
assert(held['2']==true and held['3']==false and not held['4'] and not held['5'])
''')
test('protected boxes already on shelf are recalled, Basic stays',POLICY+r'''
booth={['1']={Id='MysteryStore Box 1',Uid='basic'},['2']={Id='MysteryStore Box 3',Uid='epic'},['3']={Id='MysteryStore Box 5',Uid='mythic'}}
''',r'''
controller:Start(); tick(100)
assert(booth['1'] and not booth['2'] and not booth['3'])
assert(save.Inventory.Lootbox.recalled2 and save.Inventory.Lootbox.recalled3)
''')
test('stop waits for in-flight hold before restoring it',POLICY+r'''
requestDelay=0.5
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Pending and #calls==1 end,50))
assert(#calls==1); controller:Stop()
assert(not controller:Start())
tick(100)
assert(#calls==2 and calls[1].count==true and calls[2].count==false)
assert(not held['2'] and not controller.RestoringLocks and not controller.RestorationError)
''')
test('old session locks never written into a new instance',POLICY,r'''
controller:Start(); tick(50)
local previous=#calls
instance={GetSavedValue=function() return {} end}
controller:Stop(); tick(30)
assert(#calls==previous and not controller.RestorationError and not controller.RestoringLocks)
''')

BUYERS=POLICY+r'''
baseLevel=3; Config.BigBuyers={Enabled=true,ArrivalGrace=25,RetrySeconds=5,MaxWait=10}
function notice(kind,id,basket,extra)
    local payload={Kind=kind,Id=id,Basket=basket,Ends=clock+30}
    for k,v in pairs(extra or {}) do payload[k]=v end
    emit('Instancing_FireCustomFromServer','MysteryStore','MST_Order',payload)
end
'''
test('buyer notices are passive while disabled and listeners disconnect',BUYERS,r'''
notice('Post',10,{2,2,3})
assert(#calls==0 and controller.Stats.BuyerStatus:find('Обнаружен',1,true))
local before=controller.Stats.BuyerStatus
controller:Destroy()
notice('Post',11,{5})
assert(#calls==0 and controller.Stats.BuyerStatus==before)
''')
test('specific basket is crafted minimally and only own claim confirms',BUYERS+r'''
Config.Crafting.Enabled=true
save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=55}}
''',r'''
notice('Post',9,{2,2,3})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,200),controller.Status)
local merge={}
for _,call in ipairs(calls) do if call.command=='BX_Merge' then merge[#merge+1]=call end end
assert(#merge==2 and merge[1].count==7 and merge[2].count==1)
assert(save.Inventory.Lootbox.a._am==20 and save.Inventory.Lootbox.new1._am==2 and save.Inventory.Lootbox.new2._am==1)
assert(held['2']==false and held['3']==false and held['4']==true and held['5']==true)
notice('Claim',9,nil,{Owner=99}); tick(3)
assert(not controller.Stats.PrioritySales)
notice('Claim',9,nil,{Owner=1}); notice('Claim',9,nil,{Owner=1})
assert(controller.Stats.PrioritySales==1)
assert(untilTrue(function() return held['2'] and held['3'] and held['5']==false end,50))
controller:Stop(); tick(40)
''')
test('Mythical buyer below base3 is deferred and not offered',BUYERS+r'''
baseLevel=2; save.Inventory.Lootbox={m={id='MysteryStore Box 5',_am=1}}
''',r'''
notice('Post',2,{5}); controller:Start(); tick(80)
assert(held['5']==true and not controller.Stats.PrioritySales)
assert(controller.Stats.BuyerStatus:find('отложен',1,true))
for _,call in ipairs(calls) do assert(call.command~='BX_Merge' and not(call.command=='BX_Hold' and call.uid==5 and call.count==false)) end
''')
test('end and missing stock never count as a sale',BUYERS+r'''
save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=20}}
''',r'''
notice('Post',4,{4}); controller:Start(); tick(60)
assert(not controller.Stats.PrioritySales)
assert(controller.Stats.BuyerStatus:find('не хватает',1,true))
notice('End',4); tick(40)
assert(not controller.Stats.PrioritySales)
''')
test('foreign customer ignored and own sold event confirms once',BUYERS,r'''
emit('Instancing_FireCustomFromServer','MysteryStore','MST_Customer',{Kind='Spawn',Id='foreign',Base=99,Tier=5,Want=2})
assert(not controller.Stats.BuyerStatus:find('Обнаружен',1,true))
emit('Instancing_FireCustomFromServer','MysteryStore','MST_Rare',{Kind='Announce',Id='vip',Base=70,Boxes={2},ArriveAt=clock+1})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,150))
emit('Instancing_FireCustomFromServer','MysteryStore','MST_Customer',{Kind='Leave',Id='vip',Base=99,Sold=true})
assert(not controller.Stats.PrioritySales)
emit('Instancing_FireCustomFromServer','MysteryStore','MST_Customer',{Kind='Leave',Id='vip',Base=70,Sold=true})
assert(controller.Stats.PrioritySales==1)
''')
test('buyer expiry is not a sale and returns normal policy',BUYERS,r'''
notice('Post',5,{2}, {Ends=clock+3}); controller:Start(); tick(90)
assert(not controller.Stats.PrioritySales and held['2']==true and held['5']==false)
''')
test('notice interrupts long farm at next safe boundary',FARM_SETUP+BUYERS+r'''
Config.Farming.Duration=60; Config.Crafting.Enabled=false
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.AttackAttempts>0 end,80))
notice('Post',8,{2})
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,80),controller.Status)
local attempts=controller.Stats.AttackAttempts
tick(10); assert(controller.Stats.AttackAttempts==attempts)
notice('Claim',8,nil,{Owner=1})
assert(controller.Stats.PrioritySales==1)
''')

test('new160/sec scheduler stays fair with bounded bursts',FAIR_FARM+r'''
Config.Farming.SpeedMultiplier=20; Config.Farming.MaxBurst=16
''',r'''
controller:Start(); tick(60)
assert(#calls>=150 and #calls<=161,#calls)
local a,b=0,0
for _,call in ipairs(calls) do if call.uid=='target' then a=a+1 else b=b+1 end end
assert(math.abs(a-b)<=1 and a>0 and b>0)
controller:Stop(); local sent=#calls; tick(10); assert(#calls==sent)
''')
test('dead targets stop consuming the all-target attack budget',FAIR_FARM+r'''
Config.Farming.SpeedMultiplier=20; Config.Farming.MaxBurst=16
Config.Farming.Duration=2; Config.Farming.ScanInterval=30
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.AttackAttempts>0 end,80))
tick(5); modules['Client/BreakableFrontend'].Get('target').health=0
local before=#calls
tick(20)
assert(#calls-before>=150 and #calls-before<=161,#calls-before)
for i=before+1,#calls do assert(calls[i].uid=='other') end
''')

BULK=POLICY+r'''
Config.Selling.BulkSaleEvery=4; Config.Selling.Duration=0.6
Config.Crafting.Enabled=true; baseLevel=2
save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=20}, b={id='MysteryStore Box 2',_am=2},c={id='MysteryStore Box 3',_am=2},d={id='MysteryStore Box 4',_am=2}}
'''
test('fourth sale keeps craft stock, opens all intermediate tiers then restores',BULK,r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.SaleCycles==3 end,250))
save.Inventory.Lootbox.b._am=7; save.Inventory.Lootbox.c._am=7; save.Inventory.Lootbox.d._am=7
assert(untilTrue(function() return controller.Stats.BulkSaleCycles==1 end,150),controller.Status)
assert(controller.Stats.SaleCycles==4 and not held['2'] and not held['3'] and not held['4'] and held['5'])
for _,call in ipairs(calls) do assert(call.command~='BX_Merge') end
assert(untilTrue(function() return held['2'] and held['3'] and held['4'] end,60))
controller:Stop(); tick(40)
''')
test('bulk visit frequency3 works and Mythical gate still applies',BULK+r'''
Config.Selling.BulkSaleEvery=3
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.BulkSaleCycles==1 end,250))
assert(controller.Stats.SaleCycles==3 and held['5'])
''')
test('disabled periodic selling never opens intermediate tiers',BULK+r'''
Config.Selling.BulkSaleEvery=0
''',r'''
controller:Start()
assert(untilTrue(function() return (controller.Stats.SaleCycles or 0)>=5 end,250))
assert(not controller.Stats.BulkSaleCycles)
for _,call in ipairs(calls) do assert(not(call.command=='BX_Hold' and call.uid<5 and call.count==false)) end
''')

CUSTOMER=BUYERS+r'''
Config.BigBuyers.WaitForCustomer=true
function npc(kind,id,extra)
    local data={Kind=kind,Id=id,Base=70}
    for k,v in pairs(extra or {}) do data[k]=v end
    emit('Instancing_FireCustomFromServer','MysteryStore','MST_Customer',data)
end
'''
test('Big Spender requested tier stays held until own Wait signal',CUSTOMER,r'''
npc('Spawn','spender',{Tier=4,Want=3})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Ждём покупателя',1,true) end,100),controller.Status)
assert(held['2'] and held['3'] and held['4'])
npc('Wait','spender',{Base=99,Until=clock+10}); tick(3)
assert(held['3'])
npc('Wait','spender',{Until=clock+10})
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,80))
assert(held['2'] and held['3']==false and held['4'] and held['5'])
npc('Leave','other',{Sold=true}); assert(not controller.Stats.PrioritySales)
npc('Leave','spender',{Sold=true}); assert(controller.Stats.PrioritySales==1)
assert(untilTrue(function() return held['3']==true and held['5']==false end,60))
''')
test('game WantRung resolves bubble when explicit Want is absent',CUSTOMER+r'''
modules['Util/MysteryStoreSchedule']={WantRung=function(tier) assert(tier==4); return 4 end}
''',r'''
npc('Spawn','fallback',{Tier=4,WaitUntil=clock+20})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,120),controller.Status)
assert(held['2'] and held['3'] and not held['4'] and held['5'])
npc('Leave','fallback',{Sold=true}); assert(controller.Stats.PrioritySales==1)
''')
test('leaving or cleared customer does not open stock while waiting',CUSTOMER,r'''
npc('Spawn','gone',{Tier=4,Want=3}); controller:Start()
assert(untilTrue(function() return controller.Status:find('Ждём покупателя',1,true) end,100))
npc('Clear',nil); tick(10)
assert(not controller.Stats.PrioritySales and held['3'])
for _,call in ipairs(calls) do assert(not(call.command=='BX_Hold' and call.uid==3 and call.count==false)) end
''')
test('customer queued again relocks stock without claiming a sale',CUSTOMER,r'''
npc('Spawn','queued',{Tier=4,Want=3,WaitUntil=clock+20}); controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100))
npc('Queue','queued',{Index=2})
assert(untilTrue(function() return held['3']==true and held['5']==false end,60))
assert(not controller.Stats.PrioritySales)
''')
test('unknown requested tier is not guessed',CUSTOMER,r'''
npc('Spawn','unknown',{Tier=4}); controller:Start(); tick(50)
assert(controller.Stats.BuyerStatus:find('нет распознанного',1,true))
assert(held['2'] and held['3'] and held['4'])
''')

test('periodic sale prepares missing Rare Epic Legendary without spending the basket',BULK+r'''
Config.Selling.BulkSaleEvery=1
save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=175}}
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.BulkSaleCycles==1 end,200),controller.Status)
assert(save.Inventory.Lootbox.a._am==20)
assert(save.Inventory.Lootbox.new1._am==1 and save.Inventory.Lootbox.new2._am==1 and save.Inventory.Lootbox.new3._am==1)
assert(not held['2'] and not held['3'] and not held['4'] and held['5'])
assert(not save.Inventory.Lootbox.new4)
''')

BUSY=POLICY+r'''
booth={['2']={Id='MysteryStore Box 3',Uid='busy'}}
Config.Selling.Duration=0.2; Config.Selling.BulkSaleEvery=4
local originalInvoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,uid,count)
    if command=='BX_Recall' and booth[tostring(uid)] and booth[tostring(uid)].Uid=='busy' then
        calls[#calls+1]={command=command,uid=uid,count=count,at=clock}
        return false,'A customer is buying that box!'
    end
    return originalInvoke(name,id,command,uid,count)
end
'''
test('busy shelf recall never stops controller or blocks fourth sale',BUSY,r'''
controller:Start()
assert(untilTrue(function() return (controller.Stats.BulkSaleCycles or 0)>=1 end,250),controller.Status)
assert(controller.Enabled and controller.Stats.DeferredRecalls>=1 and not controller.LastAutomaticStop)
local previous
for _,call in ipairs(calls) do if call.command=='BX_Recall' then
    if previous then assert(call.at-previous>=Config.Selling.RecallRetrySeconds-0.01) end
    previous=call.at
end end
''')
test('changed shelf UID bypasses old busy cooldown',BUSY,r'''
controller:Start()
assert(untilTrue(function() return (controller.Stats.DeferredRecalls or 0)==1 end,70))
booth['2']={Id='MysteryStore Box 3',Uid='new-free'}
assert(untilTrue(function() return booth['2']==nil end,60))
assert(controller.Enabled and save.Inventory.Lootbox.recalled2)
''')
test('unexpected recall denial remains a real error',POLICY+r'''
booth={['2']={Id='MysteryStore Box 3',Uid='denied'}}
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,...)
    if command=='BX_Recall' then return false,'Unknown contract error' end
    return invoke(name,id,command,...)
end
''',r'''
controller:Start(); tick(200)
assert(not controller.Enabled and controller.LastAutomaticStop.Reason:find('Unknown contract error',1,true))
''')
test('automatic stop reason survives later manual start and stop','',r'''
controller:Stop('diagnostic-original','Automatic')
controller:Start(); controller:Stop('Остановлено','Manual'); tick(4)
assert(controller.LastStop.Source=='Manual')
assert(controller.LastAutomaticStop.Reason=='diagnostic-original')
assert(controller:GetReport():find('diagnostic-original',1,true))
''')
test('available Big Spender request unlocks without Wait, craft, or recalling requested box',CUSTOMER+r'''
Config.BigBuyers.WaitForCustomer=false; held['4']=true
booth={['1']={Id='MysteryStore Box 4',Uid='requested'}}
''',r'''
npc('Spawn','immediate',{Tier=4,Want=4})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,60),controller.Status)
assert(not held['4'] and booth['1'])
for _,call in ipairs(calls) do assert(call.command~='BX_Merge' and call.command~='BX_Recall') end
npc('Leave','immediate',{Sold=true}); assert(controller.Stats.PrioritySales==1)
''')
test('dictionary notification basket is recognized',BUYERS,r'''
notice('Post',33,{a=2,b=3})
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,80),controller.Status)
assert(not held['2'] and not held['3'])
''')
test('polling discovers an NPC that arrived before the script',CUSTOMER+r'''
Config.BigBuyers.WaitForCustomer=false
local feature=modules['Client/MysteryStoreCmds'].Feature
modules['Client/MysteryStoreCmds'].Feature=function(name)
    if name=='Customers' then return {
        Ids=function() return {'existing'} end,
        Get=function() return {Id='existing',Base=70,Tier=4,Want=4} end,
    } end
    return feature(name)
end
modules['Util/MysteryStoreSchedule']={WantRung=function() return 4 end}
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100),controller.Status)
assert(controller.Stats.CustomerPolling=='active' and not held['4'])
''')
test('polling while disabled sends no requests and later stock interrupts farm',FARM_SETUP+BUYERS+r'''
Config.Farming.Duration=60; Config.BigBuyers.WaitForCustomer=false
local feature=modules['Client/MysteryStoreCmds'].Feature
local present=false
showCustomer=function() present=true end
modules['Client/MysteryStoreCmds'].Feature=function(name)
    if name=='Customers' then return {
        Ids=function() return present and {'new'} or {} end,
        Get=function() return {Id='new',Base=70,Tier=4,Want=4} end,
    } end
    return feature(name)
end
modules['Util/MysteryStoreSchedule']={WantRung=function() return 4 end}
''',r'''
tick(15); assert(#calls==0)
controller:Start()
assert(untilTrue(function() return controller.Stats.AttackAttempts>0 end,100))
showCustomer()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100),controller.Status)
assert(not held['4'])
''')

UI_SETUP=r'''
Config.UI={Enabled=true}; nodes={}
Color3={new=function(r,g,b) return {R=r,G=g,B=b} end,fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255} end}
Vector2={new=function(x,y) return {X=x,Y=y} end}
UDim2={new=function(xs,xo,ys,yo) return {X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}} end}
UDim2.fromScale=function(x,y) return UDim2.new(x,0,y,0) end
UDim2.fromOffset=function(x,y) return UDim2.new(0,x,0,y) end
Enum={Font={GothamBold='GothamBold'},ZIndexBehavior={Sibling='Sibling'}}
function signal()
    local entries={}
    return {Connect=function(_,fn)
        local entry={fn=fn,active=true}; entries[#entries+1]=entry
        return {Disconnect=function() entry.active=false end}
    end,Fire=function() for _,entry in ipairs(entries) do if entry.active then entry.fn() end end end}
end
Instance={new=function(class)
    local item={ClassName=class,Activated=signal()}
    function item:Destroy() self.Destroyed=true end
    nodes[#nodes+1]=item; return item
end}
function findUI(name) for _,node in ipairs(nodes) do if node.Name==name then return node end end end
player.WaitForChild=function() return {} end
local savePlot=plot.Save
plot.Save=function(self,key) if key=='Stats' then return {Sales=135} end return savePlot(self,key) end
gems=1000
modules['Client/CurrencyCmds'].Get=function(id) if id=='Diamonds' then return gems else return 110430000 end end
'''
test('reference dashboard opens immediately and hiding preserves controls',UI_SETUP,r'''
assert(findUI('Dashboard').Visible and findUI('Dashboard').Size.X.Scale==1)
assert(findUI('Dashboard').BackgroundColor3.R==9/255)
assert(findUI('Credit').Text=='Made By Renuwar')
assert(findUI('Timer').Text=='00:00:00' and findUI('Progress').Text=='Level: 1 | Sales: 135')
assert(findUI('Wallet').Text:find('Coins: 110.43M',1,true))
assert(findUI('Version').Text:find('v0.1.9',1,true) and #calls==0)
findUI('HideGUI').Activated:Fire()
assert(not findUI('Dashboard').Visible and findUI('HideGUI').Text=='Show GUI')
assert(findUI('StartStop').Parent~=findUI('Dashboard'))
findUI('StartStop').Activated:Fire(); assert(controller.Enabled and findUI('StartStop').Text=='Stop')
findUI('StartStop').Activated:Fire(); assert(not controller.Enabled and findUI('StartStop').Text=='Start')
findUI('HideGUI').Activated:Fire(); assert(findUI('Dashboard').Visible)
''')
test('dashboard timer and net Gems/min use current game data',UI_SETUP,r'''
tick(20); gems=1600
local data=controller:GetDashboardData()
assert(math.abs(data.GemsPerMinute-36000)<0.001 and data.Gems==1600 and data.Sales==135)
tick(6)
assert(findUI('Timer').Text=='00:00:01' and findUI('Wallet').Text:find('Gems: 1.60K',1,true))
controller:Destroy(); tick(10)
assert(findUI('LocalScriptrbx').Destroyed)
''')

test('polled bubble image resolves actual requested tier instead of buyer tier',CUSTOMER+r'''
Config.BigBuyers.WaitForCustomer=false
local icon={Image='asset-epic',IsA=function(_,class) return class=='ImageLabel' end}
local bubble={Enabled=true,FindFirstChild=function(_,name) if name=='Box' then return icon end end}
local rig={FindFirstChild=function(_,name) if name=='MysteryStoreCustomerWant' then return bubble end end}
local feature=modules['Client/MysteryStoreCmds'].Feature
modules['Client/MysteryStoreCmds'].Feature=function(name)
    if name=='Customers' then return {
        Ids=function() return {'bubble'} end,
        Get=function() return {Id='bubble',Base=70,Tier=4,Rig=rig} end,
    } end
    return feature(name)
end
modules['Types/MysteryStore/Boxes']={Box=function(tier) return {Icon=tier==3 and 'asset-epic' or 'asset-other-'..tier} end}
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100),controller.Status)
assert(not held['3'] and held['4'])
''')
test('missing stock cooldown ends as soon as needed box becomes available',CUSTOMER+r'''
Config.BigBuyers.WaitForCustomer=false; Config.BigBuyers.RetrySeconds=60
save.Inventory.Lootbox={a={id='MysteryStore Box 1',_am=20}}
''',r'''
npc('Spawn','stock',{Tier=4,Want=4}); controller:Start()
assert(untilTrue(function() return controller.Stats.BuyerStatus:find('не хватает',1,true) end,100))
save.Inventory.Lootbox.d={id='MysteryStore Box 4',_am=1}
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,60),controller.Status)
assert(not held['4'])
''')
test('priority request interrupts an ordinary walking route without a failure',BUYERS+r'''
Config.Movement={Mode='MoveTo',WalkSpeed=32,Timeout=20}
Config.Progression={Enabled=true,MaxBaseLevel=5,UpgradeCap=1}
Vector2={new=function(x,y) return {Magnitude=100} end}
local cf=CFrame.new; CFrame.new=function(...) local v=cf(...); v.Position={X=100,Y=0,Z=0}; return v end
local position=setmetatable({X=0,Y=0,Z=0},{__sub=function(a,b) return {X=100,Y=0,Z=0} end})
character.FindFirstChild=function() return {Position=position} end
''',r'''
controller:Start(); tick(10)
notice('Post',88,{2}); controller.Config.Movement.Mode='Teleport'
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,80),controller.Status)
assert(controller.Enabled and not controller.LastAutomaticStop)
''')

test('new loader rejects a cached old main version','',r'''
game.HttpGet=function() return '-- LocalScriptrbx\nlocal VERSION = "0.1.3"\nreturn true' end
loadstring=load
local ok,why=pcall(assert(load(LOADER)))
assert(not ok and tostring(why):find('An old main.luau was returned',1,true))
''')
test('new loader accepts current and future compatible version markers','',r'''
loadstring=load
for _,version in ipairs({'0.1.9','0.1.10'}) do
    game.HttpGet=function(_,url)
        assert(url:find('v=0.1.9&t=',1,true))
        return '-- LocalScriptrbx\nlocal VERSION = "'..version..'"\nreturn "loaded"'
    end
    assert(assert(load(LOADER))()=='loaded')
end
''')
test('reload waits for old controller lock restoration','',r'''
environment.LocalScriptrbx={Destroy=function(self)
    self.RestoringLocks=true
    task.spawn(function() task.wait(0.2); self.RestoringLocks=false end)
end}
local result
task.spawn(function() result=assert(load(SOURCE))() end)
tick(20)
assert(result and result.Version=='0.1.9' and environment.LocalScriptrbx==result)
''')

UPGRADE_SETUP=r'''
Config.Crafting.Enabled=false
Config.Progression={Enabled=true,MaxBaseLevel=5,StopAtMaxLevel=false,UpgradeCap=4}
'''
test('upgrade cap explains why base4 with tier4 makes no more purchases',UPGRADE_SETUP+r'''
baseLevel=4
for _,name in ipairs({'CoinYield','BoxDrops','PadSpeed','BoothSlots','CustomerFlow'}) do tiers['MysteryStore'..name]=4 end
''',r'''
controller:Start(); tick(80)
assert((controller.Stats.UpgradePurchases or 0)==0)
assert(controller.Stats.UpgradeTracks.CoinYield.Current==4 and controller.Stats.UpgradeTracks.CoinYield.Goal==4)
assert(controller.Stats.UpgradeReason:find('лимит 4',1,true))
assert(controller:GetReport():find('Upgrade CoinYield: 4/4',1,true))
''')
test('base4 with cap6 buys two more levels of every track',UPGRADE_SETUP+r'''
baseLevel=4; Config.Progression.UpgradeCap=6
for _,name in ipairs({'CoinYield','BoxDrops','PadSpeed','BoothSlots','CustomerFlow'}) do tiers['MysteryStore'..name]=4 end
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.UpgradePurchases==10 end,250),controller.Stats.UpgradeReason)
for _,name in ipairs({'CoinYield','BoxDrops','PadSpeed','BoothSlots','CustomerFlow'}) do assert(tiers['MysteryStore'..name]==6) end
''')
test('already max base finishes final upgrades before stopping',UPGRADE_SETUP+r'''
baseLevel=5; Config.Progression.StopAtMaxLevel=true
''',r'''
controller:Start()
assert(untilTrue(function() return not controller.Enabled end,300),controller.Status)
assert(controller.Stats.UpgradePurchases==20 and #calls==20)
for _,call in ipairs(calls) do assert(call.command=='Upgrade') end
assert(controller.LastAutomaticStop.Reason:find('цели апгрейдов выполнены',1,true))
''')
test('max base waits for money and later completes upgrades',UPGRADE_SETUP+r'''
baseLevel=5; Config.Progression.StopAtMaxLevel=true
wallet=0; modules['Client/CurrencyCmds'].Get=function() return wallet end
''',r'''
controller:Start(); tick(50)
assert(controller.Enabled and #calls==0 and controller.Stats.UpgradeReason:find('Не хватает монет',1,true))
wallet=100000
assert(untilTrue(function() return not controller.Enabled end,300))
assert(controller.Stats.UpgradePurchases==20)
''')
test('expensive first upgrade does not block cheaper tracks in the same round',UPGRADE_SETUP+r'''
Config.Progression.MaxBaseLevel=2
wallet=10
modules['Client/CurrencyCmds'].Get=function() return wallet end
modules['Types/MysteryStore/Upgrades'].Price=function(track) return track=='CoinYield' and 100 or 1 end
local purchase=modules['Client/EventUpgradeCmds'].Purchase
modules['Client/EventUpgradeCmds'].Purchase=function(id)
    wallet=wallet-(id=='MysteryStoreCoinYield' and 100 or 1)
    return purchase(id)
end
''',r'''
controller:Start(); tick(80)
assert(controller.Stats.UpgradePurchases==4 and not tiers.MysteryStoreCoinYield)
assert(tiers.MysteryStoreBoxDrops==1 and tiers.MysteryStoreCustomerFlow==1)
assert(controller.Stats.UpgradeTracks.CoinYield.Cost==100 and controller.Stats.UpgradeReason:find('Не хватает монет',1,true))
wallet=100
assert(untilTrue(function() return controller.Stats.UpgradePurchases==5 end,80))
assert(controller.Stats.UpgradePurchases==5)
''')
test('rejected upgrade is reported while other same-round tracks are bought',UPGRADE_SETUP+r'''
Config.Progression.MaxBaseLevel=2
local purchase=modules['Client/EventUpgradeCmds'].Purchase
modules['Client/EventUpgradeCmds'].Purchase=function(id)
    if id=='MysteryStoreCoinYield' then return false,'test purchase rejected' end
    return purchase(id)
end
''',r'''
controller:Start(); tick(100)
assert(controller.Enabled and controller.Stats.UpgradePurchases==4)
assert(controller.Stats.UpgradeReason:find('test purchase rejected',1,true))
assert(tiers.MysteryStoreBoxDrops==1 and tiers.MysteryStoreCustomerFlow==1)
''')
test('final upgrades can be explicitly disabled',UPGRADE_SETUP+r'''
baseLevel=5; Config.Progression.StopAtMaxLevel=true; Config.Progression.UpgradeAtMaxLevel=false
''',r'''
controller:Start(); tick(30)
assert(not controller.Enabled and #calls==0)
assert(controller.Stats.UpgradeReason:find('отключены',1,true))
''')

BAD_SALE=POLICY+r'''
Config.Selling.BulkSaleEvery=1
local find=plotModel.FindFirstChild
plotModel.FindFirstChild=function(self,name) if name=='StockPad' then return nil end return find(self,name) end
'''
test('bulk sale movement setup error still relocks every protected tier',BAD_SALE,r'''
controller:Start()
assert(untilTrue(function() return (controller.Stats.RelockCount or 0)>=1 end,100),controller.Status)
assert(controller.Enabled and held['2'] and held['3'] and held['4'])
assert(controller.Stats.RelockCount>=1 and controller.Stats.SaleMode=='Accumulation')
assert(controller:GetReport():find('Relock pending: false',1,true))
''')
test('buyer movement setup error relocks requested tier immediately',CUSTOMER+BAD_SALE+r'''
Config.BigBuyers.WaitForCustomer=false
''',r'''
npc('Spawn','failed-sale',{Tier=4,Want=3}); controller:Start()
assert(untilTrue(function() return (controller.Stats.RelockCount or 0)>=1 end,100),controller.Status)
assert(controller.Enabled and held['2'] and held['3'] and held['4'])
assert(controller.Stats.RelockCount>=1)
''')
test('failed relock is retried and diagnostics retain interrupted sale',POLICY+r'''
Config.Selling.BulkSaleEvery=1; opened=false; failed=false
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,tier,value)
    if command=='BX_Hold' and tier==3 and value==false then opened=true end
    if command=='BX_Hold' and tier==3 and value==true and opened and not failed then
        failed=true; return false,'test relock refusal'
    end
    return invoke(name,id,command,tier,value)
end
''',r'''
controller:Start()
assert(untilTrue(function() return failed and (controller.Stats.RelockCount or 0)>=1 end,150),controller.Status)
assert(controller.Enabled and held['2'] and held['3'] and held['4'])
assert(controller.Stats.LastSaleError:find('test relock refusal',1,true))
''')
test('stop intentionally restores original flags instead of pretending accumulation stays active',POLICY,r'''
controller:Start(); tick(50)
assert(held['2'] and held['3'] and held['4'])
controller:Stop(); tick(60)
assert(not held['2'] and not held['3'] and not held['4'])
assert(controller:GetReport():find('Stopped / original settings',1,true))
''')

test('buyer interrupt during bulk walking closes all tiers before requested sale',BUYERS+r'''
Config.BigBuyers.WaitForCustomer=false
Config.Selling.BulkSaleEvery=1
Config.Movement={Mode='MoveTo',WalkSpeed=32,Timeout=20}
Vector2={new=function(x,y) return {Magnitude=100} end}
local position=setmetatable({X=0,Y=0,Z=0},{__sub=function() return {X=100,Y=0,Z=0} end})
character.FindFirstChild=function() return {Position=position} end
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Status:find('Периодическая продажа',1,true) end,100),controller.Status)
notice('Post',99,{2}); controller.Config.Movement.Mode='Teleport'
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100),controller.Status)
assert((controller.Stats.RelockCount or 0)>=1 and not held['2'] and held['3'] and held['4'])
assert(controller.Enabled and not controller.LastAutomaticStop)
''')

RECALL_UNCERTAIN=POLICY+r'''
Config.Selling.Duration=0.1; Config.Selling.RecallConfirmationTimeout=0.2
booth={['3']={Id='MysteryStore Box 3',Uid='uncertain'}}
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,slot,value)
    if command=='BX_Recall' then
        calls[#calls+1]={command=command,uid=slot}; return true
    end
    return invoke(name,id,command,slot,value)
end
'''
test('accepted recall with unchanged slot is tracked without stopping or replaying',RECALL_UNCERTAIN,r'''
controller:Start(); tick(200)
local sent=0; for _,call in ipairs(calls) do if call.command=='BX_Recall' then sent=sent+1 end end
assert(controller.Enabled and sent==1 and not controller.LastAutomaticStop)
assert(controller.Stats.LastRecall.State=='Uncertain' and controller.Stats.UncertainRecalls==1)
assert((controller.Stats.SaleCycles or 0)>1 and controller:GetReport():find('Recall: state=Uncertain slot=3',1,true))
''')
test('a different box is not blocked by an older uncertain recall',RECALL_UNCERTAIN,r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.LastRecall and controller.Stats.LastRecall.State=='Uncertain' end,80))
booth['3']={Id='MysteryStore Box 3',Uid='different'}
assert(untilTrue(function() return controller.Stats.LastRecall.Uid=='different' end,80))
assert(controller.Enabled)
''')
test('inventory gain can confirm recall even when the slot UID stays the same',RECALL_UNCERTAIN+r'''
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,slot,value)
    local reply=invoke(name,id,command,slot,value)
    if command=='BX_Recall' then save.Inventory.Lootbox.uncertain={id='MysteryStore Box 3',_am=1} end
    return reply
end
Config.Timing.CycleDelay=60
''',r'''
controller:Start()
assert(untilTrue(function() return controller.Stats.LastRecall and controller.Stats.LastRecall.State=='Confirmed' end,80))
assert(controller.Enabled and controller.Stats.LastRecall.UidNow==1 and booth['3'])
''')
test('recall leaves the stocking pad before invoking the server',POLICY+r'''
onPad=true; walkedOff=false
booth={['3']={Id='MysteryStore Box 3',Uid='stocking'}}
local feature=modules['Client/MysteryStoreCmds'].Feature
modules['Client/MysteryStoreCmds'].Feature=function(name)
    if name=='Pad' then return {OnPad=function() return onPad end} end
    local value=feature(name); value.ZoneLanding=function() return CFrame.new() end; return value
end
character.PivotTo=function() onPad=false; walkedOff=true end
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,...)
    if command=='BX_Recall' then assert(walkedOff and not onPad) end
    return invoke(name,id,command,...)
end
''',r'''
controller:Start()
assert(untilTrue(function() return not booth['3'] end,100))
assert(controller.Enabled and walkedOff)
''')
test('remaining on StockPad defers recall rather than reissuing it',POLICY+r'''
booth={['3']={Id='MysteryStore Box 3',Uid='stocking'}}
local feature=modules['Client/MysteryStoreCmds'].Feature
modules['Client/MysteryStoreCmds'].Feature=function(name)
    if name=='Pad' then return {OnPad=function() return true end} end
    local value=feature(name); value.ZoneLanding=function() return CFrame.new() end; return value
end
''',r'''
controller:Start(); tick(70)
assert(controller.Enabled and controller.Stats.RecallExitReason)
for _,call in ipairs(calls) do assert(call.command~='BX_Recall') end
''')

NATIVE_FARM=FARM_SETUP+r'''
Config.Farming.AutoFarm=true; Config.Timing.CycleDelay=60
afEnabled=false; afCalls={}; afAllowed=true
farmPosition=setmetatable({X=0,Y=0,Z=0}, {__sub=function(a,b) return {X=0,Y=0,Z=0,Magnitude=0} end})
character.FindFirstChild=function() return {Position=farmPosition} end
modules['Client/AutoFarmCmds']={
    IsEnabled=function() return afEnabled end,
    Enable=function()
        afCalls[#afCalls+1]={action='enable',x=farmPosition.X,at=clock}
        if afLatency then task.wait(afLatency) end
        if afAllowed then afEnabled=true end
    end,
    Disable=function()
        afCalls[#afCalls+1]={action='disable',x=farmPosition.X,at=clock}
        if afLatency then task.wait(afLatency) end
        afEnabled=false
    end,
}
'''
test('native Auto Farm enables once inside zone and remains on after farm completion',NATIVE_FARM,r'''
controller:Start(); tick(80)
assert(#afCalls==1 and afCalls[1].action=='enable' and afCalls[1].x==0)
assert(afEnabled and controller.Enabled and controller.Stats.AutoFarmStatus=='On / persistent pet farm')
''')
test('already enabled native Auto Farm is not redundantly enabled',NATIVE_FARM+r'''
afEnabled=true
''',r'''
controller:Start(); tick(80)
assert(#afCalls==0 and afEnabled)
''')
test('native Auto Farm does not enable outside the farm zone',NATIVE_FARM+r'''
farmPosition.X=100
''',r'''
controller:Start(); tick(80)
assert(#afCalls==0 and not afEnabled and controller.Enabled)
''')
test('leaving the farm zone keeps native Auto Farm on for pets',NATIVE_FARM+r'''
Config.Farming.Duration=10
''',r'''
controller:Start()
assert(untilTrue(function() return afEnabled end,80))
farmPosition.X=100
tick(20)
assert(afEnabled and #afCalls==1 and afCalls[1].action=='enable')
''')
test('native enable rejection is bounded and direct clicks continue',NATIVE_FARM+r'''
afAllowed=false; Config.Farming.Duration=2
''',r'''
controller:Start(); tick(80)
assert(#afCalls==1 and afCalls[1].action=='enable' and not afEnabled)
assert(controller.Enabled and controller.Stats.AttackAttempts>0)
''')
test('priority buyer leaves native Auto Farm running for pets',NATIVE_FARM+BUYERS+r'''
Config.Farming.Duration=60; Config.Farming.AutoFarm=true
''',r'''
controller:Start()
assert(untilTrue(function() return afEnabled end,100))
notice('Post',177,{2})
assert(untilTrue(function() return controller.Status:find('Приоритетная продажа',1,true) end,100),controller.Status)
assert(afEnabled and #afCalls==1 and afCalls[1].action=='enable')
''')
test('Stop during native enable keeps the completed enable without a second call',NATIVE_FARM+r'''
afLatency=0.5; Config.Timing.RequestTimeout=5
''',r'''
controller:Start()
assert(untilTrue(function() return #afCalls==1 end,80))
controller:Stop(); assert(not controller:Start())
tick(80)
assert(afEnabled and #afCalls==1 and afCalls[1].action=='enable')
assert(not controller.Pending)
assert(controller:GetReport():find('Auto Farm observed enabled: true',1,true))
''')

test('Stop restores sale locks while keeping native Auto Farm enabled',NATIVE_FARM+POLICY+r'''
afLatency=0.3; Config.Timing.RequestTimeout=5
local invoke=modules['Client/Network'].Invoke
modules['Client/Network'].Invoke=function(name,id,command,tier,value)
    if command=='BX_Hold' and value==false then assert(afEnabled) end
    return invoke(name,id,command,tier,value)
end
''',r'''
controller:Start()
assert(untilTrue(function() return afEnabled end,150))
controller:Stop(); tick(100)
assert(afEnabled and not controller.RestoringLocks and not controller.RestorationError)
for tier=2,5 do assert(not held[tostring(tier)]) end
''')

test('Destroy leaves native Auto Farm enabled and never calls Disable',NATIVE_FARM,r'''
controller:Start()
assert(untilTrue(function() return afEnabled end,100))
controller:Destroy(); tick(80)
assert(afEnabled and controller.Destroyed and #afCalls==1 and afCalls[1].action=='enable')
''')
test('native Auto Farm stays anchored across multiple farm cycles without Disable API',NATIVE_FARM+r'''
Config.Timing.CycleDelay=0.2
modules['Client/AutoFarmCmds'].Disable=nil
''',r'''
controller:Start(); tick(200)
assert(controller.Enabled and afEnabled and #afCalls==1 and afCalls[1].action=='enable')
''')

SWEEP=FARM_SETUP+r'''
Config.Farming.TargetMode='Sweep'; Config.Farming.AttackInterval=0.05
Config.Farming.ScanInterval=0.05; Config.Farming.Duration=3
Config.Timing.CycleDelay=60
sweepModels={}; sweepRecords={}; sweepListeners={}; hierarchyScans=0
function sweepSignal(name)
    return {Connect=function(_,fn)
        local entry={fn=fn,connected=true,name=name}; sweepListeners[#sweepListeners+1]=entry
        return {Disconnect=function() entry.connected=false end}
    end}
end
function sweepEmit(name,object)
    for _,entry in ipairs(sweepListeners) do if entry.connected and entry.name==name then entry.fn(object) end end
end
function addSweepTarget(uid,owner,hp,x,register)
    local pos=setmetatable({X=x or 0,Y=0,Z=0},vecmt)
    local part={Position=pos}
    local object={Parent=true}
    function object:IsA() return false end
    function object:FindFirstChildWhichIsA() return part end
    function object:GetAttribute(key) if key=='BreakableUID' then return uid end end
    if register~=false then sweepModels[uid]=object end
    sweepRecords[uid]={uid=uid,health=hp or 100,modifier={Owner=owner or 'Tester'}}
    return object
end
for i=1,40 do addSweepTarget('s'..i) end
modules['Client/BreakableFrontend'].Get=function(uid) return sweepRecords[uid] end
modules['Client/BreakableCmds'].AllByInstanceAndClass=function() return sweepModels end
modules['Client/Network'].UnreliableFire=function(name,uid)
    calls[#calls+1]={command=name,uid=uid,at=clock}
end
sweepFolder={DescendantAdded=sweepSignal('add'),DescendantRemoving=sweepSignal('remove')}
function sweepFolder:GetDescendants()
    hierarchyScans=hierarchyScans+1
    local result={}; for _,object in pairs(sweepModels) do result[#result+1]=object end
    return result
end
workspace.FindFirstChild=function(_,name)
    if name=='__THINGS' then return {FindFirstChild=function() return sweepFolder end} end
end
'''

test('Sweep hits forty targets in one resume, beyond the legacy burst cap',SWEEP,r'''
controller:Start()
assert(untilTrue(function() return #calls>0 end,80),controller.Status)
assert(#calls==40,#calls)
local seen={}; for _,call in ipairs(calls) do assert(call.at==calls[1].at); seen[call.uid]=true end
local count=0; for _ in pairs(seen) do count=count+1 end
assert(count==40 and controller.Stats.SweepPasses==1)
assert(controller:GetReport():find('Attack dispatch: Sweep',1,true))
''')

test('Sweep preserves the total400/sec budget with a bounded initial full pass',SWEEP,r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local first=calls[1].at; tick(20)
assert(#calls>=360 and #calls<=440,#calls)
assert(#calls<=40+math.ceil((clock-first)*400))
local counts={}; for _,call in ipairs(calls) do counts[call.uid]=(counts[call.uid] or 0)+1 end
for _,count in pairs(counts) do assert(count==#calls/40) end
assert(hierarchyScans<=3,hierarchyScans)
''')

test('Sweep does not accumulate a request storm after a stalled frame',SWEEP,r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local before=#calls; clock=clock+1; step()
assert(#calls-before==40,#calls-before)
''')

test('Sweep excludes dead, foreign and out-of-zone targets',SWEEP+r'''
sweepRecords.s1.health=0; sweepRecords.s2.modifier.Owner='SomeoneElse'
addSweepTarget('outside','Tester',100,100)
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
assert(#calls==38,#calls)
for _,call in ipairs(calls) do assert(call.uid~='s1' and call.uid~='s2' and call.uid~='outside') end
''')

test('folder events discover a new target before the next registry scan',SWEEP+r'''
Config.Farming.ScanInterval=30
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local object=addSweepTarget('event-only','Tester',100,0,false)
sweepEmit('add',object)
tick(4)
local found=false; for _,call in ipairs(calls) do if call.uid=='event-only' then found=true end end
assert(found and hierarchyScans==1)
''')

test('late initialized records are picked up without waiting for a hierarchy scan',SWEEP,r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local object=addSweepTarget('late','Tester',100,0,false)
local record=sweepRecords.late; sweepRecords.late=nil; sweepEmit('add',object); step()
sweepRecords.late=record; tick(4)
local found=false; for _,call in ipairs(calls) do if call.uid=='late' then found=true end end
assert(found)
''')

test('Stop interrupts a full sweep and disconnects folder listeners',SWEEP+r'''
local send=modules['Client/Network'].UnreliableFire
modules['Client/Network'].UnreliableFire=function(name,uid)
    send(name,uid)
    if #calls==7 then controller:Stop('mid sweep') end
end
''',r'''
controller:Start(); tick(80)
assert(#calls==7 and not controller.Enabled)
for _,entry in ipairs(sweepListeners) do assert(not entry.connected) end
''')

test('removed targets stop receiving attacks even with a long registry interval',SWEEP+r'''
Config.Farming.ScanInterval=30
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local before=#calls; sweepEmit('remove',sweepModels.s1); sweepModels.s1.Parent=false
tick(5)
for i=before+1,#calls do assert(calls[i].uid~='s1') end
controller:Destroy(); tick(5)
for _,entry in ipairs(sweepListeners) do assert(not entry.connected) end
''')

test('single-target Sweep uses bounded catch-up and stops when the target dies',SWEEP+r'''
for i=2,40 do sweepModels['s'..i]=nil end
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local before=#calls; tick(10)
assert(#calls-before<=160 and #calls-before>=140,#calls-before)
sweepRecords.s1.health=0; before=#calls; tick(10); assert(#calls==before)
''')

test('Sweep honors its rate budget with a60Hz scheduler',SWEEP+r'''
function step()
    clock=clock+1/60
    local count=#jobs
    for i=1,count do
        local job=jobs[i]
        if not job.done and job.at<=clock then
            local ok,delay=coroutine.resume(job.co); assert(ok,delay)
            if coroutine.status(job.co)=='dead' then job.done=true else job.at=clock+(delay or 1/60) end
        end
    end
end
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,150))
local first=calls[1].at; tick(60)
assert(#calls>=360 and #calls<=440,#calls)
assert(#calls<=40+math.ceil((clock-first)*400))
controller:Stop(); local sent=#calls; tick(10); assert(#calls==sent)
''')

test('Sweep releases listeners when farming ends normally',SWEEP+r'''
Config.Farming.Duration=0.3
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80)); tick(20)
assert(controller.Enabled)
for _,entry in ipairs(sweepListeners) do assert(not entry.connected) end
''')

test('Sweep keeps Signal mode compatible with model arguments',SWEEP+r'''
Config.Farming.AttackMode='Signal'
modules['Signal'].Fire=function(name,object)
    assert(name=='Shoot_Breakable' and object.Parent and type(object.GetAttribute)=='function')
    calls[#calls+1]={uid=object:GetAttribute('BreakableUID'),at=clock}
end
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80)); assert(#calls==40)
''')


test('model Owner excludes a foreign target when frontend ownership is missing',SWEEP+r'''
sweepRecords.s1.modifier=nil
local get=sweepModels.s1.GetAttribute
function sweepModels.s1:GetAttribute(key) if key=='Owner' then return 'SomeoneElse' end return get(self,key) end
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
assert(#calls==39,#calls)
for _,call in ipairs(calls) do assert(call.uid~='s1') end
''')

test('cached UID is not attacked after its model changes identity',SWEEP+r'''
Config.Farming.ScanInterval=30
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
local before=#calls
function sweepModels.s1:GetAttribute(key) if key=='BreakableUID' then return 'different-uid' end end
tick(5)
for i=before+1,#calls do assert(calls[i].uid~='s1') end
''')

test('Sweep uses the configured distance within its own farm zone',SWEEP+r'''
Config.Farming.MaxTargetDistance=10
local part={Position=setmetatable({X=20,Y=0,Z=0}, {__sub=function(a,b) return {Magnitude=math.abs(a.X-b.X)} end})}
function sweepModels.s1:FindFirstChildWhichIsA() return part end
local old=character.FindFirstChild
function character:FindFirstChild(name)
    local value=old(self,name)
    value.Position=setmetatable({X=0,Y=0,Z=0}, {__sub=function(a,b) return {Magnitude=math.abs(a.X-b.X)} end})
    return value
end
''',r'''
controller:Start(); assert(untilTrue(function() return #calls>0 end,80))
assert(#calls==39,#calls)
for _,call in ipairs(calls) do assert(call.uid~='s1') end
''')


lua=LuaRuntime(unpack_returned_tuples=True)
for path in Path(__file__).resolve().parents[1].glob('*.luau'):
    lua.globals().SOURCE=path.read_text(encoding='utf-8')
    lua.execute("assert(load(SOURCE))")
    print('SYNTAX',path.name)
