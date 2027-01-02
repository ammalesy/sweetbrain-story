import Foundation

enum Screen {case select,field,worldBoss,more,pets,patches,events,bag,shop,album,bestiary,equipmentBook,stats,atlas,pause,defeat,clear,skills,studio,quests,daily,ranking,friends,visitor}
enum CombatSound:Hashable,CaseIterable {
    case miss,impact,skill(String),boss(Int,Pattern)

    static let allCases:[CombatSound] = {
        var sounds:[CombatSound]=[.miss,.impact]
        for names in Skill.names {
            for id in names.indices where id>0 && Skill.active(id) {sounds.append(.skill(names[id]))}
        }
        for id in Skill.cardSkills {sounds.append(.skill(Skill(job:0,id:id,rank:1).name))}
        for (index,cycle) in Species.builtInCycles.enumerated() {
            for pattern in cycle {sounds.append(.boss(25+index,pattern))}
        }
        return sounds
    }()
}
enum Cue:Hashable {
    case dragonCharge,dragonFire,wagyuWater
    case jump,hit,cast,ultimate,hurt,loot,up,win,tap,warning
    case combat(CombatSound),worldBoss(Pattern),skillImpact,event(EventSound),duo(CombatSound),duoImpact

    var heavy:Bool {
        if case .combat(.skill(let name))=self {return Skill.names.contains{$0[9]==name}}
        return self == .ultimate
    }
}
enum VFX:Equatable {
    case scan,portal,spark,wave,beam,seal,burst,number,drop,echo,lightning,columns,hawk,meteor,arrow,smoke,whirl,root,star
    case monsterImpact(MonsterArt,ground:Bool=false)
}
struct Effect {
    var kind:VFX, x:Double, y:Double, color:Int, size:Double, life:Double
    var age=0.0, vx=0.0, vy=0.0, angle=0.0, text=""
    var t:Double { max(0,age/life) }
    func sample(_ elapsed:Double)->Effect? {
        var e=self
        e.age+=elapsed
        guard e.age>=0,e.age<life else {return nil}
        e.x+=vx*e.age;e.y+=vy*e.age
        return e
    }
    static func sparks(_ x:Double,_ y:Double,_ color:Int,_ count:Int,_ reduced:Bool,_ clock:Double,
                       _ emit:(Effect)->Void) {
        for n in 0..<(reduced ? count/3:count) {
            let angle=Double(n)*2.4+clock,v=Double(100+n*73%460)
            emit(Effect(kind:.spark,x:x,y:y,color:n%3==1 ? 0xfff5c6:color,size:Double(8+n%7*4),
                        life:0.19+Double(n%6)*0.047,vx:cos(angle)*v,vy:sin(angle)*v,angle:angle))
        }
    }
    static func impact(_ x:Double,_ y:Double,_ hue:Int,_ critical:Bool,_ amount:Int,_ dx:Double,_ vx:Double,
                       _ emit:(Effect)->Void) {
        emit(Effect(kind:.burst,x:x,y:y,color:hue,size:critical ? 157:101,life:0.23))
        emit(Effect(kind:.number,x:x+dx,y:y+42,color:critical ? 0xffcf54:0xffffff,size:critical ? 39:29,
                    life:0.71,vx:vx,vy:93,text:String(amount)+(critical ? "!":"")))
    }
    static func passive(_ job:Int,_ id:Int,_ px:Double,_ py:Double,_ d:Double,_ emit:(Effect)->Void) {
        func fx(_ kind:VFX,_ x:Double,_ y:Double,_ color:Int,_ size:Double,_ life:Double,
                _ vx:Double=0,_ vy:Double=0,_ angle:Double=0,delay:Double=0) {
            emit(Effect(kind:kind,x:x,y:y,color:color,size:size,life:life,age:-delay,vx:vx,vy:vy,angle:angle))
        }
        switch (job,id) {
        case (0,28):
            for n in -1...1 {fx(.star,px+Double(n*24),py,0xff7325,69,0.36,Double(n*84),240,1.57)}
        case (0,_):fx(.columns,px,py-39,0xffdc66,255,0.4)
        case (1,28):fx(.meteor,px+48,py+129,0x95f5ff,96,0.24,-200,-538,-1.93)
        case (1,_):
            for n in [-1.0,1] {fx(.burst,px+n*57,py,n<0 ? 0xfe73ff:0x72bcff,211,0.46)}
        case (2,28):fx(.arrow,px-90*d,py,0x9dffd6,142,0.28,720*d,0,d<0 ? .pi:0)
        case (2,_):
            for n in -2...2 {fx(.arrow,px+Double(n*21),py+150,0x8bcfff,97,0.29,0,-635,-1.57,delay:Double(n+2)*0.028)}
        case (3,28):
            for n in [-1.0,1] {fx(.wave,px,py,0xcf87ff,148,0.24,0,0,n)}
        default:fx(.lightning,px,py,0xff548a,299,0.32)
        }
    }
    static func onHit(_ id:Int,_ x:Double,_ y:Double,_ feet:Double,_ hue:Int)->Effect? {
        switch id {
        case 12:return Effect(kind:.columns,x:x,y:y,color:hue,size:196,life:0.33)
        case 14:return Effect(kind:.beam,x:x,y:y,color:hue,size:215,life:0.24,angle:-1.16)
        case 13:return Effect(kind:.star,x:x,y:y+55,color:hue,size:101,life:0.23,vy:-266)
        case 15:return Effect(kind:.lightning,x:x,y:y,color:hue,size:257,life:0.22)
        case 7:return Effect(kind:.root,x:x,y:feet+16,color:hue,size:155,life:0.5)
        default:return nil
        }
    }
}

