import Foundation
import CoreGraphics

extension TownSprite {
    func nameplate(at foot:Joint)->CGRect {
        role==7 ? rect(foot.x,foot.y-15,127,27):rect(foot.x,foot.y-14,86,25)
    }
}

extension Game {
    // The scenery runs in world time and never touches the combat random stream.
    func sky(_ stage:Stage,_ offset:Double,_ title:Bool=false) {
        let theme=stage.theme,variant=stage.variant
        let time=p.reduced ? 0:b.clock
        let altitude=title ? 0:b.camY/Stage.ceiling
        let zoom=[1.0,1.08,1.14,1.04][variant]
        let sw=max(1590,w+132,(h+48)*1120/457)*zoom,sh=sw*457/1120
        let pan=[0.88,0.60,0.37,0.71][variant]-0.36*offset.clamped(0,1)
        let cx=mid+(sw-w)*(pan-0.5),cy=midY(sh,altitude)
        send(.art(stage.backdrop),cx,cy,sw,sh)
        let cast=[0x162651,0xff9d56,0x322572,0x911449][variant]
        cover(cast,[0.09,0.12,0.18,0.11][variant])
        send(.panel(4,140,0,0x2d457a,0x142347,-1),mid,canvasCenter,w,h,0.09+0.09*altitude)
        if title {return}
        // Second plane. Small moving details drift at a different speed from the skyline.
        let t=Double(stage.id)*0.77
        let speed=[13.0,4,6,52,6,5,9,4,17,86,23,34,16,5,12][theme]
        let amount=[1,2,3,1][variant]
        for i in 0..<amount {
            let n=Double(i),distance=w+360
            let travel=(distance*(0.27+n/Double(amount))+time*speed-b.cam*0.17+t*112+distance*3).truncatingRemainder(dividingBy:distance)
            let x=travel-180
            let py=380+panelOffset+66*sin(t+n*9.2)+sin(time*0.77+t+n)*10-altitude*75
            let size=[66.0,59,58,62,55,68,43,64,39,56,64,56,80,99,77][theme]*(1-0.13*n)
            art("drift\(theme)",x,py,size,0.81,0.045*sin(time+t+n))
        }
        let tint=[0xffdb82,0xff9c70,0xcfff88,0xff67e9,0x67ffff,0xffdf65,0xffadc8,0xffba57,0xffefe2,0x85cfff,0xff6e3a,0xe67dfa,0xffeda6,0xa0ceff,0xffde9d][theme]
        let storm=theme==13
        if storm && !p.reduced {
            let period=5.7-Double(variant)*0.48
            let age=(time+Double(variant)*1.45).truncatingRemainder(dividingBy:period)
            if age<0.68 {
                let intensity=(1-eased(age,0.06,0.68))*eased(age,0,0.045)
                let cycle=Int((time+Double(variant)*1.45)/period)+variant
                let x=(0.16+Double((cycle*37)%67)*0.01)*w
                send(.flare("fork",0x60beff),x,414,340,472,intensity,0,cycle%2==0,true)
                light("haze",0xa2daff,x,414,512,0.32*intensity,0,1.6)
                cover(0xc8eaff,0.09*intensity)
            }
        }
        let rain=storm || theme==4
        for i in 0..<(p.reduced ? 0:rain ? 46:22) {
            let phase=Double(i)*3.3+time
            let px=(Double(i*197)+time*Double(rain ? 85:7+i%13)+sin(phase)*10).truncatingRemainder(dividingBy:w)
            let py=h-(Double(i*87)+time*Double(rain ? 515+i%33:16+i%27)).truncatingRemainder(dividingBy:h)
            if rain {send(.panel(3,3,0,tint,tint,-1),px,py,18,1.35,0.52,-1.41)}
            else if theme==6 || theme==8 {
                send(.flare("haze",0xffb6ce),px,py,18,8,0.82,phase)
            } else {
                light(i%3==0 ? "star":"haze",tint,px,py,Double(8+i%8),0.56+0.27*sin(phase),phase)
            }
        }
    }
    private func midY(_ height:Double,_ altitude:Double)->Double {
        canvasCenter+min(44,(height-h)/2-1)*(0.66-altitude*1.63)
    }
    private func groundGear(_ scroll:Double,_ base:Double) {
        for pile in p.piles {
            let x=pile.x-scroll,y=base+pile.y
            guard x > -50,x<w+50,y > -80,y<h,let gear=pile.items.last else {continue}
            let hue=gear.frameColor,dy=p.reduced ? 0:sin(b.age*3+pile.x)*2.5
            light("haze",0x201534,x,y+3,70,0.82,0,0.21,false,false)
            light("ring",hue,x,y+3,54,0.9,0,0.24)
            box(x,y+27+dy,38,38,11,0x39446b,0x10132a,hue,0.94)
            picture(gear,x,y+27+dy,32)
            if gear.starred {symbol("star.fill",x+15,y+42+dy,13,gold)}
            if pile.items.count>1 {label("×\(pile.items.count)",x,y+9+dy,14,white,true,48)}
        }
    }
    private func gearFlights(_ scroll:Double,_ base:Double) {
        for pickup in b.pickups {
            let t=((b.age-pickup.start)/GearPickup.duration).clamped(0,1)
            let at=pickup.origin.toward(Joint(b.x,b.y+45),eased(t))
            let x=at.x-scroll,y=base+at.y+(p.reduced ? 0:sin(.pi*t)*53)
            let size=36*(1-0.72*t*t)
            light("haze",pickup.gear.frameColor,x,y,size*2.1,1-t*t)
            picture(pickup.gear,x,y,size,1-t*t*t)
        }
    }
    // Street markers can reach a roof above. Draw all NPC names last, at
    // the same point below their feet regardless of player proximity.
    private func npcNames(_ scroll:Double,_ base:Double) {
        func drawName(_ sprite:TownSprite,_ foot:Joint,_ tint:Int) {
            let plate=sprite.nameplate(at:foot).offsetBy(dx:-scroll,dy:base)
            guard plate.intersects(CGRect(x:0,y:0,width:w,height:h)) else {return}
            box(plate.midX,plate.midY,plate.width,plate.height,11,0x262f49,0x131832,tint)
            label(tr(sprite.nameKey),plate.midX,plate.midY,15,tint,false,plate.width-8)
        }
        if let city=b.camp {
            for npc in city.people {drawName(npc.sprite,npc.foot,city.tint)}
        } else if !b.inSecret {drawName(b.traveler.sprite,b.traveler.foot,b.traveler.tint)}
    }

