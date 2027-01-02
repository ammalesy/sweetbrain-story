import Foundation

extension Game {
    func alertDot(_ x:Double,_ y:Double) {
        box(x,y,16,16,8,0xff6268,0xe31632,0xffdfd1)
    }

    func pill(_ a:Action,_ text:String,_ x:Double,_ y:Double,_ width:Double,_ hot:Bool=false,_ enabled:Bool=true,_ height:Double=54) {
        let k=enabled ? (hot ? 0xffec9f:0x485882):0x303955
        let j=enabled ? (hot ? 0xffaf48:0x232f53):0x222b46
        box(x,y-3,width,height,17,0x110f24,0x110f24)
        box(x,y,width,height,17,k,j,enabled ? (hot ? 0xfff1bc:0x8398ca):0x495875)
        let icon=menuIcon(a)
        if let id=icon {menuArt(id,x-width/2+27,y,min(41,height-8),enabled ? 1:0.52)}
        label(text,x+(icon==nil ? 0:18),y+1,21,enabled ? (hot ? 0x482231:white):0x8797b4,false,width-(icon==nil ? 15:60))
        if enabled {button(a,x,y,width,height+4)}
    }
    func orb(_ a:Action,_ icon:String,_ x:Double,_ y:Double,_ size:Double,_ col:Int=0xffffff,_ opacity:Double=0.87,enabled:Bool=true) {
        let r=size*(pressed.values.contains(a) ? 0.92:1)
        if let id=menuIcon(a),icon != "plus" {
            send(.panel(88,88,44,0x402043,0x150e2e,0x815142),x,y-3,r,r,opacity)
            send(.panel(88,88,44,0x774d71,0x291e41,0xffdb80),x,y,r,r,opacity)
            menuArt(id,x,y+2,r*0.86)
        } else {
            send(.panel(88,88,44,0x343e68,0x111630,0xb3d0fc),x,y,r,r,opacity)
            symbol(icon,x,y,r*0.49,col)
        }
        if enabled {button(a,x,y,size+8,size+8)}
    }
    func frame(_ title:String,_ subtitle:String) {
        box(mid,301,966,543,30,0x354770,0x10152e,0xd6c8a1,0.99)
        box(mid,301,950,527,24,0x243359,0x121a36,0x52628a)
        label(title,mid-344,517,30,gold,false,207)
        label(subtitle,mid+43,517,19,pale,false,483)
        fill(mid,478,879,1,0x7083a9,0.65)
        orb(.resume,"xmark",mid+423,519,54)
    }
    func heroSelect() {
        sky(Stage(41),0.37+sin(b.clock*0.1)*0.17,true)
        cover(0x281331,0.25)
        let hero=Job.all[selected], accent=hero.hue
        light("haze",0x180e36,mid,520,875,0.58,0,0.35,false,false)
        if accountPanel != nil {
            let text=saves.accountID==nil ? (language == .th ? "เชื่อมบัญชี":"Link account"):(language == .th ? "บัญชี":"Account")
            let width:Double=saves.accountID==nil ? 187:154
            pill(.account,text,w-inset-width/2-7,545,width,false,true,49)
        }
        label(Self.gameTitle,mid,540,56,0xffefc4,true)
        let starX=Double(paint.fetch(.label(Self.gameTitle,56,0xffefc4,true)).width)/4+30
        light("star",gold,mid-starX,543,35,1,b.clock*0.65)
        light("star",gold,mid+starX,543,35,1,-b.clock*0.65)
        let th=language == .th
        let prompt=th ? "เลือกอาชีพ":"Choose a class"
        let header=saves.sharedName.map{ $0+"   •   "+prompt }
            ?? (th ? "เลือกอาชีพ แล้วตั้งชื่อร่วมสำหรับทุกอาชีพ":"Choose a class, then name your hero for all classes")
        label(header,mid,481,23,white,true,765)
        let stride=min(239,(w-inset*2-20)/4),cw=stride-15
        for i in 0...3 {
            let isActive=selected==i,c=Job.all[i].hue,px=mid+(Double(i)-1.5)*stride,py=isActive ? 311.0:303
            let edge=isActive ? gold:0x98acd3
            box(px,py-5,cw,279,22,0x1b1934,0x241734,-1,0.7)
            box(px,py,cw,279,22,isActive ? 0x514167:0x2d395e,0x151b3b,edge,0.97)
            if isActive {box(px,py,cw-9,270,19,0x49375f,0x1b162d,0xe9b666)}
            light("haze",c,px,py+36,217,0.52)
            light("sigil",c,px,py+26,154,0.36,b.clock*0.2)
            light("ring",c,px,py-41,151,0.72,0,0.18)
            let model=profiles[i] ?? Profile(job:i)
            let size=120.0
            avatar(model,px-(i==0 ? 17:0),py-41,size)
            let title=th ? Job.all[i].title:["Blade","Mage","Archer","Assassin"][i]
            label(title,px,py-71,24,white,false,cw-20)
            label(model.classTitle,px,py-104,17,c,false,cw-20)
            if let prof=profiles[i] {
                #if DEBUG
                if prof.debugRates != nil {label("TEST",px+11,py+112,14,gold,true)}
                #endif
                box(px-cw/2+48,py+112,79,31,13,0x17142f,0x17142f)
                label("Lv. \(prof.level)",px-cw/2+48,py+112,16,gold)
            }
            if isActive {symbol("checkmark.seal.fill",px+cw/2-28,py+111,33,gold)}
            button(.job(i),px,py,cw,282)
        }
        box(mid-138,96,628,90,21,0x21284a,0x101732,0x8e94ad,0.96)
        for n in 0...2 {art("skill\(selected*12+n)",mid-399+Double(n)*70,96,61)}
        label(hero.trait,mid-33,110,21,white,false,353)
        let progress=profiles[selected].map{"Lv. \($0.level)   •   Job Lv. \($0.mastery.level)"} ?? (th ? "อาชีพใหม่":"New class")
        label(progress,mid-33,79,17,accent,false,348)
        pill(.start,tr("hero.enter"),mid+326,96,253,true,true,74)
    }
    // The plot, marker coordinates, and atlas hit area all belong to one card.
    struct MiniMap {
        static let panelWidth=286.0
        let frame:CGRect
        let worldWidth,ceiling:Double
        init(_ center:Double,_ battle:Battle,expanded:Bool,rise:Double=0) {
            let height=expanded ? 111.0:87.0
            frame=rect(center,586+rise-height/2,Self.panelWidth,height)
            worldWidth=battle.worldWidth
            if battle.camp != nil {ceiling=CityCamp.top}
            else if let street=battle.stage.street,battle.raid==nil {ceiling=street.summit+145}
            else {ceiling=Stage.ceiling}
        }
        var ground:Double {frame.minY+9}
        var width:Double {250}
        func x(_ px:Double)->Double {frame.midX-width/2+px/worldWidth*width}
        func y(_ py:Double)->Double {ground+4+(py/ceiling).clamped(0,1)*37}
        func point(_ x:Double,_ y:Double)->CGPoint {CGPoint(x:self.x(x),y:self.y(y))}
    }
    private func fieldStatus(_ st:Stage,_ map:MiniMap) {
        let heading=b.camp==nil ? String(format:"%02d  ",st.id)+st.name:tr("camp.name.\(st.zone)")
        let th=language == .th
        var mission:String
        if b.camp != nil {
            mission=st.id==1 ? tr("camp.firstRoute"):String(format:"← %02d   ·   %02d →",st.id-1,st.id)
        } else if b.inSecret && !b.waitingForBoss {mission=tr("secret.name")}
        else if b.waitingForBoss && (b.bossDeadline==nil || b.now()<=0 || (b.bossDeadline ?? 0)<=b.now()) {
            mission=tr("boss.checkTime")
        } else if let until=b.bossDeadline,b.inSecret || st.hasNext || p.finished {
            let left=Int(ceil((until-b.now()).clamped(0,86400)))
            mission=tr("boss.respawn",left/60,left%60)
        } else if let gate=b.gates.first(where:{$0.to>st.id}) {
            let east=gate.foot.x>b.x
            let arrow=gate.foot.y>0 ? (east ? "↗":"↖"):(east ? "→":"←")
            mission=String(format:th ? "ด่าน %02d  ":"Map %02d  ",gate.to)+arrow
        } else if p.finished {mission=th ? "ครบ 50 ด่าน":"50 cleared"}
        else if b.regularKills>=Stage.finalKillGoal {mission=tr("portal.finalBoss")}
        else {mission=(th ? "กำจัด ":"Defeat ")+"\(b.regularKills) / \(Stage.finalKillGoal)"}
        #if DEBUG
        if p.debugRates != nil {mission="TEST  •  "+mission}
        #endif
        let top=map.frame.maxY-16
        if map.frame.height>100 {
            label(heading,mid,top,16,gold,false,259)
            label(mission,mid,top-23,15,0xaaf2ff,false,259)
        } else {
            let tail=min(112,Double(paint.fetch(.label(mission,14,0xaaf2ff,false)).width)/2)
            let width=253-tail
            let title=min(width,Double(paint.fetch(.label(heading,16,gold,false)).width)/2)
            label(heading,mid-130+title/2,top,16,gold,false,width)
            label(mission,mid+130-tail/2,top,14,0xaaf2ff,false,tail)
        }
    }
    var partyMapPoint:CGPoint? {
        guard let ally=b.ally,b.camp==nil,!ally.summon,ally.hp>0 else {return nil}
        return mapPanel.point(ally.x,ally.y)
    }
    var mapPanel:MiniMap {
        let expanded=b.camp==nil && (b.inSecret || b.waitingForBoss || b.enemies.contains{
            $0.boss && (b.bossInView($0) || ($0.revealed && abs($0.x-b.x)<=900))
        })
        return MiniMap(mid,b,expanded:expanded,rise:hudRise)
    }
    // Keep rows aligned, but expand only the row with extra information.
    enum SidebarRow:Int {case watch,duo,quests,hunt}
    func sidebarFrame(_ row:SidebarRow)->CGRect {
        let width:Double
        switch row {
        case .watch,.hunt:width=136
        case .duo:width=activeParty != nil && b.camp==nil && b.ally != nil ? 210:
            (activeParty != nil || friends.remaining>0 ? 196:136)
        case .quests:width=p.journal.latest != nil ? 196:136
        }
        let y=462+hudRise-(b.raid != nil && row == .hunt ? 54:Double(row.rawValue)*54)
        return rect(inset+width/2,y,width,46)
    }
    private func partyHUD() {
        let frame=sidebarFrame(.duo),y=frame.midY
        let mint=0x93fff3
        box(frame.midX,y,frame.width,frame.height,14,0x23526a,0x102440,0x70dcd5,0.96)
        guard let member=partyMemberName else {
            symbol("person.2.fill",inset+22,y,23,mint)
            if friends.remaining>0 {
                label("Duo",inset+65,y,18,white,true,52)
                label(friends.exhausted ? (language == .th ? "พรุ่งนี้":"Tomorrow"):friends.timer,frame.maxX-55,y,16,gold,true,88)
            } else {
                label("Duo",frame.midX,y,18,white,true,58)
                symbol("plus.circle.fill",frame.maxX-20,y,19,mint)
            }
            button(.party,frame.midX,y,frame.width,frame.height)
            return
        }
        let recall=b.camp==nil && (b.ally?.hp ?? 0)>0
        let info=frame.width-(recall ? 92:48)
        label(member,inset+info/2,y+10,16,white,true,info-12)
        if let ally=b.ally {
            label("HP",inset+16,y-10,12,0x8dfada,true,20)
            bar(ally.hp/ally.maxHP,inset+42,y-10,32,11,0x38db9a)
            label("MP",inset+71,y-10,12,0x88d8ff,true,20)
            bar(ally.mp/ally.maxMP,inset+98,y-10,32,11,0x388cff)
        } else {label(language == .th ? "รอข้อมูลตัวละคร":"Waiting for hero",inset+info/2,y-10,14,pale,true,info-10)}
        button(.party,inset+info/2,y,info,frame.height)
        if recall {
            let x=frame.maxX-69
            box(x,y,39,37,12,0x267d95,0x173c62,0x77ffed)
            symbol("megaphone.fill",x,y,24,mint)
            button(.recallParty,x,y,44,46)
        }
        disbandButton(frame.maxX-24,y,44,37)
    }
    private func minimap(_ st:Stage,_ boss:Foe?,nearBoss:Bool) {
        let map=mapPanel,frame=map.frame
        box(mid,frame.midY,frame.width,frame.height,17,0x23385c,0x0b1530,0x869fc6,0.94)
        if let f=boss,nearBoss {
            let state=f.flight != nil ? "   •   "+tr("boss.flight"):f.fury ? "   •   ATK SPD ×2":""
            let recovery=f.recovering ? "   •   "+tr("boss.recovery"):""
            let charging=f.species==Species.axiom && f.cast>0
            let caption=charging ? f.info.name+" • "+tr("hunt.pattern.\(f.pattern.rawValue)"):f.info.name+state+recovery
            label(caption,mid,frame.maxY-16,17,charging ? gold:f.recovering ? 0x78ffc3:f.fury ? 0xff985f:white,true,259)
            bar(f.hp/f.full,mid,frame.maxY-39,256,18,0xe73261)
            label("HP  \(Int(ceil(f.hp)).formatted()) / \(Int(f.full).formatted())",mid,frame.maxY-39,13,white,true,245)
        } else {fieldStatus(st,map)}
        fill(mid,frame.minY+57,250,1,0x91b4da,0.42)
        for ledge in b.ledges {
            fill(map.x(ledge.x),map.y(ledge.y)-3,ledge.w/map.worldWidth*map.width,1.4,0x91accb,0.83)
        }
        fill(mid,map.ground,252,1.4,0x9cb7d1)
        if let rain=b.camp?.stoneRain {campStoneHUD(rain,map)}
        for gate in b.gates {
            symbol("diamond.fill",map.x(gate.foot.x),map.y(gate.foot.y),10,(b.camp==nil ? gate.to>st.id:gate.to==st.id) ? 0x79f6ff:0xdba9ff)
        }
        if let f=boss,f.revealed {
            symbol("crown.fill",map.x(f.x),min(map.y(f.y)+12,frame.minY+47),19,0xff768b)
        }
        let residents=b.camp?.people.map(\.foot) ?? (b.inSecret ? []:[b.traveler.foot])
        for (i,npc) in residents.enumerated() {
            let address=b.camp==nil ? QuestNPC(field:st.id):QuestNPC(st.zone,i)
            let q=p.contact(address)
            let color=q.map{p.journal.ready($0) ? 0x57ffcf:gold} ?? 0x87ffac
            symbol(q==nil ? "bubble.left.fill":"diamond.fill",map.x(npc.x),min(map.y(npc.y)+4,frame.minY+49),q==nil ? (b.camp==nil ? 14:10):15,color)
        }
        if let city=b.camp {
            symbol("diamond.fill",map.x(city.qa.x),map.ground+11,15,0xe0a2ff)
        }
        if let camp=b.camp,town.city===camp,town.online {
            // Use the rendered world position, even for guests off camera.
            // The gold local dot goes on top, leaving a rim at a shared spawn.
            for visitor in town.guests {
                let point=map.point(visitor.x,visitor.y)
                box(point.x,point.y,13,13,7,0xff444e,0xea102b,0xffc8bd)
            }
        }
        if let point=partyMapPoint {
            // A red rim remains visible when both markers occupy the same spot.
            box(point.x,point.y,14,14,7,0xff444e,0xea102b,0xffc8bd)
        }
        symbol("circle.fill",map.x(b.x),map.y(b.y),10,gold)
        button(.menu(.atlas),mid,frame.midY,frame.width,frame.height)
    }
    private func heroStatus() {
        let x=inset+141
        box(x,539,290,94,24,0x253560,0x131735,0xb6c0da,0.95)
        light("haze",p.hero.hue,x-100,540,84,0.56)
        hudHead(p,x-99,541)
        label("\(p.displayName)  Lv. \(p.level)    Job \(p.mastery.level)",x+33,566,18,white,false,207)
        bar(b.hp/p.maxHP,x+37,539,185,19,0xf64b70)
        label("\(Int(ceil(b.hp))) / \(Int(p.maxHP))",x+37,539,14,white,true)
        bar(b.mp/p.maxMP,x+37,516,185,15,0x38bde8)
        label("MP  \(Int(b.mp))",x+37,516,13,white,true)
        if b.raid==nil {button(.menu(.stats),x,541,286,94)}
        if p.points>0 {box(x-129,502,35,32,15,0xffe673,0xffa22f);label("+",x-129,502,25,navy)}
    }
    var nearbyQuest:Quest? {
        b.nearbyQuestNPC.flatMap{p.contact($0,preferred:b.focusedHandIn)}
    }