extension Effect {
    // Build cosmetic events once at cast time. Use the same target as an
    // untargeted cast in Battle and never call Battle.cast for another player.
    static func castEffects(_ model:Profile,_ skill:Skill,_ style:AttackStyle,_ feet:Joint,_ dir:Double,
                            target destination:Joint?=nil,aim:Double=0)->[Effect] {
        var result=[Effect]()
        let center=feet+Joint(0,50),target=destination ?? center+Joint(dir*min(model.hero.reach,275),0)
        let color=model.hero.hue,contact=skill.contactTime()
        func emit(_ kind:VFX,_ at:Joint,_ tint:Int,_ size:Double,_ life:Double,
                  _ delay:Double=0,_ angle:Double=0,_ velocity:Joint = .zero) {
            result.append(Effect(kind:kind,x:at.x,y:at.y,color:tint,size:size,life:life,age: -delay,
                                 vx:velocity.x,vy:velocity.y,angle:angle))
        }
        if skill.id==Skill.teleport {emit(.portal,feet+Joint(0,51),skill.color,162,0.44,0,dir)}
        else if skill.id==Skill.seeker {
            emit(.seal,feet+Joint(0,54),skill.color,145,0.4)
            emit(.scan,feet+Joint(0,54),skill.color,0,0.48,0,dir)
        } else if skill.buff {emit(.smoke,center,0x928eff,169,0.38)}
        else {
            let id=skill.strikeID
            if skill.id != 0 {emit(.seal,center,color,182,0.51)}
            switch id {
            case 0:emit(.wave,center+Joint(dir*64,0),color,169,0.22,contact,dir,Joint(dir*232,0))
            case 1:emit(.columns,target,0xffd045,260,0.52)
            case 4:emit(.whirl,target,color,338,0.95)
            case 9:
                for n in 0...1 {
                    emit(.wave,target,n==0 ? 0x958bff:0xff568c,140,0.19,
                         skill.contactTime(n),n==0 ? 1:-1)
                }
            default:
                if skill.job==1 || skill.job==2 {
                    let launch=HeroMotion(attack:AttackStyle.contact,style:style,aim:aim)
                    let shot=ShotArt(model,launch,feet,dir,id,target)
                    for n in 0..<shot.count {
                        var fx=shot.projectile(n)
                        fx.age-=contact;result.append(fx)
                    }
                    if id==7 {emit(.root,target,color,389,0.6,contact+shot.flight)}
                    if id==3 {
                        emit(.burst,target,0x88dfff,295,0.36,contact+shot.flight)
                        for n in 0..<6 {
                            let ray=Joint(285,0).rotated(Double(n)*Double.pi/3)
                            emit(.star,target,0xfdb5ff,55,0.36,contact+shot.flight,ray.angle,ray)
                        }
                    }
                }
            }
        }
        return result
    }
}

// The shared projectile geometry has no combat or network side effects.
struct ShotArt {
    let origin,target:Joint
    let job,id,color:Int
    let dir,angle:Double
    var count:Int {id==6 ? 3:1}
    static func flight(_ id:Int)->Double {id==3 ? 0.19:id==6 ? 0.15:0.115}
    var flight:Double {Self.flight(id)}
    init(_ model:Profile,_ motion:HeroMotion,_ feet:Joint,_ dir:Double,_ id:Int,_ target:Joint) {
        let weapon=model.worn.first{$0.slot==0}
        let pose=HeroPose(job:model.job,motion:motion,tier:weapon?.set ?? 0,royal:weapon?.royal==true)
        let muzzle=weapon != nil ? pose.weaponTip:pose.palm
        let scale=HeroPose.height/100
        self.origin=feet+Joint(dir*muzzle.x*scale,muzzle.y*scale)
        self.target=target;self.dir=dir;self.id=id
        job=model.job;color=model.hero.hue;angle=pose.weaponAngle
    }
    func projectile(_ n:Int)->Effect {
        let size=id==3 ? 153.0:id==6 ? 162:job==1 ? 70:100
        let offset=id==6 ? Double(n-1)*25:0
        var delta=target+Joint(0,offset)-origin
        if delta.x*dir<14 {
            let through=Joint(34,0).rotated(angle)
            delta=Joint(dir*through.x,through.y+offset)
        }
        if id == -1 {delta=Joint(delta.x*dir>0 ? delta.x:34*dir,0)}
        return Effect(kind:job==1 ? .star:.arrow,x:origin.x,y:origin.y,color:color,size:size,life:flight,
                      age: -Double(n)*0.08,vx:delta.x/flight,vy:delta.y/flight,angle:delta.angle)
    }
}
struct Bullet {
    var x,y,vx,vy,damage,r:Double
    var color:Int
    var life=3.1
    var kind:Pattern
    var delay=0.0
    var sourceLevel:Int?=nil,spell=false,fromBoss=false,sourceAccuracy:Int?=nil
    // Keep the appearance at release even if the caster dies or respawns.
    var motif:MonsterArt?=nil,began=0.0
}
final class Foe {
    let species:Int,base:Double,range:Double,mapID:Int,nativeLevel:Int
    private(set) var level:Int,full:Double
    private(set) var habitat:HabitatStats?
    private var paceScale:Double
    var gearLevel:Int {boss ? Gear.bossLevel(species):level}
    // A stride spans one complete pair of steps in standing heights.
    static let strides:[Int:Double]=[
        0:0.56,2:0.69,3:0.56,4:0.52,7:0.55,9:0.76,10:0.32,11:0.57,12:0.64,
        13:0.60,14:0.52,15:0.45,16:0.77,17:0.46,18:0.60,21:0.55,22:0.64,25:0.62,27:0.52,Species.axiom:0.42
    ]
    var revealed=false
    var home:Double
    var flight:BossFlight?
    var fleeWait=0.0
    var recoveryClock:Double?
    var recovering:Bool {recoveryClock != nil}
    var spawnID = -1
    var gait=Gait(),patrolTime=0.0,idleWeight=1.0
    var info:Species {species == WorldFight.id ? WorldFight.spec : Species.all[species]}
    var boss:Bool { species>=25 }
    var fury:Bool {boss && hp<=full*0.5}
    var attackRate:Double {boss ? (fury ? 2:1):0.85/3}
    var projectileScale:Double {boss ? 1:0.80}
    var shotSpeed:Double {
        let speed=(boss ? 385.0:286)+Double(level)*0.94+(fury ? 68:0)
        return speed*projectileScale
    }
    var escaping:Bool {boss && hp>0 && hp<=full*0.10}
    private(set) var reference:ClassicEnemy
    static func maxHealth(species:Int,level:Int)->Int {
        LiveRules.current.scaled(MonsterIndex.current?.row(species,(level+1)/2)?.hp ?? Experience.health(level,boss:species>=25),species,"hp")
    }
    var hp,x,y:Double
    var face = -1.0, timer=1.0, cast=0.0, charge=0.0, target=0.0, aimY=0.0
    var stun=0.0, flash=0.0, strike=0.0, moveAge=0.0, takeoff=0.0, origin=0.0, duration=0.0
    var seq=0, pattern:Pattern, active=false
    init(_ species:Int,_ level:Int,_ x:Double,_ base:Double,_ range:Double,map:Int?=nil) {
        self.species=species;home=x;self.x=x;self.base=base;self.range=range
        mapID=map ?? (level+1)/2
        nativeLevel=level
        let row=MonsterIndex.current?.row(species,mapID)
        paceScale=Double(LiveRules.current.rate(species,"speed"))/100
        habitat=row
        self.level=row?.level ?? level
        y=base+(Species.all[species].air ? 37:0)
        pattern=Species.all[species].style
        reference=LiveRules.current.enemy(row?.reference ?? ClassicEnemy.lookup(level,boss:species>=25),species)
        full=Double(reference.hp)
        hp=full; timer=0.45+Double(species%4)*0.15
    }
    init(raidAt px:Double,heroLevel:Int,remaining:Int,capacity:Int=WorldFight.maxHP) {
        species=WorldFight.id;home=px;x=px;y=0;base=0;range=0;mapID=0
        nativeLevel=heroLevel;level=heroLevel;paceScale=0;pattern = .beam
        reference=ClassicEnemy("nine",heroLevel,capacity,0,0,0,0,0,0,nil,999,0)
        full=Double(reference.hp);hp=Double(remaining);revealed=true
    }
    var mid:Double {y+info.size*0.44}
    func touchesHero(_ x:Double,_ y:Double)->Bool {
        abs(self.x-x)<15+info.size*0.26 && abs(mid-y-45)<37+info.size*0.30
    }
    // Match the rendered rig's moving feet and crown, including flight.
    // Normal monsters retain point targeting and their original platform gate.
    var bodyRadius:Double {boss ? max(70,info.size*0.34):0}
    func contactY(_ height:Double)->Double {boss ? height.clamped(y,y+info.size):mid}
    func overlaps(_ low:Double,_ high:Double)->Bool {
        boss ? y<=high && y+info.size>=low:mid>=low && mid<=high
    }
    var damage:Double {Double(reference.physical)}
    var spell:Bool {reference.magic>0}
    var projectile:Double {spell ? Double(reference.magic):damage}
    func refreshStats() {
        guard species != WorldFight.id else {return}
        let row=MonsterIndex.current?.row(species,mapID)
        paceScale=Double(LiveRules.current.rate(species,"speed"))/100
        habitat=row
        level=row?.level ?? nativeLevel
        reference=LiveRules.current.enemy(row?.reference ?? ClassicEnemy.lookup(nativeLevel,boss:boss),species)
        let next=Double(reference.hp)
        if full != next {hp=max(0,min(1,hp/full))*next;full=next}
    }
    var pace:Double {
        let raw=habitat?.speed ?? reference.speed.map{120*Double(100+$0)/100} ?? info.pace
        return raw*paceScale
    }
    var bounds:ClosedRange<Double> { (home-range)...(home+range) }
}
struct ImpactRoll {
    let amount:Int,critical:Bool
}
struct Strike {
    let id:Int, x:Double, y:Double, direction:Double
    var delay:Double, factor:Double
    let phase:Int
    var launch=false
    var targets:[Foe]?=nil
    var plan:[ObjectIdentifier:[ImpactRoll]]?=nil
    var lane:BasicLane?=nil
}