    // Only the player's name moves aside. Keep the title at its usual height.
    private func playerNameX(_ width:Double)->Double {
        let player=rect(b.x,b.y-16,width,24)
        func beside(_ npc:CGRect)->Double? {
            guard player.intersects(npc.insetBy(dx:-4,dy:0)) else {return nil}
            let spacing=width/2+4
            return b.x<npc.midX ? npc.minX-spacing:npc.maxX+spacing
        }
        if let city=b.camp {
            for npc in city.people {
                if let x=beside(npc.sprite.nameplate(at:npc.foot)) {return x}
            }
        } else if !b.inSecret,let x=beside(b.traveler.sprite.nameplate(at:b.traveler.foot)) {return x}
        return b.x
    }

    func world() {
        let st=b.stage, c=p.hero.hue, now=b.age
        let shake = p.reduced ? 0:b.shake
        let scroll=b.cam+sin(now*120)*shake,base=145-b.camY+cos(now*85)*shake*0.66
        paint.showTown(b.camp?.zone)
        if let city=b.camp {campTown(city,scroll,base)}
        else {
            sky(st,b.cam/max(1,st.width-w))
            if b.burst>0 {cover(0x100b39,(p.reduced ? 0.22:0.66)*sin(b.burst/0.68*Double.pi))}
            let ground=Ink.art(st.path)
            let trim=[0.15,0.13,0.11,0.12,0.11,0.13,0.16,0.12,0.09,0.12,0.10,0.09,0.12,0.12,0.12][st.theme]
            let step=878.0
            if base>0 {
                fill(mid,(base-10)/2,w,base-10,0x171226)
                let tile=Int(floor(scroll/step))
                for i in tile...(tile+Int(ceil(w/step))) {
                    send(ground,(Double(i)+0.5)*step-scroll,base-94+trim*188,step+44,188)
                }
            }
            for l in b.ledges where base+l.y > -25 && base+l.y<h+82 && abs(l.x-scroll-mid)<mid+l.w {
                send(ground,l.x-scroll,base+l.y-24+trim*48,l.w+4,48)
            }
        }
        for gate in b.gates {
            let tx=gate.foot.x-scroll,ty=base+gate.foot.y+62
            let forward=b.camp==nil ? gate.to>st.id:gate.to==st.id
            let color=forward ? 0x5bf7ff:0xd39bff
            light("haze",0x162247,tx,ty,119,0.94,0,1.34,false,false)
            light("ring",color,tx,ty,92,0.94,0,1.52)
            light("sigil",color,tx,ty,107,0.72,now*0.9)
            light("ring",color,tx,ty-59,140,0.82,0,0.2)
            for n in 0..<6 {
                let t=(Double(n)/6+now*0.44).truncatingRemainder(dividingBy:1)
                light("star",color,tx+sin(t*9)*35,ty-58+139*t,18,0.9)
            }
            label(gate.passage == .exit ? tr("secret.exit"):gate.campMap != nil ? tr("camp.gate"):"MAP "+gate.name,tx,ty+71,17,white,true)
        }
        for event in b.invocations where event.skill.wormhole {
            astralCollapse(event,event.target+Joint(-scroll,base),1)
        }
        for defeat in b.defeats {
            let px=defeat.foe.x-scroll,py=base+defeat.foe.y
            let pad=defeat.foe.boss ? 440.0:195.0
            if px > -pad && px<w+pad && py > -pad && py<h+pad {
                defeatedCreature(defeat,px,py)
            }
        }
        for f in b.enemies {
            let px=f.x-scroll,py=base+f.y,sz=f.info.size,col=f.info.color
            let firing=f.pattern == .beam && (f.cast>0 || f.duration>0)
            let charge=f.cast>0 && f.charge>0 ? 1-f.cast/f.charge:0
            if !firing && (px < -230 || px>w+230 || py < -max(280,sz) || py>h+60) {
                // A visible player can be targeted from the next platform or beyond the camera.
                if f.cast>0 {danger(f,scroll,base,charge)}
                continue
            }
            light("haze",0x1e0d28,px,base+f.base,sz*1.16,0.67,0,0.22,false,false)
            if let arc=f.flight {
                let tail=sz*(0.7+1.7*arc.lift)
                light("haze",col,px-f.face*tail*0.47,py+sz*0.40,tail,0.68*arc.tuck,0,0.24)
                light("ring",col,px,py+28,sz,0.65*arc.tuck,0,0.28)
            }
            if f.fury && f.species != Species.axiom {light("sun",col,px,py+sz/2,sz*1.5,0.42,now)}
            if f.cast>0 {
                light("sigil",col,px,py+sz*0.5,sz*1.30,0.36+0.28*charge,p.reduced ? 0:-now*3)
                danger(f,scroll,base,charge)
                label("!",px,py+sz+39,31,0xff6256,true)
            }
            creature(f,px,py,sz)
            if firing {coreBeam(f,scroll,base,charge)}
            if f.flash>0 {light("haze",0xffddb4,px,py+sz/2,sz*1.15,f.flash*(p.reduced ? 0.8:2.6),0,1,false,false)}
            if f.stun>0 {light("sigil",0x56ff8e,px,py+24,sz*1.74,0.9,now,0.42)}
            if !f.boss && (f.active || f.hp<f.full || abs(f.x-b.x)<233) {
                let ty=py+sz+19
                bar(f.hp/f.full,px,ty-10,75,10,0xff5d6a)
                label("Lv.\(f.level)  \(f.info.name)",px,ty+6,16,white,true,156)
            }
        }
        if let city=b.camp {
            campPeople(city,scroll,base)
            if let rain=city.stoneRain {campStones(rain,scroll,base)}
        }
        else {
            if !b.inSecret {traveler(scroll,base)}
            groundGear(scroll,base)
        }
        let px=b.x-scroll,py=b.y+base
        light("haze",0x210a26,px,base+(b.grounded ? b.y:0),130,0.7,0,0.21,false,false)
        if b.inv>0 && b.age>1 && b.blink<=0 && !Dash.protected(b.dodge) {
            light("ring",c,px,py+54,141,0.7)
        }
        if b.burst>0 {light("sigil",c,px,py+49,302,0.94,now*2)}
        // Put ground glyphs behind the fighter and keep the sword silhouette clear.
        for e in b.effects where e.age>=0 && e.kind == .seal {effect(e,scroll,base)}
        for cast in b.invocations where !cast.skill.wormhole {
            let shift=Joint(-scroll,base)
            let source=cast.companion ? b.ally.map{Joint($0.x-scroll,base+$0.y+54)}:Joint(px,py+54)
            let start=cast.skill.buff ? (source ?? cast.origin+shift):cast.origin+shift
            invocation(cast,start,cast.target+shift)
        }
        if b.camp==nil && p.veiled {
            light("ring",0x66e9ff,px,py+4,134,0.92,0,0.29)
            light("sigil",0x7fc8ff,px,py+50,148,0.44,p.reduced ? 0:now)
        }
        if b.camp != nil {townArt(scroll,base)}
        companionArt(scroll,base)
        promotionArt(px,py,front:false)
        var pose=b.heroMotion
        if b.camp != nil {pose.emotion=town.speech?.motion}
        avatar(p,px,py,HeroPose.height,b.face,b.heroOpacity,pose)
        promotionArt(px,py,front:true)
        if let city=b.camp {campMarkers(city,scroll,base)}
        if b.camp != nil || (!b.concealed && !p.veiled) {
            let name=p.displayName
            let width=min(184,Double(paint.fetch(.label(name,16,white,true)).width)*0.5+20)
            // Both plates follow the feet, even beneath the HUD controls.
            let nameX=playerNameX(width)-scroll,nameY=py-16
            box(nameX,nameY,width,24,10,0x0b3553,0x0c1832,0x6cbcdc,0.9)
            label(name,nameX,nameY,16,white,true,width-12)
            titlePlate(p.equippedTitle,px,nameY-28,151,25)
        }
        if b.shield>0 {shieldArt(px,py+54,b.shield)}
        for shot in b.bullets where shot.delay<=0 {
            let x=shot.x-scroll,y=base+shot.y,angle=atan2(shot.vy,shot.vx)
            let sz=shot.r*3.8
            light("haze",shot.color,x,y,sz*1.86,0.94,0,1,false,false)
            send(.danger(.boundary),x,y,shot.r*2.55,shot.r*2.55,0.95)
            light(shot.kind == .wave ? "blade":shot.kind == .mine ? "sigil":"sun",shot.color,x,y,sz,1,shot.kind == .wave ? angle:now*5)
            light("star",0xffffff,x,y,sz*0.62,1,now*2)
        }
        for e in b.effects where e.age>=0 && e.kind != .seal {effect(e,scroll,base)}
        gearFlights(scroll,base)
        npcNames(scroll,base)
        if b.blink>0.92 && !p.reduced {cover(0xff3151,0.12)}
    }
    func seekerPulse(_ x:Double,_ y:Double,_ dir:Double,_ t:Double) {
        let length=max(0,dir>0 ? w-x:x),alpha=(1-t*t)*(p.reduced ? 0.42:0.9)
        guard length>0,alpha>0 else {return}
        let center=x+dir*length*0.5
        fill(center,y,length,2,0xffea9b,alpha)
        for sign in [-1.0,1] {
            fill(center,y+sign*Skill.seekerHeight*t,length,1.4,0xff9551,alpha*0.66)
        }
        if !p.reduced {
            light("ring",0xffbd64,x+dir*length*t,y,151,alpha,.pi/2,0.28)
            light("star",0xffeab4,x+dir*length*t,y,85,alpha)
        }
    }
    func effect(_ e:Effect,_ scroll:Double,_ base:Double) {
        let x=e.x-scroll,y=e.y+base,k=e.t,s=e.size,c=e.color,a=1-k,ang=e.angle
        if x < -s || x>w+s {return}
        switch e.kind {
        case .portal:
            let span=s*(0.72+0.36*sin(k * .pi))
            let intensity=a*(p.reduced ? 0.39:0.92)
            light("haze",0x5442fe,x,y,span*1.5,intensity,0,0.7)
            light("ring",c,x,y,span,intensity,ang*0.14,0.41)
            light("ring",0xe2fcff,x,y,span*0.87,intensity,ang*0.14,0.38)
            light("sigil",0x994bff,x,y,span*0.68,intensity,k*2.2)
            if !p.reduced {
                for j in -2...2 {
                    light("blade",c,x-ang*s*k*0.62,y+Double(j)*19,s*1.47,intensity*0.6,0,0.023)
                }
            }
        case .echo: avatar(p,x,y,HeroPose.height,ang,a*0.32,HeroMotion(gait:b.gait,airborne:b.airBlend,dash:1))
        case .number: label(e.text,x,y,Int(s)+(k<0.1 ? 4:0),c,true,320,min(1,a*3.5))
        case .smoke:
            for n in -2...2 {light("haze",c,x+Double(n)*s*k*0.26,y+k*12,s*0.53,a*0.64,0,0.36)}
        case .spark:
            light("star",c,x,y-k*k*62,s*(1.08-k),a*0.85,ang,0.52)
        case .scan:seekerPulse(x,y,ang,k)
        case .wave:
            light("cut6",c,x,y,s,a*0.94,-ang*0.82,1,ang<0,false)
            light("cut6",c,x,y,s*0.84,a*0.43,-ang*0.96,1,ang<0)
        case .whirl,.seal:
            let radius=s*(0.68+0.35*sin(k*2.76))
            let power=e.kind == .seal ? (p.reduced ? 0.22:0.56):1
            light("sigil",c,x,y,radius,(1-k*k)*power,k*3.1)
            light("ring",c,x,y,radius*(1.53-0.6*k),a*0.66*power)
            if e.kind == .whirl {
                light("haze",0x19092d,x,y,radius,0.95*a,0,1,false,false)
                for i in 0..<4 {light("blade",c,x,y,radius*0.86,a,Double(i)*1.57-k*5)}
            }
        case .burst:
            let power=a*(p.reduced ? 0.36:0.85)
            light("haze",c,x,y,s*1.18,power*0.30)
            light("sun",c,x,y,s*(0.47+k),power*0.78,k*1.5,1,false,false)
            light("ring",c,x,y,s*(0.32+k),power*0.72)
        case .lightning:
            light("bolt",c,x,y+s*0.4,s*0.7,a,0,1.5)
            light("sun",c,x,y,s*0.51,a,k*2)
        case .columns,.root:
            light("sigil",c,x,y,s*1.16,a,0,0.37)
            for i in -3...3 {
                let offset=Double(i)*s*0.135
                let size=s*(0.5-abs(Double(i))*0.06)*sin(k*Double.pi)
                let tx=x+offset
                light(e.kind == .root ? "blade":"star",c,tx,y+size*0.46,s*0.21,1-k*k,-Double(i)*0.14,0.12+size*5/s)
                light("haze",c,tx,y+size*0.32,s*0.34,a,0,1.7)
            }
        case .hawk:
            light("haze",c,x,y,s,0.91)
            for i in 0...4 {
                let off=Double(i)
                light("blade",c,x-ang*off*27,y+off*21,s*(0.93-off*0.1),1-k*k,ang*(off*0.23-0.19),0.57+sin(k*9)*0.19,ang<0)
            }
            light("sun",c,x+ang*120,y,s*0.53,1,k*2)
        case .drop:
            let yy=y+sin(k*Double.pi)*112
            light("haze",c,x,yy,78)
            if e.text.isEmpty {symbol("circle.inset.filled",x,yy,s,c)}
            else if e.text.hasPrefix("stone"),let i=Int(e.text.dropFirst(5)) {send(.jewel(i),x,yy,s,s,1,k*3)}
            else if e.text.hasPrefix("card"),let id=Int(e.text.dropFirst(4)) {cardPortrait(id,x,yy,s*0.82)}
            else {art(e.text,x,yy,s)}
        case .arrow:
            let length=Bow.arrow*HeroPose.height/100
            light("haze",c,x-cos(ang)*s*0.48,y-sin(ang)*s*0.48,s*1.7,1,ang,0.12)
            send(.shaft,x-cos(ang)*length/2,y-sin(ang)*length/2,length,length*0.16,1,ang)
            light("star",c,x,y,s*0.42,1,ang,0.58)
        case .beam,.meteor,.star:
            light("haze",c,x-cos(ang)*s*0.48,y-sin(ang)*s*0.48,s*1.7,1,ang,0.42)
            light("sun",c,x,y,s,1,k*4.6,0.798)
        }
    }
}

