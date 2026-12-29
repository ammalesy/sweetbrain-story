import Foundation
import CoreGraphics

extension Foe {
    var motif:MonsterArt? {boss ? nil:MonsterArt(rawValue:species)}
}

// Stable catalogue IDs, independent of localized names, levels and move overrides.
// Each creature has two small cached textures. Time, facing and scale stay on sprites.
enum MonsterArt:Int,CaseIterable {
    case mali=0,benja,kati,bua,phayu
    case tuk=5,neonbill,jaw,plakad,nila
    case koban=10,mame,takomaru,suisui,akane
    case daruma=15,shiba,kani,raiwolf,tsuru
    case nimbus=20,aureon,voltrum,yuna,selene

    enum Flow {case dash,flutter,pulse,current,lightning,orbit}
    var flow:Flow {
        switch self {
        case .mali,.phayu,.nila,.kani:return .dash
        case .benja,.kati,.bua,.mame,.tsuru:return .flutter
        case .tuk,.koban,.daruma,.shiba:return .pulse
        case .plakad,.takomaru,.suisui,.akane:return .current
        case .neonbill,.jaw,.raiwolf,.voltrum:return .lightning
        case .nimbus,.aureon,.yuna,.selene:return .orbit
        }
    }
    var accent:Int {
        switch self {
        case .mali:return 0xff3841
        case .benja:return 0xffde48
        case .kati:return 0xffcc2a
        case .bua:return 0xff508c
        case .phayu:return 0xff541b
        case .tuk:return 0xffb324
        case .neonbill:return 0x24edff
        case .jaw:return 0x00d7bc
        case .plakad:return 0x16e6ff
        case .nila:return 0x5549ff
        case .koban:return 0xff8032
        case .mame:return 0x15bc54
        case .takomaru:return 0xffad2b
        case .suisui:return 0x009be9
        case .akane:return 0xffac25
        case .daruma:return 0xffc34f
        case .shiba:return 0x25f5ff
        case .kani:return 0xf22441
        case .raiwolf:return 0xe2f6ff
        case .tsuru:return 0xff2573
        case .nimbus:return 0xff9e26
        case .aureon:return 0xffcf54
        case .voltrum:return 0x9964ff
        case .yuna:return 0xffe695
        case .selene:return 0x75dfff
        }
    }

