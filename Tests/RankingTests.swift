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
        var orders=[String]()
        game.fetchRanking={order,_,callback in orders.append(order);pending.append(callback)}
        game.act(.menu(.ranking));game.act(.rank(.sort(.wins)))
        precondition(pending.count==2 && game.ranking.order == .wins)
        let page=try JSONDecoder().decode(RankPage.self,from:Data("""
        {"total":1,"heroes":[{"name":"Astra","level":84,"unlockedClass":1,"job":1,"jobLevel":94,"maxLevel":98,
          "appearance":{"hair":18,"tone":6,"costume":[3,7,11]},
          "others":[{"job":0,"win":50.0,"loss":50.0},{"job":2,"win":null,"loss":null}],
          "pvp":{"wins":7,"losses":2,"draws":1},"worn":[],
          "stats":{"hp":1000,"mp":201,"str":8,"dex":12,"int":31,"luk":22,"atk":213,"magic":250,
          "defense":98,"mdef":129,"speed":300,"crit":9,"criticalDamage":174,
          "accuracy":45,"avoid":22,"low":2,"high":12,"bonus":1,"ap":5}}]}
        """.utf8))
        let projected=page.heroes[0]
        precondition(page.valid && projected.model.appearance.hair==18 && projected.model.appearance.tone==6)
        precondition(projected.model.looks.wearing==[3,7,11] && projected.model.appearance.photo==nil)
        precondition(projected.model.classIndex==1 && projected.title==Skill.classes[1][1])
        precondition(projected.level==84 && projected.maxLevel==98 && projected.others.count==2)
        pending[0](page)
        precondition(game.ranking.results==nil)
        pending[1](page)
        game.render()
        game.act(.rank(.view(0)));game.render()
        precondition(game.ranking.focus==0)
        game.act(.resume)
        precondition(game.ranking.focus==nil && game.b.screen == .ranking)
        for job in 0...3 {
            for rare in [false,true] {
                for rank in [14,15,19,20] {
                    let upgrade=Upgrade(rank:rank,star10:rare ? Affix(0,2):nil,star20:rare && rank==20 ? Affix(1,10):nil)
                    let weapon=Gear(slot:0,level:80,rarity:0,star:rare,bossID:28,upgrade:upgrade)
                    let h=RankedHero(name:job==0 ? game.p.displayName:"Astra",job:job,level:84,jobLevel:94,
                        maxLevel:98,appearance:projected.appearance,others:[],unlockedClass:1,
                        pvp:projected.pvp,stats:projected.stats,worn:[weapon])
                    let expected:WeaponGlow?=rank<15 ? nil:rare
                        ? (rank==20 ? .crimsonFull:.crimson):(rank==20 ? .full:.standard)
                    precondition(h.valid && h.shiningWeapon?.weaponGlow==expected)
                    game.ranking.results=RankPage(total:1,heroes:[h])
                    var lights=[WeaponGlow](),front=false
                    game.draw={ink,_,bounds,_,alpha,_,_ in
                        if case .radiance(_,let tier)=ink,alpha>0,bounds.midX<game.mid-170 {lights.append(tier)}
                    }
                    game.render()
                    precondition(lights.count==(rank<15 ? 0:1) && lights.first==expected)
                    lights=[];game.act(.rank(.view(0)))
                    game.draw={ink,_,bounds,_,alpha,_,_ in
                        guard bounds.midX<game.mid-170 else {return}
                        if case .radiance(_,let tier)=ink,alpha>0 {lights.append(tier)}
                        if case .forged=ink,!lights.isEmpty {front=true}
                    }
                    game.render();game.draw=nil
                    precondition(lights.count==(rank<15 ? 0:(job==3 ? 4:2)))
                    precondition(lights.allSatisfy{$0==expected} && front==(rank>=15))
                    game.act(.resume)
                }
            }
        }
        print("PASS self and friend list and portrait lighting for four classes at +14/+15/+19/+20")
        game.act(.rank(.sort(.fame)))
        precondition(orders==["level","wins","fame"] && game.ranking.page==0)
        precondition(projected.fame==nil)
        let list=(0..<6).map{i->RankedHero in
            var hero=projected
            hero.fame=[13458,358,62,13,6,0][i]
            return hero
        }
        let result=RankPage(total:7,heroes:list)
        pending[2](result)
        var hearts=0
        game.draw={ink,_,_,_,_,_,_ in if case .glyph("heart.fill",_)=ink {hearts+=1}}
        game.render();game.draw=nil
        precondition(hearts==7 && game.buttons.contains{$0.action == .rank(.sort(.fame))})
        game.act(.rank(.view(0)));game.render()
        precondition(game.ranking.focus==0)
        game.act(.resume);game.act(.rank(.page(1)))
        precondition(game.ranking.page==1 && orders.last=="fame")
        game.act(.rank(.sort(.level)));pending[3](result)
        precondition(game.ranking.results==nil && game.ranking.page==0)
        pending[4](page)
        precondition(Job.all.map(\.title)==["นักดาบ","นักเวทย์","นักล่า","จอมโจร"])
        print("PASS fame tab, heart scores, sort and stale page protection")
        game.act(.rank(.sort(.worldBoss)))
        var raider=projected
        raider.worldJob=raider.job;raider.worldDamage=1_402_306;raider.fame=0
        pending.last!(RankPage(total:1,heroes:[raider]))
        game.render()
        precondition(orders.last=="worldBoss")
        let target=game.buttons.first{$0.action == .rank(.view(0))}!.bounds
        game.touch(44,CGPoint(x:target.midX,y:target.midY),true);game.touch(44,nil)
        var sawRecord=false
        game.draw={ink,_,_,_,_,_,_ in
            if case .label(let text,_,_,_)=ink,text.contains("World Boss"),text.contains(1_402_306.formatted()) {sawRecord=true}
        }
        game.render();game.draw=nil
        precondition(game.ranking.focus==0 && sawRecord)
        game.act(.resume)
        print("PASS World Boss row and record on the hero detail")
        game.act(.rank(.refresh));game.act(.resume);pending.last!(page)
        precondition(game.b.screen == .field && game.ranking.results==nil)
        print("PASS per-hero draw, duplicate frames, cloud, stale pages, ranking navigation")
    }
}
