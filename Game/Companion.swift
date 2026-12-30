import Foundation

struct PartyCard:Decodable {
    let id,rank,level:Int
}
struct PartyBuild:Decodable {
    let attributes,ranks,milestones:[Int]
    let cards:[PartyCard]
    let vitality:VitalGrowth?
    let attackTime,armorTime:Double
    let bonusHP,bonusAP:Int

    func model(_ hero:RankedHero)->Profile? {
        guard hero.valid,attributes.count==4,attributes.allSatisfy({(0...495).contains($0)}),
              ranks.count==12,ranks.allSatisfy({(0...10).contains($0)}),ranks[0]>0,
              milestones.count==Species.all.count,milestones.allSatisfy({[0,1000,4000,Bestiary.Prize.second.target].contains($0)}),
              cards.count<=CardBook.limit,Set(cards.map(\.id)).count==cards.count,
              cards.allSatisfy({Species.all.indices.contains($0.id) && (1...5).contains($0.rank) && (1...100).contains($0.level)}),
              (0...107374182375).contains(bonusHP),(0...21474836475).contains(bonusAP) else {return nil}
        var m=hero.model
        m.attributes=attributes;m.mastery.ranks=ranks
        if let vitality,vitality.valid {m.vitality=vitality}
        m.attackTime=attackTime;m.armorTime=armorTime
        // Older Duo clients understand only the 4000 token for the second tier.
        m.bestiary=Bestiary(party:milestones.map{$0==4000 ? Bestiary.Prize.second.target:$0})
        m.cardBook=CardBook(party:cards)
        m.partyHP=bonusHP*MonsterCard.extraHP
        m.partyAP=bonusAP*MonsterCard.extraAll
        return m
    }
}

