import Foundation

// Only public appearance and combat values cross the wire. Never encode Profile,
// camera photos, inventory, progression or the player's device name.
struct DuelHero:Codable {
    var name:String,job:Int,level:Int,hair:Int,tone:Int
    var costume:[Int?],weapon:Int,rarity:Int,title:String
    // Appearance only. Old peers omit these fields.
    var unlockedClass:Int?
    var classOutfit:Int?
    var pet:PetKind?
    var tier:Int {unlockedClass ?? Skill.legacyClass(level)}
    var weaponBoss:Int?,weaponStar:Bool?,weaponRank:Int?
    var health:Double,mana:Double,power:Double,armor:Double,magicArmor:Double
    var speed:Double,crit:Double,critFactor:Double,reduction:Double
    var ranks:[Int],slots:[Int]

    init(_ hero:Profile) {
        var p=hero
        // Campaign timers (including the Veil card) do not carry across modes.
        p.cardBook?.veilTime=0
        p.attackTime=nil;p.armorTime=nil
        pet=p.activePet
        name=p.displayName;job=p.job;level=p.level;unlockedClass=p.classIndex
        hair=p.appearance.hair;tone=p.appearance.tone
        costume=p.looks.wearing;classOutfit=p.looks.classOutfit;title=p.equippedTitle.rawValue
        let gear=p.worn.first{$0.slot==0}
        weapon=gear?.level ?? 0;rarity=gear?.rarity ?? 0
        weaponBoss=gear?.bossID;weaponStar=gear?.star;weaponRank=gear?.plus
        health=p.maxHP;mana=p.maxMP;power=p.strikePower
        armor=p.defense;magicArmor=p.mdef;speed=p.speed;crit=p.crit;critFactor=p.critFactor
        reduction=MonsterCard.reduction(p.bossRank(27))
        ranks=p.mastery.ranks+[p.teleportRank,p.seekerRank];slots=p.mastery.slots
    }
    var maxHP:Double {health*10}
    var valid:Bool {
        guard Job.all.indices.contains(job),(1...100).contains(level),(0...Skill.tierLimit(level)).contains(tier),
              Saves.checkedName(name)==name,
              Appearance.styles.indices.contains(hair),Appearance.dyes.indices.contains(tone),
              (0...100).contains(weapon),Gear.colors.indices.contains(rarity),HeroTitle(rawValue:title) != nil,
              Species.bosses.contains(weaponBoss ?? 25),(0...20).contains(weaponRank ?? 0),
              costume.count==3, Wardrobe(owned:Set(costume.compactMap{$0}),wearing:costume).valid,
              (1...1e12).contains(health),(1...30000).contains(mana),(0...1e15).contains(power),
              (0...1999).contains(armor),(0...1999).contains(magicArmor),(1...4000).contains(speed),
              (0...100).contains(crit),(1...3).contains(critFactor),(0...3).contains(reduction),
              ranks.count==Skill.seeker+1,(0..<12).allSatisfy({$0/3<=tier || ranks[$0]==0}),ranks.allSatisfy({(0...10).contains($0)}),Skill.cardSkills.allSatisfy({ranks[$0]<=5}),
              slots.count==Mastery.slotCount,slots.contains(0) else {return false}
        let bound=slots.filter{$0 != -1}
        return Set(bound).count==bound.count && bound.allSatisfy{
            Skill.active($0) && ranks[$0]>0 && (Skill.card($0) || $0/3<=tier)
        }
    }
    var model:Profile {
        var p=Profile(job:job)
        p.nickname=name;p.level=level;p.unlockedClass=tier;p.appearance=Appearance(hair:hair,tone:tone)
        p.looks=Wardrobe(owned:Set(costume.compactMap{$0}),wearing:costume,classOutfit:classOutfit)
        p.worn=weapon==0 ? []:[Gear(slot:0,level:weapon,rarity:rarity,star:weaponStar,
                                   bossID:weaponBoss,upgrade:Upgrade(rank:weaponRank ?? 0))]
        return p
    }
    func skill(_ id:Int)->Skill {Skill(job:job,id:id,rank:max(1,ranks[id]),reduction:reduction)}
    static func bot(_ job:Int,against player:Self)->Self {
        var p=Profile(job:job)
        p.level=player.level;p.unlockedClass=player.tier;p.recommend()
        p.nickname=["Aster","Cleo","Vega","Orion","Iris","Pico","Rin","Mochi"].randomElement()!
        p.appearance=Appearance(hair:Int.random(in:4..<Appearance.styles.count),tone:Int.random(in:0..<Appearance.dyes.count))
        p.worn=[Gear(slot:0,level:player.level,rarity:Int.random(in:1...4))]
        if p.classIndex>=1 {
            let set=Int.random(in:0...3)*3
            p.looks=Wardrobe(owned:[set,set+1,set+2],wearing:[set,set+1,set+2])
        }
        var bot=Self(p)
        // Match the player's progression while retaining each class's speed and range.
        bot.health=(player.health*Double.random(in:0.94...1.06)).rounded()
        bot.power=player.power*Double.random(in:0.93...1.07)
        bot.armor=player.armor;bot.magicArmor=player.magicArmor
        bot.mana=player.mana
        var skills=[1,2]
        if p.classIndex>=1 {skills.append(3)}
        if p.classIndex>=2 {skills.append(6)}
        if p.classIndex>=3 {skills.remove(at:0);skills.append(9)}
        for (i,id) in skills.enumerated() {
            bot.slots[i+1]=id
            bot.ranks[id]=max(1,player.ranks[id])
        }
        return bot
    }
}

