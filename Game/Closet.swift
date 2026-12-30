import Foundation

// Temporary, per-slot overrides. Never put locked previews in a saved Profile.
struct FittingRoom {
    enum Pose:String,CaseIterable {case idle="ยืน", run="วิ่ง", strike="โจมตี"}
    var pose=Pose.idle, started=0.0, facing=1.0
    var items:[Int?]=[nil,nil,nil]
    var selected:Int?
    var classPreview:Int?
    var hasPreview:Bool {classPreview != nil || items.contains{$0 != nil}}
    var set:Int? {
        guard let head=items[0], items==[head,head+1,head+2] else {return nil}
        return head/3
    }
    mutating func clear() {items=[nil,nil,nil];selected=nil;classPreview=nil}
    mutating func tryClass(_ tier:Int) {
        // Retain individual hat and wing previews, but leave a full boss set.
        if set != nil {clear()}
        classPreview=classPreview==tier ? nil:tier
        selected=nil;items[2]=nil
    }
    mutating func select(_ id:Int) {
        if id%3==2 {classPreview=nil}
        selected=selected==id ? nil:id
        items[id%3]=selected
    }
    mutating func trySet(_ k:Int) {
        if set==k {clear();return}
        classPreview=nil;selected=nil;items=[k*3,k*3+1,k*3+2]
    }
    func display(_ profile:Profile)->Profile {
        var model=profile
        if classPreview != nil {model.looks.wearing[2]=nil}
        for case let id? in items {model.looks.wearing[id%3]=id}
        return model
    }
    func motion(_ clock:Double,model:Profile)->HeroMotion {
        let t=max(0,clock-started)
        switch pose {
        case .idle:return HeroMotion()
        case .run:
            // Preview the same distance and stride as walking on level ground.
            var gait=Gait(weight:1)
            gait.advanceHero(model.walkSpeed*t,t)
            return HeroMotion(gait:gait)
        case .strike:
            let phase=t.truncatingRemainder(dividingBy:1.36)/0.86
            let first=Int(t/1.36).isMultiple(of:2)
            let style:AttackStyle
            switch model.job {
            case 2:style = .shoot
            case 3:style=first ? .nearCut:.farCut
            default:style=first ? .slash:.thrust
            }
            return HeroMotion(attack:phase<1 ? phase:nil,style:style)
        }
    }
}

extension Game {
    // No opposing target in the fitting room. Send the released arrow
    // along the nocked shaft for a short distance within the preview.
    func previewAvatar(_ model:Profile,_ x:Double,_ y:Double,_ h:Double,_ dir:Double,_ m:HeroMotion,previewClass:Int?=nil) {
        avatar(model,x,y,h,dir,1,m,previewClass:previewClass)
        guard model.job==2,let weapon=model.worn.first(where:{$0.slot==0}),
              let t=m.attack,t>=AttackStyle.contact,t<0.63 else {return}
        var release=m
        release.attack=AttackStyle.contact
        let pose=HeroPose(job:2,motion:release,tier:weapon.set,royal:weapon.royal)
        let u=(t-AttackStyle.contact)/0.18
        let r=RigPainter(self,x,y,h,dir)
        let tip=r.point(pose.weaponTip+Joint(77*u,0).rotated(pose.weaponAngle))
        let angle=dir*pose.weaponAngle,length=Bow.arrow*r.scale
        let center=tip-Joint(dir*length/2,0).rotated(angle)
        let a=1-eased(u,0.60,1)
        light("haze",model.hero.hue,center.x,center.y,length*2.4,a*0.77,angle,0.13)
        send(.shaft,center.x,center.y,length,length*0.16,a,angle,dir<0)
        light("star",model.hero.hue,tip.x,tip.y,h*0.26,a,angle)
    }

