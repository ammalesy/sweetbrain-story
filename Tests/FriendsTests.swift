#if DEBUG
import Foundation
import CoreGraphics
import ImageIO

@main struct FriendsTests {
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render();game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
    static func heads() {
        for job in 0...3 {
            for kind in 25...29 {
                var p=Profile(job:job);p.level=100;p.attributes=job==1 ? [0,0,495,0]:[0,495,0,0]
                let b=Battle(p);b.x=200
                let foe=Foe(kind,(kind-24)*20,280,0,0)
                b.enemies=[foe]
                for ratio in [0.0,0.5,0.98] {
                    b.y=max(0,foe.y+foe.info.size*ratio-50)
                    precondition(b.lane(1).contains(foe))
                    let area=b.masterField(1)
                    precondition(area.covers(foe,job) && area.supreme(foe,job))
                    precondition(p.hitRate(foe.reference,level:foe.level)==1)
                    b.swing=0;b.attack=0;b.cast(0)
                    while !b.queue.isEmpty {b.resolve(b.queue.removeFirst())}
                    precondition(foe.hp<foe.full,"No contact job \(job) boss \(kind) at \(ratio)")
                    foe.hp=foe.full
                }
                b.y=foe.y+foe.info.size+12
                precondition(!b.lane(1).contains(foe))
                b.y=154
                precondition(!b.lane(1).contains(Foe(0,1,260,0,0)))
            }
        }
        print("PASS 60 hits across five bosses, four jobs and three heights")
    }
    static func debt()throws {
        for level in 1...99 {
            var p=Profile(job:2);p.level=level
            let cost=(p.need+99)/100
            p.baseXP=cost
            let b=Battle(p)
            b.inv=0;b.hurt(1e9,0)
            precondition(b.p.balanceXP==0 && b.deathLoss==cost)
            b.hurt(1e9,0)
            precondition(b.p.balanceXP==0)
            b.load(1);b.inv=0;b.hurt(1e9,0)
            precondition(b.p.balanceXP == -cost && b.p.valid)
            b.p.loseExperience()
            let restored=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(b.p))
            precondition(restored.balanceXP == -2*cost && restored.level==level && restored.mastery.xp==0)
            b.p.gain(2*cost+1)
            precondition(b.p.balanceXP==1 && b.p.expDebt==nil)
        }
        var capped=Profile(job:3);capped.level=100
        precondition(capped.loseExperience()==0 && capped.balanceXP==0)
        print("PASS death, debt, repayment, save round trip and Lv.100 exemption")
    }
    static func partyCombat() {
        for job in 0...3 {
            var hero=Profile(job:job);hero.level=100
            hero.attributes=job==1 ? [0,0,495,0]:[0,495,0,0]
            let b=Battle(hero),ally=Companion(hero,lease:"test",owner:"ally",life:1)
            b.load(1);b.ally=ally;b.x=200
            b.ledges=[Ledge(x:850,y:150,w:300),Ledge(x:990,y:300,w:300)]
            let upper=Foe(0,1,1070,300,0)
            upper.hp=1e8;b.enemies=[upper]
            var step=false,jump=false,swing=false,flight=false
            let dt=1.0/120
            for _ in 0..<1500 {
                let previous=ally.y
                ally.tick(b,dt)
                precondition(abs(ally.y-previous)<10)
                if ally.motion.gait.weight>0.8 && ally.motion.gait.phase>0.25 {step=true}
                if ally.motion.airborne>0.9 && ally.y>170 {jump=true}
                if let pose=ally.motion.attack {
                    precondition(ally.y==300)
                    if pose<AttackStyle.contact {swing=true;precondition(upper.hp==1e8)}
                    if (job==1 || job==2) && pose>0.49 && upper.hp==1e8 {flight=true}
                }
                if upper.hp<1e8 {break}
            }
            precondition(step && jump && swing && upper.hp<1e8,"companion job \(job)")
            if job==1 || job==2 {precondition(flight)}
            let ground=Foe(0,1,1500,0,0)
            ground.hp=1e8;b.enemies=[ground]
            for _ in 0..<1200 where ground.hp==1e8 {ally.tick(b,dt)}
            precondition(ground.hp<1e8 && ally.y==0)
            for _ in 0..<100 where (ally.motion.attack ?? 1)>0.2 {ally.tick(b,dt)}
            precondition((ally.motion.attack ?? 1)<0.2)
            let before=ground.hp
            b.enemies=[]
            for _ in 0..<100 {ally.tick(b,dt)}
            precondition(before==ground.hp && ally.motion.attack==nil && ally.y==0)
        }
        // Each field must be navigable even when the only target is on
        // the highest floor and the first approach is longer than 12 seconds.
        var walker=Profile(job:0);walker.level=100;walker.attributes=[0,495,0,0]
        let field=Battle(walker)
        for stage in 1...50 {
            field.load(stage)
            let ledge=field.ledges.max{$0.y<$1.y}!
            let foe=Foe(0,1,ledge.x,ledge.y,0)
            foe.hp=1e8;field.enemies=[foe]
            let ally=Companion(walker,lease:"test",owner:"walker",life:1)
            for _ in 0..<3000 where foe.hp==1e8 {ally.tick(field,1.0/60)}
            precondition(foe.hp<1e8,"stage \(stage) companion at \(ally.x), \(ally.y)")
        }
        print("PASS party route to summit on all 50 fields")
        print("PASS four party rigs, walking, two ledges, melee contact, ranged travel, descent, cancelled targets")
    }
    static func duoSkills() {
        let dt=1.0/120.0
        for job in 0...3 {
            var hero=Profile(job:job)
            hero.level=100;hero.unlockedClass=3
            hero.attributes=job==1 ? [0,0,495,0]:[0,495,0,0]
            let b=Battle(hero);b.load(1);b.cam=0;b.x=400
            var heard=[Cue]()
            b.audio={heard.append($0)}
            let ally=Companion(hero,lease:"demo",owner:"ally",life:1,mana:0.5)
            b.ally=ally;b.enemies=[]
            precondition(ally.maxHP==hero.maxHP*50 && ally.maxMP==hero.maxMP*50)
            for _ in 0..<119 {ally.tick(b,dt)}
            precondition(ally.mp==ally.maxMP*0.5)
            ally.tick(b,dt)
            precondition(abs(ally.mp-ally.maxMP*0.51)<1e-7)
            let a=Foe(0,1,450,0,0),other=Foe(0,1,463,0,0)
            a.hp=1e9;other.hp=1e9;b.enemies=[a,other]
            for _ in 0..<90 {ally.tick(b,dt)}
            precondition(heard.contains(.duo(.impact)))
            heard.removeAll()
            for id in [1,2,3,6,7,9,10] {ally.model.mastery.ranks[id]=1}
            for _ in 0..<1800 {ally.tick(b,dt)}
            for id in [1,2,3,6,7,9,10] {
                precondition(heard.contains(.duo(.skill(hero.skill(id).name))),"Duo skill missing: \(job) / \(id)")
            }
            precondition(heard.contains(.duoImpact) && other.hp<1e9 && b.queue.isEmpty)
            heard.removeAll()
            let before=a.hp
            b.cam=ally.x+50
            for _ in 0..<600 {ally.tick(b,dt)}
            precondition(heard.isEmpty && a.hp<before)
            b.cam=0;b.camY=700
            for _ in 0..<400 {ally.tick(b,dt)}
            precondition(heard.isEmpty)
            b.camY=0
            for _ in 0..<300 {ally.tick(b,dt)}
            precondition(!heard.isEmpty)
        }
        var voice=EffectVoices()
        let user=voice.next(for:.combat(.impact),at:0,duration:0.2)
        let ally=voice.next(for:.duo(.impact),at:0,duration:0.2)
        precondition(user != nil && ally != nil && user != ally)
        print("PASS all four Duo jobs, 28 active skills, multi-target damage, MP ticks, visible-only cues and isolated audio")
    }
    static func duoClock() {
        let f=Friends()
        f.beginCharacter(2)
        f.acceptTime(SocialReply(duoSeconds:3600,duoActive:0,duoReset:12000,duoLimit:3600),at:f.elapsed)
        precondition(f.dailyHours==1 && f.durationText=="1:00:00")
        f.acceptTime(SocialReply(duoSeconds:1200,duoActive:0,duoReset:12000,duoLimit:7200),at:f.elapsed)
        precondition(f.dailyHours==2 && f.durationText=="0:20:00")
        f.acceptTime(SocialReply(duoSeconds:7200,duoActive:7200,duoReset:12000,duoLimit:7200),at:f.elapsed-1800)
        precondition(f.durationText=="1:30:00")
        f.stopTime()
        precondition(f.durationText=="1:30:00" && f.expires==nil)
        f.stopTime(penalty:Friends.disbandCost)
        precondition(f.durationText=="1:20:00")
        f.acceptTime(SocialReply(duoSeconds:300,duoActive:300,duoReset:3600),at:f.elapsed)
        f.stopTime(penalty:Friends.disbandCost)
        precondition(f.exhausted && f.available==0)
        f.membership=PartyMembership(owner:"friend",lease:"lease")
        f.acceptTime(SocialReply(duoSeconds:1,duoActive:1,duoReset:3600),at:f.elapsed-2)
        precondition(f.expired() && f.exhausted && f.membership==nil && f.remaining>3500)
        f.beginCharacter(3)
        precondition(!f.exhausted && f.remaining==0 && f.reset==nil)
        print("PASS Duo freezes on disband, expires without a network response and resets by character")
    }
    static func sidebar(_ game:Game,_ name:String,tracking:Bool=false) {
        let b=game.b,before=b.p
        defer {b.p=before}
        b.p.watch=EngineerWatch(day:20801)
        precondition(b.p.useWatch())
        if tracking {
            let q=Quest.byID[1]!
            precondition(b.p.transact(q,at:q.giver))
        }
        let rows:[Game.SidebarRow]=[.watch,.duo,.quests,.hunt]
        let frames=rows.map(game.sidebarFrame)
        var visible=[CGRect]()
        game.draw={ink,_,r,_,_,_,_ in
            if case .panel=ink,frames.contains(r) {visible.append(r)}
        }
        game.render();game.draw=nil
        precondition(visible==frames)
        precondition(frames.map(\.width)==[136,game.b.ally != nil ? 210:game.friends.remaining>0 ? 196:136,tracking ? 196:136,136])
        for (upper,lower) in zip(frames,frames.dropFirst()) {
            precondition(upper.height==lower.height && upper.minX==lower.minX && upper.minY-lower.maxY==8)
        }
        for key in [Action.party,.menu(.quests),.toggleHunt] {
            let hit=game.buttons.first{$0.action==key}!.bounds
            precondition(frames.contains(where:{$0.contains(hit)}))
            precondition(!game.buttons.contains{$0.action != key && $0.bounds.intersects(hit)})
        }
        if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(game,name)}
    }

    static func partyPanel(_ g:Game,_ model:Profile) {
        let f=g.friends,b=g.b
        let id=UUID().uuidString,lease=UUID().uuidString
        let ally=Companion(model,lease:lease,owner:id,life:1)
        b.ally=ally;f.membership=PartyMembership(owner:id,lease:lease)
        b.load(1,visit:CampVisit(origin:1,viaGate:true));g.render()
        precondition(g.partyMapPoint==nil && g.buttons.contains{$0.action == .disbandParty})
        precondition(!g.buttons.contains{$0.action == .recallParty})
        g.act(.recallParty);precondition(ally.summon)
        b.load(1);b.enemies=[];ally.tick(b,0.01);ally.portal=0
        ally.x=b.worldWidth*0.8;ally.y=Stage.ceiling*0.5
        for width in [1067.0,1300,1410] {
            g.w=width;g.inset=width==1067 ? 20:80;g.render()
            let pt=g.partyMapPoint!
            precondition(abs(pt.x-g.mid-75)<0.001 && pt.y==g.mapPanel.frame.minY+31.5 && g.mapPanel.frame.contains(pt))
            for action in [Action.disbandParty,.recallParty] {
                let button=g.buttons.first{$0.action == action}!
                precondition(!g.buttons.contains{$0.action != action && $0.bounds.intersects(button.bounds)})
                precondition(g.sidebarFrame(.duo).contains(button.bounds))
            }
        }
        g.w=1300
        sidebar(g,"LeftDuo")
        sidebar(g,"LeftActive",tracking:true)
        let previousBuffs=b.buffs,previousWatch=b.p.watch
        g.w=1067
        for watch in [false,true] {
            if watch {b.p.watch=EngineerWatch(day:20801);precondition(b.p.useWatch())}
            let count=watch ? 6:9
            b.buffs=previousBuffs
            for i in 0..<count {b.buffs[i]=60}
            g.render()
            let badges=g.buttons.filter{if case .inspectBuff=$0.action {return true};return false}
            precondition(badges.count==count && Set(badges.map{$0.bounds.midY}).count==2)
            precondition(!badges.contains{g.sidebarFrame(.duo).intersects($0.bounds)})
        }
        b.buffs=previousBuffs;b.p.watch=previousWatch;g.w=1300
        if ProcessInfo.processInfo.environment["SNAP"] != nil {
            snapshot(g,"party")
            ally.enter();ally.model.worn=[Gear(slot:0,level:1,rarity:0)]
            let foe=Foe(0,1,1030,0,0)
            foe.hp=1e8;b.enemies=[foe];b.effects=[]
            for _ in 0..<400 {
                b.tick(1.0/120)
                if (ally.motion.attack ?? 0)>0.46 {break}
            }
            precondition(ally.motion.attack != nil)
            snapshot(g,"party-shot")
            for _ in 0..<16 {b.tick(1.0/120)}
            precondition(foe.hp<1e8)
            snapshot(g,"party-impact")
        }
        let ledge=b.ledges[0]
        b.x=ledge.x;b.y=ledge.y;b.grounded=true
        ally.hp=ally.maxHP*0.7;ally.mp=ally.maxMP*0.35
        let hp=ally.hp,mp=ally.mp
        g.render()
        let recall=g.buttons.first{$0.action == .recallParty}!.bounds
        g.touch(22,CGPoint(x:recall.midX,y:recall.midY),true);g.touch(22,nil)
        precondition(b.ally===ally && ally.hp==hp && ally.mp==mp && ally.x==b.x && ally.y==b.y)
        precondition(ally.target==nil && ally.portal>0 && g.partyMapPoint==g.mapPanel.point(b.x,b.y))
        if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(g,"DuoRecall")}
        b.y+=40;b.grounded=false;g.act(.recallParty)
        precondition(ally.y==b.y)
        b.grounded=true;b.x=200;b.y=0
        var ops=[String](),stale:((SocialReply)->Void)?
        f.api={body,reply in
            let op=body["op"] as! String
            if op=="badge" {stale=reply;return}
            precondition(body["lease"] as? String==lease)
            ops.append(op)
            if op=="report" {precondition((body["kills"] as? [[Int]])==[[0,1]])}
            if op=="disband" {precondition(body["clientBuild"] as? Int==Game.clientBuild && Game.clientBuild>=138)}
            if ops.count==2 {reply(SocialReply(error:"network"))}
            else {reply(SocialReply(ok:true))}
        }
        f.refreshIn=0;g.updateFriends(1)
        f.record(ally,Foe(0,1,100,0,0),g.saves)
        f.acceptTime(SocialReply(duoSeconds:5400,duoActive:5400,duoReset:15000),at:f.elapsed)
        g.act(.disbandParty);g.render()
        precondition(g.buttons.map(\.action)==[.cancelDisband,.confirmDisband] && b.ally===ally && ops.isEmpty)
        g.act(.recallParty);precondition(ally.y != b.y)
        if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(g,"DuoEnd")}
        g.act(.cancelDisband);g.act(.confirmDisband)
        precondition(g.disbandPrompt==nil && b.ally===ally && ops.isEmpty && f.durationText=="1:30:00")
        g.act(.disbandParty);g.act(.confirmDisband);g.act(.confirmDisband);g.render()
        precondition(f.durationText=="1:20:00")
        precondition(b.ally==nil && g.partyMapPoint==nil && f.membership==nil)
        precondition(!g.buttons.contains{$0.action == .disbandParty})
        g.sendPartyReport()
        let restored=Friends();restored.restore(g.saves)
        precondition(restored.inbox.count==1 && restored.inbox.first?.disband==true)
        precondition(restored.inbox.first?.confirmedBuild==Game.clientBuild)
        g.sendPartyReport()
        stale?(SocialReply(cooldown:0,owner:id,lease:lease))
        precondition(ops==["report","disband","disband"] && f.inbox.isEmpty && f.membership==nil && f.remaining==0)
        print("PASS party marker, HUD bounds, camp, queued disband, retry and stale presence")
    }
    static func partyRecovery(_ g:Game,_ row:FriendRow,_ hero:RankedHero,_ build:PartyBuild) {
        let b=g.b,f=g.friends
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        func disbandTarget()->CGPoint {
            g.render()
            let matches=g.buttons.filter{$0.action == .disbandParty}
            precondition(matches.count==1)
            let r=matches[0].bounds
            precondition(!g.buttons.contains{$0.action != .disbandParty && $0.bounds.intersects(r)})
            return CGPoint(x:r.midX,y:r.midY)
        }
        for attempt in 0...2 {
            let lease=UUID().uuidString.lowercased()
            let state=SocialReply(rows:[row],duoSeconds:5400,duoActive:5400,duoReset:9200,cooldown:0,owner:row.id,lease:lease)
            let resumed=SocialReply(hero:hero,owner:row.id,lease:lease,life:0.6,seq:7,build:build)
            var late:((SocialReply)->Void)?,holdRefresh=false,disbands=0
            f.api={body,reply in
                switch body["op"] as? String {
                case "state":if holdRefresh {late=reply} else {reply(state)}
                case "borrow":
                    precondition(body["resume"] as? String==lease && body["peer"] as? String==row.id)
                    if attempt==0 {late=reply}
                    else if attempt==1 {reply(SocialReply(error:"network"))}
                    else {reply(resumed)}
                case "profile":reply(SocialReply(hero:hero))
                case "disband":
                    precondition(body["lease"] as? String==lease)
                    disbands+=1;reply(SocialReply(ok:true))
                default:preconditionFailure()
                }
            }
            g.act(.party)
            precondition(f.partyMode && g.activeParty?.lease==lease && g.partyMemberName==row.name)
            precondition((b.ally != nil)==(attempt==2) && f.busy==(attempt==0))
            precondition(disbandTarget().y==366)
            if attempt==1 {
                g.act(.resume)
                precondition(g.partyMapPoint==nil && disbandTarget().y==408)
                g.act(.party);f.rows=[]
                precondition(disbandTarget().y==517)
                f.rows=[row];g.act(.friend(.view(row.id)))
                precondition(f.detail != nil && disbandTarget().y==517)
            } else if attempt==2 {
                if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(g,"party-active")}
                holdRefresh=true;g.act(.friend(.refresh))
                precondition(f.busy)
            }
            let point=disbandTarget()
            g.touch(92,point,true);g.touch(92,nil)
            precondition(g.disbandPrompt?.lease==lease && disbands==0)
            g.act(.confirmDisband)
            late?(attempt==0 ? resumed:state)
            g.render()
            precondition(disbands==1 && !f.busy && f.detail==nil && f.remaining==0 && f.inbox.isEmpty)
            precondition(b.ally==nil && g.activeParty==nil && !g.buttons.contains{$0.action == .disbandParty})
            g.act(.resume)
        }
        b.load(1);f.refreshIn=0
        print("PASS disband from Party, profile and fallback during delayed resume, failed hero load and stale refresh")
    }
    static func levelGap(_ g:Game,_ row:FriendRow,_ hero:RankedHero) {
        let f=g.friends,original=g.b.p
        defer {g.b.p=original;f.detail=nil;f.api=nil;g.act(.resume)}
        var calls=0
        f.api={body,reply in
            switch body["op"] as? String {
            case "state":reply(SocialReply(rows:[row],cooldown:0))
            case "profile":reply(SocialReply(hero:hero))
            case "borrow":calls+=1;reply(SocialReply(error:"duoLevel"))
            default:preconditionFailure()
            }
        }
        g.act(.party)
        let action=Action.friend(.borrow(row.id))
        for level in [19,20,45,70,71] {
            g.b.p.level=level
            let allowed=(20...70).contains(level)
            for detail in [false,true] {
                f.detail=nil
                if detail {g.act(.friend(.view(row.id)))}
                g.render()
                precondition(g.buttons.contains{$0.action==action}==allowed)
                if !allowed {g.act(action);precondition(calls==0)}
            }
        }
        // The featured character can change between opening and tapping.
        g.b.p.level=45
        g.act(action)
        precondition(calls==1 && f.notice.contains("25") && f.detail==nil && g.activeParty==nil)
        print("PASS Duo ±25 from list and profile, stale server rejection and blocked taps")
    }
    static func partyShortcut(_ g:Game,_ friend:String) {
        let b=g.b,f=g.friends
        func tap(_ action:Action) {
            g.render()
            let matches=g.buttons.filter{$0.action==action}
            precondition(matches.count==1,"Missing shortcut \(action)")
            let r=matches[0].bounds
            g.touch(99,CGPoint(x:r.midX,y:r.midY),true)
            g.touch(99,nil)
        }
        for town in [true,false] {
            b.load(1,visit:town ? CampVisit(origin:1,viaGate:true):nil)
            for (width,inset,bottom) in [(1067.0,16.0,12.0),(1067,80,29),(1410,94,37),(1300,80,25)] {
                g.w=width;g.inset=inset;g.bottom=bottom;g.render()
                let party=g.buttons.first{$0.action == .party}!.bounds
                let quest=g.buttons.first{$0.action == .menu(.quests)}!.bounds
                precondition(party.minX==quest.minX && party.minY>quest.maxY)
                precondition(!g.buttons.contains{$0.action != .party && $0.bounds.intersects(party)})
                precondition(!g.chatFrame(inset+20,405,63,[]).intersects(party))
            }
            if !town {b.combo=16;b.window=1}
            if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(g,town ? "party-camp":"party-field")}
            f.pending=true;f.unread=false
            tap(.party)
            precondition(b.screen == .friends && f.partyMode && f.tab==0)
            if town {
                if ProcessInfo.processInfo.environment["SNAP"] != nil {snapshot(g,"party-list")}
                tap(.friend(.borrow(friend)))
                precondition(b.screen == .field && b.ally?.owner==friend && b.camp != nil)
                tap(.disbandParty);tap(.cancelDisband)
                precondition(b.ally != nil && f.inbox.isEmpty)
                tap(.disbandParty);tap(.confirmDisband)
                precondition(b.ally==nil && f.inbox.isEmpty)
            } else {
                tap(.resume)
                f.waitUntil=f.elapsed+1800
                tap(.party);g.render()
                precondition(!g.buttons.contains{$0.action == .friend(.borrow(friend))})
                f.waitUntil=0
                tap(.resume)
            }
        }
        b.combo=0;b.window=0
        tap(.menu(.more));tap(.menu(.friends));g.act(.friend(.tab(0)));g.render()
        precondition(!f.partyMode && g.buttons.contains{$0.action == .friend(.chat(friend))})
        tap(.resume)
        print("PASS Party shortcut in camp and field, direct borrow, disband, cooldown, friend chat and pending requests")
    }
    static func readReceipts() {
        let f=Friends(),peer=UUID().uuidString
        let row=FriendRow(id:peer,name:"Bee",state:"friend",level:32,job:1,unread:true)
        let other=FriendRow(id:UUID().uuidString,name:"May",state:"friend",level:46,job:0,unread:true)
        let message=DirectMessage(id:"1700000000000-000000000000000000000000",text:"Hello",time:1,mine:false)
        let mine=DirectMessage(id:"1700000000001-000000000000000000000001",text:"Hi",time:2,mine:true)
        var callbacks=[(SocialReply)->Void]()
        f.api={body,reply in
            precondition(body["op"] as? String=="read" && body["peer"] as? String==peer)
            precondition(body["messageID"] as? String==message.id)
            callbacks.append(reply)
        }
        f.results=[row];let before=f.readRevision
        let stale=SocialReply(pending:true,rows:[row,other],unread:true)
        f.syncInbox(stale,revision:before)
        f.displayed(peer,SocialReply(error:"network"),after:nil)
        f.displayed(peer,SocialReply(messages:[mine]),after:nil)
        precondition(callbacks.isEmpty && f.rows[0].unread==true)
        // The inbox write can lag the Firebase delivery. Only the incoming
        // message is eligible and repeated windows do not duplicate the read.
        let window=SocialReply(messages:[message,mine])
        f.displayed(peer,window,after:nil);f.displayed(peer,window,after:message.id)
        precondition(callbacks.count==1 && f.rows[0].unread==false && f.results[0].unread==false)
        precondition(f.pending && f.unread && f.rows[1].unread==true)
        f.syncInbox(stale,revision:f.readRevision)
        callbacks.removeFirst()(SocialReply(ok:true,cleared:true))
        f.syncInbox(stale,revision:before)
        precondition(f.rows[0].unread==false && f.unread && f.pending)
        f.syncInbox(SocialReply(pending:false,rows:[row],unread:true),revision:f.readRevision)
        f.displayed(peer,SocialReply(messages:[message],unreadID:message.id),after:nil)
        precondition(!f.hasAlerts)
        callbacks.removeFirst()(SocialReply(ok:true,cleared:false))
        precondition(f.refreshIn==0)
        f.syncInbox(SocialReply(unread:true),revision:f.readRevision)
        precondition(f.hasAlerts)
        print("PASS DM cursor, duplicate delivery, old polls, pending requests and newer messages")
    }
    static func checkCampPets(_ game:Game,_ peer:TownPerson)throws {
        let previous=game.town
        defer {game.town=previous;game.draw=nil}
        let room=SocialCamp()
        game.town=room
        room.apply([peer])
        let guest=room.guests[0]
        func project(_ id:Int?,_ stars:Int?,_ expected:PetKind?)throws {
            var wire:[String:Any]=["id":peer.id,"presence":peer.presence,"remaining":0,
                "pose":["x":720,"y":0,"face":-1,"air":false] as [String:Any]]
            wire["pet"]=id;wire["petStars"]=stars
            let row=try JSONDecoder().decode(TownPerson.self,from:JSONSerialization.data(withJSONObject:wire))
            room.apply([row])
            precondition(room.guests.first===guest && row.hero==nil)
            guest.advance(1/60)
            var visible=Set<Int>()
            game.draw={ink,_,_,_,_,_,_ in if case let .pet(k,.body)=ink {visible.insert(k.rawValue)}}
            game.townArt(200,145)
            precondition(visible==Set([expected?.rawValue].compactMap{$0}))
        }
        for k in PetKind.allCases {
            try project(k.rawValue,0,k)
            try project(k.rawValue,6,k)
            precondition(guest.model.kennel.stars(k)==6)
            try project(nil,nil,k)
            try project(77,1,k)
            try project(-1,nil,nil)
        }
        print("PASS cached camp guest draws all four pets, live swaps and dismissal without rejoining")
    }
    static func jumpPlayback(_ peer:TownPerson,_ h:RankedHero) {
        let dt=1.0/120.0
        for repeated in [false,true] {
            for hz in [30,60,120] {
                var source=PlatformMotion(),height=0.0,speed=0.0
                let viewer=Visitor(peer,h)
                var lastAir=false,highest=0.0,shown=0.0,airFrames=0,viewerFrames=0,peakTime=0,viewerPeak=0
                var next=0,step=0
                for i in 0..<210 {
                    if i==0 || (repeated && i==55) {source.jump()}
                    _=source.step(dt,x:720,y:&height,vy:&speed,ledges:[])
                    let air = !source.grounded
                    if air != lastAir || (air && i>=next) {
                        viewer.receive(TownPose(x:720,y:Int(height),face:1,air:air),stamp:Double(i)*1000*dt)
                        next=i+[14,18,13,15][step%4];step+=1
                    }
                    if i%(120/hz)==0 {viewer.advance(1/Double(hz))}
                    if air {airFrames+=1}
                    if viewer.y>0 {viewerFrames+=1}
                    if height>highest {highest=height;peakTime=i}
                    if viewer.y>shown {shown=viewer.y;viewerPeak=i}
                    if lastAir && !air {precondition(viewer.y==0)}
                    lastAir=air
                }
                print("Jump \(hz)Hz double=\(repeated) airborne \(airFrames)/\(viewerFrames), apex \(Int(highest))/\(Int(shown)), ticks \(peakTime)/\(viewerPeak)")
                precondition(abs(airFrames-viewerFrames)<=5 && abs(highest-shown)<18 && abs(peakTime-viewerPeak)<=8)
            }
        }
        let rooftop=Visitor(peer,h)
        rooftop.receive(TownPose(x:720,y:160,face:1,air:false),stamp:120)
        rooftop.advance(0.33);precondition(rooftop.y==160)
        rooftop.receive(TownPose(x:720,y:147,face:1,air:true),stamp:280)
        for _ in 0...90 {rooftop.advance(dt)}
        precondition(rooftop.y>=0 && rooftop.y<147)
        rooftop.receive(TownPose(x:720,y:94,face:1,air:false),stamp:1200)
        precondition(rooftop.y==94)
    }
    static func quietCamp(_ game:Game,_ mine:TownPerson,_ peer:TownPerson) {
        let b=game.b
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        var quiet=true,checks=0,positions=0,previews=0
        game.friends.api={body,done in
            let op=body["op"] as? String
            if op=="campChat" {previews+=1;done(SocialReply(messages:[]));return}
            if op=="campLeave" {return}
            precondition(op=="campMove" || op=="campJoin")
            if body["presenceOnly"] as? Bool==true {
                for field in ["x","y","face","air","proof","ticket","known","renew"] {precondition(body[field]==nil)}
                checks+=1;done(SocialReply(alone:quiet))
            } else {
                precondition(body["x"] as? Int==Int(b.x) && body["pauseWhenAlone"] as? Bool==true)
                positions+=1;done(quiet ? SocialReply(alone:true):SocialReply(people:[mine,peer]))
            }
        }
        game.updateTown(0.01)
        game.town.bridge.makeLink={fatalError("No stream when alone")}
        func move(_ seconds:Int) {
            for i in 0..<(120*seconds) {
                b.x=Double(320+i%500);b.y=Double(i%80);b.campAction=i%52==0 ? 1:nil
                game.updateTown(1/120.0)
            }
        }
        move(60)
        precondition(game.town.online && checks<=16 && positions==0 && previews==1)
        game.townAction(.tray(1));game.townAction(.react(1,2))
        precondition(game.town.speech?.motion==2)
        quiet=false;move(5)
        precondition(!game.town.checkingPresence && game.town.guests.count==1 && positions>0)
        func markers()->[CGPoint] {
            var dots=[CGPoint]()
            game.draw={ink,_,r,_,_,_,_ in
                if case .panel(13,13,7,0xff444e,0xea102b,0xffc8bd)=ink {dots.append(CGPoint(x:r.midX,y:r.midY))}
            }
            game.render();game.draw=nil
            return dots
        }
        let map=game.mapPanel
        let actor=game.town.guests[0]
        precondition(markers()==[map.point(actor.x,actor.y)])
        actor.receive(TownPose(x:3020,y:390,face:-1,air:false))
        precondition(markers()==[map.point(3020,390)])
        quiet=true;move(1)
        let after=positions
        move(12)
        precondition(game.town.checkingPresence && game.town.guests.isEmpty && after==positions && markers().isEmpty)
        quiet=false;move(5)
        game.town.selected=game.town.guests.first
        game.last = .field;b.screen = .visitor
        game.town.quiet()
        quiet=true;game.updateTown(1/120.0)
        precondition(b.screen == .field && game.town.selected == nil && game.town.checkingPresence)
        print("PASS solo 60s, 0 pose writes, wake, offscreen and elevated minimap dots, quiet on departure")
        game.leaveTown();game.friends.api=nil
    }
    static func main()throws {
        readReceipts();heads();try debt();partyCombat();duoSkills();duoClock()
        let key="PartyFixture."+UUID().uuidString
        let d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let saves=Saves(d,accountID:"test"),g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        let friend=UUID().uuidString.lowercased()
        let row=FriendRow(id:friend,name:"Astra",state:"friend",level:45,job:2)
        let h=try JSONDecoder().decode(RankedHero.self,from:Data("""
        {"name":"Astra","level":45,"unlockedClass":1,"job":2,"jobLevel":35,"maxLevel":45,
         "appearance":{"hair":1,"tone":0,"costume":[null,null,null]},"others":[],
         "pvp":{"wins":7,"losses":2,"draws":1},"worn":[],
         "stats":{"hp":1000,"mp":201,"str":8,"dex":12,"int":31,"luk":22,"atk":213,"magic":250,
          "defense":98,"mdef":129,"speed":300,"crit":9,"criticalDamage":174,
          "accuracy":45,"avoid":22,"low":2,"high":12,"bonus":1,"ap":5}}
        """.utf8))
        let stats=PartyBuild(attributes:[10,190,0,0],ranks:Mastery().ranks,milestones:Array(repeating:0,count:30),
          cards:[PartyCard(id:29,rank:3,level:100),PartyCard(id:26,rank:3,level:40)],vitality:nil,attackTime:0,armorTime:0,bonusHP:1,bonusAP:0)
        for token in [4000,10000,50000] {
            let ally=PartyBuild(attributes:stats.attributes,ranks:stats.ranks,milestones:[1000,token]+Array(repeating:0,count:28),
                                cards:[],vitality:nil,attackTime:0,armorTime:0,bonusHP:0,bonusAP:0)
            precondition(ally.model(h)?.bestiary?.attackPercent==4)
            let bosses=PartyBuild(attributes:stats.attributes,ranks:stats.ranks,
                                   milestones:Array(repeating:0,count:25)+[1000,token,0,0,0],
                                   cards:[],vitality:nil,attackTime:0,armorTime:0,bonusHP:0,bonusAP:0)
            let log=bosses.model(h)!.bestiary!
            precondition(log.attack(25)==1 && log.attack(26)==3 && log.attackPercent==4)
        }
        guard let m=stats.model(h) else {fatalError("bad model")}
        precondition(m.speed==660 && m.dex==243 && m.bossRank(26)==3 && m.critFactor==2.04)
        var hero=Profile(job:0);hero.nickname="Nui";hero.lessons=LessonRecord(muted:true);hero.loseExperience()
        saves.write(hero);g.play(0);g.b.load(1)
        let balance=g.p.balanceXP,diamonds=g.p.walkBag.diamonds
        g.creditDuo([2,0,0,0]);g.creditDuo([2,0,0,0])
        precondition(g.p.balanceXP==balance && saves.load(0)?.walkBag.diamonds==diamonds+2)
        g.creditDuo([4,0,0,0]);g.creditDuo([2,0,0,0])
        precondition(g.p.walkBag.diamonds==diamonds+4 && g.gemResult?.amount==4)
        g.dismissDiamondResult()
        sidebar(g,"LeftDefault")
        sidebar(g,"LeftQuest",tracking:true)
        partyPanel(g,m)
        partyRecovery(g,row,h,stats)
        levelGap(g,row,h)
        g.b.p.level=20
        let lease=UUID().uuidString
        var failures=1,unread=true,online=true
        let offline=FriendRow(id:UUID().uuidString,name:"Fern",state:"friend",level:62,job:1,online:false)
        let legacy=try JSONDecoder().decode(FriendRow.self,from:Data("""
        {"id":"\(friend)","name":"Astra","state":"friend","level":45,"job":2}
        """.utf8))
        precondition(legacy.online==nil && !g.friends.online(legacy))
        let incoming=FriendRow(id:UUID().uuidString,name:"Nana",state:"incoming",level:22,job:0)
        g.friends.api={ [weak friends=g.friends] body,reply in
            switch body["op"] as? String {
            case "borrow":reply(SocialReply(hero:h,owner:friend,lease:lease,life:1,seq:0,build:stats))
            case "disband":reply(SocialReply(ok:true))
            case "profile":reply(SocialReply(hero:h))
            case "state":
                var alert=row;alert.unread=unread;alert.online=online
                reply(SocialReply(pending:true,rows:[alert,offline,incoming],cooldown:Double(friends?.remaining ?? 0),unread:unread))
            case "read":
                precondition(body["peer"] as? String==friend)
                unread=false
                reply(SocialReply(ok:true,cleared:true))
            case "report":
                if failures>0 {failures-=1;reply(SocialReply(error:"network"))}
                else {reply(SocialReply(ok:true))}
            default:reply(SocialReply(pending:true))
            }
        }
        g.updateFriends(1)
        precondition(g.friends.pending && g.friends.hasAlerts)
        g.friends.pending=false;g.friends.unread=true
        precondition(g.friends.hasAlerts)
        g.b.p.loseExperience();g.b.p.loseExperience()
        for width in [1067.0,1300,1410] {
            g.w=width;g.inset=width==1067 ? 20:80
            g.render()
            let more=g.buttons.first{$0.action == .menu(.more)}!.bounds
            g.touch(97,CGPoint(x:more.midX,y:more.midY),true);g.touch(97,nil);g.render()
            let item=g.buttons.first{$0.action == .menu(.friends)}!
            precondition(!g.buttons.contains{$0.action != item.action && $0.bounds.intersects(item.bounds.insetBy(dx:2,dy:2))})
            g.act(.resume)
        }
        g.w=1300
        if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"debt")}
        partyShortcut(g,friend)
        g.act(.menu(.friends));g.act(.friend(.tab(0)));g.render()
        if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"friends")}
        precondition(g.friends.visible.first?.unread==true && g.friends.hasAlerts)
        precondition(g.friends.online(g.friends.visible[0]) && !g.friends.online(g.friends.visible[1]))
        online=false
        g.updateFriends(5.1)
        precondition(!g.friends.online(g.friends.visible[0]) && g.friends.hasAlerts)
        g.act(.friend(.tab(1)));g.render()
        precondition(g.friends.visible.first?.state=="incoming")
        if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"invite")}
        g.act(.friend(.tab(0)))
        g.friends.conversation={ [weak f=g.friends] recipient,_ in
            precondition(recipient.id==friend)
            let message=DirectMessage(id:"1700000000000-000000000000000000000000",text:"Hi",time:1,mine:false)
            f?.displayed(friend,SocialReply(messages:[message],unreadID:message.id),after:nil)
        }
        g.act(.friend(.chat(friend)))
        precondition(!g.friends.unread && g.friends.visible.first?.unread==false && g.friends.hasAlerts)
        g.friends.pending=false
        precondition(!g.friends.hasAlerts)
        g.act(.friend(.view(friend)));g.render()
        precondition(g.buttons.contains{$0.action == .friend(.borrow(friend))})
        if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"borrow")}
        g.act(.friend(.borrow(friend)))
        let b=g.b,ally=g.b.ally!
        precondition(b.screen == .field && ally.hp==m.maxHP*50)
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        b.tick(0.05)
        precondition(b.camp != nil && ally.summon)
        b.load(1)
        let foe=Foe(0,1,b.x+24,0,0,map:1)
        foe.hp=1;b.enemies=[foe]
        let start=b.p.balanceXP,earned=b.p.experience(for:foe).base
        b.tick(0.05)
        precondition(ally.portal>0 && ally.x<b.x)
        if ProcessInfo.processInfo.environment["SNAP"] != nil {
            for _ in 0..<40 {b.tick(1/120.0)}
            FriendsTests.snapshot(g,"portal")
        }
        for _ in 0..<200 where foe.hp>0 {b.tick(1/120.0)}
        precondition(b.killed==1 && b.p.coins>0 && b.p.balanceXP==start+earned)
        precondition(g.friends.inbox.first?.kills==[[0,1]])
        g.sendPartyReport()
        let replay=Friends();replay.restore(saves)
        precondition(replay.inbox.first?.sealed==true && replay.inbox.first?.seq==1)
        g.sendPartyReport()
        precondition(g.friends.inbox.isEmpty)
        ally.hp=1;b.load(1)
        b.enemies=[Foe(29,100,b.x-93,0,0)]
        for _ in 0..<300 where b.ally != nil {ally.tick(b,0.015)}
        precondition(b.ally==nil && g.friends.remaining>=1799)
        let me=UUID().uuidString.lowercased()
        let mine=TownPerson(id:me,presence:UUID().uuidString,pose:TownPose(x:400,y:0,face:1,air:false),hero:nil,speech:nil,remaining:0,mine:true)
        let peer=TownPerson(id:friend,presence:UUID().uuidString,pose:TownPose(x:720,y:0,face:-1,air:false),
                          hero:h,speech:TownSpeech(text:"ทักทายจากแคมป์"),remaining:9,mine:nil)
        try checkCampPets(g,peer)
        do {
            final class Link:CampLink {
                var event:((CampEvent)->Void)?
                var writes=[(TownPose,Int?,Int?)]()
                var didStop=false
                func identify(_ pass:CampPass,_ zone:Int,_ emit:@escaping (CampEvent)->Void){
                    event=emit;emit(.identity("proof"))
                }
                var signals=[CampSignal.Kind]()
                func signal(_ to:Int,_ target:String,_ id:String,_ kind:CampSignal.Kind,_ done:@escaping(Bool)->Void) {
                    signals.append(kind);done(true)
                }
                func listen(){event?(.connected)}
                func send(_ pose:TownPose,_ emote:Int?,_ action:Int?){writes.append((pose,emote,action))}
                func stop(){didStop=true}
            }
            let room=SocialCamp(),link=Link(),session=UUID().uuidString
            room.joined=true;room.checkingPresence=false
            room.bridge.makeLink={link}
            let pass=CampPass(projectID:"freitag-radar",appID:"1:388907590280:ios:ba6e1413c43ddfaaa7f53d",apiKey:"test",
                              databaseURL:"https://freitag-radar-default-rtdb.asia-southeast1.firebasedatabase.app",session:room.visit,seat:1)
            room.bridge.accept(SocialReply(campPass:pass,mixed:false),renewing:false)
            var body=[String:Any]()
            room.bridge.request(&body,entering:false)
            precondition(body["proof"] as? String=="proof" && !room.bridge.connected)
            room.bridge.accept(SocialReply(mixed:false,renewed:true),renewing:true)
            let guest=TownPerson(id:friend,presence:peer.presence,pose:TownPose(x:1,y:0,face:-1,air:false,session:session,ready:true),seat:2,hero:h,speech:nil,remaining:0,mine:nil)
            room.apply([mine,guest])
            let existing=room.guests[0]
            precondition(existing.title == .rookie)
            var cached=guest;cached.hero=nil;cached.titleID="chosen"
            room.apply([mine,cached])
            precondition(existing === room.guests[0] && existing.title == .chosen)
            cached.titleID="unknown";room.apply([mine,cached])
            precondition(existing.title == .rookie)
            do {
                let old=g.town,screen=g.b.screen
                g.town=room;g.b.screen = .field
                let id=String(repeating:"a",count:32)
                func mail(_ kind:CampSignal.Kind,_ t:Double=4000,_ now:Double=4000) {
                    let msg=CampSignal(s:session,r:room.visit,id:id,kind:kind,t:t)
                    link.event?(.challenge(2,msg,now));g.updateCampDuel()
                }
                mail(.offer,3000,34000);precondition(g.campDuel==nil)
                mail(.offer);g.render()
                precondition(g.campDuel?.stage == .incoming && g.buttons.count==2)
                if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"invitation")}
                g.act(.town(.challenge(false)))
                precondition(link.signals == [.decline] && g.campDuel==nil)
                mail(.offer);precondition(g.campDuel==nil)
                mail(.offer,4500,4500);mail(.cancel,4600,4600)
                precondition(g.campDuel==nil)
                g.requestCampDuel(room.guests[0])
                precondition(g.campDuel?.stage == .outgoing && link.signals.last == .offer)
                mail(.decline)
                precondition(g.campDuel?.stage == .outgoing)
                g.campDuel!.pair(g.p,network:false)
                let invite=g.campDuel!
                g.suspend(temporaryInterruption:true)
                precondition(g.campDuel===invite && invite.stage == .pairing && room.bridge.connected)
                precondition(!invite.expired(at:ProcessInfo.processInfo.systemUptime+11.5))
                precondition(invite.expired(at:ProcessInfo.processInfo.systemUptime+12.1))
                g.updateCampDuel(now:ProcessInfo.processInfo.systemUptime+12.1)
                precondition(invite.stage == .failed && link.signals.last == .fail && g.duel==nil)
                g.act(.town(.challenge(false)))
                mail(.offer,5000,5000)
                let receiver=g.campDuel!
                receiver.pair(g.p,network:false)
                g.updateCampDuel(now:ProcessInfo.processInfo.systemUptime+12.1)
                precondition(receiver.stage == .failed && receiver.room==nil && g.duel==nil)
                g.act(.town(.challenge(false)))
                g.requestCampDuel(room.guests[0])
                let broken=g.campDuel!
                broken.pair(g.p,network:false)
                broken.room!.link.failed?();g.updateCampDuel()
                precondition(broken.stage == .failed && broken.room==nil && link.signals.last == .fail && g.duel==nil)
                g.act(.town(.challenge(false)));g.town=old;g.b.screen=screen
                print("PASS invitation, stale seat, decline, cancel, wrong ticket and Wi-Fi failure")
            }
            for _ in 0..<50 {room.bridge.tick(0.02,mine.pose)}
            precondition(room.bridge.active && link.writes.count==1)
            for i in 1...50 {room.bridge.tick(0.02,TownPose(x:i,y:i,face:1,air:true))}
            precondition((9...10).contains(link.writes.count))
            precondition(room.bridge.react(1,2))
            room.bridge.tick(0.25,mine.pose)
            precondition(link.writes.last?.1==10)
            var frame=CampFrame(session:session,x:130,y:200,face:1,air:true,t:8000,e:4,at:7500)
            link.event?(.frame(2,frame,8000))
            room.apply([mine,guest])
            precondition(room.guests.first?.pose.x==130 && room.guests.first?.speech?.emoji==4)
            frame=CampFrame(session:session,x:222,y:0,face:-1,air:false,t:7900)
            link.event?(.frame(2,frame,8000))
            precondition(room.guests.first?.pose.x==130)
            // Movement times are regular on the sender; arrival alternates
            // between short bursts and long gaps. No stalling between samples.
            for fps in [30,60,120] {
                let walk=Visitor(peer,h),dt=1/Double(fps)
                var step=0,previous=walk.x
                for tick in 0..<(fps*3) {
                    let time=Double(tick)*dt
                    if step<24 && time>=Double(step)*0.12 + [0.0,0.042,0.01,0.060][step%4] {
                        step+=1
                        let dest=TownPose(x:720+30*step,y:0,face:1,air:false)
                        walk.receive(dest,stamp:Double(step)*120)
                    }
                    walk.advance(dt)
                    if time>0.35 && time<2.8 {
                        let velocity=(walk.x-previous)/dt
                        precondition(velocity>80 && velocity<400,"walk \(velocity) at \(time)")
                    }
                    previous=walk.x
                }
                for _ in 0..<fps {walk.advance(dt)}
                precondition(walk.x==1440 && walk.gait.weight==0)
                walk.receive(TownPose(x:1430,y:0,face:-1,air:false),stamp:6200)
                for _ in 0..<fps {walk.advance(dt)}
                precondition(walk.facing == -1 && walk.x==1430)
                walk.receive(TownPose(x:190,y:0,face:1,air:false),stamp:6500)
                precondition(walk.x==190 && walk.gait.weight==0)
            }
            room.bridge.tick(0.01,mine.pose,0)
            room.bridge.tick(0.14,mine.pose)
            precondition(link.writes.last?.2==0)
            let count=link.writes.count
            room.bridge.tick(0.25,mine.pose)
            precondition(link.writes.count==count)
            let visitor=room.guests[0]
            frame=CampFrame(session:session,x:133,y:200,face:1,air:true,t:8200,a:0,ts:8200)
            link.event?(.frame(2,frame,8250))
            room.apply([mine,guest])
            precondition(visitor.shows.count==1 && visitor.motion.attack==nil)
            visitor.advance(0.46)
            precondition(visitor.motion.attack != nil && visitor.motion.style == .shoot)
            frame=CampFrame(session:session,x:145,y:190,face:1,air:true,t:8350,a:0,ts:8200)
            link.event?(.frame(2,frame,8400))
            precondition(visitor.shows.count==1)
            visitor.advance(2)
            room.apply([mine,guest])
            precondition(visitor.shows.isEmpty && visitor.motion.attack==nil)
            frame=CampFrame(session:session,x:145,y:190,face:1,air:true,t:9000,a:6,ts:9000)
            link.event?(.frame(2,frame,11000))
            precondition(visitor.shows.isEmpty)
            for id in [4,5,8,11,14,18,26] {precondition(!CampAction.valid(id))}
            print("PASS buffered movement 30/60/120 FPS, stop, reverse, teleport, idle attack, stale/duplicate action")
            link.event?(.removed(2,"previous"));precondition(room.guests.count==1)
            link.event?(.removed(2,session))
            precondition(room.guests.isEmpty && room.checkingPresence && link.didStop && !room.bridge.connected)
            let before=link.writes.count
            link.event?(.frame(2,frame,9001));room.bridge.tick(1,mine.pose,1)
            precondition(link.writes.count==before && room.guests.isEmpty)
            room.checkingPresence=false;link.didStop=false
            room.bridge.accept(SocialReply(campPass:pass,mixed:false),renewing:false)
            room.bridge.accept(SocialReply(mixed:false,renewed:true),renewing:true)
            link.event?(.offline);room.apply([mine,guest])
            precondition(!room.bridge.connected && room.guests.count==1)
            link.event?(.connected);room.bridge.accept(SocialReply(mixed:true),renewing:false)
            precondition(!room.bridge.active && room.bridge.connected)
            room.bridge.accept(SocialReply(renewed:false),renewing:true)
            link.event?(.connected)
            precondition(!room.bridge.connected && link.didStop && room.bridge.proof==nil)
            print("PASS realtime camp grants, idle suppression, movement, reactions, stale packets, disconnect and mixed versions")
        }
        jumpPlayback(peer,h)
        quietCamp(g,mine,peer)
        let future="""
        {"people":[{"id":"\(me)","presence":"\(mine.presence)","mine":true,"remaining":0,
          "pose":{"x":400,"y":0,"face":1,"air":false},"hero":{"worn":"future"}}]}
        """
        let decoded=try! JSONDecoder().decode(SocialReply.self,from:Data(future.utf8))
        precondition(decoded.people?.first?.mine==true && decoded.people?.first?.hero==nil)
        var full=false,visits=0,leaves=0,send=false
        let previous=DirectMessage(id:"earlier",text:"Old",time:100,mine:false,name:"Other")
        let latest=DirectMessage(id:"latest",text:"ไปล่าบอสกันไหม",time:101,mine:false,name:"Astra")
        var delayed:((SocialReply)->Void)?
        g.friends.api={body,reply in
            switch body["op"] as? String {
            case "campJoin":
                visits+=1;precondition(body["zone"] as? Int==b.camp!.zone)
                let route=body["route"] as! [String:Any]
                precondition(route["stage"] as? Int==b.stage.id && route["origin"] as? Int==b.camp!.visit.origin)
                precondition(route["viaGate"] as? Bool==true)
                reply(full ? SocialReply(solo:true):SocialReply(people:[mine,peer]))
            case "campMove":
                precondition(body["known"] as? [String]==[peer.presence])
                var cached=peer;cached.hero=nil
                reply(SocialReply(people:[mine,cached]))
            case "campInspect":reply(SocialReply(hero:h,relation:"new"))
            case "campChat":
                precondition(body["zone"] as? Int==b.camp?.zone && body["peer"]==nil)
                if visits==1 {delayed=reply}
                else if let after=body["after"] as? String {
                    precondition(after==latest.id || after=="sent")
                    reply(SocialReply(messages:[DirectMessage(id:"sent",text:"สวัสดี",time:102,mine:true,name:"Nui")]))
                } else {reply(SocialReply(messages:[previous,latest]))}
            case "campSend":
                precondition(body["text"] as? String=="สวัสดี" && body["peer"]==nil)
                send=true;reply(SocialReply(ok:true,speech:TownSpeech(text:"สวัสดี"),remaining:10))
            case "campEmoji":reply(SocialReply(ok:true,speech:TownSpeech(emoji:body["icon"] as? Int),remaining:4))
            case "campMotion":reply(SocialReply(ok:true,speech:TownSpeech(motion:body["icon"] as? Int),remaining:4))
            case "campLeave":leaves+=1;reply(SocialReply(ok:true))
            case "request":precondition(body["peer"] as? String==friend);reply(SocialReply(ok:true))
            default:preconditionFailure("Unexpected call")
            }
        }
        g.friends.conversation={row,call in
            precondition(row.state=="camp" && row.level==2)
            call(["op":"chat","peer":"camp"]){reply in precondition(reply.messages?.count==2)}
            call(["op":"send","peer":"camp","text":"สวัสดี"]){_ in}
        }
        for first in [1,11,21,31,41] {
            b.load(first,visit:CampVisit(origin:first,viaGate:true))
            g.updateTown(0.01);g.updateTown(2.1)
            precondition(g.town.online && g.town.guests.count==1)
        }
        delayed?(SocialReply(messages:[DirectMessage(id:"old camp",text:"Wrong zone",time:200,mine:false)]))
        precondition(g.town.latest?.id==latest.id && g.town.previewText("Nui")=="Astra  ·  ไปล่าบอสกันไหม")
        g.town.beginRead();g.town.finishRead(SocialReply(messages:[previous]))
        precondition(g.town.latest?.id==latest.id)
        b.x=518;b.cam=0
        do {
            let prior=g.town.guests,queue=b.queue.count,effects=b.effects.count,hp=b.hp,mp=b.mp
            for job in 0...3 {
                let local=Battle(Profile(job:job))
                local.load(1,visit:CampVisit(origin:1,viaGate:true))
                local.cast(0)
                precondition(local.campAction==CampAction.encode(0,local.heroMotion.style))
                local.campAction=nil;local.cast(0);precondition(local.campAction==nil)
                local.load(1);local.cast(0);precondition(local.campAction==nil)
                for id in [1,2,3,6,7,9,10] {
                    var trained=Profile(job:job)
                    trained.level=100;trained.unlockedClass=3;trained.mastery.ranks[id]=1
                    let battle=Battle(trained)
                    battle.load(1,visit:CampVisit(origin:1,viaGate:true))
                    battle.mp=0;battle.cast(id);precondition(battle.campAction==nil)
                    battle.mp=100;battle.cast(id)
                    precondition(battle.campAction.map{$0%16}==id)
                    battle.campAction=nil;battle.cast(id);precondition(battle.campAction==nil)
                }
                for code in [0,1,2,3,6,7,9,10,12,13,16,17,22,25] {
                    let actor=Visitor(peer,h)
                    actor.model=Profile(job:job)
                    g.town.guests=[actor]
                    actor.receive(peer.pose,stamp:1000,action:code,at:1000,width:g.w)
                    if [6,9].contains(code%16) {
                        let field=actor.shows[0].invocation!.field!
                        precondition(field.width==g.w && field.origin==Joint(720,60) && field.bottom == -145)
                        local.x=720;local.y=0;local.face = -1;local.viewWidth=g.w
                        local.cam=FieldCamera.left(at:720,viewWidth:g.w,worldWidth:CityCamp.width)
                        let actual=local.masterField(-1)
                        precondition(field.span==actual.span && field.left==actual.left)
                        let skill=actor.shows[0].skill
                        if skill.id==9 {precondition(actor.shows[0].invocation?.target==actual.supremeFocus(skill))}
                    }
                    actor.advance(0.075)
                    if code%16==0 {precondition(actor.motion.attack != nil)}
                    if job==3 && code%16==1 {precondition(actor.motion.doubleCutProgress != nil)}
                    g.townArt(0,110)
                    actor.advance(0.17);g.townArt(0,110)
                    if (code==6 || code==1) && ProcessInfo.processInfo.environment["SNAP"] != nil {
                        FriendsTests.snapshot(g,"camp-skill-\(job)-\(code)")
                    }
                    actor.advance(1.7);precondition(actor.shows.isEmpty)
                }
            }
            g.town.guests=prior
            precondition(b.queue.count==queue && b.effects.count==effects && b.hp==hp && b.mp==mp)
            print("PASS all four visitor rigs, casts and cards are cosmetic only")
        }
        func snapshot(_ name:String) {
            if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,name)}
        }
        for width in [1067.0,1300,1410] {
            g.w=width;g.inset=width==1067 ? 20:80
            g.render()
            precondition(g.buttons.contains{$0.action == .town(.view(friend))})
            let button=g.buttons.first{$0.action == .town(.chat)}!
            precondition(button.bounds.width>200 && button.bounds.minX==g.stickCenter.x+WalkStick.radius+12)
            let overlaps=g.buttons.filter{$0.action != button.action && $0.bounds.intersects(button.bounds.insetBy(dx:3,dy:3))}
            precondition(overlaps.isEmpty,"\(overlaps)")
        }
        g.w=1300
        g.render();snapshot("CampPreview")
        let chat=g.buttons.first{$0.action == .town(.chat)}!.bounds
        g.touch(1,CGPoint(x:chat.minX+12,y:chat.midY),true);g.touch(1,nil)
        precondition(send && g.town.speech?.text=="สวัสดี")
        precondition(g.town.previewText("Nui")=="Nui  ·  สวัสดี")
        snapshot("town")
        let samples=[String(repeating:"สวัสดีเพื่อน ๆ วันนี้ไปล่าบอสกันไหม 😃 ",count:3),
                     String(repeating:"W",count:160),String(repeating:"👩🏻‍🚀",count:30)]
        for text in samples {
            let line=g.town.previewLine(text,width:152)
            precondition(line.hasSuffix("…") && !line.contains("�") && !line.contains("\n"))
            let lines=g.town.lines(text)
            precondition(lines.count>1 && lines.joined()==text)
        }
        let tiny=g.speechWidth(["Hi"],"Nui"),regular=g.speechWidth(["สวัสดีชาวแอสตรา"],"Nui")
        let large=g.speechWidth(g.town.lines(samples[1]),"Nui")
        precondition(tiny<regular && regular<large && large<=332)
        precondition(g.speechWidth(["Hi"],"A longer name")>tiny)
        for width in [tiny,regular,large] {
            for x in [1.0,g.w/2,g.w-1] {
                let box=g.chatFrame(x,309,63,[],width:width)
                precondition(box.width==width && box.minX>=g.inset && box.maxX<=g.right)
            }
        }
        print("PASS adaptive bubble widths, Thai wrapping and safe insets")
        let longBox=g.chatFrame(518,309,109,[])
        let replyBox=g.chatFrame(720,309,63,[longBox])
        precondition(!replyBox.intersects(longBox) && replyBox.maxY<=438)
        precondition(replyBox.minY>g.bottom+294 || replyBox.maxX<g.right-325)
        for width in [1067.0,1300,1410] {
            g.w=width
            for x in [1.0,width/2,width-1] {
                let frame=g.chatFrame(x,309,63,[])
                precondition(frame.minX>=g.inset && frame.maxX<=g.right && frame.maxY<=438)
            }
        }
        g.w=1300
        let short=g.town.speech
        g.town.speech=TownSpeech(text:samples[0])
        snapshot("longChat")
        g.town.speech=short
        g.updateTown(9.99);precondition(g.town.speech != nil)
        g.updateTown(0.02);precondition(g.town.speech==nil)
        precondition(g.town.latest?.id=="sent" && g.town.previewText("Nui")=="Nui  ·  สวัสดี")
        print("PASS single-line camp preview, late reply, room isolation, send, expiry and full bar tap")
        func reactions()->[CampSticker:Int] {
            var icons=[CampSticker:Int]()
            g.draw={ink,_,r,_,_,_,_ in
                // Exclude the permanent tray button.
                if case .campSticker(let id,let frame)=ink,r.width>36 {icons[id]=frame}
            }
            g.render();g.draw=nil
            return icons
        }
        g.act(.town(.tray(0)));snapshot("emoji")
        for (width,inset) in [(1067.0,80.0),(1300,80),(1410,94)] {
            g.w=width;g.inset=inset
            precondition(reactions().count==8)
            let items=g.buttons.filter{if case .town(.react)=$0.action {return true};return false}
            precondition(items.count==8)
            for item in items {
                precondition(item.bounds.width>=44)
                for button in g.buttons where button.action != item.action {
                    if case .town(.view)=button.action {continue}
                    precondition(!button.bounds.intersects(item.bounds.insetBy(dx:0.1,dy:0.1)),"\(button.action) obstructs stickers")
                }
            }
            if width==1067 {snapshot("emoji-compact")}
        }
        g.w=1300;g.inset=80
        for icon in CampSticker.allCases {
            if g.town.tray==nil {g.act(.town(.tray(0)))}
            g.act(.town(.react(0,icon.rawValue)))
            precondition(g.town.speech?.emoji==icon.rawValue && reactions()==[icon:0])
            g.town.remaining=3.65
            precondition(reactions()[icon] != nil && reactions()[icon] != 0)
            snapshot("sticker-\(icon.rawValue)")
            b.p.reduced=true
            precondition(reactions()==[icon:0])
            b.p.reduced=false
        }
        let visitor=g.town.guests[0]
        visitor.speech=TownSpeech(emoji:0);visitor.remaining=2.92
        precondition(reactions().count==2)
        visitor.speech=TownSpeech(motion:0)
        for i in 0...2 {
            g.act(.town(.tray(1)));g.render()
            precondition(g.buttons.contains{$0.action == .town(.react(1,i))})
            if i==0 {snapshot("faces")}
            g.act(.town(.react(1,i)));precondition(g.town.speech?.motion==i)
            precondition(reactions().isEmpty)
            snapshot("motion\(i)")
        }
        visitor.speech=TownSpeech(emoji:8)
        precondition(reactions().isEmpty)
        print("PASS aligned HUD, eight animated camp stickers and face-only motions for host and guest")
        let otherID=UUID().uuidString.lowercased()
        let other=TownPerson(id:otherID,presence:UUID().uuidString,pose:peer.pose,hero:h,speech:nil,remaining:0,mine:false)
        g.town.apply([mine,peer,other])
        g.act(.town(.view(otherID)));g.render()
        g.act(.town(.browse(1)));precondition(g.town.selected?.id==friend)
        g.render();snapshot("visitor")
        precondition(b.screen == .visitor && g.buttons.contains{$0.action == .town(.invite)})
        g.act(.town(.invite));precondition(g.town.relation=="sent")
        g.act(.town(.duel));g.render();snapshot("pvp")
        precondition(g.duel==nil && g.campDuel?.stage == .failed && b.screen == .field)
        g.act(.town(.challenge(false)));g.duelAction(.open);g.render()
        precondition(g.duel?.page == .lobby && b.screen == .field)
        precondition(!g.buttons.contains{$0.bounds.contains(CGPoint(x:g.mid+185,y:116))})
        g.duelAction(.back)
        b.load(1);g.updateTown(0.01)
        precondition(leaves==5 && g.town.guests.isEmpty)
        full=true
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        g.updateTown(1);g.updateTown(40);g.render()
        precondition(visits==6 && g.town.solo && g.town.guests.isEmpty && b.screen == .field && g.town.latest==nil)
        b.load(1,visit:CampVisit(origin:1,viaGate:true))
        var old:((SocialReply)->Void)?
        var joins=0
        let overlap=TownPerson(id:friend,presence:peer.presence,pose:TownPose(x:Int(b.x),y:0,face:1,air:false),
                               hero:h,speech:peer.speech,remaining:9,mine:nil)
        g.friends.api={body,done in
            if body["op"] as? String=="campJoin" {
                joins+=1
                if joins==1 {old=done;return}
                done(SocialReply(people:[mine,overlap]))
            } else if body["op"] as? String=="campMove" {done(SocialReply(error:"expired"))}
            else if body["op"] as? String=="campChat" {done(SocialReply(messages:[]))}
        }
        g.updateTown(0.1);g.updateTown(13)
        old?(SocialReply(error:"network"))
        precondition(joins==2 && g.town.online && g.town.issue==nil)
        let visible=g.town.guests[0]
        let fixedX=visible.x
        precondition(abs(fixedX-b.x)<1)
        // Walking in either direction through a guest cannot displace their
        // sprite or the tappable region (including on a shared spawn point).
        for step in [-80.0,-40,0,40,80,40,0,-40,-80,0] {
            b.x=fixedX+step
            g.updateTown(0.01);g.render()
            let hit=g.buttons.first{$0.action == .town(.view(friend))}!
            precondition(visible.x==fixedX && abs(hit.bounds.midX+b.cam-fixedX)<0.01)
        }
        if ProcessInfo.processInfo.environment["SNAP"] != nil {FriendsTests.snapshot(g,"arrival")}
        g.updateTown(1);precondition(!g.town.online)
        g.updateTown(0.1);precondition(g.town.online && joins==3)
        g.friends.api={_,done in done(SocialReply(error:"otherVisit"))}
        g.updateTown(1)
        precondition(g.town.superseded && !g.town.online)
        print("PASS friend presence, DM badge, independent requests, pass-through, chat wrapping and camp recovery")
        print("PASS five shared camps, chat TTL, visitor, invite, gestures, PvP and private overflow")
        print("PASS friend menu, profile, combat stats, summon, full borrower EXP, retry, death and cooldown")
    }
}
#endif
