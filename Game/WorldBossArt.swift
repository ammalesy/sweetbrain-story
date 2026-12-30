import Foundation
import CoreGraphics

extension Game {
    private func raidClock(_ duration:Double)->String {
        let n=max(0,Int(ceil(duration)))
        return n>=3600 ? String(format:"%d:%02d:%02d",n/3600,n/60%60,n%60):String(format:"%02d:%02d",n/60,n%60)
    }
    func raidShortcut(_ x:Double,_ y:Double,_ size:Double) {
        let r=size*(pressed.values.contains(.menu(.worldBoss)) ? 0.92:1)
        let lit=raidMenu.lit(p.job)
        send(.panel(88,88,44,0x402043,0x150e2e,0x815142),x,y-3,r,r)
        if lit {
            let t=p.reduced ? 0:b.clock
            let diameter=r*(1.5+0.034*sin(t*7))
            send(.raidFire,x,y,diameter,diameter,1,-t*1.35)
        }
        send(.panel(88,88,44,0x612440,0x140e2b,lit ? 0xffeca4:0xffdb80),x,y,r,r)
        send(.raidEye,x,y,r*0.96,r*0.96)
        button(.menu(.worldBoss),x,y,size+8,size+8)
    }

    func raidRewards(_ x:Double,_ y:Double) {
        let th=language == .th
        let tiers=["≤ 100,000","100,001 – 499,999","500,000 – 999,999","1,000,000","> 1,000,000"]
        let gems=["—","10 – 15","16 – 20","25","25"],boxes=["—","—","×1","×1","×2"]
        box(x,y,568,211,16,0x2c2546,0x14112c,0x604775)
        label(th ? "ดาเมจต่อรอบ":"Run damage",x-183,y+81,16,pale,false,172)
        send(.walkIcon(4),x-51,y+80,23,23)
        label(th ? "เงินสุ่ม":"Gold",x-3,y+81,16,gold)
        send(.walkIcon(5),x+80,y+80,22,22)
        label(th ? "เพชร":"Gems",x+117,y+81,16,blue)
        send(.walkIcon(6),x+157,y+80,26,26)
        label(th ? "กล่องอุปกรณ์":"Gear box",x+221,y+81,15,0xffd4ac,false,96)
        for i in tiers.indices {
            let line=y+48-32*Double(i)
            box(x,line,550,29,7,i==4 ? 0x623248:0x242040,0x171630)
            label(tiers[i],x-183,line,16,i==4 ? gold:white,false,177)
            label("50,000 – 100,000",x-13,line,16,gold,false,151)
            label(gems[i],x+96,line,16,blue)
            label(boxes[i],x+208,line,17,i>=2 ? 0xffd4ac:pale)
        }
    }

