import Foundation

@main struct ControlTests {
    static func liveMenus() {
        let key="LiveMenus."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let saves=Saves(d),dt=1.0/120
        var hero=Profile(job:0)
        hero.level=100;hero.unlockedClass=3;hero.recommend();hero.highest=50
        hero.lessons=LessonRecord(muted:true);hero.supplies=Supplies()
        hero.mastery.level=30;hero.mastery.learn(6,base:70);hero.mastery.assign(6,slot:0)
        saves.write(hero)
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        g.play(0)
        let b=g.b
        b.load(1);b.enemies=[];b.seed=123
        for menu:Screen in [.more,.pets,.patches,.events,.bag,.shop,.album,.bestiary,.equipmentBook,
                            .stats,.atlas,.pause,.skills,.studio,.quests,.daily,.ranking,.friends,.visitor] {
            b.screen=menu
            let age=b.age
            g.simulate(dt)
            precondition(b.age>age && b.screen==menu,"Frozen menu: \(menu)")
        }
        b.screen = .field
        let target=Foe(0,1,b.x+60,0,0)
        target.hp=1;target.stun=30;b.enemies=[target];b.hp=b.p.maxHP*0.1
        b.p.keep(Gear(slot:0,level:1,rarity:0))
        let selected=b.p.bag[0].id
        b.toggleHunt();g.act(.menu(.bag));g.act(.gear(0))
        g.act(.jump);g.act(.toggleHunt)
        precondition(b.vy==0 && b.hunter.enabled)
        for _ in 0..<120 {g.simulate(dt)}
        precondition(b.killed==1 && b.gold>0 && b.screen == .bag && b.hunter.enabled)
        // The target can drop a replacement potion on the same frame.
        precondition(b.drinkWait[0]>0 && b.cooldowns[6]>0)
        b.stopHunt()
        let added=Gear(slot:1,level:1,rarity:0)
        b.leaveGear(added,at:Foe(0,1,b.x,0,0));b.collectGear()
        precondition(g.detailOpen && b.p.bag[g.index].id==selected && b.p.bag.last?.id==added.id)
        b.cardDrops=CardDrops();b.cardDrops.enqueue(28,true)
        let prior=b.age
        g.simulate(dt)
        precondition(b.age>prior && b.cardDrops.age==0)
        g.act(.resume)
        let shown=b.age
        g.simulate(dt)
        precondition(b.screen == .field && b.cardDrops.requiresClose && b.age==shown)
        g.act(.skipDrop);g.suspend();g.simulate(dt)
        precondition(!b.runsWorld && b.age==shown)
        g.act(.resume);g.simulate(dt)
        precondition(b.age>shown)
        b.load(1);b.hp=1;b.inv=0;b.enemies=[Foe(0,1,b.x,0,0)]
        g.act(.menu(.bag));g.act(.gear(0));g.simulate(dt)
        precondition(b.screen == .defeat && !g.detailOpen)
        g.act(.again)
        precondition(b.screen == .field && b.hp>0)
        print("PASS live menus, AUTO, loot selection, delayed boss card, interruption, defeat and retry")
    }
    static func main() throws {
        liveMenus()
        var rules=LiveRules()
        precondition(rules.valid && !rules.requiresUpdate("1.0.1"))
        rules.minimum="1.10.0"
        precondition(rules.requiresUpdate("1.9.99") && !rules.requiresUpdate("1.10") && !rules.requiresUpdate("2.0"))
        rules.minimum="1..1";precondition(!rules.valid)
        rules.minimum="1.0.1";rules.watchPrice=345;rules.elixirPrice=250
        let original=Foe(29,100,100,0,100)
        original.hp*=0.5
        let snap=BossSnapshot(original)
        rules.exp=200;rules.job=150;rules.bossSeconds=300
        rules.enemies=["29":["hp":130,"speed":200,"atk":200,"exp":50,"gold":300]]
        precondition(rules.valid)
        LiveRules.current=rules
        let foe=Foe(29,100,100,0,100)
        snap.restore(foe)
        precondition(foe.hp==foe.full/2 && foe.full==original.full*1.3 && foe.pace==original.pace*2)
        precondition(foe.damage==original.damage*2 && foe.goldReward==7416)
        precondition(Profile(job:1).experience(for:foe)==(90000,43560))
        precondition(EngineerWatch.price==345 && Supply.cost(7)==250 && BossRecord.cooldown==300)
        precondition(BossRecord.alive(BossSnapshot(foe)).valid(on:50))
        LiveRules.current=LiveRules()
        precondition(LootKind.allCases.allSatisfy{$0.base==$0.factoryRate})
        for z in [0,2] {
            let first=z*10+1,city=CityCamp(Stage(first),CampVisit(origin:first,viaGate:true))
            let id=CityCamp.engineerIndex
            let away=Joint(-400,0)
            var sawWest=false,sawEast=false
            var previous=city.people[id].foot
            var last = -1
            for i in 0..<11000 {
                let t=Double(i)/60
                city.tick(1.0/60,t,away,false)
                let npc=city.people[id]
                precondition(npc.foot.y==0 && (115...CityCamp.width-115).contains(npc.foot.x))
                precondition(abs(npc.foot.x-previous.x)<=91.0/60+1e-8)
                previous=npc.foot
                if npc.foot.x<130 {sawWest=true}
                if npc.foot.x>3000 {sawEast=true}
                if t<city.engineer.chatUntil {last=city.engineer.chat}
            }
            precondition(sawWest && sawEast && (0...3).contains(last))
            let here=city.people[id].foot
            for _ in 0..<120 {city.tick(1.0/60,195,away,false,guiding:true)}
            precondition(city.people[id].foot==here)
            for _ in 0..<120 {city.tick(1.0/60,198,away,true)}
            precondition(city.people[id].foot==here && city.nearby(here.x,here.y)==id)
            city.speak(id,200)
            for _ in 0..<180 {city.tick(1.0/60,201,here,false)}
            precondition(here==city.people[id].foot && city.speaking==id)
            for _ in 0..<120 {city.tick(1.0/60,210,away,false)}
            precondition(city.people[id].foot.x != here.x && city.people[id].foot.y==0)
        }
        let store=try CloudSave.open(UUID().uuidString)
        defer {CloudSave.erase(store)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        var response:((String?)->Void)?
        game.checkName={_,_,done in response=done}
        game.startSelected();game.entry?.text="NuI";game.endName(true)
        precondition(store.sharedName==nil && game.entry?.checking==true)
        response?("name.taken")
        precondition(store.sharedName==nil && game.entry?.checking==false)
        game.endName(true);response?(nil)
        precondition(store.sharedName=="NuI")
        game.b.screen = .stats;game.renameHero();game.entry?.text="Mali"
        game.endName(true);response?("name.taken")
        precondition(store.sharedName=="NuI" && game.entry != nil)
        game.endName(true);response?(nil)
        precondition(store.sharedName=="Mali" && game.entry==nil)
        if let file=CommandLine.arguments.dropFirst().first(where:{$0.hasSuffix(".json")}) {
            let raw=try String(contentsOfFile:file,encoding:.utf8)
            let a=try JSONDecoder().decode(CloudSave.self,from:Data(raw.utf8))
            precondition(a.valid)
            let restored=try CloudSave.restore(raw,to:store,revision:7)
            precondition(restored.load(0)?.walkBag.diamonds==730)
        }
        print("PASS policy, prices, boss HP, drops, Engineer street patrol in Thailand/Japan and name dialogs")
    }
}
