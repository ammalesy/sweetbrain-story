import Foundation
import CoreGraphics

// Only durable decisions live on the hero. Spotlight bounds and navigation
// belong to the current session and are rebuilt from the active controls.
struct LessonRecord:Codable,Equatable {
    var seen=Set<String>()
    var muted=false
}
enum Lesson:String,CaseIterable {
    case basics,attributes,skills,gear,forge,infuse,potions,cards,journey,boss,tools,style,worldBoss
    var icon:Int {
        switch self {
        case .basics,.skills:return 5
        case .attributes:return 3
        case .gear,.forge,.infuse:return 1
        case .potions:return 6
        case .cards:return 4
        case .journey:return 2
        case .boss,.worldBoss:return 12
        case .tools:return 11
        case .style:return 7
        }
    }
}
enum TutorialAction:Equatable {
    case open,close,toggle,replay(Lesson),advance,skip,skipAll
}
struct LessonStep {
    let key:String
    let targets:[Action]
    let navigate:Action?
    let area:CGRect?
    init(_ key:String,_ target:Action,also:[Action]=[],go:Bool=false,area:CGRect?=nil) {
        self.key=key;targets=[target]+also;navigate=go ? target:nil;self.area=area
    }
}
struct LessonRun {
    let topic:Lesson,steps:[LessonStep]
    var index=0
    var step:LessonStep {steps[index]}
    var final:Bool {index==steps.count-1}
}