extension Game {
    // All distances are in world units around the cast or hit point. Preview
    // and combat share this timeline, including reduced-motion behaviour.
    func invocation(_ cast:Invocation,_ start:Joint,_ end:Joint,_ zoom:Double=1) {
        if cast.skill.wormhole {astralCollapse(cast,end,zoom);return}
        if cast.skill.id==6 {masterArt(cast,start,zoom);return}
        guard let id=cast.skill.spell else {return}
        let t=cast.age/cast.duration,dir=cast.dir
        let fade=eased(t,0,0.095)*(1-eased(t,0.56,1))
        guard fade>0 else {return}
        let u=eased(t,0,0.21),impact=eased(t,0.05,0.29)
        let rise=eased(t,0,0.49),spin=p.reduced ? 0.0:t
        let scale=zoom*(p.reduced ? 0.78:1),opacity=fade*(p.reduced ? 0.70:1)
        let point=cast.skill.buff ? start:end
        let colors=[0x63edff,0xff414a,0xffbd42,0xffa131,0xff6042,
                    0x48efff,0xac92ff,0x9672ff,0xef5bff,0x5dffed,
                    0xffdf70,0x4dfba6,0x83ffbc,0xffb532,0x619eff,
                    0xbe6dff,0xfa335c,0x984dff,0xff3f6a,0xeb275b]
        let c=colors[id]
        func at(_ x:Double,_ y:Double)->Joint {point+Joint(x*dir,y)*scale}
        func glow(_ key:String,_ loc:Joint,_ size:Double,_ a:Double=1,_ angle:Double=0,_ ratio:Double=1) {
            light(key,c,loc.x,loc.y,scale*size,a*opacity,angle,ratio)
        }
        func image(_ loc:Joint,_ size:Double,_ angle:Double=0,_ a:Double=1,_ flip:Bool=false) {
            let d=scale*size
            light("haze",0x10082f,loc.x,loc.y,d*1.22,a*fade*0.78,0,1,false,false)
            send(.art("spell\(id)"),loc.x,loc.y,d,d,a*opacity,angle,flip,true)
        }
        func orbit(_ count:Int,_ radius:Double,_ cy:Double,_ depth:Double,_ velocity:Double,_ size:Double) {
            if p.reduced {return}
            for n in 0..<count {
                let a=Double(n)*2*Double.pi/Double(count)+spin*velocity
                let at=at(cos(a)*radius,cy+sin(a)*radius*depth)
                glow("star",at,size*(1+sin(a)*0.28),0.88,a)
            }
        }
        func streak(_ from:Joint,_ to:Joint,_ width:Double,_ a:Double=0.7) {
            let v=to-from,mid=(to+from)*0.5
            light("haze",c,mid.x,mid.y,v.length,opacity*a,v.angle,width*scale/max(1,v.length))
        }
        if cast.skill.id==9,let field=cast.field,!p.reduced {
            let sweep=field.supremeSweep(cast.skill.job)
            let x0=start.x+(sweep.start-field.origin.x)*zoom
            let x1=start.x+(sweep.end-field.origin.x)*zoom
            let bottom=start.y+(field.bottom-field.origin.y)*zoom
            let progress=eased(t,0,0.22)
            for i in 0..<7 {
                let n=Double(i)
                let a=Joint(x0,bottom+(56+n*80)*zoom),z=Joint(x1,a.y)
                if id==3 {
                    let col=Joint(a.x+(z.x-a.x)*(n+0.5)/7,bottom+587*zoom)
                    let tip=col-Joint(0,570*zoom*progress)
                    streak(col,tip,23,0.58);glow("star",tip,69)
                } else if id==13 {
                    let tail=Joint(x0+((n+0.5)*field.width/7+47)*zoom,bottom+590*zoom)
                    let head=tail-Joint(94,561)*(progress*zoom)
                    streak(tail,head,24,0.68);glow("blade",head,112,0.88,-1.74,0.32)
                } else {
                    let tip=a.toward(Joint(x1,bottom+(536-n*80)*zoom),progress)
                    streak(a,tip,23,0.74);glow("star",tip,47)
                }
            }
        }
        if cast.skill.buff {
            glow("sigil",at(0,-50),u*222,0.74,0,0.29)
            glow("ring",at(0,-50),u*(210+52*t),0.78,0,0.28)
        }
        switch id {
        case 0: // Iron Oath — ice bastion
            for sign in [-1.0,1] {
                for k in 0...2 {
                    let offset=sign*(79+Double(k)*27)
                    let h=(180-Double(k)*34)*eased(t,Double(k)*0.036,0.3)
                    streak(at(offset,-48),at(offset,h-48),34)
                    glow("star",at(offset,h-48),38,0.91)
                }
            }
            image(at(0,46*rise),267*u)
        case 2: // Solar Guard
            image(at(0,28),302*u,spin*1.72)
            glow("ring",at(0,28),240*u,0.94)
            orbit(8,123*u,28,1,-3.8,39)
        case 3: // Crown Splitter
            let loc=at(0,266-204*impact)
            streak(at(0,287),at(0,-42),75)
            image(loc,341*u)
            for side in [-1.0,1] {
                glow("blade",at(side*124*impact,-25),227*impact,0.8,side*0.24,0.31)
            }
            glow("ring",at(0,-43),487*impact,0.98,0,0.28)
        case 4: // Phoenix Oath
            image(at(0,28+37*rise),420*(u+0.06*sin(spin*10)))
            for n in -4...4 {
                let z=Double(n)
                glow("star",at(z*42,-36+spin*(232+20*z)+sin(z*7)*37),42,0.91,z+spin)
            }
        case 5: // Moon Well
            image(at(-29,34*rise),247*u,0.32*spin)
            for i in 0...2 {
                let phase=(spin+Double(i)/3).truncatingRemainder(dividingBy:1)
                glow("ring",at(0,phase*168-42),178-phase*79,1-phase,0,0.26)
            }
            orbit(5,94,57,0.72,4.6,34)
        case 7: // Nebula Ward
            image(at(0,34),309*u)
            orbit(6,123,20,0.57,-3.9,40)
            glow("ring",at(0,17),228*u,0.78,0,0.98)
        case 9: // Astral Crown
            image(at(0,46+57*rise),318*u)
            orbit(7,128,100,0.34,2.1,43)
            for n in -2...2 {
                let dx=Double(n)*49
                streak(at(dx,-21),at(dx,198-abs(dx)*0.82),23,0.55)
            }
        case 10: // Hawk Eye
            image(at(0,60+22*rise),303*u)
            glow("ring",at(0,84),148*u,0.76)
            streak(at(-194,84),at(194,84),13,0.95)
            glow("star",at(0,84),59,0.87,spin*3.4)
        case 12: // Swift Step
            image(at(0,5+44*rise),346*u)
            for n in -2...2 {
                let dy=Double(n)*22
                streak(at(-212+spin*83,dy-29),at(95,dy-12),16)
            }
        case 13: // Sky Piercer
            let v=end-start,angle=v.angle
            let loc=start.toward(end,eased(t,0.11,0.36))+Joint(1,0).rotated(angle)*(scale*(121*spin-43))
            streak(start,loc,53,0.86)
            image(loc,378*u,angle)
            glow("ring",end,189*impact,0.85,angle,1.35)
        case 14: // Storm Oath
            image(at(0,67),359*u)
            for side in [-1.0,1] {
                glow("bolt",at(side*113,64),118*u,0.95,side*0.27,1.86)
            }
            orbit(8,140,104,0.31,6.4,34)
        case 15: // Night Focus
            image(at(0,69*rise),281*u)
            orbit(3,113*u,47,0.8,-4.5,57)
            glow("blade",at(0,69),212*(1-rise),0.77,0,0.18)
        case 17: // Mist Walker
            for n in -2...2 {
                let z=Double(n)
                glow("haze",at(60*z,-15+sin(z*5+spin*7)*16),125,0.64,0,0.54)
            }
            image(at(0,17+34*rise),342*u)
            orbit(7,124,-23,0.2,-5,32)
        case 18: // Silent Requiem
            image(point,325*u,-spin*5.6)
            for i in 0...3 where cast.age>0.09+Double(i)*0.065 {
                let a=Double(i)*0.785+0.37
                let ray=Joint(184,0).rotated(a)*scale
                streak(point-ray,point+ray,23,0.95)
                glow("star",point+ray*impact,41,0.74,a)
            }
        default: // Blood Moon
            image(at(0,91*rise),317*u,spin*0.57)
            orbit(9,148,82,0.94,-2.7,32)
            for side in [-1.0,1] {
                glow("blade",at(side*91,8),158,0.81,side*(1.7+spin),0.44)
            }
        }
    }
}

