import Foundation

enum QuestAction:Equatable {
    case notice,meet(Int),commit(Int),tab(Bool),select(Int),read,back,guide(Int),warp(Int),stop
}
struct QuestView {
    enum Page:Equatable {case list,contact,story,result}
    var selected:Int?
    var history=false
    var page=Page.list
    var resultAt=0.0
    var milestone:Int?
    var earnedEXP=0
    var levelUpFromClass:Int?
    static let pageSize=4
    static let green=0x7fffd5
}

extension Game {
    private var questIDs:[Int] {
        if questView.history {return Array(p.journal.finished.reversed())}
        var ids=Array(p.journal.active.reversed())
        if let offer=p.classOffer {ids.insert(offer.id,at:0)}
        return ids
    }
    func questAction(_ action:QuestAction) {
        guard duel==nil else {return}
        if action == .notice {
            guard b.screen == .field,let q=p.classOffer else {return}
            act(.menu(.quests))
            if b.screen == .quests {questView.selected=q.id}
            return
        }
        if action == .stop,b.screen == .field,b.route != nil {
            b.stopRoute();clear();b.play(.tap);return
        }
        if case .meet(let id)=action {
            guard b.screen == .field,let npc=b.nearbyQuestNPC,p.contact(npc,preferred:b.focusedHandIn)?.id==id else {return}
            b.stopRoute()
            questView=QuestView(selected:id,page:.contact)
            last = .field;b.screen = .quests;b.camp?.speaking=nil
            clear();b.play(.tap);return
        }
        guard b.screen == .quests else {return}
        switch action {
        case .meet,.stop,.notice:return
        case .warp(let id):
            guard questView.page == .list,!questView.history,questView.selected==id,
                  let q=Quest.byID[id],b.warpToQuest(q) else {return}
            last = .field;clear();return
        case .guide(let id):
            guard questView.page == .list,!questView.history,questView.selected==id,
                  let q=Quest.byID[id],b.startRoute(q) else {return}
            b.screen = .field;last = .field
        case .commit(let id):
            guard questView.page == .contact,questView.selected==id,let q=Quest.byID[id],
                  let npc=b.nearbyQuestNPC else {return}
            let sending=p.journal.ready(q),before=p
            guard b.p.transact(q,at:npc) else {return}
            saves.write(p)
            if sending {
                let remaining=Experience.base[before.level...].reduce(0,+)-before.xp
                questView.earnedEXP=min(before.boostedEXP(q.baseEXP),remaining)
                if p.level>before.level {questView.levelUpFromClass=before.classIndex}
                questView.page = .result;questView.resultAt=b.clock
                questView.milestone=p.journal.milestone(for:q)
                b.messageTime=0;clear();b.play(.win);return
            }
            b.toast(tr("quest.accepted",questTitle(q)))
            b.screen = .field;last = .field
            clear();b.play(.tap);return
        case .tab(let history):
            guard questView.page == .list else {return}
            questView.history=history;questView.selected=history ? questIDs.first:p.journal.latest?.id ?? questIDs.first
        case .select(let id):
            guard questView.page == .list,questIDs.contains(id) else {return}
            questView.selected=id
        case .read:
            guard questView.page == .list,let id=questView.selected,questIDs.contains(id) else {return}
            questView.page = .story
        case .back:
            guard case .story=questView.page else {return}
            questView.page = .list
        }
        clear();b.play(.tap)
    }

