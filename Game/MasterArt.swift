import Foundation
import CoreGraphics

// World coordinates, captured once. The camera moves independently while
// the three pulses travel. The origin is at the hero's chest.
struct MasterField {
    let origin:Joint,dir:Double,left:Double,bottom:Double,width:Double
    var edge:Double {dir>0 ? left+width:left}
    var span:Double {abs(edge-origin.x)}
    func covers(_ f:Foe,_ job:Int)->Bool {
        guard onScreen(f) else {return false}
        if job==1 {return true}
        let forward=(f.x-origin.x)*dir
        guard forward >= -f.bodyRadius,forward<=span+f.bodyRadius else {return false}
        if job==2 {
            let ratio=(forward+f.bodyRadius).clamped(0,span)/max(1,span)
            let floor=origin.y+(bottom-origin.y)*ratio
            let ceiling=origin.y+(bottom+600-origin.y)*ratio
            return f.overlaps(floor,ceiling)
        }
        return abs(f.contactY(origin.y)-origin.y)<=78
    }
}

extension Battle {
    func masterField(_ direction:Double)->MasterField {
        MasterField(origin:Joint(x,y+60),dir:direction,left:cam,bottom:camY-145,width:viewWidth)
    }
    func masterCast(_ skill:Skill,_ contact:Double) {
        let field=masterField(face),origin=field.origin
        let targets=enemies.filter{field.covers($0,skill.job)}
        invocations.append(Invocation(skill:skill,origin:origin,target:Joint(field.edge,origin.y),dir:face,field:field))
        let id=skill.job*3+2
        scheduleAreaAttack(skill,id,field,origin,targets,skill.meteor ? skill.spellImpact:contact+0.20)
        sparks(x,y+54,p.hero.hue,15)
    }
}

extension Paint {
    // Nebula Ward is an additive texture on black. Bake its luminance into
    // premultiplied gold glass once, keeping the facets clear over the face.
    func swordDomeTexture()->CGImage {
        let source=fetch(.art("spell7"))
        let w=source.width,h=source.height
        return canvas(Double(w),Double(h),1) {ctx,bounds in
            ctx.draw(source,in:bounds)
            let pixels=ctx.data!.assumingMemoryBound(to:UInt8.self)
            for row in 0..<h {
                let line=pixels+row*ctx.bytesPerRow
                let y=Double(row)/Double(h)
                for col in 0..<w {
                    let px=line+4*col
                    let value=(2*Double(px[0])+Double(px[1])+Double(px[2]))/1020
                    let x=Double(col)/Double(w)-0.5
                    let clarity=0.32+0.68*eased(x*x+(y-0.45)*(y-0.45),0.02,0.105)
                    let alpha=UInt8(255*value*value*clarity)
                    px[0]=alpha
                    px[1]=UInt8(Double(alpha)*(0.52+0.37*value))
                    px[2]=UInt8(Double(alpha)*(0.06+0.46*value*value*value))
                    px[3]=alpha
                }
            }
        }
    }
}

extension Game {
    // Anchor the crystal rim to the feet, just above the nameplate.
    func shieldArt(_ x:Double,_ feet:Double,_ remaining:Double) {
        guard remaining>0 else {return}
        let alpha=p.reduced ? 0.56:0.78
        send(.swordDome,x,feet+61,226,242,alpha)
        guard !p.reduced else {return}
        // Fixed glints catch the light at the crown and the two outer facets.
        for (dx,dy,phase) in [(0.0,139.0,0.0),(-86.0,88.0,2.1),(86.0,88.0,4.2)] {
            let gleam=0.5+0.5*cos(remaining*3.2+phase)
            light("star",0xffdd84,x+dx,feet+dy,15+gleam*13,0.52*gleam*gleam)
        }
    }

