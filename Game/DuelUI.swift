import Foundation

extension Game {
    private var ruby:Int {0xff7772}
    private var ice:Int {0x66e5ff}

    func duelShortcut(_ x:Double,_ y:Double) {
        box(x,y-2,108,49,18,0x341434,0x120f28)
        box(x,y,108,49,18,0xb44459,0x501737,0xffce82)
        art("sword0",x-26,y,40,1,0.71)
        art("sword0",x-26,y,40,1,-0.71,true)
        label("PvP",x+19,y,22,0xffedb5,true)
        button(.duel(.open),x,y,108,51)
    }
    private func duelSky(_ room:DuelRoom) {
        send(.art("colosseum"),mid,300,max(w,1200),600)
        if !p.reduced {
            for i in 0..<24 {
                let t=room.clock+Double(i*27)
                let px=Double(i*227).truncatingRemainder(dividingBy:w)+12*sin(t)
                let py=148+(t*25).truncatingRemainder(dividingBy:380)
                light("star",0xffbc54,px,py,Double(9+i%10),0.48+0.3*sin(t*2),t)
            }
        }
    }
    private func duelHeading(_ title:String,_ sub:String) {
        fill(mid,300,w,600,0x150f30,0.47)
        let wide=min(958,w-inset*2-12)
        box(mid,301,wide,526,31,0x302345,0x0c112c,0xffce7e,0.94)
        box(mid,301,wide-12,514,27,0x24345a,0x121932,0x8c695f,0.86)
        label(title,mid,511,35,0xffe8a6,true,568)
        label(sub,mid,468,19,pale,false,wide-112)
        for sign in [-1.0,1] {
            let x=mid+sign*318
            light("star",gold,x,511,35,0.9)
            fill(x-sign*56,511,83,1.5,0xe8b766,0.7)
        }
        orb(.duel(.back),"xmark",mid+wide/2-51,512,52)
    }
    func duelPage(_ room:DuelRoom) {
        duelSky(room)
        switch room.page {
        case .playing:
            if let match=room.match {duelField(room,match)}
        case .lobby:
            duelHeading(tr("arena.title"),tr("arena.rules"))
            let x=mid-239
            light("haze",p.hero.hue,x,285,314,0.52)
            light("sigil",gold,x,287,225,0.32,p.reduced ? 0:room.clock*0.23)
            light("ring",gold,x,201,224,0.87,0,0.24)
            avatar(p,x,201,177,1,1,HeroMotion(idleTime:p.reduced ? 0:room.clock))
            label(p.displayName+"  •  Lv. \(p.level)",x,158,25,white,true,323)
            label("HP  "+Int(room.local.maxHP).formatted(),x,117,24,0xff9a9d,true,319)
            let choices:[(DuelCommand,String,String,Int)]=[
                (.host,"iphone.radiowaves.left.and.right","host",0xffc573),
                (.search,"dot.radiowaves.left.and.right","search",ice),
                (.bots,"cpu.fill","bot",0xcfabff)]
            for (i,item) in choices.enumerated() {
                let px=mid+185,y=376-Double(i)*115,c=item.3
                box(px,y-3,441,96,21,0x0d0c22,0x0d0c22)
                box(px,y,441,96,21,i==0 ? 0x71424b:0x384d77,i==0 ? 0x3a2034:0x182244,c)
                light("haze",c,px-165,y,95,0.36)
                symbol(item.1,px-166,y,46,c)
                label(tr("arena."+item.2),px+7,y+16,23,c,true,284)
                label(tr("arena."+item.2+"Hint"),px+7,y-17,17,white,false,299)
                symbol("chevron.right",px+188,y,23,c)
                button(.duel(item.0),px,y,441,100)
            }
        case .bots:
            duelHeading(tr("arena.bot"),tr("arena.select"))
            for i in 0...3 {
                let px=mid+(Double(i)-1.5)*211,selected=i==room.job
                let c=selected ? gold:0x6d82ad
                box(px,337,194,199,20,selected ? 0x705173:0x313f66,0x121930,c)
                if selected {
                    box(px,337,185,190,18,0x573d64,0x221a37,gold)
                    symbol("checkmark.seal.fill",px+67,408,30,gold)
                }
                let hero=Profile(job:i)
                light("haze",hero.hero.hue,px,345,152,0.46)
                light("ring",c,px,305,120,0.84,0,0.22)
                avatar(hero,px-7,305,103)
                label(language == .th ? hero.hero.title:Skill.classes[i][0],px,270,19,selected ? gold:white,false,178)
                button(.duel(.choose(i)),px,337,194,200)
            }
            for level in DuelDifficulty.allCases {
                let px=mid+Double(level.rawValue-1)*224
                pill(.duel(.difficulty(level)),tr("arena.level\(level.rawValue)"),px,193,202,level==room.difficulty,true,50)
            }
            pill(.duel(.fight),tr("arena.roll"),mid,106,377,true,true,64)
        case .host,.search,.approve,.connecting,.waiting,.lost:
            let heading=room.page == .lost ? "lost":room.side==0 ? "host":"search"
            duelHeading(tr("arena."+heading),tr("arena.local"))
            switch room.page {
            case .host:
                light("sigil",gold,mid,295,235,0.34,p.reduced ? 0:room.clock*0.33)
                label(tr("arena.room"),mid,385,23,pale,true)
                label(room.link.code,mid,306,78,gold,true)
                label(tr(room.link.running ? "arena.wait":"arena.connect"),mid,194,23,white,true)
                pill(.duel(.back),tr("arena.back"),mid,108,243)
            case .search:
                let rooms=room.link.rooms
                if rooms.isEmpty {
                    light("sigil",ice,mid,323,175,0.54,p.reduced ? 0:room.clock*0.48)
                    symbol("wifi",mid,323,76,ice)
                    label(tr("arena.finding"),mid,197,23,white,true)
                } else {
                    for (i,code) in rooms.prefix(8).enumerated() {
                        let px=mid+(i%2==0 ? -175:175),py=397-Double(i/2)*71
                        pill(.duel(.join(code)),tr("arena.room")+"  "+code,px,py,315,true)
                    }
                }
                pill(.duel(.search),tr("arena.retry"),mid,102,232)
            case .approve:
                if let rival=room.guest {
                    avatar(rival.model,mid,290,123,-1)
                    label(rival.name+"   Lv. \(rival.level)",mid,247,25,white,true,427)
                    label(tr("arena.request"),mid,204,19,pale)
                    pill(.duel(.host),tr("arena.decline"),mid-158,122,273)
                    pill(.duel(.accept),tr("arena.accept"),mid+158,122,273,true)
                }
            case .lost:
                symbol("wifi.exclamationmark",mid,363,73,ruby)
                label(tr("arena.offline"),mid,271,22,white,false,767)
                pill(.duel(.back),tr("arena.back"),mid,139,272,true)
            default:
                light("ring",ice,mid,332,147,0.83)
                symbol("iphone",mid,332,77,ice)
                label(tr(room.page == .connecting ? "arena.connect":"arena.pending"),mid,213,22,pale)
                pill(.duel(.back),tr("arena.back"),mid,116,255)
            }
        }
    }

