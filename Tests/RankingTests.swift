import Foundation

@main struct RankingTests {
    static func main() throws {
        var record=PvPRecord()
        precondition(record.games==0 && record.rate(0)=="—")
        for value in [PvPResult.win,.loss,.draw] {record.add(value)}
        precondition(record.points==17 && record.rate(record.wins)=="33.3%")
        let key="Ranked."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let store=Saves(d),game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        game.play(0)
        precondition(game.p.pvp==nil)
        game.act(.duel(.open))
        let room=game.duel!
        room.command(.fight)
        room.match!.frame.time=15
        room.match!.frame.players[1].hp=0
        room.tick(0.02)
        precondition(room.result==nil && game.p.pvp==nil)
        room.reset(.waiting);room.side=1
        room.receive(.start(DuelHero(Profile(job:2))))
        var packet=room.match!.frame
        packet.time=8
        packet.players[0].hp=0;packet.players[1].hp=0
        for _ in 0..<4 {room.receive(.state(packet))}
        precondition(game.p.pvp?.points==5 && store.load(0)?.pvp?.draws==1)
        precondition(store.loadOrCreate(1).pvp==nil)
        room.command(.back);game.act(.duel(.back))
        let archived=try CloudSave(store).encode()
        let snapshot=try JSONDecoder().decode(CloudSave.self,from:Data(archived.utf8))
        precondition(snapshot.valid && snapshot.heroes[0]?.pvp?.points==5)
        var pending=[(RankPage?)->Void]()
        game.fetchRanking={_,_,callback in pending.append(callback)}
        game.act(.menu(.ranking));game.act(.rank(.sort(true)))
        precondition(pending.count==2 && game.ranking.wins)
        let page=try JSONDecoder().decode(RankPage.self,from:Data("""
        {"total":1,"heroes":[{"name":"Astra","level":84,"job":1,"jobLevel":94,
          "pvp":{"wins":7,"losses":2,"draws":1},"worn":[],
          "stats":{"hp":1000,"mp":201,"str":8,"dex":12,"int":31,"luk":22,"atk":213,"magic":250,
          "defense":98,"mdef":129,"speed":300,"crit":9,"criticalDamage":174,
          "accuracy":45,"avoid":22,"low":2,"high":12,"bonus":1,"ap":5}}]}
        """.utf8))
        pending[0](page)
        precondition(game.ranking.results==nil)
        pending[1](page)
        game.render()
        game.act(.rank(.view(0)));game.render()
        precondition(game.ranking.focus==0)
        game.act(.resume)
        precondition(game.ranking.focus==nil && game.b.screen == .ranking)
        game.act(.rank(.refresh));game.act(.resume);pending[2](page)
        precondition(game.b.screen == .field && game.ranking.results==nil)
        print("PASS per-hero draw, duplicate frames, cloud, stale pages, ranking navigation")
    }
}