    private func questTitle(_ q:Quest)->String {tr("quest.\(q.id).title")}
    private func questKind(_ q:Quest)->String {
        tr(q.trial != nil ? "advance.kind":q.target==nil ? "quest.delivery":q.giver.map==nil ? "quest.hunt":"quest.boss")
    }
    private func questPlace(_ npc:QuestNPC)->String {
        if let map=npc.map {return tr("quest.field",map)}
        return tr("camp.name.\(npc.zone)")
    }
    func questBoxName(_ box:QuestBox,short:Bool=false)->String {
        switch box {
        case .gear(let lv):return tr(short ? "quest.shortGear":"quest.gear",lv)
        case .card:return tr(short ? "quest.shortCard":"walk.box")
        }
    }
    private func questPrize(_ q:Quest)->String {
        switch q.prize {
        case .advance(let trial):return Skill.classes[p.job][trial.tier]
        case .potion(let id,let amount):return tr("quest.potion",id==2 ? "HP":"MP",amount)
        case .gold(let coins):return "\(coins.formatted()) G"
        case .box(let box):return questBoxName(box)
        }
    }
    private func prizeLabels(_ q:Quest,_ x:Double,_ width:Double) {
        label(questPrize(q),x,213,20,gold,false,width)
        if let trial=q.trial {
            let paid=p.journal.finished.contains(q.id)
            label(tr(paid ? "advance.paid":"advance.fee",trial.fee.formatted()),x,187,18,
                  paid || p.coins>=trial.fee ? QuestView.green:0xffab98,false,width)
        } else {
            let boosted=p.expMultiplier>1 && !p.journal.finished.contains(q.id)
            let exp=boosted ? p.boostedEXP(q.baseEXP):q.baseEXP
            label("+\(exp.formatted()) EXP"+(boosted ? "  (×\(p.expMultiplier))":""),x,187,18,QuestView.green,false,width)
        }
    }
    private func prizeArt(_ q:Quest,_ x:Double,_ y:Double,_ size:Double) {
        switch q.prize {
        case .advance(let trial):art("skill\(p.skill(trial.tier*3).icon)",x,y,size)
        case .potion(let id,_):art("potion\(id)",x,y,size)
        case .gold:send(.walkIcon(4),x,y,size,size)
        case .box(let box):send(.walkIcon(box.item.icon),x,y,size,size)
        }
    }
    private func task(_ q:Quest,compact:Bool=false)->String {
        if compact,p.classOffer?.id==q.id {return tr("advance.location",advanceCamp(q.giver.zone))}
        let recipient=tr(q.recipient.sprite.nameKey)
        switch q.objective {
        case .delivery:
            if compact {
                let place=q.recipient.map.map{tr("quest.field",$0)} ?? tr("quest.camp")
                return tr("quest.send",recipient)+" • "+place
            }
            return tr("quest.bring",tr("quest.\(q.id).item"),recipient)
        case .hunt(let id,let count):
            if compact && p.journal.ready(q) {return tr("quest.return",recipient)}
            return tr("quest.count",Species.all[id].name,p.journal.progress(q),count)
        }
    }
    func advanceCamp(_ zone:Int)->String {tr(zone==0 ? "advance.thai":"advance.japan")}
    private func questHint(_ q:Quest)->String {
        if p.classOffer?.id==q.id {return tr("advance.meet",advanceCamp(q.giver.zone),questPlace(q.giver))}
        if let trial=q.trial,!p.journal.ready(q),!p.journal.finished.contains(q.id) {
            return tr("advance.where",trial.map,advanceCamp(q.giver.zone))
        }
        if let id=q.target,!p.journal.ready(q),!p.journal.finished.contains(q.id) {
            return tr("quest.maps",MonsterCard(id:id).maps)
        }
        return tr(q.target==nil ? "quest.destination":"quest.turnIn",questPlace(q.recipient),tr(q.recipient.sprite.nameKey))
    }