    // Local +X is the direction of flight. Use solid shaded cores so a shot
    // remains legible against the sky even when additive light is washed out.
    func texture()->CGImage {
        canvas(112,112,1.5) {g,_ in
            g.translateBy(x:56,y:56)
            g.setLineCap(.round);g.setLineJoin(.round)
            let a=MonsterBrush(g)
            let ice=0xf1ffff,gold=0xffdc54,red=0xe5333c,pink=0xff71c4,blue=0x347cfc
            func feather(_ tip:Int,_ root:Int) {
                a.gem([(-45,-16),(-28,7),(-7,17),(-10,10),(9,20),(32,18),(46,11),(27,-6),(6,-15),(-5,-13),(-19,-22)],tip,root)
                a.line([(-46,-20),(2,1),(38,11)],ice,4)
                for j in 0...2 {
                    let x=Double(j*13-19)
                    a.line([(x,x*0.31),(x-3,x*0.31+12)],ice,2.3)
                    a.line([(x+4,x*0.31),(x-1,x*0.31-11)],root,2.5)
                }
            }
            func paw(_ light:Int,_ shade:Int) {
                a.oval(-7,0,41,40,light,shade)
                for side in [-1.0,1] {
                    a.oval(-15,side*15,25,23,light,shade)
                    a.oval(7,side*29,17,17,light,shade)
                    a.oval(26,side*11,22,19,light,shade)
                }
                a.star(-6,2,9,ice)
            }
            switch self {
            case .mali: // Taxi checkers and a lucky cat's paw
                a.arc(42,-1.23,1.23,red,9)
                for j in 0..<7 {
                    g.saveGState();g.rotate(by:Double(j-3)*0.33)
                    a.solid([(-47,-7),(-34,-6),(-34,6),(-47,7)],j%2==0 ? ice:red)
                    g.restoreGState()
                }
                paw(0xfff787,0xff7214)
            case .benja:
                feather(0x7affad,0x008663)
                a.gem([(-2,0),(23,14),(46,11),(22,-6)],0xfffb8e,0xf9a017)
                a.star(28,8,9,ice)
            case .kati:
                g.rotate(by:0.44)
                a.oval(1,-5,73,52,0xfffa62,0xff7914)
                a.petal(-28,4,40,19,1.07,0xadff55,0x0a9244)
                a.petal(-24,4,28,14,2.26,0xcaff73,0x0f9541)
                a.line([(-13,9),(1,12),(12,10)],0xfff7bc,5)
                a.star(24,-5,8,0xffeb67)
            case .bua:
                for n in -2...2 {
                    a.petal(0,-22,n==0 ? 64:54,28,.pi/2+Double(n)*0.62,0xfff2fc,0xe82183)
                }
                for side in [-1.0,1] {
                    a.petal(0,-27,42,20,side>0 ? 0.12:3.02,0x7fffc5,0x00957b)
                    a.petal(0,-24,37,23,.pi/2+side*0.77,0xffcee3,0xff445e)
                }
                a.star(0,-6,17,0xfffa92)
            case .phayu:
                for n in -1...1 {
                    let x=Double(n)*17
                    a.gem([(x-25,-40),(x+5,-8),(x+9,17),(x+4,41),(x+20,15),(x+16,-6)],0xffed60,0xf34508)
                    a.line([(x+12,22),(x+10,-1),(x-12,-27)],0xfffaad,3)
                }
            case .tuk: // Gold meter needle, cyan digital ticks
                a.oval(0,0,71,71,0x2153b0,0x0f163a)
                a.arc(36,-0.83,3.98,0x30ffff,7)
                for j in 0...6 {
                    let r=Double(j)*0.68-0.47
                    a.line([(24*cos(r),24*sin(r)),(30*cos(r),30*sin(r))],j<2 ? 0xff6253:ice,3)
                }
                a.gem([(-8,-11),(-5,7),(37,19),(5,-7)],gold,0xff681b)
                a.oval(0,0,14,14,ice,0xff9222)
                a.line([(-17,-19),(16,-19)],gold,5)
            case .neonbill:
                a.gem([(-48,7),(11,33),(0,13),(48,12),(-15,-36),(-3,-10),(-39,-13)],0xff92d9,0xdb0ca3)
                a.line([(-26,1),(2,6),(-2,-2),(29,6)],ice,4)
                a.line([(-34,-27),(-21,-19),(-26,-32),(7,-18)],0x2ffbff,4)
            case .jaw: // Circuit traces converge on the jaws
                for side in [-1.0,1] {
                    g.saveGState();g.scaleBy(x:1,y:side)
                    a.gem([(-42,0),(-19,31),(16,31),(45,18),(15,16),(8,6),(1,16),(-9,13),(-16,4)],0xcaff53,0x159848)
                    a.line([(-43,17),(-23,17),(-14,26),(6,26)],0x5dffee,4)
                    a.oval(10,26,9,9,ice,0x22dac4)
                    g.restoreGState()
                }
                a.star(-17,0,16,0xc7ff91)
            case .plakad:
                for n in -2...2 {
                    let angle=Double(n)*0.37
                    a.petal(19,0,62-Double(abs(n))*5,23,Double.pi+angle,n%2==0 ? pink:0x9affff,n%2==0 ? 0x992edb:0x038ccc)
                }
                a.gem([(-3,0),(16,18),(45,0),(16,-18)],ice,0xfc43bb)
                a.star(16,3,9,ice)
            case .nila:
                a.gem([(-46,27),(-6,24),(43,3),(3,-29),(-21,-30),(0,-8),(-18,10)],0x57cfff,0x281363)
                a.solid([(-26,18),(9,11),(32,2),(-6,-22),(9,-9),(14,2)],0x180e42)
                a.line([(-32,26),(-5,22),(31,6)],gold,3)
                a.star(17,0,12,0x8efaff)
            case .koban:
                a.oval(0,0,83,83,0xfffb8f,0xd97104)
                a.arc(32,0,2 * .pi,0xffed80,5)
                a.solid([(-13,-13),(13,-13),(13,13),(-13,13)],0x903405)
                a.line([(-11,-12),(12,-12),(12,11)],0xfffb87,4)
                for side in [-1.0,1] {a.line([(-9,22*side),(9,22*side)],0xbd5908,4)}
                a.star(-24,21,15,ice)
            case .mame:
                a.petal(-33,-21,86,53,0.53,0xd2ff54,0x009942)
                a.line([(-44,-29),(-6,-4),(33,18)],0xfffe93,4)
                for x in [-15.0,1,15] {
                    a.line([(x-3,x*0.55+16),(x,x*0.55),(x+15,x*0.55-8)],0xf4ffb4,2.7)
                }
            case .takomaru:
                a.oval(0,0,75,75,0xffd66e,0xde4316)
                a.gem([(-36,5),(-30,21),(-17,32),(0,37),(21,29),(34,15),(25,4),(19,-12),(12,-14),(6,2),(-14,0),(-20,-9),(-26,4)],0xb33620,0x61162b)
                a.line([(-29,13),(2,24),(-9,10),(24,16)],0xfff8bf,5)
                a.star(-11,29,9,0x9aff55)
                a.star(16,24,6,0xa3ff70)
            case .suisui:
                a.oval(0,0,76,76,0x4dffe1,0x057acc)
                a.arc(30,0.23,4.94,0xcaffff,7)
                a.arc(17,-2.46,2.74,ice,6)
                a.oval(1,1,12,12,ice,0x76ffda)
                a.oval(34,25,14,14,ice,0x10c5ef)
                a.oval(-26,-34,9,9,ice,0x10c5ef)
            case .akane:
                a.gem([(-46,21),(-10,16),(-18,37),(16,25),(37,7),(32,-13),(10,-29),(-20,-26),(-40,-12),(-17,-11)],0xffb523,0xe60938)
                a.petal(-24,9,50,29,-0.37,0xfffe99,0xff5c07)
                a.petal(-14,-12,44,22,0.27,ice,0xffad00)
            case .daruma:
                a.oval(0,0,72,72,0xff603a,0xb40c22)
                a.arc(38,0.4,3.28,gold,6)
                a.arc(38,3.54,6.42,gold,6)
                a.line([(-29,4),(-9,-3),(0,10),(9,-3),(29,4)],0xffe7b0,9)
                a.line([(-14,-18),(0,-13),(14,-18)],gold,4)
                a.line([(-23,18),(-9,11)],0x441128,6)
                a.line([(23,18),(9,11)],0x441128,6)
            case .shiba:
                for sign in [-1.0,1] {
                    a.arc(44,sign * .pi/2-0.73,sign * .pi/2+0.73,0x61edff,5)
                    a.arc(33,sign * .pi/2-0.56,sign * .pi/2+0.56,ice,3)
                }
                g.scaleBy(x:0.73,y:0.73)
                paw(0xb5ffff,blue)
            case .kani:
                for side in [-1.0,1] {
                    g.saveGState();g.scaleBy(x:1,y:side)
                    a.gem([(-37,3),(-24,28),(-3,34),(27,25),(44,7),(16,16),(9,7),(-2,13),(-16,2)],0xffc142,0xd00e37)
                    a.line([(-21,24),(-4,28),(21,22)],0xffed9c,4)
                    g.restoreGState()
                }
                a.star(-20,0,19,0xfff281)
            case .raiwolf:
                for n in -1...1 {
                    g.saveGState();g.rotate(by:Double(n)*0.52)
                    if n != 0 {g.translateBy(x:-12,y:Double(n)*17);g.scaleBy(x:0.69,y:0.74)}
                    a.gem([(-38,-6),(-12,15),(46,0),(-16,-17)],ice,0xe32b54)
                    a.solid([(-38,-6),(-12,15),(46,0),(-14,2)],n==0 ? red:0x677c9b)
                    a.line([(-33,-6),(-14,2),(37,0)],ice,3)
                    g.restoreGState()
                }
            case .tsuru:
                feather(ice,0xfe368e)
                a.gem([(-28,-21),(5,-5),(49,8),(13,-9)],0xffdbfd,0xd60079)
                a.star(7,-5,12,0xfff39a)
            case .nimbus:
                for n in 0..<10 {
                    g.rotate(by:Double.pi/5)
                    a.gem([(16,-9),(n%2==0 ? 46:37,0),(16,9)],0xfffba5,0xff9120)
                }
                a.oval(0,0,50,50,0xfffbd6,0xffab21)
                a.star(0,0,18,ice)
            case .aureon:
                a.arc(32,0,2 * .pi,gold,6)
                for n in 0...3 {
                    g.rotate(by:.pi/2)
                    a.gem([(22,-1),(34,-9),(47,0),(34,9)],ice,n%2==0 ? gold:0x12baff)
                }
                a.gem([(-17,0),(0,28),(17,0),(0,-28)],ice,0x176afa)
                a.star(1,3,12,ice)
            case .voltrum:
                a.arc(31,0.65,2.29,accent,7)
                a.arc(31,3.80,5.42,accent,7)
                a.gem([(-46,-19),(-1,32),(19,34),(4,12),(46,18),(-8,-36),(2,-10)],0xffff56,0xff7e0a)
                a.line([(-26,-6),(2,17),(-7,0),(26,9),(-1,-18)],ice,4)
            case .yuna:
                a.arc(27,0,2 * .pi,0xc294ff,4)
                var points=[(Double,Double)]()
                for n in 0..<10 {
                    let t=Double(n)*Double.pi/5+Double.pi/2,r=n%2==0 ? 44.0:19
                    points.append((r*cos(t),r*sin(t)))
                }
                a.gem(points,0xffeca1,0x974eff)
                a.star(0,1,18,ice)
                a.star(32,29,8,0xfffaae)
                a.star(-35,-19,7,0xfffaae)
            case .selene:
                let moon=CGMutablePath()
                moon.move(to:CGPoint(x:19,y:41))
                moon.addCurve(to:CGPoint(x:19,y:-41),control1:CGPoint(x:-56,y:39),control2:CGPoint(x:-56,y:-39))
                moon.addCurve(to:CGPoint(x:19,y:41),control1:CGPoint(x:-15,y:-20),control2:CGPoint(x:-15,y:20))
                a.shade(moon,ice,0x6f48ff)
                a.star(18,0,21,0xb9faff)
                a.star(37,19,6,ice)
            }
        }
    }