enum DuelMove:Codable,Equatable {
    case controls(Int,Bool),jump,down,dash,cast(Int)
}
// Sent only by the host. The sequence acknowledges an input even when
// gameplay rejected it (for example a dash during root). Time is the
// host's simulation time when that input was consumed, never a client dt.
struct DuelAck:Codable {
    var sequence=0,at=0.0
    var axis=0,held=false,nextKnife=false,chain=0,lastHit = -10.0
    var styleSeed:UInt32=0
    func valid(at time:Double)->Bool {
        sequence>=0 && at>=0 && at<=max(0,time) && (-1...1).contains(axis) &&
        (0...2).contains(chain) && (-10...max(0,time)).contains(lastHit)
    }
}
struct DuelFighter:Codable {
    var x:Double,y=0.0,vy=0.0,face:Double,hp:Double,mp:Double
    var cooldown=Array(repeating:0.0,count:Skill.seeker+1),buff=Array(repeating:0.0,count:11)
    var swing=0.0,swingLength=0.34,attack=0.0,flinch=0.0,dodge=0.0,dash=0.0,shield=0.0,root=0.0
    var stride=0.0,walking=false,swings=0
    var motion=PlatformMotion()
    var scroll:Double?
    var viewLeft:Double {scroll ?? DuelMatch.viewLeft(at:x)}
    var canDescend:Bool {motion.grounded && y>0 && root<=0}
    var hidden:Bool {buff[2]>0}
    // Older peers reject a whole snapshot if the legacy shield field exceeds 4s.
    // Keep it positive while protected and send the exact longer time to new peers.
    private(set) var extendedShield:Double?
    var shieldTime:Double {
        get {extendedShield ?? shield}
        set {
            shield=min(4,newValue)
            extendedShield=newValue>4 ? newValue:nil
        }
    }
    var immune:Bool {shieldTime>0 || Dash.protected(dodge)}
    func opacity(protection:Double)->Double {
        hidden ? Skill.vanishOpacity:(Dash.protected(dodge) ? 0.64:1)*protection
    }
    mutating func revealVanish() {if hidden {buff[2]=0}}
    var valid:Bool {
        (0...DuelMatch.width).contains(x) && (0...Stage.ceiling).contains(y) && abs(face)==1 &&
        (0...DuelMatch.width-DuelMatch.viewWidth).contains(viewLeft) &&
        (0...1e13).contains(hp) && (0...30000).contains(mp) && abs(vy)<2800 &&
        (0...1).contains(motion.jumps) && (0...0.14).contains(motion.buffer) && (0...0.1).contains(motion.grace) &&
        (0...Stage.ceiling).contains(motion.descentFrom ?? 0) &&
        cooldown.count==Skill.seeker+1 && buff.count==11 && (cooldown+buff).allSatisfy{(0...130).contains($0)}
        && (extendedShield.map{shield==4 && $0>4 && $0<=Skill.maxOathProtection} ?? true)
        && (0.1...0.4).contains(swingLength) && [swing,attack,flinch,dodge,dash,shield,root,stride].allSatisfy{(0...4).contains($0)}
    }
}