    func worldBossMenu() {
        let m=raidMenu,s=m.state,th=language == .th
        let disabled=m.api==nil || saves.isPractice(p.job)
        let live=(s?.hp ?? 0)>0
        let clock=raidClock(m.next)
        let pulse=p.reduced ? 0.5:0.5+0.5*sin(b.clock*2.5)
        box(mid,300,966,544,29,0x42305b,0x100d27,0xdcb88d)
        box(mid,300,953,530,25,0x211b40,0x0c0b22,0x765777)
        label("WORLD BOSS",mid-325,523,29,gold,true,228)
        label(th ? "เกิดใหม่ทุก 2 ชั่วโมง  •  เวลาเซิร์ฟเวอร์ไทย":"Every 2 hours  •  Bangkok server time",mid+32,523,17,pale,false,435)
        orb(.raid(.refresh),"arrow.clockwise",mid+345,523,43,blue,enabled:!disabled && m.request==nil)
        orb(.resume,"xmark",mid+414,523,47)
        box(mid,377,890,196,18,0xd98c84,0x764c95)
        send(.raidBanner,mid,377,886,192)
        let eye=mid+262
        light("haze",0xff4579,eye,377,389,0.38+pulse*0.15)
        light("sigil",0xfbbb77,eye,377,247,0.63,p.reduced ? 0:b.clock*0.07)
        send(.art("worldNine"),eye,377,203,203,live ? 1:0.64)
        light("star",0xff576f,eye,377,70,live ? 0.36+0.28*pulse:0)
        let cx=mid-161
        let badge=live && (m.next>=120 || m.canSweep) ? (th ? "กำลังบุก":"INVASION"):(th ? "รอบถัดไป":"NEXT WAVE")
        box(cx,442,268,28,12,live ? 0x9f2643:0x374573,live ? 0x53142e:0x1a1d3b)
        label(s==nil ? "SECTOR   /   0x09":badge+"    •    "+clock,cx,442,16,0xffded1,true,254)
        label(WorldFight.name,cx,403,36,0xffedd2,true,503)
        let hp=s?.hp ?? 0,capacity=s?.capacity ?? WorldFight.maxHP
        bar(Double(hp)/Double(capacity),cx,363,469,17,0xed3459)
        label(s==nil ? "—":"HP  "+hp.formatted(),cx,337,18,white,true,450)
        label((th ? "สถิติสูงสุดของคุณ  ":"Personal best  ")+(s?.best.formatted() ?? "—"),cx,307,17,gold,true,452)
        raidRewards(mid-159,158)
        let x=mid+292
        let tickets=s.map{String($0.remaining)} ?? "—"
        label((th ? "สิทธิ์วันนี้   ":"Attempts today   ")+tickets+" / "+String(s?.attempts ?? EngineerPass.attempts(b.warpAllowed())),x,245,22,white,true,278)
        var detail=th ? "รอบละ 2 นาที  •  รีเซ็ตเที่ยงคืน":"2 min per run  •  Resets at midnight"
        var title=th ? "เข้าสู้":"Enter battle"
        if m.api==nil {detail=th ? "เข้าสู่ระบบเพื่อเข้าร่วม":"Sign in to join"}
        else if saves.isPractice(p.job) {detail=th ? "ปิดโหมดทดลองก่อนเข้าร่วม":"Exit trial mode to join"}
        else if m.failed {detail=th ? "เชื่อมต่อไม่ได้  •  แตะเพื่อโหลดใหม่":"Offline  •  Tap to retry"}
        else if m.starting || s==nil {detail=th ? "กำลังเชื่อมต่อ…":"Connecting…"}
        else if s?.active==true {
            title=(th ? "กลับเข้าสู้  ":"Resume  ")+raidClock(m.timeLeft)
            if s?.job != p.job {detail=th ? "มีตัวละครอื่นกำลังต่อสู้อยู่":"Another hero is fighting"}
        } else if !live || m.next<WorldFight.entryWindow {
            detail=live ? (th ? "เหลือเวลาไม่พอสำหรับ 1 รอบ":"Not enough time for a full run"):(th ? "บอสถูกกำจัดแล้ว":"Boss defeated")
            title=(th ? "เกิดใหม่  ":"Respawn  ")+clock
        } else if s?.remaining==0 {title=th ? "ใช้สิทธิ์ครบแล้ว":"No attempts left"}
        let unlocked=(s?.sweepScore ?? 0)>0
        if live && m.next<WorldFight.entryWindow && m.canSweep {detail=th ? "ยังใช้สิทธิ์กวาดล้างได้":"Sweeps still available"}
        label(detail,x,214,16,pale,false,291)
        if m.failed {pill(.raid(.refresh),th ? "ลองอีกครั้ง":"Retry",x,158,290,true,m.request==nil,59)}
        else if unlocked {
            pill(.raid(.enter),title,x,167,290,true,!disabled && m.canEnter(p.job) && m.request==nil,46)
            let ready = !disabled && m.canSweep && m.request==nil
            box(x,109,290,46,16,ready ? 0x277886:0x303955,ready ? 0x14344c:0x222b46,ready ? 0x80ecdb:0x495875)
            let tint=ready ? 0xbaffee:0x8797b4
            symbol("forward.fill",x-106,109,21,tint)
            label(th ? "กวาดล้าง":"Sweep",x,110,21,tint,true,165)
            if ready {button(.raid(.sweep),x,109,290,50)}
        } else {pill(.raid(.enter),title,x,158,290,true,!disabled && m.canEnter(p.job) && m.request==nil,59)}
        if unlocked && !m.failed {
            symbol("trophy.fill",x-94,60,18,gold)
            label(th ? "อันดับ World Boss":"World Boss rankings",x+13,60,17,gold,false,200)
            button(.raid(.ranks),x,60,290,41)
        } else {pill(.raid(.ranks),th ? "อันดับ World Boss":"World Boss rankings",x,83,290,false,true,52)}
        if m.confirmingSweep,let s {
            buttons.removeAll();cover(0x070619,0.83)
            box(mid,300,542,378,26,0x403261,0x11132d,0xdab67f)
            light("haze",0xdf597a,mid,443,200,0.38)
            send(.raidEye,mid,446,82,82)
            label(th ? "กวาดล้าง World Boss":"Sweep World Boss",mid,392,26,gold,true,454)
            label(th ? "แต้มจากดาเมจสูงสุดของไอดี":"Score from your account best",mid,349,18,pale,false,457)
            label((s.sweepScore ?? 0).formatted(),mid,307,34,0x91ffed,true,452)
            let after=max(0,s.remaining-1)
            label(th ? "ใช้ 1 สิทธิ์  •  วันนี้จะเหลือ \(after) ครั้ง":"Costs 1 attempt  •  \(after) left afterwards",mid,257,19,white,false,472)
            label(th ? "รับรางวัลตามแต้มทันทีโดยไม่ต้องเข้าสู้":"Receive rewards instantly without entering battle.",mid,223,17,pale,false,480)
            pill(.raid(.cancelSweep),th ? "ยกเลิก":"Cancel",mid-122,162,217,false,true,51)
            pill(.raid(.confirmSweep),th ? "ยืนยัน":"Confirm",mid+122,162,217,true,true,51)
        } else if let result=m.receipt {
            buttons.removeAll();cover(0x070619,0.83)
            box(mid,297,540,361,28,0x422957,0x17112e,0xe6af78)
            light("haze",0xf35f87,mid,451,249,0.55)
            send(.art("worldNine"),mid,459,95,95)
            let swept=result.swept==true
            let heading=swept ? (th ? "กวาดล้างสำเร็จ":"Sweep complete"):(th ? "ผลการต่อสู้":"Battle result")
            let score=swept ? (th ? "แต้มกวาดล้าง   ":"Sweep score   "):(th ? "ดาเมจรวม   ":"Total damage   ")
            label(heading,mid,382,25,gold,true,466)
            label(score+result.damage.formatted(),mid,337,28,white,true,492)
            fill(mid,307,427,1,0x906591)
            let count=result.boxes ?? 0,offset=count>0 ? -58.0:0
            send(.walkIcon(4),mid-144+offset,260,51,51)
            label((result.gold ?? 0).formatted()+" G",mid-54+offset,260,22,gold,false,128)
            send(.walkIcon(5),mid+82+offset,260,46,46)
            label(String(result.gems ?? 0),mid+134+offset,260,23,blue)
            if count>0 {
                send(.walkIcon(6),mid+156,260,57,57)
                label("×"+String(count),mid+209,260,23,0xffd4ac)
            }
            pill(.raid(.acknowledge),th ? "ตกลง":"Done",mid,177,245,true)
        }
    }

