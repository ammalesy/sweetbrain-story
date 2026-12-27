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
    private var walking=0.0,hop=0.0,fromY=0.0,toY=0.0,wait=0.0
    private var swing=0.0,hit=false,hurt=0.0,skillWait=0.0,teleport=0.0,age=0.0
    private var misses=0,turn=0,attackID=0,chooseIn=0.0
    private var duration:Double {min(0.4,model.hero.delay)}
    var motion:HeroMotion {
        HeroMotion(gait:gait,airborne:hop>0 ? 1:0,attack:swing>0 ? 1-swing/duration:nil,
                   style:(turn%2==0 ? AttackStyle.slash:.farCut).forJob(model.job),idleTime:age,hurt:(hurt*6).clamped(0,1))
    }
    init(_ hero:Profile,lease:String,owner:String,life:Double) {
        self.model=hero;self.lease=lease;self.owner=owner
        maxHP=hero.maxHP*50;hp=maxHP*life;mp=hero.maxMP
    }
    func enter() {
        summon=true;target=nil;hop=0;wait=0;swing=0;hit=false;walking=0;gait=Gait()
    }
    private func jump(to height:Double) {
        fromY=y;toY=height;hop=0.56
    }
    private func move(_ battle:Battle,_ dt:Double,to goal:Double,height:Double,stop:Double) {
        let dx=goal-x,prev=x
        if abs(dx)>stop {
            face=dx>=0 ? 1:-1
            x+=face*min(abs(dx)-stop,model.walkSpeed*dt)
        }
        if hop<=0,abs(height-y)>2,abs(dx)<stop+110 {jump(to:height)}
        if hop>0 {
            hop=max(0,hop-dt)
            let t=1-hop/0.56
            y=fromY+(toY-fromY)*t+sin(.pi*t)*88
        } else if y>0 && !battle.ledges.contains(where:{$0.supports(x) && abs($0.y-y)<2}) {jump(to:0)}
        gait.advanceHero(x-prev,dt)
    }
    func tick(_ b:Battle,_ dt:Double) {
        guard b.camp==nil,hp>0 else {return}
        if summon {
            x=(b.x-90*b.face).clamped(36,b.stage.width-36);y=b.y;face=b.face
            portal=b.p.reduced ? 0.23:0.82;summon=false
            b.fx(.seal,x,y+54,0x70eaff,205,portal)
            if !b.p.reduced {b.sparks(x,y+74,0xffe698,20)}
        }
        age+=dt;portal=max(0,portal-dt)
        if portal>0.28 {return}
        hurt-=dt;wait-=dt;skillWait-=dt;teleport-=dt;chooseIn-=dt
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
        if let previous=target,previous.hp<=0 || previous.flight != nil || walking>12 {
            target=nil;swing=0;hit=false;chooseIn=0
        }
        if target==nil && chooseIn<=0 {
            let live=b.enemies.filter{$0.hp>0 && $0.flight==nil}
            // Help immediately near the player. Fan out after the first encounter.
            target=age<1.2 ? live.min(by:{abs($0.x-x)<abs($1.x-x)}):live.randomElement()
            walking=0;chooseIn=0.35
        }
        guard let f=target else {
            move(b,dt,to:(b.x-93*b.face).clamped(35,b.stage.width-35),height:b.y,stop:6)
            return
        }
        if hurt<=0,!model.veiled,let attacker=b.enemies.first(where:{g in
            g.hp>0 && g.stun<=0 && g.flight==nil && abs(g.x-x)<(g.boss ? 245:126)
                && abs(g.contactY(y+50)-y-50)<98
        }) {
            hurt=attacker.fury ? 0.54:1.05
            if Double.random(in:0..<1)>=model.dodgeRate(level:attacker.level,boss:attacker.boss,accuracy:attacker.reference.accuracy) {
                let amount=model.incoming(attacker.projectile,level:attacker.level,spell:attacker.spell,roll:Double.random(in:0...1))
                hp=max(0,hp-max(1,amount))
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
        let dx=f.x-x,reach=model.hero.reach
        if hop>0 || abs(dx)>reach+f.bodyRadius || abs(f.contactY(y+50)-y-50)>68 {
            walking+=dt
            if abs(dx)>600 && model.teleportRank>0 && teleport<=0 && hop<=0 {
                b.fx(.smoke,x,y+52,0x8bd7ff,110,0.34)
                x+=(dx>0 ? 1:-1)*min(abs(dx)-80,b.viewWidth*Skill.travelFraction)
                teleport=Skill.teleportDelay(model.teleportRank)
                b.fx(.seal,x,y+52,0x8bd7ff,117,0.34)
            }
            move(b,dt,to:f.x,height:f.base,stop:abs(f.base-y)>2 ? 0:min(85,reach*0.62))
            return
        }
        walking=0;gait.advanceHero(0,dt)
        if wait<=0 {
            face=dx>=0 ? 1:-1;turn+=1;hit=false
            swing=duration;wait=model.hero.delay
            attackID=0
            if skillWait<=0,let code=[1,2].first(where:{model.skillRank($0)>0 && !model.skill($0).buff && Double(model.skill($0).mp)<=mp}) {
                attackID=code;mp-=Double(model.skill(code).mp);skillWait=model.skill(code).cooldown
            }
        }
        swing=max(0,swing-dt)
        if !hit && swing<=duration*(1-AttackStyle.contact) {
            hit=true
            strike(b,f)
        }
    }
    private func strike(_ b:Battle,_ f:Foe) {
        let py=f.contactY(y+54),c=model.hero.hue
        if model.job==1 || model.job==2 {
            let vector=Joint(f.x-x,py-y-55)
            b.fx(model.job==2 ? .arrow:.star,x,y+55,c,76,0.14,vector.x/0.14,vector.y/0.14,vector.angle)
        } else {b.fx(.wave,x+face*62,y+52,c,128,0.18,face*171,0,face)}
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
        avatar(ally.model,x,y,HeroPose.height,ally.face,ally.model.veiled ? alpha*0.46:alpha,ally.motion)
        if t<0.3 {
            bar(ally.hp/ally.maxHP,x,y+HeroPose.height+16,117,9,0x61f5d3)
            label(ally.model.nickname ?? "",x,y-17,17,0x8df5ef,true,177)
        }
    }
}
