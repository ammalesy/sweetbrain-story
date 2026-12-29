import Foundation

@main struct AccountTests {
    static func sharedNames() throws {
        let id=UUID().uuidString
        let legacy=try CloudSave.open(id), other=try CloudSave.open(UUID().uuidString)
        defer {CloudSave.erase(legacy);CloudSave.erase(other)}
        var slots=[Profile?]()
        for job in 0..<3 {
            var hero=Profile(job:job)
            hero.nickname=["Old","Latest","Third"][job]
            hero.pvp=PvPRecord(wins:job)
            hero.coins+=job
            legacy.defaults.set(try JSONEncoder().encode(hero),forKey:"slot.\(job)")
            slots.append(hero)
        }
        legacy.defaults.set(1,forKey:"lastHero")
        let active=try CloudSave.open(id)
        precondition(active.sharedName=="Latest" && active.load(0)?.nickname=="Latest")
        precondition(active.loadOrCreate(3).nickname=="Latest" && active.load(3)==nil)
        precondition(other.sharedName==nil)
        let archive=try JSONSerialization.data(withJSONObject:[
            "format":1,"selected":1,"heroes":try JSONSerialization.jsonObject(with:JSONEncoder().encode(slots+[nil]))
        ])
        let imported=try CloudSave.restore(String(decoding:archive,as:UTF8.self),to:other,revision:1)
        precondition(imported.sharedName=="Latest" && imported.load(2)?.nickname=="Latest")
        for n in [13,14] {
            let oldName=String(repeating:"a",count:n)
            active.nameHeroes(oldName)
            precondition(active.sharedName=="Latest")
            let legacyArchive=String(decoding:archive,as:UTF8.self).replacingOccurrences(of:"Latest",with:oldName)
            let loaded=try CloudSave.restore(legacyArchive,to:other,revision:n)
            precondition(loaded.sharedName==oldName && loaded.load(0)?.displayName==oldName)
            let copy=try CloudSave.restore(CloudSave(loaded).encode(),to:other,revision:n+1)
            precondition(copy.sharedName==oldName && copy.load(2)?.displayName==oldName)
        }
        precondition(Saves.checkedName("123456789012345")==nil)
        let stale=active.load(0)!
        active.nameHeroes("ดาวเหนือ")
        active.write(stale)
        let reopened=try CloudSave.open(id)
        precondition(reopened.sharedName=="ดาวเหนือ" && imported.sharedName=="Latest")
        let restored=try CloudSave.restore(CloudSave(reopened).encode(),to:imported,revision:2)
        for job in 0..<3 {
            precondition(restored.realHero(job)?.nickname=="ดาวเหนือ")
            precondition(restored.realHero(job)?.pvp?.wins==job && restored.realHero(job)?.coins==slots[job]?.coins)
        }
        precondition(restored.load(3)==nil && restored.loadOrCreate(3).nickname=="ดาวเหนือ")
    }

