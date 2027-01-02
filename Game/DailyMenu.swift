import Foundation

extension Game {
    private var violet:Int {0xe1b5ff}

    func dailyButton(_ command:DailyAction,_ text:String,_ x:Double,_ y:Double,_ width:Double) {
        let down=pressed.values.contains(.daily(command))
        box(x,y-3,width,46,15,0x160f2c,0x160f2c)
        box(x,y,width,46,15,down ? 0x56398f:0x9763d1,0x4a2787,0xdfb4ff)
        label(text,x,y+1,20,white,false,width-17)
        button(.daily(command),x,y,width,50)
    }

    func dailyMarker(_ x:Double,_ head:Double) {
        guard x > -45,x<w+45,head > -68,head<h else {return}
        let log=b.dailyDay.flatMap{p.dailyLog(on:$0)}
        let ready=log.map{state in DailyTask.allCases.contains{state.ready($0,coins:p.coins)}} ?? false
        let finished=log?.finished==true
        let tint=finished ? 0x76ffdb:violet
        let y=head+32+(p.reduced ? 0:3*sin(b.age*2.6))
        light("haze",0xce62ff,x,y,71,0.6)
        send(.panel(38,38,10,0x8a42cf,0x391672,tint),x,y,35,35,1,.pi/4)
        if finished {symbol("checkmark",x,y,22,tint)}
        else {label(ready ? "?":"!",x,y,27,0xffeeff,true)}
    }

    func dailyMenu() {
        switch dailyView.page {
        case .list:dailyList()
        case .payment(let day):
            if day==b.dailyDay {
                dailyPrompt(.confirm(day),tr("daily.engineer"),tr("daily.fee"),tr("daily.pay"),.walkIcon(4))
            } else {
                dailyView.page = .list;dailyList()
            }
        case .box:
            dailyPrompt(.openBox,tr("daily.box"),tr("daily.roll"),tr("daily.open"),.dailyBox)
        case .gift(let kind):
            let note=kind.capped(p) ? tr("check.max"):tr("check.use",kind.amount.formatted(),kind.stat)
            dailyPrompt(.useGift(kind),kind.label,note,tr("daily.drink"),kind.icon)
        case .bottle:
            let note=tr(p.dailyEXP>0 ? "daily.bottleInfo":"daily.max")
            dailyPrompt(.drink,tr("daily.bottle"),note,tr("daily.drink"),.dailyBottle)
        case .receipt(let result):dailyResult(result)
        }
    }

    private func dailyList() {
        let now=b.now(),day=EngineerWatch.day(at:now)
        let state=day.flatMap{p.dailyLog(on:$0)}
        let count=state?.completed ?? 0
        frame(tr("daily.title"),"")
        send(.qa(.head,zone:b.stage.zone),mid-203,521,58,54)
        label(QualityAssurance.name,mid-75,521,19,violet,false,186)
        if let day,state != nil {
            let seconds=Int(ceil(Double(day+1)*86400-25200-now)).clamped(0,86400)
            label(tr("daily.reset"),mid+122,520,17,pale,false,208)
            box(mid+304,520,147,40,13,0x392857,0x231733,0x795696)
            label(String(format:"%02d:%02d:%02d",seconds/3600,seconds/60%60,seconds%60),mid+304,520,21,violet)
        } else {
            b.server?.refresh()
            label(tr("daily.wait"),mid+206,520,18,pale,false,317)
        }
        let nearQA=b.nearQA
        for task in DailyTask.allCases {
            let y=416.0-Double(task.rawValue)*101
            let accepted=state?.started(task)==true,done=state?.done(task)==true
            let ready=state?.ready(task,coins:p.coins)==true
            let accent=done ? 0x8af1d2:ready ? gold:violet
            box(mid,y,890,92,17,done ? 0x273f54:0x3c3768,0x171e3d,done ? 0x4b9288:ready ? 0xe3b566:0x70559c)
            box(mid-390,y,66,66,16,0x533d78,0x231b43,0x9979b7)
            if task == .engineer {residentPortrait(TownSprite(zone:b.stage.zone,role:TownSprite.engineerRole),mid-390,y,58)}
            else {symbol(task == .boss ? "crown.fill":"scope",mid-390,y,39,task == .boss ? gold:violet)}
            label(tr(task.key),mid-209,y+15,20,white,false,268)
            let progress:String
            if done {progress=task == .engineer ? tr("daily.done"):"\(task.goal) / \(task.goal)"}
            else if !accepted {progress=task == .engineer ? "5,000 G":tr("daily.new")}
            else if task == .engineer {progress="\(p.coins.formatted()) / \(DailyLog.fee.formatted()) G"}
            else {progress="\(state?.count(task) ?? 0) / \(task.goal)"}
            label(progress,mid-209,y-13,16,accent,false,251)
            let ratio=done ? 1:!accepted ? 0:task == .engineer ? Double(p.coins)/Double(DailyLog.fee):Double(state?.count(task) ?? 0)/Double(task.goal)
            bar(ratio,mid-209,y-30,210,7,accent)
            fill(mid-54,y,1,56,0x6d6291)
            let ai=task == .engineer
            send(ai ? .dailyBox:.dailyBottle,mid-9,y,55,55)
            let reward=ai ? tr("daily.two"):tr("daily.bottle")+" ×1"
            label(reward,mid+126,y+13,19,ai ? gold:blue,false,193)
            let hint=ai ? "20,000–100,000 G":tr(done ? "daily.done":"daily.useLater")
            label(hint,mid+126,y-15,16,pale,false,201)
            let x=mid+331
            if done {
                symbol("checkmark.seal.fill",x,y,38,0x8af1d2)
            } else if let day,state != nil,(!accepted || (nearQA && ready)) {
                if !accepted {dailyButton(.accept(task,day),tr("daily.accept"),x,y,182)}
                else {pill(.daily(.collect(task,day)),tr(ai ? "daily.pay":"daily.claim"),x,y,182,true,true,46)}
            } else {
                let key=state==nil ? "daily.clock":!nearQA && ready ? "daily.visit":ai ? "daily.poor":"daily.active"
                label(tr(key),x,y,18,ready ? gold:pale,false,182)
            }
        }
        box(mid,111,890,81,17,0x443668,0x241936,0xaa7ed9)
        label(tr("daily.all"),mid-290,124,20,gold,false,270)
        label("\(count) / 3",mid-290,97,17,violet)
        for i in 0..<3 {
            let x=mid-92+Double(i)*58
            if i<2 {fill(x+29,111,41,3,i+1<count ? 0x8cffe0:0x796792)}
            box(x,111,39,39,19,i<count ? 0x438a9f:0x302344,0x161732,i<count ? 0x8cffe0:0x9178b2)
            if i<count {symbol("checkmark",x,111,20,0x8cffe0)}
            else {label(String(i+1),x,111,17,pale)}
        }
        send(.walkIcon(5),mid+134,111,61,61)
        label(tr(count==3 ? "daily.got":"daily.gems"),mid+293,111,20,0x83faff,false,240)
        label(tr(nearQA ? "daily.local":"daily.remote"),mid,53,15,pale,false,871)
    }