    // Place prompts after the HUD has registered its touch targets. At a map
    // edge, prefer moving up over moving away from the door or the speaker.
    private func fieldPrompt(_ action:Action,_ text:String,_ symbolName:String,_ foot:Joint,
                             _ clearance:Double,_ top:Int,_ base:Int,_ edge:Int,_ ink:Int) {
        let labelWidth=Double(paint.fetch(.label(text,17,ink,false)).width)/2
        let width=(labelWidth+39).clamped(108,164),half=width/2
        let anchor=foot.x-b.cam
        let left=inset+half+4,limit=right-half-4
        let start=anchor.clamped(left,limit)
        let ceiling=445+hudRise
        let bottomY=(145+foot.y-b.camY+clearance+32).clamped(bottom+32,ceiling)
        var frame=rect(start,bottomY,width,48),cost=Double.infinity
        let occupied=buttons.compactMap { hit -> CGRect? in
            // The actor itself remains tappable; the floating button takes priority.
            switch hit.action {
            case .speak,.town(.view):return nil
            // Keep the gate anchored even when AUTO or a tappable pet is behind it.
            case .toggleHunt where action == .warp, .petBreath where action == .warp:return nil
            case .daily(.meetQA) where hit.bounds.height>100:return nil
            default:return hit.bounds.insetBy(dx:-4,dy:-4)
            }
        }.sorted{$0.minY<$1.minY}
        var centers=[start]
        for r in occupied where r.maxY>=bottomY-24 && r.minY<=ceiling+24 {
            if r.minX-half>=left {centers.append(r.minX-half-1)}
            if r.maxX+half<=limit {centers.append(r.maxX+half+1)}
        }
        for cx in centers {
            var candidate=rect(cx,bottomY,width,48)
            for r in occupied where candidate.intersects(r) {candidate.origin.y=r.maxY+1}
            guard candidate.midY<=ceiling else {continue}
            let distance=abs(cx-start)*1.3+candidate.midY-bottomY
            if distance<cost {frame=candidate;cost=distance}
            if cost==0 {break}
        }
        let x=frame.midX,y=frame.midY
        let tail=anchor.clamped(frame.minX+18,frame.maxX-18)
        box(x,y-3,width,37,16,0x151128,0x151128,-1,0.87)
        send(.panel(16,16,3,base,base,edge),tail,y-16,15,15,1,.pi/4)
        box(x,y,width,37,16,top,base,edge)
        symbol(symbolName,frame.minX+19,y,18,ink)
        label(text,x+11,y,17,ink,false,width-36)
        button(action,x,y,width,48)
    }

