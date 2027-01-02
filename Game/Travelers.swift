import Foundation

enum Language:String,CaseIterable {
    case th,en
    static let preference="sbs.language"
    func resources(_ art:URL)->Bundle {
        // The test executable reads the same lproj directories as the iOS bundle.
        let url=art.deletingLastPathComponent().appendingPathComponent(rawValue+".lproj")
        return Bundle(url:url) ?? Bundle.main
    }
}

struct Traveler {
    let sprite:TownSprite
    let foot:Joint
    let zone:Int
    let lines:[Int]
    private(set) var line:Int
    private(set) var next=10.0
    var tint:Int {[0xffbe7e,0xafffe7,0xffda67,0xcaf0ff,0xd4b5ff][zone]}

    init(_ stage:Stage,at position:Joint) {
        zone=stage.zone
        foot=position
        sprite=TownSprite(zone:zone,role:7,mountainGuide:(27...30).contains(stage.id))
        // Local guides introduce a landmark before the shared dialogue pool.
        let localGuide=(1...3).contains(stage.zone)
        let greeting=localGuide ? stage.id+2:0
        let options=[greeting]+Array(1...5)+[6+stage.zone]+(stage.boss==nil ? []:[11,12])
        lines=options
        line=localGuide ? greeting:options.randomElement()!
    }
    // Keep cosmetic chatter separate from the seeded combat and drop RNG.
    mutating func update(_ time:Double) {
        guard time>=next else {return}
        let old=line
        line=lines.filter{$0 != old}.randomElement()!
        next=(floor(time/10)+1)*10
    }
}

extension Battle {
    // Select once per map entry, after the platforms, gates and enemies
    // have been placed. Sampling here never advances the combat RNG.
    func placeTraveler() {
        func available(_ foot:Joint)->Bool {
            // At the map limits the camera cannot pan past the HUD.
            guard foot.x>=380 && foot.x<=stage.width-495 else {return false}
            if stage.street?.sellers.contains(where:{abs($0.y-foot.y)<96 && abs($0.x-foot.x)<112})==true {return false}
            if foot.y==0,let hidden=secretEntrance,abs(foot.x-hidden.foot.x)<220 {return false}
            if let last=lastTravelerSpot[stage.id],(last-foot).length<145 {return false}
            if gates.contains(where:{abs($0.foot.y-foot.y)<96 && abs($0.foot.x-foot.x)<176}) {return false}
            return !enemies.contains { f in
                abs(f.base-foot.y)<96 && abs(f.home-foot.x)<(f.boss ? 305:94)
            }
        }
        var ground=[Joint](),raised=[Joint]()
        // Sample the empty intervals between ground spawns.
        let floor=enemies.filter{$0.base==0}.map(\.home).sorted()
        for (left,right) in zip([195.0]+floor,floor+[stage.width]) {
            let a=max(380,left+96),z=min(stage.width-495,right-96)
            guard z>=a else {continue}
            let foot=Joint(Double.random(in:a...z),0)
            if available(foot) {ground.append(foot)}
        }
        for ledge in ledges {
            let margin=ledge.w/2-60
            guard margin>0 else {continue}
            let foot=Joint(ledge.x+Double.random(in:-margin...margin),ledge.y)
            if available(foot) {raised.append(foot)}
            else if margin>=96 {
                // The widest ledges can fit both a spawn and an NPC.
                let edge=Joint(ledge.x+(Bool.random() ? margin:-margin),ledge.y)
                if available(edge) {raised.append(edge)}
            }
        }
        let pickGround=Int.random(in:0..<3)==0
        let first=pickGround ? ground:raised,second=pickGround ? raised:ground
        // A narrow occupied ledge still has 45 points of support at each
        // side. Fall back to these positions only on exceptionally full maps.
        let foot=first.randomElement() ?? second.randomElement() ?? ledges.lazy
            .flatMap{[Joint($0.x-96,$0.y),Joint($0.x+96,$0.y)]}
            .first(where:available) ?? Joint(295,0)
        traveler=Traveler(stage,at:foot)
        lastTravelerSpot[stage.id]=foot
    }
}

extension Game {
    func tr(_ key:String,_ values:CVarArg...)->String {
        let s=NSLocalizedString(key,bundle:words,comment:"Game interface")
        return values.isEmpty ? s:String(format:s,arguments:values)
    }
    func traveler(_ scroll:Double,_ base:Double) {
        let npc=b.traveler,x=npc.foot.x-scroll,ground=base+npc.foot.y
        guard x > -72,x<w+72,ground > -170,ground<h+30 else {return}
        let sign:Double=b.x<npc.foot.x ? -1:1
        light("haze",0x231833,x,ground,105,0.83,0,0.19,false,false)
        light("ring",npc.tint,x,ground+1,92,0.82,0,0.17)
        residentArt(npc.sprite,x,ground+1,sign,b.age+Double(npc.zone))
        if let q=p.journal.interaction(QuestNPC(field:b.stage.id)) {
            questMarker(q,x,ground+npc.sprite.height+26)
            return
        }
        let time=10-(npc.next-b.age)
        guard time<6.5,x>10,x<w-10 else {return}
        let lines=town.lines(tr("talk.\(npc.line)")),width=speechWidth(lines)
        let height=45+Double(max(0,lines.count-1))*23
        let bx=x.clamped(inset+width/2+7,right-width/2-7)
        let by=min(ground+npc.sprite.height+16.5+height/2,h-height/2-8)
        groupOpacity=1-eased(time,6,6.5)
        let tail=x.clamped(bx-width/2+25,bx+width/2-25)
        send(.panel(17,17,2,0xfff4db,0xffe6c2,0x613b49),tail,by-height/2+1.5,17,17,1,.pi/4)
        box(bx,by,width,height,19,0xfffcef,0xffe7ca,0x633c4b)
        for (i,line) in lines.enumerated() {
            label(line,bx,by+height/2-22.5-Double(i)*23,17,0x332343,false,width-24)
        }
        groupOpacity=1
    }

