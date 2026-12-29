import Foundation

enum SmithAction:Equatable {
    case protect(UUID,Bool),tool(ForgeTool),chooseSocket(Int)
    case combine,color(Int),removeStone(Int),mix,again
    case open(UUID),back,pick(Int),page(Int),target(UUID),socket,repair,toggle(UUID)
    case review,accept,strike,done,sell(UUID),dismantle(UUID),confirmDismantle
}
extension Gear {
    var starLabels:[String] {
        [upgrade?.star10.map{"★ +10   "+$0.caption},upgrade?.star20.map{"★ +20   "+$0.caption}].compactMap{$0}
    }
    var rankSuffix:String {plus>0 ? "   +\(plus)":""}
}
enum SmithPage {case combine,targets,forge,options,repair,review,sale,dismantle}
struct Workshop {
    static let chargeTime=0.78
    static let readyTime=chargeTime+0.26
    var mode:SmithPage
    var target:UUID?
    var tool:ForgeTool?,selectedSocket:Int?
    var fromTargetList=false
    var option:Affix?
    var donors=Set<UUID>(),page=0
    var snapshot:Gear?
    var result:SmithResult?
    var receipt:DismantleReceipt?
    var mixStat=0,materials=[Int]()
    var mixed:Affix?
    var pendingSound:EventSound?
    var started=0.0
    func choices(_ p:Profile)->[Gear] {
        (p.worn+p.bag).filter {gear in
            if let tool {return tool.fits(gear)}
            return option==nil || gear.canInfuse
        }
    }
}
extension SmithOutcome {
    var color:Int {[0xffdc70,0x97cfff,0xff5b72,0x71ffbc,0xc29aff,0x8deeff,0xffdc70][rawValue]}
}
extension Game {
    func smith(_ command:SmithAction) {
        guard b.screen == .bag,sale==nil,!dressing else {return}
        if workshop==nil {
            switch command {
            case .protect(let id,let protect):
                guard detailOpen,!consumables,let item=p.item(id),item.isProtected != protect else {return}
                if let slot=chosenSlot {
                    guard let k=p.worn.firstIndex(where:{$0.slot==slot && $0.id==id}) else {return}
                    b.p.worn[k].protected=protect ? true:nil
                } else {
                    guard p.bag.indices.contains(index),p.bag[index].id==id else {return}
                    b.p.bag[index].protected=protect ? true:nil
                }
                saves.write(p);saves.prioritySave?()
            case .tool(let tool):
                guard consumables,!detailOpen,p.stones[tool]>0 else {return}
                workshop=Workshop(mode:.targets,tool:tool)
            case .combine:
                guard consumables,!detailOpen else {return}
                var w=Workshop(mode:.combine)
                w.mixStat=(0..<4).first{stat in
                    p.stones.counts[stat*15..<(stat+1)*15].reduce(0,+)>=3
                } ?? (p.stones.counts.firstIndex(where:{$0>0}) ?? 0)/15
                workshop=w
            case .page(let n):
                guard consumables,!detailOpen else {return}
                itemPage=n.clamped(0,bagLastPage)
            case .pick(let key):
                guard consumables,!detailOpen else {return}
                if key == -1 {
                    guard p.stones.stones>0 else {return}
                    workshop=Workshop(mode:.targets)
                }
                else {
                    guard p.stones.count(key)>0 else {return}
                    workshop=Workshop(mode:.targets,option:Affix(key:key))
                }
            case .dismantle(let id):
                guard detailOpen,!consumables,chosenSlot==nil,p.bag.indices.contains(index) else {return}
                let item=p.bag[index]
                guard !item.isProtected,item.id==id,item.plus>0,item.validUpgrade else {return}
                workshop=Workshop(mode:.dismantle,target:id,snapshot:item)
            case .open(let id),.sell(let id):
                guard detailOpen,let gear=p.item(id) else {return}
                if case .sell=command {
                    guard !gear.isProtected,chosenSlot==nil,p.bag.indices.contains(index),p.bag[index]==gear else {return}
                    workshop=Workshop(mode:.sale,target:id,snapshot:gear)
                } else {workshop=Workshop(mode:.forge,target:id)}
            default:return
            }
            clear();b.play(.tap);return
        }
        guard var w=workshop else {return}
        defer {clear()}
        if w.mode == .combine {
            guard consumables,!detailOpen else {return}
            if command == .back {workshop=nil;return}
            if w.mixed != nil {
                guard command == .again else {return}
                w.mixed=nil
            } else {
                switch command {
                case .color(let stat):
                    guard (0..<4).contains(stat),stat != w.mixStat else {return}
                    w.mixStat=stat;w.materials=[]
                case .pick(let key):
                    guard key/15==w.mixStat,p.stones.afterSelecting(w.materials+[key]) != nil else {return}
                    w.materials.append(key)
                case .removeStone(let i):
                    guard w.materials.indices.contains(i) else {return}
                    w.materials.remove(at:i)
                case .mix:
                    guard let result=b.p.stones.combine(w.materials) else {return}
                    w.mixed=result;w.materials=[]
                    saves.write(p)
                    b.play(.event(.fusionSuccess))
                default:return
                }
            }
            workshop=w
            if command != .mix {b.play(.tap)}
            return
        }
        if w.mode == .dismantle {
            if command == .back || (command == .done && w.receipt != nil) {
                workshop=nil
                return
            }
            guard command == .confirmDismantle,w.receipt==nil,let item=w.snapshot,
                  detailOpen,chosenSlot==nil,!consumables,p.bag.indices.contains(index),p.bag[index]==item,
                  let receipt=b.p.dismantle(item) else {return}
            w.receipt=receipt;w.started=b.clock
            workshop=w;detailOpen=false
            index=min(index,max(0,p.bag.count-1));page=index/Self.gearPerPage
            saves.write(p)
            return
        }
        if w.result != nil {
            guard command == .done || command == .back,
                  p.reduced || b.clock-w.started>=Workshop.readyTime else {return}
            w.result=nil;w.mode = .forge;w.page=0;w.option=nil;w.donors=[];w.snapshot=nil
            w.tool=nil;w.selectedSocket=nil;w.fromTargetList=false
            workshop=w;b.play(.tap);return
        }
        let gear=w.target.flatMap{p.item($0)}
        var request:SmithRequest?
        switch command {
        case .back:
            w.page=0
            switch w.mode {
            case .forge,.targets,.sale,.dismantle,.combine:workshop=nil;return
            case .options,.repair:w.mode = .forge;w.option=nil;w.donors=[]
            case .review:
                if w.tool != nil {
                    w.mode=w.fromTargetList ? .targets:.forge
                    if w.fromTargetList {w.target=nil} else {w.tool=nil}
                    w.selectedSocket=nil
                } else if w.option==nil {w.mode = .repair}
                else if !w.fromTargetList {w.mode = .options;w.option=nil}
                else {w.mode = .targets;w.target=nil}
                w.snapshot=nil
            }
        case .page(let n):
            let count:Int
            if w.mode == .options {count=p.stones.available.count}
            else if w.mode == .repair,let gear {count=p.donors(gear).count}
            else {count=w.choices(p).count}
            w.page=n.clamped(0,max(0,count-1)/12)
        case .pick(let key):
            guard w.mode == .options,let gear,gear.canInfuse,
                  p.stones.count(key)>0 else {return}
            w.option=Affix(key:key);w.page=0
            w.mode = .review;w.snapshot=gear;w.fromTargetList=false
        case .target(let id):
            guard w.mode == .targets,let target=w.choices(p).first(where:{$0.id==id}) else {return}
            w.target=id;w.page=0;w.mode=w.option==nil && w.tool==nil ? .forge:.review
            if w.mode == .review {w.snapshot=target;w.fromTargetList=true}
        case .tool(let tool):
            guard w.mode == .forge,let gear,tool.fits(gear),p.stones[tool]>0 else {return}
            w.tool=tool;w.selectedSocket=nil;w.snapshot=gear;w.fromTargetList=false;w.mode = .review
        case .chooseSocket(let index):
            guard w.mode == .review,w.tool == .chisel,let gear,gear==w.snapshot,
                  gear.infusedStones.indices.contains(index) else {return}
            w.selectedSocket=index
        case .socket:
            guard w.mode == .forge,let gear,gear.canInfuse else {return}
            w.mode = .options;w.page=0
        case .repair:
            guard w.mode == .forge,gear?.locked==true else {return}
            w.mode = .repair;w.page=0;w.donors=[]
        case .toggle(let id):
            guard w.mode == .repair,let gear,p.donors(gear).contains(where:{$0.id==id}) else {return}
            if w.donors.contains(id) {w.donors.remove(id)}
            else if w.donors.count<gear.repairCost {w.donors.insert(id)}
        case .review:
            guard w.mode == .repair,let gear,w.donors.count==gear.repairCost else {return}
            w.mode = .review;w.snapshot=gear;w.fromTargetList=false
        case .accept:
            guard let gear,gear==w.snapshot else {return}
            if w.mode == .sale {
                guard !gear.isProtected,let k=p.bag.firstIndex(where:{$0.id==gear.id}) else {return}
                b.p.sell(k)
                workshop=nil;detailOpen=false;index=0;chosenSlot=nil
                saves.write(p);return
            }
            guard w.mode == .review else {return}
            if w.tool == .chisel {
                guard let index=w.selectedSocket else {return}
                request = .chisel(index)
            } else if w.tool == .tin {request = .tin}
            else {request=w.option.map{.infuse($0)} ?? .repair(w.donors)}
        case .strike:
            guard w.mode == .forge else {return}
            request = .strike
        default:return
        }
        if let request,let gear {
            let oldHP=p.maxHP
            guard let result=b.p.smith(gear,request) else {return}
            w.mode = .forge;w.started=b.clock;w.result=result
            if let k=p.bag.firstIndex(where:{$0.id==gear.id}) {index=k;page=k/Self.gearPerPage}
            b.hp=min(p.maxHP,b.hp+max(0,p.maxHP-oldHP));b.mp=min(b.mp,p.maxMP)
            saves.write(p)
            let end:EventSound
            switch result.outcome {
            case .success:end = .success
            case .locked,.unchanged:end = .failure
            case .infused,.repaired,.removed,.rerolled:end = .fusionSuccess
            }
            if p.reduced {b.play(.event(end))}
            else {
                w.pendingSound=end
                b.play(.event(end == .fusionSuccess ? .fusion:.forge))
            }
        } else {b.play(.tap)}
        workshop=w
    }
    func forgeMenu(_ w:Workshop) {
        switch w.mode {
        case .combine:combination(w)
        case .dismantle:
            if let receipt=w.receipt {dismantleResult(receipt,w.started)}
            else if let snapshot=w.snapshot {dismantlePreview(snapshot)}
        case .options:stoneList(w)
        case .targets:equipmentList(w,w.choices(p),nil)
        default:
            guard let id=w.target,let gear=p.item(id) else {smithFrame(tr("forge.title"));return}
            switch w.mode {
            case .forge:smithBench(w,gear)
            case .repair:equipmentList(w,p.donors(gear),gear)
            case .review,.sale:smithReview(w,gear)
            default:break
            }
        }
    }
    func smithFrame(_ title:String,_ caption:String="") {
        frame(title,caption)
        buttons.removeAll()
        button(.smith(.back),mid+423,519,62,62)
    }
    private func pager(_ w:Workshop,_ count:Int) {
        let last=max(0,count-1)/12
        let cur=min(w.page,last)
        label("\(cur+1) / \(last+1)",mid+283,519,17,pale)
        if cur>0 {orb(.smith(.page(cur-1)),"chevron.left",mid+217,519,38)}
        if cur<last {orb(.smith(.page(cur+1)),"chevron.right",mid+349,519,38)}
    }
    private func stoneList(_ w:Workshop) {
        let stock=p.stones,ids=stock.available
        smithFrame(tr("forge.socket"))
        label(tr("forge.variants",ids.count),mid-32,518,18,blue,false,377)
        pager(w,ids.count)
        if let item=w.target.flatMap({p.item($0)}) {
            label(item.name(for:p.job)+item.rankSuffix+"   •   "+tr("forge.socketStep",item.socketCount+1),mid,438,19,gold,false,855)
            socketRow(item,mid,391)
        }
        if ids.isEmpty {label(tr("forge.empty"),mid,227,21,pale,false,856)}
        optionGrid(ids,stock,page:w.page,center:mid,compact:false)
        label(tr("forge.options",b.dropLabel(.optionStone),b.dropLabel(.bossOption)),mid,74,16,pale,false,856)
    }
    // The bag and the infusion picker share stone IDs, order and page size.
    func optionGrid(_ ids:[Int],_ stock:StonePouch,page:Int,center:Double,compact:Bool) {
        let cols=compact ? 3:4
        let width=compact ? 157.0:213.0,height=compact ? 55.0:79.0
        let iconSize=compact ? 43.0:62.0
        for (i,key) in ids.dropFirst(page*12).prefix(12).enumerated() {
            let x=center+(Double(i%cols)-Double(cols-1)/2)*(compact ? 163:222)
            let y=(compact ? 298.0:317.0)-Double(i/cols)*(compact ? 61:88)
            let o=Affix(key:key),color=SmithArt.colors[o.stat+1]
            box(x,y,width,height,compact ? 11:14,0x2a4069,0x121c37,o.value>=10 ? gold:0x465579)
            send(.jewel(o.stat+1),x-iconSize,y,iconSize,iconSize)
            let tx=x+(compact ? 21:28)
            label(o.caption,tx,y+(compact ? 11:13),compact ? 17:20,color,false,width-iconSize-10)
            label("×\(stock.count(key).formatted())",tx,y-(compact ? 11:14),compact ? 14:16,white,false,width-iconSize-10)
            button(.smith(.pick(key)),x,y,width,height+2)
        }
    }
    private func equipmentList(_ w:Workshop,_ items:[Gear],_ fixing:Gear?) {
        smithFrame(tr(fixing==nil ? "forge.choose":"forge.repair"))
        let prompt=w.tool.map{tr($0.nameKey)} ?? fixing.map{tr("forge.donors",Gear.slots[$0.slot],$0.level)} ?? (w.option?.caption ?? tr("forge.ore"))
        label(prompt,mid-25,519,19,blue,false,383)
        pager(w,items.count)
        if items.isEmpty {label(tr(w.tool.map{$0.nameKey+".empty"} ?? (fixing==nil ? "forge.noSlot":"forge.noDonor")),mid,309,20,pale,false,849)}
        let start=min(w.page,max(0,items.count-1)/12)*12
        for (i,item) in items.dropFirst(start).prefix(12).enumerated() {
            let x=mid+Double(i%4)*222-333,y=405.0-Double(i/4)*112
            let selected=w.donors.contains(item.id),equipped=p.worn.contains{$0.id==item.id}
            box(x,y,214,102,15,selected ? 0x2c715e:0x304168,0x0f1a32,item.frameColor)
            gearCell(item,x-61,y,78,84)
            label(item.name(for:p.job),x+40,y+25,17,white,false,111)
            let sub=w.option != nil || w.tool == .chisel ? tr("forge.socketCount",item.socketCount):item.setName
            label(sub,x+40,y,15,item.color,false,115)
            label(selected ? "✓":equipped ? tr("forge.worn"):item.invested ? tr("forge.used"):item.tier,x+40,y-25,15,selected ? 0x7affc3:gold,false,116)
            button(.smith(fixing==nil ? .target(item.id):.toggle(item.id)),x,y,214,102)
        }
        if let gear=fixing {
            label(tr("forge.cost",w.donors.count,gear.repairCost),mid-140,95,20,gold,false,525)
            pill(.smith(.review),tr("forge.review"),mid+289,95,272,true,w.donors.count==gear.repairCost)
        } else {label(tr(w.tool.map{$0.nameKey+".hint"} ?? "forge.targetHint"),mid,93,18,pale,false,800)}
    }
    private func smithReview(_ w:Workshop,_ item:Gear) {
        if let tool=w.tool {toolReview(w,item,tool);return}
        let sale=w.mode == .sale
        smithFrame(tr(sale ? "sell.confirm":w.option==nil ? "forge.repair":"forge.socket"))
        gearCell(item,mid-212,366,141,146)
        label(item.name(for:p.job)+"  +\(item.plus)",mid+94,417,23,item.color,false,425)
        if let opt=w.option {
            send(.jewel(opt.stat+1),mid+10,345,79,79)
            label(opt.caption,mid+144,348,28,SmithArt.colors[opt.stat+1])
            label(tr("forge.socketStep",item.socketCount+1)+"    •    "+tr("forge.rating",item.score)+" → "+String(item.score+opt.score),mid,263,21,blue,false,846)
            label(tr("forge.permanent"),mid,219,20,0xffc478,false,827)
            label(tr("forge.useOne"),mid,184,17,pale)
        } else if sale {
            label(tr("sell.value",item.sale),mid+90,350,23,gold)
            label(tr("forge.sell"),mid,223,21,0xff999f,false,824)
        } else {
            label(tr("forge.consume",w.donors.count),mid+90,357,19,0xff999f,false,464)
            let selected=p.donors(item).filter{w.donors.contains($0.id)}
            for (i,g) in selected.enumerated() {
                gearCell(g,mid+(Double(i)-Double(selected.count-1)*0.5)*106,227,85,89)
            }
            label(tr("forge.keep"),mid,156,16,gold,false,825)
        }
        pill(.smith(.back),tr("sell.cancel"),mid-148,96,263)
        pill(.smith(.accept),tr(sale ? "sell.confirm":w.option==nil ? "forge.fixNow":"forge.bind"),mid+148,96,263,true)
    }
}

