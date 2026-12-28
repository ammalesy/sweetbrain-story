import Foundation
import CoreGraphics

@main struct JoystickTests {
    static func main() {
        let key="Stick."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var p=Profile(job:0)
        p.level=100;p.unlockedClass=3;p.mastery.level=100;p.highest=50;p.nickname="Roux"
        p.lessons=LessonRecord(muted:true)
        for id in [2,3,6,9] {p.mastery.learn(id,base:p.level)}
        let q=Quest.all.first{$0.target != nil && p.journal.available($0)}!
        precondition(p.transact(q,at:q.giver))
        saves.write(p)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        precondition(game.musicTrack==MapMusic.menuTrack)
        game.act(.job(1));game.act(.start)
        precondition(game.entry==nil && game.p.job==1 && game.p.displayName=="Roux")
        game.play(0)
        let b=game.b
        func point(_ x:Double=0,_ y:Double=0)->CGPoint {
            CGPoint(x:game.stickCenter.x+x,y:game.stickCenter.y+y)
        }
        func press(_ action:Action,_ id:Int) {
            let r=game.buttons.first{$0.action==action}!.bounds
            game.touch(id,CGPoint(x:r.midX,y:r.midY),true)
        }
        for (width,inset,bottom) in [(1067.0,16.0,12.0),(1067,80,29),(1300,80,25),(1440,94,34)] {
            game.w=width;game.inset=inset;game.bottom=bottom
            game.render()
            let pad=game.buttons.first{$0.action == .joystick}!.bounds
            precondition(pad.width==pad.height && pad.minY>bottom && pad.minX>=inset)
            game.touch(1,point(95,95),true)
            precondition(game.stick==nil)
            press(.joystick,1)
            game.touch(1,point(9,5))
            precondition(!b.left && !b.right)
            game.touch(1,point(-150,0))
            precondition(b.left && !b.right && game.stick?.offset.x == -WalkStick.travel)
            game.touch(2,point(90),true);game.touch(2,nil)
            precondition(b.left && game.stick?.finger==1)
            game.touch(1,point(0,80))
            precondition(!b.left && !b.right)
            let potion=game.buttons.first{$0.action == .drink(0)}!.bounds
            let stock=b.p.supplies.counts
            game.touch(1,CGPoint(x:potion.midX,y:potion.midY))
            precondition(b.right && b.p.supplies.counts==stock)
            game.touch(1,point(90))
            press(.hit,3)
            precondition(b.right && b.held)
            game.touch(1,point(-105,-100))
            precondition(b.left && b.held && !game.stick!.down)
            game.touch(3,nil)
            precondition(!b.held && b.left)
            press(.jump,4);game.touch(4,nil)
            precondition(b.left)
            game.cancelTouch(1)
            precondition(!b.left && !b.right && game.stick==nil)
            press(.joystick,1);game.touch(1,point(55))
            press(.skill(0),2)
            precondition(game.skillPress[2] != nil && b.right)
            game.touch(1,nil)
            precondition(game.skillPress[2] != nil && !b.right)
            game.cancelTouch(2)
            press(.joystick,1);game.touch(1,point(-50))
            press(.menu(.more),5)
            precondition(game.stick==nil && !b.left && b.screen == .more)
            game.touch(5,nil);game.render()
            press(.menu(.pause),5)
            precondition(game.stick==nil && !b.left && b.screen == .pause)
            game.touch(1,point(100));game.touch(1,nil);game.touch(5,nil)
            precondition(!b.right)
            game.act(.resume)
        }
        b.load(1)
        game.render()
        b.toggleHunt()
        press(.joystick,1);game.touch(1,point(6,-4))
        precondition(b.hunter.enabled)
        game.touch(1,point(58))
        precondition(!b.hunter.enabled && b.right)
        game.touch(1,nil)
        for visit in [nil,CampVisit(origin:1,viaGate:true)] {
            b.load(1,visit:visit)
            precondition((b.camp != nil)==(visit != nil))
            let ledge=b.ledges[0]
            b.x=ledge.x;b.y=ledge.y;b.grounded=true
            game.render()
            press(.joystick,1)
            game.touch(1,point(70,-70))
            precondition(b.grounded && b.right)
            game.touch(1,point(4,-80))
            precondition(!b.grounded && !b.right && !b.left)
            for _ in 0..<120 {game.simulate(1.0/120)}
            precondition(b.grounded && b.y<ledge.y)
            game.touch(1,point(2,-96))
            precondition(b.grounded)
            game.touch(1,nil)
            precondition(game.stick==nil)
        }
        print("PASS stick ownership, cancellation, combined attacks, jump, pause, AUTO, dead zone and platform descent in field and camp")
    }
}
