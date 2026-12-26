import Foundation

@main struct CampStoneTests {
    static func accept(_ b:Battle,_ q:Quest) {
        precondition(b.p.transact(q,at:q.giver))
        if let target=q.target {
            let stage=Stage(MonsterCard.sources[target].first!.map)
            for _ in 0..<q.required {b.p.quests?.record(target,on:stage)}
        }
        precondition(b.p.journal.ready(q))
    }
    static func complete(_ b:Battle,_ q:Quest) {
        accept(b,q)
        precondition(b.p.transact(q,at:q.recipient))
        precondition(!b.p.transact(q,at:q.recipient))
    }
    static func enter(_ b:Battle,_ zone:Int) {
        let first=zone*10+1
        b.load(first,visit:CampVisit(origin:first,viaGate:true))
        precondition(b.camp?.zone==zone)
    }
    static func advance(_ b:Battle,_ frames:Int) {
        for _ in 0..<frames {b.tick(1.0/60)}
    }
    static func collectAll(_ b:Battle) {
        let rain=b.camp!.stoneRain!
        for i in rain.sites.indices where rain.stock.piles[i]>0 {
            let site=rain.sites[i]
            b.x=site.foot.x;b.y=site.foot.y;b.vx=0;b.vy=0;b.grounded=true
            advance(b,9)
        }
        precondition(rain.remaining==0 && rain.stock.total==0)
    }
    static func main() throws {
        let key="Astra.CampStones."+UUID().uuidString,db=UserDefaults(suiteName:key)!
        defer {db.removePersistentDomain(forName:key)}
        let saves=Saves(db),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        var hero=Profile(job:0)
        hero.highest=50;hero.level=100;hero.nickname="Roux";hero.recommend()
        saves.write(hero);game.play(0)
        let b=game.b,seed=b.seed
        var earned=0
        for z in 0..<5 {
            enter(b,z)
            let jobs=Quest.byZone[z]!.filter{$0.giver.map==nil}
            if let boss=Quest.byZone[z]!.first(where:{$0.giver.map != nil}) {complete(b,boss)}
            precondition(b.p.journal.campCount(z)==0)
            for (i,q) in jobs.enumerated() {
                let n=i+1
                if n==10 {
                    accept(b,q)
                    let pos=b.camp!.people[q.recipient.role].foot
                    b.x=pos.x;b.y=pos.y
                    game.act(.quest(.meet(q.id)));game.act(.quest(.commit(q.id)))
                    precondition(game.questView.page == .result && game.questView.milestone==10)
                    game.render();advance(b,30)
                    precondition(b.camp!.stoneRain==nil)
                    game.act(.resume)
                } else {complete(b,q)}
                let milestone=n%10==0
                precondition(b.p.journal.milestone(for:q)==(milestone ? n:nil))
                advance(b,1)
                let rain=b.camp!.stoneRain
                precondition((b.p.journal.campStones?[z]?.waves ?? 0)==n/10)
                if n<10 {precondition(rain==nil)}
                guard milestone else {continue}
                earned+=150
                let storm=rain!
                precondition(storm.sites.count==150 && storm.remaining==150 && storm.stock.total==150)
                let street=storm.sites.filter{$0.foot.y==0}
                precondition(street.count==80 && street.first!.foot.x<100 && street.last!.foot.x>CityCamp.width-100)
                for ledge in b.ledges {
                    precondition(storm.sites.contains{$0.foot.y==ledge.y && ledge.supports($0.foot.x)})
                }
                for point in storm.sites.map(\.foot) {
                    precondition((38...CityCamp.width-38).contains(point.x))
                    precondition(point.y==0 || b.ledges.contains{$0.y==point.y && $0.supports(point.x)})
                }
                advance(b,25)
                precondition(storm.remaining==150 && b.p.stones.stones==earned-150)
                advance(b,237)
                precondition(storm.started==nil && storm.remaining+b.p.stones.stones==earned)
                collectAll(b)
                precondition(b.p.stones.stones==earned && b.p.valid)
                precondition(saves.load(0)?.stones.stones==earned)
                enter(b,z);advance(b,3)
                precondition(b.camp?.stoneRain==nil)
            }
        }
        precondition(b.p.journal.finished.count==154 && b.p.stones.stones==2250 && b.seed==seed)
        precondition(saves.loadOrCreate(1).stones.stones==0)
        print("All 15 camp milestones: 2,250 collectible stones, every roof and street, boss exclusions, result pause and separate hero saves passed")

        let field=Battle(hero)
        let jobs=Quest.byZone[0]!.filter{$0.giver.map==nil}
        for q in jobs.prefix(9) {complete(field,q)}
        let parcel=Quest.byID[114]!
        field.load(parcel.recipient.map!)
        complete(field,parcel)
        precondition(field.p.journal.milestone(for:parcel)==10 && field.p.journal.campStones==nil)
        enter(field,1);advance(field,1)
        precondition(field.camp!.stoneRain==nil)
        let old=try JSONEncoder().encode(field.p)
        precondition(!String(decoding:old,as:UTF8.self).contains("campStones"))
        let restored=Battle(try JSONDecoder().decode(Profile.self,from:old))
        enter(restored,0);advance(restored,42)
        let midDrop=Battle(restored.p)
        midDrop.p.stones.add(StonePouch.limit)
        advance(midDrop,1)
        let rain=midDrop.camp!.stoneRain!
        precondition(rain.remaining==150 && rain.started==nil)
        midDrop.p.stones.stones-=1
        advance(midDrop,30)
        precondition(midDrop.p.stones.stones==StonePouch.limit && rain.remaining==149)
        let partial=try JSONEncoder().encode(midDrop.p)
        let resumed=Battle(try JSONDecoder().decode(Profile.self,from:partial))
        advance(resumed,30)
        precondition(resumed.camp!.stoneRain!.remaining==149 && resumed.p.valid)
        resumed.p.stones=StonePouch()
        collectAll(resumed)
        precondition(resumed.p.stones.stones==149)
        print("Field hand-in, legacy save, interruption mid-shower, overflow, partial pile and reload passed")

        let stacked=Battle(hero)
        for q in jobs {complete(stacked,q)}
        stacked.p.stones.add(StonePouch.limit)
        enter(stacked,0);advance(stacked,760)
        let combined=stacked.camp!.stoneRain!
        precondition(combined.stock.waves==3 && combined.remaining==450 && combined.stock.piles.allSatisfy{$0==3})
        stacked.p.stones=StonePouch()
        stacked.p.reduced=true
        collectAll(stacked)
        precondition(stacked.p.stones.stones==450 && combined.flights.isEmpty && stacked.p.valid)
        var bad=stacked.p
        bad.quests?.campStones?[0]?.piles[0]=4
        precondition(!bad.valid)
        bad=stacked.p
        bad.quests?.campStones?[0]?.waves=4
        precondition(!bad.valid)
        bad=stacked.p
        bad.quests?.campStones?[0]?.piles=[]
        precondition(!bad.valid)
        print("Three banked waves, no lost stacks, reduced motion and malformed ledgers passed")
    }
}