    func ruinScene(_ scroll:Double,_ base:Double) {
        let height=max(h,w/2.43),width=height*2.45
        let ratio=scroll/max(1,WorldFight.width-w)
        send(.art("worldRuin"),width/2-(width-w)*ratio,h/2,width,height)
        cover(0x180b27,0.22)
        drawTerrain(11,scroll,base)
        if !p.reduced {
            for i in 0..<22 {
                let u=Double(i),v=(u*37+b.age*26).truncatingRemainder(dividingBy:470)
                let x=(193*u+sin(b.age+u)*24).truncatingRemainder(dividingBy:w)
                light("star",0xff8252,x,base+v,9+Double(i%3)*4,0.66*sin(v/470 * .pi))
            }
        }
    }

    func drawNine(_ fight:WorldFight,_ f:Foe,_ scroll:Double,_ base:Double) {
        let motion=NineMotion(age:b.clock,tell:fight.tell,delay:fight.delay,reduced:p.reduced)
        let x=f.x-scroll,y=base+186+motion.lift,t=p.reduced ? 0:b.clock
        let iris=y+7
        let charge=1-fight.tell/1.35
        let warning=fight.tell>0
        light("sigil",0xe6a478,x,y,477,0.44,t*0.08)
        light("haze",0x9124ff,x,y,566,0.65)
        send(.art("worldNine"),x,y,372,372)
        light("haze",0xff3a57,x,iris,warning ? 115+185*charge:102,(0.66+0.22*sin(4*t))*motion.open)
        light("star",white,x,iris,warning ? 44+62*charge:34,0.82*motion.open,t*0.34)
        if f.flash>0 {light("haze",0xff9bb9,x,y,374,f.flash*2.5)}
        if fight.speakUntil>b.age && x<w+124 {
            let bx=min(x,w-190),by=min(y+178,432+hudRise)
            box(bx,by,332,34,15,0x201531,0x0c1028,0xeb919c,0.96)
            label(WorldFight.phrases[fight.phrase],bx,by,16,0xffdae1,true,309)
        }
        if fight.pattern == .beam && (warning || fight.beam>0) {
            let line=base+fight.beamY,end=max(0,x-99)
            let muzzle=x-99
            let dy=line-iris,dx=muzzle-x
            let length=hypot(dx,dy)
            light("haze",0xff0036,(muzzle+x)/2,(iris+line)/2,length*1.35,warning ? 0.55:0.92,atan2(dy,dx),warning ? 0.08:0.28)
            light("star",0xff114d,muzzle,line,119)
            if warning {
                for dy in [-22.0,22] {fill(end/2,line+dy,end,2,0xff394a,0.94)}
                fill(end/2,line,end,44,0xfa1944,0.12+0.22*charge)
            } else {
                prismBeam(end,line,fight.beam)
            }
        } else if fight.pattern == .rain && (warning || b.bullets.contains(where:{$0.kind == .rain})) {
            for mark in fight.targets {
                let px=mark-scroll
                guard px >= -70,px <= w+70 else {continue}
                if !warning && !b.bullets.contains(where:{$0.kind == .rain && $0.x==mark}) {continue}
                send(.raidImpact,px,base,122,48,0.82)
            }
        } else if warning {
            for i in -4...4 {
                let angle=Double(i)*0.19
                light("star",0xdb99ff,x-142*cos(angle),y+142*sin(angle),24+charge*20,0.9,t)
            }
        }
        // Occlude the charge flare and beam guide at the iris only.
        if motion.lid>0 {send(.nine(.lids(motion.lid)),x,iris,110,94)}
        for shot in b.bullets where shot.delay<=0 && shot.kind != .rain {
            let px=shot.x-scroll,py=shot.y+base
            light("haze",0xb945ff,px-shot.vx*0.044,py-shot.vy*0.044,100,0.81,atan2(shot.vy,shot.vx),0.39)
        }
        // Keep the hero, hit numbers and nameplate readable in a five-shot salvo.
        for blast in fight.blasts {raidBlast(blast.x-scroll,base+blast.y,(b.age-blast.start)/WorldFight.blastTime)}
    }