extension Game {
    private func coreBeam(_ f:Foe,_ scroll:Double,_ base:Double,_ charge:Double) {
        let ray=CoreBeam(f,b.worldWidth),angle=ray.axis.angle
        let core=ray.start+Joint(-scroll,base)
        // Keep the strip centred on the visible part of the ray. Long,
        // steep shots can have an offscreen midpoint even while crossing the hero.
        func extent(_ start:Double,_ direction:Double,_ edge:Double)->Double {
            guard abs(direction)>1e-6 else {return .infinity}
            return max(0,((direction>0 ? edge+96 : -96)-start)/direction)
        }
        let length=min(ray.length,extent(core.x,ray.axis.x,w),extent(core.y,ray.axis.y,h))
        let center=core+ray.axis*(length/2)
        let wind=f.cast>0,t=wind ? charge:f.moveAge/f.duration
        let strength=wind ? 0.28+0.72*t:1-eased(t,0.52,1)
        func strip(_ width:Double,_ color:Int,_ opacity:Double,_ offset:Double=0) {
            let at=center+Joint(-ray.axis.y,ray.axis.x)*offset
            send(.panel(4,4,0,color,color,-1),at.x,at.y,length,width,strength*opacity,angle)
        }
        if wind {
            strip(ray.radius*2,0xff1b39,0.19)
            for sign in [-1.0,1] {strip(2,0xff5046,0.96,ray.radius*sign)}
            strip(3,0xffdaa0,0.98)
            let at=core+ray.axis*(length*(p.reduced ? 0.5:0.1+0.8*t))
            send(.danger(.arrow),at.x,at.y,39,39,0.97,angle)
        } else {
            let radius=ray.radius*(1-0.66*eased(t,0.45,1))
            strip(radius*2.5,0xff102c,0.21)
            strip(radius*2,0xff1737,0.79)
            strip(radius*1.55,0xff9229,0.94)
            strip(radius*1.04,0xffef89,1)
            strip(radius*0.77,0xffffff,1)
            if !p.reduced {
                for i in 0..<15 {
                    let pos=(Double(i)*111.7+t*1640).truncatingRemainder(dividingBy:1600)
                    guard pos<length else {continue}
                    let point=core+Joint(pos,sin(Double(i)*47.1)*radius*1.16).rotated(angle)
                    light("haze",0xffffcc,point.x,point.y,183,strength,angle,0.052)
                }
            }
        }
        let size=wind ? 62+55*t:154.0
        light("haze",0xff142d,core.x,core.y,size*1.52,strength)
        light("ring",0xffcf6b,core.x,core.y,size,strength,angle)
        light("sun",0xffffc0,core.x,core.y,size*0.83,strength,p.reduced ? 0:t*3)
    }
}