    private func fieldPrompts(_ contact:Quest?) {
        if let q=contact {
            let ready=p.journal.ready(q),npc=ready ? q.recipient:q.giver
            let foot=b.camp.map{$0.people[npc.role].foot} ?? b.traveler.foot
            let height=max(npc.sprite.height,HeroPose.height)+(npc.sprite.performer ? 21:0)
            fieldPrompt(.quest(.meet(q.id)),tr(ready ? "quest.submit":"quest.accept"),
                        ready ? "checkmark.seal.fill":"scroll.fill",foot,height,
                        ready ? 0xb1ffea:0xffefaf,ready ? 0x56d8bd:0xffbb52,ready ? 0xe0fff4:0xfff4be,navy)
        }
        if let city=b.camp,b.nearQA {
            fieldPrompt(.daily(.meetQA),tr("daily.title"),"scroll.fill",Joint(city.qa.x,0),
                        TownSprite.humanHeight,0x9053cc,0x4b267a,0xe2b1ff,white)
        }
        if let gate=b.nearGate {
            let title:String
            if gate.passage == .entrance {title=tr("secret.enter")}
            else if gate.passage == .exit {title=tr("secret.return",b.stage.id)}
            else if b.camp != nil {title=tr(gate.to==b.stage.id ? "camp.enter":"camp.return",gate.to)}
            else if let first=gate.campMap {title=tr("camp.name.\(Stage(first).zone)")}
            else {title=tr("gate.warp",gate.to)}
            fieldPrompt(.warp,title,"arrow.up.forward.circle.fill",gate.foot,119,
                        0x9af6ff,0x4cc5ee,0xdaffff,navy)
        }
    }