extension Game {
    // Build routes from the actual character and their inventory. Navigation
    // only opens menus or previews. The player decides whether to spend items.
    func route(_ topic:Lesson)->[LessonStep] {
        if b.camp != nil && (topic == .basics || topic == .potions) {return []}
        let bag=Action.menu(.bag),more=LessonStep("more",.menu(.more),go:true)
        switch topic {
        case .basics:
            let basic=p.mastery.slots.firstIndex(of:0) ?? 0
            return [.init("walk",.joystick),
                    .init("jump",.jump),.init("attack",basic==0 ? .hit:.skill(basic-1)),
                    .init("evade",.evade),.init("auto",.toggleHunt)]
        case .attributes:
            var steps=[LessonStep("ap",.menu(.stats),go:true)]
            if p.points>0 {
                steps.append(.init("main",.attribute(p.mainIndex,1),also:[.attribute(p.mainIndex,5)]))
                steps.append(.init("recommend",.recommend))
            } else {steps.append(.init("formulas",.formula(0)))}
            return steps
        case .skills:
            let available=(0..<12).filter {$0/3<=p.classIndex && p.mastery.ranks[$0]<10}
            let id=available.first(where:{p.mastery.ranks[$0]==0 && Skill.active($0)}) ?? available.first ?? 0
            var steps=[more,LessonStep("job",.menu(.skills),go:true),LessonStep("pickSkill",.pickSkill(id),go:true)]
            if p.mastery.points>0 && !available.isEmpty {steps.append(.init("upgrade",.upgrade))}
            steps.append(.init("slots",.assignSkill(0),area:rect(mid+254,95,378,91)))
            return steps
        case .gear:
            guard !p.bag.isEmpty else {return []}
            let i=p.bag.firstIndex(where:{$0.level<=p.level}) ?? 0
            let piece=p.bag[i]
            let inspect=piece.level<=p.level ? LessonStep("equip",.equip):LessonStep("locked",.detailsClose)
            return [.init("loot",bag,go:true),.init("piece",.gear(i),go:true),inspect]
        case .forge,.infuse:
            let option=topic == .infuse
            let key=option ? p.stones.available.first ?? -2:-1
            guard option ? key>=0:p.stones.stones>0 else {return []}
            let choices=(p.worn+p.bag).filter{!option || $0.canInfuse}
            let target=option ? choices.first:choices.first(where:{!$0.locked && $0.plus<20 && $0.cost<=p.stones.stones})
            var steps=[LessonStep(option ? "affix":"ore",bag,go:true),LessonStep("items",.category(true),go:true)]
            guard let gear=target else {
                steps.append(.init(option ? "noSlot":"moreOre",.smith(.pick(key))))
                return steps
            }
            steps.append(.init(option ? "gemPick":"orePick",.smith(.pick(key)),go:true))
            steps.append(.init(option ? "gemTarget":"oreTarget",.smith(.target(gear.id)),go:true))
            steps.append(.init(option ? "bind":"strike",.smith(option ? .accept:.strike)))
            return steps
        case .potions:
            return [.init("drink",.drink(0),also:[.drink(1)]),.init("shop",.menu(.shop))]
        case .cards:
            guard let id=p.book.ranks.firstIndex(where:{$0>0}) else {return []}
            return [more,.init("book",.menu(.album),go:true),.init("pickCard",.pickCard(id),go:true),
                    .init("active",.toggleCard(id),area:rect(mid+291,82,291,48))]
        case .journey:
            var steps=[LessonStep("map",.menu(.atlas))]
            if b.nearGate != nil {steps.append(.init("warp",.warp))}
            return steps
        case .worldBoss:
            return ["raidEntry","raidClock","raidAttacks","raidLoot","raidBox"].map{LessonStep($0,.menu(.worldBoss))}
        case .boss:return [.init("danger",.evade),more,.init("pursuit",.menu(.bestiary))]
        case .tools:return [more,.init("events",.menu(.events)),.init("journal",.menu(.bestiary)),.init("settings",.menu(.pause))]
        case .style:return [.init("closet",bag,go:true),.init("wear",.fashion),.init("hair",.menu(.studio))]
        }
    }
    func offerLesson() {
        guard lesson==nil,b.camp==nil,b.screen == .field,let record=p.lessons,!record.muted,
              b.clock>=nextLessonAt,b.hp>0,b.cleared<=0,b.cardDrops.current==nil,
              b.freeze<=0,inspectID==nil,!skillPress.values.contains(where:{!$0.immediate}) else {return}
        nextLessonAt=b.clock+0.25
        for topic in Lesson.allCases where !record.seen.contains(topic.rawValue) {
            let ready:Bool
            switch topic {
            case .basics:ready=true
            case .attributes:ready=p.points>0
            case .skills:ready=p.mastery.points>0 && (0..<12).contains{$0/3<=p.classIndex && p.mastery.ranks[$0]<10}
            case .gear:ready = !p.bag.isEmpty
            case .forge:ready=p.stones.stones>0
            case .infuse:ready = !p.stones.available.isEmpty
            case .potions:ready=b.hp<=p.maxHP*0.6 || b.mp<p.maxMP*0.25
            case .cards:ready=p.cardBook?.collected ?? 0 > 0
            case .journey:ready=b.stage.hasNext && (b.stage.id>1 || b.nearGate?.to==b.stage.id+1)
            case .worldBoss:ready=false // Available from the library without interrupting a run.
            case .boss:ready=b.enemies.contains{$0.boss}
            case .tools:ready=p.level>=5
            case .style:ready = !p.looks.owned.isEmpty
            }
            if !ready {continue}
            // Prefer a lull between attacks. Holding the attack button or chaining
            // AUTO casts may leave no idle frame, so bound that delay in play time.
            if b.held || b.swing>0 || !b.invocations.isEmpty {
                let since=min(lessonWaitingSince ?? b.age,b.age)
                lessonWaitingSince=since
                if b.age-since<1.5 {return}
            }
            beginLesson(topic);return
        }
        lessonWaitingSince=nil
    }
    func beginLesson(_ topic:Lesson) {
        let steps=route(topic)
        guard !steps.isEmpty else {return}
        clear();lessonList=false;lessonWaitingSince=nil;lesson=LessonRun(topic:topic,steps:steps)
        b.lessonPaused=true
    }
    private func finishLesson(_ run:LessonRun,skip:Bool,mute:Bool=false) {
        var record=p.lessons ?? LessonRecord()
        record.seen.insert(run.topic.rawValue)
        if mute {record.muted=true}
        b.p.lessons=record
        if skip || b.screen == .more {
            // Skip is always safe, including on the permanent infusion review.
            workshop=nil;detailOpen=false;consumables=false;chosenSlot=nil
            b.screen = .field;last = .field
        }
        lesson=nil;b.lessonPaused=false;nextLessonAt=b.clock+2.4
        clear();saves.write(p)
    }
    func coach(_ action:TutorialAction) {
        switch action {
        case .open:
            guard b.screen == .pause else {return}
            lessonList=true
        case .close:lessonList=false
        case .toggle:
            guard lessonList else {return}
            var record=p.lessons ?? LessonRecord()
            record.muted.toggle();b.p.lessons=record;saves.write(p)
        case .replay(let topic):
            guard lessonList,!route(topic).isEmpty else {return}
            b.screen = .field;last = .field;beginLesson(topic)
        case .advance:
            guard var run=lesson else {return}
            if run.final {finishLesson(run,skip:false);return}
            if let target=run.step.navigate {
                switch target {
                case .menu(.more),.menu(.bag),.menu(.stats),.menu(.skills),.menu(.album),.category(true),
                     .gear,.pickSkill,.pickCard,.smith(.pick),.smith(.target):
                    act(target)
                default:break
                }
                // Ensure the next real control is on screen, even for a full bag.
                switch run.steps[run.index+1].targets[0] {
                case .gear(let i):page=i/Self.gearPerPage
                case .pickCard(let id):albumPage=id/10
                case .smith(.target(let id)):
                    if let pos=workshop?.choices(p).firstIndex(where:{$0.id==id}) {
                        workshop?.page=pos/12
                    }
                default:break
                }
            }
            run.index+=1;lesson=run
        case .skip,.skipAll:
            guard let run=lesson else {return}
            finishLesson(run,skip:true,mute:action == .skipAll)
        }
        clear();b.play(.tap)
    }