    // The tracker always follows acceptance order. Browsing older entries
    // never pins one over the latest job or changes an objective.
    func questHUD(_ contact:Quest?) {
        let latest=p.journal.latest
        let frame=sidebarFrame(.quests)
        let x=frame.midX,y=frame.midY,wide=frame.width
        let ready=latest.map{p.journal.ready($0)} ?? false
        let color=ready ? 0x72ffda:gold
        box(x,y,wide,frame.height,14,0x313957,0x11162e,ready ? color:0xc49967,0.96)
        symbol("scroll.fill",inset+22,y,22,color)
        symbol("chevron.right",frame.maxX-16,y,14,pale)
        if let q=latest {
            label(questTitle(q),x+5,y+10,15,color,false,132)
            label(task(q,compact:true),x+5,y-9,14,white,false,132)
            if q.target != nil {
                let progress=Double(p.journal.progress(q))/Double(q.required)
                let length=(wide-28)*progress.clamped(0,1)
                if length>0 {fill(inset+14+length/2,y-21,length,2,color)}
            }
        } else {
            label(tr("quest.menu"),x,y,17,gold,false,65)
        }
        button(.menu(.quests),x,y,wide,frame.height)
        if let offer=p.classOffer,let trial=offer.trial,b.route==nil {
            let cx=inset+wide+103
            box(cx,y,191,47,14,0x634873,0x292044,gold)
            symbol("sparkles",cx-76,y,19,gold)
            label(tr("advance.notice",trial.tier+1),cx+12,y+10,15,gold,false,149)
            label(tr("advance.location",advanceCamp(trial.zone)),cx+12,y-10,14,white,false,153)
            button(.quest(.notice),cx,y,191,52)
        }
        if let route=b.route {
            let target=route.destination.field
            let caption=target==b.stage.id ? tr("quest.guiding"):tr("quest.field",target)
            let cx=inset+wide+66
            box(cx,y,116,44,14,0x256a75,0x12273d,0x7dffde)
            symbol("location.fill",cx-41,y,16,0x8bffdf)
            label(caption,cx-5,y,15,white,false,57)
            symbol("xmark.circle.fill",cx+40,y,22,gold)
            button(.quest(.stop),cx,y,116,56)
        }
        if let q=contact {
            let turnIn=p.journal.ready(q)
            let npc=turnIn ? q.recipient:q.giver
            let name=tr(npc.sprite.nameKey)
            let text=tr(turnIn ? "quest.giveTo":"quest.talkTo",name)
            let promptY=b.camp != nil ? bottom+(b.nearGate==nil ? 94:157):(b.nearGate==nil ? max(55,bottom+29):bottom+147)
            pill(.quest(.meet(q.id)),text,mid,promptY,208,true,true,49)
        }
    }

    func questMarker(_ q:Quest,_ x:Double,_ base:Double) {
        let ready=p.journal.ready(q),ink=ready ? 0x7effda:0xffdf70
        let y=base+(p.reduced ? 0:3*sin(b.age*3))
        light("haze",ink,x,y,63,0.44)
        send(.panel(38,38,10,0x48385b,0x16172e,ink),x,y,35,35,1,.pi/4)
        label(ready ? "?":"!",x,y,26,ink,true)
    }

    func questMenu() {
        let q=questView.selected.flatMap{Quest.byID[$0]}
        switch questView.page {
        case .contact:
            if let q {questDialogue(q,end:p.journal.ready(q))}
        case .story:
            questList(q)
            buttons.removeAll(keepingCapacity:true)
            if let q {questStory(q)}
        case .result:
            if let q {questResult(q)}
        case .list:
            questList(q)
        }
    }

