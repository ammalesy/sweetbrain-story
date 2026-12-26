import Foundation

struct Gate {
    let to:Int, foot:Joint
    var campMap:Int?=nil
    enum Passage {case entrance,exit}
    var passage:Passage?=nil
    var name:String {String(format:"%02d",to)}
}
extension Stage {
    func gates(on terrain:[Ledge])->[Gate] {
        let top=terrain.max{$0.y<$1.y}!
        let places=[Joint(width-99,0),Joint(top.x,top.y),Joint(99,0),Joint(width*0.56,0)]
        var result=[Gate]()
        // Keep the reciprocal field number even on a camp edge. Map 01
        // has a single-ended path to its town instead of a previous map.
        if id<50 {result.append(Gate(to:id+1,foot:places[(id-1)%4],campMap:id%10==0 ? id+1:nil))}
        result.append(Gate(to:max(1,id-1),foot:places[(id+1)%4],campMap:id%10==1 ? id:nil))
        return result
    }
}

// The bag transfer is committed on contact. A paused or interrupted
// animation cannot lose the item or award it twice.
struct GearPickup {
    let gear:Gear,origin:Joint,start:Double
    static let duration=0.36
}

extension Battle {
    func announceGear(_ item:Gear) {
        found.append(item);play(.loot)
        toast("\(item.tier)  \(item.name)  Lv.\(item.level)")
    }
    func leaveGear(_ item:Gear,at foe:Foe) {
        let px=foe.x.clamped(38,stage.width-38)
        // A flying enemy can die over a platform or a gap.
        let floor=ledges.lazy.filter{$0.y<=foe.y+0.01 && $0.supports(px)}.map(\.y).max() ?? 0
        var piles=p.piles
        if let i=piles.firstIndex(where:{$0.y==floor && abs($0.x-px)<38}) {
            piles[i].items.append(item)
        } else {
            piles.append(GearPile(x:px,y:floor,items:[item]))
        }
        p.piles=piles
        fx(.seal,px,floor+5,item.frameColor,86,0.5)
    }
    func collectGear() {
        guard camp==nil else {return}
        if !pickups.isEmpty {pickups.removeAll{age-$0.start>=GearPickup.duration}}
        guard grounded,hp>0,p.bag.count<Profile.bagLimit,!p.piles.isEmpty else {return}
        var piles=p.piles
        let before=p.bag.count
        for i in piles.indices where abs(y-piles[i].y)<1 && abs(x-piles[i].x)<=40 {
            let origin=Joint(piles[i].x,piles[i].y+27)
            while let item=piles[i].items.last,p.keep(item) {
                piles[i].items.removeLast()
                announceGear(item)
                pickups.append(GearPickup(gear:item,origin:origin,start:age))
            }
            if p.bag.count==Profile.bagLimit {break}
        }
        guard p.bag.count>before else {return}
        p.piles=piles.filter{!$0.items.isEmpty}
        save?(p)
    }
}

struct Respawn {
    let slot:Int
    var remaining:Double
}