    func raidHUD(_ fight:WorldFight) {
        let m=raidMenu,th=language == .th
        let x=mid+46,span=min(525,w-2*inset-510),hp=Int(b.enemies.first?.hp ?? 0)
        let y=539+hudRise,rx=right-98,capacity=m.state?.capacity ?? WorldFight.maxHP
        box(x,y,span,94,21,0x3c1f43,0x110f29,0xdb8183,0.96)
        label(WorldFight.name,x,y+26,20,0xffdcab,true,span-30)
        bar(Double(hp)/Double(capacity),x,y+2,span-32,16,0xf9385a)
        label("HP  "+hp.formatted(),x,y-23,18,white,true,span-24)
        box(rx,y,196,94,19,0x472335,0x1b1226,0xd7955c)
        let remaining=fight.countdown==nil ? m.timeLeft:120
        label(raidClock(remaining),rx,y+25,20,remaining<=10 ? 0xff7b81:white,true)
        label(th ? "ดาเมจรวม":"TOTAL DAMAGE",rx,y+1,14,0xffc184)
        let bonus=p.reduced ? 0:max(0,1-(b.age-fight.lastHit)*5)
        light("haze",0xff7d1e,rx,y-23,196,0.16+0.3*bonus,0,0.36)
        label(fight.total.formatted(),rx,y-24,26+Int(5*bonus),gold,true,178)
        if let left=fight.countdown {
            buttons.removeAll()
            if left>0 {
                shifted(panelOffset) {countdown(-left)}
            } else if b.clock>WorldFight.preparation+1 {
                // Keep the centre clear if the server takes longer to reply.
                label(th ? "กำลังเชื่อมต่อ…":"Connecting…",rx,y-68,17,gold,true,190)
            }
            return
        }
        if fight.showStart && b.age<0.65 {shifted(panelOffset) {countdown(b.age)}}
        if fight.tell>0 {
            let text=fight.pattern == .beam ? "PRISM BEAM":fight.pattern == .rain ? "NUCLEAR STRIKE":"NOVA BURST"
            box(mid,y-77,215,33,14,0x631a39,0x280c20,0xff6873)
            label(text,mid,y-77,17,0xffe1c5,true)
        }
        if b.messageTime>0 {label(b.message,mid,bottom+27,18,gold,true,410)}
        if fight.disconnected {label(th ? "กำลังเชื่อมต่อใหม่…":"Reconnecting…",mid,y-122,18,gold,true)}
        if fight.closing {
            buttons.removeAll();cover(0x080620,0.68)
            label(th ? "กำลังสรุปผลการต่อสู้…":"Confirming battle results…",mid,h/2,26,gold,true)
            if fight.disconnected {pill(.raid(.leave),th ? "กลับก่อน รับผลภายหลัง":"Return and collect later",mid,h/2-79,348)}
        }
    }
}