// Render each mask once. World draws interpolate size and opacity, so cast
// progress and individual monster colours never create new cache entries.
enum DangerMark:Hashable {
    case boundary,charge,lane,arrow
    func texture()->CGImage {
        let width=self == .lane ? 360.0:self == .arrow ? 40:240
        let height=self == .lane ? 64.0:width
        return canvas(width,height,1.5) {g,r in
            let center=CGPoint(x:r.midX,y:r.midY)
            g.translateBy(x:center.x,y:center.y)
            g.setLineCap(.round)
            g.setLineJoin(.round)
            func arc(_ radius:Double,_ line:Double,_ color:Int,_ alpha:Double,_ a:Double=0,_ b:Double=2*Double.pi) {
                g.setStrokeColor(rgb(color,alpha));g.setLineWidth(line)
                g.addArc(center:.zero,radius:radius,startAngle:a,endAngle:b,clockwise:false)
                g.strokePath()
            }
            func polygon(_ vertices:[CGPoint],_ color:Int,_ edge:Int) {
                g.addLines(between:vertices);g.closePath()
                g.setFillColor(rgb(color));g.setStrokeColor(rgb(edge));g.setLineWidth(2);g.drawPath(using:.fillStroke)
            }
            func disc(_ inside:CGColor,_ outside:CGColor) {
                g.drawRadialGradient(gradient(inside,outside),startCenter:.zero,startRadius:0,
                                     endCenter:.zero,endRadius:100,options:[])
            }
            switch self {
            case .boundary:
                disc(rgb(0x7c0d35,0.11),rgb(0xb0092c,0.43))
                arc(100,14,0xff2235,0.22)
                arc(100,8,0x640c2a,0.94)
                arc(100,5,0xff4344,1)
                arc(100,1.6,0xffd293,1)
                for _ in 0..<4 {
                    arc(91,2.8,0xff9577,0.95,0.13,1.44)
                    arc(106,3.4,0xff5552,0.94,0.21,0.63)
                    arc(106,3.4,0xff5552,0.94,0.94,1.36)
                    polygon([CGPoint(x:79,y:0),CGPoint(x:100,y:10),CGPoint(x:117,y:0),CGPoint(x:100,y:-10)],0xf8343e,0x68152d)
                    polygon([CGPoint(x:84,y:0),CGPoint(x:100,y:5),CGPoint(x:110,y:0),CGPoint(x:100,y:-5)],0xffc374,0xffebbb)
                    g.rotate(by:.pi/2)
                }
            case .charge:
                disc(rgb(0xff4933,0.08),rgb(0xff1e39,0.66))
                arc(97,6,0xff6053,0.85)
                arc(98,2,0xffecb9,0.96)
            case .lane:
                let area=CGRect(x:-180,y:-32,width:360,height:64)
                g.addPath(CGPath(roundedRect:area,cornerWidth:23,cornerHeight:31,transform:nil))
                g.clip()
                g.drawLinearGradient(gradient(rgb(0xff4655,0.78),rgb(0xd41138,0.25)),
                                     start:CGPoint(x:0,y:-32),end:CGPoint(x:0,y:0),options:[])
                g.drawLinearGradient(gradient(rgb(0xd41138,0.25),rgb(0xff4655,0.78)),
                                     start:CGPoint(x:0,y:0),end:CGPoint(x:0,y:32),options:[])
                for side in [-1.0,1] {
                    for (thick,ink) in [(6.0,0xbe1635),(2.6,0xffae84)] {
                        g.setStrokeColor(rgb(ink));g.setLineWidth(thick)
                        g.move(to:CGPoint(x:-153,y:28*side));g.addLine(to:CGPoint(x:153,y:28*side));g.strokePath()
                    }
                }
            case .arrow:
                polygon([CGPoint(x:-13,y:-16),CGPoint(x:15,y:0),CGPoint(x:-13,y:16),CGPoint(x:-4,y:0)],0xffe1a0,0x9a1430)
            }
        }
    }
}

