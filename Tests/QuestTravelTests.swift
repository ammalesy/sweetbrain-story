import Foundation

@main struct QuestTravelTests {
    static func battle(_ hero:Int=0)->Battle {
        var p=Profile(job:hero)
        p.highest=50;p.level=100;p.recommend();p.nickname="Guide"
        let b=Battle(p)
        precondition(b.p.transact(Quest.byID[0]!,at:QuestNPC(0,0)))
        return b
    }

    // Exercise real collision, braking, jump and warp code with deterministic
    // physics and no combat knockback. Test live combat separately below.
    static func run(_ b:Battle,_ fps:Int=60,_ limit:Int=120) {
        let dt=1.0/Double(fps)
        for _ in 0..<(fps*limit) {
            guard let route=b.route else {return}
            b.followQuest(route)
            b.move(dt)
            b.age+=dt
            b.camp?.tick(dt,b.age,Joint(b.x,b.y),false)
        }
        if let route=b.route {
            fatalError("Stuck \(route.destination) map \(b.stage.id) camp \(b.camp != nil), x=\(b.x) y=\(b.y) goal=\(b.traveler.foot) axis=\(route.axis) vx=\(b.vx) vy=\(b.vy)")
        }
    }
    static func main() {
        for fps in [30,60,120] {
            let b=battle(fps==60 ? 3:1)
            // Force the highest observation deck, independent of the random guide spawn.
            for map in [23,33] {
                b.load(map)
                let deck=b.ledges.max{$0.y<$1.y}!
                b.traveler=Traveler(b.stage,at:Joint(deck.x,deck.y))
                let guide=QuestNPC(field:map)
                b.route=QuestRoute(0,.person(guide));run(b,fps)
                precondition(b.nearbyQuestNPC==guide && b.grounded && b.y==deck.y)
                b.route=QuestRoute(0,.person(QuestNPC(field:map+1)));run(b,fps)
                precondition(b.stage.id==map+1 && b.nearbyQuestNPC==QuestNPC(field:map+1))
            }
            for zone in 0..<5 {
                let first=zone*10+1
                b.load(first,visit:CampVisit(origin:first,viaGate:true))
                for role in [4,1,6,5,0,3,2] {
                    let person=QuestNPC(zone,role)
                    b.route=QuestRoute(0,.person(person));run(b,fps)
                    precondition(b.nearbyQuestNPC==person && b.grounded)
                }
            }
            for map in 1...50 {
                b.load(map)
                let person=QuestNPC(field:map)
                b.route=QuestRoute(0,.person(person));run(b,fps)
                precondition(b.nearbyQuestNPC==person && b.grounded)
                for gate in b.gates {
                    let destination:QuestNPC
                    if let first=gate.campMap {destination=QuestNPC(Stage(first).zone,0)}
                    else {destination=QuestNPC(field:gate.to)}
                    b.load(map)
                    b.route=QuestRoute(0,.person(destination));run(b,fps,180)
                    precondition(b.nearbyQuestNPC==destination)
                }
            }
            print("All camp residents, field travellers, gates and elevated routes passed at \(fps) FPS")
        }
        let b=battle()
        b.load(50)
        precondition(b.startRoute(Quest.byID[0]!))
        run(b,60,3500)
        precondition(b.nearbyQuestNPC==QuestNPC(0,3))
        let far=QuestNPC(field:50)
        b.route=QuestRoute(0,.person(far));run(b,60,3500)
        precondition(b.nearbyQuestNPC==far)
        print("Walked through every chapter in both directions")
        let local=Quest.byID[1]!,parcel=Quest.byID[2]!
        var starter=Profile(job:0)
        starter.level=100;starter.recommend();starter.nickname="Guide"
        let hunt=Battle(starter)
        hunt.warpAllowed={false} // Walking through gates stays free for every quest.
        precondition(hunt.p.transact(Quest.byID[0]!,at:QuestNPC(0,0)))
        precondition(hunt.p.transact(Quest.byID[0]!,at:QuestNPC(0,3)))
        precondition(hunt.p.transact(local,at:local.giver) && hunt.p.transact(parcel,at:parcel.giver))
        hunt.load(1,visit:CampVisit(origin:1,viaGate:true))
        precondition(!hunt.p.hasVisited(3) && hunt.startRoute(parcel))
        hunt.manualMovement();precondition(hunt.route==nil)
        precondition(hunt.startRoute(local))
        hunt.manualMovement();precondition(hunt.route==nil)
        precondition(hunt.startRoute(local))
        for _ in 0..<2400 where hunt.route != nil {hunt.tick(1.0/60)}
        precondition(hunt.camp==nil && hunt.route==nil && hunt.killed==0 && !hunt.hunter.enabled)
        precondition(hunt.enemies.contains{$0.species==local.target && hunt.lane(hunt.face).contains($0)})
        for _ in 0..<local.required {hunt.p.quests?.record(local.target!,on:hunt.stage)}
        precondition(hunt.startRoute(local));run(hunt)
        precondition(hunt.nearbyQuestNPC==local.giver && hunt.focusedHandIn==local.id)
        precondition(hunt.startRoute(parcel));run(hunt)
        precondition(hunt.nearbyQuestNPC==parcel.recipient && hunt.p.hasVisited(parcel.recipient.map!))
        let boss=Quest.byID[5]!
        hunt.p.highest=10;hunt.load(10)
        precondition(hunt.p.transact(boss,at:boss.giver))
        let target=hunt.enemies.first{$0.boss}!
        hunt.enemies.removeAll{$0.boss}
        precondition(hunt.startRoute(boss))
        hunt.tick(1.0/60)
        precondition(hunt.route != nil && hunt.route?.prey==nil)
        hunt.enemies.append(target)
        run(hunt)
        precondition(hunt.lane(hunt.face).contains(target))
        print("Discovery by guided walking, cancellation, typed monster approach without auto attacks, return, delivery and boss respawn passed")

        // Both Mali and Kla send parcels to Fah. Select the later parcel
        // without claiming the earlier reward or changing its progress.
        let delivery=battle()
        for id in [4,111] {
            let job=Quest.byID[id]!
            precondition(delivery.p.transact(job,at:job.giver))
            let map=MonsterCard.sources[job.target!].first!.map
            for _ in 0..<job.required {delivery.p.quests?.record(job.target!,on:Stage(map))}
            precondition(delivery.p.transact(job,at:job.recipient))
        }
        let parcel2=Quest.byID[118]!,receiver=parcel2.recipient
        precondition(delivery.p.transact(parcel2,at:parcel2.giver))
        delivery.load(1,visit:CampVisit(origin:1,viaGate:true))
        precondition(delivery.startRoute(parcel2));run(delivery)
        precondition(delivery.nearbyQuestNPC==receiver)
        precondition(delivery.p.journal.interaction(receiver)?.id==0)
        precondition(delivery.p.journal.interaction(receiver,preferred:delivery.focusedHandIn)?.id==118)
        precondition(delivery.p.transact(parcel2,at:receiver))
        precondition(delivery.p.journal.interaction(receiver)?.id==0)
        print("Two parcels at one recipient respect the guided selection")
    }
}