extension Battle {
    var objectiveMet:Bool {stage.id<p.highest || (stage.id==50 && p.finished)}
    var nearGate:Gate? {
        if let gate=gates.first(where:{abs($0.foot.x-x)<92 && abs($0.foot.y-y)<68}) {return gate}
        guard grounded,y==0,let hidden=secretEntrance,abs(hidden.foot.x-x)<92 else {return nil}
        return hidden
    }
    func warp() {
        guard screen == .field,let gate=nearGate,gate.to<=p.highest else {return}
        if gate.passage == .entrance {
            load(stage.id,secret:SecretVisit(map:stage.id,regularKills:min(regularKills,stage.goal),bossSlain:bossSlain))
        } else if gate.passage == .exit,let visit=p.secretVisit {
            load(visit.map)
            regularKills=visit.regularKills;bossSlain=bossSlain || visit.bossSlain
            if let back=secretEntrance {
                x=back.foot.x;face=x<worldWidth/2 ? 1:-1
                cam=FieldCamera.left(at:x,viewWidth:viewWidth,worldWidth:worldWidth)
            }
        } else if let first=gate.campMap {
            load(first,visit:CampVisit(origin:stage.id,viaGate:true))
        } else {
            // A U-turn in town uses the same field portal as a through trip.
            let source=camp != nil && gate.to==stage.id ? max(1,stage.id-1):stage.id
            load(gate.to)
            arrive(from:source)
        }
        fx(.columns,x,y+57,0x7bf5ff,253,0.63)
        play(.cast)
    }
    func spawn(_ slot:Int) {
        guard (0..<stage.count).contains(slot) else {return}
        // Evenly sample the full run and the elevated ledges, including the summit.
        let groundCount=max(22,stage.count-ledges.count)
        let high=slot>=groundCount
        let upperCount=stage.count-groundCount
        let peak=high ? (ledges.indices.max{ledges[$0].y<ledges[$1].y} ?? 0):0
        let row=high ? ((slot-groundCount)*ledges.count/upperCount+peak)%ledges.count:0
        let ledge=high ? ledges[row]:nil,i=slot%2
        let start=inSecret ? 610.0:395.0
        let end=stage.width-(stage.boss==nil || inSecret ? 205:635)
        let px=ledge?.x ?? start+Double(slot)*(end-start)/Double(groundCount-1)
        let f=Foe(stage.pair[i],stage.levels[i],px,ledge?.y ?? 0,ledge.map{$0.w*0.37} ?? 210)
        f.spawnID=slot;f.timer+=Double(slot%6)*0.24
        enemies.append(f)
    }
    func advanceSpawns(_ dt:Double) {
        if waitingForBoss,let server,!server.signedIn,let t=server.estimate,
           case .defeated(0,let home,let id)=p.bossFields?[stage.id] {
            p.bossFields?[stage.id] = .defeated(until:t+BossRecord.cooldown,previousHome:home,id:id)
            save?(p)
        }
        if waitingForBoss,readyToSpawn {
            enterBossField()
            save?(p)
        }
        for i in waiting.indices.reversed() {
            waiting[i].remaining-=dt
            if waiting[i].remaining<=0 {spawn(waiting.remove(at:i).slot)}
        }
    }
    func recordKill(_ f:Foe) {
        if f.boss {
            defeatBoss(f);bossSlain=true
        } else {
            if f.spawnID>=0 {waiting.append(Respawn(slot:f.spawnID,remaining:3.5))}
            if inSecret {return}
            regularKills+=1
        }
        if !objectiveMet && regularKills>=stage.goal && (stage.boss==nil || bossSlain) {
            if stage.id==50 {p.finished=true}
            p.highest=min(50,stage.id+1)
            p.supplies.add(0)
            play(.win)
            toast(stage.id==50 ? "พิชิตครบ 50 แผนที่แล้ว":"เปิดวาร์ปไปยัง "+Stage(stage.id+1).name)
        }
    }
    func slotID(_ slot:Int)->Int {
        guard p.mastery.slots.indices.contains(slot) else {return -1}
        let id=p.mastery.slots[slot]
        if Skill.card(id) && p.skillRank(id)==0 {return -1}
        return id
    }
    func remaining(_ id:Int)->Double {
        id==Skill.seeker ? (p.cardBook?.seekerWait ?? 0):id==Skill.teleport ? (p.cardBook?.teleportWait ?? 0):cooldowns[id]
    }
    func teleport() {
        guard screen == .field,hp>0,p.teleportRank>0,remaining(Skill.teleport)<=0 else {return}
        let destination=(x+face*viewWidth*Skill.travelFraction).clamped(38,stage.width-38)
        guard abs(destination-x)>0.001 else {return}
        let start=x,skill=p.skill(Skill.teleport)
        stopRoute()
        p.cardBook?.teleportWait=skill.cooldown
        // Keep world height, including in midair. A gap on the far side must
        // lead to a fall, without granting a second jump or crossing a gate.
        cancelDescent();x=destination;dash=0;vx=0
        if grounded && y>0 && !ledges.contains(where: {abs($0.y-y)<0.01 && $0.supports(x)}) {
            grounded=false;grace=0
        }
        if hunter.enabled {hunter=Hunter(enabled:true)}
        cam=FieldCamera.left(at:x,viewWidth:viewWidth,worldWidth:stage.width)
        for px in [start,x] {
            fx(.portal,px,y+51,skill.color,162,0.44,0,0,face)
        }
        if !p.reduced {
            for i in 1...6 {
                let fraction=Double(i)/7
                fx(.echo,start+(x-start)*fraction,y,skill.color,109,0.09+fraction*0.13,0,0,face)
            }
            sparks(x,y+40,0x7dffeb,14)
        }
        skillName="Teleport  Lv. \(skill.rank)";banner=0.60
        play(.combat(.skill(skill.name)));save?(p)
    }
    func activate(_ slot:Int) {
        let id=slotID(slot)
        guard id>=0,remaining(id)<=0 else {return}
        cast(id)
    }
    var concealed:Bool {p.job==3 && buffs[2]>0}
    var powerBonus:Double {
        let primary=buffs[10]>0 ? [0.0,0.32,0.30,0.22][p.job]:0
        return 1+primary+(p.job==0 && buffs[7]>0 ? 0.20:0)
    }
    var protection:Double {
        if p.job==0 {return (buffs[3]>0 ? 0.76:1)*(buffs[7]>0 ? 0.90:1)}
        return p.job==1 && buffs[7]>0 ? 0.70:1
    }
    func buff(_ skill:Skill) {
        buffs[skill.id]=skill.duration
        if skill.spell != nil {
            let centre=Joint(x,y+54)
            invocations.append(Invocation(skill:skill,origin:centre,target:centre,dir:face))
        } else {
            fx(.smoke,x,y+50,0x928eff,169,0.38)
            fx(.echo,x,y,0x928eff,100,0.34,-face*114,0,face)
        }
    }
    func timers(_ dt:Double) {
        if camp==nil {cardTimers(dt)}
        if p.job==0 && buffs[10]>0 {hp=min(p.maxHP,hp+min(dt,buffs[10])*p.maxHP*0.02)}
        if p.job==1 && buffs[3]>0 {mp=min(p.maxMP,mp+18.4*min(dt,buffs[3]))}
        for i in cooldowns.indices {
            if buffs[i]>0 {buffs[i]=buffs[i]<=dt+1e-9 ? 0:buffs[i]-dt}
            if cooldowns[i]>0 {cooldowns[i]=cooldowns[i]<=dt+1e-9 ? 0:cooldowns[i]-dt}
        }
        shield=max(0,shield-dt)
        contactGrace=max(0,contactGrace-dt)
        flinch=max(0,flinch-dt)
        for i in drinkWait.indices {drinkWait[i]=max(0,drinkWait[i]-dt)}
    }
}
