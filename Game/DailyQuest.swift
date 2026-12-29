import Foundation

enum DailyTask:Int,CaseIterable,Codable {
    case boss,monsters,engineer
    var goal:Int {self == .monsters ? 30:1}
    var key:String {["daily.boss","daily.monsters","daily.engineer"][rawValue]}
    var bit:Int {1<<rawValue}
}

struct DailyLog:Codable,Equatable {
    static let fee=5_000,bonus=3,boxes=2
    static let gold=20_000...100_000
    let day:Int
    private(set) var accepted=0,claimed=0,boss=0,monsters=0
    var valid:Bool {
        (0...EngineerWatch.lastDay).contains(day) && (0...7).contains(accepted) && (0...7).contains(claimed)
        && claimed & accepted == claimed && (0...1).contains(boss) && (0...DailyTask.monsters.goal).contains(monsters)
        && [DailyTask.boss,.monsters].allSatisfy {task in
            (started(task) || count(task)==0) && (!done(task) || count(task)==task.goal)
        }
    }
    var completed:Int {claimed.nonzeroBitCount}
    var finished:Bool {completed==DailyTask.allCases.count}
    func started(_ task:DailyTask)->Bool {accepted & task.bit != 0}
    func done(_ task:DailyTask)->Bool {claimed & task.bit != 0}
    func count(_ task:DailyTask)->Int {
        switch task {
        case .boss:return boss
        case .monsters:return monsters
        case .engineer:return done(task) ? 1:0
        }
    }
    func ready(_ task:DailyTask,coins:Int)->Bool {
        started(task) && !done(task) && (task == .engineer ? coins>=Self.fee:count(task)==task.goal)
    }
    mutating func record(boss isBoss:Bool,on today:Int) {
        let task:DailyTask=isBoss ? .boss:.monsters
        guard today==day,started(task),!done(task),count(task)<task.goal else {return}
        if isBoss {boss=1} else {monsters+=1}
    }
    fileprivate mutating func accept(_ task:DailyTask) {accepted |= task.bit}
    fileprivate mutating func collect(_ task:DailyTask) {claimed |= task.bit}
}

enum DailyPrize:Equatable {
    case bottle,exp(Int),boxes,gold(Int),gift(GiftPotion,Int)
}
struct DailyReceipt:Equatable {
    let prize:DailyPrize,bonus:Bool
}

extension Profile {
    // View a fresh day without overwriting the save or resurrecting an earlier day.
    func dailyLog(on day:Int)->DailyLog? {
        guard day >= 0,day >= (daily?.day ?? 0) else {return nil}
        if let daily,daily.day==day {return daily}
        return DailyLog(day:day)
    }
    // One bottle grants 10% of the level at use time, independent of hunt buffs.
    var dailyEXP:Int {
        guard level<100 else {return 0}
        let amount=(need+5)/10
        return level==99 ? min(amount,need-balanceXP):amount
    }
    mutating func drinkDailyBottle()->DailyReceipt? {
        guard let stock=dailyBottles,stock>0 else {return nil}
        let amount=dailyEXP
        guard amount>0 else {return nil}
        dailyBottles=stock==1 ? nil:stock-1
        gain(amount)
        return DailyReceipt(prize:.exp(amount),bonus:false)
    }
    mutating func acceptDaily(_ task:DailyTask,on day:Int)->Bool {
        guard var log=dailyLog(on:day),!log.started(task) else {return false}
        log.accept(task)
        guard log.valid else {return false}
        daily=log
        return true
    }
    // Commit the last hand-in and its three diamonds in one character save.
    // The completion bits are the grant receipt, so revisiting the NPC is idempotent.
    mutating func collectDaily(_ task:DailyTask,on day:Int)->DailyReceipt? {
        guard var log=daily,log.day==day,log.ready(task,coins:coins) else {return nil}
        var next=self
        let prize:DailyPrize
        if task == .engineer {
            guard (dailyBoxes ?? 0)<=WalkLedger.upperBound-DailyLog.boxes else {return nil}
            next.coins-=DailyLog.fee
            next.dailyBoxes=(dailyBoxes ?? 0)+DailyLog.boxes
            prize = .boxes
        } else {
            guard (dailyBottles ?? 0)<WalkLedger.upperBound else {return nil}
            next.dailyBottles=(dailyBottles ?? 0)+1
            prize = .bottle
        }
        log.collect(task);next.daily=log
        if log.finished {
            // This is the wallet's existing general credit counter (also used
            // for admin grants). Do not fabricate a StoreKit purchase or Duo gift.
            var bag=next.walkBag
            guard bag.wallet.purchased<=WalkLedger.upperBound-DailyLog.bonus else {return nil}
            bag.wallet.purchased+=DailyLog.bonus
            next.eventItems=bag
        }
        guard next.valid else {return nil}
        self=next
        return DailyReceipt(prize:prize,bonus:log.finished)
    }
    mutating func openDailyBox(draw:(ClosedRange<Int>)->Int = {Int.random(in:$0)})->DailyReceipt? {
        guard let stock=dailyBoxes,stock>0 else {return nil}
        let amount=draw(DailyLog.gold)
        guard DailyLog.gold.contains(amount),coins<=Int.max-amount else {return nil}
        dailyBoxes=stock==1 ? nil:stock-1
        coins+=amount
        return DailyReceipt(prize:.gold(amount),bonus:false)
    }
}