    private func questList(_ selection:Quest?) {
        let log=p.journal,ids=questIDs,history=questView.history
        frame(tr("quest.journal"),"")
        pill(.quest(.tab(false)),tr(p.classOffer==nil ? "quest.active":"advance.tab",log.active.count),mid-94,519,210,!history,true,47)
        pill(.quest(.tab(true)),tr("quest.done",log.finished.count),mid+139,519,220,history,true,47)
        guard let q=selection,let pos=ids.firstIndex(of:q.id) else {
            let z=b.stage.zone
            light("haze",0x498fcf,mid,346,345,0.36)
            light("sigil",gold,mid,353,173,0.39,p.reduced ? 0:b.clock*0.21)
            art(TownSprite(zone:z,role:0).asset,mid,356,154)
            label(tr(history ? "quest.emptyHistory":"quest.empty"),mid,242,26,gold)
            label(tr("quest.help",tr("camp.name.\(z)"),z*10+1),mid,195,20,white,false,804)
            label(tr("quest.helpBoss"),mid,155,18,blue,false,804)
            pill(.resume,tr("quest.close"),mid,88,226,true,true,48)
            return
        }
        let l=mid-282,r=mid+172,n=QuestView.pageSize,start=pos/n*n
        let green=QuestView.green
        for i in start..<min(ids.count,start+n) {
            guard let job=Quest.byID[ids[i]] else {continue}
            let y=420-Double(i-start)*86,chosen=job.id==q.id
            let ready=log.ready(job),tint=chosen ? gold:ready ? green:0x576e97
            box(l,y,337,76,15,chosen ? 0x5a4865:0x273c62,chosen ? 0x33243e:0x101b36,tint)
            let icon=history ? "checkmark.seal.fill":job.trial != nil ? "sparkles":job.target==nil ? "shippingbox.fill":job.giver.map==nil ? "scope":"crown.fill"
            symbol(icon,l-136,y,30,history || ready ? green:chosen ? gold:blue)
            label(questTitle(job),l+14,y+13,20,chosen ? gold:white,false,229)
            label(history ? questPlace(job.giver):task(job,compact:true),l+14,y-14,16,ready ? green:pale,false,228)
            if chosen {symbol("chevron.right",l+145,y,17,gold)}
            button(.quest(.select(job.id)),l,y,337,76)
        }
        if start>0 {orb(.quest(.select(ids[start-n])),"chevron.left",l-103,85,45)}
        if start+n<ids.count {orb(.quest(.select(ids[start+n])),"chevron.right",l+103,85,45)}
        label("\(pos/n+1) / \((ids.count+n-1)/n)",l,85,19,pale)
        box(r,259,551,403,20,0x263c63,0x111934,0x59749d)
        let npc=q.giver
        light("haze",0x71b7ff,r-203,389,145,0.36)
        art(npc.sprite.asset,r-203,392,107)
        label(questTitle(q),r+45,424,26,gold,false,395)
        label(questKind(q)+"   •   "+tr(npc.sprite.nameKey),r+45,387,19,white,false,392)
        label(questChapter(q),r+45,355,17,pale,false,390)
        fill(r,329,495,1,0x6385b3)
        label(task(q),r,299,22,white,false,505)
        label(questHint(q),r,266,18,log.ready(q) ? green:blue,false,504)
        box(r,200,499,72,14,0x202947,0x141b37,0x495986)
        prizeArt(q,r-204,200,58)
        label(tr("quest.reward"),r-118,201,18,pale,false,106)
        prizeLabels(q,r+84,274)
        if history {orb(.quest(.read),"text.bubble.fill",r,111,54,gold,1);return}
        let go=tr(log.ready(q) || p.classOffer?.id==q.id ? "quest.toNPC":"quest.toMonster")
        let text=b.route?.id==q.id ? tr("quest.guiding"):go
        if let goal=b.questWarpDestination(q) {
            pill(.quest(.guide(q.id)),text,r-158,111,181,false,true,53)
            let warp=log.ready(q) ? tr("quest.warpNPC"):tr("quest.warpField",goal.field)
            if b.warpAllowed() {pill(.quest(.warp(q.id)),warp,r+56,111,217,true,true,53)}
            else {warpShopButton(r+56,111,217)}
            orb(.quest(.read),"text.bubble.fill",r+218,111,54,gold,1)
        } else {
            pill(.quest(.guide(q.id)),text,r-40,111,327,true,true,53)
            symbol("location.fill",r-174,111,22,navy)
            orb(.quest(.read),"text.bubble.fill",r+173,111,54,gold,1)
        }
    }