// Cosmetic only. The tell counts down to the real cast; a paused fight
// therefore stops the eyelids and hover without moving any damage volumes.
struct NineMotion {
    static let steps=16
    let lift:Double,lid:Int
    var open:Double {1-Double(lid)/Double(Self.steps)}
    init(age:Double,tell:Double,delay:Double,reduced:Bool) {
        guard !reduced else {lift=0;lid=0;return}
        let hover=13+10*sin(1.75*age)+2.5*sin(2.83*age+0.6)
        // Settle toward the fixed projectile origin, then rise on recoil.
        lift=hover*(tell>0 ? eased(tell,0,0.66):1-eased(delay,2.22,2.8))
        let close=(1-eased(tell,0.29,0.43))*eased(tell,0.06,0.23)
        lid=Int((close*Double(Self.steps)).rounded())
    }
}

// Static texture layers are cached by Paint. The fight clock only moves sprites.
enum NineFX:Hashable {
    case spectrum,warhead,exhaust,cloud,lids(Int)
    func render()->CGImage {
        switch self {
        case .lids(let step):
            // A fitted pair of curved violet shutters under the ivory eye frame.
            // Preserve the gold points at twelve and six o'clock.
            return canvas(110,94,3){g,_ in
                let amount=Double(step)/Double(NineMotion.steps)
                g.translateBy(x:55,y:47)
                let rim=CGMutablePath()
                rim.move(to:CGPoint(x:-53.5,y:0))
                for sign in [1.0,-1.0] {
                    rim.addCurve(to:CGPoint(x:-5*sign,y:43*sign),control1:CGPoint(x:-53*sign,y:24*sign),control2:CGPoint(x:-31*sign,y:43*sign))
                    rim.addLine(to:CGPoint(x:0,y:34*sign))
                    rim.addLine(to:CGPoint(x:5*sign,y:43*sign))
                    rim.addCurve(to:CGPoint(x:53.5*sign,y:0),control1:CGPoint(x:31*sign,y:43*sign),control2:CGPoint(x:53*sign,y:24*sign))
                }
                rim.closeSubpath();g.addPath(rim);g.clip()
                for sign in [-1.0,1.0] {
                    let gap=(1-amount)*sign
                    let edge=CGMutablePath()
                    edge.move(to:CGPoint(x:-57,y:14*gap))
                    edge.addQuadCurve(to:CGPoint(x:57,y:14*gap),control:CGPoint(x:0,y:77*gap-9*amount))
                    let plate=edge.mutableCopy()!
                    plate.addLine(to:CGPoint(x:57,y:47*sign))
                    plate.addLine(to:CGPoint(x:-57,y:47*sign))
                    plate.closeSubpath()
                    g.saveGState();g.addPath(plate);g.clip()
                    g.drawLinearGradient(gradient(rgb(0x180e30),rgb(sign>0 ? 0x69315e:0x46214d)),
                        start:CGPoint(x:0,y:44*sign),end:CGPoint(x:0,y:40*gap-4*amount),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                    for offset in [-1.0,1.0] {
                        g.move(to:CGPoint(x:offset*9,y:44*sign))
                        g.addQuadCurve(to:CGPoint(x:offset*46,y:0),control:CGPoint(x:offset*13,y:14*sign))
                        g.setLineWidth(1);g.setStrokeColor(rgb(0xc48584,0.55));g.strokePath()
                    }
                    g.restoreGState()
                    for (width,color) in [(4.0,0x220d27),(1.9,0xd87749),(0.8,0xffdf97)] {
                        g.addPath(edge);g.setStrokeColor(rgb(color));g.setLineWidth(width);g.strokePath()
                    }
                }
            }
        case .spectrum:
            return canvas(320,108,2){g,r in
                let colours:[Int]=[0x6e24ee,0xb13bff,0x4057ff,0x009fff,0x26faff,0xdcffff,0xffffff,
                                   0xffffb8,0xbaff41,0xffe323,0xff751a,0xff1944,0xff389e]
                let stops:[CGFloat]=[0,0.17,0.25,0.32,0.40,0.465,0.5,0.54,0.6,0.67,0.74,0.82,1]
                let bands=colours.enumerated().map{idx,c in rgb(c,idx==0 || idx==colours.count-1 ? 0:1)}
                let wash=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:bands as CFArray,locations:stops)!
                g.drawLinearGradient(wash,start:.zero,end:CGPoint(x:0,y:r.height),options:[])
                for j in 0..<52 {
                    let x=Double(j*107%320),y=Double(13+j*23%83)
                    g.setFillColor(rgb(0xffffff,0.12+Double(j%3)*0.09))
                    g.fill(rect(x,y,Double(12+j*31%89),j%7==0 ? 1.6:0.55))
                }
                for offset in [0.0,Double.pi] {
                    for i in 0...160 {
                        let t=Double(i)/160
                        let p=CGPoint(x:320*t,y:54+sin(t*4*Double.pi+offset)*26)
                        if i==0 {g.move(to:p)} else {g.addLine(to:p)}
                    }
                    g.setLineWidth(1.5);g.setStrokeColor(rgb(0xffffff,0.76));g.strokePath()
                }
            }
        case .warhead:
            return canvas(68,124,2){g,_ in
                // The tip is at the bottom, aligned to the falling shot.
                g.translateBy(x:34,y:0);g.setLineJoin(.round)
                func shape(_ points:[CGPoint],_ c:Int,_ outline:Double=1.7) {
                    g.addLines(between:points);g.closePath()
                    g.setFillColor(rgb(c));g.setStrokeColor(rgb(0x190d2a));g.setLineWidth(outline)
                    g.drawPath(using:.fillStroke)
                }
                func band(_ y:Double,_ w:Double,_ h:Double,_ c:Int) {
                    g.setFillColor(rgb(c));g.fill(rect(0,y,w,h))
                }
                for side in [-1.0,1] {
                    g.saveGState();g.scaleBy(x:side,y:1)
                    shape([CGPoint(x:11,y:67),CGPoint(x:31,y:96),CGPoint(x:30,y:119),
                           CGPoint(x:12,y:108)],0x492852)
                    shape([CGPoint(x:16,y:80),CGPoint(x:28,y:98),CGPoint(x:28,y:114),
                           CGPoint(x:17,y:106)],0xff3048,1)
                    g.setFillColor(rgb(0xffc877));g.fill(CGRect(x:25,y:99,width:2,height:12))
                    g.restoreGState()
                }
                band(114,28,15,0x150f25);band(119,24,4,0xff9612);band(121,19,3,0xfffbd3)
                g.move(to:CGPoint(x:0,y:2))
                g.addQuadCurve(to:CGPoint(x:-18,y:41),control:CGPoint(x:-18,y:16))
                g.addLine(to:CGPoint(x:-16,y:106));g.addLine(to:CGPoint(x:16,y:106))
                g.addLine(to:CGPoint(x:18,y:41))
                g.addQuadCurve(to:CGPoint(x:0,y:2),control:CGPoint(x:18,y:16))
                g.closePath()
                let hull=g.path!
                g.setLineWidth(5);g.setStrokeColor(rgb(0x180c29));g.strokePath()
                g.saveGState();g.addPath(hull);g.clip()
                let metal=[0x46224c,0xb081ac,0xfff7ff,0xadb9db,0x58618c,0x251f40].map{rgb($0)}
                let alloy=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:metal as CFArray,locations:nil)!
                g.drawLinearGradient(alloy,start:CGPoint(x:-18,y:0),end:CGPoint(x:18,y:0),options:[])
                band(16,40,34,0xde153a);band(35,40,4,0x321637);band(39,40,3,0xffb52e)
                band(90,40,8,0x241636);band(89,40,3,0xff3241);band(104,40,7,0x342941)
                g.setFillColor(rgb(0xfff6eb,0.68));g.fillEllipse(in:rect(-7,23,5,14))
                g.setFillColor(rgb(0xffffff,0.45));g.fill(rect(-10,69,2,64))
                g.restoreGState()
                g.setFillColor(rgb(0x201327));g.fillEllipse(in:rect(0,63,32,32))
                g.setFillColor(rgb(0xffc631));g.fillEllipse(in:rect(0,63,27,27))
                g.translateBy(x:0,y:63);g.setFillColor(rgb(0x241332))
                for _ in 0..<3 {
                    g.addArc(center:.zero,radius:11.5,startAngle:.pi/3,endAngle:2 * .pi/3,clockwise:false)
                    g.addArc(center:.zero,radius:4,startAngle:2 * .pi/3,endAngle:.pi/3,clockwise:true)
                    g.closePath();g.fillPath();g.rotate(by:2 * .pi/3)
                }
                g.fillEllipse(in:rect(0,0,5,5))
            }
        case .exhaust:
            return canvas(64,144){g,_ in
                for i in 0...2 {
                    let width=[30.0,19,10][i],height=[143.0,103,67][i]
                    let hue=[0xf71751,0xff8313,0xfffabc][i]
                    g.move(to:CGPoint(x:21,y:0))
                    g.addQuadCurve(to:CGPoint(x:32,y:height),control:CGPoint(x:32-width,y:height*0.26))
                    g.addQuadCurve(to:CGPoint(x:43,y:0),control:CGPoint(x:32+width,y:height*0.34))
                    g.closePath();g.saveGState();g.clip()
                    g.drawLinearGradient(gradient(rgb(hue),rgb(hue,i==2 ? 0.4:0)),start:.zero,end:CGPoint(x:0,y:height),options:[])
                    g.restoreGState()
                }
            }
        case .cloud:
            // Overlapping hot lobes, with the light coming from below.
            return canvas(256,148,1.5){g,_ in
                func lobe(_ x:Double,_ y:Double,_ r:Double,_ bright:Bool) {
                    let shades=bright ? [0xfffee3,0xffcd32,0xff6924,0xd51c32,0x471334] :
                                        [0xffb425,0xff5324,0xab2537,0x57203b,0x261831]
                    let heat=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                        colors:shades.map{rgb($0)} as CFArray,locations:[0,0.4,0.68,0.86,1])!
                    g.drawRadialGradient(heat,startCenter:CGPoint(x:x-r*0.13,y:y-r*0.58),startRadius:0,
                                         endCenter:CGPoint(x:x,y:y),endRadius:r,options:[])
                }
                for i in 0..<21 {
                    let a=Double(i)*Double.pi/20
                    lobe(128+96*cos(a),46+66*sin(a),Double(24+i*7%13),false)
                }
                for i in 0..<27 {
                    let x=Double(30+i*73%193)
                    let y=37+cos((x-128)/64)*Double(25+i*11%40)
                    lobe(x,y,min(124-abs(x-128),Double(17+i*19%22)),i>13)
                }
                for i in 0..<11 {
                    let x=Double(50+i*47%164)
                    lobe(x,30+Double(i*11%25),Double(16+i*7%15),true)
                }
            }
        }
    }
}