extension Game {
    func smithBench(_ w:Workshop,_ gear:Gear) {
        let x=mid-236,r=mid+204,age=b.clock-w.started
        let pending=w.result != nil && !p.reduced && age<Workshop.chargeTime
        let show=pending ? w.result!.before:gear
        let color=show.locked ? 0xff6479:show.color
        let activity:String,headline:String
        switch w.result?.outcome {
        case .removed:activity="tool.removing";headline="tool.chisel"
        case .rerolled:activity="tool.rolling";headline="tool.tin"
        case .infused:activity="forge.infusing";headline="forge.socket"
        case .repaired:activity="forge.repairing";headline="forge.repair"
        default:activity="forge.working";headline=pending || w.result==nil ? "forge.title":"forge.result"
        }
        smithFrame(tr(headline),show.name(for:p.job)+"    •    Lv. \(show.level)    •    "+show.tier)
        box(x,261,404,402,23,0x1c2c50,0x0c132a,0x42587c)
        box(r,302,461,320,21,0x2a3a60,0x121c35,0x586c93)
        forgeStage(show,x,297,w)
        box(x,154,143,39,16,0x372e45,0x17182a,color)
        label(show.locked ? "+\(show.plus)  "+tr("forge.lock"):"+\(show.plus) / 20",x,154,22,show.locked ? color:gold,false,129)
        let stars=show.starLabels
        label(show.bonuses,x,stars.isEmpty ? 113:119,18,white,false,383)
        socketRow(show,x,stars.isEmpty ? 82:94)
        if !stars.isEmpty {label(stars.joined(separator:"   •   "),x,71,15,gold,false,378)}
        if let result=w.result {
            if !p.reduced && age<Workshop.readyTime {buttons.removeAll()}
            if pending {
                label(tr(activity),r,320,26,gold)
                bar(age/Workshop.chargeTime,r,277,318,12,gold)
                return
            }
            if let tool=w.tool {
                label(tr(tool.nameKey+".done"),r,403,27,tool.tint,true,410)
                if tool == .tin {
                    for (i,line) in result.after.starLabels.enumerated() {
                        let y=336.0-Double(i)*70
                        label(result.before.starLabels[i],r,y,16,pale,false,397)
                        label("→  "+line,r,y-29,21,gold,true,397)
                    }
                } else if let n=w.selectedSocket {
                    let removed=result.before.infusedStones[n]
                    send(.jewel(removed.stat+1),r,333,59,59)
                    label(removed.caption,r,276,24,white,true,396)
                    label(tr("forge.socketCount",gear.socketCount),r,234,18,blue)
                }
                label(tr("tool.remaining",tr(tool.nameKey),p.stones[tool].formatted()),r,179,16,pale,false,410)
                if p.reduced || age>=Workshop.readyTime {pill(.smith(.done),tr("forge.continue"),r,94,428,true)}
                return
            }
            let code=result.outcome.rawValue,c=result.outcome.color
            let detail:String
            switch result.outcome {
            case .repaired:detail=tr("forge.spentGear",result.before.repairCost)
            case .infused:detail=tr("forge.why.4")
            default:detail=tr("forge.spent",result.before.cost,p.stones.stones)
            }
            label(tr("forge.out.\(code)"),r,409,31,c,false,413)
            if result.outcome == .infused {
                let opt=w.option
                label(tr("forge.socketCount",gear.socketCount),r,352,23,gold)
                label(opt?.caption ?? "",r,304,28,0x87ffce)
            } else {
                label("+\(result.before.plus)   →   +\(gear.plus)",r,348,33,white)
                label(gear.bonuses,r,300,19,0x87ffce,false,411)
            }
            let scoreChange=tr("forge.rating",result.before.score)+"   →   "+String(gear.score)
            if let extra=result.awarded {
                box(r,240,405,60,15,0x63462e,0x322337,0xe8b466)
                send(.jewel(extra.stat+1),r-165,240,46,46)
                label(tr("forge.award",gear.plus),r-49,240,17,gold,false,163)
                label(extra.caption,r+111,240,23,white,false,146)
            } else {
                fill(r,265,393,1,0x51668d)
                label(result.outcome == .infused ? scoreChange:tr("forge.why.\(code)"),r,229,19,c,false,416)
            }
            if result.outcome == .success {
                label(scoreChange,r,190,17,blue,false,402)
                label(detail,r,161,16,pale,false,410)
            } else {label(detail,r,185,17,pale,false,406)}
            if p.reduced || age>=Workshop.readyTime {pill(.smith(.done),tr("forge.continue"),r,94,428,true)}
            return
        }
        for (i,tool) in ForgeTool.allCases.enumerated() where tool.fits(gear) && p.stones[tool]>0 {
            let cx=x+(i==0 ? -99.0:99)
            box(cx,433,184,43,13,0x384872,0x151e41,tool.tint)
            send(.tool(tool),cx-68,433,37,37)
            label(tr(tool.nameKey)+" ×"+p.stones[tool].formatted(),cx+20,433,15,tool.tint,true,134)
            button(.smith(.tool(tool)),cx,433,184,44)
        }
        let full=gear.plus==20,roll=p.rates[gear.band],owned=p.stones.stones
        label(full ? tr("forge.max"):tr("forge.next",gear.plus+1),r,431,23,gold,false,419)
        label(gear.nextPreview.bonuses,r,396,18,white,false,416)
        fill(r,371,395,1,0x51668d)
        if !full {
            let colors=[0x66f1bc,0x91baff,0xff637b]
            let values=[roll.success,roll.miss,roll.lock]
            var start=r-195
            for (i,name) in ["forge.ok","forge.fail","forge.lock"].enumerated() {
                let wide=3.9*Double(values[i])
                if wide>0 {fill(start+wide/2,305,wide,9,colors[i])}
                start+=wide
                label(tr(name)+" \(values[i])%",r+Double(i-1)*134,338,17,colors[i],false,130)
            }
            label(roll.lock==0 && !gear.locked ? tr("forge.safe"):tr("forge.require",gear.repairCost),r,273,16,gear.locked ? 0xff637b:pale,false,410)
            send(.jewel(0),r-156,182,50,50)
            label(tr("forge.stock",gear.cost,owned),r+30,182,20,owned>=gear.cost ? 0x8afffc:0xff8591,false,315)
        } else {symbol("crown.fill",r,305,63,gold)}
        let star=gear.starred
        label(tr(star ? "forge.star":"forge.growth"),r,full ? 238:232,16,star ? gold:blue,false,418)
        let buttonTitle=gear.canInfuse ? tr("forge.socketStep",gear.socketCount+1):tr("forge.socketFull")
        pill(.smith(.socket),buttonTitle,r-117,94,209,false,gear.canInfuse)
        if gear.locked {
            pill(.smith(.repair),tr("forge.repair"),r+114,94,215,true)
        } else {
            pill(.smith(.strike),tr(full ? "forge.max":owned<gear.cost ? "forge.short":"forge.strike"),r+114,94,215,true,!full && owned>=gear.cost)
        }
    }

