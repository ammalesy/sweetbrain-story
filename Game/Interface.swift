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
        fill(mid,300,w,h,0x281331,0.25)
        let hero=Job.all[selected], accent=hero.hue
        light("haze",0x180e36,mid,520,875,0.58,0,0.35,false,false)
        if accountPanel != nil {
            let text=saves.accountID==nil ? (language == .th ? "เข้าสู่ระบบ":"Sign in"):(language == .th ? "บัญชี":"Account")
            pill(.account,text,w-inset-84,545,154,false,true,49)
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
        let text=profiles[selected].map{profile in
            if let first=profile.campVisit?.firstMap(saved:profile.stage) {return tr("camp.name.\(Stage(first).zone)")}
            return "เล่นต่อ  •  แมป \(profile.stage)"
        } ?? "เริ่มผจญภัย  ›"
        let next=saves.sharedName==nil ? (th ? "ตั้งชื่อ  ›":"Set name  ›"):text
        pill(.start,next,mid+326,96,253,true,true,74)
    }
    private func fieldStatus(_ st:Stage) {
        let heading=b.camp==nil ? String(format:"%02d",st.id)+"   \(st.name)":tr("camp.name.\(st.zone)")
        label(heading,mid,565,20,gold,false,273)
        let destination=b.gates.first{$0.to>st.id}
        let hint=destination.map{($0.foot.x>b.x ? "→":"←")+($0.foot.y>0 ? " ด้านบน":" พื้นล่าง")} ?? ""
        let mission:String
        if b.camp != nil {mission=st.id==1 ? tr("camp.firstRoute"):tr("camp.route",st.id-1,st.id)}
        else if b.inSecret {mission=tr("secret.name")}
        else if b.waitingForBoss && (b.bossDeadline==nil || b.now()<=0 || (b.bossDeadline ?? 0)<=b.now()) {
            mission=tr("boss.checkTime")
        }
        else if let until=b.bossDeadline,st.hasNext || p.finished {
            let left=Int(ceil((until-b.now()).clamped(0,86400)))
            mission=tr("boss.respawn",left/60,left%60)
        }
        else if st.hasNext {mission="วาร์ปเปิดแล้ว  "+hint}
        else if p.finished {mission="พิชิตครบ 50 แมป"}
        else if b.regularKills>=Stage.finalKillGoal {mission=tr("portal.finalBoss")}
        else {mission="กำจัด \(b.regularKills) / \(Stage.finalKillGoal)"}
        #if DEBUG
        if p.debugRates != nil {
            label("TEST  •  "+mission,mid,538,16,gold,false,266)
        } else {label(mission,mid,538,16,white,false,266)}
        #else
        label(mission,mid,538,16,white,false,266)
        #endif
    }
    var partyMapPoint:CGPoint? {
        guard let ally=b.ally,b.camp==nil,!ally.summon,ally.hp>0 else {return nil}
        return CGPoint(x:mid-125+ally.x/b.worldWidth*250,y:471+ally.y/Stage.ceiling*37)
    }
    var partyFrame:CGRect {
        let width=activeParty != nil ? 292.0:friends.remaining>0 ? 184:124
        return rect(inset+width/2,408,width,activeParty==nil ? 50:54)
    }
    private func partyHUD() {
        let frame=partyFrame,y=frame.midY
        let mint=0x93fff3
        guard let member=partyMemberName else {
            let cooldown=friends.remaining>0
            box(frame.midX,y,frame.width,44,15,0x23526a,0x102440,0x70dcd5,0.96)
            symbol("person.2.fill",inset+21,y,23,mint)
            label("Duo",inset+62,y,18,white,true,55)
            if cooldown {label(friends.exhausted ? (language == .th ? "พรุ่งนี้":"Tomorrow"):friends.timer,inset+132,y,16,gold,true,84)}
            else {symbol("plus.circle.fill",inset+106,y,20,mint)}
            button(.party,frame.midX,y,frame.width,frame.height)
            return
        }
        box(frame.midX,y,frame.width,54,14,0x243854,0x10182f,0x698cab,0.96)
        label("Duo",inset+25,y+12,16,mint,true,40)
        label(member,inset+120,y+12,17,white,true,137)
        if let ally=b.ally {
            label("HP",inset+20,y-10,13,0x8dfada,true,23)
            bar(ally.hp/ally.maxHP,inset+62,y-10,62,13,0x38db9a)
            label("MP",inset+111,y-10,13,0x88d8ff,true,24)
            bar(ally.mp/ally.maxMP,inset+156,y-10,63,13,0x388cff)
        } else {label(language == .th ? "รอข้อมูลตัวละคร":"Waiting for hero",inset+95,y-10,14,pale,true,178)}
        button(.party,inset+96,y,192,54)
        disbandButton(inset+239,y,90,38)
    }
    private func minimap(_ st:Stage,_ boss:Foe?) {
        let mapX=mid-125.0,worldWidth=b.worldWidth,ceiling=b.camp==nil ? Stage.ceiling:CityCamp.top
        box(mid,486,276,49,13,0x1b2a4b,0x111938,0x536589,0.85)
        for ledge in b.ledges {
            let lx=mapX+ledge.x/worldWidth*250
            fill(lx,468+ledge.y/ceiling*37,ledge.w/worldWidth*250,1.3,0x91accb,0.77)
        }
        fill(mid,467,252,1.4,0x9cb7d1)
        if let rain=b.camp?.stoneRain {campStoneHUD(rain,mapX)}
        for gate in b.gates {
            symbol("diamond.fill",mapX+gate.foot.x/worldWidth*250,471+gate.foot.y/ceiling*37,10,(b.camp==nil ? gate.to>st.id:gate.to==st.id) ? 0x79f6ff:0xdba9ff)
        }
        if let f=boss,f.revealed {
            symbol("crown.fill",mapX+f.x/worldWidth*250,483+f.y/ceiling*37,19,0xff768b)
        }
        let residents=b.camp?.people.map(\.foot) ?? (b.inSecret ? []:[b.traveler.foot])
        for (i,npc) in residents.enumerated() {
            let address=b.camp==nil ? QuestNPC(field:st.id):QuestNPC(st.zone,i)
            let q=p.contact(address)
            let color=q.map{p.journal.ready($0) ? 0x57ffcf:gold} ?? 0x87ffac
            symbol(q==nil ? "bubble.left.fill":"diamond.fill",mapX+npc.x/worldWidth*250,475+npc.y/ceiling*37,q==nil ? (b.camp==nil ? 14:10):15,color)
        }
        if let point=partyMapPoint {
            // A red rim remains visible when both markers occupy the same spot.
            box(point.x,point.y,14,14,7,0xff444e,0xea102b,0xffc8bd)
        }
        symbol("circle.fill",mapX+b.x/worldWidth*250,471+b.y/ceiling*37,10,gold)
    }
    func hud() {
        let st=b.stage,x=inset+141
        box(x,539,290,94,24,0x253560,0x131735,0xb6c0da,0.95)
        light("haze",p.hero.hue,x-100,540,84,0.56)
        hudHead(p,x-99,541)
        label("\(p.displayName)  Lv. \(p.level)    Job \(p.mastery.level)",x+33,566,18,white,false,207)
        bar(b.hp/p.maxHP,x+37,539,185,19,0xf64b70)
        label("\(Int(ceil(b.hp))) / \(Int(p.maxHP))",x+37,539,14,white,true)
        bar(b.mp/p.maxMP,x+37,516,185,15,0x38bde8)
        label("MP  \(Int(b.mp))",x+37,516,13,white,true)
        button(.menu(.stats),x,541,286,94)
        if p.points>0 {box(x-129,502,35,32,15,0xffe673,0xffa22f);label("+",x-129,502,25,navy)}
        let boss=b.enemies.first{$0.boss}
        let nearBoss=boss.map{b.bossInView($0) || ($0.revealed && abs($0.x-b.x)<=900)} ?? false
        box(mid,552,294,71,20,0x222e50,0x111a37,0x9ba6c4,0.92)
        if let f=boss,nearBoss {
            let state=f.flight != nil ? "   •   "+tr("boss.flight"):f.fury ? "   •   ATK SPD ×2":""
            let recovery=f.recovering ? "   •   "+tr("boss.recovery"):""
            let charging=f.species==Species.axiom && f.cast>0
            let caption=charging ? f.info.name+" • "+tr("hunt.pattern.\(f.pattern.rawValue)"):f.info.name+state+recovery
            label(caption,mid,566,20,charging ? gold:f.recovering ? 0x78ffc3:f.fury ? 0xff985f:white,true,273)
            bar(f.hp/f.full,mid,538,265,21,0xe73261)
            label("HP  \(Int(ceil(f.hp)).formatted()) / \(Int(f.full).formatted())",mid,538,14,white,true,250)
        } else {fieldStatus(st)}
        button(.menu(.atlas),mid,552,290,69)
        if let gate=b.nearGate {
            let title:String
            if gate.passage == .entrance {title=tr("secret.enter")}
            else if gate.passage == .exit {title=tr("secret.return",st.id)}
            else if b.camp != nil {title=tr(gate.to==st.id ? "camp.enter":"camp.return",gate.to)}
            else if let first=gate.campMap {title=tr("camp.name.\(Stage(first).zone)")}
            else {title="วาร์ป  •  "+gate.name}
            let buttonY=gate.passage==nil ? bottom+84:max(53,bottom+25)
            pill(.warp,title,mid,buttonY,204,true,true,49)
        }
        let pitch=min(70,(right-mid-148)/6)
        let diameter=min(58,pitch-9),start=right-pitch/2
        let guideX=start-2*pitch,duelX=start-3*pitch,rankX=start-4*pitch
        let friendX=start-5*pitch
        let bossWidth=min(407,2*(friendX-40-mid))
        if let f=boss,nearBoss,f.cast>0,f.species != Species.axiom {
            label("\(f.info.attack)  •  \(f.pattern.name)",mid,443,21,0xffcc8d,true,bossWidth)
        }
        let commands:[(Action,String)]=[(.menu(.pause),"pause.fill"),(.menu(.bag),"bag.fill"),(.menu(.atlas),"map.fill"),(.menu(.stats),"person.fill"),(.menu(.album),"book.closed.fill")]
        // Reserve the map title and the right safe inset, then fit the six shortcuts.
        let spacing=min(74,(right-mid-156)/Double(commands.count+1))
        let cell=min(68,spacing),first=right-cell/2
        eventButton(first,551,cell)
        for (i,item) in commands.enumerated() {
            orb(item.0,item.1,first-Double(i+1)*spacing,551,cell-8,i==4 ? gold:white)
        }
        orb(.menu(.skills),"sparkles",start,474,diameter,0x86fff2)
        if p.mastery.points>0 {label("+\(p.mastery.points)",start-23,453,17,gold,true)}
        orb(.menu(.shop),"cart.fill",start-pitch,474,diameter,gold)
        orb(.menu(.bestiary),"book.fill",guideX,474,diameter,gold)
        orb(.duel(.open),"shield.fill",duelX,474,diameter,gold)
        orb(.menu(.ranking),"trophy.fill",rankX,474,diameter,gold)
        orb(.menu(.friends),"person.2.fill",friendX,474,diameter,0x85efef)
        buffStrip()
        minimap(st,boss)
        if friends.hasAlerts {
            let r=diameter*0.36
            alertDot(friendX+r,474+r)
        }
        if let city=b.camp {campDialogue(city)}
        let questContact=b.nearbyQuestNPC.flatMap{p.contact($0,preferred:b.focusedHandIn)}
        partyHUD()
        questHUD(questContact)
        combatPad()
        if b.camp != nil {townBar()}
        if p.balanceXP<0 {
            let fill=min(1,max(0.01,-Double(p.balanceXP)/Double(max(1,p.need))))
            let length=(w-32)*fill
            bar(fill,mid,17,w-32,11,0xff2044)
            light("haze",0xff1039,16+length/2,17,max(45,length*1.2),p.reduced ? 0.5:0.62+0.18*sin(b.clock*4),0,35/max(45,length*1.2))
            label("\(p.balanceXP.formatted()) EXP",b.camp==nil ? mid:mid-204,33,15,0xff7e90,true,264)
        } else {
            bar(p.level==100 ? 1:Double(p.balanceXP)/Double(p.need),mid,17,w-32,11,0xffcf61)
        }
        bar(p.mastery.level==120 ? 1:Double(p.mastery.xp)/Double(p.mastery.need),mid,6,w-32,10,0x57e5ff)
        let combo=b.window>0 && b.combo>=3
        if combo {
            label("\(b.combo)  COMBO",inset+178,autoY,23,gold,true,158)
        }
        if questContact != nil || b.nearGate?.passage != nil || b.camp != nil {
            if b.messageTime>0 && b.banner<=0 {label(b.message,mid,410,18,gold,true,401)}
        } else if b.messageTime>0 {
            label(b.message,mid,bottom+27,18,gold,true,401)
        } else if p.bag.count==Profile.bagLimit && !p.piles.isEmpty {
            label(tr("bag.groundLoot"),mid,bottom+27,18,gold,true,420)
        } else if st.id==1 && b.age<8 {
            label("กดโจมตีค้างเพื่อทำคอมโบ  •  ↑ กระโดด  •  ลากจอยลงเพื่อลงจากแท่น",mid,bottom+28,18,white,true,432)
        }
        if b.banner>0 && b.cardDrops.current==nil {label(b.skillName,mid,411,30,p.hero.hue,true)}
        if let f=boss,f.revealed,f.escaping || f.recovering || f.flight != nil,(f.x<b.cam+20 || f.x>b.cam+w-20) {
            let dir=f.x<b.x
            let heading=(dir ? "◀   ":"")+f.info.name+(dir ? "":"   ▶")
            if f.recovering && !nearBoss {
                // Leave the map visible while the player follows a distant boss.
                bar(f.hp/f.full,mid,439,bossWidth,30,0x148567)
                let health="\(Int(ceil(f.hp)).formatted()) / \(Int(f.full).formatted())"
                label(heading+"    "+health+"    "+tr("boss.recovery"),mid,439,17,0x98ffda,true,bossWidth-18)
            } else if f.cast<=0 {
                box(mid,438,234,36,17,0x592442,0x271633,0xff8798)
                label(heading,mid,438,18,0xffefc4)
            }
        } else if let target=b.nearest(5000,visibleOnMap:true),target.x<b.cam+22 || target.x>b.cam+w-22 {
            let dir=target.x<b.x
            label(dir ? "◀  ศัตรู":"ศัตรู  ▶",dir ? inset+(combo ? 311:153):right-53,dir ? autoY:382,18,gold,true)
        }
    }
    var autoY:Double {min(290,stickCenter.y+146)}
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
            let x=inset+46,y=autoY,auto=b.hunter.enabled
            box(x,y,74,38,18,auto ? 0x47eebb:0x354776,auto ? 0x159b85:0x131d3a,auto ? 0xbaffea:0x92adae)
            symbol(auto ? "pause.fill":"play.fill",x-23,y,12,auto ? navy:0x83ffe1)
            label("AUTO",x+8,y,15,auto ? navy:white,false,45)
            button(.toggleHunt,x,y,88,60)
        }
        orb(.jump,"arrow.up",jumpX,low,primarySize)
        orb(.evade,"forward.fill",firstSkillX,low,68,0x95edff)
        let dodge=fighter?.dodge ?? b.dodge
        if dodge>0 {label(String(format:"%.1f",dodge),firstSkillX,low,20,white,true)}
        for i in 0...4 {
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
                orb(.menu(.skills),"plus",px,py,diam,pale,0.62,enabled:fighter==nil)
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
        } else if let g=b.found.max(by:{$0.score<$1.score}) {label("\(g.tier)    \(g.name)   Lv. \(g.level)",mid,208,20,g.color)}
        pill(.menu(.bag),"กระเป๋า",mid-235,131,188)
        pill(.menu(.stats),"สถานะ",mid-26,131,186)
        pill(win ? .next:.again,finish ? "เลือกแมป":win ? "แมปถัดไป  ›":"ลองอีกครั้ง",mid+202,131,232,true)
    }
}