extension Battle {
    var nearQA:Bool {
        guard let camp,hp>0,cleared<=0 else {return false}
        return camp.qa.isNear(Joint(x,y))
    }
    var dailyDay:Int? {EngineerWatch.day(at:now())}
}

enum DailyAction:Equatable {
    case gift(GiftPotion),useGift(GiftPotion)
    case meetQA,journal,accept(DailyTask,Int),collect(DailyTask,Int),confirm(Int),box,openBox,bottle,drink,back
}
struct DailyView {
    enum Page:Equatable {case list,payment(Int),box,bottle,gift(GiftPotion),receipt(DailyReceipt)}
    var page=Page.list
    var origin=Screen.field
}

extension Game {
    func dailyAction(_ action:DailyAction) {
        guard duel==nil else {return}
        let at=b.screen
        func show(_ page:DailyView.Page) {
            dailyView=DailyView(page:page,origin:at)
            b.screen = .daily
            if page == .list && b.dailyDay==nil {b.server?.refresh()}
        }
        switch action {
        case .meetQA:
            guard at == .field,b.nearQA else {return}
            b.stopRoute();b.camp?.speaking=nil;show(.list)
        case .journal:
            guard at == .quests,questView.page == .list else {return}
            show(.list)
        case .box,.bottle,.gift:
            guard at == .bag,consumables,workshop==nil,!detailOpen,watchPrompt==nil,
                  walking.prompt==nil,walking.questBox==nil,walking.resultGear==nil,walking.resultCard==nil else {return}
            bagQuantity=1
            if case .gift(let kind)=action {
                guard kind.count(p)>0 else {return}
                show(.gift(kind))
            } else if action == .bottle {
                guard (p.dailyBottles ?? 0)>0 else {return}
                show(.bottle)
            } else {
                guard (p.dailyBoxes ?? 0)>0 else {return}
                show(.box)
            }
        case .useGift,.drink,.openBox:
            guard at == .daily,dailyView.origin == .bag else {return}
            if bagQuantity>1 {
                switch action {
                case .useGift(let kind):startBagRun(.gift(kind))
                case .drink:startBagRun(.dailyEXP)
                case .openBox:startBagRun(.gold)
                default:break
                }
                return
            }
            let previous=p
            var next=p
            let receipt:DailyReceipt?
            switch (action,dailyView.page) {
            case (.useGift(let kind),.gift(let shown)) where kind==shown:receipt=kind.drink(&next)
            case (.drink,.bottle):receipt=next.drinkDailyBottle()
            case (.openBox,.box):receipt=next.openDailyBox()
            default:return
            }
            guard let receipt,next.valid else {return}
            b.p=next;saves.write(next);dailyView.page = .receipt(receipt)
            clear();b.itemUsed(after:previous);return
        case .back:
            guard at == .daily else {return}
            switch dailyView.page {
            case .payment:dailyView.page = .list
            case .receipt where dailyView.origin != .bag:dailyView.page = .list
            default:
                b.screen=dailyView.origin;dailyView=DailyView()
                if b.screen == .field {prepareSpells()}
            }
        case .accept(let task,let day):
            guard at == .daily,dailyView.page == .list,b.dailyDay==day,
                  b.p.acceptDaily(task,on:day) else {return}
            saves.write(p)
        case .collect(let task,let day):
            guard at == .daily,dailyView.page == .list,b.nearQA,b.dailyDay==day,
                  p.dailyLog(on:day)?.ready(task,coins:p.coins)==true else {return}
            if task == .engineer {dailyView.page = .payment(day)}
            else {completeDaily(task,day)}
        case .confirm(let day):
            guard at == .daily,dailyView.page == .payment(day),b.nearQA,b.dailyDay==day else {return}
            completeDaily(.engineer,day)
        }
        clear();b.play(.tap)
    }

    private func completeDaily(_ task:DailyTask,_ day:Int) {
        guard let receipt=b.p.collectDaily(task,on:day) else {return}
        saves.write(p)
        dailyView.page = .receipt(receipt)
        b.play(receipt.bonus ? .win:.loot)
    }
}
