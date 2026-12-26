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
        sprite=TownSprite(zone:zone,role:7)
        let options=Array(0...5)+[6+stage.zone]+(stage.boss==nil ? []:[11,12])
        lines=options
        line=options.randomElement()!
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
        guard x > -72,x<w+72,ground > -170,ground<630 else {return}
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
        let bx=(x-54).clamped(154,w-154),by=ground+npc.sprite.height+39
        groupOpacity=1-eased(time,6,6.5)
        let tail=x.clamped(bx-111,bx+111)
        send(.panel(17,17,2,0xfff4db,0xffe6c2,0x613b49),tail,by-21,17,17,1,.pi/4)
        box(bx,by,292,45,19,0xfffcef,0xffe7ca,0x633c4b)
        label(tr("talk.\(npc.line)"),bx,by,17,0x402439,false,268)
        groupOpacity=1
    }

    func menuArt(_ id:Int,_ x:Double,_ y:Double,_ size:Double,_ a:Double=1) {
        if id==12 {
            menuArt(5,x,y-size*0.13,size*0.96,a)
            art("foe0_0",x,y+size*0.13,size*0.74,a)
            return
        }
        if id==14 {
            light("haze",0xffb036,x,y,size*1.09,0.4*a)
            symbol("trophy.fill",x,y-2,size*0.78,0x7c3022)
            symbol("trophy.fill",x,y+1,size*0.76,0xffcd51)
            symbol("star.fill",x,y+size*0.167,size*0.23,0x954315)
            light("star",0xfff7cd,x-size*0.24,y+size*0.33,size*0.51,a)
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

    func settings() {
        frame(tr("settings"),"")
        label(Self.gameTitle+"   /   "+b.stage.area,mid-60,519,18,pale,false,343)
        pill(.tutorial(.open),tr("guide.library"),mid+255,519,231,false,true,47)
        box(mid,426,842,70,17,0x283b61,0x111930,0x5e7ba7)
        menuArt(0,mid-364,426,48)
        label(tr("language"),mid-193,426,21,gold,false,266)
        pill(.language(.th),"ไทย",mid+85,426,169,language == .th,true,47)
        pill(.language(.en),"English",mid+281,426,181,language == .en,true,47)
        label(tr("mission"),mid-157,354,19,white,false,536)
        label(tr("controls"),mid-157,320,16,pale,false,536)
        pill(.autoConfig(.open),tr("auto.title"),mid+277,338,279,true,true,55)
        volumeControl(.music)
        volumeControl(.effects)
        pill(.motion,tr(p.reduced ? "motion.full":"motion.low"),mid-286,171,270)
        pill(.heroes,tr("heroes"),mid,171,270)
        pill(.again,tr("again"),mid+286,171,270)
        #if DEBUG
        pill(.admin(.open),tr(saves.inTrial(p.job) ? "admin.test":"admin.open"),mid-200,96,343)
        pill(.resume,tr("resume"),mid+200,96,343,true)
        #else
        pill(.resume,tr("resume"),mid,96,320,true)
        #endif
    }
}
