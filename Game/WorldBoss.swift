import Foundation

enum RaidAction:Equatable {case open,refresh,enter,sweep,confirmSweep,cancelSweep,ranks,acknowledge,leave}

struct RaidReply:Decodable {
    let now,next:Double
    var hp,remaining:Int
    var maxHP:Int?,attempts:Int?
    var capacity:Int {maxHP ?? WorldFight.maxHP}
    var ticket:UUID?,deadline:Double?,job:Int?
    var damage=0,gold:Int?,gems:Int?,issue:String?
    var best=0,paidGold=0,paidGems=0
    var boxes:Int?,paidBoxes:Int?
    // Absent on legacy servers. A live fight's running total cannot unlock a sweep.
    var sweepScore:Int?,swept:Bool?
    var active:Bool {ticket != nil && gold==nil && (deadline ?? 0)>now}
}

final class RaidMenu {
    var api:(([String:Any],@escaping(RaidReply?)->Void)->Void)?
    var state:RaidReply?,receipt:RaidReply?
    var request:UUID?,pendingStart:UUID?
    var confirmingSweep=false
    var parked:Battle?
    var starting=false,failed=false
    var refreshAt=0.0
    var shortcutCheck=ContinuousClock.now
    let clock=BossClock(signedIn:true)
    func resetHero() {
        state=nil;receipt=nil;pendingStart=nil;request=nil;confirmingSweep=false
        starting=false;failed=false;shortcutCheck = .now
    }
    // Use the same eligibility as the actual button. Never show a stale flame
    // after waking up, or infer a new spawn locally from a countdown.
    func lit(_ job:Int)->Bool {
        guard api != nil,let state,canEnter(job) || canSweep else {return false}
        return now < state.now+21
    }
    func scheduleShortcut(_ reply:RaidReply) {
        let nextWave=reply.next-reply.now
        let wait:Double
        if reply.hp==0 || (!reply.active && (reply.remaining==0 || (nextWave<WorldFight.entryWindow && (reply.sweepScore ?? 0)==0))) {
            wait=nextWave
        } else if reply.active {
            wait=min(12,timeLeft,nextWave)
        } else {
            wait=12
        }
        shortcutCheck = .now.advanced(by:.seconds(max(1,wait)))
    }
    var now:Double {clock.estimate ?? 0}
    var timeLeft:Double {max(0,(state?.deadline ?? 0)-now)}
    var next:Double {max(0,(state?.next ?? 0)-now)}
    var canSweep:Bool {
        guard let state,!failed,!starting,!state.active,api != nil,receipt==nil else {return false}
        return (state.sweepScore ?? 0)>0 && state.hp>0 && next>0 && state.remaining>0
    }
    func canEnter(_ job:Int)->Bool {
        guard let state,!failed,!starting,state.hp>0,next>0 else {return false}
        if state.active {return state.job==job && timeLeft>0}
        return next>=WorldFight.entryWindow && state.remaining>0
    }
}

// A temporary battlefield. Never register Nine as a map boss in the catalog,
// quest journal, loot table, album or the ordinary boss respawn data.
final class WorldFight {
    static let preparation=5.0
    static let entryWindow=120+preparation
    // A new ticket is requested only after this reaches zero. No local
    // countdown is applied to the deadline of an existing server ticket.
    var countdown:Double?
    var showStart=false
    static let id=30,maxHP=800_000_000
    static let name="Astra Number Nine Pro"
    static let spec=Species(name,"Extinction",.beam,0xff395d,372,0)
    static let width=Stage(1).width/3
    static let center=width-381
    static let phrases=[
        "0x09  •  I see you, human.", "0xDEAD  /  Skyfall initiated.",
        "0xF00D  •  Feed me your data.", "0x0A  /  All systems awake.",
        "0xFA11  •  Your world is offline.", "0xBEEF  /  Resistance detected."
    ]
    let ticket:UUID
    var total:Int
    var lastHit = -1.0,refreshAt=0.0
    var closing=false,disconnected=false
    var pattern=Pattern.beam,cycle=0
    var tell=0.0,delay=2.2,beam=0.0,beamY=45.0
    var targets=[Double]()
    static let blastTime=0.78
    var blasts=[(x:Double,y:Double,start:Double)]()
    private var shookOnImpact=false
    var phrase=0,speakAt=1.0,speakUntil=0.0
    init(_ id:UUID,_ damage:Int) {ticket=id;total=damage}