    func tutorialIndex() {
        sky(Stage(41),0.31,true)
        cover(0x070824,0.55)
        frame(tr("guide.library"),tr("guide.replay"))
        buttons.removeAll()
        button(.tutorial(.close),mid+423,519,62,62)
        let record=p.lessons ?? LessonRecord()
        for (i,topic) in Lesson.allCases.enumerated() {
            let x=mid+Double(i%3-1)*298,y=429-Double(i/3)*71
            let ready = !route(topic).isEmpty,seen=record.seen.contains(topic.rawValue)
            if topic == .worldBoss {
                box(mid,y,881,62,15,0x502443,0x1f1536,0xba7469)
                lessonIcon(topic,mid-400,y,53,1)
                label("World Boss",mid-292,y,21,gold,true,150)
                label(WorldFight.name,mid,y,19,white,false,329)
                label(tr(seen ? "guide.again":"guide.view"),mid+337,y,17,0xffdab5,false,155)
                button(.tutorial(.replay(topic)),mid,y,881,64)
                continue
            }
            box(x,y,285,62,15,ready ? 0x354d76:0x233456,0x111b34,ready ? 0x6688ba:0x354669)
            lessonIcon(topic,x-102,y,53,ready ? 1:0.5)
            label(tr("guide."+topic.rawValue),x+23,y+12,19,ready ? white:pale,false,177)
            label(tr(!ready ? "guide.need":seen ? "guide.again":"guide.view"),x+23,y-15,15,!ready ? pale:seen ? 0x89efda:gold,false,181)
            if ready {button(.tutorial(.replay(topic)),x,y,285,64)}
        }
        label(tr(record.muted ? "guide.off":"guide.on"),mid-159,81,18,record.muted ? pale:0x7aefde,false,548)
        pill(.tutorial(.toggle),tr(record.muted ? "guide.enable":"guide.skipAll"),mid+274,82,300,record.muted,true,51)
    }
    private func lessonIcon(_ topic:Lesson,_ x:Double,_ y:Double,_ size:Double,_ alpha:Double) {
        switch topic {
        case .worldBoss:send(.raidEye,x,y,size,size,alpha)
        case .basics:skillIcon(p.skill(0),x,y,size,alpha)
        case .forge:send(.jewel(0),x,y,size,size,alpha)
        case .infuse:send(.jewel(2),x,y,size,size,alpha)
        case .potions:art("potion0",x,y,size,alpha)
        default:menuArt(topic.icon,x,y,size,alpha)
        }
    }
    func highlight(_ step:LessonStep)->CGRect? {
        if let area=step.area {return area.offsetBy(dx:0,dy:panelOffset)}
        let hits=step.targets.compactMap{key in buttons.first(where:{$0.action==key})?.bounds}
        return hits.isEmpty ? nil:hits.reduce(CGRect.null){$0.union($1)}
    }
    func spotlight(_ run:LessonRun) {
        guard let raw=highlight(run.step) else {
            // A modal or unavailable item must never trap the player under a dim layer.
            finishLesson(run,skip:true);return
        }
        let r=raw.insetBy(dx:-7,dy:-7).intersection(CGRect(x:0,y:0,width:w,height:h))
        let shade=0x05091f,opacity=0.76
        buttons.removeAll(keepingCapacity:true)
        fill(mid,r.minY/2,w,r.minY,shade,opacity)
        fill(mid,(r.maxY+h)/2,w,h-r.maxY,shade,opacity)
        fill(r.minX/2,r.midY,r.minX,r.height,shade,opacity)
        fill((w+r.maxX)/2,r.midY,w-r.maxX,r.height,shade,opacity)
        send(.focus(Int(r.width.rounded()),Int(r.height.rounded())),r.midX,r.midY,r.width,r.height)
        let t=p.reduced ? 0:b.clock
        let direction=r.midY<h/2 ? 1.0 : -1.0
        let arrowY=(direction>0 ? r.maxY:r.minY)+direction*(23+5*sin(t*5))
        let arrowX=r.midX.clamped(inset+24,right-24)
        light("haze",0xff9e33,arrowX,arrowY,59,0.55)
        symbol(direction>0 ? "arrowtriangle.down.fill":"arrowtriangle.up.fill",arrowX,arrowY,25,gold)
        for side in [-1.0,1] {
            let x=r.midX+side*(r.width/2-9),y=r.midY+side*(r.height/2-9)
            light("star",0xffe59c,x,y,25+4*sin(t*4),0.93,t*0.65)
        }
        let x=r.midX.clamped(inset+293,right-293)
        let y=direction>0 ? 453+hudRise:146
        box(x,y-5,569,226,27,0x060822,0x060822,-1,0.88)
        box(x,y,569,226,27,0x394f79,0x101731,0xf3ce83)
        box(x,y,555,212,23,0x23375e,0x10152b,0x516b99)
        box(x-220,y+60,65,65,18,0x383661,0x0f162c,0x7185b7)
        lessonIcon(run.topic,x-220,y+60,55,1)
        label(tr("tip."+run.step.key+".title"),x-44,y+68,24,0xffe3a3,true,276)
        let dots=run.steps.count
        for n in 0..<dots {
            let color=n<=run.index ? 0xffce63:0x4f6489
            box(x-134+Double(n)*45,y+39,39,6,3,color,color)
        }
        label("\(run.index+1) / \(dots)",x+195,y+65,18,0xa6f3ff)
        let main=Profile.perks[p.mainIndex]
        let body=tr("tip."+run.step.key+".body").replacingOccurrences(of:"{AP}",with:main)
        let lines=body.components(separatedBy:"|")
        for (i,line) in lines.enumerated() {
            label(line,x,y+10-Double(i)*26,19,i==0 ? white:0xb5d7ff,false,505)
        }
        fill(x,y-39,503,1,0x4b638a)
        label(tr("guide.skipAll"),x-187,y-71,16,0xb5caec,false,115)
        button(.tutorial(.skipAll),x-187,y-71,128,53)
        pill(.tutorial(.skip),tr("guide.skip"),x-42,y-71,138,false,true,45)
        pill(.tutorial(.advance),tr(run.final ? "guide.done":"guide.next"),x+149,y-71,192,true,true,48)
        // A tap in the spotlight only advances the lesson. No underlying gesture
        // (including a held attack or a permanent purchase) is forwarded.
        button(.tutorial(.advance),r.midX,r.midY,r.width,r.height)
    }
}
