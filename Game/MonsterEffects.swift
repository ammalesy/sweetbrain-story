import Foundation

extension MonsterArt {
    // The centres always stay on the simulated path. Only the artwork banks,
    // tumbles or pulses. Readable emblems such as the meter stay upright.
    func pose(_ heading:Double,_ time:Double,_ reduced:Bool)->(angle:Double,flip:Bool) {
        let t=reduced ? 0:time
        switch self {
        case .koban,.takomaru,.suisui,.daruma:return (t*6,false)
        case .nimbus,.aureon,.yuna:return (t*2.4,false)
        case .bua,.tuk,.shiba:return (0.10*sin(t*7),false)
        case .mame,.kati:return (heading+sin(t*8)*0.44,false)
        case .benja,.tsuru,.akane,.plakad:return (heading+sin(t*11)*0.19,false)
        case .phayu,.nila,.selene:
            let left=cos(heading)<0
            return (sin(t*7)*0.13+(left ? -0.1:0.1),left)
        default:return (heading,false)
        }
    }
}

extension Game {
    func monsterCharge(_ art:MonsterArt,_ f:Foe,_ x:Double,_ y:Double,_ charge:Double) {
        let size=f.info.size,center=y+size*0.44,progress=eased(charge)
        let reduced=p.reduced
        let reach=size*(0.89-progress*0.20)
        let width=size*(0.22+0.16*progress)
        let turn=reduced ? 0:progress * .pi
        let orbit:Double
        switch art.flow {
        case .dash:orbit=0.20+turn*0.23
        case .flutter:orbit=0.13+turn*0.72
        case .pulse:orbit=0.12+sin(turn*4)*0.18
        case .current:orbit=turn*1.4
        case .lightning:orbit=0.36+turn*0.5
        case .orbit:orbit=turn*2
        }
        for side in [-1.0,1] {
            let dx=cos(orbit)*reach*side
            let dy=sin(orbit)*size*side*0.35
            send(.monster(art),x+dx,center+dy,width,width,0.56+0.44*progress,0,dx>0)
        }
    }

    // Trail follows the last section of the actual jump parabola or rush,
    // including reversed and nearly vertical attacks. No extra particle timer.
    func monsterRush(_ art:MonsterArt,_ f:Foe,_ x:Double,_ y:Double) {
        let t=min(1,f.moveAge/f.duration),size=f.info.size
        let origin=Joint(x,y+size*0.44)
        let dx=f.target-f.origin
        let lift=f.leapLift(t)
        let tangent=Joint(dx*0.02,f.leapLift(t+0.01)-f.leapLift(t-0.01))
        let direction=tangent.length>0.01 ? tangent.angle:(f.face<0 ? Double.pi:0)
        let reduced=p.reduced
        if !reduced {
            var front=origin
            for j in 1...2 {
                let prev=max(0,t-Double(j)*0.145)
                let back=origin+Joint((prev-t)*dx,f.leapLift(prev)-lift)
                let delta=front-back,mid=(front+back)*0.5
                if delta.length>2 {
                    send(.wake(art),mid.x,mid.y,delta.length+size*0.27,size*0.66,0.90/Double(j),delta.angle)
                    send(.monster(art),back.x,back.y,size*0.39,size*0.39,0.77/Double(j),direction)
                }
                front=back
                if prev==0 {break}
            }
        }
        let leading=origin+Joint(cos(direction),sin(direction))*(size*0.63)
        let pose=art.pose(direction,f.moveAge,reduced)
        send(.monster(art),leading.x,leading.y,size*0.58,size*0.58,0.97,pose.angle,pose.flip)
    }

