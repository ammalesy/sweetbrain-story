import Foundation
import CoreGraphics
import ImageIO

@main struct CheckInTests {
    static func main() throws {
        let day=20_800
        var hero=Profile(job:0)
        hero.lessons=LessonRecord(muted:true)
        let clean=CheckIn(start:day)
        for i in 1...30 {
            let time=day+i-1
            precondition(clean.due(on:time)==Array(max(1,i-3)...i))
            precondition(!clean.available(i+1,on:time) && !clean.available(i-4,on:time))
            let log=hero.checkIn ?? clean
            precondition(log.collect(i,on:time,into:&hero))
            precondition(!log.collect(i,on:time,into:&hero))
        }
        precondition(hero.checkIn?.claimed.nonzeroBitCount==30 && hero.valid)
        precondition(hero.coins==140_000 && hero.stones.stones==60)
        precondition(hero.giftEXP==7 && hero.giftJob==7 && hero.walkBag.diamonds==2_500)
        precondition(hero.looks.owned==Set(6...8))
        precondition(clean.due(on:day-1).isEmpty && clean.due(on:day+30).isEmpty)
        for kind in GiftPotion.allCases {
            let drink=kind.drink(&hero)
            precondition(drink?.prize == .gift(kind,kind.amount) && kind.count(hero)==6)
        }
        hero.level=100;hero.mastery.level=120
        for kind in GiftPotion.allCases {
            precondition(kind.drink(&hero)==nil && kind.count(hero)==6)
        }
        for mask in 0..<8 {
            var owner=Profile(job:1)
            owner.looks.owned=Set((6...8).filter{mask & (1<<($0-6)) != 0})
            owner.looks.owned.insert(9)
            precondition(clean.collect(30,on:day+29,into:&owner))
            precondition(owner.looks.owned==Set(6...9) && owner.walkBag.diamonds==mask.nonzeroBitCount*1_000)
            precondition(!clean.collect(30,on:day+29,into:&owner))
        }
        var full=Profile(job:1)
        full.stones.add(StonePouch.limit)
        precondition(!clean.collect(4,on:day+3,into:&full) && full.checkIn==nil)
        precondition(CheckInReward.reward(10) == .gems(500) && CheckInReward.reward(20) == .gems(2_000))
        precondition(CheckInReward.reward(30) == .oni && CheckInReward.reward(11) == .potion(.base))
        print("PASS 30 rewards, shared eligibility, 3-day catch-up, level caps and overflow")

        let id=UUID().uuidString,saves=try CloudSave.open(id)
        defer {CloudSave.erase(saves)}
        var elapsed=0.0
        let clock=BossClock(signedIn:true,elapsed:{elapsed})
        saves.bossClock=clock
        var player=Profile(job:0)
        player.nickname="Astra";player.lessons=LessonRecord(muted:true)
        saves.write(player)
        player.job=1;saves.write(player)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0)
        precondition(!game.checkInDue && game.p.checkIn==nil)
        clock.accept(Double(day*86400-25200+86399))
        game.simulate(0.02)
        precondition(game.checkInDue && game.p.checkIn==clean)
        game.w=1067
        func tap(_ action:Action) {
            game.render()
            guard let r=game.buttons.last(where:{$0.action==action})?.bounds else {fatalError("No button for \(action)")}
            game.touch(88,CGPoint(x:r.midX,y:r.midY),true);game.touch(88,nil)
        }
        func bounds() {
            game.render()
            if game.checkInView.calendar && game.checkInActive {
                let lastRow=game.buttons.filter{$0.action == .activity(.claimDay(30))}
                if let row=lastRow.first {precondition(row.bounds.minY>=106)}
            }
            for (index,item) in game.buttons.enumerated() {
                let r=item.bounds
                precondition(r.minX>=0 && r.maxX<=game.w && r.minY>=0 && r.maxY<=game.h)
                for other in game.buttons.dropFirst(index+1) {
                    precondition(!r.intersects(other.bounds),"\(item.action) overlaps \(other.action)")
                }
            }
        }
        func open() {tap(.menu(.more));tap(.menu(.events))}
        open()
        for w in [1067.0,1194,1440] {
            game.w=w
            bounds()
            tap(.activity(.calendar(false)));bounds()
            tap(.activity(.calendar(true)))
        }
        game.w=1067
        capture(game,"First")
        tap(.activity(.claimDay(1)))
        precondition(game.checkInView.receipt==1 && game.p.coins==20_000 && !game.checkInDue)
        game.act(.activity(.claimDay(1)))
        game.render()
        precondition(game.buttons.count==1 && game.p.coins==20_000)
        tap(.activity(.closeGift));tap(.resume)
        elapsed=1
        game.play(1)
        precondition(game.p.checkIn?.received(1)==true && game.checkInDue)
        open()
        game.act(.activity(.claimDay(1)))
        precondition(game.p.coins==0 && game.checkInView.receipt==nil)
        tap(.activity(.claimDay(2)));tap(.activity(.closeGift))
        tap(.resume);tap(.menu(.bag));tap(.category(true))
        tap(.daily(.gift(.base)));tap(.daily(.useGift(.base)))
        precondition(game.p.giftEXP==nil && game.p.level>1)
        tap(.daily(.back));tap(.resume)
        elapsed+=8*86400
        open()
        precondition(game.p.checkIn!.due(on:game.b.dailyDay!)==[7,8,9,10])
        bounds();capture(game,"Ten")
        game.act(.activity(.claimDay(6)))
        precondition(game.checkInView.receipt==nil)
        tap(.activity(.claimDay(10)));tap(.activity(.closeGift))
        precondition(game.p.walkBag.diamonds==500 && game.checkInDue)
        tap(.activity(.claimDay(7)));tap(.activity(.closeGift))
        precondition(game.p.giftJob==1)
        let raw=try CloudSave(saves).encode()
        let saved=try CloudSave.restore(raw,to:saves,revision:7)
        precondition(saved.checkIns(for:0)?.received(10)==true && saved.realHero(1)?.walkBag.diamonds==500)
        precondition(saved.realHero(0)?.coins==20_000 && saved.realHero(0)?.walkBag.diamonds==0)
        elapsed+=20*86400
        game.language = .en;game.words=game.language.resources(game.paint.root)
        game.b.p.looks.owned.insert(7)
        bounds();capture(game,"Thirty");tap(.activity(.claimDay(30)));capture(game,"Result")
        precondition(game.p.looks.owned.isSuperset(of:6...8) && game.p.walkBag.diamonds==1500 && game.checkInView.duplicates==[7])
        elapsed+=86400
        tap(.activity(.closeGift));bounds()
        precondition(!game.checkInDue && !game.checkInActive)
        precondition(game.buttons.contains{$0.action == .activity(.sync)})
        game.act(.activity(.claimDay(29)))
        precondition(game.checkInView.receipt==nil)
        print("PASS Thai midnight, two heroes, cloud restore, UI, receipt, bag, expiry and walking")
    }
    static func capture(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render()
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
