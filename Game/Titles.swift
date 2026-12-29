import Foundation

// Stable identifiers belong to individual heroes. Progress comes from permanent
// milestones, including the shared collection, so old saves qualify immediately.
enum HeroTitle:String,CaseIterable {
    case rookie, hunter, scout, rising, slayer, collector, adept, explorer
    case stylist, veteran, guardian, stellar, champion, chosen, sovereign

    func progress(_ hero:Profile)->(current:Int,goal:Int) {
        let counts=hero.bestiary?.counts ?? []
        switch self {
        case .rookie:    return (1,1)
        case .hunter:    return (hero.bestiary?.total ?? 0,100)
        case .scout:     return (hero.highest,10)
        case .rising:    return (hero.level,30)
        case .slayer:    return (counts.dropFirst(25).reduce(0,+),1)
        case .collector: return (hero.cardBook?.collected ?? 0,5)
        case .adept:     return (hero.mastery.level,60)
        case .explorer:  return (counts.filter{$0>0}.count,20)
        case .stylist:   return (hero.looks.owned.count,3)
        case .veteran:   return (hero.bestiary?.total ?? 0,10_000)
        case .guardian:  return (counts.dropFirst(25).filter{$0>0}.count,4)
        case .stellar:   return (hero.cardBook?.ranks.max() ?? 0,5)
        case .champion:  return (hero.finished ? 1:0,1)
        case .chosen:    return (hero.cardBook?.ranks.dropFirst(25).filter{$0>0}.count ?? 0,1)
        case .sovereign: return (hero.cardBook?.ranks.dropFirst(25).filter{$0>0}.count ?? 0,4)
        }
    }
    func unlocked(_ hero:Profile)->Bool {
        let (value,goal)=progress(hero)
        return value>=goal
    }
    var colors:(face:Int,edge:Int,ink:Int) {
        switch self {
        case .rookie:return (0x79512e,0xffcb5c,0xffefb1)
        case .hunter,.scout:return (0x1b6158,0x70e1ba,0xc3ffeb)
        case .rising,.slayer,.collector:return (0x265783,0x72caff,0xc7edff)
        case .adept,.explorer,.stylist:return (0x533c82,0xba9fff,0xeee0ff)
        case .veteran,.guardian,.stellar:return (0x823456,0xff90ad,0xffd4dd)
        case .champion:return (0x215377,0x7ceaff,0xffecaf)
        case .chosen:return (0x872c47,0xffb74e,0xffefd0)
        case .sovereign:return (0x632e89,0xffdc73,0xfff6cc)
        }
    }
}

extension Profile {
    var equippedTitle:HeroTitle {
        guard let titleID,let title=HeroTitle(rawValue:titleID),title.unlocked(self) else {return .rookie}
        return title
    }
}

extension Game {
    func worldTitle(_ title:HeroTitle,_ x:Double,_ footY:Double,_ width:Double=151,_ height:Double=25) {
        titlePlate(title,x,footY-44*WorldPlate.scale,width,height,inWorld:true)
    }

    func titlePlate(_ title:HeroTitle,_ x:Double,_ y:Double,_ width:Double,_ height:Double,inWorld:Bool=false) {
        // Status and title selection show full-size previews.
        let s=inWorld ? WorldPlate.scale:1
        let (face,edge,ink)=title.colors
        let rare=title == .chosen || title == .sovereign || title == .champion
        let jewel=title == .sovereign ? 0x85fff2:edge
        let radius=Int(height*0.38)
        // Scale the same panel textures as the menu, including their borders.
        func panel(_ w:Double,_ h:Double,_ r:Int,_ top:Int,_ base:Int,_ border:Int,
                   offset:Double=0,alpha:Double=1) {
            let key=Ink.panel(Int(w.rounded()),Int(h.rounded()),r,top,base,border)
            send(key,x,y+offset*s,w*s,h*s,alpha)
        }
        panel(width+2,height+2,radius+1,0x100d25,0x100d25,-1,offset:-1.5)
        panel(width,height,radius,face,0x171632,edge)
        if rare {panel(width-7,height-6,radius-2,face,0x211636,edge,alpha:0.56)}
        for sign in [-1.0,1] {
            let cx=x+sign*(width/2-11)*s
            if rare {
                for i in 0..<2 {
                    let d=Double(i)
                    send(.panel(22,6,3,ink,edge,-1),cx+sign*(9-d*2)*s,y+(4-d*6)*s,(19-5*d)*s,4*s,1,sign*(0.44-0.36*d))
                }
            }
            let size=(rare ? 9.0:5.0)*s
            send(.panel(12,12,2,ink,jewel,-1),cx,y,size,size,1,.pi/4)
            if title == .sovereign {light("star",jewel,cx,y,22*s,0.86)}
        }
        let text=tr("title."+title.rawValue),limit=width-(rare ? 45:35)
        if inWorld {plateLabel(text,x,y+0.5*s,15,ink,true,limit,height-5)}
        else {label(text,x,y+0.5,height>30 ? 19:15,ink,true,limit)}
    }
    func titleMenu() {
        let titles=HeroTitle.allCases
        let count=titles.filter{$0.unlocked(p)}.count
        frame(tr("titles.name"),"")
        label(tr("titles.count",count,titles.count),mid-132,519,20,blue,false,209)
        label(tr("titles.hint"),mid+169,519,17,pale,false,370)
        for (index,title) in titles.enumerated() {
            let x=mid+Double(index%3-1)*298,y=428-Double(index/3)*84
            let (value,goal)=title.progress(p)
            let open=value>=goal,selected=title==p.equippedTitle
            box(x,y,288,77,14,selected ? 0x544b48:open ? 0x32456a:0x223150,
                selected ? 0x2d263b:0x121b36,selected ? 0xffd87f:open ? 0x748fba:0x3f5171)
            titlePlate(title,x-10,y+13,209,33)
            let icon=selected ? "checkmark.seal.fill":open ? "chevron.right":"lock.fill"
            symbol(icon,x+119,y+13,selected ? 25:17,selected ? gold:open ? blue:0x9aaac7)
            let goalText=tr("goal."+title.rawValue)
            let caption=open ? goalText:goalText+"  ·  "+value.formatted()+"/"+goal.formatted()
            label(caption,x,y-20,15,selected ? gold:open ? 0xa4f1d6:pale,false,269)
            if open && !selected {button(.equipTitle(title),x,y,288,77)}
        }
    }
}