    private func protectionButton(_ item:Gear,_ x:Double,_ y:Double) {
        let active=item.isProtected
        let action=Action.smith(.protect(item.id,!active))
        box(x,y,119,43,14,active ? 0x875729:0x354e74,0x162237,active ? gold:0x92adca)
        symbol(active ? "lock.fill":"lock.open.fill",x-39,y,19,active ? gold:pale)
        label(tr(active ? "gear.unlock":"gear.lock"),x+12,y,17,active ? gold:white,true,79)
        button(action,x,y,119,47)
    }
    func details(_ item:Gear) {
        buttons.removeAll()
        cover(0x04091b,0.84)
        if chosenSlot != nil {wornDetails(item);return}
        box(mid,300,934,526,26,0x304365,0x101834,item.frameColor)
        let able=item.level<=p.level
        let old=p.worn.first{$0.slot==item.slot}
        label(tr("forge.compare"),mid-308,524,25,gold,false,231)
        label(tr("forge.score",item.score-(old?.score ?? 0)),mid+25,524,19,blue,false,400)
        protectionButton(item,mid+308,524)
        orb(.detailsClose,"xmark",mid+414,524,45)
        comparePane(old,mid-221,tr("forge.worn"),nil)
        comparePane(item,mid+221,tr("forge.selected"),old)
        let enhanced=item.plus>0
        let sell:Action=item.invested ? .smith(.sell(item.id)):.sell
        pill(sell,tr("forge.sale",item.sale),mid-(enhanced ? 328:300),90,enhanced ? 209:259,false,!item.isProtected)
        if enhanced {pill(.smith(.dismantle(item.id)),tr("salvage.open"),mid-114,90,188,false,!item.isProtected)}
        pill(.smith(.open(item.id)),tr(item.locked ? "forge.repair":"forge.title"),mid+(enhanced ? 106:0),90,enhanced ? 220:293,true)
        let action=able ? tr("forge.equip"):tr("forge.level",item.level)
        pill(.equip,action,mid+(enhanced ? 332:300),90,enhanced ? 204:259,false,able)
    }
    // Worn slots open a single inspector. Only bag items offer swap comparisons.
    private func wornDetails(_ g:Gear) {
        let accent=g.locked ? 0xff7187:g.color
        box(mid,300,756,488,27,0x314667,0x0f1731,g.frameColor)
        box(mid,300,742,474,22,0x243458,0x101832,0x526487)
        label(tr("forge.worn"),mid-260,495,21,0x86f4cc,false,180)
        label(g.name(for:p.job)+g.rankSuffix,mid-18,495,25,accent,false,314)
        protectionButton(g,mid+207,495)
        orb(.detailsClose,"xmark",mid+321,495,45)
        fill(mid,458,660,1,0x526487)
        let artX=mid-203,x=mid+128
        light("haze",accent,artX,330,245,0.36)
        light("sigil",accent,artX,330,193,0.52,p.reduced ? 0:b.clock*0.13)
        picture(g,artX,330,146)
        if g.isProtected {symbol("lock.fill",artX+70,268,23,gold)}
        if g.locked {gearRank(g,artX-118,440,scale:1.5)}
        label("Lv. \(g.level)   •   "+g.tier,artX,214,19,accent,false,254)
        let points=g.scoreParts
        label(tr("forge.rating",points.total),artX,186,19,white)
        label(tr("forge.points",points.base,points.enhancement,points.options),artX,160,14,blue,false,288)
        let rows=g.detailRows,top=411-Double(3-rows.count)*16
        for (i,row) in rows.enumerated() {
            let y=top-Double(i)*47
            box(x,y,395,42,12,0x284061,0x1c2a49)
            label(row.name,x-133,y,17,pale)
            itemValue(row,x+26,y,22)
        }
        let note=g.locked ? tr("forge.locked"):g.setName
        label(note,x,top-Double(rows.count)*47,17,accent,false,384)
        fill(x,255,376,1,0x495a7d)
        socketRow(g,x,224)
        let stars=g.starLabels
        if !stars.isEmpty {box(x,186,392,38,11,0x513e3c,0x312234,0xa88952)}
        label(stars.isEmpty ? tr(g.starred ? "forge.star":"forge.growth"):stars.joined(separator:"   •   "),x,186,17,stars.isEmpty ? pale:gold,false,371)
        pill(.equip,tr("forge.remove"),mid-165,113,308,false,p.bag.count<Profile.bagLimit)
        pill(.smith(.open(g.id)),tr(g.locked ? "forge.repair":"forge.title"),mid+165,113,308,true)
    }
    private func socketRow(_ g:Gear,_ x:Double,_ y:Double) {
        let slots=[g.upgrade?.first,g.upgrade?.second]
        for (index,affix) in slots.enumerated() {
            let cx=x+(index==0 ? -91.0:91.0)
            if let affix {
                send(.jewel(affix.stat+1),cx-58,y,23,23)
                label(affix.caption,cx+13,y,16,SmithArt.colors[affix.stat+1],false,126)
            } else {
                symbol("diamond",cx-58,y,15,0x849bbe)
                label(tr("forge.freeSocket",index+1),cx+13,y,15,pale,false,128)
            }
        }
    }
    private func itemValue(_ row:GearStat,_ x:Double,_ y:Double,_ size:Int) {
        let base=(row.name=="ALL AP" ? "+":"")+statText(row.base)
        guard row.bonus>0 else {label(base,x,y,size,white,false,148);return}
        let extra="+ \(row.bonus)"
        let a=Double(paint.fetch(.label(base,size,white,false)).width)*0.5
        let b=Double(paint.fetch(.label(extra,size,0x79ffcc,false)).width)*0.5
        label(base,x-b/2,y,size,white)
        label(extra,x+a/2,y,size,0x79ffcc)
    }
    private func comparePane(_ gear:Gear?,_ x:Double,_ heading:String,_ other:Gear?) {
        let edge=gear?.frameColor ?? 0x54719a
        box(x,313,428,353,21,0x23365b,0x101a33,edge)
        label(heading,x,463,19,pale)
        guard let g=gear else {
            symbol("shield",x,325,64,0x7191bb)
            label(tr("forge.emptySlot"),x,257,18,pale)
            return
        }
        gearCell(g,x-142,383,102,106)
        label(g.name(for:p.job)+g.rankSuffix,x+58,410,20,g.color,false,265)
        label("Lv. \(g.level)    •    "+g.tier,x+58,380,17,white,false,262)
        label(g.locked ? tr("forge.locked"):g.setName+"    •    "+tr("forge.rating",g.score),x+58,352,16,edge,false,261)
        fill(x,317,381,1,0x53678c)
        let previous=other?.detailRows
        var rows=g.detailRows
        if !g.hasRoyalAP,other?.hasRoyalAP==true {
            rows.append(GearStat(name:"ALL AP",base:0,bonus:0))
        }
        for (i,row) in rows.enumerated() {
            let y=293.0-Double(i)*29
            label(row.name,x-137,y,17,pale)
            itemValue(row,x-7,y,19)
            if let previous {
                let diff=row.total-(previous.first{$0.name==row.name}?.total ?? 0)
                let mark=diff>0 ? "▲ ":diff<0 ? "▼ ":""
                label(mark+statText(abs(diff)),x+135,y,17,diff>0 ? 0x6fffd2:diff<0 ? 0xff7688:pale,false,113)
            }
        }
        socketRow(g,x,199)
        let bonus=g.starLabels
        let info=g.starred ? (bonus.isEmpty ? tr("forge.star"):bonus.joined(separator:"    •    ")):tr("forge.growth")
        label(info,x,165,16,g.starred ? gold:pale,false,391)
    }
}