    private func fieldShortcuts() {
        let available=right-mapPanel.frame.maxX-8
        let cell=min(54,available/5),diameter=cell-8,y=559+hudRise
        let pitch=min(60,(available-cell)/4)
        let x=right-cell/2
        raidShortcut(x-4*pitch,y,diameter)
        orb(.menu(.atlas),"map.fill",x-3*pitch,y,diameter)
        orb(.menu(.bag),"bag.fill",x-2*pitch,y,diameter)
        orb(.menu(.shop),"cart.fill",x-pitch,y,diameter)
        let r=pressed.values.contains(.menu(.more)) ? 42.0:diameter
        send(.panel(88,88,44,0x402043,0x150e2e,0x815142),x,y-3,r,r)
        send(.panel(88,88,44,0x634779,0x261d43,0xffdb80),x,y,r,r)
        for i in 0..<4 {
            let dx=i%2==0 ? -0.133:0.133,dy=i<2 ? 0.133:-0.133
            let tile=Ink.panel(22,22,6,i==1 ? 0xcaffff:0xfff7bc,i==1 ? 0x53ddec:0xffb342,-1)
            send(tile,x+dx*r,y+dy*r,r*0.213,r*0.213,1,i==1 ? .pi/4:0)
        }
        button(.menu(.more),x,y,cell,cell)
        if saves.firstPurchase(.starter,job:p.job) {starterShortcut(x,y-65)}
        if friends.hasAlerts || checkInDue || petsDue {alertDot(x+16,y+16)}
    }

