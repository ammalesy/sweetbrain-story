import Foundation

struct Hunter {
    var enabled=false,fire=false
    var axis=0.0,thinkIn=0.0,skillWait=0.0
    var target:Foe?
    var landing:ClimbStep?
    var dropFrom:Double?
    var jumps=0
}

extension Battle {
    var autoWalk:Bool {hunter.enabled && p.autoOptions.walk}
    func stopHunt() {hunter=Hunter()}
    func manualMovement() {
        stopRoute()
        if autoWalk {stopHunt()}
    }
    func configureAuto(_ options:AutoOptions) {
        guard options.valid else {return}
        p.autoOptions=options
        // Discard pending navigation, not the user's current AUTO switch.
        hunter=Hunter(enabled:hunter.enabled)
        buffer=0
    }
    func toggleHunt() {
        stopRoute()
        guard camp==nil else {return}
        if hunter.enabled {stopHunt()}
        else {hunter=Hunter(enabled:true)}
    }
    // Ascend by the overlap between successive ledges. Work backwards from
    // the target column so the player doesn't climb a shorter, adjacent tower.
    func climb(to foe:Foe)->ClimbStep? {
        guard let goal=ledges.first(where:{$0.y==foe.base && $0.supports(foe.home)}) else {return nil}
        return climb(to:goal,from:y)
    }
    // The upper floors of Tokyo and the sky palace require double jumps.
    var usesStreetClimbs:Bool {camp.map{$0.zone>=2} ?? (stage.street != nil)}
    func climb(to goal:Ledge,from y:Double,at startX:Double?=nil)->ClimbStep? {
        let riverside=usesStreetClimbs
        let limit=riverside ? PlatformMotion.doubleRise:PlatformMotion.singleRise
        var upper=goal
        while upper.y>y+1 {
            let below=ledges.filter{$0.y<upper.y && upper.y-$0.y<=limit &&
                abs($0.x-upper.x)<($0.w+upper.w)*0.5-24}
            // Each riverfront building is separate. Plan the next real
            // balcony first, even when the roof is within two jumps.
            let next=riverside ? below.max{$0.y<$1.y}:below.min{abs($0.x-upper.x)<abs($1.x-upper.x)}
            guard let lower=next else {
                return upper.y<=limit && y<1 ? ClimbStep(upper.x,upper.y,from:y):nil
            }
            if lower.y>y+1 {upper=lower;continue}
            guard abs(lower.y-y)<1,!riverside || lower.supports(startX ?? x) else {return nil}
            let west=max(lower.x-lower.w/2,upper.x-upper.w/2)
            let east=min(lower.x+lower.w/2,upper.x+upper.w/2)
            return ClimbStep((west+east)*0.5,upper.y,from:y)
        }
        return nil
    }
    func hunt(_ dt:Double) {
        hunter.thinkIn-=dt;hunter.skillWait-=dt
        if grounded {hunter.landing=nil;hunter.dropFrom=nil}
        if let old=hunter.target,old.hp<=0 || !enemies.contains(where:{$0===old}) {
            hunter.target=nil;hunter.thinkIn=0;hunter.fire=false
        }
        guard hunter.thinkIn<=0 else {return}
        hunter.thinkIn=0.055
        // Share the two quick slots, bottle choice, charges and cooldowns
        // with the player. Empty stacks shouldn't spam the toast overlay.
        let options=p.autoOptions
        if options.hp>0 && hp<=p.maxHP*Double(options.hp)/100 {autoDrink(0)}
        if options.mp>0 && mp<=p.maxMP*Double(options.mp)/100 {autoDrink(1)}
        hunter.fire=false;hunter.axis=0
        if !options.walk {
            hunter.landing=nil;hunter.dropFrom=nil
            huntInPlace(options.skills)
            return
        }
        // Re-evaluate from the hero's current position each steering step.
        // Finish committed jumps before changing the intended landing.
        if grounded || hunter.target==nil {hunter.target=nearest(.infinity)}
        guard let foe=hunter.target else {return}
        if let landing=hunter.landing,!grounded {
            // Brake gradually over the landing strip while airborne.
            steer(landing.x,7)
            return
        }
        let dx=foe.x-x
        let direction=dx>=0 ? 1.0:-1.0
        if let flight=foe.flight {
            steer(flight.destination,64)
            return
        }
        // Check remote skills while travelling. At close range autoAttack
        // rechecks every attack window, including between steering updates.
        let reach=p.hero.reach+(foe.boss ? foe.bodyRadius:14)
        if abs(dx)<reach && lane(direction).contains(foe) {
            hunter.fire=true
            if swing<=0 {face=direction}
            return
        }
        if autoSkill(foe,direction,close:false) {return}
        if foe.base>y+1,let step=climb(to:foe) {
            steer(step.x,9)
            if grounded && abs(x-step.x)<=13 && abs(vx)<72 {
                hunter.landing=step;hunter.jumps+=1;jump()
            }
        } else if grounded && y>1 && (foe.base<y-1 || abs(dx)>reach) {
            // Drop through the current one-way platform only. Normal collision
            // resumes immediately below it so the next floor still catches us.
            hunter.dropFrom=y
            vy = -115;grounded=false;grace=0
            hunter.axis=abs(dx)>55 ? (dx>0 ? 1:-1):0
        } else {
            steer(foe.x,min(84,reach*0.52))
        }
    }
    // In manual movement mode never chase, jump or drop. Reconsider
    // reachable targets every cycle, even if a distant boss is still alive.
    private func huntInPlace(_ skills:Bool) {
        let leftLane=lane(-1),rightLane=lane(1)
        let nearby=enemies.lazy.filter{foe in
            foe.flight==nil && (leftLane.contains(foe) || rightLane.contains(foe))
        }
        hunter.target=nearby.min(by:closer)
        if let foe=hunter.target {
            hunter.fire=true
            if swing<=0 && !left && !right {face=foe.x>=x ? 1:-1}
            return
        }
        guard skills,swing<=0,attack<=0,hunter.skillWait<=0 else {return}
        let slots=p.mastery.slots
        let master=slots.contains(6) && cooldowns[6]<=0
        let supreme=slots.contains(9) && cooldowns[9]<=0
        guard master || supreme else {return}
        let west=masterField(-1),east=masterField(1),job=p.job
        let targets=enemies.lazy.filter { foe in
            let view=foe.x<west.origin.x ? west:east
            return foe.flight==nil && ((master && view.covers(foe,job)) || (supreme && view.supreme(foe,job)))
        }
        if let foe=targets.min(by:closer) {
            _=autoSkill(foe,foe.x>=x ? 1:-1,close:false)
        }
    }
    private func autoDrink(_ row:Int) {
        guard drinkWait[row]<=0,p.supplies.counts[p.supplies.available(row)]>0 else {return}
        drink(row)
    }
    private func autoSkill(_ foe:Foe,_ direction:Double,close:Bool)->Bool {
        guard p.autoOptions.skills,swing<=0,attack<=0,hunter.skillWait<=0 else {return false}
        let field=masterField(direction)
        let master=field.covers(foe,p.job),ultimate=field.supreme(foe,p.job)
        let slots=p.mastery.slots.filter{$0>0 && p.mastery.ranks.indices.contains($0) && Skill.active($0) && p.mastery.ranks[$0]>0 && cooldowns[$0]<=0}
        let canHit=close || (master && slots.contains(6)) || (ultimate && slots.contains(9))
        guard canHit else {return false}
        // Start ready buffs before a volley, then prefer area skills. Never
        // spend MP on a cone or a line unless the target is inside it.
        let priority=slots.filter{p.skill($0).buff && buffs[$0]<=0}
            + [6,9,1,2].filter{slots.contains($0) && !p.skill($0).buff}
        for id in priority {
            let skill=p.skill(id)
            guard skill.buff || (id==6 ? master:id==9 ? ultimate:close) else {continue}
            let cost=Double(skill.mp)
            guard mp>=cost else {continue}
            face=direction;cast(id)
            if skill.buff {hunter.skillWait=0.24}
            return true
        }
        return false
    }
    func autoAttack() {
        guard let foe=hunter.target,foe.hp>0,foe.flight==nil,hunter.skillWait<=0,swing<=0,attack<=0 else {return}
        let direction=foe.x>=x ? 1.0:-1.0
        guard lane(direction).contains(foe) else {return}
        face=direction
        if !autoSkill(foe,direction,close:true) {cast(0)}
    }
    private func steer(_ destination:Double,_ tolerance:Double) {
        let stop=x+vx*abs(vx)/(2*3050)
        if abs(destination-stop)>tolerance {
            // Proportional braking prevents oscillation at double walking speed.
            hunter.axis=((destination-stop)/max(18,p.walkSpeed*0.08)).clamped(-1,1)
        }
    }
}