extension Game {
    private func dismantlePreview(_ item:Gear) {
        smithFrame(tr("salvage.review"))
        let left=mid-302,right=mid+141
        box(left,308,267,292,20,0x26365a,0x111930,item.frameColor)
        light("haze",item.frameColor,left,343,202,0.26)
        gearCell(item,left,343,145,151)
        label(item.name(for:p.job)+item.rankSuffix,left,228,21,item.color,true,249)
        label("Lv. \(item.level)    •    "+item.tier,left,194,17,pale,false,240)

        box(right,308,588,292,20,0x233862,0x111b34,0x556e94)
        label(tr("salvage.guaranteed"),right,425,21,gold,false,480)
        func reward(_ x:Double,_ art:Ink,_ value:String,_ color:Int) {
            box(x,370,262,62,14,0x152547,0x101c37,0x475f89)
            send(art,x-88,370,49,49)
            label(value,x+26,370,23,color,false,182)
        }
        reward(right-138,.walkIcon(4),"+\(item.sale.formatted()) G",gold)
        reward(right+138,.jewel(0),tr("salvage.ore")+" ×\(item.dismantleStones)",SmithArt.colors[0])
        label(tr("salvage.cost",item.spentOnSuccess),right,314,17,pale,false,542)
        fill(right,291,530,1,0x52688f)
        let sockets=item.infusedStones
        if sockets.isEmpty {
            label(tr("salvage.noSockets"),right,226,19,pale)
        } else {
            label(tr("salvage.roll"),right,265,19,white,false,540)
            for (i,affix) in sockets.enumerated() {
                let x=right+(Double(i)-Double(sockets.count-1)*0.5)*276
                let color=SmithArt.colors[affix.stat+1]
                box(x,211,262,60,14,0x302844,0x171c3b,0x725882)
                send(.jewel(affix.stat+1),x-94,211,47,47)
                label(affix.caption,x-14,211,21,color,false,105)
                label("\(DismantleReceipt.returnChance)%",x+82,211,22,gold)
            }
        }
        let same=p.bag.indices.contains(index) && p.bag[index]==item
        let allowed=same && p.canDismantle(item)
        label(tr(!same ? "salvage.changed":allowed ? "salvage.warning":"salvage.full"),mid,137,18,0xffb399,false,797)
        pill(.smith(.back),tr("sell.cancel"),mid-148,86,264)
        pill(.smith(.confirmDismantle),tr("salvage.confirm"),mid+148,86,264,true,allowed)
    }