    static func main() throws {
        let id=UUID().uuidString
        let appleOnly=AccountClosure(id:id,username:nil)
        precondition(appleOnly.matches(id) && !appleOnly.matches("Apple") && !appleOnly.matches(""))
        let named=AccountClosure(id:id,username:"player_2")
        precondition(named.matches(" Player_2 ") && !named.matches(id) && !named.matches("player"))
        try sharedNames()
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
        precondition(!snapshot.contains("photo") && snapshot.contains("eventItems") && snapshot.contains("secretPass"))
        precondition(CloudSave(other).empty)
        let restored=try CloudSave.restore(snapshot,to:target,revision:7)
        precondition(restored.load(1)?.nickname=="Lumi")
        precondition(restored.load(1)?.style?.photo==nil)
        precondition(restored.defaults.integer(forKey:CloudSave.revisionKey)==7)
        let testWallet=restored.load(1)!.walkBag,portrait=UUID()
        var local=restored.load(1)!
        local.eventItems=testWallet
        local.style?.photo=portrait
        restored.write(local)
        let updated=try CloudSave.restore(snapshot,to:restored,revision:8)
        precondition(updated.load(1)?.eventItems==testWallet && updated.load(1)?.style?.photo==portrait)
        do {
            _=try CloudSave.restore(snapshot.replacingOccurrences(of:"\"format\":2",with:"\"format\":99"),to:updated,revision:9)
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
        // Exchange counts come from distinct local ledgers. Only the six reward
        // counters travel, never the step history or balance.
        var another=WalkLedger(Date())
        let start=another.start
        precondition(another.sync([20000],through:WalkPeriod(start:start,today:start,end:start+8)))
        precondition(another.buy(.gold,hero:0,owner:source.accountID))
        precondition(first.receive(another,owner:source.accountID))
        precondition(!first.receive(decoded,owner:source.accountID))
        precondition(first.coins==initial+2*WalkPrize.gold.amount)
        precondition(another.buy(.box,hero:0,owner:source.accountID))
        precondition(first.receive(another,owner:source.accountID))
        var bag=first.walkBag
        bag.wallet.transactions=[UInt64.max-1];bag.wallet.purchased=975;bag.wallet.spent=45
        #if DEBUG
        bag.trialDiamonds=5000
        #endif
        first.eventItems=bag
        first.enterMap(10,town:false);first.secretPass=true
        first.secretVisit=SecretVisit(map:10,regularKills:1,bossSlain:false)
        first.bossFields=[10:.defeated(until:1234,previousHome:670,id:UUID())]
        source.write(first)
        source.defaults.set("en",forKey:Language.preference)
        let recipient=source.paymentToken(0)
        let suite="Astra.Guest."+UUID().uuidString
        let prefs=UserDefaults(suiteName:suite)!
        defer {prefs.removePersistentDomain(forName:suite)}
        let visitor=Saves(prefs),destination=try CloudSave.open(UUID().uuidString)
        defer {CloudSave.erase(destination)}
        precondition(!visitor.shouldResumeGuest)
        prefs.set(try JSONEncoder().encode(decoded),forKey:"test.walking")
        prefs.set("en",forKey:Language.preference)
        visitor.nameHeroes("Lumi")
        visitor.write(first);visitor.write(first);visitor.write(hero)
        precondition(Saves(prefs).shouldResumeGuest)
        prefs.set(true,forKey:Saves.guestActive)
        prefs.set("owner",forKey:Saves.guestOwner)
        let pay=visitor.paymentToken(0)
        let raw=try CloudSave(visitor).encode()
        precondition(!raw.contains("photo") && !raw.contains("trialDiamonds"))
        let moved=try CloudSave.restore(raw,to:destination,revision:1,fromGuest:visitor)
        precondition(moved.realHero(0)?.walkBag.diamonds==930 && moved.realHero(0)?.walkBag.count(.box)==1)
        precondition(moved.realHero(1)?.style?.photo==hero.style?.photo && moved.secretUnlocked)
        precondition(!moved.discardGuest() && visitor.shouldResumeGuest)
        precondition(visitor.discardGuest(movedTo:moved))
        visitor.write(first)
        let next=Saves(prefs)
        precondition(!next.shouldResumeGuest && CloudSave(next).empty && !next.secretUnlocked && next.sharedName==nil)
        precondition(next.recipient(pay)==nil && moved.recipient(pay)==0 && moved.realHero(0)?.coins==first.coins)
        precondition(prefs.string(forKey:Language.preference)=="en" && prefs.object(forKey:Saves.guestOwner)==nil)
        let retired=next.walking().ledger!
        precondition(retired.valid && retired.credits(0,owner:nil).allSatisfy{$0==0})
        precondition(retired.credits(0,owner:source.accountID)==decoded.credits(0,owner:source.accountID))
        prefs.set(true,forKey:Saves.guestActive)
        precondition(Saves(prefs).shouldResumeGuest && next.discardGuest() && !Saves(prefs).shouldResumeGuest)
        let exported=try CloudSave(source).encode()
        for key in ["photo","steps","ledger","trialDiamonds","accountGrants",source.accountID!] {
            precondition(!exported.contains(key))
        }
        let fresh=try CloudSave.restore(exported,to:other,revision:4)
        precondition(fresh.recipient(recipient)==0)
        let hero0=fresh.load(0)!
        precondition(hero0.hasVisited(10) && !hero0.hasVisited(9) && !fresh.loadOrCreate(3).hasVisited(10))
        precondition(hero0.secretVisit?.map==10 && fresh.loadOrCreate(3).hasSecretPass)
        precondition(hero0.walkBag.diamonds==930 && hero0.walkBag.count(.box)==1)
        precondition(hero0.walkBag.wallet.transactions==[UInt64.max-1])
        precondition(fresh.defaults.string(forKey:Language.preference)=="en")
        precondition(!fresh.defaults.bool(forKey:CloudSave.dirtyKey))
        let copied=CloudSave(source,importGuest:true)
        precondition(copied.valid && copied.heroes[0]?.secretPass==nil && copied.heroes[0]?.eventItems==nil)
        let old=try copied.encode().replacingOccurrences(of:"\"format\":2",with:"\"format\":1")
        let migrated=try CloudSave.restore(old,to:fresh,revision:5)
        precondition(migrated.load(0)?.walkBag.diamonds==930 && migrated.defaults.bool(forKey:CloudSave.dirtyKey))
        CloudSave.erase(updated)
        precondition(CloudSave(updated).empty && source.load(1)?.nickname=="Lumi")
        print("PASS: isolated accounts, cloud snapshot, wallet, portrait, schema, step grants, deletion")
    }
}
