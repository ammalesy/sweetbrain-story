import Foundation

struct AccountClosure {
    let id:String
    let username:String?
    var confirmation:String {username ?? id}
    func matches(_ text:String)->Bool {
        !confirmation.isEmpty && text.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()==confirmation.lowercased()
    }
}

/// All real slots in one revision. No portrait, HealthKit ledger or admin state.
struct CloudSave:Codable {
    let format:Int
    let selected:Int
    let language:String?
    // App-generated recipient IDs route unfinished StoreKit deliveries by job.
    let recipients:[UUID?]?
    let heroes:[Profile?]
    enum Failure:Error {case invalid,conflict}

    init(_ saves:Saves,importGuest:Bool=false,naming:Int?=nil,name:String?=nil) {
        format=2
        language=saves.defaults.string(forKey:Language.preference).flatMap{Language(rawValue:$0)?.rawValue}
        recipients=importGuest ? nil:(0...3).map {job in
            saves.defaults.string(forKey:"shop.recipient.\(job)").flatMap(UUID.init(uuidString:))
        }
        selected=naming ?? saves.defaults.integer(forKey:"lastHero").clamped(0,3)
        heroes=(0...3).map { slot in
            guard var p=saves.realHero(slot) ?? (naming==slot ? saves.loadOrCreate(slot):nil) else {return nil}
            if let name {p.nickname=name;if p.lessons==nil && naming==slot {p.lessons=LessonRecord()}}
            // Store the actual default cut rather than relying on the
            // server's legacy mapping of job numbers to hairstyle IDs.
            p.style=p.appearance
            p.style?.photo=nil
            if importGuest {
                // Copying a guest save must not duplicate paid or redeemed inventory.
                p.eventItems=nil;p.pets=nil;p.secretPass=nil;p.secretVisit=nil;p.secretBossFields=nil
            } else {
                if saves.secretUnlocked {p.secretPass=true}
                if p.secretPass != true {p.secretVisit=nil}
                if p.eventItems != nil && p.eventItems?.claims==nil,let owner=saves.accountID {
                    let row=p.walkBag.delivered
                    var claims=[String:[Int]]()
                    if row.contains(where:{$0>0}),let ledger=saves.walking().ledger,let source=ledger.source {
                        let local=ledger.credits(slot,owner:owner)
                        claims[source.uuidString]=zip(local,row).map{min($0,$1)}
                    }
                    p.eventItems?.claims=claims
                }
            }
            #if DEBUG
            if let ids=p.eventItems?.trialGear {
                p.bag.removeAll{ids.contains($0.id)}
                p.worn.removeAll{ids.contains($0.id)}
            }
            p.eventItems?.trialGear=nil
            p.eventItems?.trialPacks=nil
            p.eventItems?.trialDiamonds=nil
            p.testSecretPass=nil;p.debugRates=nil;p.trialForge=nil;p.deferredEquipment=nil
            #endif
            return p
        }
    }
    var empty:Bool {heroes.allSatisfy{$0==nil}}
    var valid:Bool {
        guard (format==1 || format==2),language.map({Language(rawValue:$0) != nil}) ?? true,(0..<4).contains(selected),heroes.count==4,!empty else {return false}
        if let recipients {
            let ids=recipients.compactMap{$0}
            guard recipients.count==4,Set(ids).count==ids.count else {return false}
        }
        for (slot,item) in heroes.enumerated() {
            guard let p=item else {continue}
            guard p.job==slot,p.version==4,(1...100).contains(p.level),(1...50).contains(p.stage),
                  p.style?.photo==nil,p.valid else {return false}
            if format==1 && (p.pets != nil || p.eventItems != nil || p.secretPass != nil || p.secretVisit != nil || p.secretBossFields != nil) {return false}
            if p.secretVisit != nil && p.secretPass != true {return false}
            #if DEBUG
            guard p.eventItems?.trialDiamonds==nil,p.eventItems?.trialPacks==nil,
                  p.eventItems?.trialGear==nil,p.debugRates==nil,p.testSecretPass==nil,p.trialForge==nil,p.deferredEquipment==nil else {return false}
            #endif
        }
        return true
    }
    func encode() throws ->String {
        guard valid else {throw Failure.invalid}
        let data=try JSONEncoder().encode(self)
        guard data.count<=2_500_000 else {throw Failure.invalid}
        return String(decoding:data,as:UTF8.self)
    }