    private func questChapter(_ q:Quest)->String {
        if let trial=q.trial {return advanceCamp(q.giver.zone)+"   •   Lv. \(trial.level)"}
        let count=Quest.chains[q.giver]?.count ?? 1
        return questPlace(q.giver)+(count>1 ? "   •   \(q.sequence) / \(count)":"")
    }
    private func questDialogue(_ q:Quest,end:Bool) {
        let npc=end ? q.recipient:q.giver
        let tint=[0xffcc78,0x7fffea,0xffbdd7,0xeab3ff,0x90eaff][npc.zone]
        let l=mid-306,r=mid+154,t=p.reduced ? 0:b.clock
        let heading=tr(end ? "quest.submit":"quest.offer")
        frame(heading,questKind(q)+"    •    "+questTitle(q))
        box(l,301,272,310,22,0x3e4068,0x1a1837,tint)
        light("haze",tint,l,308,273,0.4)
        light("sigil",tint,l,311,220,0.48,t*0.18)
        light("ring",tint,l,205,209,0.86,0,0.17)
        art(npc.sprite.asset,l,313,222)
        label(tr(npc.sprite.nameKey),l,177,24,tint,true,230)
        label(end ? questPlace(npc):questChapter(q),l,101,19,tint,false,268)
        box(r,389,584,134,19,0xfffbef,0xffe5bf,0xf5c687)
        let key="quest.\(q.id)."+(end ? "end":"start")
        for (i,line) in tr(key).components(separatedBy:"\n").enumerated() {
            label(line,r,421-Double(i)*33,21,0x392840,false,543)
        }
        label(task(q),r,289,21,white,false,556)
        label(questHint(q),r,258,18,blue,false,556)
        box(r,199,569,68,15,0x30375b,0x131a34,0x6178a1)
        prizeArt(q,r-237,200,56)
        label(tr("quest.reward"),r-141,200,18,pale,false,128)
        prizeLabels(q,r+84,311)
        let enabled = !end || p.canReceive(q)
        if !enabled {
            let reason=q.trial.map{tr("advance.short",($0.fee-p.coins).formatted())} ?? tr("quest.full")
            label(reason,r,146,16,0xffa699,false,545)
        }
        pill(.resume,tr("quest.later"),r-142,100,248)
        let confirm=end ? q.trial.map{tr("advance.pay",$0.fee.formatted())} ?? tr("quest.claim"):tr("quest.accept")
        pill(.quest(.commit(q.id)),confirm,r+142,100,248,true,enabled)
    }

    private func questStory(_ q:Quest) {
        let history=questView.history
        let height=history ? 443.0:251.0
        fill(mid,300,w,h,0x05081c,0.77)
        box(mid,300,731,height,25,0x35476b,0x11162f,0xe9c780)
        for end in history ? [false,true]:[false] {
            let npc=end ? q.recipient:q.giver
            let center=300.0+(history ? (end ? -98:98):0)
            let key="quest.\(q.id)."+(end ? "end":"start")
            label(tr(npc.sprite.nameKey),mid,center+74,21,end ? 0x87ffdc:gold,false,503)
            box(mid,center-17,674,128,17,0xfffaed,0xffe9cc,0xedbd84)
            for (i,line) in tr(key).components(separatedBy:"\n").enumerated() {
                label(line,mid,center+17-Double(i)*34,22,0x37243b,false,640)
            }
        }
        orb(.quest(.back),"xmark",mid+320,300+height/2-40,49)
    }