extension Game {
    func prismBeam(_ end:Double,_ y:Double,_ timer:Double) {
        guard end>0 else {return}
        let time=0.55-timer,t=p.reduced ? 0:time
        let radius=0.8+0.2*min(1,min(time*16,timer*13))
        let intensity=p.reduced ? 0.74:1.0
        let span=108*radius
        send(.nine(.spectrum),end/2,y,end,span,intensity)
        light("haze",0x9c76ff,end/2,y,end*1.35,0.44*intensity,0,153/end)
        if !p.reduced {
            let colors=[0xff31bc,0xffdd3c,0x66fffa,0x909aff]
            for i in 0..<5 {
                let n=(t*2.4+Double(i)/5).truncatingRemainder(dividingBy:1)
                let x=end*(1-n)
                light("ring",colors[i%4],x,y,span*(0.87+n*0.48),0.9,-0.5 * .pi+0.17,0.25)
                light("glint",white,x,y+sin(n*13)*32,38+14*n,0.81,t*3)
            }
            for i in 0..<14 {
                let n=(Double(i)*0.37+t*1.8).truncatingRemainder(dividingBy:1)
                let dy=(i%2==0 ? 1.0:-1.0)*Double(30+i*7%27)
                light("haze",colors[i%4],end*(1-n),y+dy,Double(43+i*13%96),0.96,0,0.033)
            }
        }
        light("sigil",0x83fcff,end,y,149*radius,0.8*intensity,t*5)
        light("sun",0xf694ff,end,y,198*radius,0.98*intensity,-t*2)
        light("glint",white,end,y,124*radius,intensity)
    }

