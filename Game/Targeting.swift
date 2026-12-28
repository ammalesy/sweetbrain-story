import Foundation

// Freeze both the attacker's facing and the floor at the start of a basic
// attack. Splash checks must obey the same rule as the initial aim.
struct BasicLane {
    let feet:Joint,dir:Double,reach:Double
    func contains(_ foe:Foe)->Bool {
        let distance=(foe.x-feet.x)*dir
        if foe.boss {
            let height=feet.y+50
            return foe.hp>0 && distance >= -foe.bodyRadius && distance<=reach+foe.bodyRadius
                && abs(foe.contactY(height)-height)<=54
        }
        return foe.hp>0 && distance>=0 && distance<=reach+28
            && abs(foe.base-feet.y)<=63 && abs(foe.mid-feet.y-50)<=74
    }
}

extension Battle {
    func lane(_ facing:Double)->BasicLane {BasicLane(feet:Joint(x,y),dir:facing,reach:p.hero.reach)}

    func rollDamage(_ f:Foe,_ factor:Double)->ImpactRoll {
        let bonus=buffs[3]>0 ? [0.0,0,16,15][p.job]:0
        let critical=Double(random(1000))<(p.veiled ? 1000:min(85,p.crit+bonus)*10)
        let amount=p.outgoing(f.reference,level:f.level,skill:factor,critical:critical,
            power:powerBonus,roll:Double(random(10001))/10000,armorRoll:Double(random(10001))/10000)
        return ImpactRoll(amount:Int(amount),critical:critical)
    }

    func scheduleAreaAttack(_ skill:Skill,_ id:Int,_ field:MasterField,_ point:Joint,_ targets:[Foe],_ first:Double) {
        var plan=[ObjectIdentifier:[ImpactRoll]]()
        plan.reserveCapacity(targets.count)
        for f in targets {plan[ObjectIdentifier(f)]=skill.areaRolls{rollDamage(f,$0)}}
        for i in 0..<skill.impactCount {
            queue.append(Strike(id:id,x:point.x,y:point.y,direction:field.dir,
                                delay:first+skill.impactInterval*Double(i),factor:skill.multiplier/Double(skill.impactCount),
                                phase:i,targets:targets,plan:plan))
        }
    }

    // Class 4 hits every visible target in the appropriate portion of the
    // viewport, including upper and lower platforms. Keep the chosen
    // number of blows for each class.
    func supremeCast(_ skill:Skill,_ contact:Double) {
        let field=masterField(face)
        let targets=enemies.filter{field.supreme($0,p.job)}
        let focus=field.supremeFocus(skill)
        invocations.append(Invocation(skill:skill,origin:field.origin,target:focus,dir:face,field:field,
                                      beams:skill.wormhole ? targets:[]))
        scheduleAreaAttack(skill,12+p.job,field,focus,targets,skill.wormhole ? skill.spellImpact:contact)
        burst=0.68;shake=7
        sparks(x,y+48,p.hero.hue,16)
    }
}

extension MasterField {
    func onScreen(_ f:Foe)->Bool {
        f.hp>0 && f.x+f.bodyRadius>=left && f.x-f.bodyRadius<=left+width && f.overlaps(bottom,bottom+600)
    }
    // The melee limit is half the full viewport, measured from the caster.
    // Keep this cast-time extent shared by targeting, AUTO and the effect.
    func supremeSweep(_ job:Int)->(start:Double,end:Double) {
        guard job==0 || job==3 else {return (left,left+width)}
        let reach=min(width*0.5,max(0,(edge-origin.x)*dir))
        return (origin.x,origin.x+dir*reach)
    }
    func supremeFocus(_ skill:Skill)->Joint {
        let sweep=supremeSweep(skill.job)
        return Joint((sweep.start+sweep.end)*0.5,bottom+(skill.wormhole ? 310:268))
    }
    func supreme(_ f:Foe,_ job:Int)->Bool {
        guard onScreen(f) else {return false}
        let sweep=supremeSweep(job)
        return f.x+f.bodyRadius>=min(sweep.start,sweep.end) && f.x-f.bodyRadius<=max(sweep.start,sweep.end)
    }
}

extension Skill {
    // Use three independent Classic rolls at the cast's own rank. Double
    // their post-defense integer total before splitting it across class 4
    // impacts, so flat armor, critical damage and rounding cannot skew 2x.
    // Accuracy, deaths, on-hit passives and loot still resolve on impact.
    func areaRolls(_ roll:(Double)->ImpactRoll)->[ImpactRoll] {
        let hits=(0..<3).map{_ in roll(masterMultiplier/3)}
        if id==6 {return hits}
        if impactCount==3 {return hits.map{ImpactRoll(amount:2*$0.amount,critical:$0.critical)}}
        let total=hits.reduce(0){$0+2*$1.amount}
        let count=impactCount
        return (0..<count).map { i in
            let part=total*(i+1)/count-total*i/count
            let crit=count==1 ? hits.contains{$0.critical}:hits[i*3/count].critical
            return ImpactRoll(amount:part,critical:crit)
        }
    }
}