// Only one transient combat rig. Its supplies and loot never interact with
// either player's inventory. A companion kill goes through Battle.reward once.
final class Companion {
    let lease,owner:String
    var model:Profile
    let maxHP,maxMP:Double
    var hp:Double,mp:Double
    var x=0.0,y=0.0,face=1.0,gait=Gait()
    var summon=true,portal=0.0
    var target:Foe?
    private var platform=PlatformMotion(),air=0.0,wait=0.0
    private(set) var vy=0.0
    private(set) var petReaction=PetReaction(),walker=WalkingPet()
    private var swing=0.0,hit=false,hurt=0.0,contactWait=0.0,teleport=0.0,age=0.0
    private var misses=0,turn=0,attackID=0,chooseIn=0.0,aim=0.0
    private var style=AttackStyle.slash
    private var projectile:Foe?,travel=0.0
    private var cooldowns=Array(repeating:0.0,count:12),buffs=Array(repeating:0.0,count:12)
    private var regen=0.0
    private(set) var shield=0.0
    private struct Pulse {
        var delay:Double
        let skill:Skill,phase:Int,targets:[Foe],plan:[ObjectIdentifier:[ImpactRoll]]
    }
    private var pulses=[Pulse]()
    private var concealed:Bool {model.job==3 && buffs[2]>0}
    var opacity:Double {concealed ? Skill.vanishOpacity:model.veiled ? 0.46:1}
    func visible(in b:Battle)->Bool {
        let bottom=b.camY-145
        return b.screen == .field && b.camp==nil && !summon && hp>0 &&
            x>=b.cam && x<=b.cam+b.viewWidth && y+HeroPose.height>bottom && y<bottom+b.viewHeight
    }
    private func sound(_ b:Battle,_ cue:Cue) {
        if visible(in:b) {b.play(cue)}
    }
    private func advance(_ dt:Double) {
        regen+=dt
        if regen>=1-1e-9 {
            let ticks=floor(regen+1e-9)
            regen=max(0,regen-ticks);mp=min(maxMP,mp+maxMP*0.01*ticks)
        }
        if model.job==0 {hp=min(maxHP,hp+0.02*maxHP*min(dt,buffs[10]))}
        if model.job==1 {mp=min(maxMP,mp+18.4*min(dt,buffs[3]))}
        for i in cooldowns.indices {
            cooldowns[i]=max(0,cooldowns[i]-dt)
            buffs[i]=max(0,buffs[i]-dt)
        }
        shield=shield<=dt+1e-9 ? 0:shield-dt;teleport-=dt
    }
    private var duration:Double {attackID==0 ? min(0.40,model.hero.delay-0.01):0.34}
    var motion:HeroMotion {
        HeroMotion(gait:gait,airborne:air,attack:swing>0 ? 1-swing/duration:nil,
                   heavy:attackID != 0,style:style,aim:aim,idleTime:age,hurt:(hurt*6).clamped(0,1))
    }
    init(_ hero:Profile,lease:String,owner:String,life:Double,mana:Double=1) {
        self.model=hero;self.lease=lease;self.owner=owner
        maxHP=hero.maxHP*50;hp=maxHP*life;maxMP=hero.maxMP*50;mp=maxMP*mana.clamped(0,1)
    }
    func enter() {
        summon=true;target=nil;pulses.removeAll();wait=0;swing=0;hit=false;gait=Gait();age=0;chooseIn=0
        platform=PlatformMotion();vy=0;air=0;projectile=nil;travel=0;hurt=0;contactWait=0;misses=0;turn=0
    }
    // Recall moves the existing companion. Keep health, mana, cooldowns,
    // attack delay and any hits that have already been launched.
    func recall(_ b:Battle) {
        guard hp>0,b.camp==nil,b.ally===self else {return}
        if !summon && !b.p.reduced {b.fx(.smoke,x,y+52,0x8bd7ff,116,0.26)}
        summon=false;x=b.x;y=b.y;face=b.face
        platform=PlatformMotion();platform.grounded=b.grounded
        vy=0;air=b.grounded ? 0:1;gait=Gait()
        target=nil;chooseIn=0;turn=0;swing=0;hit=false;aim=0
        portal=b.p.reduced ? 0.17:0.45
        b.fx(.seal,x,y+54,0x70eaff,179,portal)
        if !b.p.reduced {b.sparks(x,y+74,0xffe698,12)}
        b.play(.event(.warp))
    }
    private func lane(_ dir:Double)->BasicLane {
        BasicLane(feet:Joint(x,y),dir:dir,reach:model.hero.reach)
    }
    private func canReach(_ f:Foe)->Bool {lane(f.x>=x ? 1:-1).contains(f)}
    // Walk to the overlap before taking off. Never steer through empty space
    // between columns, or follow a flying enemy's animated vertical offset.
    private func move(_ b:Battle,_ dt:Double,to goal:Double,height:Double,home:Double,stop:Double) {
        let before=x,grounded=platform.grounded
        if grounded {
            let floor=y>0 ? b.ledges.first{$0.y==y && $0.supports(x)}:nil
            var dest=goal,margin=stop
            if height>y,let top=b.ledges.first(where:{$0.y==height && $0.supports(home)}),
               let step=b.climb(to:top,from:y),y==0 || floor?.supports(step.x)==true {
                dest=step.x;margin=0
                if abs(x-dest)<4 {platform.jump()}
            } else if y>0 && (y != height || floor?.supports(home) != true) {
                platform.drop(from:y,vy:&vy)
            }
            if platform.grounded {
                if let floor {dest=dest.clamped(floor.x-floor.w/2+6,floor.x+floor.w/2-6)}
                let dx=dest-x
                if abs(dx)>margin {
                    face=dx>=0 ? 1:-1
                    let boost=buffs[7]>0 ? [1.0,1,1.25,1.30][model.job]:1
                    x+=face*min(abs(dx)-margin,model.walkSpeed*boost*dt)
                    x=x.clamped(35,b.worldWidth-35)
                }
            }
        }
        _=platform.step(dt,x:x,y:&y,vy:&vy,ledges:b.ledges)
        gait.advanceHero(grounded && platform.grounded ? (x-before)*face:0,dt)
    }
    func tick(_ b:Battle,_ dt:Double) {
        guard hp>0 else {return}
        advance(dt)
        guard b.camp==nil else {return}
        if summon {
            x=(b.x-90*b.face).clamped(36,b.stage.width-36);y=b.y;face=b.face
            if y>0 {
                if let ledge=b.ledges.first(where:{$0.y==y && $0.supports(b.x)}) {
                    x=x.clamped(ledge.x-ledge.w/2+8,ledge.x+ledge.w/2-8)
                } else {platform.grounded=false}
            }
            portal=b.p.reduced ? 0.23:0.82;summon=false
            b.fx(.seal,x,y+54,0x70eaff,205,portal)
            if !b.p.reduced {b.sparks(x,y+74,0xffe698,20)}
        }
        petReaction.advance(model.activePet,dt)
        walker.advance(model.activePet,dt,x:x,y:y,velocity:vy,direction:face,down:platform.grounded,
                       wings:model.looks.wearing[1],ledges:b.ledges,width:b.worldWidth)
        age+=dt;portal=max(0,portal-dt)
        if portal>0.28 {return}
        hurt-=dt;contactWait-=dt;wait-=dt;chooseIn-=dt
        model.attackTime=max(0,(model.attackTime ?? 0)-dt)
        model.armorTime=max(0,(model.armorTime ?? 0)-dt)
        let veil=model.bossRank(28)
        if veil>0,var book=model.cardBook {
            book.veilTime=max(0,book.veilTime-dt);book.veilWait=max(0,book.veilWait-dt)
            if book.veilWait==0 {
                book.veilTime=MonsterCard.veil(veil);book.veilWait=MonsterCard.veilCooldown
                b.fx(.seal,x,y+45,0x6bfaff,181,0.44)
            }
            model.cardBook=book
        }
        if var heal=model.cardBook?.healing {
            let n=heal.advance(dt)
            hp=min(maxHP,hp+maxHP*Double(n*MonsterCard.healPercent)/100)
            model.cardBook?.healing=heal.wait>0 ? heal:nil
        }
        air=(air+(platform.grounded ? -1:1)*dt*14).clamped(0,1)
        if contactWait<=0,!model.veiled,shield<=0,let attacker=b.enemies.first(where:{g in
            guard g.hp>0,g.stun<=0,g.flight==nil else {return false}
            if self.concealed {return g.touchesHero(self.x,self.y)}
            return abs(g.x-x)<(g.boss ? 245:126) && abs(g.contactY(y+50)-y-50)<98
        }) {
            contactWait=attacker.fury ? 0.54:1.05
            if Double.random(in:0..<1)>=model.dodgeRate(level:attacker.level,boss:attacker.boss,accuracy:attacker.reference.accuracy) {
                let amount=model.incoming(attacker.projectile,level:attacker.level,spell:attacker.spell,roll:Double.random(in:0...1))
                let guardFactor=model.job==0 ? (buffs[3]>0 ? 0.76:1)*(buffs[7]>0 ? 0.90:1):(model.job==1 && buffs[7]>0 ? 0.70:1)
                if concealed {buffs[2]=0}
                hurt=0.16;hp=max(0,hp-max(1,amount*guardFactor))
                b.contactArt(attacker,x,y)
                if hp<=0 {
                    b.fx(.burst,x,y+65,0x8ce6ff,188,0.55)
                    b.toast("เพื่อนหมดพลัง  •  ยืมได้อีกครั้งใน 30 นาที")
                    b.partyChanged?(self,nil);b.ally=nil;return
                }
                if hp<=0.5*maxHP,model.bossRank(25)>0,model.cardBook?.healing==nil {
                    let duration=MonsterCard.healDuration(model.bossRank(25))
                    model.cardBook?.healing=CardHealing(duration:duration)
                }
                b.partyChanged?(self,nil)
            }
        }
        // Finish the swing even when its target dies or moves out of reach.
        // A ranged hit resolves on arrival, independently of target selection.
        for i in pulses.indices {pulses[i].delay-=dt}
        while let pulse=pulses.first,pulse.delay<=0 {
            pulses.removeFirst()
            resolve(b,pulse)
        }
        if let shot=projectile {
            travel-=dt
            if travel<=0 {projectile=nil;impact(b,shot)}
        }
        if swing>0 {
            gait.advanceHero(0,dt)
            swing=max(0,swing-dt)
            if !hit && swing<=duration*(1-AttackStyle.contact) {
                hit=true
                if let f=target,f.flight==nil,lane(face).contains(f),b.enemies.contains(where:{$0===f}) {
                    release(b,f)
                } else if attackID==0 {sound(b,.duo(.miss))}
            }
            return
        }
        if let old=target,old.hp<=0 || old.flight != nil || !b.enemies.contains(where:{$0===old}) {
            target=nil;chooseIn=0
        }
        if !platform.grounded {
            move(b,dt,to:x,height:y,home:x,stop:0)
            return
        }
        if chooseIn<=0 {
            chooseIn=0.18
            let live=b.enemies.filter{$0.hp>0 && $0.flight==nil}
            if target.map(canReach) != true {
                let near=live.filter(canReach).min{abs($0.x-x)<abs($1.x-x)}
                if let near {target=near}
                else if target==nil {
                    // Prefer the current floor on arrival, then roam the field.
                    func cost(_ f:Foe)->Double {abs(f.x-x)+abs(f.base-y)*2}
                    target=turn==0 ? live.min{cost($0)<cost($1)}:live.randomElement()
                }
            }
        }
        guard let f=target else {
            move(b,dt,to:b.x-93*b.face,height:b.y,home:b.x,stop:6)
            return
        }
        let dx=f.x-x
        if !canReach(f) {
            if abs(dx)>600 && model.teleportRank>0 && teleport<=0 && y==0 && f.base==0 {
                b.fx(.smoke,x,y+52,0x8bd7ff,110,0.34)
                x+=(dx>0 ? 1:-1)*min(abs(dx)-80,b.viewWidth*Skill.travelFraction)
                teleport=Skill.teleportDelay(model.teleportRank)
                sound(b,.duo(.skill(model.skill(Skill.teleport).name)))
                b.fx(.seal,x,y+52,0x8bd7ff,117,0.34)
            }
            move(b,dt,to:f.x,height:f.base,home:f.home,stop:0)
            return
        }
        gait.advanceHero(0,dt)
        guard wait<=0,projectile==nil else {return}
        face=dx>=0 ? 1:-1;turn+=1;hit=false;attackID=0
        aim=atan2(f.contactY(y+55)-y-55,max(1,abs(dx))).clamped(-0.45,0.54)
        style=(turn%2==0 ? (model.job==3 ? AttackStyle.farCut:.thrust):.slash).forJob(model.job)
        let center=Joint(x,y+54)
        // Use the borrowed character's unlocked, learned active skills. Each
        // keeps its own timer, including when changing maps.
        for code in [10,7,3,2,6,9,1] where code/3<=model.classIndex && model.skillRank(code)>0 && cooldowns[code]<=0 {
            let skill=model.skill(code)
            guard skill.buff,buffs[code]<=0,mp>=Double(skill.mp) else {continue}
            cast(b,skill);buffs[code]=skill.duration
            shield=max(shield,skill.oathProtection)
            if skill.spell != nil {
                b.invocations.append(Invocation(skill:skill,origin:center,target:center,dir:face,companion:true))
            } else {b.fx(.smoke,x,y+50,0x928eff,169,0.38)}
            wait=0.48;return
        }
        if concealed {buffs[2]=0}
        let field=MasterField(origin:Joint(x,y+60),dir:face,left:(x-b.viewWidth*0.5).clamped(0,max(0,b.worldWidth-b.viewWidth)),
                              bottom:y-145,width:b.viewWidth)
        for code in [6,9,1,2] where code/3<=model.classIndex && model.skillRank(code)>0 && cooldowns[code]<=0 {
            let skill=model.skill(code)
            guard !skill.buff,mp>=Double(skill.mp) else {continue}
            if code==6 && !field.covers(f,model.job) || code==9 && !field.supreme(f,model.job) {continue}
            attackID=code;cast(b,skill)
            if code==6 || code==9 {
                hit=true;area(b,skill,field)
            } else {
                b.fx(.seal,x,y+50,skill.color,182,0.45)
                if model.job==1 && code==2 {b.fx(.whirl,f.x,f.contactY(y+54),skill.color,338,0.95)}
                if model.job==0 && code==2 {b.fx(.columns,f.x,f.contactY(y+54),0xffd045,260,0.52)}
            }
            break
        }
        swing=duration;wait=max(model.hero.delay,(pulses.last?.delay ?? 0)+0.08)
    }
    private func cast(_ b:Battle,_ skill:Skill) {
        mp-=Double(skill.mp);cooldowns[skill.id]=skill.cooldown
        sound(b,.duo(.skill(skill.name)))
        b.fx(.number,x,y+HeroPose.height+18,skill.color,18,0.66,0,44,0,skill.name)
        b.partyChanged?(self,nil)
    }
    private func area(_ b:Battle,_ skill:Skill,_ field:MasterField) {
        let master=skill.id==6
        let targets=b.enemies.filter{$0.flight==nil && (master ? field.covers($0,model.job):field.supreme($0,model.job))}
        let sweep=field.supremeSweep(model.job)
        let focus=master ? Joint(field.edge,field.origin.y):Joint((sweep.start+sweep.end)*0.5,field.bottom+(skill.wormhole ? 310:268))
        b.invocations.append(Invocation(skill:skill,origin:field.origin,target:focus,dir:face,field:field,
                                        beams:skill.wormhole ? targets:[],companion:true))
        var plan=[ObjectIdentifier:[ImpactRoll]]()
        for foe in targets {plan[ObjectIdentifier(foe)]=skill.areaRolls{roll(foe,$0)}}
        let first=skill.meteor || skill.wormhole ? skill.spellImpact:duration*AttackStyle.contact+(master ? 0.2:0)
        schedule(skill,targets,plan,first,skill.impactCount,skill.impactInterval)
    }
    private func schedule(_ skill:Skill,_ targets:[Foe],_ plan:[ObjectIdentifier:[ImpactRoll]],_ first:Double,_ count:Int,_ interval:Double) {
        for i in 0..<count {
            pulses.append(Pulse(delay:first+interval*Double(i),skill:skill,phase:i,targets:targets,plan:plan))
        }
    }
    private func release(_ b:Battle,_ f:Foe) {
        let c=model.hero.hue
        if model.job==1 || model.job==2 {
            let weapon=model.worn.first{$0.slot==0}
            let pose=HeroPose(job:model.job,motion:motion,tier:weapon?.set ?? 0,royal:weapon?.royal==true)
            let muzzle=weapon==nil ? pose.palm:pose.weaponTip
            let scale=HeroPose.height/100
            let start=Joint(x+face*muzzle.x*scale,y+muzzle.y*scale)
            var vector=Joint(f.x,f.contactY(y+54))-start
            if vector.x*face<14 {vector=Joint(face*34,0)}
            projectile=f;travel=0.115
            b.fx(model.job==2 ? .arrow:.star,start.x,start.y,c,86,travel,vector.x/travel,vector.y/travel,vector.angle)
        } else {
            b.fx(.wave,x+face*62,y+52,c,128,0.18,face*171,0,face)
            impact(b,f)
        }
    }
    private func impact(_ b:Battle,_ f:Foe) {
        let skill=model.skill(attackID)
        if attackID==0 {
            let landed=strike(b,f,skill,nil)
            sound(b,.duo(landed ? .impact:.miss))
            return
        }
        var targets=[f]
        if model.job==1 || model.job==2 {
            let center=f.contactY(y+54),radius=model.job==1 ? 164.0:68.0
            targets+=b.enemies.lazy.filter{$0 !== f && $0.hp>0 && $0.flight==nil &&
                hypot($0.x-f.x,$0.contactY(center)-center)<radius+$0.bodyRadius}.prefix(model.job==1 ? 6:2)
        }
        let count=model.job==1 && attackID==2 ? 4:model.job==3 && attackID==1 ? 2:1
        schedule(skill,targets,[:],0,count,count==4 ? 0.18:0.14)
        wait=max(wait,(pulses.last?.delay ?? 0)+0.05)
        resolve(b,pulses.removeFirst())
    }
    private func resolve(_ b:Battle,_ pulse:Pulse) {
        let skill=pulse.skill
        var landed=false
        if skill.id==6 && model.job==0 && pulse.phase==2 {shield=max(shield,Skill.tempestProtection)}
        for foe in pulse.targets {
            let planned=pulse.plan[ObjectIdentifier(foe)]?[pulse.phase]
            if strike(b,foe,skill,planned) {landed=true}
        }
        if landed {
            sound(b,.duoImpact)
            if model.job==0 && (skill.id==2 || skill.id==9) {hp=min(maxHP,hp+maxHP*(skill.id==2 ? 0.05:0.08))}
        }
    }
    private func roll(_ f:Foe,_ factor:Double)->ImpactRoll {
        let extra=buffs[3]>0 ? [0.0,0,16,15][model.job]:0
        let crit=model.veiled || Double.random(in:0..<100)<min(85,model.crit+extra)
        let power=1+(buffs[10]>0 ? [0.0,0.32,0.30,0.22][model.job]:0)+(model.job==0 && buffs[7]>0 ? 0.20:0)
        let amount=model.outgoing(f.reference,level:f.level,skill:factor,critical:crit,power:power,
                                   roll:Double.random(in:0...1),armorRoll:Double.random(in:0...1))
        return ImpactRoll(amount:Int(amount),critical:crit)
    }
    private func strike(_ b:Battle,_ f:Foe,_ skill:Skill,_ planned:ImpactRoll?)->Bool {
        guard f.hp>0,f.flight==nil,b.enemies.contains(where:{$0===f}) else {return false}
        let py=f.contactY(y+54),c=model.hero.hue
        guard Double.random(in:0..<1)<model.hitRate(f.reference,level:f.level) else {
            misses+=1
            if misses>=5 {misses=0;target=nil}
            b.fx(.number,f.x,py+46,0x9fdfff,18,0.52,0,58,0,"MISS");return false
        }
        misses=0
        let count=model.job==1 && skill.id==2 ? 4.0:model.job==3 && skill.id==1 ? 2.0:1
        let damage=planned ?? roll(f,skill.multiplier/count)
        let amount=Double(damage.amount),crit=damage.critical
        if model.job==3 && buffs[10]>0 {hp=min(maxHP,hp+min(min(f.hp,amount)*0.04,maxHP*0.005))}
        if model.job==2 && skill.id==2 && !f.boss {f.stun=2;b.fx(.root,f.x,f.y+16,c,155,0.5)}
        if model.job==1 && skill.id==2 && !f.boss {f.x=(f.x+((target?.x ?? f.x)-f.x)*0.31).clamped(f.bounds.lowerBound,f.bounds.upperBound)}
        f.hp-=amount;f.flash=0.115
        b.fx(.burst,f.x,py,c,crit ? 124:86,0.19)
        b.fx(.number,f.x,py+45,0x8bedff,23,0.65,0,89,0,"\(Int(amount))")
        let reveal=f.boss && !f.revealed
        if f.boss {f.revealed=true;f.recoveryClock=nil;b.rememberBoss(f)}
        if f.hp<=0 {
            b.defeats.append(DefeatMotion(f,b.age,face))
            b.partyChanged?(self,f)
            b.reward(f)
            b.enemies.removeAll{$0===f}
            target=nil;chooseIn=0.1
        } else if reveal {b.save?(b.p)}
        return true
    }
}