    func menuArt(_ id:Int,_ x:Double,_ y:Double,_ size:Double,_ a:Double=1) {
        if id==12 || id==15 {
            menuArt(5,x,y-size*0.13,size*0.96,a)
            art(id==12 ? "foe0_0":"gear21",x,y+size*0.13,size*0.74,a)
            return
        }
        if id==14 {
            light("haze",0xffb036,x,y,size*1.09,0.4*a)
            symbol("trophy.fill",x,y-2,size*0.78,0x7c3022)
            symbol("trophy.fill",x,y+1,size*0.76,0xffcd51)
            return
        }
        if id==13 {
            art("sword6",x,y,size,a,0.78)
            art("sword1",x,y,size,a,-0.78,true)
            return
        }
        let key=Ink.art("menu\(id)"),img=paint.fetch(key)
        let k=size/Double(max(img.width,img.height))
        send(key,x,y,k*Double(img.width),k*Double(img.height),a)
    }
    func menuIcon(_ action:Action)->Int? {
        switch action {
        case .menu(.pause):return 0
        case .menu(.bag):return 1
        case .menu(.atlas):return 2
        case .menu(.stats),.heroes:return 3
        case .menu(.album):return 4
        case .menu(.bestiary):return 12
        case .menu(.equipmentBook):return 15
        case .duel(.open):return 13
        case .menu(.ranking):return 14
        case .menu(.skills):return 5
        case .menu(.shop):return 6
        case .menu(.studio):return 7
        case .fashion:return 8
        case .bulk(.open):return 9
        case .motion,.autoConfig(.open):return 11
        default:return nil
        }
    }

    private func settingRow(_ action:Action,_ title:String,_ icon:String,_ tint:Int,_ x:Double,_ y:Double) {
        let down=pressed.values.contains(action)
        box(x,y,412,62,16,down ? 0x152444:0x354d76,0x162444,down ? tint:0x617fab)
        symbol(icon,x-165,y,27,tint)
        label(title,x-5,y,20,white,false,258)
        if action == .motion {
            box(x+159,y,58,30,15,p.reduced ? 0x4edec2:0x121f3b,p.reduced ? 0x208879:0x213154,p.reduced ? 0x94ffe1:0x6985b0)
            box(x+(p.reduced ? 172:146),y,22,22,11,white,p.reduced ? 0xc7fff1:0xb2c8e3)
        } else {
            symbol("chevron.right",x+165,y,17,pale)
        }
        button(action,x,y,412,62)
    }

    func settings() {
        let area=Self.gameTitle+"   •   "+b.stage.area
        #if DEBUG
        frame(tr("settings"),"")
        label(area,mid-45,517,18,pale,false,360)
        pill(.admin(.open),tr(saves.inTrial(p.job) ? "admin.test":"admin.open"),mid+268,518,218,false,true,44)
        #else
        frame(tr("settings"),area)
        #endif

        let left=mid-215,right=mid+215
        box(mid,425,842,72,17,0x2c4068,0x131e39,0x627ead)
        symbol("globe",left-165,425,29,gold)
        label(tr("language"),left-5,425,21,white,false,265)
        pill(.language(.th),"ไทย",right-99,426,187,language == .th,true,46)
        pill(.language(.en),"English",right+99,426,187,language == .en,true,46)
        volumeControl(.music)
        volumeControl(.effects)
        settingRow(.autoConfig(.open),tr("auto.title"),"slider.horizontal.3",0x89f6df,left,246)
        settingRow(.motion,tr("motion.low"),"sun.max.fill",gold,right,246)

        fill(mid,199,842,1,0x7e95bf,0.62)
        settingRow(.tutorial(.open),tr("guide.library"),"book.fill",gold,left,151)
        settingRow(.heroes,tr("heroes"),"person.2.fill",0x90deff,right,151)
        if saves.accountID==nil,accountPanel != nil,requestGuestExit != nil {
            let th=language == .th
            box(mid-286,82,268,52,15,0x354d76,0x162444,0x729fc1)
            symbol("link",mid-384,82,21,0x90deff)
            label(th ? "เชื่อมบัญชี":"Link account",mid-272,82,20,white,false,198)
            button(.account,mid-286,82,268,54)
            box(mid,82,268,52,15,0x923548,0x511933,0xde7481)
            symbol("rectangle.portrait.and.arrow.right",mid-106,82,20,white)
            label(th ? "ออกจากการเยี่ยมชม":"Exit guest mode",mid+15,82,19,white,false,211)
            button(.leaveGuest,mid,82,268,54)
            pill(.resume,tr("resume"),mid+286,82,268,true,true,54)
        } else {
            pill(.resume,tr("resume"),mid,82,412,true,true,54)
        }
        if saves.accountID != nil,requestDeletion != nil {
            let x=mid+339
            box(x,82,164,39,13,0xb73148,0x711c36,0xf37a85)
            symbol("trash",x-60,82,16,white)
            label(language == .th ? "ลบบัญชี":"Delete account",x+10,83,16,white,false,126)
            button(.deleteAccount,x,82,174,53)
        }
    }
}