struct DuelEffect:Codable {
    let side:Int,id:Int,x:Double,y:Double,targetX:Double,targetY:Double,dir:Double
    var age=0.0,amount=0,critical=false
    // Damage numbers outlive the cast, including delayed and multi-hit skills.
    var skillImpact:Bool?
    // Optional presentation metadata keeps earlier local peers compatible.
    var alternate:Bool?,finisher:Bool?,source:Int?,passives:Int?
    func style(_ skill:Skill)->AttackStyle {
        if skill.job==3 {return alternate==true ? .farCut:.nearCut}
        let thrust=(id==0 && alternate==true) || skill.strikeID==3
        return (thrust ? AttackStyle.thrust:.slash).forJob(skill.job)
    }
    func motion(_ hero:DuelHero,_ scale:Double,_ pose:inout HeroMotion) {
        let skill=hero.skill(id)
        guard age<skill.swingTime else {return}
        let aim=skill.bowAim((targetX-x)*scale,targetY-y)
        pose.strike(skill.strikeID,age/skill.swingTime,style(skill),aim,finisher==true)
    }
    // Keep screen-sized spells anchored to the view at cast time on both phones.
    var fieldLeft:Double?
    var viewLeft:Double {fieldLeft ?? DuelMatch.viewLeft(at:x)}
    var valid:Bool {
        (0...1).contains(side) && (-1...Skill.seeker).contains(id) && abs(dir)==1 &&
        (0...DuelMatch.width-DuelMatch.viewWidth).contains(viewLeft) &&
        (0...DuelMatch.width).contains(x) && (0...Stage.ceiling).contains(y) && (0...Stage.ceiling).contains(targetY) &&
        (-DuelMatch.viewWidth...DuelMatch.width+DuelMatch.viewWidth).contains(targetX) &&
        (0...2).contains(age) && (0...3).contains(passives ?? 0) && Skill.active(source ?? 0) && (0...100_000_000_000_000).contains(amount)
    }
}
// A guest cannot tell a miss from an in-flight attack by comparing HP.
struct DuelSound:Codable {
    let sequence:Int,side:Int,id:Int  // -1 miss, 0 hit, positive skill ID
    // Older peers can still play a movement whoosh as a normal miss.
    var movement:Bool?
    var valid:Bool {sequence>0 && (0...1).contains(side) && (id == -1 || (movement != true && Skill.active(id)))}
    func cue(_ heroes:[DuelHero])->Cue {
        if movement==true {return .jump}
        if id>0 {return .combat(.skill(heroes[side].skill(id).name))}
        return .combat(id==0 ? .impact:.miss)
    }
}

struct DuelFrame:Codable {
    var time = -5.0
    var players:[DuelFighter]
    var effects=[DuelEffect]()
    // Keep a short ordered history for simultaneous casts between snapshots.
    var sounds:[DuelSound]?
    // An absent acknowledgement selects the original .move wire protocol.
    var guest:DuelAck?
    // The host's clock drives both damage and the blink on either device.
    // This never consumes or overwrites a fighter's own shield or Vanish.
    static let protectionDuration=5.0
    var protected:Bool {time>=0 && time<Self.protectionDuration-1e-9}
    func protectionOpacity(reduced:Bool)->Double {
        guard protected else {return 1}
        return reduced ? 0.72:0.68+0.32*cos(time*4 * .pi)
    }
    // Both peers use the host's simulation clock. Negative time is the intro.
    static let duration=120.0
    var timeLeft:Int {Int(ceil(max(0,Self.duration-max(0,time)-1e-9)))}
    var timerText:String {String(format:"%d:%02d",timeLeft/60,timeLeft%60)}
    var timedOut:Bool {time>=Self.duration && players.allSatisfy{$0.hp>0}}
    var scoreless:Bool {timedOut && players[0].hp==players[1].hp}
    // Resolve a knockout on the last step before comparing raw HP.
    var winner:Int? {
        if players[0].hp<=0 {return players[1].hp<=0 ? 2:1}
        if players[1].hp<=0 {return 0}
        guard timedOut else {return nil}
        if scoreless {return 2}
        return players[0].hp>players[1].hp ? 0:1
    }
    var valid:Bool {
        (-5...1e8).contains(time) && (guest?.valid(at:time) ?? true) && players.count==2 && players.allSatisfy{$0.valid}
            && effects.count<=48 && effects.allSatisfy{$0.valid}
            && (sounds.map{$0.count<=8 && $0.allSatisfy{$0.valid}} ?? true)
    }
}