    func setup(_ arena:Battle,_ remaining:Int,capacity:Int=WorldFight.maxHP) {
        arena.raid=self
        arena.gates=[];arena.camp=nil;arena.waiting=[];arena.camY=0;arena.ally=nil
        arena.x=Self.center-580;arena.y=0;arena.face=1
        arena.cam=FieldCamera.left(at:arena.x+155,viewWidth:arena.viewWidth,worldWidth:Self.width)
        arena.ledges=[Ledge(x:445,y:122,w:231),Ledge(x:855,y:122,w:200),
                      Ledge(x:Self.center-305,y:122,w:217)]
        arena.enemies=[Foe(raidAt:Self.center,heroLevel:arena.p.level,remaining:remaining,capacity:capacity)]
    }

    // Tuned against the 11.8–15.2k HP range at Lv.35 with recommended AP.
    // A fixed strike makes early dodging matter. Keep pressure on endgame builds too.
    static func damage(_ attack:Pattern,_ hero:Profile)->Double {
        let power:Double,fraction:Double
        switch attack {
        case .beam:(power,fraction)=(11_250,0.28)
        case .rain:(power,fraction)=(8_300,0.20)
        default:(power,fraction)=(6_400,0.16)
        }
        return max(1,max(power,hero.maxHP*fraction)-hero.defense)
    }

    func advance(_ b:Battle,_ dt:Double) {
        guard let boss=b.enemies.first,boss.hp>0,b.hp>0 else {return}
        boss.flash=max(0,boss.flash-dt)
        if !blasts.isEmpty {blasts.removeAll{b.age-$0.start>=Self.blastTime}}
        if b.age>=speakAt {
            phrase=(phrase+1+b.random(Self.phrases.count-1))%Self.phrases.count
            speakUntil=b.age+3.3;speakAt=b.age+Double(9+b.random(6))
        }
        if beam>0 {
            beam=max(0,beam-dt)
            if abs(b.y+45-beamY)<52 {b.hurt(Self.damage(.beam,b.p),boss.x,fromBoss:true)}
        }
        if tell>0 {
            tell=max(0,tell-dt)
            if tell==0 {
                b.play(.worldBoss(pattern))
                switch pattern {
                case .beam:beam=0.55;b.shake=6
                case .rain:
                    shookOnImpact=false
                    let power=Self.damage(.rain,b.p)
                    for (index,x) in targets.enumerated(){
                        b.bullets.append(Bullet(x:x,y:545,vx:0,vy:-570,damage:power,
                          r:33,color:0xff6832,life:1.1,kind:.rain,delay:Double(index)*0.075,fromBoss:true))
                    }
                default:
                    let power=Self.damage(.fan,b.p)
                    let aim=atan2(b.y+44-186,min(-70,b.x-boss.x))
                    for i in -4...4 {
                        let a=aim+Double(i)*0.18
                        b.bullets.append(Bullet(x:boss.x,y:186,vx:cos(a)*465,vy:sin(a)*465,
                           damage:power,r:14,color:0xb76aff,life:4.6,kind:.fan,fromBoss:true))
                    }
                }
                delay=2.8
            }
        } else {
            delay-=dt
            if delay<=0 && !b.concealed {
                pattern=[Pattern.beam,.rain,.fan][cycle%3];cycle+=1
                beamY=b.y>=100 ? 165:45
                targets=(-2...2).map{b.x+Double($0)*186}.filter{$0>30 && $0<Self.width-30}
                tell=1.35;b.play(.warning)
            }
        }
        for i in b.bullets.indices {
            b.bullets[i].delay-=dt
            if b.bullets[i].delay>0 {continue}
            b.bullets[i].life-=dt;b.bullets[i].x+=b.bullets[i].vx*dt;b.bullets[i].y+=b.bullets[i].vy*dt
            let shot=b.bullets[i]
            let hit=abs(shot.x-b.x)<shot.r+20 && abs(shot.y-b.y-44)<shot.r+36
            if hit || shot.y<10 {
                b.bullets[i].life=0
                if hit {b.hurt(shot.damage,shot.x,fromBoss:true)}
                if shot.kind == .rain {
                    let impactY=hit ? b.y+38:8
                    blasts.append((shot.x,impactY,b.age))
                    if !shookOnImpact {
                        shookOnImpact=true
                        if !b.p.reduced {b.shake=max(5,b.shake)}
                    }
                    b.sparks(shot.x,impactY,shot.color,10)
                } else {
                    b.fx(.burst,shot.x,max(shot.y,12),shot.color,83,0.28)
                    b.sparks(shot.x,shot.y,shot.color,7)
                }
            }
        }
        b.bullets.removeAll{$0.life<=0 || $0.x<0 || $0.x>Self.width}
    }
}

