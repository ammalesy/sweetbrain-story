import Foundation

enum PetAction:Equatable {
    case inspect,open,cancel,shop,bag
    case fight(PetKind),choose(PetKind),zone(Int),map(Int),send(PetKind,Int),collect(UUID)
}
struct PetMenu {
    var opening=false
    var sending:PetKind?
    var map=1
    var receipt:PetTrip?
    var notice:String?
}

extension Game {
    private func petReady(_ t:PetTrip)->Bool {
        t.ready(saves.bossClock,job:p.job,practice:saves.isPractice(p.job))
    }
    var petsDue:Bool {p.pets?.trips.contains(where:petReady) ?? false}
    func petAction(_ a:PetAction) {
        if a == .inspect {
            guard b.screen == .bag,consumables,bagUse==nil,p.kennel.boxes>0 else {return}
            petView.opening=true;bagQuantity=1;clear();return
        }
        guard b.screen == .pets,petView.receipt==nil else {return}
        let clock=saves.bossClock
        petView.notice=nil
        var next=p,changed=false
        switch a {
        case .inspect,.open:return
        case .cancel:petView.sending=nil
        case .bag:
            guard p.kennel.boxes>0 else {return}
            b.screen = .bag;consumables=true;itemPage=0;walking.resetPanel()
        case .shop:
            b.screen = .shop;shopReturn = .pets;shopFromBag=false;ordering=nil;shopNotice=""
            gemMenu=DiamondMenu(page:.items,order:.item(.petBox))
        case .fight(let kind):
            guard petView.sending==nil,p.kennel.owns(kind) else {return}
            next.kennel.toggle(kind);changed=true
        case .choose(let kind):
            guard p.kennel.owns(kind),p.kennel.trip(kind)==nil else {return}
            petView.sending=kind
            petView.map=(1...p.highest).reversed().first{n in !p.kennel.trips.contains{$0.map==n}} ?? p.highest
            clock.refresh()
        case .zone(let i):
            guard petView.sending != nil,(0...4).contains(i) else {return}
            petView.map=i*10+1
        case .map(let n):
            guard petView.sending != nil,(1...50).contains(n) else {return}
            petView.map=n
        case .send(let kind,let n):
            guard petView.sending==kind,petView.map==n else {return}
            if next.dispatchPet(kind,map:n,server:clock,pass:b.warpAllowed()) {
                petView.sending=nil;changed=true
            } else {petView.notice=tr("pet.cannot");clock.refresh()}
        case .collect(let id):
            guard let trip=p.kennel.trips.first(where:{$0.id==id}),petReady(trip) else {return}
            if let receipt=next.claimPet(id,server:clock,practice:saves.isPractice(p.job)) {
                petView.receipt=receipt;changed=true
            } else {petView.notice=tr("pet.full")}
        }
        if changed {
            guard next.valid,saves.load(p.job)?.pets==p.pets else {
                petView.receipt=nil;petView.notice=tr("gems.failed");clear();return
            }
            saves.write(next)
            if next.activePet != p.activePet {petTrail=PetTrail()}
            b.p=next
        }
        clear();b.play(petView.receipt==nil ? .tap:.win)
    }
    private func petTime(_ t:PetTrip)->String {
        let clock=saves.bossClock
        guard let end=t.deadline(clock,job:p.job,practice:saves.isPractice(p.job)),
              let now=clock.estimate,now<end else {return tr("pet.sync")}
        let n=Int(min(PetTrip.duration,ceil(end-now)))
        return String(format:"%02d:%02d:%02d",n/3600,n/60%60,n%60)
    }
    private func petStars(_ count:Int,_ x:Double,_ y:Double) {
        for i in 0..<6 {
            let px=x+(Double(i)-2.5)*21
            symbol("star.fill",px,y,17,i<count ? 0xffcd54:0x596483)
        }
    }
    func petMenu() {
        if let trip=petView.receipt {petReceipt(trip);return}
        if let kind=petView.sending {petMap(kind);return}
        frame(tr("pet.title"),tr("pet.help"))
        let pets=p.kennel
        for kind in PetKind.allCases {
            let x=mid+(Double(kind.rawValue)-1.5)*224
            let owned=pets.owns(kind),chosen=pets.active==kind,rare=kind == .dragon
            let stars=pets.stars(kind),edge=chosen ? 0xffdf86:rare ? 0xea9275:0x5b779f
            let accent=rare ? 0xffbea0:0x9fefff
            box(x,290,213,345,19,rare ? 0x67364b:chosen ? 0x335a74:0x2c416c,0x111831,edge)
            label(tr(kind.key),x,438,20,rare ? gold:white,true,193)
            light("haze",rare ? 0xff8048:0x60cdff,x,365,156,owned ? 0.48:0.24)
            light("ring",edge,x,319,121,0.78,0,0.18)
            drawPet(kind,x,318,87,1,b.clock+Double(kind.rawValue)*0.67,opacity:owned ? 1:0.64)
            if !owned {symbol("lock.fill",x+77,401,21,pale)}
            else if chosen {symbol("checkmark.circle.fill",x+77,400,24,gold)}
            petStars(stars,x,rare ? 306:300)
            label("ALL AP +\(5+stars)",x,rare ? 287:275,17,accent,true,191)
            if rare {
                label(tr("pet.move",pets.dragonMovePercent),x,268,16,accent,true,193)
            }
            if owned {
                pill(.pet(.fight(kind)),tr(chosen ? "pet.rest":"pet.fight"),x,235,178,!chosen,true,41)
                if let trip=pets.trip(kind) {
                    let ready=petReady(trip)
                    let map=String(format:"%02d",trip.map)
                    label(tr("pet.location",map)+"  •  "+(ready ? tr("pet.ready"):petTime(trip)),x,192,15,ready ? gold:pale,false,191)
                    pill(.pet(.collect(trip.id)),tr(ready ? "pet.claim":"pet.away"),x,154,178,ready,ready,41)
                    if ready {alertDot(x+80,171)}
                } else {
                    label(tr("pet.duration"),x,192,15,pale,false,194)
                    pill(.pet(.choose(kind)),tr("pet.send"),x,154,178,false,true,41)
                }
            } else {
                symbol("pawprint.fill",x,225,27,edge)
                label(tr("pet.missing"),x,190,17,pale,false,186)
                label(rare ? "RARE   5%":"≈31.67%",x,154,18,rare ? gold:accent)
            }
        }
        let boxes=pets.boxes
        send(.art("petChest"),mid-404,81,60,60)
        label(petView.notice ?? tr("pet.duplicates"),mid-112,80,17,petView.notice==nil ? pale:gold,false,510)
        pill(.pet(boxes>0 ? .bag:.shop),boxes>0 ? tr("pet.bag",boxes.formatted()):tr("pet.buy"),mid+306,79,256,true,true,45)
    }
    private func petMap(_ kind:PetKind) {
        let n=petView.map,stage=Stage(n),pets=p.kennel
        frame(tr("pet.adventure"),tr(kind.key)+"    •    "+tr("pet.duration"))
        let x=mid-228,r=mid+220
        for i in 0..<5 {
            let px=mid+Double(i-2)*177
            let title=language == .th ? Stage.chapters[i]:["Thailand","Thailand 2126","Japan","Japan 2126","Sky Citadel"][i]
            pill(.pet(.zone(i)),title,px,434,166,i==stage.zone,true,45)
        }
        for i in 0..<10 {
            let id=stage.zone*10+i+1,cx=x+(i%2==0 ? -109.0:109.0),cy=358-Double(i/2)*59
            let busy=pets.trips.first{$0.map==id},selected=id==n
            box(cx,cy,210,52,12,selected ? 0x437d94:0x2b4065,0x101932,selected ? gold:0x47638c)
            label(String(format:"%02d",id),cx-80,cy,18,gold)
            let title=language == .th ? Stage(id).name:Stage(id).area
            label(title,cx+5,cy,16,id>p.highest ? 0x7182a4:white,false,133)
            if busy != nil {symbol("pawprint.fill",cx+87,cy,20,0x94ebff)}
            else if id>p.highest {symbol("lock.fill",cx+87,cy,17,pale)}
            button(.pet(.map(id)),cx,cy,210,52)
        }
        box(r,239,436,291,17,0x293e63,0x0c1630,0x52729e)
        let plan=PetHunt.plan(p,stage)
        let kills=plan.reduce(0){$0+$1.kills}
        label(tr("pet.location",String(format:"%02d",n))+"    •    "+(language == .th ? stage.name:stage.area),r,359,20,gold,true,410)
        for (i,row) in plan.enumerated() {
            let y=304-Double(i)*74,f=row.foe
            cardPortrait(f.species,r-161,y,59)
            label(f.info.name+"  Lv. \(f.level)",r+31,y+14,19,white,true,294)
            let time=row.seconds.isFinite ? tr("pet.kill",String(format:"%.2f",row.seconds)):tr("pet.miss")
            label(time+"  •  ×"+row.kills.formatted(),r+31,y-13,17,0x9deff9,false,300)
        }
        let busy=pets.trips.contains{$0.map==n}
        let ready=saves.bossClock.estimate != nil
        let state=n>p.highest ? "pet.locked":busy ? "pet.taken":!ready ? "pet.sync":kills==0 ? "pet.miss":nil
        label(petView.notice ?? state.map{tr($0)} ?? tr("pet.total",kills.formatted()),r,167,19,gold,true,410)
        label(tr("pet.rules"),r,125,15,pale,false,410)
        pill(.pet(.cancel),tr("walk.cancel"),mid-225,68,327,false,true,42)
        pill(.pet(.send(kind,n)),tr("pet.go"),r,68,337,true,state==nil,42)
    }
    private func petReceipt(_ trip:PetTrip) {
        frame(tr("daily.result"),tr(trip.kind.key)+"   •   "+tr("pet.location",String(trip.map))+"   •   "+tr("pet.total",trip.kills.formatted()))
        let loot=trip.loot,x=mid-291
        light("haze",0xa659ff,x,300,261,0.4)
        light("ring",gold,x,207,181,0.8,0,0.21)
        drawPet(trip.kind,x,207,148,1,b.clock)
        label("+\(loot.gold.formatted()) G",x,162,24,gold,true,280)
        var rows=[(Ink,String)]()
        if loot.ore>0 {rows.append((.jewel(0),tr("forge.ore")+" ×\(loot.ore)"))}
        for i in 0..<4 {
            let n=loot.options.filter{Affix(key:$0.key).stat==i}.values.reduce(0,+)
            if n>0 {rows.append((.jewel(i+1),Profile.perks[i]+" ×\(n)"))}
        }
        for i in loot.potions.indices where loot.potions[i]>0 {
            rows.append((.art("potion\(i)"),potionName(i)+" ×\(loot.potions[i])"))
        }
        for id in loot.cards.keys.sorted() {rows.append((.art("portrait\(id)"),Species.all[id].name+" ×\(loot.cards[id]!)"))}
        for (i,row) in rows.enumerated() {
            let cx=mid+Double(i%2)*286-3,cy=434-Double(i/2)*49
            box(cx,cy,276,45,12,0x263a61,0x101931,0x476189)
            send(row.0,cx-109,cy,41,41)
            label(row.1,cx+19,cy,17,white,false,215)
        }
        if p.kennel.sparePotions != nil {label(tr("pet.spare"),x,122,15,pale,false,284)}
        pill(.resume,tr("walk.done"),mid,76,263,true,true,44)
    }
    func petOpeningResult(_ run:BagRun) {
        let kinds=PetKind.allCases.filter{run.hatched[$0] != nil}
        box(mid,305,884,464,27,0x3b4378,0x13182f,0xffd782)
        label(tr("daily.result"),mid,493,28,gold,true)
        label(tr("batch.done",run.used.formatted(),p.kennel.boxes.formatted()),mid,450,18,pale)
        for (i,k) in kinds.enumerated() {
            let x=mid+(Double(i)-Double(kinds.count-1)/2)*211
            light("haze",k == .dragon ? 0xff9152:0x8ceaff,x,344,166,0.58)
            drawPet(k,x,274,125,1,b.clock)
            label(tr(k.key)+"  ×\(run.hatched[k]!)",x,253,20,white,true,201)
            petStars(p.kennel.stars(k),x,219)
            let before=run.before.kennel
            let extra=max(0,before.counts[k.rawValue]+run.hatched[k]!-7)
            let note=extra>0 ? tr("pet.refund",(1000*extra).formatted()):before.owns(k) ? "+\(p.kennel.stars(k)-before.stars(k)) ★":"NEW"
            label(note,x,184,18,gold,true,199)
        }
        pill(.activity(.cancel),tr("walk.done"),mid,123,258,true,true,48)
    }
}
