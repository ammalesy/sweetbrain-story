import Foundation

enum QuestAction:Equatable {
    case meet(Int),commit(Int),tab(Bool),select(Int),read(Bool),back
}
struct QuestView {
    enum Page:Equatable {case list,contact,story(Bool)}
    var selected:Int?
    var history=false
    var page=Page.list
    static let pageSize=4
}

extension Game {
    private var questIDs:[Int] {
        Array((questView.history ? p.journal.finished:p.journal.active).reversed())
    }
    func questAction(_ action:QuestAction) {
        guard duel==nil else {return}
        if case .meet(let id)=action {
            guard b.screen == .field,let npc=b.nearbyQuestNPC,p.journal.interaction(npc)?.id==id else {return}
            questView=QuestView(selected:id,page:.contact)
            last = .field;b.screen = .quests;b.camp?.speaking=nil
            clear();b.play(.tap);return
        }
        guard b.screen == .quests else {return}
        switch action {
        case .meet:return
        case .commit(let id):
            guard questView.page == .contact,questView.selected==id,let q=Quest.byID[id],
                  let npc=b.nearbyQuestNPC else {return}
            let sending=p.journal.ready(q)
            guard b.p.transact(q,at:npc) else {return}
            saves.write(p)
            b.toast(sending ? tr("quest.paid",questPrize(q)):tr("quest.accepted",questTitle(q)))
            b.screen = .field;last = .field
            clear();b.play(sending ? .loot:.tap);return
        case .tab(let history):
            guard questView.page == .list else {return}
            questView.history=history;questView.selected=questIDs.first
        case .select(let id):
            guard questView.page == .list,questIDs.contains(id) else {return}
            questView.selected=id
        case .read(let end):
            guard questView.page != .contact,let id=questView.selected,questIDs.contains(id),
                  !end || questView.history else {return}
            questView.page = .story(end)
        case .back:
            guard case .story=questView.page else {return}
            questView.page = .list
        }
        clear();b.play(.tap)
    }