    func wardrobeMenu() {
        let closet=p.looks,l=mid-262,r=mid+182
        let model=fitting.display(p)
        let previewLook=fitting.selected,previewSet=fitting.set
        let set=previewLook.map{$0/3} ?? previewSet
        let tint=set.map{Wardrobe.colors[$0]} ?? gold
        let displayed=Regalia(model,previewClass:fitting.classPreview)
        let equipped=Regalia(p)
        let trial=model.looks.wearing != closet.wearing || displayed.tier != equipped.tier
        let status=trial ? "ลองสวม":"กำลังสวมใส่"
        frame("ห้องแฟชั่น","\(status)   •   สะสม \(closet.owned.count) / \(Wardrobe.names.count)   •   แตะบอสเพื่อลองทั้งเซต")
        box(l,291,369,346,19,0x394677,0x151a3b,0x6379a6)
        light("haze",tint,l,327,298,0.33)
        light("sigil",tint,l,328,207,0.23,b.clock*0.13)
        light("haze",0x0a0c25,l,249,225,0.95,0,0.22,false,false)
        light("ring",tint,l,250,229,0.78,0,0.16)
        let dir=fitting.facing
        let height=fitting.pose == .strike ? 98.0:128.0
        previewAvatar(model,l-12*dir,248,height,dir,fitting.motion(b.clock,model:model),previewClass:fitting.classPreview)
        for (i,pose) in FittingRoom.Pose.allCases.enumerated() {
            pill(.previewPose(pose),pose.rawValue,l-124+Double(i)*87,433,81,fitting.pose==pose,true,40)
        }
        pill(.turnPreview,"กลับด้าน",l+135,433,84,false,true,40)
        for tier in 0...3 {
            let x=l+(Double(tier)-1.5)*86
            let unlocked=tier<=p.classIndex
            let selected=displayed.costume==nil && displayed.tier==tier
            let wearing=equipped.costume==nil && equipped.tier==tier
            box(x,210,81,43,11,selected ? 0x815531:0x354970,0x141a36,selected ? gold:0x627ca6)
            art(Regalia.classTorso(p.job,tier),x-21,210,29,unlocked || selected ? 1:0.65)
            label("\(tier+1)",x+6,209,19,selected ? gold:unlocked ? white:pale)
            if wearing {symbol("checkmark.circle.fill",x+25,210,15,0x6cffb4)}
            if !unlocked {symbol("lock.fill",x+25,210,14,selected ? gold:pale)}
            button(.tryClass(tier),x,210,81,43)
        }
        for i in 0...2 {
            let x=l+Double(i-1)*99
            box(x,154,85,54,11,0x273858,0x10142c,0x5d759f)
            if let id=closet.wearing[i] {
                art("look\(id)",x-3,154,45)
                symbol("xmark.circle.fill",x+29,167,18,white)
                button(.wearLook(id),x,154,85,54)
            } else if i==2 {
                art(equipped.torso,x,161,31)
                label("Class \(equipped.tier+1)",x,136,14,gold)
            } else {label(Wardrobe.slots[i],x,154,16,pale)}
            label(Wardrobe.slots[i],r+Double(i)*105+3,446,18,gold)
        }
        pill(.backToBag,"‹  กระเป๋า",l-83,82,153,false,true,46)
        pill(.clearPreview,"เลิกลอง",l+83,82,153,false,fitting.hasPreview,46)
        label("บอสเจ้าของเซต",r-146,446,18,gold)
        for k in Wardrobe.colors.indices {
            let y=394-Double(k)*63,hue=Wardrobe.colors[k]
            box(r-148,y,185,58,14,previewSet==k ? 0x704e77:0x344269,0x141a36,previewSet==k ? gold:0x475b85)
            art("foe\(25+k)_0",r-197,y,48)
            label("แมป \((k+1)*10)",r-114,y+12,17,hue)
            label(Species.all[25+k].name,r-114,y-13,14,white,false,109)
            button(.outfit(k),r-148,y,185,58)
            for i in 0...2 {
                let x=r+Double(i)*105+3,id=k*3+i
                let on=closet.wearing[i]==id,has=closet.owned.contains(id)
                let focus=fitting.items[i]==id
                box(x,y,96,58,13,focus ? 0x855583:has ? 0x405385:0x273355,0x11172f,focus ? gold:on ? 0x7ffcca:has ? hue:0x485b83)
                art("look\(id)",x,y,49,has || focus ? 1:0.58)
                if on {symbol("checkmark.circle.fill",x+33,y+17,19,0x6cffb4)}
                if !has {symbol("lock.fill",x+33,y-16,17,0xbccae8)}
                button(.tryLook(id),x,y,96,58)
            }
        }
        if let id=previewLook {
            let has=closet.owned.contains(id),on=closet.wearing[id%3]==id
            label(Wardrobe.names[id],r-105,83,20,tint,false,226)
            pill(.wearLook(id),has ? (on ? "ถอด":"สวมใส่"):"ดรอปที่แมป \((id/3+1)*10)",r+140,82,204,true,has,47)
        } else if let tier=fitting.classPreview {
            let unlocked=tier<=p.classIndex
            let on=equipped.costume==nil && equipped.tier==tier
            label("ชุด Class \(tier+1)",r-105,83,20,gold,false,212)
            if unlocked {
                pill(.wearClass(tier),on ? "สวมอยู่":"สวมใส่",r+140,82,204,true,!on,47)
            } else {
                symbol("lock.fill",r+42,83,17,pale)
                label("ต้องถึง Class \(tier+1) ก่อน",r+150,83,17,pale,false,185)
            }
        } else {
            label(previewSet==nil ? "แตะชุดคลาสเพื่อลองสวม  •  แฟชั่นไม่มีผลต่อค่าสถานะ":"แตะชิ้นที่ต้องการสวมใส่  •  แตะรูปบอสซ้ำเพื่อเลิกลอง",r+4,82,17,pale,false,480)
        }
    }
}
