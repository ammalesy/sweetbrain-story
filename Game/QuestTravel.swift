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
        if case .person(let npc)=self,npc.map==nil {return field*2-1}
        return field*2
    }
}

final class QuestRoute {
    let id:Int,destination:QuestDestination
    var axis=0.0
    var prey:Foe?
    var landing:Double?
    init(_ id:Int,_ destination:QuestDestination) {self.id=id;self.destination=destination}
}

extension Battle {
    private var routePosition:Int {2*stage.id-(camp==nil ? 0:1)}
    func destination(_ q:Quest)->QuestDestination {
        if q.trial != nil && p.journal.available(q) {return .person(q.giver)}
        if let species=q.target,!p.journal.ready(q) {
            // Unlocked maps form a contiguous prefix. Prefer the current
            // field if it contains the target, then the nearest open one.
            let maps=MonsterCard.sources[species].map(\.map)
            let best=maps.filter{$0<=p.highest}.min{abs(2*$0-routePosition)<abs(2*$1-routePosition)}
            return .monster(species,map:best ?? maps[0])
        }
        return .person(q.recipient)
    }
    private func canGuide(_ q:Quest)->Bool {
        p.journal.active.contains(q.id) || (p.classQuest?.id==q.id && p.journal.available(q))
    }
    func startRoute(_ q:Quest)->Bool {
        guard canGuide(q),hp>0 else {return false}
        let goal=destination(q)
        guard goal.field<=p.highest else {return false}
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
        if inSecret || routePosition != path.destination.position {
            let forward=path.destination.position>routePosition
            guard let gate=gates.first(where:{gate in
                if inSecret {return gate.passage == .exit}
                let position=gate.campMap.map{2*$0-1} ?? 2*gate.to
                return (forward ? position>routePosition:position<routePosition) && gate.to<=p.highest
            }) else {stopRoute();return}
            if grounded,let nearGate,nearGate.foot==gate.foot {
                // Use normal map entry, spawn and save behavior. Only an
                // automatic gate crossing carries the guide into a new map.
                warp()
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
            if let landing=path.landing {steer(landing)}
            return
        }
        path.landing=nil
        if y==goal.y && (y==0 || ledges.contains(where:{$0.y==y && $0.supports(x) && $0.supports(goal.x)})) {
            steer(goal.x);return
        }
        if goal.y>y,let step=routeStep(goal) {
            steer(step)
            if abs(x-step)<7 && abs(vx)<52 {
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
    private func routeStep(_ goal:Joint)->Double? {
        guard var upper=ledges.first(where:{$0.y==goal.y && $0.supports(goal.x)}) else {return nil}
        while upper.y>y {
            let lower=ledges.filter{$0.y<upper.y && upper.y-$0.y<182 &&
                abs($0.x-upper.x)<($0.w+upper.w)*0.5-16}.max{$0.y<$1.y}
            guard let lower else {return y==0 && upper.y<182 ? upper.x:nil}
            if lower.y==y && lower.supports(x) {
                let west=max(lower.x-lower.w/2,upper.x-upper.w/2)
                let east=min(lower.x+lower.w/2,upper.x+upper.w/2)
                return (west+east)*0.5
            }
            upper=lower
        }
        return nil
    }
}