    private func dailyPrompt(_ command:DailyAction,_ title:String,_ note:String,_ accept:String,_ image:Ink) {
        if let source=bagUse,source.stock(p)>1,source.limit(p)>0 {
            let description:String
            if case .gift(let kind)=source {description=tr("batch.per",kind.amount.formatted(),kind.stat)}
            else {description=note}
            let hint=tr(source == .gold ? "batch.roll":source == .dailyEXP ? "batch.recalculate":"batch.limit")
            bagQuantityPanel(source,title,image,description,hint,confirm:.daily(command),cancel:.daily(.back))
            return
        }
        box(mid,303,631,409,26,0x483771,0x161832,0xc796ff)
        label(title,mid,462,27,violet,true,563)
        light("haze",0xb86bff,mid,363,254,0.53)
        send(image,mid,367,122,122)
        label(note,mid,278,21,white,false,570)
        let detail:String
        switch command {
        case .useGift(let kind):detail=tr("watch.stock",kind.count(p))
        case .openBox:detail="×\(p.dailyBoxes ?? 0)   •   "+tr("daily.one")
        case .drink:
            let gain=p.dailyEXP>0 ? "+\(p.dailyEXP.formatted()) EXP":"Lv. \(p.level)   •   MAX"
            detail="×\((p.dailyBottles ?? 0).formatted())   •   "+gain
        default:detail=tr("daily.two")
        }
        label(detail,mid,237,20,gold,false,527)
        let capped:Bool
        if case .useGift(let kind)=command {capped=kind.capped(p)}
        else {capped=command == .drink && p.dailyEXP==0}
        if capped {
            pill(.daily(.back),tr("walk.done"),mid,161,281,true,true,51)
            return
        }
        pill(.daily(.back),tr("daily.cancel"),mid-134,161,245,false,true,51)
        pill(.daily(command),accept,mid+134,161,245,true,true,51)
    }

    private func dailyResult(_ receipt:DailyReceipt) {
        let icon:Ink,value:String,detail:String
        switch receipt.prize {
        case .bottle:icon = .dailyBottle;value=tr("daily.bottle")+" ×1";detail=tr("daily.stored")
        case .boxes:icon = .dailyBox;value=tr("daily.two");detail=tr("daily.stored")
        case .gold(let amount):icon = .walkIcon(4);value="+\(amount.formatted()) G";detail="\(p.coins.formatted()) G"
        case .gift(let kind,let amount):
            icon=kind.icon;value="+\(amount.formatted()) "+kind.stat
            detail=kind == .base ? "Lv. \(p.level)":"Job Lv. \(p.mastery.level)"
        case .exp(let amount):
            icon = .dailyBottle;value="+\(amount.formatted()) EXP"
            detail=p.level==100 ? "Lv. 100   •   MAX":"Lv. \(p.level)   •   \(p.balanceXP.formatted()) / \(p.need.formatted()) EXP"
        }
        let bonus=receipt.bonus
        box(mid,302,648,462,27,0x48366d,0x141b39,bonus ? gold:violet)
        label(tr(bonus ? "daily.complete":"daily.result"),mid,487,28,bonus ? gold:violet,true,597)
        let x=mid-(bonus ? 132:0)
        func prize(_ image:Ink,_ title:String,_ cx:Double,_ color:Int) {
            light("haze",color,cx,367,224,0.43)
            light("sigil",color,cx,367,145,0.42,p.reduced ? 0:b.clock*0.4)
            send(image,cx,367,106,106)
            label(title,cx,272,22,color,true,248)
        }
        prize(icon,value,x,gold)
        if bonus {
            symbol("plus",mid,364,23,violet)
            prize(.walkIcon(5),tr("daily.gems"),mid+132,0x86fffa)
        }
        label(detail,mid,217,18,pale,false,565)
        pill(.daily(.back),tr("walk.done"),mid,137,281,true,true,51)
    }
}