    func masterArt(_ event:Invocation,_ start:Joint,_ zoom:Double) {
        let job=event.skill.job,d=event.dir
        let field=event.field
        let span=(field?.span ?? 616)*zoom
        let bottom=start.y+((field?.bottom ?? -221)-(field?.origin.y ?? 0))*zoom
        let top=bottom+600*zoom
        let age=event.age
        let power=p.reduced ? 0.44:0.95
        let hue=[0xff6035,0xbda3ff,0x5fffba,0xec55e5][job]
        let edge=start.x+span*d
        func streak(_ a:Joint,_ z:Joint,_ size:Double,_ alpha:Double) {
            let v=z-a,c=(z+a)*0.5
            guard v.length>1 else {return}
            light("haze",hue,c.x,c.y,v.length,alpha*power,v.angle,size*zoom/v.length)
        }
        func stamp(_ id:Int,_ centre:Joint,_ size:Double,_ rotate:Double,_ alpha:Double,_ mirror:Bool=false) {
            let w=zoom*size
            light("haze",0x180931,centre.x,centre.y,w,alpha*0.55,0,1,false,false)
            send(.art("spell\(id)"),centre.x,centre.y,w,w,alpha*power,rotate,mirror,true)
        }
        let flash=eased(age,0,0.13)*(1-eased(age,0.68,1.02))
        if job==2 {
            for height in [bottom,top] {streak(start,Joint(edge,height),16,flash*0.86)}
        }
        if job==1 {meteorStorm(event,start,zoom);return}
        for wave in 0..<3 {
            let k=Double(wave),phase=(age-0.085-k*0.20)/0.52
            guard phase>0 && phase<1 else {continue}
            let u=eased(phase,0,0.56),a=eased(phase,0,0.11)*(1-eased(phase,0.53,1))
            let end=Joint(start.x+d*span*u,start.y)
            switch job {
            case 0:
                let dz=Joint(0,(k-1)*25*zoom)
                streak(start+dz,end+dz,91,a*0.75)
                streak(start+dz,end+dz,13,a)
                let head=end+dz-Joint(d*min(span*u*0.5,76*zoom),0)
                stamp(1,head,212,0,a,d<0)
                light("blade",hue,end.x,end.y,159*zoom,a*power,d*1.58,0.76,d<0)
            case 2:
                for n in 0...8 {
                    let dest=Joint(edge,bottom+Double(n)*75*zoom)
                    let v=dest-start,at=start.toward(dest,u)
                    let azimuth=v.angle
                    streak(start,at,20,a*0.89)
                    let arrow=at-Joint(1,0).rotated(azimuth)*(min(50*zoom,v.length*u*0.5))
                    send(.shaft,arrow.x,arrow.y,100*zoom,16*zoom,a*power,azimuth)
                    light("star",hue,at.x,at.y,51*zoom,a*power,azimuth)
                }
                stamp(11,end-Joint(64*d*zoom,0),198,0,a,d<0)
            default:
                let sign=wave==1 ? -1.0:1.0
                let low=Joint(0,(k*15-15)*zoom)
                for n in -1...1 {
                    let cross=Joint(0,Double(n)*53*zoom*sign)
                    streak(start+low+cross,end+low-cross,27,a)
                }
                let blade=end-Joint(51*d*zoom,0)
                light("cut6",hue,blade.x,blade.y,211*zoom,a*power,d*sign*0.58,1,d<0,false)
                stamp(18,blade,146,sign*phase*6,a)
            }
        }
    }
}

