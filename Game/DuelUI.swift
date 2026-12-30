import Foundation

extension Game {
    private var ruby:Int {0xff7772}
    private var ice:Int {0x66e5ff}

    private func duelSky(_ room:DuelRoom) {
        if room.page == .playing {
            let focus=room.position(room.side)
            let left=room.viewLeft
            // Pan within one continuous backdrop, including the safe-area margins.
            let progress=left/(DuelMatch.width-DuelMatch.viewWidth)
            let skyHeight=h+260
            let skyWidth=max(w+132,1600*skyHeight/860)
            let skyX=mid+(0.5-progress)*(skyWidth-w)
            let skyY=h/2+5-min(132,(DuelMatch.viewBottom(at:focus.y)+145)*0.35)
            send(.art("colosseum"),skyX,skyY,skyWidth,skyHeight)
        } else {
            send(.art("colosseum"),mid,canvasCenter,max(w,h*2)+1,h)
        }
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
        cover(0x150f30,0.47)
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
        if room.page == .playing {
            if let match=room.match {duelField(room,match)}
        } else {shifted(panelOffset) {duelMenu(room)}}
    }
    private func duelMenu(_ room:DuelRoom) {
        switch room.page {
        case .playing:return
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
                let px=mid+185,y=398-Double(i)*94,c=item.3
                box(px,y-3,441,80,21,0x0d0c22,0x0d0c22)
                box(px,y,441,80,21,i==0 ? 0x71424b:0x384d77,i==0 ? 0x3a2034:0x182244,c)
                light("haze",c,px-165,y,95,0.36)
                symbol(item.1,px-166,y,46,c)
                label(tr("arena."+item.2),px+7,y+16,23,c,true,284)
                label(tr("arena."+item.2+"Hint"),px+7,y-17,17,white,false,299)
                symbol("chevron.right",px+188,y,23,c)
                button(.duel(item.0),px,y,441,84)
            }
            box(mid+185,116,441,78,20,0x283450,0x162139,0x566381)
            symbol("lock.fill",mid+19,116,32,0x9daec7)
            label("PvP Online",mid+191,129,22,0xc1cce0)
            label("Coming soon",mid+191,102,16,0x9daec7)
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

    private func duelPlatforms(_ offset:Double,_ ground:Double,_ scale:Double) {
        // Use the Sky Citadel's marble path with the same 12% top trim.
        let marble=Ink.art("path12")
        if ground>0 {
            fill(mid,(ground-10)/2,w,ground-10,0x171226)
            let step=878*scale
            let first=Int(floor(-offset/step))
            for i in first...(first+Int(ceil(w/step))) {
                send(marble,offset+(Double(i)+0.5)*step,ground-94+0.12*188,step+44,188)
            }
        }
        for l in DuelMatch.ledges {
            let px=offset+l.x*scale,py=ground+l.y,span=l.w*scale
            if py < -25 || py>h+60 || px+span/2<0 || px-span/2>w {continue}
            send(marble,px,py-24+0.12*48,span+4,48)
        }
    }
    private func duelField(_ room:DuelRoom,_ match:DuelMatch) {
        let frame=room.display(match),scale=w/DuelMatch.viewWidth
        let clock=p.reduced ? 0:room.clock
        let positions=(0...1).map{room.position($0)}
        let ground = -DuelMatch.viewBottom(at:positions[room.side].y)
        let offset = -room.viewLeft*scale
        let protection=frame.protectionOpacity(reduced:p.reduced)
        duelPlatforms(offset,ground,scale)
        // As in the field, seals and spell backgrounds go behind the rigs.
        var foreground=[Effect]()
        for e in frame.effects where e.id>=0 {
            // A buff echo or a teleport afterimage would give away a hidden rival.
            if e.side != room.side,frame.players[e.side].hidden {
                let skill=match.heroes[e.side].skill(e.id)
                if skill.buff || Skill.card(e.id) {continue}
            }
            duelCast(e,room,match,frame,ground,scale,offset,&foreground)
        }
        // Draw the local hero in front when both occupy the same point.
        for i in [1-room.side,room.side] {
            let s=frame.players[i],hero=match.heroes[i],c=i==0 ? ruby:ice
            if s.hidden && i != room.side {continue}
            let px=offset+positions[i].x*scale,py=ground+positions[i].y
            if i != room.side && (px<0 || px>w || py+61<0 || py+61>490+hudRise) {
                let horizontal=px<0 || px>w
                let direction=horizontal ? (px<0 ? "left":"right"):(py<0 ? "down":"up")
                let x=horizontal ? (px<0 ? inset+28:right-28):px.clamped(inset+245,right-345)
                let y=horizontal ? 411+hudRise:py<0 ? bottom+34:461+hudRise
                box(x,y,48,36,16,0x283456,0x131735,c)
                symbol("chevron."+direction+".2",x,y,23,c)
                if px < -195 || px>w+195 || py < -200 || py>h+60 {continue}
            }
            let opacity=s.opacity(protection:protection)
            var motion=HeroMotion(gait:room.gaits[i],
                                  airborne:s.motion.grounded ? 0:1,dash:s.dash>0 ? 1:0,idleTime:clock,hurt:s.flinch/0.14)
            if let strike=frame.effects.last(where:{
                $0.side==i && $0.id>=0 && !Skill.card($0.id) && !hero.skill($0.id).buff
            }) {
                strike.motion(hero,scale,&motion)
            }
            if s.motion.grounded {
                light("haze",0x311734,px,py,163,0.77*opacity,0,0.17,false,false)
                light("ring",c,px,py,148,opacity,0,0.22)
            }
            if s.root>0 {light("sigil",0x40ff9a,px,py+12,153,1,clock,0.37)}
            var model=room.models[i]
            model.reduced=p.reduced
            if room.walkers[i].kind != nil {
                walkingFollower(room.walkers[i],-offset,ground,clock,room.petReactions[i],opacity:opacity,scale:scale)
            } else if let pet=hero.pet,pet.airborne {
                petBeside(pet,px,py,s.face,clock,motion:motion,vy:s.vy,wings:model.looks.wearing[1],
                          reaction:room.petReactions[i],opacity:opacity)
            }
            avatar(model,px,py,DuelRoom.heroHeight,s.face,opacity,motion)
            shieldArt(px,py,s.shieldTime)
            if !s.hidden {
                let name=hero.name
                let separation=frame.players[1-i].hidden ? 180:abs(positions[0].x-positions[1].x)*scale
                let space=abs(positions[0].y-positions[1].y)>56 ? 170:max(98,min(170,separation-5))
                worldName(name,px,py-17*WorldPlate.scale,16,white,true,space)
                worldTitle(HeroTitle(rawValue:hero.title) ?? .rookie,px,py,min(space,145),23)
            }
        }
        for fx in foreground {effect(fx,0,0)}
        for e in frame.effects where e.id<0 {
            duelHit(e,match.heroes[1-e.side],offset+e.x*scale,ground+e.y,frame.time-e.age)
        }
        shifted(hudRise) {duelMeters(room,match,frame)}
        if let winner=frame.winner {
            shifted(panelOffset) {duelResult(room,match,frame,winner,clock)}
            return
        }
        if frame.time>=0 {
            combatPad(frame.players[room.side])
            if !skillPress.isEmpty {skillInspection()}
        }
        if frame.time<0.65 {shifted(panelOffset) {countdown(frame.time,clock)}}
        orb(.duel(.exit),"xmark",mid,555+hudRise,53)
        if room.confirmExit {
            buttons.removeAll()
            shifted(panelOffset) {duelExitPrompt()}
        }
    }
    private func duelExitPrompt() {
        cover(0x0b1028,0.68)
        box(mid,304,563,224,28,0x39436c,0x121631,gold)
        label(tr("arena.quit"),mid,349,28,gold,true,501)
        pill(.duel(.cancel),tr("arena.stay"),mid-123,260,213,true)
        pill(.duel(.back),tr("arena.exit"),mid+123,260,213)
    }
    private func duelResult(_ room:DuelRoom,_ match:DuelMatch,_ frame:DuelFrame,_ winner:Int,_ clock:Double) {
        cover(0x0d1027,0.65)
        box(mid,301,576,320,27,0x42315a,0x121633,gold)
        let won=winner==room.side
        light("sigil",won ? gold:ice,mid,368,160,0.42,clock*0.65)
        label(tr(winner==2 ? "arena.draw":won ? "arena.win":"arena.lose"),mid,365,48,won ? gold:white,true)
        if frame.timedOut {
            // A fractional heal can decide a close match even when the
            // rounded HUD values are equal. Show the deciding digits.
            var values=frame.players.map{Int(ceil($0.hp)).formatted()}
            if !frame.scoreless && values[0]==values[1] {values=frame.players.map{String($0.hp)}}
            label(tr("arena.timeout")+"   •   HP  "+values.joined(separator:"  –  "),mid,302,22,pale,true,505)
        } else {
            label(winner==2 ? "0   :   0":match.heroes[winner].name+"   •   "+tr("arena.champion"),mid,302,24,pale,true,430)
        }
        if frame.scoreless {
            label(tr("arena.equalHP"),mid,263,20,ice,true,497)
        } else if let result=room.result {
            label("PvP  +\(result.rawValue)    •    \((p.pvp ?? PvPRecord()).points.formatted()) pts",mid,263,21,gold,true,488)
        } else if match.bot != nil {
            label(language == .th ? "ฝึกกับบอท • ไม่นับสถิติ PvP":"Practice • Unranked",mid,263,18,ice,false,443)
        }
        if match.bot != nil {
            pill(.duel(.bots),tr("arena.back"),mid-125,209,210)
            pill(.duel(.fight),tr("arena.again"),mid+125,209,236,true)
        } else {pill(.duel(.back),tr("arena.back"),mid,209,253,true)}
    }
    private func duelMeters(_ room:DuelRoom,_ match:DuelMatch,_ frame:DuelFrame) {
        let len=mid-inset-52
        for i in 0...1 {
            let dir=i==0 ? 1.0:-1,edge=i==0 ? inset:right
            let s=frame.players[i],hero=match.heroes[i],c=i==0 ? ruby:ice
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
        let tint=frame.timeLeft<=10 ? ruby:gold
        box(mid,496,86,36,15,0x314463,0x111833,tint)
        label(frame.timerText,mid,496,21,tint,true,72)
        if frame.protected {
            let remaining=Int(ceil(DuelFrame.protectionDuration-frame.time-1e-9))
            symbol("shield.fill",mid,455,36,ice)
            label(String(remaining),mid,456,19,navy)
        }
    }
    private func countdown(_ t:Double,_ clock:Double) {
        let go=t>=0,phase=go ? t/0.65:1-(ceil(-t)+t),opacity=go ? min(1,2-2*phase):1
        let fit=min(1,(right-inset)/1360)
        let scale=fit*(p.reduced ? 1:1+0.17*expDecay(phase*9))
        let y=306.0
        cover(0x120c2d,0.22*opacity)
        light("haze",0x180827,mid,y,448,0.92*opacity,0,0.91,false,false)
        light("sigil",0xffad45,mid,y,276*fit,0.73*opacity,clock*0.55)
        light("ring",gold,mid,y,224*scale,opacity,clock*0.35)
        for sign in [-1.0,1] {
            for j in 0..<3 {
                let n=Double(j)
                send(.panel(112,13,6,0xfff7cc,0xdf8125,0xffd26d),mid+sign*(113-n*5)*fit,y+13-16*n,(47-n*11)*fit,9,opacity,sign*0.24)
            }
            light("star",gold,mid+sign*105*fit,y+11,49*fit,opacity,clock*2)
        }
        let text=go ? "FIGHT!":"\(Int(ceil(-t)))"
        let ink=Ink.label(text,go ? 50:105,0xffedab,true),image=paint.fetch(ink)
        send(ink,mid,y+2,Double(image.width)*0.5*scale,Double(image.height)*0.5*scale,opacity)
        if !go {
            for n in 1...5 {
                let c=Double(n)<=ceil(-t) ? gold:0x58466b
                send(.panel(15,15,3,c,c,-1),mid+Double(n-3)*22,y-71*fit,11,11,1,.pi/4)
            }
        }
    }
    private func duelCast(_ e:DuelEffect,_ room:DuelRoom,_ match:DuelMatch,_ frame:DuelFrame,
                          _ floor:Double,_ scale:Double,_ offset:Double,_ front:inout [Effect]) {
        let hero=match.heroes[e.side],skill=hero.skill(e.id)
        let feet=Joint(offset+e.x*scale,floor+e.y),dir=e.dir
        let caster=frame.players[e.side],foe=frame.players[1-e.side]
        let current=Joint(offset+caster.x*scale,floor+caster.y)
        let target=Joint(offset+e.targetX*scale,floor+e.targetY+50)
        let hue=Job.all[hero.job].hue,time=frame.time-e.age
        var model=room.models[e.side]
        model.reduced=p.reduced
        func emit(_ fx:Effect) {
            guard let sample=fx.sample(e.age) else {return}
            if sample.kind == .seal {effect(sample,0,0)} else {front.append(sample)}
        }
        if e.id>0 && !skill.buff && !Skill.card(e.id) && e.age<0.44 {
            let master=e.id==6
            Effect.sparks(feet.x,feet.y+(master ? 54:48),hue,master ? 15:16,p.reduced,time,emit)
        }
        if skill.spell != nil {
            let center=feet+Joint(0,54)
            var cast=Invocation(skill:skill,origin:center,target:center,dir:dir,age:e.age)
            if e.id==6 || e.id==9 {
                let field=MasterField(origin:feet+Joint(0,60),dir:dir,left:offset+e.viewLeft*scale,
                                      bottom:floor+DuelMatch.viewBottom(at:e.y),width:w)
                let end=e.id==6 ? Joint(field.edge,field.origin.y):field.supremeFocus(skill)
                cast=Invocation(skill:skill,origin:field.origin,target:end,dir:dir,age:e.age,field:field)
                if skill.wormhole && !foe.hidden && DuelMatch.inView(foe.x,left:e.viewLeft)
                    && DuelMatch.inView(height:foe.y,from:e.y) {
                    cast.beamTarget=Joint(offset+foe.x*scale,floor+foe.y+50)
                }
                if e.id==9 && e.age<0.68 {
                    light("sigil",hue,current.x,current.y+49,302,0.94,p.reduced ? 0:frame.time*2)
                }
            }
            if e.age<cast.duration {
                invocation(cast,skill.buff ? current+Joint(0,54):cast.origin,cast.target)
            }
            return
        }
        guard e.age<1 else {return}
        let aim=skill.bowAim(target.x-feet.x,e.targetY-e.y)
        for fx in Effect.castEffects(model,skill,e.style(skill),feet,dir,target:target,aim:aim) {emit(fx)}
        if e.id==Skill.teleport {
            let dest=(e.x+dir*DuelMatch.viewWidth*Skill.travelFraction).clamped(56,DuelMatch.width-56)
            let end=offset+dest*scale
            emit(Effect(kind:.portal,x:end,y:feet.y+51,color:skill.color,size:162,life:0.44,angle:dir))
            if !p.reduced {
                Effect.sparks(end,feet.y+40,0x7dffeb,14,false,time,emit)
                for i in 1...6 {
                    let fraction=Double(i)/7
                    let life=0.09+fraction*0.13
                    if e.age<life {
                        avatar(model,feet.x+(end-feet.x)*fraction,feet.y,HeroPose.height,dir,
                               (1-e.age/life)*0.32,HeroMotion(dash:1))
                    }
                }
            }
        } else if skill.buff && !caster.hidden && e.age<0.34 {
            avatar(model,feet.x-dir*114*e.age,feet.y,HeroPose.height,dir,(1-e.age/0.34)*0.32,HeroMotion(dash:1))
        }
    }
    private func duelHit(_ e:DuelEffect,_ attacker:DuelHero,_ x:Double,_ feet:Double,_ time:Double) {
        let hue=Job.all[attacker.job].hue,y=feet+50
        let source=e.source ?? 0
        func emit(_ fx:Effect) {
            if let sample=fx.sample(e.age) {effect(sample,0,0)}
        }
        if let fx=Effect.onHit(attacker.skill(source).strikeID,x,y,feet,hue) {emit(fx)}
        for (flag,id) in [(1,8),(2,11)] where (e.passives ?? 0)&flag != 0 {
            let passive=attacker.skill(id)
            emit(Effect(kind:.number,x:x,y:y+82,color:passive.color,size:19,life:0.62,vy:38,text:passive.name))
            Effect.passive(attacker.job,20+id,x,y,e.dir) { fx in
                var delayed=fx;delayed.age-=0.05;emit(delayed)
            }
        }
        Effect.impact(x,y,hue,e.critical,e.amount,18*sin(time*61),40*cos(time*47),emit)
        let count=source==6 || source==9 ? 2:e.critical ? 11:6
        if e.age<0.44 {Effect.sparks(x,y,hue,count,p.reduced,time,emit)}
    }
}
