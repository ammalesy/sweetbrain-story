import Foundation

@main struct ControlTests {
    static func main() throws {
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
            var inAir=false,lots=false,arrived=false,sawWest=false,sawEast=false
            var last = -1
            for i in 0..<11000 {
                let t=Double(i)/60
                city.tick(1.0/60,t,away,false)
                let npc=city.people[id]
                if city.engineer.airborne {
                    inAir=true
                    precondition(city.nearby(npc.foot.x,npc.foot.y) != id)
                    if city.engineer.pose.tuck>0.8 {lots=true}
                } else if npc.foot.y>0 {
                    precondition(city.ledges.contains{$0.y==npc.foot.y && $0.supports(npc.foot.x)})
                    arrived=true
                }
                if npc.foot.x<130 {sawWest=true}
                if npc.foot.x>3000 {sawEast=true}
                if t<city.engineer.chatUntil {last=city.engineer.chat}
            }
            precondition(inAir && arrived && lots && sawWest && sawEast && (0...3).contains(last))
            for _ in 0..<120 {city.tick(1.0/60,200,away,false,guiding:true)}
            let here=city.people[id].foot
            city.speak(id,200)
            for _ in 0..<180 {city.tick(1.0/60,201,here,false)}
            precondition(here==city.people[id].foot)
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
        print("PASS policy, prices, boss HP, drops, Engineer motion and name dialogs")
    }
}