    // Only display the committed receipt. Closing and redrawing cannot reroll the sockets.
    private func dismantleResult(_ receipt:DismantleReceipt,_ started:Double) {
        buttons.removeAll(keepingCapacity:true)
        let t=p.reduced ? 0:max(0,b.clock-started)
        let item=receipt.item
        var loot:[(Ink,String,String,Int)]=[(.walkIcon(4),tr("salvage.gold"),"+\(receipt.gold.formatted()) G",gold)]
        if receipt.stones>0 {loot.append((.jewel(0),tr("salvage.ore"),"×\(receipt.stones)",SmithArt.colors[0]))}
        for option in receipt.returned {
            loot.append((.jewel(option.stat+1),option.caption,"×1",SmithArt.colors[option.stat+1]))
        }
        let span=Double(loot.count)*180
        let width=max(542,span+74)
        cover(0x06091f,0.61)
        light("haze",0x4a7cec,mid,305,width+110,0.45)
        box(mid,297,width,462,29,0x0b102b,0x07091f,0x886340)
        box(mid,301,width,462,29,0x324770,0x11182e,0xffde96)
        box(mid,301,width-14,448,23,0x223863,0x111631,0x647ea2)
        light("haze",0x559aff,mid,416,335,0.31,0,0.55)
        for side in [-1.0,1.0] {
            light("star",gold,mid+side*175,473,29+4*sin(t*2),0.86,side*t*0.3)
            light("star",0xafffff,mid+side*201,458,14,0.8)
        }
        label(tr("salvage.success"),mid,475,36,0xffe19c,true,303)
        label(item.name(for:p.job)+item.rankSuffix,mid,430,21,white,true,width-60)
        for (i,entry) in loot.enumerated() {
            let x=mid-span/2+90+Double(i)*180
            let (art,name,value,tint)=entry
            let open=p.reduced ? 1:eased(t-Double(i)*0.065,0,0.28)
            box(x,305,165,187,18,0x253b60,0x101b36,tint)
            light("haze",tint,x,338,145,0.35)
            let size=89*(0.68+0.32*open+0.10*sin(open * .pi))
            send(art,x,338,size,size)
            light("star",0xffffff,x+34,366,18+5*sin(t*3+Double(i)),0.9,t*0.45)
            label(name,x,275,18,pale,false,146)
            label(value,x,240,25,tint,true,149)
        }
        let note=item.socketCount==0 ? tr("salvage.saved"):receipt.returned.isEmpty ?
            tr("salvage.missed"):tr("salvage.recovered",receipt.returned.count,item.socketCount)
        label(note,mid,178,19,0xb0ebff,false,width-60)
        pill(.smith(.done),tr("salvage.back"),mid,121,291,true)
    }
}

