import Foundation
import CoreGraphics
import ImageIO

@main struct BagUseTests {
    static func main() throws {
        let key="BagUse."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults),art=URL(fileURLWithPath:"Art",isDirectory:true)
        let game=Game(art,saves)
        var hero=Profile(job:0),wallet=WalkBag()
        hero.lessons=LessonRecord(muted:true)
        hero.level=35;hero.baseXP=hero.need-1;hero.unlockedClass=0
        hero.giftEXP=6;hero.giftJob=8;hero.dailyBottles=10;hero.dailyBoxes=17
        hero.watch=EngineerWatch(day:2)
        precondition(hero.useWatch())
        wallet.delivered=[5,5,15,0,0,8];wallet.wallet.gearBoxes=2
        hero.eventItems=wallet
        precondition(hero.valid)
        saves.write(hero);game.play(0)
        let b=game.b
        func tap(_ a:Action) {
            game.render()
            guard let r=game.buttons.last(where:{$0.action==a})?.bounds else {fatalError("Missing \(a) in \(b.screen): \(game.buttons.map{$0.action})")}
            game.touch(1,CGPoint(x:r.midX,y:r.midY),true);game.touch(1,nil)
        }
        func choose(_ n:Int) {
            while game.bagQuantity != n {
                let current=game.bagQuantity
                tap(.bagCount(n==game.bagUse?.limit(b.p) ? n:current+(n>current ? 1:-1)))
                precondition(current != game.bagQuantity)
            }
        }
        func check(_ name:String) {
            game.render()
            for (i,button) in game.buttons.enumerated() {
                let r=button.bounds
                precondition(r.minX>=0 && r.maxX<=game.w && r.minY>=0 && r.maxY<=game.h)
                for other in game.buttons.dropFirst(i+1) {precondition(!r.intersects(other.bounds),"\(button) vs \(other)")}
            }
            if ProcessInfo.processInfo.environment["BAG_SHOTS"] != nil {capture(game,name)}
        }
        var cues=[Cue]()
        game.cues={cues.append($0)}
        func confirm(_ action:Action) {
            cues=[]
            tap(action);game.act(action)
            precondition(cues==[.event(.success)],"unexpected audio \(cues)")
            precondition(game.bagRun?.finished==true)
            check("BatchResult")
        }
        tap(.menu(.bag));tap(.category(true))
        for width in [1067.0,1194,1440] {
            game.w=width
            tap(.daily(.box));tap(.bagCount(11));tap(.bagCount(10))
            check("BatchGold")
            tap(.daily(.back))
            precondition(b.p.dailyBoxes==17)
        }
        game.w=1067
        tap(.daily(.bottle));precondition(game.bagQuantity==1)
        choose(3);check("BatchBottle")
        let start=b.p
        var expected=start,sum=0
        for _ in 0..<3 {sum+=expected.dailyEXP;_ = expected.drinkDailyBottle()}
        precondition(sum != start.dailyEXP*3)
        confirm(.daily(.drink))
        precondition(b.p.baseXP==expected.baseXP && b.p.level==expected.level && game.bagRun?.total==sum)
        precondition(saves.load(0)?.dailyBottles==7)
        tap(.activity(.cancel))
        tap(.daily(.box));tap(.bagCount(17));confirm(.daily(.openBox))
        precondition(b.p.dailyBoxes==nil && game.bagRun?.total==b.p.coins-start.coins)
        precondition((340000...1700000).contains(game.bagRun!.total))
        tap(.activity(.cancel))
        for kind in GiftPotion.allCases {
            tap(.daily(.gift(kind)));choose(3);confirm(.daily(.useGift(kind)))
            precondition(game.bagRun?.total==kind.amount*3 && kind.count(b.p)==kind.count(hero)-3)
            tap(.activity(.cancel))
        }
        for item in [WalkPrize.base,.job,.box,.gearBox] {
            tap(.activity(.select(item)));let amount=item == .gearBox ? 8:item == .box ? 15:3
            choose(amount);check("BatchPrompt-\(item)")
            confirm(.activity(.confirm(item)))
            let result=game.bagRun!
            precondition(b.p.walkBag.count(item)==hero.walkBag.count(item)-amount)
            if item == .box {
                precondition(result.cards.values.reduce(0,+)==15)
                precondition(b.p.book.collected+b.p.book.copies.reduce(0,+)==15)
                precondition(saves.loadOrCreate(1).book==b.p.book)
            } else if item == .gearBox {
                precondition(result.gear.count==8 && b.p.bag==Array(result.gear.reversed()))
                precondition(saves.load(0)?.bag==b.p.bag)
                check("BatchGear");tap(.bagResults(1));check("BatchPage2");tap(.bagResults(0))
            } else {
                var expected=result.before,total=0
                for _ in 0..<amount {
                    if item == .base {
                        let gain=max(1,(expected.need+25)/50)
                        total+=gain;expected.gain(gain)
                    } else {
                        let gain=max(1,(expected.mastery.need+25)/50)
                        total+=gain;expected.mastery.gain(gain)
                    }
                }
                precondition(result.total==total && b.p.baseXP==expected.baseXP && b.p.mastery.xp==expected.mastery.xp)
            }
            check("BatchWon-\(item)")
            tap(.activity(.cancel))
        }
        tap(.activity(.select(.gearBox)));tap(.bagCount(2));tap(.activity(.cancel))
        tap(.resume);tap(.menu(.more));tap(.menu(.events))
        if game.checkInView.calendar && game.checkInActive {tap(.activity(.calendar(false)))}
        game.act(.activity(.select(.gearBox)))
        game.act(.bagCount(2));game.startBagRun(.reward(.gearBox));game.render()
        precondition(game.bagRun==nil && game.bagUse==nil && b.p.walkBag.count(.gearBox)==2)
        precondition(!game.buttons.contains{if case .bagCount=$0.action {return true};return false})
        game.act(.activity(.cancel));tap(.resume);tap(.menu(.bag));tap(.category(true))
        b.p.level=99;b.p.baseXP=b.p.need-3
        tap(.daily(.bottle));tap(.bagCount(7));confirm(.daily(.drink))
        precondition(b.p.level==100 && b.p.dailyBottles==6 && game.bagRun?.total==3 && game.bagRun?.used==1)
        tap(.activity(.cancel));tap(.daily(.bottle));game.render()
        precondition(!game.buttons.contains{$0.action == .daily(.drink)})
        tap(.daily(.back))
        b.p.mastery.level=119;b.p.mastery.xp=b.p.mastery.need-25001
        tap(.daily(.gift(.job)));tap(.bagCount(2));confirm(.daily(.useGift(.job)))
        precondition(game.bagRun?.total==25001 && b.p.mastery.level==120 && b.p.giftJob==3)
        tap(.activity(.cancel))
        b.p.bag=(0..<149).map{_ in Gear(slot:0,level:1,rarity:0)}
        tap(.activity(.select(.gearBox)));game.act(.bagCount(2))
        precondition(game.bagQuantity==1)
        tap(.activity(.confirm(.gearBox)));tap(.activity(.cancel))
        precondition(b.p.bag.count==150 && b.p.walkBag.count(.gearBox)==1)
        tap(.activity(.select(.gearBox)));game.render()
        precondition(!game.buttons.contains{$0.action == .activity(.confirm(.gearBox))})
        tap(.activity(.cancel))
        b.p.dailyBoxes=300
        tap(.daily(.box));tap(.bagCount(300));tap(.daily(.openBox))
        precondition(game.bagRun?.finished==false)
        game.act(.daily(.openBox));game.act(.resume);game.suspend()
        precondition(saves.load(0)?.dailyBoxes==172)
        game.simulate(0.016);game.simulate(0.016)
        precondition(game.bagRun?.finished==true && game.bagRun?.used==300 && saves.load(0)?.dailyBoxes==nil)
        var ten=hero,roll=0
        var run=BagRun(source:.gold,requested:10,before:ten)
        run.advance(&ten,draw:{n in precondition(n==80001);roll+=1;return roll})
        precondition(roll==10 && run.total==200055 && ten.dailyBoxes==7)
        var v=hero
        var draw=BagRun(source:.reward(.box),requested:12,before:v)
        draw.advance(&v,draw:{_ in 0})
        precondition(draw.cards==[25:12] && v.book.ranks[25]==1 && v.book.copies[25]==11)
        let all=Quest.all.filter{$0.trial==nil},unopened=all.filter{$0.box != nil}.map(\.id)
        let data=try JSONSerialization.data(withJSONObject:["active":[],"finished":all.map(\.id),"kills":[:],"unopened":unopened])
        v.quests=try JSONDecoder().decode(QuestLog.self,from:data)
        precondition(v.valid)
        game.act(.activity(.cancel));b.p=v
        for box in [QuestBox.card,.gear(20)] {
            let count=b.p.journal.count(box)
            precondition(count>1)
            tap(.activity(.selectQuest(box)));tap(.bagCount(count));confirm(.activity(.openQuest(box)))
            precondition(b.p.journal.count(box)==0 && b.p.walkBag==v.walkBag)
            if case .gear(let level)=box {precondition(game.bagRun!.gear.allSatisfy{$0.level==level})}
            tap(.activity(.cancel))
        }
        print("Bag-only quantities, per-item rolls, mixed sources, saved grants, EXP caps, shared cards, long runs, sounds, and paging passed")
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
