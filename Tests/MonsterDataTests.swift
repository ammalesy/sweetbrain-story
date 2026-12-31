import Foundation

// Pass a policy response from a freshly seeded API as the final argument.
@main struct MonsterDataTests {
    static func main() throws {
        let data=try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments.last!))
        struct Response:Decodable {let monsters:MonsterCatalog;let config:LiveRules}
        let response=try JSONDecoder().decode(Response.self,from:data)
        let catalog=response.monsters
        let rows=catalog.creatures!
        let baseline=MonsterIndex(catalog)!
        var p=Profile(job:0)
        var expected=LiveRules()
        expected.shopRevision=1
        precondition(response.config==expected && rows.count==30 && rows.flatMap{$0.levels}.count==105)
        for c in rows {
            for r in c.levels {
                let f=Foe(c.id,r.level,0,0,0,map:r.map)
                p.level=f.level
                let stats=f.reference
                precondition(r.hp==stats.hp && r.mp==stats.mp && r.atk==stats.physical && r.magic==stats.magic)
                precondition(r.def==stats.armor && r.mdef==stats.resistance && r.avoid==stats.avoid && r.acc==stats.accuracy)
                precondition(r.gold==f.goldReward && r.speed==f.pace && p.experience(for:f)==(r.exp,r.job))
                precondition(baseline.row(c.id,r.map)?.level==f.level && c.name==f.info.name)
            }
        }
        let old=Foe(0,1,0,0,0,map:1)
        old.hp=old.full/4
        var payload=try JSONSerialization.jsonObject(with:JSONEncoder().encode(catalog)) as! [String:Any]
        var defs=payload["creatures"] as! [[String:Any]]
        var levels=defs[0]["levels"] as! [[String:Any]]
        levels[0].merge(["level":77,"hp":222,"mp":31,"atk":42,"magic":53,"def":7,"mdef":8,"gold":999,"acc":12,"avoid":13,"exp":400,"job":500,"speed":46.5]){_,v in v}
        defs[0]["levels"]=levels
        defs[0]["name"]="New name"
        var boss=defs[29]["levels"] as! [[String:Any]]
        boss[0]["hp"]=90_000_000
        boss[0]["level"]=91
        defs[29]["levels"]=boss
        func index() throws -> MonsterIndex? {
            payload["creatures"]=defs
            return try MonsterIndex(JSONDecoder().decode(MonsterCatalog.self,from:JSONSerialization.data(withJSONObject:payload)))
        }
        var equipment=EquipmentBook()
        precondition(equipment.select(.page(1)) && equipment.select(.entry(7)))
        precondition(!equipment.sources.contains{$0.id==0})
        MonsterIndex.current=try index()
        equipment.refreshSources()
        precondition(equipment.entry.level==70 && equipment.sources.contains{$0.id==0 && $0.maps=="01"})
        precondition(equipment.select(.group(true)) && equipment.select(.entry(4)))
        precondition(equipment.entry.level==100 && equipment.sources.first?.id==29)
        defer {MonsterIndex.current=nil;LiveRules.current=LiveRules()}
        LiveRules.current.enemies=["0":["hp":150,"exp":50]]
        old.refreshStats()
        precondition(old.full==333 && old.hp==333.0/4 && old.level==77 && old.info.name=="New name")
        let f=GuideSelection(0,1).foe
        precondition(f.level==77 && f.full==333 && f.reference.accuracy==12 && f.reference.avoid==13)
        precondition(f.reference.mp==31 && f.damage==42 && f.projectile==53 && f.pace==46.5)
        p.level=1
        precondition(p.experience(for:f)==(10,25))
        p.level=77
        precondition(f.reference.armor==7 && f.reference.resistance==8 && f.goldReward==999 && p.experience(for:f)==(200,500))
        precondition(GuideSelection(0,2).foe.level==3 && GuideSelection(0,2).foe.full==38)
        let titan=GuideSelection(29,50).foe
        precondition(titan.full==90_000_000 && titan.level==91 && titan.gearLevel==100)
        titan.hp*=0.25
        let snap=BossSnapshot(titan)
        precondition(BossRecord.alive(snap).valid(on:50))
        snap.restore(titan)
        precondition(titan.hp==titan.full/4)
        defs[0]["levels"]=[levels[0]]
        let partial=try index()
        precondition(partial==nil && MonsterIndex.current?.row(0,1)?.level==77)
        defs[0]["levels"]=levels
        defs[29]["cycle"]=[9,10]
        let invalid=try index()
        precondition(invalid==nil)
        print("PASS: 105 live habitats, rewards, guide, hot reload, save compatibility and rejected partial data")
    }
}
