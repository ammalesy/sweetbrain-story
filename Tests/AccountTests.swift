import Foundation

@main struct AccountTests {
    static func main() throws {
        let source=try CloudSave.open(UUID().uuidString)
        let target=try CloudSave.open(UUID().uuidString)
        let other=try CloudSave.open(UUID().uuidString)
        defer {for saves in [source,target,other] {CloudSave.erase(saves)}}
        var hero=Profile(job:1)
        hero.nickname="Lumi"
        hero.appearance=Appearance(hair:1,tone:0,photo:UUID())
        hero.eventItems=WalkBag()
        hero.secretPass=true
        source.write(hero)
        precondition(source.load(1)?.nickname=="Lumi")
        let snapshot=try CloudSave(source).encode()
        precondition(!snapshot.contains("photo") && !snapshot.contains("eventItems") && !snapshot.contains("secretPass"))
        precondition(CloudSave(other).empty)
        let restored=try CloudSave.restore(snapshot,to:target,revision:7)
        precondition(restored.load(1)?.nickname=="Lumi")
        precondition(restored.load(1)?.style?.photo==nil)
        precondition(restored.defaults.integer(forKey:CloudSave.revisionKey)==7)
        let testWallet=WalkBag(),portrait=UUID()
        var local=restored.load(1)!
        local.eventItems=testWallet
        local.style?.photo=portrait
        restored.write(local)
        let updated=try CloudSave.restore(snapshot,to:restored,revision:8)
        precondition(updated.load(1)?.eventItems==testWallet && updated.load(1)?.style?.photo==portrait)
        do {
            _=try CloudSave.restore(snapshot.replacingOccurrences(of:"\"format\":1",with:"\"format\":99"),to:updated,revision:9)
            preconditionFailure("Unsupported schema accepted")
        } catch CloudSave.Failure.invalid {}
        precondition(updated.defaults.integer(forKey:CloudSave.revisionKey)==8 && updated.load(1)?.nickname=="Lumi")
        var ledger=WalkLedger(Date())
        let today=ledger.start
        precondition(ledger.sync([50_000],through:WalkPeriod(start:today,today:today,end:today.addingTimeInterval(8))))
        precondition(ledger.buy(.gold,hero:0,owner:source.accountID))
        precondition(ledger.buy(.diamond,hero:0))
        let decoded=try JSONDecoder().decode(WalkLedger.self,from:JSONEncoder().encode(ledger))
        precondition(decoded.valid && decoded==ledger)
        var first=Profile(job:0),second=Profile(job:0),guest=Profile(job:0)
        let initial=first.coins
        precondition(first.receive(decoded,owner:source.accountID) && first.coins>initial)
        precondition(!second.receive(decoded,owner:target.accountID) && second.coins==initial)
        precondition(guest.receive(decoded) && guest.coins==initial && guest.walkBag.diamonds>0)
        precondition(first.walkBag.diamonds==0 && !first.receive(decoded,owner:source.accountID))
        CloudSave.erase(updated)
        precondition(CloudSave(updated).empty && source.load(1)?.nickname=="Lumi")
        print("PASS: isolated accounts, cloud snapshot, wallet, portrait, schema, step grants, deletion")
    }
}