    private func duelField(_ room:DuelRoom,_ match:DuelMatch) {
        let frame=match.frame,scale=(w-inset*2)/DuelMatch.width,ground=195.0
        let clock=p.reduced ? 0:room.clock
        let positions=(0...1).map{room.position($0)}
        for i in 0...1 {
            let s=frame.players[i],hero=match.heroes[i],c=i==0 ? ruby:ice
            if s.hidden && i != room.side {continue}
            let px=inset+positions[i].x*scale,py=ground+positions[i].y
            let opacity=s.hidden ? 0.28:s.dodge>1.51 ? 0.64:1
            var motion=HeroMotion(gait:Gait(phase:s.stride,weight:s.walking ? 1:0),
                                  airborne:min(1,s.y/35),dash:s.dash>0 ? 1:0,idleTime:clock,hurt:s.flinch/0.14)
            if s.swing>0 {
                motion.attack=(1-s.swing/s.swingLength).clamped(0,1)
                motion.style=hero.job==3 ? (s.swings%2==0 ? .nearCut:.farCut):s.swings%2==0 ? .slash:.thrust
            }
            light("haze",0x311734,px,ground,163,0.77*opacity,0,0.17,false,false)
            light("ring",c,px,ground,148,opacity,0,0.22)
            if s.root>0 {light("sigil",0x40ff9a,px,ground+12,153,1,clock,0.37)}
            avatar(room.models[i],px,py,128,s.face,opacity,motion)
            if s.shield>0 {shieldArt(px,py+61,s.shield)}
            if s.flinch>0 {light("haze",ruby,px,py+64,163,s.flinch*4)}
            if !s.hidden {
                let name=hero.name
                let separation=abs(positions[0].x-positions[1].x)*scale
                let space=abs(positions[0].y-positions[1].y)>56 ? 170:max(98,min(170,separation-5))
                let size=min(space,Double(paint.fetch(.label(name,16,white,true)).width)/2+27)
                box(px,py-17,size,24,11,0x283456,0x131735,c)
                label(name,px,py-17,16,white,true,size-11)
                titlePlate(HeroTitle(rawValue:hero.title) ?? .rookie,px,py-44,min(space,145),23)
            }
        }
        for e in frame.effects where e.id>=0 {duelEffect(e,room,match,ground,scale)}
        for e in frame.effects where e.id<0 {
            let px=inset+e.x*scale,py=ground+e.y+68
            if e.age<0.22 {light("star",e.critical ? gold:white,px,py,132,1-e.age/0.22,clock*5)}
            label(String(e.amount)+(e.critical ? "!":""),px+e.dir*e.age*64,py+72+e.age*114,
                  e.critical ? 37:28,e.critical ? gold:white,true,182,min(1,(0.68-e.age)*5))
        }
        duelMeters(room,match)
        if let winner=frame.winner {
            fill(mid,300,w,h,0x0d1027,0.65)
            box(mid,301,576,320,27,0x42315a,0x121633,gold)
            let won=winner==room.side
            light("sigil",won ? gold:ice,mid,368,160,0.42,clock*0.65)
            label(tr(winner==2 ? "arena.draw":won ? "arena.win":"arena.lose"),mid,365,48,won ? gold:white,true)
            label(winner==2 ? "0   :   0":match.heroes[winner].name+"   •   "+tr("arena.champion"),mid,287,24,pale,true,430)
            if match.bot != nil {
                pill(.duel(.bots),tr("arena.back"),mid-125,209,210)
                pill(.duel(.fight),tr("arena.again"),mid+125,209,236,true)
            } else {pill(.duel(.back),tr("arena.back"),mid,209,253,true)}
            return
        }
        if frame.time>=0 {duelPad(room,match)}
        if frame.time<0.65 {countdown(frame.time,clock)}
        orb(.duel(.exit),"xmark",mid,555,53)
        if room.confirmExit {
            buttons.removeAll()
            fill(mid,300,w,h,0x0b1028,0.68)
            box(mid,304,563,224,28,0x39436c,0x121631,gold)
            label(tr("arena.quit"),mid,349,28,gold,true,501)
            pill(.duel(.cancel),tr("arena.stay"),mid-123,260,213,true)
            pill(.duel(.back),tr("arena.exit"),mid+123,260,213)
        }
    }
    private func duelMeters(_ room:DuelRoom,_ match:DuelMatch) {
        let len=mid-inset-52
        for i in 0...1 {
            let dir=i==0 ? 1.0:-1,edge=i==0 ? inset:right
            let s=match.frame.players[i],hero=match.heroes[i],c=i==0 ? ruby:ice
            let cx=edge+dir*len/2,px=cx+dir*44
            box(cx,544,len,92,20,0x333451,0x0d142d,c,0.97)
            light("haze",c,edge+dir*46,544,96,0.44)
            hudHead(room.models[i],edge+dir*46,544)
            let identity=hero.name+"  Lv. \(hero.level)"+(room.side==i ? "   •   "+tr("arena.you"):match.bot != nil ? "   •   BOT":"")
            label(identity,px,568,18,c,true,len-115)
            bar(s.hp/hero.maxHP,px,542,len-117,22,i==0 ? 0xf34760:0x1cb7eb)
            label("\(Int(ceil(s.hp)).formatted()) / \(Int(hero.maxHP).formatted())",px,542,15,white,true,len-127)
            bar(s.mp/hero.mana,px,518,len-117,14,0x6573f6)
            label("MP  \(Int(s.mp))",px,518,13,white,true)
            var chip=edge+dir*27
            for id in [2,3,7,10] where s.buff[id]>0 {
                skillIcon(hero.skill(id),chip,467,42)
                box(chip+11,454,39,21,9,0x242d4c,navy,c)
                label("\(Int(ceil(s.buff[id])))",chip+11,454,14,gold,true)
                chip+=dir*57
            }
        }
        label("VS",mid,500,29,gold,true)
    }
    private func duelPad(_ room:DuelRoom,_ match:DuelMatch) {
        let low=min(bottom+62,83),unit=min(112,(right-inset)/9.25)
        let s=match.frame.players[room.side]
        orb(.walk(-1),"chevron.left",inset+unit*0.48,low,unit*0.86)
        orb(.walk(1),"chevron.right",inset+unit*1.45,low,unit*0.86)
        orb(.jump,"arrow.up",inset+unit*2.5,low,unit*0.79,ice)
        let evadeX=right-unit*1.75
        orb(.evade,"forward.fill",evadeX,low,unit*0.77,ice)
        if s.dodge>0 {label(String(format:"%.1f",s.dodge),evadeX,low,24,white,true)}
        for slot in 0..<Mastery.slotCount {
            let id=room.local.slots[slot],action:Action=slot==0 ? .hit:.skill(slot-1)
            let x=slot==0 ? right-unit*0.62:mid+unit*(Double(slot)-2.14)
            let size=(slot==0 ? 1.09:0.78)*unit
            let diameter=pressed.values.contains(action) ? size*0.92:size
            if id<0 {
                send(.panel(88,88,44,0x35446e,0x16192e,0xa8b3d9),x,low,size,size,0.64)
                symbol("lock.fill",x,low,26,pale);continue
            }
            let skill=room.local.skill(id),cd=s.cooldown[id],enough=s.mp>=Double(skill.mp)
            let ready=cd<=0 && enough
            send(.panel(120,120,60,0x261932,0x0f1228,ready ? gold:0x707590),x,low,diameter,diameter)
            skillIcon(skill,x,low,diameter-7,ready ? 1:0.39)
            if !ready {label(cd>0 ? String(format:"%.1f",ceil(cd*10)/10):"MP",x,low,22,white,true)}
            button(action,x,low,size+4,size+4)
        }
    }
    private func countdown(_ t:Double,_ clock:Double) {
        let go=t>=0,phase=go ? t/0.65:1-(ceil(-t)+t),opacity=go ? min(1,2-2*phase):1
        let scale=p.reduced ? 1:1+0.23*expDecay(phase*9)
        let y=306.0
        fill(mid,300,w,h,0x120c2d,0.22*opacity)
        light("haze",0x180827,mid,y,448,0.92*opacity,0,0.91,false,false)
        light("sigil",0xffad45,mid,y,276,0.73*opacity,clock*0.55)
        light("ring",gold,mid,y,224*scale,opacity,clock*0.35)
        for sign in [-1.0,1] {
            for j in 0..<3 {
                let n=Double(j)
                send(.panel(112,13,6,0xfff7cc,0xdf8125,0xffd26d),mid+sign*(133-n*6),y+13-16*n,82-n*16,9,opacity,sign*0.24)
            }
            light("star",gold,mid+sign*105,y+11,49,opacity,clock*2)
        }
        let text=go ? "FIGHT!":"\(Int(ceil(-t)))"
        let ink=Ink.label(text,go ? 50:105,0xffedab,true),image=paint.fetch(ink)
        send(ink,mid,y+2,Double(image.width)*0.5*scale,Double(image.height)*0.5*scale,opacity)
        if !go {
            for n in 1...5 {
                let c=Double(n)<=ceil(-t) ? gold:0x58466b
                send(.panel(15,15,3,c,c,-1),mid+Double(n-3)*22,y-71,11,11,1,.pi/4)
            }
        }
    }
    private func duelEffect(_ e:DuelEffect,_ room:DuelRoom,_ match:DuelMatch,_ floor:Double,_ scale:Double) {
        let hero=match.heroes[e.side],skill=hero.skill(e.id),color=Job.all[hero.job].hue
        let origin=Joint(inset+e.x*scale,floor+e.y+61),target=Joint(inset+e.targetX*scale,floor+e.targetY+61)
        let melee=hero.job==0 || hero.job==3
        if skill.spell != nil {
            let field=MasterField(origin:origin,dir:e.dir,left:inset,bottom:0,width:right-inset)
            let pos=room.position(e.side)
            let start=skill.buff ? Joint(inset+pos.x*scale,floor+pos.y+61):origin
            var end=target
            if e.id==9 {
                let sweep=field.supremeSweep(hero.job)
                end=Joint((sweep.start+sweep.end)*0.5,294)
            }
            let event=Invocation(skill:skill,origin:origin,target:end,dir:e.dir,age:e.age,field:field)
            if e.age<event.duration {invocation(event,start,end,0.94)}
        } else if e.age<0.36 {
            let t=e.age/0.36,a=1-t*t
            if skill.buff || e.id==Skill.teleport {
                light("sigil",color,origin.x,origin.y,135+60*t,a,t*4)
            } else if melee {
                light("blade",color,origin.x+e.dir*89,origin.y,156+(e.id==0 ? 0:55),a,e.dir*(t*2-1),0.94,e.dir<0)
            } else {
                let at=origin.toward(target,min(1,t*2.2))
                light(hero.job==1 ? "star":"ray",color,at.x,at.y,hero.job==1 ? 89:130,a,hero.job==1 ? t*4:0,hero.job==1 ? 1:0.13)
            }
        }
    }
}
