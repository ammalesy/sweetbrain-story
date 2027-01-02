import Foundation

// Even positions are fields. A camp occupies the space just before its
// opening field. Walking across a chapter boundary therefore takes two gates.
enum QuestDestination:Equatable {
    case person(QuestNPC),monster(Int,map:Int)
    var field:Int {
        switch self {
        case .person(let npc):return npc.map ?? npc.zone*10+1
        case .monster(_,let map):return map
        }
    }
    var position:Int {
        field*2-(isCamp ? 1:0)
    }
    var isCamp:Bool {
        if case .person(let npc)=self {return npc.map==nil}
        return false
    }
}

final class QuestRoute {
    let id:Int,destination:QuestDestination
    var axis=0.0
    var prey:Foe?
    var landing:ClimbStep?
    init(_ id:Int,_ destination:QuestDestination) {self.id=id;self.destination=destination}
}

extension Battle {
    private var routePosition:Int {2*stage.id-(camp==nil ? 0:1)}
    private func isHere(_ goal:QuestDestination)->Bool {
        guard routePosition==goal.position else {return false}
        if !inSecret {return true}
        // The secret room shares the field's ordinary monsters, but has no traveller or boss.
        if case .monster(let species,_)=goal {return stage.pair.contains(species)}
        return false
    }
    private func huntingMap(_ q:Quest,_ species:Int,visitedOnly:Bool)->Int? {
        let maps=MonsterCard.sources[species].map(\.map).filter { map in
            let counts=q.trial.map{$0.map==map} ?? (Stage(map).zone==q.giver.zone)
            return counts && (!visitedOnly || p.hasVisited(map))
        }
        return maps.min{abs(2*$0-routePosition)<abs(2*$1-routePosition)}
    }
    func destination(_ q:Quest)->QuestDestination {
        if q.trial != nil && p.journal.available(q) {return .person(q.giver)}
        if let species=q.target,!p.journal.ready(q) {
            // Guidance walks through real gates and can discover new fields.
            let best=huntingMap(q,species,visitedOnly:false)
            return .monster(species,map:best ?? stage.id)
        }
        return .person(q.recipient)
    }
    func questWarpDestination(_ q:Quest)->QuestDestination? {
        guard hp>0,p.journal.active.contains(q.id) else {return nil}
        let goal:QuestDestination
        if let species=q.target,!p.journal.ready(q) {
            guard let map=huntingMap(q,species,visitedOnly:true) else {return nil}
            goal = .monster(species,map:map)
        } else {
            goal = .person(q.recipient)
            // Camp visits don't unlock the adjoining field. An accepted job
            // from this camp proves the visit even before entering that field.
            if goal.isCamp {
                guard q.giver.map==nil,q.giver.zone==q.recipient.zone else {return nil}
            } else if !p.hasVisited(goal.field) {return nil}
        }
        return isHere(goal) ? nil:goal
    }
    func warpToQuest(_ q:Quest)->Bool {
        guard warpAllowed(),let goal=questWarpDestination(q) else {return false}
        let visit=goal.isCamp ? CampVisit(origin:goal.field,viaGate:true):nil
        load(goal.field,visit:visit)
        route=QuestRoute(q.id,goal)
        if case .person(let npc)=goal {
            let foot=camp?.people[npc.role].foot ?? traveler.foot
            // Land beside the actual resident or newly placed field traveller,
            // including on roofs. Keep the selected parcel until the player talks.
            for offset in [-74.0,74,-40,40,0] {
                let px=foot.x+offset
                guard foot.y==0 || ledges.contains(where:{$0.y==foot.y && $0.supports(px)}) else {continue}
                if let camp,camp.nearby(px,foot.y) != npc.role {continue}
                x=px;y=foot.y;face=offset>0 ? -1:1
                cam=FieldCamera.left(at:x,viewWidth:viewWidth,worldWidth:worldWidth)
                camY=(y-71).clamped(camY,Stage.ceiling-150)
                focusedHandIn=q.id;route=nil
                break
            }
        }
        showWarpArrival()
        return true
    }
    private func canGuide(_ q:Quest)->Bool {
        p.journal.active.contains(q.id) || (p.classQuest?.id==q.id && p.journal.available(q))
    }
    func startRoute(_ q:Quest)->Bool {
        guard canGuide(q),hp>0 else {return false}
        let goal=destination(q)
        stopHunt();release();camp?.speaking=nil
        focusedHandIn=nil
        route=QuestRoute(q.id,goal)
        return true
    }
    func stopRoute() {route=nil;focusedHandIn=nil}