extension Game {
    private func combination(_ w:Workshop) {
        let color=SmithArt.colors[w.mixStat+1]
        smithFrame(tr("mix.title"),tr("mix.rule"))
        if let stone=w.mixed {
            let maxed=stone.value==15
            box(mid,285,634,307,24,0x2e3964,0x101a36,maxed ? gold:color)
            label(tr("mix.reward"),mid,401,24,gold)
            light("haze",color,mid,302,286,0.52)
            light("sigil",color,mid,302,191,0.44)
            send(.jewel(stone.stat+1),mid,303,142,142)
            if maxed {symbol("star.fill",mid+57,350,44,gold)}
            label(stone.caption,mid,213,32,maxed ? gold:color,true,380)
            label(tr("mix.stock",p.stones.counts[stone.key].formatted()),mid,169,18,pale,false,490)
            pill(.smith(.back),tr("mix.bag"),mid-145,85,259)
            pill(.smith(.again),tr("mix.again"),mid+145,85,259,true)
            return
        }
        for stat in 0..<4 {
            let x=mid+Double(2*stat-3)*111
            let selected=stat==w.mixStat,tint=SmithArt.colors[stat+1]
            let count=p.stones.counts[stat*15..<(stat+1)*15].reduce(0,+)
            box(x,432,208,59,16,selected ? 0x445a87:0x263756,0x121d39,selected ? tint:0x44577d)
            send(.jewel(stat+1),x-68,432,49,49)
            label(Profile.perks[stat],x-9,432,20,tint,true,56)
            label("×"+count.formatted(),x+57,432,16,white,false,77)
            button(.smith(.color(stat)),x,432,208,59)
        }
        let left=mid-176,right=mid+276
        box(left,227,532,319,19,0x283c61,0x101a32,0x47638c)
        label(tr("mix.choose"),left,360,18,pale,false,510)
        let stock=p.stones.afterSelecting(w.materials) ?? p.stones
        for i in 0..<15 {
            let x=left+Double(i%5-2)*102,y=298-Double(i/5)*85
            let key=w.mixStat*15+i,n=stock.counts[key]
            let active=n>0 && w.materials.count<3
            let tint=n>0 ? (i==14 ? gold:color):0x506383
            box(x,y,93,77,12,n>0 ? 0x334b74:0x203253,0x121c37,tint)
            send(.jewel(w.mixStat+1),x-20,y+10,42,42,n>0 ? 1:0.25)
            label("+\(i+1)",x+19,y+10,18,tint,true,39)
            if i==14 {symbol("star.fill",x-34,y+26,17,tint)}
            label("×"+n.formatted(),x,y-21,15,n>0 ? white:0x7584a1,false,82)
            if active {button(.smith(.pick(key)),x,y,93,77)}
        }
        box(right,227,332,319,19,0x283c61,0x101a32,0x47638c)
        label(tr("mix.chosen",w.materials.count),right,360,19,gold,false,298)
        for i in 0..<3 {
            let x=right+Double(i-1)*98
            box(x,286,85,90,16,0x162442,0x10162d,w.materials.indices.contains(i) ? color:0x485a82)
            if w.materials.indices.contains(i) {
                let o=Affix(key:w.materials[i])
                send(.jewel(o.stat+1),x,297,57,57)
                label("+\(o.value)"+(o.value==15 ? " ★":""),x,259,17,o.value==15 ? gold:color,true,76)
                symbol("xmark",x+29,315,12,pale)
                button(.smith(.removeStone(i)),x,286,85,90)
            } else {symbol("plus",x,286,21,0x718bb1)}
        }
        let ready=p.stones.readyToCombine(w.materials) != nil
        label(tr("mix.output",Profile.perks[w.mixStat]),right,205,20,color,false,306)
        label(tr(w.materials.count==3 && !ready ? "mix.full":"mix.hint"),right,168,16,pale,false,307)
        pill(.smith(.mix),tr("mix.confirm"),right,111,293,true,ready,52)
    }
}

