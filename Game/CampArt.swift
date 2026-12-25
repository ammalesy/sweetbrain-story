import Foundation

enum ResidentPart:Hashable {case body,rear,front}

extension Game {
    // Feet use the player gait curve with a shorter stride. Keep the soles
    // planted during the idle sway, and pivot the torso at the hem.
    func residentArt(_ sprite:TownSprite,_ x:Double,_ y:Double,_ direction:Double,_ age:Double,_ gait:Gait=Gait(),speaking:Bool=false) {
        let height=TownSprite.height,flip=direction<0
        if p.reduced {art(sprite.asset,x,y+height/2,height,1,0,flip);return}
        let im=paint.fetch(.art(sprite.asset)),scale=height/Double(im.height)
        let width=Double(im.width)*scale
        let beat=age*(sprite.animal ? 2.7:2.1),pace=gait.phase*2 * Double.pi
        let bob=speaking ? sin(beat*3)*0.85:0
        let sway=(0.016*sin(beat)+0.024*sin(pace)*gait.weight+0.018*bob)*direction
        if sprite.winged {
            let hover=4+3.8*sin(beat)
            art(sprite.asset,x,y+height/2+hover+bob,height,1,sway,flip)
            return
        }
        let ankle=Double(Int(Double(im.height)*sprite.ankle))*scale
        let split=Double(Int(Double(im.width)*sprite.split))*scale
        func leg(_ piece:ResidentPart,_ left:Double,_ length:Double,_ offset:Double) {
            let step=gait.foot(offset,TownSprite.stride,0.48,3.4)*gait.weight
            let center=left+length/2-width/2
            let turn=direction*step.x*0.004
            send(.resident(sprite,piece),x+direction*(center+step.x*0.38),y+ankle/2+step.y,length,ankle,1,turn,flip)
        }
        leg(.rear,0,split,0.5)
        leg(.front,split,width-split,0)
        let trunk=height-ankle+4*scale
        let lift=0.39*sin(beat)+0.61*cos(pace*2)*gait.weight+bob*0.5-0.48
        send(.resident(sprite,.body),x-sin(sway)*trunk/2,y+height-trunk/2+lift,width,trunk,1,sway,flip)
    }

    func campTown(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let z=city.zone,theme=city.skyline.theme
        let prefix="camp\(z)",time=p.reduced ? 0:b.age
        let tint=city.tint,neon=(z==1 || z==3)
        sky(city.skyline,scroll/max(1,CityCamp.width-w))
        // Distant roofs move more slowly than the walkable shop fronts.
        let distance=scroll*0.72
        for (i,pos) in [24.0,504,1128,1650,2072,2620].enumerated() {
            let x=pos-distance,height=Double([218,276,203,312,245,325][i])
            if x < -230 || x>w+230 {continue}
            art(prefix+"House\((i+z)%3)",x,145-b.camY*0.65+height*0.5+26,height,0.72,0,i%2==0)
        }
        fill(mid,300,w,h,neon ? 0x0b133e:0x473354,neon ? 0.20:0.14)

        func building(_ kind:Int,_ x:Double,_ y:Double,_ height:Double,_ flipped:Bool=false) {
            let px=x-scroll,feet=base+y-4
            guard px >= -height,px<=w+height,feet+height>0,feet<h else {return}
            art(prefix+"House\(kind)",px,feet+height*0.5,height,1,0,flipped)
            let pulse=0.21+0.08*sin(time*1.7+x)
            light("haze",tint,px,feet+height*0.27,height*0.55,pulse)
            if kind==1 {
                let y=feet+height*[0.87,0.70,0.81,0.65,0.88][z]
                light("star",tint,px,y,32,pulse*2,time*0.63)
            }
        }
        let low=city.ledges[0].y
        let shop=TownSprite.height*2.48,hall=TownSprite.height*3.95
        building(0,city.ledges[0].x,0,shop)
        building(1,city.ledges[1].x,0,hall)
        building(2,1420,0,shop*1.13)
        building(0,1810,0,shop,true)
        building(1,2325,0,hall,true)
        building(2,2785,0,shop*1.03,true)
        // Rooftop shops, towers and a lookout on each town's upper route.
        let upper=city.rooftops
        for (index,slot) in upper.enumerated() {
            let platform=city.ledges[slot]
            let style=[[0,2,0],[2,0,2],[0,0,2],[0,2,0],[2,0,2]][z][index]
            building(style,platform.x,platform.y,min(shop,platform.w*(style==0 ? 0.70:0.82)),index==1)
        }

        // Garlands are anchored to the roofs. Only the hanging lanterns sway.
        let wire=neon ? 0x80c3f8:0x573742
        for (left,right,y) in [(10.0,775.0,low*2.35),(1050,2192,low*2.95),(2480,3160,low*2.42)] {
            if left-scroll>w || right-scroll<0 {continue}
            let step=(right-left)/10
            func line(_ t:Double)->Double {base+y-4*t*(1-t)*56}
            for n in 1...10 {
                let t=Double(n)/10,x=left+Double(n)*step-scroll
                let high=line(t),prev=line(t-0.1)
                send(.panel(4,4,0,wire,wire,-1),x-step/2,(high+prev)/2,hypot(step,high-prev)+1,2.7,0.89,atan2(high-prev,step))
                if n%2==1 {
                    let d=Double(n)*6.77+left,spin=p.reduced ? 0:0.115*sin(time*1.66+d)
                    let px=x+sin(spin)*26
                    art(prefix+"Lamp",px,high-25,53,1,spin)
                    light("haze",tint,px,high-28,77,0.39+0.15*sin(time*2.3+d))
                }
            }
        }
        for (i,l) in city.ledges.enumerated() {
            let x=l.x-scroll,y=base+l.y
            guard abs(x-mid)<mid+l.w/2+50,y > -70,y<h+71 else {continue}
            if i<2 || (upper.contains(i) && z != 4) {
                // Thin supports keep the street open. Other shelves float free.
                for side in [-1.0,1] {
                    let column=x+side*l.w*0.39,span=low-14
                    fill(column,y-span/2-9,13,span,neon ? 0x132344:0x472c34)
                    fill(column-2,y-span/2-9,4,span,neon ? tint:0xb98453,0.78)
                    fill(column,y-span-3,21,11,0x362c4b)
                    fill(column,y-span,19,3,tint,0.92)
                }
            }
            let depth=min(low-TownSprite.height,l.w*0.126)
            send(.art(prefix+"Bridge"),x,y-depth*0.5+5,l.w+7,depth)
            let outer=i%2==0 ? -1.0:1.0
            if i<2 || i%3==0 {
                art(prefix+"Goods",x+outer*l.w*0.32,y+24,52,1,0,i%2==1)
            } else {
                let post=x+outer*l.w*0.34
                art(prefix+"Post",post,y+41,84)
                light("haze",tint,post,y+61,74,0.32+0.13*cos(time*2+l.x*0.02))
            }
            if neon || z==4 {
                let pulse=0.36+0.22*sin(time*2+Double(i))
                light("haze",tint,x,y-28,l.w*0.86,pulse,0,0.12)
            }
        }
        if base > -115 {
            for x in [177.0,686,1109,1625,2095,2606,2982] {
                let px=x-scroll
                art(prefix+"Post",px,base+75,155)
                light("haze",tint,px,base+113,110,0.51+0.14*sin(time*2+x))
            }
            for x in [261.0,1007,1506,1720,2243,3067] {
                art(prefix+"Goods",x-scroll,base+30,68,1,0,x>1300)
            }
            let tile=CityCamp.width/4,trim=[0.15,0.12,0.16,0.12,0.12][z]
            if base>0 {fill(mid,base/2-15,w,base,0x1c1834)}
            for i in 0..<4 {
                send(.art("path\(theme)"),(Double(i)+0.5)*tile-scroll,base-90+trim*180,tile+47,180)
            }
        }
    }