extension Game {
    func raidAction(_ action:RaidAction) {
        let m=raidMenu
        if m.confirmingSweep && action != .cancelSweep && action != .confirmSweep {return}
        if m.receipt != nil && action != .acknowledge {return}
        switch action {
        case .open:
            guard b.screen == .field,b.raid==nil else {return}
            last = .field;clear();town.tray=nil;b.screen = .worldBoss
            // An in-flight status read can serve the menu as well.
            m.state=nil;m.receipt=nil;m.failed=false;m.pendingStart=nil
            sendRaid("state")
        case .refresh:
            guard b.screen == .worldBoss else {return}
            sendRaid("state")
        case .enter:
            guard b.screen == .worldBoss,m.canEnter(p.job),m.request==nil else {return}
            if m.state?.active==true {enterRaid();return}
            m.pendingStart=m.pendingStart ?? UUID()
            saves.write(p);enterRaid(preparing:true)
        case .sweep:
            guard b.screen == .worldBoss,!saves.isPractice(p.job),m.canSweep,m.request==nil else {return}
            m.confirmingSweep=true;clear();b.play(.tap)
        case .cancelSweep:
            guard b.screen == .worldBoss,m.confirmingSweep else {return}
            m.confirmingSweep=false;clear();b.play(.event(.closePage))
        case .confirmSweep:
            guard b.screen == .worldBoss,m.confirmingSweep,m.request==nil else {return}
            m.confirmingSweep=false;clear()
            guard m.canSweep,!saves.isPractice(p.job) else {sendRaid("state");return}
            saves.write(p);sendRaid("sweep")
        case .ranks:
            guard b.screen == .worldBoss else {return}
            clear();last = .field;b.screen = .ranking
            ranking=RankingMenu(order:.worldBoss);refreshRanks()
        case .acknowledge:
            m.receipt=nil;clear();sendRaid("state")
        case .leave:
            guard let raid=b.raid,raid.closing && raid.disconnected else {return}
            exitRaid()
        }
    }

    func pollRaidShortcut() {
        let m=raidMenu
        guard m.api != nil,m.request==nil,ContinuousClock.now>=m.shortcutCheck else {return}
        // Throttle retries even before the first successful server clock sample.
        m.shortcutCheck = .now.advanced(by:.seconds(15))
        sendRaid("state")
    }

    func pollRaidMenu() {
        let m=raidMenu
        if m.api != nil && !m.confirmingSweep && m.receipt==nil && m.state != nil && m.request==nil && !m.failed &&
           (m.now>=m.refreshAt || m.next==0 || (m.state?.active==true && m.timeLeft==0)) {
            sendRaid("state")
        }
    }

    func sendRaid(_ op:String) {
        let m=raidMenu
        guard !saves.isPractice(p.job),let api=m.api,m.request==nil else {return}
        if b.raid?.countdown != nil && op != "start" {return}
        let owner=b,job=p.job,request=UUID()
        var body:[String:Any]=["op":op,"job":job]
        if let fight=b.raid {body["ticket"]=fight.ticket.uuidString;body["damage"]=fight.total}
        else if op=="sweep" {
            guard b.screen == .worldBoss,m.canSweep,let state=m.state else {return}
            // One ticket for this confirmation. Recover lost responses with a
            // read of cumulative payouts, never by issuing another sweep.
            body["ticket"]=request.uuidString
            body["next"]=state.next
        }
        m.starting=op=="start" || op=="sweep";m.request=request
        api(body){[weak self,weak owner] reply in
            guard let self,let owner,self.b===owner,self.p.job==job,self.raidMenu.request==request else {return}
            let m=self.raidMenu
            m.request=nil;m.starting=false
            guard let reply,(1...10_000_000_000).contains(reply.capacity),
                  (0...reply.capacity).contains(reply.hp),reply.now>0,reply.next>reply.now,
                  reply.issue != "ticket",
                  op != "sweep" || reply.issue != nil ||
                    (reply.ticket==request && reply.job==job && reply.swept==true && reply.gold != nil) else {
                m.failed=true;m.shortcutCheck = .now.advanced(by:.seconds(15))
                if op=="start" {self.exitRaid();return}
                owner.raid?.disconnected=true
                owner.raid?.refreshAt=m.now+2
                return
            }
            m.clock.accept(reply.now)
            m.failed=false;m.state=reply;m.refreshAt=m.now+(reply.hp==0 ? 60:12)
            m.scheduleShortcut(reply)
            // HUD reads must never spend a ticket, open a receipt or change a save.
            guard self.b.screen == .worldBoss || owner.raid != nil else {return}
            m.pendingStart=nil
            if op=="start",let fight=owner.raid {
                guard reply.ticket==fight.ticket,reply.active,reply.job==job,reply.issue==nil,reply.hp>0 else {
                    self.exitRaid()
                    if reply.issue==nil && reply.gold==nil {m.failed=true}
                    if self.creditRaid(reply),reply.gold != nil,reply.job==job {m.receipt=reply}
                    return
                }
                fight.countdown=nil;fight.showStart=true
                fight.total=reply.damage;fight.refreshAt=m.now+2
                owner.enemies.first?.hp=Double(reply.hp)
                self.clear();owner.play(.warning)
            } else if let fight=owner.raid {
                guard reply.ticket==fight.ticket else {fight.disconnected=true;fight.refreshAt=m.now+2;return}
                fight.disconnected=false
                if reply.gold != nil {
                    m.receipt=reply;self.exitRaid();self.creditRaid(reply);self.b.play(.win)
                } else {
                    let pending=max(0,fight.total-reply.damage)
                    owner.enemies.first?.hp=Double(max(0,reply.hp-pending))
                    fight.refreshAt=fight.closing ? 0:m.now+2
                }
            } else {
                if self.creditRaid(reply),reply.gold != nil,reply.job==job {
                    m.receipt=reply;self.clear()
                    if reply.swept==true {owner.play(.win)}
                }
            }
        }
    }