    // Rewards were already saved by the hand-in. Redrawing this scene or
    // closing it never grants an item or plays the victory cue a second time.
    private func questResult(_ q:Quest) {
        if let trial=q.trial {advanceResult(trial);return}
        let t=p.reduced ? 1.0:max(0,b.clock-questView.resultAt)
        let open=eased(t,0,0.32),pulse=p.reduced ? 0:sin(t*2.7)
        let hue=q.box==nil ? 0xffbf54:0x93cfff
        fill(mid,300,w,h,0x080922,0.5)
        light("haze",0x9451dd,mid,319,880,0.43)
        box(mid,298,635,467,31,0x493a63,0x11152e,0xf3cb7a)
        box(mid,298,621,453,26,0x322955,0x101634,0x93667a)
        light("haze",hue,mid,316,453,0.47)
        light("sigil",hue,mid,317,218+open*42,0.49,t*0.34)
        for sign in [-1.0,1.0] {
            fill(mid+sign*202,480,110,2,gold,0.68)
            send(.panel(16,16,3,0xfff1bb,0xf0a83f,-1),mid+sign*262,480,12,12,1,.pi/4)
        }
        label(tr("quest.success"),mid,481,36,0xffe3a0,true,284)
        label(questTitle(q),mid,439,22,white,true,468)
        for i in 0..<20 {
            let k=Double(i),a=k*2.4+t*0.16
            let radius=106+Double(i%5)*31
            let x=mid+cos(a)*radius,y=313+sin(a)*min(103,radius*0.68)
            light("star",i%2==0 ? gold:0xc3ffff,x,y,13+8*sin(t*4+k),0.79,t*0.54)
        }
        let scale=0.6+open*0.4+(p.reduced ? 0:0.13*sin(open * .pi))
        prizeArt(q,mid,330+pulse*3,138*scale)
        box(mid,217,470,66,19,0x433354,0x211c38,0xb98f64)
        label(tr("quest.paid",questPrize(q)),mid,230,22,0xffe89c,false,430)
        let exp=questView.earnedEXP
        label(exp>0 ? "+\(exp.formatted()) EXP":"EXP MAX",mid,202,19,QuestView.green,false,430)
        if let count=questView.milestone {
            let line=tr("quest.stoneRain",count,tr("camp.name.\(q.giver.zone)"),CampStoneStock.perWave)
            send(.jewel(0),mid-256,164,30,30)
            label(line,mid+14,164,19,0x9efaff,false,494)
        }
        pill(.resume,tr("quest.ok"),mid,questView.milestone==nil ? 128:111,241,true,true,53)
    }
}

extension Game {
    // Show the new job's uniform in the ceremony without changing saved cosmetics.
    private func advanceResult(_ trial:ClassTrial) {
        let t=p.reduced ? 1.0:max(0,b.clock-questView.resultAt)
        let rise=eased(t,0,0.48),beat=p.reduced ? 0:sin(t*2.8)
        let tint=[0,0x79e7ff,0xc4a3ff,0xffce70][trial.tier]
        fill(mid,300,w,h,0x050922,0.81)
        light("haze",tint,mid,313,870,0.42)
        box(mid,303,690,506,34,0x493a65,0x0e122e,0xf6cf82)
        box(mid,303,674,490,29,0x2e2a58,0x0d152f,0xa08259)
        light("haze",tint,mid,328,474,0.67)
        light("sigil",tint,mid,332,227+rise*42,0.61,t*0.24)
        light("ring",gold,mid,251,235+beat*5,0.9,0,0.13)
        for side in [-1.0,1] {
            for i in 0...2 {
                let x=mid+side*(155+Double(i)*22)
                symbol(side<0 ? "chevron.right":"chevron.left",x,337,35-Double(i)*4,i==0 ? gold:tint)
            }
            fill(mid+side*225,497,119,2,gold,0.65)
            symbol("sparkle",mid+side*287,497,19,gold)
            for i in 0..<13 {
                let phase=(Double(i)*0.381+t*0.27).truncatingRemainder(dividingBy:1)
                let x=mid+side*(98+Double((i*53)%194))
                light("star",i%2==0 ? gold:tint,x,221+phase*231,10+Double(i%3)*7,sin(phase * .pi)*0.9,t*0.53)
            }
        }
        label(tr("advance.success"),mid,498,35,0xffe3a7,true,318)
        label("CLASS \(trial.tier)    ›    CLASS \(trial.tier+1)",mid,458,19,tint,true)
        var model=p
        model.looks.wearing=[nil,nil,nil]
        avatar(model,mid-(p.job==0 ? 13:0),250+beat*2,161*(0.74+0.26*rise))
        label(p.classTitle,mid,209,31,gold,true,512)
        label(tr("advance.unlocked",trial.tier+1),mid,170,18,white,false,550)
        pill(.resume,tr("quest.ok"),mid,111,249,true,true,51)
    }
}