// A cast is timed independently from hit resolution. Buffs follow the
// player, attack effects stay in world space even when the player dashes.
struct Invocation {
    let skill:Skill,origin:Joint,target:Joint,dir:Double
    var age=0.0
    var field:MasterField?=nil
    var beams:[Foe]=[]
    var companion=false
    var beamTarget:Joint?
    var duration:Double {
        if skill.meteor {return 1.48}
        if skill.wormhole {return 1.31}
        return skill.id==6 ? 1.02:skill.id==10 ? 1.38:skill.buff ? 1.1:skill.id==9 ? 0.94:0.78
    }
}

enum Dash {
    static let speed=980.0, duration=0.17, cooldown=1.8, protection=0.29
    // Immunity continues briefly after movement ends.
    static func protected(_ remaining:Double)->Bool {remaining>cooldown-protection}
}

final class Battle {
    var raid:WorldFight?
    var movementLimit:Double {raid == nil ? worldWidth-38:WorldFight.center-112}
    var p:Profile
    var warpAllowed:()->Bool = {false}
    let server:BossClock?
    let now:()->TimeInterval
    var inSecret:Bool {raid==nil && p.secretVisit != nil}
    var stage:Stage
    var camp:CityCamp?
    var invocations=[Invocation]()
    var defeats=[DefeatMotion]()
    var ledges:[Ledge]=[], enemies:[Foe]=[], bullets:[Bullet]=[], effects:[Effect]=[], queue:[Strike]=[]
    var lessonPaused=false
    // A menu replaces the controls, not the world. A system interruption
    // opens the same settings page but waits for an explicit resume.
    private var interrupted=false
    var screen:Screen = .field {
        didSet {if screen != .pause {interrupted=false}}
    }
    func pauseForInterruption() {screen = .pause;interrupted=true}
    var runsWorld:Bool {
        switch screen {
        case .select,.defeat,.clear:return false
        default:return !interrupted && !lessonPaused
        }
    }
    // Only the simulation may issue field commands through a menu.
    private var stepping=false
    var fieldActionsAllowed:Bool {screen == .field || stepping}
    var camY=0.0,gates=[Gate]()
    var viewHeight=GameViewport.menuHeight
    var x=195.0,y=0.0,vx=0.0,vy=0.0,face=1.0,cam=0.0,viewWidth=1230.0
    private var nextBlink=0.0,eyesUntil=0.0
    var heroOpacity:Double {
        if concealed {return Skill.vanishOpacity}
        if camp != nil {return 1}
        let base=p.veiled ? 0.46:1
        guard blink>0 else {return base}
        return base*(p.reduced ? 0.72:0.68+0.32*cos(blink*8 * .pi))
    }
    var hp=0.0,mp=0.0,clock=0.0,age=0.0,freeze=0.0,shake=0.0,blink=0.0,inv=0.0
    var gait=Gait(),airBlend=0.0,dashBlend=0.0
    // Sample only when accepting input. Loot, crits and animation use independent streams.
    private var motionSeed:UInt64
    private var nextKnife=AttackStyle.nearCut
    private var strikeStyle=AttackStyle.slash
    private var previousStep:AttackStep?
    private var aim=0.0
    var campAction:Int?
    var swingDuration=0.30, swingID = -1
    var swingProgress:Double { (1-swing/swingDuration).clamped(0,1) }
    var shield=0.0,oathShield=0.0,contactGrace=0.0,flinch=0.0
    // Each skill expires independently. Casting a shorter shield cannot end the other one.
    var shieldTime:Double {max(shield,oathShield)}
    var elixirCheckpoint=0.0
    var drinkWait=[0.0,0.0]
    var hunter=Hunter()
    var route:QuestRoute?
    var focusedHandIn:Int?
    var traveler=Traveler(Stage(1),at:.zero)
    var lastTravelerSpot=[Int:Joint]()
    var cardDrops=CardDrops()
    var attack=0.0,swing=0.0,burst=0.0,dash=0.0,dodge=0.0
    var cooldowns=Array(repeating:0.0,count:12),buffs=Array(repeating:0.0,count:12)
    var contacts=0,chain=0,combo=0,window=0.0
    var waiting=[Respawn](),regularKills=0,bossSlain=false,jobExp=0
    private var platformMotion=PlatformMotion()
    var canDescend:Bool {fieldActionsAllowed && grounded && y>0 && hp>0 && cleared<=0}
    var grounded:Bool {get {platformMotion.grounded} set {platformMotion.grounded=newValue}}
    var grace:Double {get {platformMotion.grace} set {platformMotion.grace=newValue}}
    var buffer:Double {get {platformMotion.buffer} set {platformMotion.buffer=newValue}}
    var left=false,right=false,held=false
    var foundLook:Int?
    var pickups=[GearPickup]()
    var ally:Companion?
    var partyChanged:((Companion,Foe?)->Void)?
    var deathLoss=0
    var killed=0, gold=0, exp=0, found:[Gear]=[],cleared=0.0
    var message="",messageTime=0.0,skillName="",banner=0.0
    var seed:UInt64
    var save:((Profile)->Void)?
    enum MenuFeedback {case automatic,tap,item}
    var pendingFeedback:MenuFeedback?
    var promotion:Promotion?
    var audio:((Cue)->Void)?
    init(_ profile:Profile,seed:UInt64 = .random(in:1...UInt64.max),
         now:(()->TimeInterval)?=nil,server:BossClock?=nil) {
        self.server=server
        self.now=now ?? {server?.estimate ?? 0}
        motionSeed=seed ^ 0x875eb412990cdea3
        p=profile;self.seed=seed;stage=Stage(profile.stage)
        load(profile.stage,visit:profile.campVisit,secret:profile.secretVisit)
    }
    func random(_ n:Int)->Int {
        seed ^= seed<<13;seed ^= seed>>7;seed ^= seed<<17
        return Int(seed%UInt64(n))
    }
    func load(_ number:Int,visit:CampVisit?=nil,secret:SecretVisit?=nil) {
        guard (1...50).contains(number) else {return}
        if stage.boss != nil,let boss=enemies.first(where:{$0.boss}) {rememberBoss(boss)}
        stopRoute()
        campAction=nil
        ally?.enter()
        gait=Gait();airBlend=0;dashBlend=0;previousStep=nil
        let first=visit.flatMap{(1...50).contains($0.origin) ? $0.firstMap(saved:number):nil}
        stage=Stage(first ?? number);p.enterMap(stage.id,town:first != nil)
        p.campVisit=first==nil ? nil:visit
        camp=p.campVisit.map{CityCamp(stage,$0)}
        p.secretVisit=p.hasSecretPass && camp==nil && stage.boss != nil && secret?.map==stage.id ? secret:nil
        if inSecret || p.knowsSecret(stage.id) {p.discoverSecret(stage.id)}
        ledges=inSecret ? []:camp?.ledges ?? stage.platforms
        if stage.street != nil,camp==nil,!inSecret,!p.piles.isEmpty {
            // Keep equipment left on the former floating platforms collectible.
            p.piles=p.piles.map { pile in
                let x=pile.x>stage.width ? stage.width-45:pile.x
                let floor=ledges.filter{$0.supports(x) && $0.y<=pile.y}.map(\.y).max() ?? 0
                return GearPile(x:x,y:floor,items:pile.items)
            }
        }
        gates=inSecret ? [Gate(to:stage.id,foot:Joint(380,0),passage:.exit)]:camp?.gates ?? stage.gates(on:ledges)
        camY=stage.boss==Species.axiom && !inSecret && camp==nil ? 28:0
        x=195;y=0;vx=0;vy=0;cam=0;face=1;inv=1;hp=p.maxHP;mp=p.maxMP
        platformMotion=PlatformMotion();dash=0;dodge=0;window=0;freeze=0;blink=0
        nextBlink=Double.random(in:1.6...4.2);eyesUntil=0
        chain=0;combo=0;shake=0;burst=0;swing=0;attack=0;banner=0
        shield=0;oathShield=0;contactGrace=0;flinch=0;stopHunt()
        waiting=[];regularKills=0;bossSlain=false;jobExp=0;contacts=0
        buffs=Array(repeating:0.0,count:12)
        promotion=nil;deathLoss=0;killed=0;exp=0;gold=0;found=[];pickups=[];foundLook=nil;cleared=0;age=0;messageTime=0
        defeats.removeAll(keepingCapacity:true);bullets=[];enemies=[];effects=[];invocations=[];queue=[];release();screen = .field
        if let city=camp {
            arrive(from:city.visit.origin)
        } else {
            spawnMonsters()
            if stage.boss != nil {enterBossField()}
            if inSecret {arrive(from:stage.id)}
            else {
                placeTraveler()
            }
        }
        save?(p)
    }
    func release(){left=false;right=false;held=false;buffer=0}
    func toast(_ text:String) { message=text;messageTime=1.7 }
    func play(_ cue:Cue) {
        if cue == .tap,let feedback=pendingFeedback {
            if feedback == .automatic {pendingFeedback = .tap}
            return
        }
        if p.levels.effects.gain>0 {audio?(cue)}
    }
    func fx(_ kind:VFX,_ px:Double,_ py:Double,_ color:Int,_ size:Double,_ life:Double,
            _ dx:Double=0,_ dy:Double=0,_ angle:Double=0,_ name:String="",delay:Double=0) {
        effects.append(Effect(kind:kind,x:px,y:py,color:color,size:size,life:life,age:-delay,vx:dx,vy:dy,angle:angle,text:name))
    }
    func sparks(_ px:Double,_ py:Double,_ color:Int,_ count:Int) {
        Effect.sparks(px,py,color,count,p.reduced,clock){effects.append($0)}
    }
    func descend(guided:Bool=false) {
        if !guided {stopRoute()}
        guard canDescend,ledges.contains(where:{$0.y==y && $0.supports(x)}) else {return}
        if !guided {manualMovement()}
        // Ignore only the platform underfoot. Gravity and the usual collision
        // check find the first surface directly below, even at an overhang.
        platformMotion.drop(from:y,vy:&vy)
        dash=0;vx=0
        fx(.smoke,x,y+4,0xc1edff,68,0.17)
    }
    func cancelDescent() {platformMotion.descentFrom=nil}
    func jump() { if fieldActionsAllowed {platformMotion.jump()} }
    func evade() {
        stopRoute()
        guard dodge<=0 else{return}
        cancelDescent();dodge=Dash.cooldown;inv=max(inv,Dash.protection);dash=Dash.duration;vy=max(0,vy);play(.jump)
    }
    func move(_ dt:Double) {
        let startX=x
        if platformMotion.descentFrom != nil {
            vx=0
        } else {
            let axis=route?.axis ?? (autoWalk ? hunter.axis:(right ? 1.0:0)-(left ? 1.0:0))
            if axis != 0 && dash<=0 && swing<=0 {face=axis>0 ? 1:-1}
            let desired=axis*p.walkSpeed*(buffs[7]>0 ? [1.0,1,1.25,1.30][p.job]:1)
            if flinch<=0 {vx+=(desired-vx).clamped(-dt*3050,dt*3050)}
            if dash>0 {
                vx=face*Dash.speed
                if Int(age*120)%3==0 {fx(.echo,x,y,p.hero.hue,105,0.18,0,0,face)}
            }
            x=(x+vx*dt).clamped(38,movementLimit)
        }
        let old=y
        let step=route?.landing ?? (autoWalk ? hunter.landing:nil)
        platformMotion.continueClimb(step,y:y,vy:vy)
        let motion=platformMotion.step(dt,x:x,y:&y,vy:&vy,ledges:ledges,skip:hunter.dropFrom)
        if motion.jumped {play(.jump);fx(.smoke,x,old+4,0xf7fffc,108,0.25)}
        if motion.landedHard {fx(.smoke,x,y+5,0xffefce,125,0.22)}
        let distance=grounded && dash<=0 ? (x-startX)*face:0
        gait.advanceHero(distance,dt)
        airBlend=(airBlend+(grounded ? -1:1)*dt*12).clamped(0,1)
        dashBlend=(dashBlend+(dash>0 ? 1:-1)*dt*14).clamped(0,1)
        let target=FieldCamera.left(at:x+(raid == nil ? 0:155),velocity:vx,viewWidth:viewWidth,worldWidth:worldWidth)
        cam=FieldCamera.follow(cam,target,dt)
        // Reserve space below the minimap for the tall AXIOM helmet.
        let tall=raid==nil && stage.boss==Species.axiom && !inSecret && camp==nil
        let vertical=(y-71+vy*0.065).clamped(tall ? 28:0,Stage.ceiling-150)
        camY+=(vertical-camY)*(1-expDecay(10*dt))
        camY=camY.clamped(max(0,y-174),y+28)
    }
    func closer(_ a:Foe,_ b:Foe)->Bool {
        let ax=a.x-x,ay=a.contactY(y+50)-y-50,bx=b.x-x,by=b.contactY(y+50)-y-50
        return ax*ax+ay*ay<bx*bx+by*by
    }
    func nearest(_ reach:Double,visibleOnMap:Bool=false)->Foe? {
        enemies.lazy.filter{$0.hp>0 && abs($0.x-self.x)<reach && (!visibleOnMap || !$0.boss || $0.revealed)}
            .min(by:closer)
    }
    // Slot bindings live in Mastery. Cooldowns belong to skills, so swapping
    // positions never refreshes a spell or consumes a passive.
    func use(_ key:Int) {activate(key+1)}
    func cast(_ code:Int) {
        if code==Skill.seeker {
            guard fieldActionsAllowed,hp>0,p.seekerRank>0,remaining(code)<=0 else {return}
            let skill=p.skill(code)
            if camp != nil {campAction=code}
            p.cardBook?.seekerWait=skill.cooldown
            fx(.seal,x,y+54,skill.color,145,0.4)
            fx(.scan,x,y+54,skill.color,viewWidth,0.48,0,0,face)
            skillName="Seeker  Lv. \(skill.rank)";banner=0.6
            play(.combat(.skill(skill.name)));save?(p)
            return
        }
        if code==Skill.teleport {teleport();return}
        guard fieldActionsAllowed,(0..<12).contains(code),code/3<=p.classIndex,p.mastery.ranks[code]>0,
              Skill.active(code),cooldowns[code]<=0 else {return}
        let skill=p.skill(code),j=p.job,basic=code==0
        if !skill.buff && swing>0 && swingProgress<=0.73 {return}
        if basic && attack>0.000001 {return}
        guard mp>=Double(skill.mp) else {toast("MP ไม่พอ");return}
        if !basic {
            mp-=Double(skill.mp);cooldowns[code]=skill.cooldown
            skillName=skill.name;banner=0.78
            play(.combat(.skill(skill.name)))
            if skill.buff {
                if camp != nil {campAction=code}
                buff(skill);return
            }
        } else {chain=window>0 ? (chain+1)%3:0}
        // Break Vanish on the accepted swing, even if it hits nothing.
        // Rift Ryujin has its own timer and survives attacks and damage.
        if concealed {buffs[2]=0}
        let range=p.hero.reach
        let basicLane=basic ? lane(face):nil
        let foe=enemies.filter { f in
            if let lane=basicLane {return lane.contains(f)}
            return abs(f.x-x)<range+(f.boss ? f.bodyRadius:30) && abs(f.contactY(y+50)-y-50)<(j==1 || j==2 ? 330:110)
        }.min(by:closer)
        let previousFace=face
        if !basic && code != 6 && code != 9,let f=foe {face=f.x>=x ? 1:-1}
        let tx=foe?.x ?? x+face*min(range,275),ty=basic ? y+50:(foe?.contactY(y+50) ?? y+50)
        let id=skill.strikeID
        // A chained skill can begin before both feet have returned.
        previousStep=swing>0 && previousFace==face ? AttackStep(strikeStyle,heroMotion):nil
        switch j {
        case 2:
            strikeStyle = .shoot
            aim=skill.bowAim(tx-x,ty-y-50)
        case 3:
            strikeStyle=nextKnife
            if id != 9 {nextKnife=nextKnife.otherHand}
        default:
            if basic {
                motionSeed=motionSeed &* 6364136223846793005 &+ 1442695040888963407
                strikeStyle=motionSeed>>63 == 0 ? .slash:.thrust
            } else {strikeStyle=id==3 ? .thrust:.slash}
        }
        swingID=id
        swingDuration=skill.swingTime
        swing=swingDuration
        if camp != nil {campAction=CampAction.encode(code,strikeStyle)}
        attack=basic ? p.hero.delay:max(attack,0.20)
        let color=p.hero.hue, contact=swingDuration*AttackStyle.contact
        if !basic {
            if code==6 {
                masterCast(skill,contact)
                return
            }
            if code==9 {supremeCast(skill,contact);return}
            if skill.spell != nil {
                invocations.append(Invocation(skill:skill,origin:Joint(x,y+54),target:Joint(tx,ty),dir:face))
            } else {fx(.seal,x,y+50,color,182,0.51)}
            sparks(x,y+48,color,16)
        }
        let factor=skill.multiplier
        func book(_ count:Int=1,_ interval:Double=0,_ launch:Bool=false) {
            for n in 0..<count {
                let time=skill.contactTime(n)+interval*Double(n)
                queue.append(Strike(id:id,x:tx,y:ty,direction:face,delay:time,
                    factor:factor/Double(count),phase:n,launch:launch,lane:basicLane))
            }
        }
        switch id {
        case 4:fx(.whirl,tx,ty,color,338,0.95);book(4,0.18)
        case 9:book(2)
        case 1:fx(.columns,tx,ty,0xffd045,260,0.52);book()
        default:book(1,0,skill.projectile)
        }
    }
    var heroMotion:HeroMotion {
        var motion=HeroMotion(gait:gait,airborne:airBlend,dash:dashBlend,previousStep:previousStep,
                              heavy:swingID==0 || swingID==9 || chain==2,style:strikeStyle,aim:aim,
                              idleTime:p.reduced ? 0:age,hurt:blink>0.65 ? (blink-0.65)/0.35:0,
                              blinkEyes:age<eyesUntil && swing<=0 && grounded)
        if swing>0 {motion.strike(swingID,swingProgress,strikeStyle,aim,chain==2)}
        return motion
    }
    private func launch(_ s:Strike) {
        let shot=ShotArt(p,heroMotion,Joint(x,y),s.direction,s.id,Joint(s.x,s.y))
        for n in 0..<shot.count {
            let effect=shot.projectile(n)
            effects.append(effect)
            if s.id==14 {fx(.beam,shot.origin.x,shot.origin.y,p.hero.hue,230,0.21,0,0,effect.angle)}
            if s.id==7 {fx(.root,s.x,s.y,p.hero.hue,389,0.6,delay:shot.flight)}
            queue.append(Strike(id:s.id,x:s.x,y:s.y,direction:s.direction,delay:shot.flight-effect.age,
                                factor:s.factor/Double(shot.count),phase:n,lane:s.lane))
        }
    }
    func resolve(_ s:Strike) {
        if s.launch {launch(s);return}
        let melee=p.job==0 || p.job==3
        let hue=p.hero.hue,auto=s.id>=20
        let cx=melee ? x:s.x,cy=melee ? y+50:s.y
        if s.id==0 {fx(.wave,cx+s.direction*64,cy,hue,169,0.22,s.direction*232,0,s.direction)}
        if s.id==3 {
            fx(.burst,s.x,s.y,0x88dfff,295,0.36)
            for n in 0..<6 {
                let ray=Joint(285,0).rotated(Double(n)*Double.pi/3)
                fx(.star,s.x,s.y,0xfdb5ff,55,0.36,ray.x,ray.y,ray.angle)
            }
        }
        if s.id==9 {fx(.wave,s.x,s.y,s.phase==0 ? 0x958bff:0xff568c,140,0.19,0,0,s.phase==0 ? 1:-1)}
        if auto {autoSpell(s)}
        let radius:Double=p.job==1 ? (s.id<0 ? 98:s.id==13 ? 233:164):(s.id<0 ? 39:68)
        let master=s.targets != nil
        if master && s.id==2 && s.phase==2 && p.job==0 {
            shield=Skill.tempestProtection
        }
        let candidates=s.targets?.filter{$0.hp>0} ?? enemies.filter { f in
            let dx=f.x-cx,dy=f.contactY(cy)-cy,pad=f.boss ? f.bodyRadius:28.0
            if f.hp<=0 {return false}
            if s.id == -1 {
                guard (s.lane ?? lane(s.direction)).contains(f) else {return false}
                return melee || abs(f.x-s.x)<radius+pad
            }
            if melee {return dx*s.direction >= -pad && dx*s.direction<=p.hero.reach+pad && abs(dy)<85+(f.boss ? 0:pad)}
            return f.boss ? hypot(max(0,abs(dx)-pad),dy)<radius:hypot(dx,dy)<radius+pad
        }.sorted {hypot($0.x-s.x,$0.contactY(s.y)-s.y)<hypot($1.x-s.x,$1.contactY(s.y)-s.y)}
        let limit=master ? candidates.count:melee ? 1:p.job==2 ? 3:7
        let connected=candidates.prefix(limit).filter { target in
            let rate=p.hitRate(target.reference,level:target.level)
            if rate>=1 || Double(random(10000))<rate*10000 {return true}
            if rate==0 && messageTime<=0 {
                toast(p.points>0 ? "MISS  •  เปิดสถานะเพื่อลง AP  +\(p.points)":"MISS  •  แม่นยำไม่พอ ลองเลือกศัตรูเลเวลต่ำลง")
            }
            fx(.number,target.x,target.contactY(cy)+42,0xc7dafa,23,0.68,0,71,0,"MISS")
            return false
        }
        // Wait for contact, including projectile flight and accuracy rolls.
        guard let first=connected.first else {
            if s.id == -1 {play(.combat(.miss))}
            return
        }
        // A Strike is one hit phase, even when it covers the whole screen.
        // Play after accuracy checks, outside the per-target damage loop.
        play(s.id == -1 ? .combat(.impact):.skillImpact)
        if !auto {
            contacts+=1
            for id in [8,11] where p.mastery.ranks[id]>0 && contacts%(id==8 ? 5:9)==0 {
                let extra=p.skill(id)
                queue.append(Strike(id:20+id,x:first.x,y:first.contactY(cy),direction:s.direction,delay:0.05,
                    factor:extra.multiplier,phase:0))
                fx(.number,first.x,first.contactY(cy)+82,extra.color,19,0.62,0,38,0,extra.name)
            }
        }
        let previousKills=killed
        let bossFight=stage.boss != nil && !bossSlain
        var firstBossHit=false
        for f in connected {
            if let effect=Effect.onHit(s.id,f.x,f.mid,f.y,hue) {effects.append(effect)}
            if s.id==7 && !f.boss {f.stun=2}
            if s.id==4 && !f.boss {f.x=(f.x+(s.x-f.x)*0.31).clamped(f.bounds.lowerBound,f.bounds.upperBound)}
            let hit=s.plan?[ObjectIdentifier(f)]?[s.phase] ?? rollDamage(f,s.factor)
            let critical=hit.critical,amount=Double(hit.amount)
            if p.job==0 {
                let heal=s.id==1 ? 0.05:s.id==12 && f===first ? 0.08:s.id==31 ? 0.01:0
                hp=min(p.maxHP,hp+p.maxHP*heal)
            }
            if p.job==3 {
                if buffs[10]>0 {
                    // Lifesteal is limited by the wearer's HP, even on a million-HP target.
                    let drain=min(min(f.hp,amount)*0.04,p.maxHP*0.005)
                    hp=min(p.maxHP,hp+drain)
                }
            }
            if let raid {
                let dealt=min(Int(f.hp),hit.amount)
                raid.total+=dealt;raid.lastHit=age
                f.hp-=Double(dealt)
            } else {f.hp-=amount}
            f.flash=0.128
            if f.boss && raid==nil {
                firstBossHit = !f.revealed
                f.revealed=true;f.recoveryClock=nil
                rememberBoss(f)
            }
            if !master && !f.boss && f.duration<=0 {f.x=(f.x+s.direction*6).clamped(max(44,f.bounds.lowerBound),min(stage.width-44,f.bounds.upperBound))}
            combo=window>0 ? combo+1:1;window=1.8
            let impactY=f.contactY(y+50)
            Effect.impact(f.x,impactY,hue,critical,Int(amount),Double(random(37)-18),Double(random(80)-40)) {
                effects.append($0)
            }
            sparks(f.x,impactY,hue,master ? 2:critical ? 11:6)
            shake=max(shake,critical ? 5:2)
            if !bossFight && !f.boss && s.id == -1 && !p.reduced {freeze=max(freeze,0.008)}
            if f.hp<=0 && raid==nil {
                // The defeated rig leaves the live list on this impact. It never
                // collides, acquires a target, rolls loot or schedules a second spawn.
                defeats.append(DefeatMotion(f,age,s.direction))
                reward(f,persist:false)
            }
        }
        if raid==nil {enemies.removeAll{$0.hp<=0}}
        // Commit one complete profile per impact, including all loot and EXP.
        if killed != previousKills || firstBossHit {save?(p)}
    }
    private func autoSpell(_ s:Strike) {
        Effect.passive(p.job,s.id,s.x,s.y,s.direction){effects.append($0)}
    }
    func awardFashion(_ f:Foe,_ roll:Int) {
        guard f.boss,(0..<odds(.fashion)).contains(roll) else {return}
        let set=f.species-25
        let missing=f.unownedFashion(p.looks)
        guard !missing.isEmpty else {return}
        let id=missing[random(missing.count)]
        p.looks.owned.insert(id);foundLook=id
        toast("แฟชั่นใหม่  •  "+Wardrobe.names[id])
        fx(.drop,f.x,f.mid+55,Wardrobe.colors[set],71,0.92,(x-f.x)/0.92,(y+14-f.mid)/0.92,0,"look"+String(id))
    }
    // Item use has a single confirmation cue, even when the reward levels up the hero.
    func itemUsed(after old:Profile) {
        if p.level>old.level || p.mastery.level>old.mastery.level {
            applyLevelUp(from:old.classIndex,base:p.level>old.level,job:p.mastery.level>old.mastery.level,sound:false)
        }
        if pendingFeedback != nil {pendingFeedback = .item}
        else {play(.event(.success))}
    }
    func applyLevelUp(from priorClass:Int,base:Bool,job:Bool,sound:Bool=true) {
        if base {hp=p.maxHP;mp=p.maxMP}
        celebrate(base:base,job:job,sound:sound)
        if priorClass != p.classIndex {skillName=p.classTitle;banner=2}
    }
    func lootGold(_ f:Foe)->Int {f.goldReward * (warpAllowed() ? 3:1)}
    func reward(_ f:Foe,persist:Bool=true) {
        killed+=1
        let money=lootGold(f), reward=p.experience(for:f)
        let xp=reward.base
        jobExp+=reward.job
        p.coins+=money;gold+=money;exp+=xp
        fx(.number,f.x,f.mid+6,0x8bffbd,20,1.1,0,56,0,"+\(xp) EXP  +\(reward.job) JOB")
        fx(.drop,f.x,f.mid,0xffce4f,34,0.62,(x-f.x)/0.62,(y+38-f.mid)/0.62)
        let priorClass=p.classIndex
        let baseUp=p.gain(xp),jobUp=p.mastery.gain(reward.job)
        applyLevelUp(from:priorClass,base:baseUp,job:jobUp)
        for g in gearLoot(f) {
            if p.autoOptions.dropSale?.sells(g,hunting:hunter.enabled)==true {
                p.coins+=g.sale;gold+=g.sale
                fx(.number,f.x,f.mid+47,0xffd367,18,1.1,0,48,0,"AUTO  +\(g.sale) G")
                play(.event(.gold))
                continue
            }
            if p.keep(g,append:screen != .field) {
                announceGear(g)
                fx(.seal,f.x,f.mid,g.color,147,0.5)
            } else {
                leaveGear(g,at:f)
            }
        }
        if f.boss {
            awardFashion(f,random(10000))
            shake=13;sparks(f.x,f.mid,0xffde72,52)
        }
        let bottles=potionLoot()
        for (index,bottle) in bottles.enumerated() {
            guard p.supplies.counts[bottle]<Supplies.limit else {continue}
            p.supplies.add(bottle)
            if bottles.count>1 {
                let dx=(Double(index)-Double(bottles.count-1)*0.5)*28
                fx(.drop,f.x+dx,f.mid+28,Supply.colour(bottle),35,0.68,(x-f.x-dx)/0.68,(y+44-f.mid)/0.68,0,"potion"+String(bottle))
                continue
            }
            let colour=Supply.colour(bottle)
            fx(.drop,f.x,f.mid+26,colour,49,0.68,(x-f.x)/0.68,(y+44-f.mid)/0.68,0,"potion"+String(bottle))
            fx(.number,f.x,f.mid+20,colour,18,1.1,0,51,0,"+1 "+Supply.name(bottle),delay:0.19)
        }
        awardCard(f,random(10000))
        stoneLoot(f)
        creditHunt(f)
        if camp==nil {
            p.quests?.record(f.species,on:stage)
            if p.daily != nil,let day=dailyDay {p.daily?.record(boss:f.boss,on:day)}
        }
        recordKill(f)
        if persist {save?(p)}
    }
    func contactArt(_ foe:Foe,_ px:Double,_ py:Double) {
        guard let motif=foe.motif else {return}
        let side=px<foe.x ? -1.0:1.0
        fx(.monsterImpact(motif),px-side*16,py+43,foe.info.color,65,0.21,0,0,side<0 ? .pi:0)
    }
    func hurt(_ damage:Double,_ from:Double,contact:Bool=false,sourceLevel:Int?=nil,spell:Bool=false,fromBoss:Bool=false,sourceAccuracy:Int?=nil) {
        guard shieldTime<=0 && inv<=0 && hp>0 && cleared==0 else{return}
        if !contact,let sourceLevel, Double(random(10000)) < p.dodgeRate(level:sourceLevel,boss:fromBoss,accuracy:sourceAccuracy)*10000 {
            inv=0.64
            fx(.number,x,y+97,0x86edfc,24,0.72,0,85,0,"MISS")
            return
        }
        if concealed {buffs[2]=0}
        let raw=sourceLevel.map {level in
            p.incoming(damage,level:level,spell:spell,roll:spell ? Double(random(10001))/10000:0)
        } ?? damage
        let amount=max(1,floor(raw*protection))
        hp=max(0,hp-amount);blink=1;inv=1
        shake=contact ? 2.5:7;vx=(x<from ? -1:1)*(contact ? 133:267);play(.hurt)
        if contact {contactGrace=1.05;flinch=0.068}
        fx(.number,x,y+97,0xff6068,32,0.8,0,85,0,"−\(Int(amount))")
        sparks(x,y+40,0xff5366,10)
        if hp<=0 {
            p.cardBook?.healing?.duration=0
            if raid != nil {release();return}
            if camp==nil {deathLoss=p.loseExperience()}
            stopRoute();screen = .defeat;release();save?(p)
        } else {beginHealingIfNeeded()}
    }
    func tick(_ dt:Double,covered:Bool=false) {
        clock+=dt
        guard runsWorld else {return}
        // Drops are already credited. Do not expire an unseen notice or
        // wait for an invisible close button while a menu covers the HUD.
        let showDrops=screen == .field && !covered
        if showDrops {
            guard !cardDrops.held else {return}
            let previousCard=cardDrops.current?.id
            cardDrops.advance(dt)
            if let card=cardDrops.current,card.id != previousCard {play(.event(.card))}
            if cardDrops.requiresClose {return}
        }
        stepping=true
        defer {stepping=false}
        attack-=dt
        if freeze>0 {freeze-=dt;return}
        age+=dt
        if let promotion,age-promotion.start>=Promotion.duration {self.promotion=nil}
        if raid==nil && camp==nil && !inSecret {traveler.update(age)}
        if !defeats.isEmpty {defeats.removeAll{age-$0.began >= $0.duration}}
        // Cosmetic timing must never advance the combat / drop RNG.
        if age>=nextBlink {
            eyesUntil=age+0.13
            nextBlink=age+Double.random(in:2.1...5.3)
        }
        for i in effects.indices {
            effects[i].age+=dt
            if effects[i].age>=0 {effects[i].x+=effects[i].vx*dt;effects[i].y+=effects[i].vy*dt}
        }
        effects.removeAll{$0.age >= $0.life}
        for i in invocations.indices {invocations[i].age+=dt}
        invocations.removeAll{$0.age >= $0.duration}
        timers(dt)
        if raid==nil && camp==nil {advanceSpawns(dt)}
        swing-=dt;window-=dt;dash-=dt;dodge-=dt
        inv=inv<=dt+1e-9 ? 0:inv-dt
        blink=blink<=dt+1e-9 ? 0:blink-dt
        shake=max(0,shake-dt*29);burst-=dt;banner-=dt;messageTime-=dt
        if cleared>0 {
            cleared-=dt
            if cleared<=0 {screen = .clear;release();play(.win)}
            return
        }
        if let route {followQuest(route)}
        else if hunter.enabled {hunt(dt)}
        move(dt)
        if let city=camp {
            let guiding:Bool
            if case .person(let target)=route?.destination {guiding=target.engineer}
            else {guiding=false}
            city.tick(dt,age,Joint(x,y),p.reduced,guiding:guiding)
            updateCampStones(city)
        } else if raid==nil {
            collectGear()
        }

        // Town casts still need their timed launches, effects and miss sounds.
        for i in queue.indices {queue[i].delay-=dt}
        let due=queue.filter{$0.delay<=0}
        queue.removeAll{$0.delay<=0}
        for s in due {resolve(s)}
        if let city=camp {
            if held && (slotID(0) != 0 || city.nearby(x,y)==nil) {cast(0)}
            return
        }
        // A boss card may have appeared during this very hit. Do not let
        // incoming damage or AUTO interrupt the reveal.
        if showDrops && cardDrops.requiresClose {return}
        if raid==nil {ally?.tick(self,dt)}
        if showDrops && cardDrops.requiresClose {return}
        if held && !enemies.isEmpty {cast(0)}
        else if hunter.fire {autoAttack()}
        if let raid {raid.advance(self,dt);return}
        for f in enemies {
            think(f,dt)
            if f.boss {rememberBoss(f)}
        }
        if contactGrace<=0 && inv<=0 && shieldTime<=0 && dash<=0 {
            if let foe=enemies.first(where:{ f in
                f.hp>0 && f.stun<=0 && f.duration<=0 && f.flight==nil &&
                f.touchesHero(x,y)
            }) {
                let before=hp
                hurt(foe.damage,foe.x,contact:true,sourceLevel:foe.level)
                if hp<before {contactArt(foe,x,y)}
            }
        }
        for i in bullets.indices {
            bullets[i].delay-=dt
            if bullets[i].delay>0 {continue}
            bullets[i].life-=dt;bullets[i].x+=bullets[i].vx*dt;bullets[i].y+=bullets[i].vy*dt
            let b=bullets[i]
            if abs(b.x-x)<b.r+22 && abs(b.y-y-44)<b.r+37 {
                let before=hp
                hurt(b.damage,b.x,sourceLevel:b.sourceLevel,spell:b.spell,fromBoss:b.fromBoss,sourceAccuracy:b.sourceAccuracy);bullets[i].life=0
                if hp<before,let motif=b.motif {
                    fx(.monsterImpact(motif),b.x,b.y,b.color,min(124,5*b.r),0.25,0,0,atan2(b.vy,b.vx))
                }
            }
        }
        bullets.removeAll{$0.life<=0 || $0.x<0 || $0.x>stage.width || $0.y < -28}
    }
}
func expDecay(_ value:Double)->Double { Foundation.exp(-value) }