extension Game {
    func danger(_ f:Foe,_ scroll:Double,_ base:Double,_ progress:Double) {
        let t=progress.clamped(0,1)
        let intensity=0.75+0.25*t, reduced=p.reduced
        let origin=Joint(f.x-scroll,base+f.mid)
        let target=Joint(f.target-scroll,base+f.aimY)
        let floor=base+f.y
        func impact(_ point:Joint,_ radius:Double,_ aspect:Double) {
            let diameter=2.4*radius
            let size=diameter*(reduced ? 0.94:0.16+0.84*t)
            send(.danger(.charge),point.x,point.y,size,size*aspect,0.34+0.61*t)
            send(.danger(.boundary),point.x,point.y,diameter,diameter*aspect,intensity)
        }
        func lane(_ start:Joint,_ end:Joint,_ width:Double) {
            let delta=end-start,len=delta.length
            guard len>12 else {return}
            let mid=(start+end)*0.5
            send(.danger(.lane),mid.x,mid.y,len,width,intensity,delta.angle)
            if len>58 {
                let at=start+delta*(reduced ? 0.6:0.18+0.60*t)
                let size=min(28,width*0.82)
                send(.danger(.arrow),at.x,at.y,size,size,intensity,delta.angle)
            }
        }
        switch f.pattern {
        case .beam:break // CoreBeam draws the entire locked ray, including the screen edges.
        case .mine:
            for i in -f.mineSpread...f.mineSpread {impact(target+Joint(Double(i)*172,0),f.mineRadius+22,0.86)}
        case .leap:
            impact(Joint(target.x,floor+5),f.collisionWidth,0.43)
        case .quake:
            impact(Joint(origin.x,floor+6),f.quakeRadius,0.28)
        case .rush:
            let r=f.collisionWidth
            lane(Joint(origin.x,floor+10),Joint(target.x,floor+10),r*0.78)
            impact(Joint(target.x,floor+10),r,0.40)
        case .rain:
            for i in -f.rainSpread...f.rainSpread {
                let spot=target+Joint(Double(i)*121,0)
                lane(spot+Joint(0,420),spot,24)
                impact(spot,f.rainRadius+22,0.65)
            }
        case .wave:
            let x=origin.x,y=floor+27
            if f.boss {
                for side in [-1.0,1] {lane(Joint(x,y),Joint(x+side*340,y),46)}
            } else {lane(Joint(x,y),Joint(target.x,y),31)}
        case .ring:
            impact(origin,f.info.size*0.62,1)
        case .bolt,.triple,.fan:
            lane(origin,target,27)
            impact(target,f.boss ? 41:36,1)
        }
    }
}