enum DuelDifficulty:Int,CaseIterable {
    case easy,normal,hard
    var reaction:Double {[0.65,0.32,0.15][rawValue]}
    var damage:Double {[0.62,0.88,1][rawValue]}
}

// One authority for both modes. A guest sends button states, never damage or HP.
final class DuelMatch {
    static let viewWidth=1080.0
    static let width=viewWidth*3
    // Each tier overlaps the next by at least 58 units. Both phones derive
    // the same symmetric geometry without sending terrain in each snapshot.
    static let tier=158.0
    static let ledges:[Ledge] = {
        var result=[Ledge]()
        for i in 1...11 {
            let x=Double(i)*width/12
            let upper=i.isMultiple(of:2)
            result.append(Ledge(x:x,y:upper ? tier*2:tier,w:upper ? 334:352))
            if i==3 || i==9 {result.append(Ledge(x:x,y:tier*3,w:324))}
        }
        return result
    }()
    static func viewBottom(at y:Double)->Double {max(0,y-86)-145}
    static func inView(height:Double,from y:Double)->Bool {
        (0...600).contains(height+61-viewBottom(at:y))
    }
    private static let spawnOffset=160.0
    // The host and guest use the same bounded view for aiming and drawing.
    static func viewLeft(at x:Double,velocity:Double=0)->Double {
        FieldCamera.left(at:x,velocity:velocity,viewWidth:viewWidth,worldWidth:width)
    }
    static func inView(_ target:Double,left:Double)->Bool {
        return (left...left+viewWidth).contains(target)
    }
    let heroes:[DuelHero],bot:DuelDifficulty?
    var frame:DuelFrame
    private var axis=[0,0],held=[false,false],contacts=[0,0]
    private var think=0.0
    private var climbTarget:Joint?
    private struct Impact {
        var cast:DuelEffect,delay:Double,scale:Double,first:Bool
    }
    private var hits=[Impact]()
    private var guestSeed=UInt32.random(in:0...UInt32.max)
    private var preview=false
    private var lastInput=0,inputTime=0.0
    var snapshot:DuelFrame {
        var result=frame
        result.guest=DuelAck(sequence:lastInput,at:inputTime,axis:axis[1],held:held[1],
                             nextKnife:nextKnife[1],chain:chain[1],lastHit:lastHit[1],styleSeed:guestSeed)
        return result
    }
    func accept(_ sequence:Int,_ action:DuelMove) {
        guard fighting,lastInput<Int.max,sequence==lastInput+1 else {return}
        lastInput=sequence;inputTime=frame.time
        input(1,action)
    }
    // This instance is private to the guest renderer. It has no damage
    // queue, audio callbacks, random combat rolls or access to the save.
    func restorePreview(_ state:DuelFrame,_ ack:DuelAck) {
        preview=true
        frame=state;frame.sounds=nil
        frame.effects.removeAll{$0.side != 1 || $0.id<0}
        axis[1]=ack.axis;held[1]=ack.held
        nextKnife[1]=ack.nextKnife;chain[1]=ack.chain;lastHit[1]=ack.lastHit;guestSeed=ack.styleSeed
    }
    func stepPreview(_ dt:Double) {
        precondition(preview)
        guard frame.time<DuelFrame.duration else {return}
        let dt=min(dt,DuelFrame.duration-frame.time)
        frame.time+=dt
        advanceFighter(1,dt)
        advanceEffects(dt)
    }
    private var nextKnife=[false,false],chain=[0,0],lastHit=[-10.0,-10.0]
    var cue:((Cue)->Void)?
    init(_ left:DuelHero,_ right:DuelHero,bot:DuelDifficulty?=nil) {
        heroes=[left,right];self.bot=bot
        let center=(Self.width-Self.viewWidth)/2
        frame=DuelFrame(players:[DuelFighter(x:Self.width/2-Self.spawnOffset,face:1,hp:left.maxHP,mp:left.mana,scroll:center),
                                 DuelFighter(x:Self.width/2+Self.spawnOffset,face:-1,hp:right.maxHP,mp:right.mana,scroll:center)])
    }
    var fighting:Bool {frame.time>=0 && frame.winner==nil}
    func input(_ side:Int,_ action:DuelMove) {
        guard fighting,(0...1).contains(side) else {return}
        let state=frame.players[side]
        switch action {
        case .controls(let direction,let basic):
            guard (-1...1).contains(direction) else {return}
            axis[side]=direction;held[side]=basic
            if basic {cast(side,0)}
        case .jump:
            guard state.root<=0 else {return}
            frame.players[side].motion.jump()
        case .down:
            guard state.canDescend,Self.ledges.contains(where:{$0.y==state.y && $0.supports(state.x)}) else {return}
            var s=state
            s.dash=0;s.motion.drop(from:s.y,vy:&s.vy)
            frame.players[side]=s
        case .dash:
            guard state.dodge<=0,state.root<=0 else {return}
            if direction(side) != 0 {frame.players[side].face=direction(side)}
            frame.players[side].motion.descentFrom=nil
            frame.players[side].vy=max(0,state.vy)
            frame.players[side].dash=Dash.duration;frame.players[side].dodge=Dash.cooldown;play(side,-1,movement:true)
        case .cast(let id):
            guard id>=0,heroes[side].slots.contains(id) else {return}
            cast(side,id)
        }
    }
    private func direction(_ side:Int)->Double {Double(axis[side])}
    private func cast(_ side:Int,_ id:Int) {
        let hero=heroes[side],skill=hero.skill(id),foe=frame.players[1-side]
        var s=frame.players[side]
        guard s.cooldown[id]<=0,s.mp>=Double(skill.mp),id != Skill.teleport || s.root<=0,
              skill.buff || Skill.card(id) || (s.swing<=0.085 && (id != 0 || s.attack<=0)) else {return}
        if direction(side) != 0 {s.face=direction(side)}
        else if !foe.hidden && !Skill.card(id) {s.face=foe.x>=s.x ? 1:-1}
        s.cooldown[id]=skill.cooldown;s.mp-=Double(skill.mp)
        let range=Job.all[hero.job].reach
        let aimed = !Skill.card(id) && !foe.hidden && abs(foe.x-s.x)<=range+28 && (foe.x-s.x)*s.face>=0 &&
            Self.inView(height:foe.y,from:s.y)
        let tx=aimed ? foe.x:(s.x+s.face*range)
        let ty=aimed && id != 0 ? foe.y:s.y
        var event=DuelEffect(side:side,id:id,x:s.x,y:s.y,targetX:tx,targetY:ty,dir:s.face,
                             fieldLeft:id==6 || id==9 ? s.viewLeft:nil)
        if !skill.buff && !Skill.card(id) {
            s.revealVanish()
            if id==0 {chain[side]=frame.time-lastHit[side]<1.8 ? (chain[side]+1)%3:0}
            if chain[side]==2 {event.finisher=true}
            if hero.job==3 {
                event.alternate=nextKnife[side]
                if skill.strikeID != 9 {nextKnife[side].toggle()}
            } else if id==0 && hero.job != 2 {
                if side==1 {
                    // Replay a predicted slash with the same hand/style on acknowledgement.
                    guestSeed=guestSeed &* 1664525 &+ 1013904223
                    event.alternate=guestSeed>>31 != 0
                } else {event.alternate=Bool.random()}
            }
        }
        frame.effects.append(event)
        if id==Skill.seeker {
            // Follow the caster's facing across the entire lane, even offscreen.
            // Only cancel Vanish. Neither its cooldown nor other protections end.
            if !preview,foe.hidden,(foe.x-s.x)*s.face>=0,abs(foe.y-s.y)<=Skill.seekerHeight {
                frame.players[1-side].revealVanish()
            }
        } else if id==Skill.teleport {
            s.x=(s.x+s.face*Self.viewWidth*Skill.travelFraction).clamped(56,Self.width-56)
            s.scroll=Self.viewLeft(at:s.x)
            s.motion.descentFrom=nil
            if s.motion.grounded && s.y>0 && !Self.ledges.contains(where:{$0.y==s.y && $0.supports(s.x)}) {
                s.motion.grounded=false;s.motion.grace=0
            }
        } else if skill.buff {
            s.buff[id]=skill.duration
            s.shieldTime=max(s.shieldTime,skill.oathProtection)
            if side==0,s.hidden,bot != nil {
                held[1]=false;axis[1]=0;climbTarget=nil
            }
        } else {
            let job=Job.all[hero.job]
            s.swingLength=skill.swingTime
            s.swing=s.swingLength;s.swings+=1
            s.attack=id==0 ? job.delay:max(s.attack,0.20)
            if preview {frame.players[side]=s;return}
            let pull=hero.job==1 && id==2
            let count=pull ? 4:hero.job==3 && id==1 ? 2:skill.impactCount
            // Match the map's time of contact without multiplying PvP damage
            // for the extra visual arrows of a single volley.
            for n in 0..<count {
                var delay=skill.contactTime(n)
                if skill.meteor || skill.wormhole {delay=skill.spellImpact}
                else if id==6 {delay+=0.20}
                else if skill.projectile {delay+=ShotArt.flight(skill.strikeID)}
                if skill.strikeID != 9 {delay+=Double(n)*(pull ? 0.18:skill.impactInterval)}
                hits.append(Impact(cast:event,delay:delay,
                                   scale:skill.multiplier/Double(count),first:n==0))
            }
        }
        frame.players[side]=s
        if id>0 {play(side,id)}
    }
    private func play(_ side:Int,_ id:Int,movement:Bool?=nil) {
        guard !preview else {return}
        var events=frame.sounds ?? []
        let sound=DuelSound(sequence:(events.last?.sequence ?? 0)+1,side:side,id:id,movement:movement)
        if events.count==8 {events.removeFirst()}
        events.append(sound)
        frame.sounds=events
        cue?(sound.cue(heroes))
    }
    private func resolve(_ hit:Impact) {
        let e=hit.cast,i=e.side,k=1-i,h=heroes[i],other=heroes[k]
        var a=frame.players[i],target=frame.players[k]
        var landed=false
        defer {if e.id==0 {play(i,landed ? 0:-1)}}
        if e.id==6 && h.job==0 && hit.first {a.shieldTime=max(a.shieldTime,Skill.tempestProtection);frame.players[i]=a}
        guard !frame.protected,!target.immune else {return}
        let melee=h.job==0 || h.job==3
        let dx=(target.x-e.x)*e.dir,dy=abs(target.y-e.y)
        let reach=Job.all[h.job].reach
        if e.id==6 || e.id==9 {
            guard Self.inView(target.x,left:e.viewLeft),Self.inView(height:target.y,from:e.y) else {return}
        }
        switch e.id {
        case 9:guard !melee || (0...Self.viewWidth/2).contains(dx) else {return}
        case 6:guard h.job==1 || (dx>=0 && (!melee || dy<85)) else {return}
        case 0:guard dx>=0,dx<=reach+28,dy<=74 else {return}
        default:
            if melee {guard dx >= -15,dx<=reach+28,dy<113 else {return}}
            else {guard hypot(target.x-e.targetX,target.y-e.targetY)<(h.job==1 ? 170:96) else {return}}
        }
        let bonus=a.buff[3]>0 ? [0.0,0,16,15][h.job]:0
        let critical=Double.random(in:0..<100)<min(85,h.crit+bonus)
        let defense=h.job==1 ? other.magicArmor:other.armor
        let power=1+(a.buff[10]>0 ? [0.0,0.32,0.30,0.22][h.job]:0)+(h.job==0 && a.buff[7]>0 ? 0.2:0)
        var protection=1.0
        if other.job==0 {protection=(target.buff[3]>0 ? 0.76:1)*(target.buff[7]>0 ? 0.9:1)}
        if other.job==1 && target.buff[7]>0 {protection=0.7}
        // Keep low-level basics useful, and soften large PvE multipliers in duels.
        let base=h.health*0.085+min(h.health*0.13,h.power*0.52)
        let pace=e.id==0 ? Job.all[h.job].delay/0.35:1
        let strength=base*pace*power*protection*(critical ? h.critFactor:1)/(1+defense/3200)
        var amount=strength*hit.scale*(i==1 ? bot?.damage ?? 1:1)
        contacts[i]+=1;lastHit[i]=frame.time
        var passives=0
        for passive in [8,11] where h.ranks[passive]>0 && contacts[i]%(passive==8 ? 5:9)==0 {
            passives |= passive==8 ? 1:2
            amount+=strength*h.skill(passive).multiplier
        }
        amount=max(1,amount.rounded())
        if a.hp>0 && h.job==0 {a.hp=min(h.maxHP,a.hp+h.health*(e.id==2 ? 0.05:e.id==9 ? 0.08:0))}
        if a.hp>0 && h.job==3 && a.buff[10]>0 {a.hp=min(h.maxHP,a.hp+min(amount*0.04,h.health*0.005))}
        if h.job==2 && e.id==2 {target.root=2}
        if h.job==1 && e.id==2 {target.x=(target.x+(e.targetX-target.x)*0.3).clamped(56,Self.width-56)}
        target.revealVanish()
        target.flinch=0.14;target.hp=max(0,target.hp-amount)
        frame.players[i]=a;frame.players[k]=target
        frame.effects.append(DuelEffect(side:k,id:-1,x:target.x,y:target.y,targetX:0,targetY:0,dir:e.dir,
                                        amount:Int(amount),critical:critical,skillImpact:e.id>0,source:e.id,passives:passives==0 ? nil:passives))
        landed=true
    }
    // Pick a landing above the bot. For the high balconies, climb via
    // the overlapping middle tier before jumping to the final platform.
    private func climb(_ s:DuelFighter,to player:DuelFighter)->Joint? {
        guard let goal=Self.ledges.first(where:{$0.y==player.y && $0.supports(player.x)}) else {return nil}
        if s.y==0 {
            if goal.y<=2*Self.tier {return Joint(goal.x,goal.y)}
            let toward=s.x<goal.x ? -1.0:1.0
            return Joint(goal.x+toward*Self.width/12,2*Self.tier)
        }
        guard let base=Self.ledges.first(where:{$0.y==s.y && $0.supports(s.x)}) else {return nil}
        let west=max(base.x-base.w/2,goal.x-goal.w/2)
        let east=min(base.x+base.w/2,goal.x+goal.w/2)
        guard east-west>24 else {return nil}
        return Joint((west+east)/2,goal.y)
    }
    private func decide(_ level:DuelDifficulty) {
        let s=frame.players[1],player=frame.players[0],hero=heroes[1]
        held[1]=false;axis[1]=0
        guard !player.hidden else {climbTarget=nil;return}
        if climbTarget != nil && !s.motion.grounded {return}
        climbTarget=nil
        if s.motion.grounded && player.motion.grounded && player.y != s.y {
            if player.y>s.y,let step=climb(s,to:player) {
                climbTarget=step
                axis[1]=step.x>s.x ? 1:-1
            } else if s.canDescend {input(1,.down)}
            return
        }
        let gap=abs(player.x-s.x),toward=player.x>=s.x ? 1:-1
        let reach=Job.all[hero.job].reach
        let near=gap<reach+12 && abs(player.y-s.y)<75
        if gap>reach*0.8 {axis[1]=toward}
        if level != .easy && reach>300 && gap<reach*0.43 && s.x>80 && s.x<Self.width-80 {
            axis[1] = -toward
        }
        if level == .hard && player.swing>0 && s.dodge<=0 && gap<Job.all[heroes[0].job].reach+40 && Bool.random() {
            axis[1]=toward;input(1,.dash);return
        }
        if level != .easy && player.y>s.y+95 && !near && gap<reach {input(1,.jump)}
        if s.swing>0.085 || s.dash>0 {return}
        frame.players[1].face=Double(toward)
        let visible=Self.inView(player.x,left:s.viewLeft) && Self.inView(height:player.y,from:s.y)
        let options=hero.slots.filter { id in
            guard id>0,s.cooldown[id]<=0,s.mp>=Double(hero.skill(id).mp) else {return false}
            if hero.skill(id).buff {return s.buff[id]==0 && (id != 2 || gap<260)}
            if frame.protected {return false}
            if id==9 {return visible && (reach>300 || gap<Self.viewWidth/2)}
            if id==6 {return visible && (abs(player.y-s.y)<75 || reach>300)}
            return near
        }
        if let id=options.randomElement(),Int.random(in:0..<100)<[18,56,93][level.rawValue] {
            axis[1]=0;cast(1,id)
        } else if near {
            if level != .easy || Int.random(in:0..<5)>0 {
                axis[1]=0;held[1]=level != .easy;cast(1,0)
            }
        }
    }
    func tick(_ dt:Double) {
        guard frame.winner==nil else {return}
        if frame.time<0 {
            let last=ceil(-frame.time)
            frame.time=frame.time+dt >= -1e-9 ? 0:frame.time+dt
            if ceil(-frame.time)<last {cue?(frame.time==0 ? .ultimate:.tap)}
            return
        }
        let dt=min(dt,DuelFrame.duration-frame.time)
        frame.time+=dt
        if frame.time>=DuelFrame.duration-1e-9 {frame.time=DuelFrame.duration}
        if let bot {
            think-=dt
            if think<=0 {decide(bot);think=bot.reaction*Double.random(in:0.84...1.16)}
        }
        for i in 0...1 {advanceFighter(i,dt)}
        advanceEffects(dt)
        for n in hits.indices {hits[n].delay-=dt}
        for hit in hits where hit.delay<=0 {resolve(hit)}
        hits.removeAll{$0.delay<=0}
    }
    private func advanceEffects(_ dt:Double) {
        for n in frame.effects.indices {frame.effects[n].age+=dt}
        frame.effects.removeAll{$0.age>=($0.id<0 ? 0.71:$0.id==0 ? 0.40:1.5)}
    }
    private func advanceFighter(_ i:Int,_ dt:Double) {
        let hero=heroes[i]
        var s=frame.players[i]
        func decay(_ t:Double)->Double {t<=dt+1e-9 ? 0:t-dt}
        s.swing=decay(s.swing);s.attack=decay(s.attack);s.flinch=decay(s.flinch)
        s.dash=decay(s.dash);s.dodge=decay(s.dodge);s.root=decay(s.root);s.shieldTime=decay(s.shieldTime)
        for n in s.cooldown.indices where s.cooldown[n]>0 {s.cooldown[n]=decay(s.cooldown[n])}
        for n in s.buff.indices where s.buff[n]>0 {s.buff[n]=decay(s.buff[n])}
        if hero.job==0 && s.buff[10]>0 {s.hp=min(hero.maxHP,s.hp+hero.health*0.02*dt)}
        s.mp=min(hero.mana,s.mp+dt*(hero.job==1 && s.buff[3]>0 ? 18.4:4))
        let dx=direction(i),old=s.x
        if s.dash==0 && s.swing==0 && dx != 0 {s.face=dx}
        let boost=s.buff[7]>0 ? [1.0,1,1.25,1.3][hero.job]:1
        if s.root<=0 && s.motion.descentFrom==nil {
            s.x+=(s.dash>0 ? s.face*Dash.speed:dx*hero.speed*Gait.walkScale*boost)*dt
            s.x=s.x.clamped(56,Self.width-56)
            if i==1,let step=climbTarget {
                if s.motion.grounded && s.y>=step.y {climbTarget=nil;axis[1]=0}
                else if s.motion.grounded && (step.x-old)*(step.x-s.x)<=0 {
                    s.x=step.x;axis[1]=0;s.motion.jump()
                } else if !s.motion.grounded && s.motion.jumps>0 && s.vy>0 && s.vy<100 && s.y<step.y {
                    s.motion.jump()
                }
            }
        }
        let movement=s.motion.step(dt,x:s.x,y:&s.y,vy:&s.vy,ledges:Self.ledges)
        if movement.jumped {play(i,-1,movement:true)}
        let velocity=dt>0 ? (s.x-old)/dt:0
        let target=Self.viewLeft(at:s.x,velocity:velocity)
        s.scroll=FieldCamera.follow(s.viewLeft,target,dt)
        s.walking=s.x != old && s.motion.grounded && s.dash==0
        // Keep a normalized phase on the wire for earlier clients.
        if s.walking {
            let distance=(s.x-old)*s.face
            let cycle=Gait.heroCycle(distance,Gait.heroHeight,dt)
            s.stride+=distance/(Gait.heroHeight*cycle)
            s.stride-=floor(s.stride)
        }
        frame.players[i]=s
        if held[i] && s.attack==0 {cast(i,0)}
    }
}