// The collision and rendering clocks both use the skill's impact times.
// Coordinates remain in the viewport captured at cast time.
extension Game {
    private func meteorStorm(_ event:Invocation,_ start:Joint,_ zoom:Double) {
        let age=event.age,hit=event.skill.spellImpact,quiet=p.reduced
        let scale=zoom
        let impact:Joint
        if let field=event.field {
            impact=start+Joint(field.left+field.width/2-field.origin.x,field.bottom+106-field.origin.y)*scale
        } else {
            impact=start+Joint(235,-116)*scale
        }
        let body=600*0.8*scale
        let strength=quiet ? 0.5:1.0
        let curtain=eased(age,0,0.22)*(1-eased(age,hit,1.29))
        if event.field != nil {
            cover(0x190721,0.37*curtain*strength)
        }
        let x=impact.x,y=impact.y
        light("haze",0xff4026,x,y,body*1.7,curtain*0.47*strength,0,0.52)
        light("sigil",0xffb542,x,y,body*1.3,curtain*0.85,0,0.23)
        light("ring",0xff6334,x,y,body*1.12,curtain*0.83,0,0.21)
        let progress=min(1,age/hit)
        let fall=progress*(0.45+0.55*progress)
        let after=max(0,age-hit)
        let solid=eased(age,0.01,0.14)*(1-eased(after,0.018,0.175))
        if solid>0 {
            let centre=impact+Joint(62*(1-fall),227+(quiet ? 104:414)*(1-fall)-486*after)*scale
            let tail=centre+Joint(103,210)*scale
            light("haze",0xff5415,centre.x,centre.y,body*1.48,solid*0.85)
            light("haze",0xffaf44,centre.x,centre.y+body*0.49,body*1.13,solid*0.95,0,1.45)
            // Reuse the old violet fire as the plume behind the one solid core.
            send(.art("spell6"),tail.x,tail.y,body*0.92,body*1.36,solid*0.63,0.35,false,true)
            if !quiet {
                for i in 0..<16 {
                    let n=Double(i),u=(age*2.7+n*0.619).truncatingRemainder(dividingBy:1)
                    let side=i%2==0 ? 1.0:-1.0
                    let xx=centre.x+(side*(205+38*sin(n*6.7))+48*u)*scale
                    let yy=centre.y+(u*420-38)*scale
                    light("haze",i%3==0 ? 0xff9b24:0xff3921,xx,yy,scale*(178+110*u),solid*(1-u),1.43,0.09)
                    light("star",0xffe59b,xx,yy,scale*(12+24*u),solid*(1-u),1.46,0.52)
                }
            }
            send(.art("spellMeteor"),centre.x,centre.y,body,body,solid,quiet ? 0:0.58-progress*0.82)
            light("haze",0xffb03a,centre.x,centre.y-body*0.38,body*0.82,solid*0.64,0,0.36)
            light("sun",0xffeb91,centre.x,centre.y-body*0.43,body*0.33,solid*fall*strength,-age)
        }
        guard age>=hit else {return}
        // The first impact, an eruption, then the last expanding blast.
        for i in 0..<3 {
            let t=(age-hit-Double(i)*event.skill.impactInterval)/0.48
            guard t>=0 && t<1 else {continue}
            let u=1-(1-t)*(1-t),fade=(1-t)*strength
            let hue=[0xffbe34,0xff5024,0xffce70][i]
            let radius=(125+u*(i==2 ? 739:629))*scale
            light("ring",hue,x,y,radius*2,fade*0.97,0,0.26)
            light("haze",hue,x,y+37*scale,body*1.5,fade,0,0.51)
            light("sun",0xffe294,x,y+54*scale,body*(0.45+u*0.92),fade*0.94,Double(i)+u,0.82)
            light("haze",0xfffae5,x,y+3*scale,radius*2.4,fade,0,0.065)
            if quiet {continue}
            for n in 0..<12 {
                let angle=0.14+Double(n)*0.26+Double(i)*0.054
                let reach=(0.34+Double((n*37+i*17)%9)*0.065)
                let ray=Joint(cos(angle),sin(angle)*0.84)
                let spark=impact+ray*(radius*reach)
                let flare=impact.toward(spark,0.71)
                light("haze",hue,flare.x,flare.y,radius*reach*0.89,fade,ray.angle,0.081)
                light("star",0xffefbc,spark.x,spark.y,scale*(46-33*t),fade,ray.angle,0.47)
            }
        }
    }

