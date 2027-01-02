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
        if hasNext {result.append(Gate(to:id+1,foot:places[(id-1)%4],campMap:id%10==0 ? id+1:nil))}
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
        toast("\(item.tier)  \(item.name(for:p.job))  Lv.\(item.level)")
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
            while let item=piles[i].items.last,p.keep(item,append:screen != .field) {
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
    var nearGate:Gate? {
        if let gate=gates.first(where:{abs($0.foot.x-x)<92 && abs($0.foot.y-y)<68}) {return gate}
        guard grounded,y==0,let hidden=secretEntrance,abs(hidden.foot.x-x)<92 else {return nil}
        return hidden
    }
    func warp() {
        guard fieldActionsAllowed,let gate=nearGate else {return}
        // Preserve the one-time potion on the first crossing to a new area.
        if gate.to>p.highest {p.supplies.add(0)}
        if gate.passage == .entrance {
            load(stage.id,secret:SecretVisit(map:stage.id,regularKills:min(regularKills,SecretVisit.savedKillLimit),bossSlain:bossSlain))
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
        showWarpArrival()
    }
    func showWarpArrival() {
        fx(.columns,x,y+57,0x7bf5ff,253,0.63)
        play(.event(.warp))
    }
    private var regularCount:Int {inSecret ? 10:stage.count}
    private var groundCount:Int {
        if let street=stage.street,!inSecret {return regularCount-street.patrols.count}
        return min(regularCount,max(22,regularCount-ledges.count))
    }
    private var groundSpan:ClosedRange<Double> {
        let start=inSecret ? 610.0:395.0
        return start...(stage.width-(stage.boss==nil || inSecret ? 205:635))
    }

    private var groundSellers:[Double] {
        guard !inSecret,let street=stage.street else {return []}
        return street.sellers.filter{$0.y==0}.map(\.x)
    }
    func spawnMonsters() {
        // Jitter one point per strip, then shuffle the two species across the map.
        // Spatial randomness must not advance the combat/loot generator.
        let span=groundSpan,step=(span.upperBound-span.lowerBound)/Double(groundCount)
        let sellers=groundSellers
        let ground=(0..<groundCount).map { i in
            let start=span.lowerBound+Double(i)*step
            let sample=start+Double.random(in:0.12...0.88)*step
            guard let seller=sellers.first(where:{abs($0-sample)<98}) else {return sample}
            let left=start+0.04*step,right=start+0.96*step
            return seller-left>right-seller ? left:right
        }.shuffled()
        for slot in 0..<regularCount {spawn(slot,groundX:slot<ground.count ? ground[slot]:nil)}
    }

    private func respawnX()->Double {
        let occupied=enemies.filter{$0.base==0}.map(\.home)+groundSellers
        let span=groundSpan
        // A returning monster can appear anywhere. Prefer room to patrol.
        let spacing=(span.upperBound-span.lowerBound)/Double(groundCount)*0.50
        var best=span.lowerBound,clearance = -1.0
        for _ in 0..<16 {
            let point=Double.random(in:span)
            let gap=occupied.reduce(abs(x-point)){min($0,abs($1-point))}
            if gap>clearance {best=point;clearance=gap}
            if gap>=spacing {break}
        }
        return best
    }

    private func spawn(_ slot:Int,groundX:Double?=nil) {
        guard camp==nil,(0..<regularCount).contains(slot),enemies.count<Stage.enemyLimit,
              !enemies.contains(where:{$0.spawnID==slot}) else {return}
        let ledge:Ledge?
        if slot<groundCount {ledge=nil}
        else if let street=stage.street {
            ledge=street.patrols[slot-groundCount]
        }
        else if slot==groundCount {ledge=ledges.max{$0.y<$1.y}}
        else {
            let summit=stage.summit
            ledge=ledges.filter { platform in
                platform.y<summit && !enemies.contains{$0.base==platform.y && platform.supports($0.home)}
            }.randomElement()
        }
        let px=ledge.map{$0.x+Double.random(in:-0.11...0.11)*$0.w} ?? groundX ?? respawnX()
        let i=slot%2
        let f=Foe(stage.pair[i],stage.levels[i],px,ledge?.y ?? 0,ledge.map{$0.w*0.37} ?? 210,map:stage.id)
        f.spawnID=slot;f.timer+=Double(slot%6)*0.24
        enemies.append(f)
    }
    func advanceSpawns(_ dt:Double) {
        if waitingForBoss,let server,!server.signedIn,let t=server.estimate,
           case .defeated(0,let home,let id)=fieldBoss {
            fieldBoss = .defeated(until:t+BossRecord.cooldown,previousHome:home,id:id)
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
        guard !stage.hasNext,camp==nil,!inSecret,!p.finished,
              regularKills>=Stage.finalKillGoal,bossSlain else {return}
        p.finished=true
        p.supplies.add(0)
        play(.win)
        toast("พิชิตครบ 50 แผนที่แล้ว")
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
        guard fieldActionsAllowed,hp>0,p.teleportRank>0,remaining(Skill.teleport)<=0 else {return}
        let destination=(x+face*viewWidth*Skill.travelFraction).clamped(38,movementLimit)
        guard abs(destination-x)>0.001 else {return}
        let start=x,skill=p.skill(Skill.teleport)
        stopRoute()
        if camp != nil {campAction=Skill.teleport}
        p.cardBook?.teleportWait=skill.cooldown
        // Keep world height, including in midair. A gap on the far side must
        // lead to a fall, without granting a second jump or crossing a gate.
        cancelDescent();x=destination;dash=0;vx=0
        if grounded && y>0 && !ledges.contains(where: {abs($0.y-y)<0.01 && $0.supports(x)}) {
            grounded=false;grace=0
        }
        if hunter.enabled {hunter=Hunter(enabled:true)}
        cam=FieldCamera.left(at:x,viewWidth:viewWidth,worldWidth:worldWidth)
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
        oathShield=max(oathShield,skill.oathProtection)
        // Already committed attacks finish at the original aim point.
        if concealed {for foe in enemies {foe.active=false}}
        if skill.spell != nil {
            let centre=Joint(x,y+54)
            invocations.append(Invocation(skill:skill,origin:centre,target:centre,dir:face))
        } else {
            fx(.smoke,x,y+50,0x928eff,169,0.38)
            fx(.echo,x,y,0x928eff,100,0.34,-face*114,0,face)
        }
    }
    func timers(_ dt:Double) {
        let watchActive=(p.watch?.remaining ?? 0)>0
        if watchActive || p.attackTime != nil || p.armorTime != nil {
            func remaining(_ time:Double?)->Double? {
                guard let time,time>dt+1e-8 else {return nil}
                return time-dt
            }
            let expired=(p.attackTime ?? .infinity)<=dt+1e-8 || (p.armorTime ?? .infinity)<=dt+1e-8
            p.attackTime=remaining(p.attackTime);p.armorTime=remaining(p.armorTime)
            if watchActive {p.watch?.tick(dt)}
            elixirCheckpoint+=dt
            if expired || (watchActive && p.watch?.remaining==0) || elixirCheckpoint>=10 {elixirCheckpoint=0;save?(p)}
        }
        cardTimers(dt)
        if p.job==0 && buffs[10]>0 {hp=min(p.maxHP,hp+min(dt,buffs[10])*p.maxHP*0.02)}
        if p.job==1 && buffs[3]>0 {mp=min(p.maxMP,mp+18.4*min(dt,buffs[3]))}
        for i in cooldowns.indices {
            if buffs[i]>0 {buffs[i]=buffs[i]<=dt+1e-9 ? 0:buffs[i]-dt}
            if cooldowns[i]>0 {cooldowns[i]=cooldowns[i]<=dt+1e-9 ? 0:cooldowns[i]-dt}
        }
        shield=shield<=dt+1e-9 ? 0:shield-dt
        oathShield=oathShield<=dt+1e-9 ? 0:oathShield-dt
        contactGrace=max(0,contactGrace-dt)
        flinch=max(0,flinch-dt)
        for i in drinkWait.indices {drinkWait[i]=max(0,drinkWait[i]-dt)}
    }
}