    func monsterShot(_ art:MonsterArt,_ shot:Bullet,_ x:Double,_ y:Double,_ heading:Double) {
        let radius=shot.r,time=max(0,b.age-shot.began),reduced=p.reduced
        let beat=reduced ? 0:sin(time*12)
        if shot.kind == .mine {
            // The mine becomes dangerous on release. Keep its whole edge
            // visible from frame one, even before the inner crest blossoms.
            let size=2*radius,progress=eased(time,0,0.24)
            light("haze",shot.color,x,y,size*1.43,reduced ? 0.32:0.64,0,1,false,false)
            light("ring",shot.color,x,y,size*1.10,0.86,0,1,false,false)
            if !reduced {
                let sweep=time*4
                for j in 0..<3 {
                    let a=sweep+Double(j)*2*Double.pi/3
                    let dx=radius*cos(a),dy=radius*sin(a)
                    send(.wake(art),x+dx*0.82,y+dy*0.82,radius*0.97,radius*0.4,0.9,a + .pi/2)
                }
            }
            let span=size*(0.44+progress*0.23+beat*0.03)
            send(.monster(art),x,y,span,span,1,beat*0.12)
            return
        }
        let width=radius*2.88
        let dir=Joint(cos(heading),sin(heading)),center=Joint(x,y)
        if !reduced {
            let distance=time*hypot(shot.vx,shot.vy)
            let length=min(distance,width*(shot.kind == .rain ? 2.45:1.93))
            let tail=center-dir*(length*0.5)
            let sweep=art.flow == .lightning ? sin(time*24)*0.055:0
            send(.wake(art),tail.x,tail.y,length,width*(0.88+beat*0.08),0.97,heading+sweep)
            if art.flow == .orbit || art.flow == .flutter || art.flow == .current {
                let drift=sin(time*9),satellite=center-dir*(length*0.57)+Joint(-dir.y,dir.x)*(drift*width*0.39)
                send(.monster(art),satellite.x,satellite.y,width*0.33,width*0.33,0.79,heading+time*3)
            }
        }
        light("haze",shot.color,x,y,width*1.87,reduced ? 0.30:0.64,0,1,false,false)
        let pose=art.pose(heading,time,reduced)
        let w=width*(art.flow == .pulse ? 1+beat*0.07:1)
        send(.monster(art),x,y,w,w,1,pose.angle,pose.flip)
    }

    func monsterImpact(_ art:MonsterArt,_ x:Double,_ y:Double,_ tint:Int,_ size:Double,_ t:Double,_ angle:Double,ground:Bool=false) {
        let fade=1-eased(t,0.16,1),spread=1-(1-t)*(1-t),reduced=p.reduced
        let width=min(110,size)
        let radius=size*0.44*spread
        let center=y+width*0.1
        if !reduced {
            if ground && (art == .bua || art == .suisui) {
                // The lotus fans open in place. The kappa sends two ripples
                // across the platform and sprays droplets back toward the centre.
                let lotus=art == .bua
                let rise=sin(.pi*t)
                for side in [-1.0,1] {
                    let edge=x+side*radius
                    if lotus {
                        for i in 0..<3 {
                            let u=Double(i)/3,scale=width*(0.65-u*0.26)
                            let blossom=eased(t,0.09*Double(i),0.29+0.12*Double(i))
                            let px=x+side*size*(0.10+u*0.49)
                            send(.monster(art),px,y+0.20*scale*blossom,scale,scale*blossom,fade,side*(u-0.5)*0.4)
                        }
                    } else {
                        light("ring",tint,edge,y,width*0.84,fade,0,0.22)
                        send(.wake(art),edge-side*width*0.31,y+14,width*0.88,width*0.60,fade,side*0.18,side<0)
                        for i in 0..<3 {
                            let u=Double(i)/3,scale=width*(0.26-u*0.24)
                            send(.monster(art),edge-side*u*width,y+rise*width*(0.27+u*0.53),scale,scale,fade,t*5)
                        }
                    }
                }
                light("ring",tint,x,y,size*spread,fade,0,0.17)
                return
            }
            let span=size*(0.28+0.79*spread)
            light("ring",tint,x,y,span,0.86*fade,0,ground ? 0.23:0.54)
            let count=ground ? 7:4
            for j in 0..<count {
                let u=Double(j)/Double(count-1),phase=Double(j%2)
                let a=angle+u*2.46-1.23
                let delta:Joint,turn:Double
                switch art.flow {
                case .dash: // A short rake across the point of contact.
                    delta=Joint((2*u-1)*radius,width*0.29*spread);turn=0.43
                case .flutter: // Opening fan, petals settle independently.
                    delta=Joint((2*u-1)*radius,sin(.pi*t)*width*(0.43+0.21*phase));turn=(0.5-u)*spread*2
                case .pulse: // The crest breaks into a pair of echoing waves.
                    delta=Joint((2*u-1)*radius,phase*width*0.22);turn=0
                case .current:
                    let theta=Double(j)*2 * .pi/Double(count)+t*2
                    delta=Joint(cos(theta)*radius,sin(theta)*width*0.31*spread);turn=theta
                case .lightning:
                    delta=Joint((2*u-1)*radius,width*spread*(0.28+phase*0.25));turn=1.95-u
                case .orbit:
                    let theta=Double(j)*2 * .pi/Double(count)+spread
                    delta=Joint(cos(theta)*radius,sin(theta)*width*0.4*spread);turn=a
                }
                let scale=width*(0.39-0.18*t)
                let point=Joint(x,center)+delta
                if art.flow == .lightning || art.flow == .dash {
                    send(.wake(art),point.x,point.y,scale*1.75,scale*0.71,fade,turn)
                } else {
                    send(.monster(art),point.x,point.y,scale,scale,fade,turn)
                }
            }
        }
        let span=width*(reduced ? 0.52:0.37+0.49*spread)
        send(.monster(art),x,center,span,span,fade)
    }
}
