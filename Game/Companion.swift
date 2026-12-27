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
              milestones.count==Species.all.count,milestones.allSatisfy({[0,1000,4000].contains($0)}),
              cards.count<=CardBook.limit,Set(cards.map(\.id)).count==cards.count,
              cards.allSatisfy({Species.all.indices.contains($0.id) && (1...5).contains($0.rank) && (1...100).contains($0.level)}),
              (0...107374182375).contains(bonusHP),(0...21474836475).contains(bonusAP) else {return nil}
        var m=hero.model
        m.attributes=attributes;m.mastery.ranks=ranks
        if let vitality,vitality.valid {m.vitality=vitality}
        m.attackTime=attackTime;m.armorTime=armorTime
        m.bestiary=Bestiary(party:milestones)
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
    let maxHP:Double
    var hp:Double,mp:Double
    var x=0.0,y=0.0,face=1.0,gait=Gait()
    var summon=true,portal=0.0
    var target:Foe?
    private var platform=PlatformMotion(),vy=0.0,air=0.0,wait=0.0
    private var swing=0.0,hit=false,hurt=0.0,contactWait=0.0,skillWait=0.0,teleport=0.0,age=0.0
    private var misses=0,turn=0,attackID=0,chooseIn=0.0,aim=0.0
    private var style=AttackStyle.slash
    private var projectile:Foe?,travel=0.0
    private var duration:Double {attackID==0 ? min(0.40,model.hero.delay-0.01):0.34}
    var motion:HeroMotion {
        HeroMotion(gait:gait,airborne:air,attack:swing>0 ? 1-swing/duration:nil,
                   heavy:attackID != 0,style:style,aim:aim,idleTime:age,hurt:(hurt*6).clamped(0,1))
    }
    init(_ hero:Profile,lease:String,owner:String,life:Double) {
        self.model=hero;self.lease=lease;self.owner=owner
        maxHP=hero.maxHP*50;hp=maxHP*life;mp=hero.maxMP
    }
    func enter() {
        summon=true;target=nil;wait=0;swing=0;hit=false;gait=Gait();age=0;chooseIn=0
        platform=PlatformMotion();vy=0;air=0;projectile=nil;travel=0;hurt=0;contactWait=0;misses=0;turn=0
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
                    x+=face*min(abs(dx)-margin,model.walkSpeed*dt)
                    x=x.clamped(35,b.worldWidth-35)
                }
            }
        }
        _=platform.step(dt,x:x,y:&y,vy:&vy,ledges:b.ledges)
        gait.advanceHero(grounded && platform.grounded ? (x-before)*face:0,dt)
    }
    func tick(_ b:Battle,_ dt:Double) {
        guard b.camp==nil,hp>0 else {return}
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
        age+=dt;portal=max(0,portal-dt)
        if portal>0.28 {return}
        hurt-=dt;contactWait-=dt;wait-=dt;skillWait-=dt;teleport-=dt;chooseIn-=dt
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
        if contactWait<=0,!model.veiled,let attacker=b.enemies.first(where:{g in
            g.hp>0 && g.stun<=0 && g.flight==nil && abs(g.x-x)<(g.boss ? 245:126)
                && abs(g.contactY(y+50)-y-50)<98
        }) {
            contactWait=attacker.fury ? 0.54:1.05
            if Double.random(in:0..<1)>=model.dodgeRate(level:attacker.level,boss:attacker.boss,accuracy:attacker.reference.accuracy) {
                let amount=model.incoming(attacker.projectile,level:attacker.level,spell:attacker.spell,roll:Double.random(in:0...1))
                hurt=0.16;hp=max(0,hp-max(1,amount))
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
        if let shot=projectile {
            travel-=dt
            if travel<=0 {projectile=nil;strike(b,shot)}
        }
        if swing>0 {
            gait.advanceHero(0,dt)
            swing=max(0,swing-dt)
            if !hit && swing<=duration*(1-AttackStyle.contact) {
                hit=true
                if let f=target,f.flight==nil,lane(face).contains(f),b.enemies.contains(where:{$0===f}) {
                    release(b,f)
                }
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
        if skillWait<=0,let code=[1,2].first(where:{model.skillRank($0)>0 && !model.skill($0).buff && Double(model.skill($0).mp)<=mp}) {
            let skill=model.skill(code)
            attackID=code;mp-=Double(skill.mp);skillWait=skill.cooldown
            if skill.spell != nil {
                b.invocations.append(Invocation(skill:skill,origin:Joint(x,y+54),target:Joint(f.x,f.contactY(y+54)),dir:face))
            } else {b.fx(.seal,x,y+50,model.hero.hue,182,0.51)}
        }
        swing=duration;wait=model.hero.delay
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
            strike(b,f)
        }
    }
    private func strike(_ b:Battle,_ f:Foe) {
        guard f.hp>0,f.flight==nil,b.enemies.contains(where:{$0===f}) else {return}
        let py=f.contactY(y+54),c=model.hero.hue
        guard Double.random(in:0..<1)<model.hitRate(f.reference,level:f.level) else {
            misses+=1
            if misses>=5 {misses=0;target=nil}
            b.fx(.number,f.x,py+46,0x9fdfff,18,0.52,0,58,0,"MISS");return
        }
        misses=0
        let crit=Double.random(in:0..<100)<model.crit
        let amount=model.outgoing(f.reference,level:f.level,skill:model.skill(attackID).multiplier,
            critical:crit,power:1,roll:Double.random(in:0...1),armorRoll:Double.random(in:0...1))
        f.hp-=amount;f.flash=0.115
        b.fx(.burst,f.x,py,c,crit ? 124:86,0.19)
        b.fx(.number,f.x,py+45,0x8bedff,23,0.65,0,89,0,"\(Int(amount))")
        let reveal=f.boss && !f.revealed
        if f.boss {f.revealed=true;f.recoveryClock=nil;b.rememberBoss(f)}
        if f.hp<=0 {
            b.defeats.append(DefeatMotion(f,b.age,face))
            b.partyChanged?(self,f)
            b.reward(f,assisted:true)
            b.enemies.removeAll{$0===f}
            target=nil;chooseIn=0.1
        } else if reveal {b.save?(b.p)}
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
        avatar(ally.model,x,y,HeroPose.height,ally.face,ally.model.veiled ? alpha*0.46:alpha,ally.motion)
        if t<0.3 {
            bar(ally.hp/ally.maxHP,x,y+HeroPose.height+16,117,9,0x61f5d3)
            label(ally.model.nickname ?? "",x,y-17,17,0x8df5ef,true,177)
        }
    }
}
