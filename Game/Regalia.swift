import Foundation
import CoreGraphics

struct Regalia {
    let job,tier:Int
    let costume:Int?
    init(_ player:Profile,previewClass:Int?=nil) {
        job=player.job;costume=player.looks.wearing[2].map{$0/3}
        tier=costume==nil ? (previewClass ?? player.looks.outfitTier(player.classIndex)):0
    }
    var starter:Bool {tier==0 && costume==nil}
    // Boss suits and starter clothes have their own rig paths.
    var armorSet:String? {
        guard costume==nil && tier>0 else {return nil}
        switch job {
        case 0:return "blade\(tier)"
        case 1:return "mage\(tier)"
        case 2:return "hunter\(tier)"
        case 3:return "rogue\(tier)"
        default:return nil
        }
    }
    var torso:String {
        if let costume=costume {return "dress\(costume)_0"}
        return Self.classTorso(job,tier)
    }
    static func classTorso(_ job:Int,_ tier:Int)->String {
        tier==0 ? "starter\(job)":"regalia\(job)_\(tier)"
    }
    var height:Double {costume != nil ? 40:[42,36,39,42][tier]}
    static let capFraction=0.82
    var openCuff:Bool {
        if let costume {return costume != 4}
        return armorSet != nil
    }
    // Centre of the painted sleeve opening relative to the torso pivot.
    var shoulder:Joint {
        if let costume {
            return [Joint(-10.4,7.3),Joint(-10.2,7.8),Joint(-10,7.2),Joint(-10.3,7.5),Joint(-8,8.6)][costume]
        }
        if job==0 {return Joint(-height*0.26,height*0.21)}
        return Joint(-height*0.24,height*0.20)
    }
    // Keep the red scarf visible on the two high-collared sword tunics.
    var collarLift:Double {
        guard job==0 && costume==nil else {return 0}
        return tier==3 ? 5.0:tier==2 ? 4.0:0
    }
    var metal:Int {job==3 ? 0xddf3ff:0xffda78}
    var hue:Int {[0xff394c,0xb456ff,0x2ee49a,0x47eaff][job]}
    // The off hand shows curled fingers, not the knuckles of the weapon hand.
    func glove(palm:Bool)->Ink {
        if let armorSet {return .art(armorSet+(palm ? "Palm":"Glove"))}
        if starter {return .art(palm ? "starterPalm":"starterGlove")}
        if let set=costume {return .art("dress\(set)_"+(palm ? "palm":"glove"))}
        return limb("unit\(job)_"+(palm ? "palm":"3"))
    }
    func limb(_ name:String)->Ink {
        tier==0 ? .art(name):.trim(name,job,tier)
    }
}

extension Paint {
    func trim(_ name:String,_ job:Int,_ tier:Int)->CGImage {
        let image=fetch(.art(name))
        let dye=[0xcc2845,0x9c51dd,0x14aa73,0x0099cd][job]
        let gold=job==3 ? 0xa1d9ff:0xffc74a
        return canvas(Double(image.width),Double(image.height),1) {g,b in
            g.draw(image,in:b);g.clip(to:b,mask:image)
            g.setBlendMode(.color);g.setFillColor(rgb(dye,0.24+Double(tier)*0.14));g.fill(b)
            g.setBlendMode(.normal)
            for i in 0..<tier {
                let y=0.61-Double(i)*0.11
                let width=b.height*(i==0 ? 0.052:0.025)
                let path=CGMutablePath()
                path.move(to:CGPoint(x:0,y:y*b.height))
                path.addLine(to:CGPoint(x:b.midX,y:(y-0.10)*b.height))
                path.addLine(to:CGPoint(x:b.maxX,y:y*b.height))
                g.addPath(path);g.setStrokeColor(rgb(0x451931,0.7));g.setLineWidth(width+2);g.strokePath()
                g.addPath(path);g.setLineWidth(width);g.setStrokeColor(rgb(gold));g.strokePath()
            }
            if tier==3 {
                g.setBlendMode(.screen)
                g.drawLinearGradient(gradient(rgb(gold,0.36),rgb(dye,0.04)),start:.zero,end:CGPoint(x:b.width,y:b.height),options:[])
            }
        }
    }
}

extension Game {
    func wings(_ id:Int,_ r:RigPainter,_ pose:HeroPose,_ motion:HeroMotion,_ reduced:Bool) {
        let set=id/3,root=pose.back+Joint(4,-3).rotated(pose.lean)
        let alpha=reduced ? 0:sin(b.clock*2.5+Double(set)*0.25)*0.067
        let fan=reduced ? 0:sin((motion.attack ?? 0) * .pi)*0.13+motion.airborne*0.11
        let open=[0.37,0.24,0.34,0.27,0.23][set]+alpha-fan
        let bank=pose.backTurn*0.11
        let height=[78.0,79,75,79,76][set]*(r.scale<0.8 ? 0.63:1)
        for side in [-1.0,1] {
            let angle=bank-open*side
            r.part("look\(id)",root,height,angle,0.91,0.19,1,side>0,1.18)
            if !reduced && r.scale>0.8 {
                let p=r.point(root+Joint(side*height*0.65,height*0.51).rotated(angle))
                light("star",Wardrobe.colors[set],p.x,p.y,22*r.scale,(0.55+0.35*sin(b.clock*3+side))*r.alpha,angle)
            }
        }
    }
    func wingIcon(_ name:String,_ x:Double,_ y:Double,_ size:Double,_ opacity:Double,_ angle:Double) {
        let r=RigPainter(self,x,y-size*0.095,100,1,opacity)
        for sign in [-1.0,1] {
            r.part(name,.zero,size*0.69,angle-sign*0.26,0.94,0.19,1,sign>0)
        }
    }
}
