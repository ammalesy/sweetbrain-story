import Foundation

/// Gameplay only. Wallet, step ledger, portraits, purchase IDs and debug slots stay local.
struct CloudSave:Codable {
    let format:Int
    let selected:Int
    let heroes:[Profile?]
    enum Failure:Error {case invalid,conflict}

    init(_ saves:Saves) {
        format=1
        selected=saves.defaults.integer(forKey:"lastHero").clamped(0,3)
        heroes=(0...3).map { slot in
            guard var p=saves.realHero(slot) else {return nil}
            p.style?.photo=nil
            p.eventItems=nil
            p.secretPass=nil
            p.secretVisit=nil
            #if DEBUG
            p.testSecretPass=nil;p.debugRates=nil;p.trialForge=nil;p.deferredEquipment=nil
            #endif
            return p
        }
    }
    var empty:Bool {heroes.allSatisfy{$0==nil}}
    var valid:Bool {
        guard format==1,(0..<4).contains(selected),heroes.count==4,!empty else {return false}
        for (slot,item) in heroes.enumerated() {
            guard let p=item else {continue}
            guard p.job==slot,p.version==4,(1...100).contains(p.level),(1...50).contains(p.stage),
                  p.eventItems==nil,p.style?.photo==nil,p.secretPass==nil,p.valid else {return false}
            #if DEBUG
            guard p.debugRates==nil,p.testSecretPass==nil,p.trialForge==nil,p.deferredEquipment==nil else {return false}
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

    static let revisionKey="account.revision",dirtyKey="account.pending"
    static func domain(_ id:String)->String {"com.nuizoro.sweetbrainstory.save."+id}
    static func open(_ id:String)throws->Saves {
        guard UUID(uuidString:id) != nil, let d=UserDefaults(suiteName:domain(id)) else {throw Failure.invalid}
        return Saves(d,accountID:id)
    }
    static func restore(_ raw:String,to saves:Saves,revision:Int)throws->Saves {
        guard let id=saves.accountID,raw.utf8.count<=2_500_000 else {throw Failure.invalid}
        let decoded=try JSONDecoder().decode(Self.self,from:Data(raw.utf8))
        guard decoded.valid else {throw Failure.invalid}
        let name=domain(id), d=saves.defaults
        var next=d.persistentDomain(forName:name) ?? [:]
        // Validate and encode every slot before replacing the account's domain in one operation.
        let sharedName=Saves.checkedName(decoded.heroes[decoded.selected]?.nickname)
            ?? decoded.heroes.compactMap{Saves.checkedName($0?.nickname)}.first ?? saves.sharedName
        next[Saves.nameKey]=sharedName
        var keptLocal=false
        for (slot,item) in decoded.heroes.enumerated() {
            let key="slot.\(slot)"
            let current=saves.realHero(slot)
            guard var p=item else {
                if current != nil {keptLocal=true}
                continue
            }
            p.nickname=sharedName
            if let local=current {
                if let image=local.style?.photo {
                    var look=p.appearance;look.photo=image;p.appearance=look
                }
                p.eventItems=local.eventItems
                p.secretPass=local.secretPass
            }
            guard p.valid else {throw Failure.invalid}
            next["backup.\(slot)"]=next[key]
            next[key]=try JSONEncoder().encode(p)
        }
        next.removeValue(forKey:"cards.shared.v1")
        next["lastHero"]=decoded.selected
        next[revisionKey]=revision
        next[dirtyKey]=revision==0 || keptLocal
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
