import Foundation

struct Promotion {
    static let duration=1.68
    let start:Double
    let base,job:Bool
}

extension Battle {
    func celebrate(base:Bool,job:Bool) {
        guard base || job else {return}
        // One celebration even if the same strike levels both tracks or defeats a whole group.
        let recent=promotion.flatMap{age-$0.start<0.30 ? $0:nil}
        promotion=Promotion(start:recent?.start ?? age,base:base || recent?.base==true,job:job || recent?.job==true)
        if recent==nil {play(.event(base ? .level:.job))}
    }
}

extension Game {
    // Count visible layers, so selecting another item or paging a list stays quiet.
    var windowDepth:Int {
        var n=b.screen == .field || b.screen == .select ? 0:1
        if let duel {
            n+=1
            if duel.page != .lobby {n+=1}
            if duel.confirmExit {n+=1}
        }
        if entry != nil {n+=1}
        if lessonList {n+=1}
        if lesson != nil {n+=1}
        if autoDraft != nil {n+=1}
        #if DEBUG
        if adminDraft != nil {n+=1}
        #endif
        if showingTitles || formulaPage != nil || enlargedCard != nil {n+=1}
        if ordering != nil || gemMenu.order != nil {n+=1}
        if b.screen == .quests && questView.page == .story {n+=1}
        if b.screen == .ranking && ranking.focus != nil {n+=1}
        if b.screen == .bag {
            if dressing || detailOpen {n+=1}
            if let shop=workshop {
                n+=1
                if shop.mode == .options || shop.mode == .repair {n+=1}
                if shop.mode == .review {n+=2}
            }
            if let sale {n+=sale.review==nil ? 1:2}
        }
        if walking.prompt != nil || walking.questBox != nil || walking.resultGear != nil || walking.resultCard != nil {n+=1}
        return n
    }

    // All motion is relative to the hero's draw position. No world movement or combat RNG.
    func promotionArt(_ x:Double,_ y:Double,front:Bool)->Double {
        guard let event=b.promotion,b.screen == .field else {return 0}
        let t=(b.age-event.start)/Promotion.duration
        guard t>=0,t<1 else {return 0}
        let quiet=p.reduced
        let fade=min(1,t*14,(1-t)*4.6)
        let hue=event.base ? 0xffbd46:0x39cfff,glint=event.base ? 0xfff3b2:0xb6ffff
        let lift=quiet ? 0:sin(min(1,max(0,t-0.105)*1.93)*Double.pi)*17
        let spin=quiet ? 0:t*2.9
        if !front {
            let expansion=quiet ? 1:1-pow(max(0,1-t*4),3)
            let size=106+126*expansion
            light("haze",hue,x,y+63,size*1.24,fade*(quiet ? 0.23:0.48))
            light("sigil",glint,x,y+6,size,0.85*fade,spin,0.30)
            light("ring",hue,x,y+6,size+12,0.91*fade,0,0.29)
            if !quiet {
                light("sigil",hue,x,y+72,198*expansion,0.42*fade,-spin*0.57)
                let pulse=max(0,1-abs(t-0.26)*3.6)
                light("ring",glint,x,y+67,82+286*min(t*2,1),pulse*0.71)
                for i in -4...4 {
                    let k=Double(i),u=min(1,max(0,(t-abs(k)*0.019)*3.8))
                    let length=(245-abs(k)*26)*sin(u*1.56)
                    let width=23+15*pulse
                    light("haze",i%2==0 ? glint:hue,x+k*21,y+length*0.48,width,fade*(0.31+0.24*pulse),-k*0.042,length/width)
                }
            }
            return lift
        }
        if !quiet {
            for i in 0..<20 {
                let k=Double(i),u=(t*1.39+k*0.618).truncatingRemainder(dividingBy:1)
                let a=2.4*k+spin*1.34,dx=cos(a)*(64+46*u)
                if abs(dx)<37 && u<0.56 {continue}
                let tint=i%3==0 ? white:glint
                light("star",tint,x+dx,y+u*213,10+17*abs(cos(a)),fade*sin(u*Double.pi),a)
            }
        }
        let primary=event.base ? "LEVEL UP  \(p.level)":"JOB LEVEL UP  \(p.mastery.level)"
        let h=min(404,y+168+(quiet ? 0:24*(1-pow(1-t,4))))
        let cx=x.clamped(146,w-146),size=quiet ? 25:Int((22+5*min(1,t*6)+6*max(0,1-abs(t-0.19)*11)).rounded())
        light("haze",0x171031,cx,h,307,0.82*fade,0,0.24,false,false)
        label(primary,cx,h,size,glint,true,226,fade)
        for side in [-1.0,1.0] {light("star",glint,cx+side*122,h,29,fade,side*spin)}
        if event.base && event.job {label("JOB LEVEL UP  \(p.mastery.level)",cx,h-29,20,0x94f8ff,true,228,fade)}
        return lift
    }
}
