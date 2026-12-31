#if DEBUG
import Foundation
import CoreGraphics
import ImageIO

@main struct AdminTests {
    static func main() {
        setbuf(stdout,nil)
        let key="AdminTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var player=Profile(job:0)
        player.level=70;player.unlockedClass=2;player.mastery.level=82;player.baseXP=21;player.mastery.xp=13;player.coins=762
        player.attributes=[30,25,10,1]
        player.worn=(0...5).map{Gear(slot:$0,level:65,rarity:0)}
        for n in 1...8 {player.mastery.learn(n,base:70)}
        player.mastery.assign(6,slot:0);player.book.collect(19,78)
        precondition(player.valid)
        saves.write(player)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0)
        func tap(_ a:Action) {
            game.render()
            guard let pt=game.buttons.first(where:{$0.action==a})?.bounds else {fatalError("Missing button \(a)")}
            game.touch(1,CGPoint(x:pt.midX,y:pt.midY),true);game.touch(1,nil)
        }
        func cmd(_ c:AdminCommand) {tap(.admin(c))}
        tap(.menu(.more));tap(.menu(.pause));cmd(.open)
        cmd(.base(-100));cmd(.job(-120));tap(.resume)
        precondition(!saves.inTrial(0) && game.p.level==70 && game.p.mastery.level==82)
        cmd(.open);cmd(.base(-100));cmd(.job(-120));cmd(.apply)
        precondition(game.p.level==1 && game.p.mastery.level==1 && game.p.valid && game.p.mastery.slots==[0,-1,-1,-1,-1])
        precondition(game.p.deferredEquipment?.count==6 && game.p.worn.isEmpty && game.p.points==0 && game.p.mastery.points==0)
        precondition(saves.inTrial(0) && !saves.inTrial(1) && saves.load(0)!.level==1)
        cmd(.open);cmd(.base(100));cmd(.job(120));snapshot(game,"Admin")
        cmd(.tab(1));snapshot(game,"DropRates")
        cmd(.modify(4,1));cmd(.modify(5,100))
        precondition(game.adminDraft!.rates[4]==2 && game.adminDraft!.rates[5]==101)
        cmd(.resetRate(5));precondition(game.adminDraft!.rates[5]==1)
        cmd(.tab(2));snapshot(game,"PotionRates")
        cmd(.allDrops);cmd(.apply)
        precondition(game.p.worn.count==6 && game.p.valid && game.p.points==495 && game.p.mastery.points==119)
        precondition(game.p.level==100 && game.p.mastery.level==120 && game.p.baseXP==0 && game.p.mastery.xp==0)
        precondition(LootKind.allCases.allSatisfy{game.b.odds($0)==10000})
        tap(.resume)
        let old=game.p.supplies.counts
        game.b.reward(Foe(2,42,250,0,0))
        game.b.reward(Foe(28,80,250,0,0))
        precondition(game.p.bag.count==4 && game.p.bag.filter{$0.royal}.count==2 && game.p.bag.filter{$0.starred}.count==2)
        precondition(game.p.book.ranks[2]==1 && game.p.book.ranks[28]==1 && game.p.looks.owned.count==1)
        precondition(game.p.supplies.counts==old.prefix(6).map{$0+2}+[0,0])
        game.b.tick(0.05);game.render()
        let trial=game.p
        tap(.menu(.more));tap(.menu(.pause));cmd(.open);cmd(.switchSave)
        precondition(!saves.inTrial(0) && game.p.level==70 && game.p.baseXP==21 && game.p.mastery.level==82 && game.p.mastery.xp==13)
        precondition(game.p.book==player.book && game.p.coins==player.coins && game.p.worn.map{$0.id}==player.worn.map{$0.id})
        precondition(game.b.odds(.monsterCard)==1 && game.b.odds(.bossCard)==1)
        cmd(.open);cmd(.switchSave)
        precondition(saves.inTrial(0) && game.p.coins==trial.coins && game.p.book==trial.book && game.b.odds(.bossCard)==10000)
        cmd(.open);cmd(.defaultDrops);cmd(.apply)
        precondition(LootKind.allCases.allSatisfy{game.b.odds($0)==$0.base})
        print("Debug menu, isolated trial, restore, all 17 drop categories, default rates and persistence passed")
        for job in 0...3 {
            var p=Profile(job:job)
            p.level=100;p.unlockedClass=3;p.mastery.level=120
            for id in 0..<12 {for _ in 0..<10 {p.mastery.learn(id,base:100)}}
            p.mastery.assign(9,slot:0)
            for lv in [1,29,30,69,70,99,100] {
                for j in 1...120 {
                    var draft=AdminDraft(p);draft.level=lv;draft.job=j
                    var copy=p;copy.setTrial(draft)
                    precondition(copy.valid && copy.level==lv && copy.mastery.level==j)
                }
            }
        }
        print("3,360 profile combinations including skill gates and negative point prevention passed")
    }
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render();game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}

#endif