    func astralCollapse(_ event:Invocation,_ centre:Joint,_ zoom:Double) {
        let t=event.age,quiet=p.reduced
        let open=eased(t,0,0.21)*(1-eased(t,1.01,event.duration))
        guard open>0 else {return}
        let spin=quiet ? 0:t,lightLevel=quiet ? 0.49:1.0
        let size=zoom*min(607,(event.field?.width ?? 1112)*0.50)
        let x=centre.x,y=centre.y
        var pulse=0.0
        for wave in 0...2 {
            let age=t-event.skill.spellImpact-Double(wave)*event.skill.impactInterval
            pulse=max(pulse,1-eased(abs(age),0,0.103))
        }
        astralTime=spin;astralShock=quiet ? 0:pulse
        if event.field != nil {cover(0x050a1f,0.63*open*lightLevel)}
        light("haze",0x030618,x,y,size*2.3,open,0,0.77,false,false)
        light("haze",0x3a3ab4,x,y,size*1.65,open*0.32,0,0.57)
        // Angular momentum increases towards the horizon. Small stars
        // accelerate along elliptical orbits, leaving foreshortened trails.
        let tilt=0.137
        if !quiet {
            for n in 0..<42 {
                let v=Double(n),phase=(v*0.618+spin*0.63).truncatingRemainder(dividingBy:1)
                let a=v*2.39996+phase*(1.5+phase*3.25)
                let r=size*(0.25+(1-phase)*0.71)
                let depth=n%3==0 ? 0.63:0.24
                let d=Joint(cos(a)*r,sin(a)*r*depth).rotated(tilt)
                if d.length<size*0.231 {continue}
                let tangent=Joint(-sin(a),cos(a)*depth).angle+tilt
                let alpha=sin(phase*Double.pi)*open
                let color=[0x7dfaff,0xffb057,0xba92ff][n%3]
                light("haze",color,x+d.x,y+d.y,(23+88*phase)*zoom,alpha,tangent,0.065)
                if n%3==0 {light("star",color,x+d.x,y+d.y,14*zoom,alpha,tangent)}
            }
        }
        // A separate opaque shadow lets the additive accretion disk cross
        // the foreground without ever showing black rectangular corners.
        let radius=size*0.219
        send(.panel(240,240,120,0x020209,0x000002,-1),x,y,radius*2,radius*2,open)
        send(.art("accretion"),x,y,size*2,size,open*(quiet ? 0.73:1),tilt,false,true)
        for i in 0...1 {
            let sign=i==0 ? 1.0:-1.0
            let orbit=sign*(spin*4.6+0.5)
            let flare=Joint(radius*1.16*cos(orbit),radius*1.16*sin(orbit))
            let hue=i==0 ? 0x58dfff:0xffb551
            light("star",hue,x+flare.x,y+flare.y,size*(0.096+0.094*pulse),open*lightLevel,orbit)
            let spot=centre+Joint(sign*size*0.39,-0.047*size).rotated(tilt)
            light("haze",hue,spot.x,spot.y,size*1.06,open*lightLevel*(0.52+0.40*pulse),tilt,0.041)
        }
        // Each tendril travels from the horizon to a locked enemy. Only
        // endpoints follow moving victims. The portal never follows the hero.
        let origin=event.target
        for wave in 0..<3 {
            let age=t-event.skill.spellImpact-Double(wave)*event.skill.impactInterval
            guard age > -0.19 && age<0.17 else {continue}
            let u=eased(age,-0.19,0),fade=(1-eased(age,0,0.17))*open*lightLevel
            let hue=[0x71dfff,0xff67eb,0xd39cff][wave]
            let shock=age<0 ? 0:eased(age,0,0.17)
            light("ring",hue,x,y,size*(0.5+1.49*shock),fade*(age<0 ? 0.24:0.51),tilt,0.54+0.46*u)
            func beam(_ enemy:Joint,_ n:Int) {
                let path=enemy-centre
                guard path.length>1 else {return}
                let a=path.angle+0.38*(1-u)*(n%2==0 ? 1:-1)
                let root=centre+Joint(min(path.length*0.54,radius*1.04),0).rotated(a)
                let head=root.toward(enemy,u)
                let gap=head-root,midpoint=root.toward(head,0.5)
                if gap.length>0.5 {
                    send(.flare("ray",hue),midpoint.x,midpoint.y,gap.length,min(100*zoom,gap.length*0.44+16*zoom),fade,gap.angle,n%2==1,true)
                }
                light("star",hue,head.x,head.y,(27+43*u)*zoom,fade,a+spin*6)
            }
            if event.field != nil {
                if let target=event.beamTarget {beam(centre+(target-origin)*zoom,0)}
                for (n,target) in event.beams.enumerated() where target.hp>0 {
                    beam(centre+Joint(target.x-origin.x,target.mid-origin.y)*zoom,n)
                }
            } else {
                for n in 0..<6 {
                    let side=n%2==0 ? 1.0:-1.0
                    beam(centre+Joint((326+Double(n%3)*41)*side,Double(n/2-1)*129)*zoom,n)
                }
            }
        }
    }
}