    static let moreItems:[(action:Action,title:String,icon:String)]=[
        (.menu(.stats),"stats.title","person.fill"),
        (.menu(.skills),"menu.skills","sparkles"),
        (.menu(.album),"menu.cards","book.closed.fill"),
        (.menu(.events),"walk.menu","figure.walk"),
        (.menu(.friends),"menu.friends","person.2.fill"),
        (.menu(.ranking),"menu.ranking","trophy.fill"),
        (.duel(.open),"menu.duel","shield.fill"),
        (.menu(.bestiary),"hunt.title","book.fill"),
        (.menu(.equipmentBook),"equipment.title","books.vertical.fill"),
        (.menu(.pets),"pet.title","pawprint.fill"),
        (.menu(.patches),"patch.title","newspaper.fill"),
        (.menu(.pause),"menu.settings","gearshape.fill")
    ]

    func moreMenu() {
        // Cover the whole viewport, including the extra height of an iPad.
        buttons.removeAll(keepingCapacity:true)
        cover(0x000000,0.77)
        label(tr("menu.more"),mid,527,29,gold,true)
        fill(mid-180,527,171,1,0xffdb87,0.46)
        fill(mid+180,527,171,1,0xffdb87,0.46)
        orb(.resume,"xmark",right-27,559+hudRise-panelOffset,46)
        let columns=4
        for (i,item) in Self.moreItems.enumerated() {
            let x=mid+Double(i%columns)*156-234,y=412-Double(i/columns)*138
            let isFriend=item.action == .menu(.friends)
            if item.action == .menu(.events) {
                eventIcon(x,y+15,78)
                if checkInDue {alertDot(x+28,y+43)}
            } else if item.action == .menu(.pets) {
                box(x,y+15,78,78,39,0x8662b4,0x220f44,0xffdb80)
                drawPet(p.activePet ?? .husky,x,y-9,49,1,b.clock)
                if petsDue {alertDot(x+28,y+43)}
            } else {
                orb(item.action,item.icon,x,y+15,78,isFriend ? 0x8ffff2:gold,1,enabled:false)
            }
            label(tr(item.title),x,y-43,19,white,true,144)
            if isFriend && friends.hasAlerts {alertDot(x+28,y+43)}
            if item.action == .menu(.skills) && p.mastery.points>0 {
                box(x+31,y+41,52,25,12,0x664321,0x321f16,0xf8c371)
                label("+\(p.mastery.points)",x+31,y+41,16,gold,true,44)
            }
            button(item.action,x,y,148,122)
        }
    }