    // A tapered ribbon sits behind the moving core. The tail fades to zero at
    // the left edge, and the head overlaps the centre of the projectile.
    func trailTexture()->CGImage {
        canvas(144,56,1) {g,_ in
            let tint=Species.builtIn[rawValue].color
            g.translateBy(x:0,y:28)
            func streak(_ path:CGMutablePath,_ hue:Int,_ alpha:Double) {
                g.saveGState()
                g.setShadow(offset:.zero,blur:3,color:rgb(0x100726,0.72))
                g.addPath(path);g.setLineWidth(1.4);g.setStrokeColor(rgb(0x211138,0.24));g.strokePath()
                g.restoreGState()
                g.saveGState();g.addPath(path);g.clip()
                g.drawLinearGradient(gradient(rgb(hue,0),rgb(hue,alpha)),start:.zero,end:CGPoint(x:135,y:0),options:[.drawsAfterEndLocation])
                g.restoreGState()
            }
            func band(_ base:Double,_ bend:Double,_ end:Double,_ width:Double,_ hue:Int) {
                let path=CGMutablePath()
                path.move(to:CGPoint(x:0,y:base))
                path.addCurve(to:CGPoint(x:144,y:end+width),control1:CGPoint(x:46,y:base+bend),control2:CGPoint(x:90,y:end-bend+width))
                path.addCurve(to:CGPoint(x:0,y:base),control1:CGPoint(x:90,y:end-bend-width),control2:CGPoint(x:46,y:base+bend))
                streak(path,hue,0.95)
            }
            switch flow {
            case .dash:
                for j in -1...1 {band(Double(j)*23,0,Double(j)*10,4,j==0 ? 0xffffff:accent)}
            case .flutter:
                band(20,-32,-4,8,tint);band(-16,25,3,5,accent);band(8,-21,0,2,0xffffff)
            case .current:
                band(-13,51,4,8,tint);band(14,-44,-5,9,accent);band(8,-40,0,2.5,0xffffff)
            case .pulse:
                for j in 0..<5 {
                    let x=Double(j*29+15),h=24-Double(j)*2.8
                    let path=MonsterBrush(g).path([(x,-h),(x+13,0),(x,h),(x+6,h),(x+22,0),(x+6,-h)])
                    streak(path,j%2==0 ? tint:accent,1)
                }
            case .lightning:
                for sign in [-1.0,1] {
                    g.saveGState();g.scaleBy(x:1,y:sign)
                    let path=MonsterBrush(g).path([(0,23),(48,-5),(39,10),(92,-11),(82,6),(144,-7),(144,4),(68,17),(77,1),(31,15),(40,2)])
                    streak(path,sign>0 ? tint:accent,1)
                    g.restoreGState()
                }
            case .orbit:
                band(-21,17,4,9,tint);band(21,-17,-4,4,accent)
                let a=MonsterBrush(g)
                for j in 0...3 {a.star(Double(j*31+24),j%2==0 ? 10:-11,Double(j)+3,0xfffad9)}
            }
        }
    }
}