extension Game {
    func companionArt(_ scroll:Double,_ base:Double) {
        guard let ally=b.ally,b.camp==nil,!ally.summon,ally.hp>0 else {return}
        let x=ally.x-scroll,y=base+ally.y
        guard x > -230,x<w+230 else {return}
        let t=ally.portal
        if t>0 {
            let a=min(1,t*4)
            light("haze",0x48baff,x,y+88,294,a,0,1.34)
            light("sigil",0x98ffff,x,y+87,207,a,p.reduced ? 0:t*2.8)
            light("ring",0xffd57d,x,y+3,196,a,0,0.23)
            if !p.reduced {
                for i in 0..<9 {
                    let angle=Double(i)*2*Double.pi/9+t*3
                    light("star",i%2==0 ? gold:blue,x+cos(angle)*86,y+85+sin(angle)*86,22,a,angle)
                }
            }
        }
        let alpha=max(0,min(1,1.4-t*2))
        if ally.motion.airborne<0.5 {
            light("haze",0x210a26,x,y,124,0.65*alpha,0,0.20,false,false)
        }
        if ally.walker.kind != nil {
            walkingFollower(ally.walker,scroll,base,b.clock,ally.petReaction,opacity:alpha*ally.opacity)
        } else if let pet=ally.model.activePet,pet.airborne {
            petBeside(pet,x,y,ally.face,b.clock,motion:ally.motion,vy:ally.vy,wings:ally.model.looks.wearing[1],
                      reaction:ally.petReaction,opacity:alpha*ally.opacity)
        }
        avatar(ally.model,x,y,HeroPose.height,ally.face,alpha*ally.opacity,ally.motion)
        if alpha>0 {shieldArt(x,y,ally.shield)}
        if t<0.3,let name=ally.model.nickname,!name.isEmpty {
            worldName(name,x,y-17*WorldPlate.scale,17,0x8df5ef,true,189)
        }
    }
}