    func fallingWarhead(_ x:Double,_ y:Double) {
        let t=p.reduced ? 0:b.age
        let heat=100+15*sin(t*39+x)
        light("haze",0xff451f,x,y+129,103,p.reduced ? 0.37:0.78,0,1.63)
        send(.nine(.exhaust),x,y+102+heat/2,52,heat,1,0,false,true)
        send(.nine(.warhead),x,y+51,59,108)
    }

    func raidBlast(_ x:Double,_ y:Double,_ t:Double) {
        let a=1-t,lift=1-a*a,rise=136*lift,expand=1-pow(a,5)
        let fade=min(1,2.1*a),strength=p.reduced ? 0.54:1.0
        light("haze",0xff390e,x,y+rise*0.54,245*expand+60,a*strength)
        light("ring",0xffbb49,x,y,307*expand,0.95*a,0,0.31)
        if !p.reduced {
            light("ring",0xfff3a6,x,y,237*expand,0.9*a,0,0.28)
            light("sun",0xff9231,x,y+20,265*expand,a*a,0.23+t*0.5)
            light("glint",white,x,y+19,228,max(0,1-5*t))
            for i in 0..<9 {
                let angle=Double(i)*0.34+0.22
                let d=Double(94+i*37%95)*lift
                let px=x+cos(angle)*d,py=y+sin(angle)*d-85*t*t
                light("haze",0xff9735,px,py,38,a,angle,0.13)
                light("star",0xffee91,px,py,14,a)
            }
        }
        let width=59*expand+16,cap=197*expand+12
        send(.nine(.exhaust),x,y+rise*0.47,width*1.38,rise*1.26,fade,.pi)
        send(.nine(.exhaust),x,y+rise*0.48,width*1.14,rise*1.18,fade)
        send(.nine(.cloud),x,y+rise,cap,cap*0.59,fade*(p.reduced ? 0.6:0.94))
        send(.nine(.cloud),x,y+13,cap*0.88,cap*0.25,a*strength)
        light("haze",0xffc32a,x,y+rise*0.6,122,a*strength,0,1.5)
    }
}