    func campPeople(_ city:CityCamp,_ scroll:Double,_ base:Double) {
        let near=city.nearby(b.x,b.y),t=p.reduced ? 0:b.age
        for (i,npc) in city.people.enumerated() {
            let x=npc.foot.x-scroll,foot=npc.foot.y+base
            guard x > -78,x<w+78,foot > -141,foot<623 else {continue}
            let phase=t+npc.phase
            light("haze",0x21142f,x,foot+40,122,0.49,0,1,false,false)
            light("haze",0x190e30,x,foot,102,0.8,0,0.19,false,false)
            if near==i {light("ring",city.tint,x,foot+1,93,0.9,0,0.17)}
            residentArt(npc.sprite,x,foot+1,npc.direction,phase,npc.gait,speaking:city.speaking==i)
            if abs(b.x-npc.foot.x)>101 || abs(b.y-npc.foot.y)>60 {
                let nameY=foot-14
                box(x,nameY,92,23,10,0x262f49,0x131832,city.tint,0.94)
                label("NPC  "+tr(npc.sprite.nameKey),x,nameY,14,city.tint,false,83)
            }
            if near==i && city.speaking==nil {
                let y=foot+TownSprite.height+20+3*sin(phase*2.1)
                light("haze",0x12082e,x,y,45,1,0,1,false,false)
                symbol("ellipsis.bubble.fill",x,y,27,city.tint)
            }
        }
    }

    // Draw above the avatars but below menus. Keep the bubble inside the safe area
    // even when the camera reaches an edge or the speaker is on the highest roof.
    func campDialogue(_ city:CityCamp) {
        guard let i=city.speaking else {return}
        let npc=city.people[i],x=npc.foot.x-b.cam,y=npc.foot.y+145-b.camY
        let bx=x.clamped(inset+173,right-177),by=(y+TownSprite.height+52).clamped(245,421)
        let key=city.line==0 ? "camp.chat.\(city.zone).\(i)":"camp.tip.\(i)"
        let border=0x583747
        send(.panel(16,16,2,0xffe8c9,0xffe8c9,border),x.clamped(bx-140,bx+140),by-29,16,16,1,.pi/4)
        box(bx,by,332,63,19,0xfffbec,0xffe8c9,border)
        label(tr(npc.sprite.nameKey),bx,by+13,15,0x95422e)
        label(tr(key),bx,by-10,17,0x332343,false,308)
    }
}