private struct MonsterBrush {
    let g:CGContext
    init(_ context:CGContext) {g=context}
    func path(_ points:[(Double,Double)])->CGMutablePath {
        let p=CGMutablePath()
        for (i,q) in points.enumerated() {
            let point=CGPoint(x:q.0,y:q.1)
            if i==0 {p.move(to:point)} else {p.addLine(to:point)}
        }
        return p
    }
    func solid(_ points:[(Double,Double)],_ hue:Int) {
        g.addPath(path(points));g.setFillColor(rgb(hue));g.fillPath()
    }
    func line(_ points:[(Double,Double)],_ hue:Int,_ w:Double) {
        g.addPath(path(points));g.setStrokeColor(rgb(hue));g.setLineWidth(w);g.strokePath()
    }
    func arc(_ r:Double,_ start:Double,_ end:Double,_ hue:Int,_ w:Double) {
        g.beginPath();g.addArc(center:.zero,radius:r,startAngle:start,endAngle:end,clockwise:false)
        g.setStrokeColor(rgb(hue));g.setLineWidth(w);g.strokePath()
    }
    func shade(_ path:CGPath,_ hi:Int,_ lo:Int) {
        let bounds=path.boundingBoxOfPath
        g.saveGState()
        g.addPath(path);g.setStrokeColor(rgb(0x220e38,0.90));g.setLineWidth(7);g.strokePath()
        g.addPath(path);g.clip()
        g.drawLinearGradient(gradient(rgb(hi),rgb(lo)),start:CGPoint(x:bounds.midX,y:bounds.maxY),
                             end:CGPoint(x:bounds.midX,y:bounds.minY),options:[])
        g.restoreGState()
        g.addPath(path);g.setStrokeColor(rgb(0xfff9e9,0.95));g.setLineWidth(2.5);g.strokePath()
    }
    func gem(_ points:[(Double,Double)],_ hi:Int,_ lo:Int) {
        let p=path(points);p.closeSubpath();shade(p,hi,lo)
    }
    func oval(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ hi:Int,_ lo:Int) {
        shade(CGPath(ellipseIn:rect(x,y,w,h),transform:nil),hi,lo)
    }
    func petal(_ x:Double,_ y:Double,_ length:Double,_ width:Double,_ angle:Double,_ hi:Int,_ lo:Int) {
        g.saveGState();g.translateBy(x:x,y:y);g.rotate(by:angle)
        let p=CGMutablePath()
        p.move(to:.zero)
        p.addQuadCurve(to:CGPoint(x:length,y:0),control:CGPoint(x:length*0.44,y:width))
        p.addQuadCurve(to:.zero,control:CGPoint(x:length*0.58,y:-width))
        shade(p,hi,lo)
        g.restoreGState()
    }
    func star(_ x:Double,_ y:Double,_ r:Double,_ hue:Int) {
        let points=(0..<8).map { i -> (Double,Double) in
            let radius=i%2==0 ? r:r*0.31
            let angle=Double(i)*Double.pi/4
            return (x+cos(angle)*radius,y+sin(angle)*radius)
        }
        solid(points,hue)
    }
}
