import Foundation

enum PetAction:Equatable {
    case inspect,open,cancel,shop,bag
    case preview(PetKind),pose(FittingRoom.Pose),turn,story
    case fight(PetKind),choose(PetKind),zone(Int),map(Int),send(PetKind,Int),collect(UUID)
}
struct PetMenu {
    var opening=false
    var preview:PetKind?
    var readingStory=false
    var trial=FittingRoom()
    var flightWarp=PetWarp(),flightFace=1.0
    var breath=PetBreath()
    mutating func tickFlight(_ dt:Double,sound:((Cue)->Void)?=nil) {
        if let cue=breath.advance(preview,dt,automatic:false) {sound?(cue)}
        guard preview?.airborne==true else {return}
        if flightWarp.advance(dt,requested:flightFace != trial.facing) {flightFace=trial.facing}
    }
    var sending:PetKind?
    var dropCards:[Int] {
        guard sending != nil,LootKind.monsterCard.base>0 else {return []}
        return Stage(map).pair
    }
    var map=1
    var receipt:PetClaim?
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
        guard b.screen == .pets,petView.receipt==nil,enlargedCard==nil else {return}
        if case .preview(let kind)=a {
            guard petView.sending==nil else {return}
            if petView.preview==nil {petView.trial=FittingRoom(started:b.clock)}
            petView.flightWarp=PetWarp();petView.flightFace=petView.trial.facing
            petView.breath=PetBreath()
            petView.preview=kind;clear();b.play(.tap);return
        }
        if petView.preview != nil {
            guard !petView.readingStory else {return}
            switch a {
            case .story:petView.readingStory=true
            case .pose(let pose):petView.trial.pose=pose;petView.trial.started=b.clock
            case .turn:petView.trial.facing *= -1
            default:return
            }
            clear();b.play(.tap);return
        }
        let clock=saves.bossClock
        petView.notice=nil
        var next=p,changed=false
        switch a {
        case .inspect,.open,.pose,.turn,.preview,.story:return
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
    private func petPreview(_ kind:PetKind) {
        let tint=kind == .dragon ? 0xffae6c:0x83e8ff
        if petView.readingStory {petStory(kind)}
        else {petTrial(kind,tint)}
        let kinds=PetKind.allCases
        for step in [-1,1] {
            let next=kinds[(kind.rawValue+step+kinds.count)%kinds.count]
            orb(.pet(.preview(next)),step<0 ? "chevron.left":"chevron.right",mid+Double(step)*390,288,55,tint)
        }
    }
    private func petStory(_ kind:PetKind) {
        let accent=kind.rare ? 0xffc479:0x94e9ff
        let portrait=mid-199,copy=mid+140
        frame(tr("pet.story"),tr(kind.key))
        box(mid,288,882,346,22,0x263e63,0x10152f,0x516c95)
        let t=p.reduced ? 0:b.clock
        light("haze",kind == .dragon ? 0xff764b:0x54c7ff,portrait,300,310,0.40)
        let height:Double
        switch kind {
        case .husky:height=186
        case .siamese:height=194
        case .hawk:height=132
        case .dragon:height=171
        case .wagyu:height=159
        }
        let floor=kind == .hawk ? 234.0:kind == .dragon ? 219.0:201.0
        light("haze",0x070f26,portrait,199,266,0.84,0,0.22,false,false)
        light("ring",accent,portrait,199,256,0.64,0,0.15)
        drawPet(kind,portrait+(kind == .wagyu ? 17:0),floor,height,1,t)
        for pet in PetKind.allCases {
            let x=portrait+Double(pet.rawValue-2)*22
            if pet==kind {symbol("pawprint.fill",x,151,17,gold)}
            else {box(x,151,6,6,3,0x8194b9,0x65789e)}
        }
        label(tr(kind.key+".title"),copy,403,27,gold,true,393)
        for sign in [-1.0,1.0] {fill(copy+sign*86,369,136,1,accent,0.58)}
        symbol("book.fill",copy,369,22,accent)
        let lines=tr(kind.key+".story").split(separator:"|")
        for (i,line) in lines.enumerated() {
            let y=259+35*(Double(lines.count-1)/2-Double(i))
            label(String(line),copy,y,21,white,false,404)
        }
        pill(.resume,tr("pet.backPreview"),mid,78,229,true,true,45)
    }
    private func petTrial(_ kind:PetKind,_ tint:Int) {
        // A transient copy also previews the right stride when switching to/from the dragon.
        var model=p
        model.kennel.active=kind
        let trial=petView.trial,dir=trial.facing,wings=model.looks.wearing[1]
        let t=p.reduced ? 0:b.clock
        var motion=trial.motion(b.clock,model:model)
        motion.idleTime=t
        let scale:Double=kind == .dragon ? 1.22:kind == .hawk ? 1.48:trial.pose == .strike ? 1.65:2.12
        let gap=kind.followDistance(wings)*scale
        let x=mid+dir*gap*0.46,y=kind.airborne ? 139.0:164.0
        frame(tr("pet.preview"),tr(kind.key))
        let storyX=mid+296
        box(storyX,518,147,45,16,0x516791,0x24365d,0xe5cb91)
        symbol("book.fill",storyX-45,518,24,gold)
        label(tr("pet.story"),storyX+16,519,21,gold,false,92)
        button(.pet(.story),storyX,518,147,49)
        box(mid,288,882,346,22,0x253c61,0x10152f,0x516c95)
        light("haze",tint,mid-dir*gap*0.45,302,357,0.28)
        light("haze",model.hero.hue,x,255,338,0.30)
        light("haze",0x070f26,mid,y,516,0.82,0,0.20,false,false)
        light("ring",tint,mid,y,478,0.65,0,0.13)
        let petFace=kind.airborne ? petView.flightFace:dir
        let petX=mid-petFace*gap*0.54
        let petY=y+flightHeight(kind,motion.airborne,kind.trailingDistance,wings)*scale
        petWarpLight(kind,petX,petY,t,petView.flightWarp.light,scale:scale)
        drawPet(kind,petX,petY,kind.fieldHeight*scale,petFace,t,gait:motion.gait,opacity:petView.flightWarp.opacity,breath:petView.breath.pose)
        if kind == .wagyu {wagyuTarget(petX,petY,kind.fieldHeight*scale)}
        if kind == .dragon && petView.flightWarp.opacity>0.15 {dragonTarget(petX,petY,kind.fieldHeight*scale)}
        previewAvatar(model,x,y,HeroPose.height*scale,dir,motion)
        for (i,pose) in FittingRoom.Pose.allCases.enumerated() {
            let key:String
            switch pose {case .idle:key="pet.idle";case .run:key="pet.run";case .strike:key="pet.strike"}
            pill(.pet(.pose(pose)),tr(key),mid-239+Double(i)*159,78,145,trial.pose==pose,true,45)
        }
        pill(.pet(.turn),tr("pet.turn"),mid+238,78,145,false,true,45)
    }
    func petOdds(_ y:Double) {
        for kind in PetKind.allCases {
            let x=mid+(Double(kind.rawValue)-2)*115,rare=kind.rare
            box(x,y,109,86,13,rare ? 0x713942:0x354f77,rare ? 0x402039:0x192945,rare ? gold:0x6083a8)
            drawPet(kind,x,y+2,36,1,0)
            label(tr(kind.key),x,y-7,15,white,true,104)
            label(kind.oddsLabel,x,y-28,18,rare ? gold:0x92efff,true,104)
        }
        label(tr("pet.odds",PetCollection.duplicateRefund.formatted()),mid,y-64,17,pale,false,574)
    }
    func petMenu() {
        if let id=enlargedCard {fullCard(id);return}
        if let kind=petView.preview {petPreview(kind);return}
        if let receipt=petView.receipt {petReceipt(receipt);return}
        if let kind=petView.sending {petMap(kind);return}
        frame(tr("pet.title"),tr("pet.help"))
        let pets=p.kennel
        for kind in PetKind.allCases {
            let x=mid+(Double(kind.rawValue)-2)*179
            let owned=pets.owns(kind),chosen=pets.active==kind,rare=kind.rare
            let stars=pets.stars(kind),edge=chosen ? 0xffdf86:rare ? 0xea9275:0x5b779f
            let accent=rare ? 0xffbea0:0x9fefff
            box(x,284,171,357,19,rare ? 0x67364b:chosen ? 0x335a74:0x2c416c,0x111831,edge)
            label(tr(kind.key),x,438,19,rare ? gold:white,true,157)
            light("haze",rare ? 0xff8048:0x60cdff,x,365,156,owned ? 0.48:0.24)
            light("ring",edge,x,319,121,0.78,0,0.18)
            drawPet(kind,x,318,76,1,b.clock+Double(kind.rawValue)*0.67,opacity:owned ? 1:0.64)
            if kind == .wagyu {
                // The card shares its upper left corner with the preview button.
                let height=76*WagyuRig.riddenHeight
                button(.petBreath(kind),x,318+height/2,74,height)
            }
            if kind == .dragon {button(.petBreath(kind),x,356,74,76)}
            orb(.pet(.preview(kind)),"eye.fill",x-61,400,35,accent)
            if !owned {symbol("lock.fill",x+63,401,21,pale)}
            else if chosen {symbol("checkmark.circle.fill",x+63,400,24,gold)}
            petStars(stars,x,rare ? 306:300)
            label("ALL AP +\(pets.allAP(kind))",x,rare ? 287:275,17,accent,true,157)
            if kind == .wagyu {
                label("ATK +\(pets.wagyuPower)  DEF +\(pets.wagyuPower)",x,268,15,accent,true,159)
            } else if kind == .dragon {
                label(tr("pet.move",pets.dragonMovePercent),x,268,16,accent,true,157)
            }
            if owned {
                pill(.pet(.fight(kind)),tr(chosen ? "pet.rest":"pet.fight"),x,235,151,!chosen,true,41)
                let statusY:Double=kind == .wagyu ? 175:185
                if kind == .wagyu {
                    label(tr("pet.wagyuAdventure"),x,195,16,gold,true,157)
                }
                if let trip=pets.trip(kind) {
                    let ready=petReady(trip)
                    let map=String(format:"%02d",trip.map)
                    label(tr("pet.location",map)+"  •  "+(ready ? tr("pet.ready"):petTime(trip)),x,statusY,15,ready ? gold:pale,false,157)
                    pill(.pet(.collect(trip.id)),tr(ready ? "pet.claim":"pet.away"),x,141,151,ready,ready,41)
                    if ready {alertDot(x+69,158)}
                } else {
                    label(tr("pet.duration"),x,statusY,15,pale,false,157)
                    pill(.pet(.choose(kind)),tr("pet.send"),x,141,151,false,true,41)
                }
            } else {
                if kind == .wagyu {
                    label(tr("pet.onAdventure"),x,234,15,pale,false,157)
                    label(tr("pet.wagyuAdventure"),x,214,16,gold,true,157)
                } else {
                    symbol("pawprint.fill",x,224,27,edge)
                }
                label(tr("pet.missing"),x,181,17,pale,false,157)
                label((rare ? "RARE   ":"")+kind.oddsLabel,x,145,18,rare ? gold:accent)
            }
        }
        let boxes=pets.boxes
        // Align the button with the right edge of the last pet, even without a notice.
        let actionX=mid+315.5
        send(.art("petChest"),actionX-162,72,52,52)
        if let notice=petView.notice {
            label(notice,mid-160,72,17,gold,false,510)
        }
        pill(.pet(boxes>0 ? .bag:.shop),boxes>0 ? tr("pet.bag",boxes.formatted()):tr("pet.buy"),actionX,72,256,true,true,45)
    }
    private func petDrops(_ plan:[PetHunt],_ r:Double) {
        // Use the same live tables as PetLoot.hunt, excluding unavailable rolls.
        var icons=[Ink]()
        if plan.contains(where:{$0.foe.goldReward>0}) {icons.append(.walkIcon(4))}
        if LootKind.stoneOne.base>0 {icons.append(.jewel(0))}
        if LootKind.optionStone.base>0 {
            for i in 1...4 {icons.append(.jewel(i))}
        }
        let cards=petView.dropCards
        let left=cards.isEmpty ? r:r-70
        label(tr("pet.drops"),left,224,17,pale,false,250)
        for (i,icon) in icons.enumerated() {
            let x=left+(Double(i)-Double(icons.count-1)*0.5)*43
            let y=158.0
            box(x,y,40,40,9,0x304b71,0x111a36,0x516c95)
            send(icon,x,y,36,36)
        }
        guard !cards.isEmpty else {return}
        fill(r+65,172,1,124,0x6b89ae,0.5)
        label(tr("pet.cards"),r+139,224,17,gold,false,132)
        for (i,id) in cards.enumerated() {
            let x=r+105+Double(i)*68
            let region=MonsterCard(id:id).region
            send(.cardFrame(region),x,158,60,84)
            cardPortrait(id,x,166,51)
            symbol("plus.magnifyingglass",x,131,18,gold)
            button(.viewCard(id),x,158,66,98)
        }
    }
    private func petMap(_ kind:PetKind) {
        let n=petView.map,stage=Stage(n),pets=p.kennel
        let bonus=kind == .wagyu ? "  •  "+tr("pet.wagyuAdventure"):""
        frame(tr("pet.adventure"),tr(kind.key)+"  •  "+tr("pet.duration")+bonus)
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
        fill(r,340,390,1,0x6b89ae,0.5)
        fill(r,309,1,44,0x6b89ae,0.5)
        for (i,row) in plan.enumerated() {
            let cx=r-105+Double(i)*210,f=row.foe
            label(f.info.name+"  Lv. \(f.level)",cx,321,18,white,true,193)
            let time=row.seconds.isFinite ? tr("pet.kill",String(format:"%.2f",row.seconds)):tr("pet.miss")
            label(time+"  •  ≤"+row.kills.formatted(),cx,296,16,0x9deff9,false,193)
        }
        let busy=pets.trips.contains{$0.map==n}
        let ready=saves.bossClock.estimate != nil
        let state=n>p.highest ? "pet.locked":busy ? "pet.taken":!ready ? "pet.sync":kills==0 ? "pet.miss":nil
        let misses=PetHunt.missRange(kills)
        let low=kills-misses.upperBound,high=kills-misses.lowerBound
        let estimate=low==high ? tr("pet.total",low.formatted()):tr("pet.estimate",low.formatted(),high.formatted())
        label(petView.notice ?? state.map{tr($0)} ?? estimate,r,264,19,gold,true,410)
        fill(r,245,390,1,0x6b89ae,0.5)
        petDrops(plan,r)
        pill(.pet(.cancel),tr("walk.cancel"),mid-225,68,327,false,true,42)
        pill(.pet(.send(kind,n)),tr("pet.go"),r,68,337,true,state==nil,42)
    }
    private func petReceipt(_ receipt:PetClaim) {
        let trip=receipt.trip
        var summary=[tr(trip.kind.key),tr("pet.location",String(trip.map)),tr("pet.total",trip.kills.formatted())]
        if let missed=trip.missed {summary.append(tr("pet.missed",missed.formatted()))}
        frame(tr("daily.result"),summary.joined(separator:"  •  "))
        let loot=trip.loot,x=mid-291
        light("haze",0xa659ff,x,300,261,0.4)
        light("ring",gold,x,207,181,0.8,0,0.21)
        drawPet(trip.kind,x,207,148,1,b.clock)
        label("+\(loot.gold.formatted()) G",x,162,24,gold,true,280)
        label(tr("hunt.title"),mid+140,452,19,gold,true,459)
        for (i,item) in receipt.progress.enumerated() {
            let hunt=item.hunt,cx=mid+140+(Double(i)-Double(receipt.progress.count-1)/2)*286
            let bonus=item.prizes.reduce(0){$0+$1.bonus}
            let prize=item.prizes.contains(.card) ? " +"+tr("hunt.card"):bonus>0 ? "  ATK +\(bonus)%":""
            box(cx,401,276,57,12,0x264765,0x132238,0x5b8cab)
            cardPortrait(hunt.species,cx-106,401,44)
            label(Species.all[hunt.species].name,cx+22,412,17,white,true,206)
            label("+\(hunt.kills.formatted())"+prize,cx+22,389,16,prize.isEmpty ? 0x9deff9:gold,false,206)
        }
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
        let step=rows.count>10 ? 35.0:46.0
        for (i,row) in rows.enumerated() {
            let cx=mid+Double(i%2)*286-3,cy=340-Double(i/2)*step
            box(cx,cy,276,step-4,12,0x263a61,0x101931,0x476189)
            send(row.0,cx-109,cy,step-7,step-7)
            label(row.1,cx+19,cy,17,white,false,215)
        }
        if loot.potions.contains(where:{$0>0}) && p.kennel.sparePotions != nil {
            label(tr("pet.spare"),x,122,15,pale,false,284)
        }
        pill(.resume,tr("walk.done"),mid,76,263,true,true,44)
    }
    func petOpeningResult(_ run:BagRun) {
        let kinds=PetKind.allCases.filter{run.hatched[$0] != nil}
        box(mid,305,884,464,27,0x3b4378,0x13182f,0xffd782)
        label(tr("daily.result"),mid,493,28,gold,true)
        label(tr("batch.done",run.used.formatted(),p.kennel.boxes.formatted()),mid,450,18,pale)
        let spacing=min(211,848/Double(max(1,kinds.count)))
        for (i,k) in kinds.enumerated() {
            let x=mid+(Double(i)-Double(kinds.count-1)/2)*spacing
            light("haze",k.rare ? 0xff9152:0x8ceaff,x,344,166,0.58)
            let h=min(125,spacing*0.61)
            drawPet(k,x,336-h/2,h,1,b.clock)
            label(tr(k.key)+"  ×\(run.hatched[k]!)",x,253,20,white,true,spacing-10)
            petStars(p.kennel.stars(k),x,219)
            let before=run.before.kennel
            let extra=max(0,before[k]+run.hatched[k]!-7)
            let note=extra>0 ? tr("pet.refund",(PetCollection.duplicateRefund*extra).formatted()):before.owns(k) ? "+\(p.kennel.stars(k)-before.stars(k)) ★":"NEW"
            label(note,x,184,18,gold,true,spacing-10)
        }
        pill(.activity(.cancel),tr("walk.done"),mid,123,258,true,true,48)
    }
}