    func followQuest(_ path:QuestRoute) {
        guard let job=Quest.byID[path.id],canGuide(job) else {stopRoute();return}
        if case .monster=path.destination,p.journal.ready(job) {stopRoute();return}
        path.axis=0
        if !isHere(path.destination) {
            let forward=path.destination.position>routePosition
            guard let gate=gates.first(where:{gate in
                if inSecret {return gate.passage == .exit}
                let position=gate.campMap.map{2*$0-1} ?? 2*gate.to
                return forward ? position>routePosition:position<routePosition
            }) else {stopRoute();return}
            if grounded,let nearGate,nearGate.foot==gate.foot {
                // Use normal map entry, spawn and save behavior. Only an
                // automatic gate crossing carries the guide into a new map.
                let overlay=screen
                warp()
                screen=overlay
                path.landing=nil;path.prey=nil;route=path
            } else {walkRoute(path,to:gate.foot)}
            return
        }
        switch path.destination {
        case .person(let npc):
            if let city=camp,!city.people.indices.contains(npc.role) {stopRoute();return}
            let foot=camp?.people[npc.role].foot ?? traveler.foot
            if grounded,nearbyQuestNPC==npc,abs(foot.x-x)<=104 {
                vx=0;face=foot.x<x ? -1:1
                route=nil;focusedHandIn=job.id
                return
            }
            walkRoute(path,to:foot)
        case .monster(let species,_):
            if let old=path.prey,old.hp<=0 || !enemies.contains(where:{$0===old}) {path.prey=nil}
            if path.prey==nil {
                // Favor a target on the current floor or on the ground. An
                // empty field waits for the normal respawn without retargeting.
                func cost(_ f:Foe)->Double {
                    abs(f.x-x)+abs(f.base-y)*2+(f.base==y || f.base==0 ? 0:stage.width)
                }
                path.prey=enemies.filter{$0.species==species && $0.hp>0}.min{cost($0)<cost($1)}
            }
            guard let f=path.prey else {return}
            let dir=f.x<x ? -1.0:1.0
            if grounded,f.flight==nil,abs(f.x-x)<=min(180,p.hero.reach),lane(dir).contains(f) {
                vx=0;face=dir;route=nil
                return
            }
            walkRoute(path,to:Joint(f.flight?.destination ?? f.x,f.base))
        }
    }

    // The same acceleration, ledge collisions, jump and drop are used by
    // the manual controls. Never move the hero directly to the destination.
    private func walkRoute(_ path:QuestRoute,to goal:Joint) {
        func steer(_ aim:Double) {
            let stop=x+vx*abs(vx)/(2*3050)
            path.axis=((aim-stop)/max(18,p.walkSpeed*0.085)).clamped(-1,1)
        }
        if !grounded {
            if let landing=path.landing {steer(landing.x)}
            return
        }
        path.landing=nil
        if y==goal.y && (y==0 || ledges.contains(where:{$0.y==y && $0.supports(x) && $0.supports(goal.x)})) {
            steer(goal.x);return
        }
        if goal.y>y,let step=routeStep(goal) {
            steer(step.x)
            if abs(x-step.x)<7 && abs(vx)<52 {
                path.landing=step;jump()
            }
        } else if y>0 {
            descend(guided:true)
        } else {
            // A patrolling foe can briefly cross the edge of its home platform.
            steer(goal.x)
        }
    }

    // Work backwards through the overlapping roofs/ledges. A different
    // tower at the same altitude must be descended before climbing again.
    private func routeStep(_ goal:Joint)->ClimbStep? {
        guard var upper=ledges.first(where:{$0.y==goal.y && $0.supports(goal.x)}) else {return nil}
        if stage.street != nil,camp==nil {return climb(to:upper,from:y)}
        while upper.y>y {
            let lower=ledges.filter{$0.y<upper.y && upper.y-$0.y<182 &&
                abs($0.x-upper.x)<($0.w+upper.w)*0.5-16}.max{$0.y<$1.y}
            guard let lower else {return y==0 && upper.y<182 ? ClimbStep(upper.x,upper.y,from:y):nil}
            if lower.y==y && lower.supports(x) {
                let west=max(lower.x-lower.w/2,upper.x-upper.w/2)
                let east=min(lower.x+lower.w/2,upper.x+upper.w/2)
                return ClimbStep((west+east)*0.5,upper.y,from:y)
            }
            upper=lower
        }
        return nil
    }
}