extension Game {
    private func toolReview(_ w:Workshop,_ gear:Gear,_ tool:ForgeTool) {
        smithFrame(tr(tool.nameKey),tr("tool.have",p.stones[tool].formatted()))
        box(mid,302,808,319,20,0x263b62,0x10152f,0x587298)
        gearCell(gear,mid-290,349,141,148)
        label(gear.name(for:p.job)+gear.rankSuffix,mid+64,425,22,gear.color,true,506)
        label(tr(tool.nameKey+".hint"),mid+64,385,17,white,false,521)
        let slots=gear.infusedStones
        if tool == .chisel {
            for (n,stone) in slots.enumerated() {
                let x=mid+64+Double(2*n-slots.count+1)*122
                let selected=w.selectedSocket==n
                box(x,311,232,83,15,selected ? 0x724033:0x35476c,0x141d38,selected ? gold:0x738db4)
                send(.jewel(stone.stat+1),x-74,311,54,54)
                label(tr("tool.slot",n+1),x+21,330,15,pale,false,112)
                label(stone.caption,x+21,298,20,SmithArt.colors[stone.stat+1],true,126)
                symbol(selected ? "checkmark.circle.fill":"circle",x+94,328,19,selected ? gold:pale)
                button(.smith(.chooseSocket(n)),x,311,232,83)
            }
        } else {
            for (i,line) in gear.starLabels.enumerated() {
                let y=334-Double(i)*47
                box(mid+64,y,473,41,11,0x43344a,0x251d38,0x896849)
                label(line,mid-31,y,18,gold,true,239)
                label(i==0 ? "→  +1 – 5":"→  +6 – 15",mid+196,y,18,white,false,165)
            }
        }
        fill(mid,246,735,1,0x53678c)
        send(.tool(tool),mid-317,195,63,63)
        label(tr(tool.nameKey+".warning"),mid+26,212,19,0xffbd92,true,610)
        label(tr("tool.keep"),mid+26,177,16,pale,false,611)
        let valid=gear==w.snapshot && p.stones[tool]>0 && tool.fits(gear) && (tool == .tin || w.selectedSocket != nil)
        pill(.smith(.back),tr("sell.cancel"),mid-148,91,263)
        pill(.smith(.accept),tr(tool.nameKey+".confirm"),mid+148,91,263,true,valid)
    }
}