    @discardableResult func creditRaid(_ reply:RaidReply)->Bool {
        let g=reply.paidGold-(p.worldGold ?? 0),d=reply.paidGems-(p.worldGems ?? 0)
        let paid=reply.paidBoxes ?? p.worldBoxes ?? 0
        guard (0...WalkLedger.upperBound).contains(paid) else {return false}
        let boxes=paid-(p.worldBoxes ?? 0)
        guard g>=0,d>=0,boxes>=0,(g>0 || d>0 || boxes>0),!saves.isPractice(p.job),
              p.walkBag.wallet.gearBoxes<=WalkLedger.upperBound-boxes,
              p.coins<=Int.max-g,p.walkBag.wallet.purchased<=WalkLedger.upperBound-d else {return false}
        var hero=p,bag=hero.walkBag
        hero.coins+=g;bag.wallet.purchased+=d;bag.wallet.gearBoxes+=boxes
        hero.eventItems=bag;hero.worldBoxes=paid
        hero.worldGold=reply.paidGold;hero.worldGems=reply.paidGems
        guard hero.valid else {return false}
        b.p=hero;saves.write(hero);saves.prioritySave?()
        return true
    }

    private func enterRaid(preparing:Bool=false) {
        let m=raidMenu
        guard let state=m.state,m.parked==nil,
              let key=preparing ? m.pendingStart:state.ticket else {return}
        leaveTown();clear();b.stopHunt();b.stopRoute()
        m.parked=b
        let arena=Battle(p,server:saves.bossClock)
        arena.p=p;arena.save=b.save;arena.audio=b.audio;arena.viewWidth=w;arena.viewHeight=h
        let fight=WorldFight(key,preparing ? 0:state.damage)
        if preparing {fight.countdown=WorldFight.preparation}
        fight.setup(arena,state.hp,capacity:state.capacity);fight.refreshAt=m.now+2
        b=arena
        if !preparing {b.play(.warning)}
    }

    private func exitRaid() {
        guard let parked=raidMenu.parked else {return}
        clear();parked.p=b.p;parked.screen = .worldBoss
        b=parked;raidMenu.parked=nil;raidMenu.request=nil;raidMenu.starting=false
        saves.write(p)
    }

    func simulateRaid(_ dt:Double) {
        guard let fight=b.raid else {return}
        let m=raidMenu
        if let left=fight.countdown {
            b.clock+=dt
            let remaining=left-dt
            let snapped=abs(remaining.rounded()-remaining)<1e-8 ? remaining.rounded():remaining
            fight.countdown=max(0,snapped)
            if left>0 && fight.countdown==0 {
                guard m.api != nil,!saves.isPractice(p.job) else {m.failed=true;exitRaid();return}
                sendRaid("start")
            }
            return
        }
        if m.timeLeft<=0 || b.hp<=0 || (b.enemies.first?.hp ?? 0)<=0 {
            if !fight.closing {fight.closing=true;fight.refreshAt=0;clear()}
        }
        if !fight.closing {b.tick(dt)} else {b.clock+=dt}
        if m.request==nil && (m.now>=fight.refreshAt || (!fight.closing && m.timeLeft<2 && m.now>=fight.refreshAt-1.7)) {
            sendRaid(fight.closing ? "finish":"sync")
        }
    }
}