    private func questTitle(_ q:Quest)->String {tr("quest.\(q.id).title")}
    private func questKind(_ q:Quest)->String {
        tr(q.target==nil ? "quest.delivery":q.giver.map==nil ? "quest.hunt":"quest.boss")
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
        case .potion(let id,let amount):return tr("quest.potion",id==2 ? "HP":"MP",amount)
        case .gold(let coins):return "\(coins.formatted()) G"
        case .box(let box):return questBoxName(box)
        }
    }
    private func prizeArt(_ q:Quest,_ x:Double,_ y:Double,_ size:Double) {
        switch q.prize {
        case .potion(let id,_):art("potion\(id)",x,y,size)
        case .gold:send(.walkIcon(4),x,y,size,size)
        case .box(let box):send(.walkIcon(box.item.icon),x,y,size,size)
        }
    }
    private func task(_ q:Quest,compact:Bool=false)->String {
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
    private func questHint(_ q:Quest)->String {
        if let id=q.target,!p.journal.ready(q),!p.journal.finished.contains(q.id) {
            return tr("quest.maps",MonsterCard(id:id).maps)
        }
        return tr(q.target==nil ? "quest.destination":"quest.turnIn",questPlace(q.recipient),tr(q.recipient.sprite.nameKey))
    }

    // The tracker always follows acceptance order. Browsing older entries
    // never pins one over the latest job or changes an objective.
    func questHUD(_ contact:Quest?) {
        let latest=p.journal.latest
        let full=latest != nil,wide=full ? 234.0:134.0
        let x=inset+wide/2,y=max(355,bottom+319)
        let ready=latest.map{p.journal.ready($0)} ?? false
        let color=ready ? 0x72ffda:gold
        box(x,y,wide,56,15,0x313957,0x11162e,ready ? color:0xc49967,0.91)
        symbol("scroll.fill",inset+24,y,27,color)
        symbol("chevron.right",inset+wide-16,y,15,pale)
        if let q=latest {
            label(questTitle(q),x+9,y+11,17,color,false,157)
            label(task(q,compact:true),x+9,y-11,15,white,false,162)
            if q.target != nil {
                let progress=Double(p.journal.progress(q))/Double(q.required)
                if progress>0 {fill(inset+18+99*progress,y-26,198*progress,3,color)}
            }
        } else {
            label(tr("quest.menu"),x+9,y,19,gold,false,65)
        }
        button(.menu(.quests),x,y,wide,58)
        if let q=contact {
            let turnIn=p.journal.ready(q)
            let npc=turnIn ? q.recipient:q.giver
            let name=tr(npc.sprite.nameKey)
            let text=tr(turnIn ? "quest.giveTo":"quest.talkTo",name)
            let promptY=b.nearGate==nil ? max(55,bottom+29):bottom+147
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
            if let q {questDialogue(q,end:p.journal.ready(q),replay:false)}
        case .story(let end):
            if let q {questDialogue(q,end:end,replay:true)}
        case .list:
            questList(q)
        }
    }

    private func questList(_ selection:Quest?) {
        let log=p.journal,ids=questIDs,history=questView.history
        frame(tr("quest.journal"),"")
        pill(.quest(.tab(false)),tr("quest.active",log.active.count),mid-94,519,210,!history,true,47)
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
        let green=0x7fffd5
        for i in start..<min(ids.count,start+n) {
            guard let job=Quest.byID[ids[i]] else {continue}
            let y=420-Double(i-start)*86,chosen=job.id==q.id
            let ready=log.ready(job),tint=chosen ? gold:ready ? green:0x576e97
            box(l,y,337,76,15,chosen ? 0x5a4865:0x273c62,chosen ? 0x33243e:0x101b36,tint)
            let icon=history ? "checkmark.seal.fill":job.target==nil ? "shippingbox.fill":job.giver.map==nil ? "scope":"crown.fill"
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
        label(questPlace(npc),r+45,355,17,pale,false,390)
        fill(r,329,495,1,0x6385b3)
        label(task(q),r,299,22,white,false,505)
        label(questHint(q),r,266,18,log.ready(q) ? green:blue,false,504)
        box(r,200,499,72,14,0x202947,0x141b37,0x495986)
        prizeArt(q,r-204,200,58)
        label(tr(history ? "quest.earned":"quest.reward"),r-118,201,18,pale,false,106)
        label(questPrize(q),r+84,201,21,gold,false,274)
        pill(.quest(.read(false)),tr("quest.read"),r,111,305,true,true,52)
    }

    private func questDialogue(_ q:Quest,end:Bool,replay:Bool) {
        let npc=end ? q.recipient:q.giver
        let tint=[0xffcc78,0x7fffea,0xffbdd7,0xeab3ff,0x90eaff][npc.zone]
        let l=mid-306,r=mid+154,t=p.reduced ? 0:b.clock
        let heading=tr(replay ? (end ? "quest.outro":"quest.intro"):(end ? "quest.submit":"quest.offer"))
        frame(heading,questKind(q)+"    •    "+questTitle(q))
        box(l,301,272,310,22,0x3e4068,0x1a1837,tint)
        light("haze",tint,l,308,273,0.4)
        light("sigil",tint,l,311,220,0.48,t*0.18)
        light("ring",tint,l,205,209,0.86,0,0.17)
        art(npc.sprite.asset,l,313,222)
        label(tr(npc.sprite.nameKey),l,177,24,tint,true,230)
        label(questPlace(npc),l,101,19,tint,false,268)
        box(r,389,584,134,19,0xfffbef,0xffe5bf,0xf5c687)
        let key="quest.\(q.id)."+(end ? "end":"start")
        for (i,line) in tr(key).components(separatedBy:"\n").enumerated() {
            label(line,r,421-Double(i)*33,21,0x392840,false,543)
        }
        label(task(q),r,289,21,white,false,556)
        label(questHint(q),r,258,18,blue,false,556)
        box(r,199,569,68,15,0x30375b,0x131a34,0x6178a1)
        prizeArt(q,r-237,200,56)
        label(tr(replay && questView.history ? "quest.earned":"quest.reward"),r-141,200,18,pale,false,128)
        label(questPrize(q),r+84,200,21,gold,false,311)
        if replay {
            pill(.quest(.back),tr("quest.back"),questView.history ? r-142:r,102,248)
            if questView.history {pill(.quest(.read(!end)),tr(end ? "quest.intro":"quest.outro"),r+142,102,248,true)}
        } else {
            let enabled = !end || p.canReceive(q)
            if !enabled {label(tr("quest.full"),r,146,16,0xffa699,false,545)}
            pill(.resume,tr("quest.later"),r-142,100,248)
            pill(.quest(.commit(q.id)),tr(end ? "quest.claim":"quest.accept"),r+142,100,248,true,enabled)
        }
    }
}