    func hud() {
        let st=b.stage
        shifted(hudRise) {heroStatus()}
        if let raid=b.raid {
            if raid.countdown==nil {buffStrip();combatPad()}
            raidHUD(raid);return
        }
        let boss=b.enemies.first{$0.boss}
        let nearBoss=boss.map{b.bossInView($0) || ($0.revealed && abs($0.x-b.x)<=900)} ?? false
        minimap(st,boss,nearBoss:nearBoss)
        let bossWidth=min(407,w-2*inset-40)
        if let f=boss,nearBoss,f.cast>0,f.species != Species.axiom {
            label("\(f.info.attack)  •  \(f.pattern.name)",mid,443+hudRise,21,0xffcc8d,true,bossWidth)
        }
        fieldShortcuts()
        buffStrip()
        let questContact=nearbyQuest
        partyHUD()
        questHUD()
        combatPad()
        if b.camp != nil {townBar()}
        shifted(barOffset) {experienceBars()}
        let auto=sidebarFrame(.hunt),combo=b.window>0 && b.combo>=3
        if combo {
            label("\(b.combo)  COMBO",auto.maxX+81,auto.midY,22,gold,true,146)
        }
        if questContact != nil || b.nearGate?.passage != nil || b.camp != nil {
            if b.messageTime>0 && b.banner<=0 {label(b.message,mid,410+hudRise,18,gold,true,401)}
        } else if b.messageTime>0 {
            label(b.message,mid,bottom+27,18,gold,true,401)
        } else if p.bag.count==Profile.bagLimit && !p.piles.isEmpty {
            label(tr("bag.groundLoot"),mid,bottom+27,18,gold,true,420)
        } else if st.id==1 && b.age<8 {
            label("กดโจมตีค้างเพื่อทำคอมโบ  •  ↑ กระโดด  •  ลากจอยลงเพื่อลงจากแท่น",mid,bottom+28,18,white,true,432)
        }
        if b.banner>0 && b.cardDrops.current==nil {label(b.skillName,mid,411+hudRise,30,p.hero.hue,true)}
        if let f=boss,f.revealed,f.escaping || f.recovering || f.flight != nil,(f.x<b.cam+20 || f.x>b.cam+w-20) {
            let dir=f.x<b.x
            let heading=(dir ? "◀   ":"")+f.info.name+(dir ? "":"   ▶")
            if f.recovering && !nearBoss {
                // Leave the map visible while the player follows a distant boss.
                bar(f.hp/f.full,mid,439+hudRise,bossWidth,30,0x148567)
                let health="\(Int(ceil(f.hp)).formatted()) / \(Int(f.full).formatted())"
                label(heading+"    "+health+"    "+tr("boss.recovery"),mid,439+hudRise,17,0x98ffda,true,bossWidth-18)
            } else if f.cast<=0 {
                box(mid,438+hudRise,234,36,17,0x592442,0x271633,0xff8798)
                label(heading,mid,438+hudRise,18,0xffefc4)
            }
        } else if let target=b.nearest(5000,visibleOnMap:true),target.x<b.cam+22 || target.x>b.cam+w-22 {
            let dir=target.x<b.x
            label(dir ? "◀  ศัตรู":"ศัตรู  ▶",dir ? auto.maxX+(combo ? 205:53):right-53,dir ? auto.midY:382+hudRise,18,gold,true)
        }
        // The last prompt (warp) draws on top and wins reverse-order hit testing.
        let firstPrompt=buttons.count
        fieldPrompts(questContact)
        if let city=b.camp {campDialogue(city,avoiding:buttons[firstPrompt...].map(\.bounds))}
    }
    private func experienceBars() {
        let base=p.balanceXP,job=p.mastery
        let baseY=21.0,jobY=7.5,width=w-32
        if base<0 {
            let fill=min(1,max(0.01,-Double(base)/Double(max(1,p.need))))
            let length=width*fill
            bar(fill,mid,baseY,width,13,0xff2044)
            light("haze",0xff1039,16+length/2,baseY,max(45,length*1.2),p.reduced ? 0.5:0.62+0.18*sin(b.clock*4),0,35/max(45,length*1.2))
            label("\(base.formatted()) EXP",b.camp==nil ? mid:stickCenter.x,38,15,0xff7e90,true,b.camp==nil ? 264:188)
        } else {
            bar(p.need==0 ? 1:Double(base)/Double(p.need),mid,baseY,width,13,0xffcf61)
        }
        bar(job.need==0 ? 1:Double(job.xp)/Double(job.need),mid,jobY,width,13,0x57e5ff)
        // Match bar()'s two-point inset. Keep the lower-edge ticks visible over both fills.
        let track=width-4
        for i in 1...4 {
            let x=mid-track/2+track*Double(i)/5
            for y in [baseY,jobY] {
                fill(x,y-3,3.5,6,navy,0.55)
                fill(x,y-3.5,1.8,5,white,0.96)
            }
        }
    }
    // Both modes share the same safe-area offsets, art and touch bounds.
    func combatPad(_ fighter:DuelFighter?=nil) {
        let low=min(bottom+68,103)
        let primarySize=102.0,skillSize=66.0
        let jumpX=right-62,attackX=jumpX-120
        // Align the last skill with the edge of Jump. Dash and potions share the skill columns.
        let lastSkillX=jumpX+(primarySize-skillSize)/2,spacing=81.0
        let firstSkillX=lastSkillX-3*spacing
        let skillY=low+105,potionY=skillY+85
        drawStick(fighter?.canDescend ?? b.canDescend)
        quickPotion(2,firstSkillX,potionY,locked:fighter != nil)
        quickPotion(3,firstSkillX+spacing,potionY,locked:fighter != nil)
        quickPotion(0,lastSkillX-spacing,potionY,locked:fighter != nil)
        quickPotion(1,lastSkillX,potionY,locked:fighter != nil)
        if fighter==nil && b.camp==nil {
            let frame=sidebarFrame(.hunt),auto=b.hunter.enabled
            let x=frame.midX,y=frame.midY
            box(x,y,frame.width,frame.height,14,auto ? 0x47eebb:0x354776,auto ? 0x159b85:0x131d3a,auto ? 0xbaffea:0x92adae,0.96)
            symbol(auto ? "pause.fill":"play.fill",frame.minX+22,y,17,auto ? navy:0x83ffe1)
            label("AUTO",x,y,17,auto ? navy:white,false,61)
            box(frame.maxX-20,y,10,10,5,auto ? navy:0x8299bc,auto ? navy:0x42516e,auto ? 0xbaffea:0x94accb)
            button(.toggleHunt,x,y,frame.width,frame.height)
        }
        orb(.jump,"arrow.up",jumpX,low,primarySize)
        orb(.evade,"forward.fill",firstSkillX,low,68,0x95edff)
        let dodge=fighter?.dodge ?? b.dodge
        if dodge>0 {label(String(format:"%.1f",dodge),firstSkillX,low,20,white,true)}
        for i in 0...4 {
            if i==0,fighter==nil,b.nearQA,b.camp?.nearby(b.x,b.y)==nil {
                light("haze",0xba66fc,attackX,low,145,0.65)
                orb(.daily(.meetQA),"bubble.left.fill",attackX,low,primarySize,0xe3b7ff)
                label(tr("camp.talk"),attackX,low-30,16,white,true,82)
                continue
            }
            if i==0,fighter==nil,let city=b.camp,let person=city.nearby(b.x,b.y) {
                light("haze",city.tint,attackX,low,147,0.64)
                orb(.speak(person),"bubble.left.fill",attackX,low,primarySize,city.tint,0.93)
                label(tr("camp.talk"),attackX,low-30,16,white,true,76)
                continue
            }
            let px=i==0 ? attackX:firstSkillX+Double(i-1)*spacing
            let py=i==0 ? low:skillY,diam=i==0 ? primarySize:skillSize
            let action:Action=i==0 ? .hit:.skill(i-1)
            let size=diam*(pressed.values.contains(action) ? 0.92:1)
            let id=duel?.local.slots[i] ?? b.slotID(i)
            if id<0 {
                orb(.menu(.skills),"plus",px,py,diam,pale,0.62,enabled:fighter==nil && b.raid==nil)
                continue
            }
            let skill=p.skill(id),cd=fighter?.cooldown[id] ?? b.remaining(id)
            let ready=cd<=0 && (fighter?.mp ?? b.mp)>=Double(skill.mp)
            if ready {light("haze",p.hero.hue,px,py,size*1.47,0.58)}
            send(.panel(120,120,60,0x251835,0x0d1029,ready ? (id==0 ? gold:Skill.card(id) ? skill.color:white):0x9ca5ba),px,py,size,size)
            skillIcon(skill,px,py,size-8,ready ? 1:0.41)
            if !ready {
                let time=cd>0 ? String(format:"%.1f",ceil(cd*10)/10):"MP"
                label(time,px,py,i==0 ? 29:19,white,true)
            }
            let touchSize=diam+(i==0 ? 8:6)
            button(action,px,py,touchSize,touchSize)
        }
    }
    func pause() {
        if let options=autoDraft {autoMenu(options);return}
        #if DEBUG
        if let draft=adminDraft {adminPanel(draft);return}
        #endif
        settings()
    }
    func summary() {
        let win=b.screen == .clear,finish=win && b.stage.id==50
        box(mid,302,752,475,30,0x35416a,0x11142c,0xf5d29a)
        light("haze",win ? gold:0xa587ff,mid,436,386,0.4)
        light("sigil",win ? gold:0x9785ff,mid,443,166,0.55,b.clock*0.42)
        avatar(p,mid,387,110)
        label(finish ? Self.gameTitle+"  •  ครบ 50 แมป":win ? "ผ่านด่านแล้ว!":"พลังชีวิตหมด",mid,343,34,gold,true)
        label("\(b.stage.name)    •    \(b.killed) ตัว    •    \(b.exp) EXP    •    \(b.gold) G",mid,292,21,white)
        label("อุปกรณ์ \(b.found.count) ชิ้น    •    Lv. \(p.level)    •    แต้มสถานะ \(p.points)",mid,250,19,blue)
        if !win && b.deathLoss>0 {
            label("−\(b.deathLoss.formatted()) EXP   •   คงเหลือ \(p.balanceXP.formatted()) EXP",mid,208,20,0xff8195,true)
        } else if let id=b.foundLook {
            art("look\(id)",mid-150,207,52)
            label("แฟชั่นใหม่   •   "+Wardrobe.names[id],mid+26,208,21,Wardrobe.colors[id/3])
        } else if let g=b.found.max(by:{$0.score<$1.score}) {label("\(g.tier)    \(g.name(for:p.job))   Lv. \(g.level)",mid,208,20,g.color)}
        pill(.menu(.bag),"กระเป๋า",mid-235,131,188)
        pill(.menu(.stats),"สถานะ",mid-26,131,186)
        pill(win ? .next:.again,finish ? "เลือกแมป":win ? "แมปถัดไป  ›":"ลองอีกครั้ง",mid+202,131,232,true)
    }
}