    static let formatKey="account.format"
    static let revisionKey="account.revision",dirtyKey="account.pending"
    static func domain(_ id:String)->String {"com.nuizoro.sweetbrainstory.save."+id}
    static func open(_ id:String)throws->Saves {
        guard UUID(uuidString:id) != nil, let d=UserDefaults(suiteName:domain(id)) else {throw Failure.invalid}
        return Saves(d,accountID:id)
    }
    static func restore(_ raw:String,to saves:Saves,revision:Int,fromGuest:Saves?=nil)throws->Saves {
        guard let id=saves.accountID,raw.utf8.count<=2_500_000 else {throw Failure.invalid}
        let decoded=try JSONDecoder().decode(Self.self,from:Data(raw.utf8))
        guard decoded.valid else {throw Failure.invalid}
        let name=domain(id), d=saves.defaults
        var next=d.persistentDomain(forName:name) ?? [:]
        // Validate and encode every slot before replacing the account's domain in one operation.
        let sharedName=Saves.checkedName(decoded.heroes[decoded.selected]?.nickname)
            ?? decoded.heroes.compactMap{Saves.checkedName($0?.nickname)}.first ?? saves.sharedName
        next[Saves.nameKey]=sharedName
        if let language=decoded.language {next[Language.preference]=language}
        let legacy=decoded.format==1
        let upgrading=saves.defaults.integer(forKey:formatKey)<2
        var keptLocal=false
        for (slot,item) in decoded.heroes.enumerated() {
            let key="slot.\(slot)"
            let current=saves.realHero(slot)
            if let recipient=decoded.recipients?[slot] {
                let recipientKey="shop.recipient.\(slot)"
                if let old=next[recipientKey] as? String,old != recipient.uuidString {
                    // A pending purchase may still arrive on this device.
                    next["shop.local.\(old)"]=slot
                }
                next[recipientKey]=recipient.uuidString
            }
            guard var p=item else {
                if current != nil {keptLocal=true}
                continue
            }
            p.nickname=sharedName
            // A guest portrait stays on the device. It never enters the payload.
            if let photo=fromGuest?.realHero(slot)?.style?.photo {
                var look=p.appearance;look.photo=photo;p.appearance=look
            }
            if let local=current {
                if let image=local.style?.photo {
                    var look=p.appearance;look.photo=image;p.appearance=look
                }
                // Another device may have upgraded a format-1 save without the
                // wallet that is still present only on this original device.
                if legacy || (upgrading && p.eventItems==nil && local.eventItems != nil) {
                    p.eventItems=local.eventItems
                    keptLocal=true
                }
                if (legacy || upgrading) && saves.secretUnlocked && p.secretPass != true {
                    p.secretPass=true;keptLocal=true
                    if local.stage==p.stage && p.campVisit==nil {p.secretVisit=local.secretVisit}
                }
                #if DEBUG
                if let trial=local.eventItems?.trialDiamonds {
                    var bag=p.walkBag;bag.trialDiamonds=trial
                    bag.trialPacks=local.walkBag.trialPacks
                    if let ids=local.walkBag.trialGear {
                        let items=(local.bag+local.worn).filter{ids.contains($0.id)}
                        let space=Profile.bagLimit-p.bag.count
                        p.bag.append(contentsOf:items.prefix(max(0,space)))
                        bag.trialGear=ids
                    }
                    p.eventItems=bag
                }
                #endif
            }
            guard p.valid else {throw Failure.invalid}
            next["backup.\(slot)"]=next[key]
            next[key]=try JSONEncoder().encode(p)
        }
        next.removeValue(forKey:"cards.shared.v1")
        if decoded.heroes.contains(where:{$0?.secretPass==true}) {next["shop.secret.v1"]=true}
        else if !legacy && !upgrading {next.removeValue(forKey:"shop.secret.v1")}
        next[formatKey]=decoded.format
        next["lastHero"]=decoded.selected
        next[revisionKey]=revision
        next[dirtyKey]=revision==0 || keptLocal || legacy
        d.setPersistentDomain(next,forName:name)
        return Saves(d,accountID:id)
    }
    static func erase(_ saves:Saves) {
        guard let id=saves.accountID else {return}
        for i in 0...3 {
            if let photo=saves.realHero(i)?.style?.photo {try? FileManager.default.removeItem(at:Appearance.file(photo))}
        }
        saves.defaults.removePersistentDomain(forName:domain(id))
    }
}
