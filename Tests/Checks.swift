import Foundation
import ImageIO
import CoreGraphics

@main struct Checks {
    static func main() {
        let stages=(1...50).map {Stage($0)}
        precondition(Set(stages.map{$0.name}).count==50)
        precondition(stages.flatMap{$0.levels}==Array(1...100))
        precondition(Set(stages.flatMap{$0.pair})==Set(0..<25))
        precondition(stages.filter{$0.boss != nil}.map{$0.id} == [10,20,30,40,50])
        precondition(stages.compactMap{$0.boss} == [25,26,27,28,29])
        let suite="SweetBrainTests."+UUID().uuidString
        let d=UserDefaults(suiteName:suite)!
        defer {d.removePersistentDomain(forName:suite)}
        let store=Saves(d)
        for stage in stages {
            let s=stage.id
            if s%2==0 {precondition(stage.pair==Stage(s-1).pair)}
            precondition(Set(stage.pair).count==2)
            let layout=(31...40).contains(s) ? Stage(s-10):stage
            precondition(stage.width==layout.originalWidth*3 && stage.platforms.map(\.y).max()==stage.summit)
            if s<=3 {precondition(stage.platforms.count==[14,18,11][s-1])}
            else {
                let street=stage.street!
                let statues=(44...46).contains(s) ? street.skyPlazas.count*3:0
                precondition(stage.platforms.count==statues+street.buildings.reduce(0){$0+$1.surfaces.count})
                precondition(street.patrols.count==stage.count-22)
            }
            precondition(stage.platforms.allSatisfy{$0.y>0 && $0.y<Stage.ceiling && $0.x-$0.w/2>0 && $0.x+$0.w/2<stage.width})
            for j in 0..<4 {
                var p=Profile(job:j)
                p.highest=s;p.stage=s;p.level=stage.levels[0]
                let fight=Battle(p,seed:20)
                precondition(fight.enemies.count==stage.count+(stage.boss==nil ? 0:1))
                for f in fight.enemies {fight.fire(f,f.pattern)}
                for k in 0..<360 {
                    if k==0 || k==42 {fight.jump()}
                    if k==120 {fight.evade()}
                    if k==71 || k==151 || k==231 {fight.use((k-71)/80)}
                    fight.right=k<200
                    fight.held=true
                    fight.tick(1.0/120)
                }
                precondition(fight.x.isFinite && fight.y.isFinite && fight.p.valid)
            }
        }
        for level in 1...100 {
            var p=Profile(job:0);p.level=level
            for slot in 0...5 {
                for rarity in 0...4 {
                    let g=Gear(slot:slot,level:level,rarity:rarity)
                    precondition(g.score>0)
                    p.keep(g)
                }
            }
            p.best()
            precondition(p.worn.count==6 && p.maxSet==6 && p.worn.allSatisfy{$0.rarity==4})
            store.write(p)
            precondition(store.load(0)?.worn==p.worn)
        }
        // Version 1 encoded without a wardrobe key. No character reset on upgrade.
        let legacy=Profile(job:3)
        let old=try! JSONEncoder().encode(legacy)
        precondition(!String(decoding:old,as:UTF8.self).contains("wardrobe"))
        d.set(old,forKey:"slot.3")
        precondition(store.load(3)?.looks == Wardrobe())
        let trial=Battle(Profile(job:3),seed:1201)
        trial.reward(Foe(0,1,700,0,100))
        precondition(trial.p.looks.owned.isEmpty)
        trial.p.looks.toggle(8);precondition(trial.p.looks.wearing[2]==nil)
        precondition(trial.odds(.fashion)==200 && trial.dropLabel(.fashion)=="2%")
        trial.awardFashion(Foe(0,1,700,0,100),0)
        precondition(trial.p.looks.owned.isEmpty)
        for n in Species.cycles.indices {
            let boss=Foe(25+n,20+n*20,700,0,100)
            let start=trial.p.coins
            let previous=trial.p.looks.owned
            var drops=0
            for roll in 0..<10000 {
                trial.awardFashion(boss,roll)
                let dropped=trial.p.looks.owned.count>previous.count
                precondition(dropped==(roll<200))
                if dropped {drops+=1;trial.p.looks.owned=previous}
            }
            precondition(drops==200)
            for count in 1...3 {
                trial.awardFashion(boss,200-count)
                precondition(trial.p.looks.owned.count==3*n+count)
            }
            precondition(boss.unownedFashion(trial.p.looks).isEmpty)
            let oldGold=trial.gold
            trial.foundLook=nil
            for roll in 0..<10000 {trial.awardFashion(boss,roll)}
            precondition(trial.p.coins==start && trial.gold==oldGold && trial.foundLook==nil)
            trial.reward(boss)
            precondition(trial.p.coins==start+boss.goldReward && trial.gold==oldGold+boss.goldReward)
        }
        print("All 5 bosses: fashion 200/10,000 rolls, no repeats, no gold substitution, normal gold retained, no regular monster drops passed")
        let power=trial.p.atk
        for item in [0,4,11] {trial.p.looks.toggle(item)}
        precondition(trial.p.atk==power && trial.p.looks.wearing == [0,4,11])
        store.write(trial.p)
        precondition(store.load(3)?.looks==trial.p.looks)
        trial.p.looks.toggle(3);precondition(trial.p.looks.wearing==[3,4,11])
        trial.p.looks.toggle(3);precondition(trial.p.looks.wearing==[nil,4,11])
        trial.p.looks.wearing=[0,0,0];precondition(!trial.p.valid)
        for dir in [-1.0,1] {
            var blade=Profile(job:0);blade.level=30;blade.recommend()
            let b=Battle(blade,seed:2026)
            let foe=Foe(10,30,b.x+dir*92,0,120)
            b.enemies=[foe];b.face=dir;b.use(-1);b.left=dir>0;b.right=dir<0
            let style=b.heroMotion.style
            for _ in 0..<31 {
                b.tick(1.0/120)
                precondition(b.face==dir && b.heroMotion.style==style)
            }
            precondition(foe.hp<foe.full)
        }
        for job in 0...3 {
            let p=Profile(job:job)
            let a=Battle(p,seed:42),b=Battle(p,seed:42)
            var slashes=0
            for n in 0..<1000 {
                a.use(-1);b.use(-1)
                let style=a.heroMotion.style
                a.use(-1);a.use(0)
                precondition(style==a.heroMotion.style && style==b.heroMotion.style)
                for _ in 0..<4 {_ = HeroPose(job:job,motion:a.heroMotion)}
                switch job {
                case 2:precondition(style == .shoot)
                case 3:precondition(style == (n%2==0 ? .nearCut:.farCut))
                default:
                    precondition(style == .slash || style == .thrust)
                    if style == .slash {slashes+=1}
                }
                for battle in [a,b] {battle.attack=0;battle.swing=0;battle.queue=[]}
            }
            precondition(a.seed==42 && b.seed==42)
            if job<2 {precondition((420...580).contains(slashes))}
            let outfit=FittingRoom(pose:.strike)
            let first=outfit.motion(0.22,model:p).style,second=outfit.motion(1.58,model:p).style
            precondition(first==AttackStyle.slash.forJob(job))
            precondition(second==(job==3 ? .farCut:AttackStyle.thrust.forJob(job)))
        }
        let knives=Battle(Profile(job:3),seed:17)
        knives.p.mastery.level=3;knives.p.mastery.learn(1,base:1);knives.p.mastery.learn(2,base:1)
        knives.use(-1)
        knives.swing=0;knives.attack=0;knives.mp=0;knives.use(1)
        knives.mp=100;knives.use(0)
        precondition(knives.heroMotion.style == .farCut)
        // One step braces both hits, even at the instant the weapons swap.
        let duration=knives.swingDuration
        for t in [Cut.bottom*0.5,0.45,0.5,0.55,(1+Cut.bottom)*0.5] {
            knives.swing=duration*(1-t)
            let pose=HeroPose(job:3,motion:knives.heroMotion)
            let toe=pose.frontLeg.end+AttackStep.toe.rotated(pose.heelRoll)
            precondition((toe-Joint(-5.5,0)).length<0.00001 && pose.heelRoll<0)
            precondition((pose.rearLeg.end-Joint(28,4.6)).length<0.00001)
            precondition((pose.root-Joint(8,26.5)).length<0.00001)
        }
        knives.swing=0.12
        precondition(knives.heroMotion.style == .nearCut)
        knives.swing=0;knives.attack=0;knives.use(-1)
        precondition(knives.heroMotion.style == .farCut)
        let combo=Battle(Profile(job:0),seed:17)
        combo.p.mastery.level=3;combo.p.mastery.learn(1,base:1);combo.mp=100
        combo.cast(0)
        combo.swing=combo.swingDuration*0.22
        let midStep=HeroPose(job:0,motion:combo.heroMotion)
        combo.cast(1)
        let chained=HeroPose(job:0,motion:combo.heroMotion)
        precondition(combo.swingProgress==0 && midStep.rearLeg.end.y>4.6)
        for (a,b) in [(midStep.frontLeg,chained.frontLeg),(midStep.rearLeg,chained.rearLeg)] {
            precondition((a.joint-b.joint).length<0.00001 && (a.end-b.end).length<0.00001)
        }
        // A cut can still have its heel raised at the first legal combo frame.
        for t in [0.731,0.76,0.82,0.91] {
            let m=HeroMotion(attack:t,style:.slash,idleTime:0.3)
            let next=HeroMotion(attack:0,previousStep:AttackStep(.slash,m),style:.thrust,idleTime:0.3)
            let before=HeroPose(job:0,motion:m),after=HeroPose(job:0,motion:next)
            precondition(abs(before.heelRoll-after.heelRoll)<1e-6)
            precondition((before.frontLeg.joint-after.frontLeg.joint).length<1e-6)
            precondition((before.frontLeg.end-after.frontLeg.end).length<1e-6)
        }
        for skill in -1...2 {
            let archer=Battle(Profile(job:2),seed:19)
            archer.p.level=70;archer.p.unlockedClass=2;archer.p.mastery.level=4;archer.mp=archer.p.maxMP
            for id in [1,2,6] {archer.p.mastery.learn(id,base:70)}
            archer.use(skill)
            precondition(archer.heroMotion.style == .shoot)
            for _ in 0..<21 {archer.tick(1.0/120)}
            if skill==2 {
                precondition(archer.invocations.first?.field != nil && archer.queue.count==3)
            } else {precondition(archer.effects.filter{$0.kind == .arrow}.count==(skill==0 ? 3:1))}
        }
        print("4,000 seeded attacks, blocked input, RNG isolation, double knife cut, bow skills and wardrobe cycles passed.")
        for id in Species.all.indices {
            let foe=Foe(id,20,500,0,800)
            let b=Battle(Profile(job:0))
            let walks = !foe.info.air && id != 24
            b.think(foe,1.0/120)
            precondition((foe.gait.weight>0)==walks)
            let start=foe.gait.phase
            foe.stun=1
            b.think(foe,1.0/120)
            precondition(foe.gait.phase==start)
            for part in 0...(id==Species.axiom ? 7:3) {
                precondition(FileManager.default.fileExists(atPath:"Art/foe\(id)_\(part).png"))
            }
        }
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),store)
        for id in [10,13,15,21,22] {
            let mob=Foe(id,40,500,0,250)
            for direction in [-1.0,1] {
                mob.face=direction
                var names=[String]()
                game.draw={key,_,_,_,_,mirror,_ in
                    guard case .art(let name)=key,name.hasPrefix("foe") else {return}
                    precondition(mirror==(direction>0))
                    names.append(name)
                }
                game.creature(mob,400,90,150)
                game.draw=nil
                let prefix="foe"+String(id)+"_"
                if id==10 {
                    precondition(names==["3","3","1","0","2","2"].map{prefix+$0})
                } else {
                    precondition(names.first==prefix+"inner" && names.contains(prefix+"2"))
                }
            }
        }
        checkRigs(game)
        func snapshot(_ name:String,_ height:Double=600,_ drawing:(()->Void)?=nil) {
            let image=canvas(game.w,height,1.5) {ctx,_ in
                game.draw={_,im,r,z,a,flip,plus in
                    ctx.saveGState()
                    ctx.setAlpha(a)
                    ctx.translateBy(x:r.midX,y:r.midY)
                    ctx.rotate(by:z)
                    if flip {ctx.scaleBy(x:-1,y:1)}
                    if plus {ctx.setBlendMode(.plusLighter)}
                    ctx.draw(im,in:rect(0,0,r.width,r.height))
                    ctx.restoreGState()
                }
                if let action=drawing {action()} else {game.render()}
                game.draw=nil
            }
            let url=URL(fileURLWithPath:"Preview/\(name).png")
            let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
            CGImageDestinationAddImage(out,image,nil)
            precondition(CGImageDestinationFinalize(out))
        }
        for key in ["sword":10,"arms":15,"gear":25,"look":Wardrobe.names.count] {
            for n in 0..<key.value {
                let image=game.paint.fetch(.art(key.key+String(n)))
                precondition(min(image.width,image.height)>80)
            }
        }
        game.play(2)
        game.b.p.level=40;game.b.p.unlockedClass=1;game.b.p.recommend();game.b.p.highest=20;game.b.load(20);game.b.regularKills=25
        game.b.enemies.removeAll{!$0.boss}
        let queen=game.b.enemies.first!,spawnX=queen.x
        queen.hp=1
        for _ in 0..<140 {game.b.tick(1.0/120)}
        precondition(queen.flight==nil && queen.fleeWait>28 && abs(queen.x-spawnX)>1000 && !game.b.bossSlain)
        // The escape now heals Garuda by 1,600 HP before landing.
        precondition(queen.hp==1_601 && queen.recovering)
        game.b.p.worn=(0...5).map{Gear(slot:$0,level:40,rarity:0)}
        game.b.x=queen.x-210
        game.b.cam=max(0,game.b.x-game.w/2)
        game.b.held=true
        for _ in 0..<720 where !game.b.bossSlain {game.b.tick(1.0/120)}
        game.b.held=false
        precondition(!queen.recovering && game.b.bossSlain)
        precondition(game.b.screen == .field && !game.p.hasVisited(21))
        // Simulate additional defeats for the wardrobe interaction if the actual kill missed.
        for _ in 0..<500 where game.b.foundLook==nil {game.b.reward(queen)}
        precondition(game.p.looks.owned.count==1)
        let earned=game.b.foundLook!
        precondition((3...5).contains(earned) && store.load(2)?.looks.owned.contains(earned)==true)
        snapshot("BossDrop")
        // A random boss card can appear alongside the outfit and block the bag.
        while game.b.cardDrops.requiresClose {game.act(.skipDrop)}
        game.act(.menu(.bag))
        func tap(_ action:Action) {
            game.render()
            let hit=game.buttons.first{$0.action==action}!.bounds
            game.touch(1,CGPoint(x:hit.midX,y:hit.midY),true)
            game.touch(1,nil)
        }
        tap(.fashion);tap(.wearLook(earned))
        precondition(store.load(2)?.looks.wearing[earned%3]==earned)
        tap(.wearLook(earned))
        precondition(store.load(2)?.looks.wearing[earned%3]==nil)
        tap(.backToBag);tap(.resume)
        precondition(game.b.screen == .field)
        game.b.screen = .select
        game.selected=1;game.profiles=[nil,nil,nil,nil]
        snapshot("Heroes")
        game.play(1)
        snapshot("Meadow")
        game.b.p.highest=50;game.b.p.level=78;game.b.p.unlockedClass=2
        game.b.load(40)
        game.b.cam=game.b.stage.width-game.w;game.b.x=game.b.stage.width-590
        game.b.enemies.removeAll{!$0.boss}
        game.b.p.mastery.level=8
        for i in [1,2,6] {game.b.p.mastery.learn(i,base:78)}
        game.b.use(2)
        for _ in 0...48 {game.b.tick(1.0/120)}
        snapshot("RiftRyujin")
        for n in 0..<18 {game.b.p.keep(Gear(slot:n%6,level:41+n,rarity:0,star:n%3==0 || n==17,bossID:n%4==0 || n==17 ? 28:nil))}
        game.b.p.best()
        for m:Screen in [.bag,.atlas,.stats,.pause] {
            game.act(.menu(m));snapshot(String(describing:m));game.act(.resume)
        }
        game.act(.menu(.bag));tap(.gear(game.p.bag.firstIndex{$0.starred} ?? 0));snapshot("Details");tap(.detailsClose)
        tap(.menu(.studio));tap(.hair(0));snapshot("Studio")
        precondition(Appearance.groups[0]==[0,1] && Appearance.selectable.count==22)
        precondition(!game.buttons.contains{$0.action == .hair(2) || $0.action == .hair(3)})
        for hair in 0...1 {
            tap(.hair(hair));game.render()
            precondition(!game.buttons.contains{$0.action == .tint(7)})
            game.act(.tint(7));precondition(game.p.appearance.tone==0)
            let dyed=Appearance(hair:hair,tone:7)
            let im=game.paint.fetch(.head(dyed))
            let data=im.dataProvider!.data!,pixels=CFDataGetBytePtr(data)!
            if hair==0 {
                func coverage(_ x:Int,_ y:Int)->UInt8 {pixels[y*im.bytesPerRow+x*4+3]}
                // The scarf must show through under the ear, up to the jaw.
                for (x,y) in [(106,188),(110,186),(114,191),(120,195),(126,199)] {
                    precondition(coverage(x,y)==0)
                }
                // Keep the back lock, ear, cheek and point of the chin intact.
                for (x,y) in [(94,189),(94,168),(121,188),(161,206)] {
                    precondition(coverage(x,y)>220)
                }
            }
            for (x,y) in [(125,55),(118,46),(51,112),(135,70)] {
                let i=y*im.bytesPerRow+x*4
                let rgb=[pixels[i],pixels[i+1],pixels[i+2]]
                // The bob has a brighter highlight; the midtones on both
                // default styles should read charcoal and keep a neutral tint.
                let highlight=hair==1 && x==135
                let range:ClosedRange<UInt8>=highlight ? 100...130:48...90
                precondition(pixels[i+3]>200 && range.contains(rgb.max()!) && rgb.max()!-rgb.min()!<20)
            }
        }
        tap(.hairGroup(1));tap(.hair(4));tap(.tint(4));snapshot("StudioMale")
        tap(.hairGroup(2));tap(.hair(16));snapshot("StudioFemale")
        tap(.hairGroup(0));tap(.hair(0));precondition(game.p.appearance.tone==0);tap(.resume)
        game.act(.menu(.skills));tap(.pickSkill(3));tap(.upgrade);tap(.assignSkill(0));snapshot("Skills")
        tap(.pickSkill(9));let mp=game.b.mp
        tap(.previewSpell);game.b.tick(0.28);snapshot("PreviewSpell");tap(.previewSpell)
        precondition(game.b.mp==mp && game.p.mastery.ranks[9]==0)
        precondition(game.p.mastery.slots[0]==3 && game.p.mastery.points==3)
        tap(.resume)
        game.b.load(2)
        let peak=game.b.gates.first{$0.to==3}!.foot
        game.b.x=peak.x-60;game.b.y=peak.y;game.b.cam=peak.x-game.mid;game.b.camY=peak.y-71
        snapshot("Summit")
        snapshot("Route") {
            game.fill(game.mid,300,game.w,600,0x0d162c)
            game.label("02    /    เนินกังหันลม",228,543,32,game.white)
            game.label("ระยะเดิน  ×3     •     ความสูง  ×4",game.w-275,542,23,game.gold)
            let scale=(game.w-100)/game.b.stage.width
            let ground=138.0
            game.box(game.mid,301,game.w-68,359,18,0x384f79,0x182542,0x536b90)
            game.fill(game.mid,ground,game.w-100,5,0x99ccb4)
            for item in game.b.ledges {
                let x=50+item.x*scale,y=ground+item.y*scale
                game.box(x,y,item.w*scale,7,3,0x9ee7c6,0x45a489)
            }
            for f in game.b.enemies {
                game.art("foe\(f.species)_0",50+f.home*scale,ground+f.base*scale+14,23)
            }
            for gate in game.b.gates {
                let x=50+gate.foot.x*scale,y=ground+gate.foot.y*scale
                let tint=gate.to==3 ? 0x50efff:0xfeafff
                game.light("ring",tint,x,y+19,32,1,0,1.4)
                game.light("sigil",tint,x,y+19,39,0.94)
                game.label("MAP "+gate.name,x,y+64,19,tint,true)
            }
            game.label("กว้าง \(Int(game.b.stage.width)) หน่วย",245,67,22,game.white)
            game.label("\(game.b.ledges.count) แท่น    •    จุดสูงสุด \(Int(game.b.stage.summit)) หน่วย",game.mid,67,22,game.blue)
            game.label("มอนสเตอร์ \(game.b.enemies.count) ตัว",game.w-211,67,22,game.white)
        }
        game.play(0)
        game.b.p.highest=50;game.b.p.level=77;game.b.load(10)
        game.b.p.worn=[Gear(slot:0,level:77,rarity:4)]
        game.b.p.looks.owned=[0,1,2,3,4,5,7,10]
        game.b.p.looks.wearing=[0,1,2]
        game.act(.menu(.bag));game.act(.fashion)
        game.act(.outfit(3));snapshot("Wardrobe")
        precondition(game.p.looks.wearing==[0,1,2])
        tap(.tryLook(4));snapshot("Mix")
        precondition(game.fitting.display(game.p).looks.wearing==[9,4,11])
        let beforePreview=game.b.age
        tap(.previewPose(.run));tap(.turnPreview)
        for _ in 0..<81 {game.b.tick(1.0/120)}
        snapshot("TryRun")
        precondition(game.fitting.facing == -1 && game.fitting.motion(game.b.clock,model:game.p).gait.weight==1)
        tap(.previewPose(.strike))
        for _ in 0..<46 {game.b.tick(1.0/120)}
        snapshot("TryStrike")
        precondition(game.fitting.motion(game.b.clock,model:game.p).attack != nil)
        precondition(game.b.age>beforePreview && game.p.looks.wearing==[0,1,2])
        precondition(store.load(0)?.looks.owned.contains(11)==false)
        tap(.clearPreview)
        precondition(game.fitting.display(game.p).looks==game.p.looks)
        tap(.tryLook(4));tap(.wearLook(4))
        precondition(store.load(0)?.looks.wearing==[0,4,2])
        game.act(.backToBag);game.act(.resume)
        precondition(game.b.screen == .field)
        game.b.use(-1)
        for _ in 0..<19 {game.b.tick(1.0/120)}
        snapshot("Flare")
        snapshot("Fittings") {
            game.fill(game.mid,300,game.w,600,0x2d3758)
            for j in 0...3 {
                var model=Profile(job:j)
                model.looks.owned=Set(0..<12)
                for fr in 0...3 {
                    model.looks.wearing=[fr*3,fr*3+1,fr*3+2]
                    game.avatar(model,150+Double(fr)*316,459-Double(j)*144,108,1,1,[HeroMotion(),.running(0.10),.running(0.39),HeroMotion(attack:0.46)][fr])
                }
            }
        }
        snapshot("Carry") {
            game.fill(game.mid,300,game.w,600,0x435577)
            for job in 0...3 {
                let model=Profile(job:job)
                for i in 0...1 {
                    let x=Double(job%2)*650+165+Double(i)*320,y=368-Double(job/2)*286
                    game.fill(x,y,320,1,0x8db8c4)
                    game.avatar(model,x,y,177,i==0 ? 1:-1)
                }
            }
        }
        snapshot("Swing") {
            game.fill(game.mid,300,game.w,600,0x13234d)
            for (n,t) in [0.20,0.33,0.40,0.45,0.59].enumerated() {
                for d in [-1.0,1] {
                    game.avatar(game.p,Double(n)*245+160-d*11, d==1 ? 326:50,99,d,1,HeroMotion(attack:t))
                }
            }
        }
        snapshot("Attack") {
            game.fill(game.mid,300,game.w,600,0x13234d)
            for (row,job) in [0,1,2,3].enumerated() {
                let profile=Profile(job:job)
                for col in 0..<6 {
                    let style:AttackStyle=job==3 ? (col<3 ? .nearCut:.farCut):(col<3 ? .slash:.thrust)
                    let t=job==2 ? [0,0.19,0.32,0.39,0.45,0.62][col]:[0.20,0.345,0.60,0.20,0.39,0.60][col]
                    let x=106+Double(col)*215,y=441-Double(row)*142
                    game.avatar(profile,x,y,78,1,1,HeroMotion(attack:t,style:style))
                }
            }
        }
        snapshot("Eyes") {
            game.fill(game.mid,300,game.w,600,0x283358)
            for (i,job) in [0,1,3].enumerated() {
                for n in 0...1 {
                    let x=216+Double(i)*427,y=450-Double(n)*300
                    let rig=RigPainter(game,x,y,498,1)
                    rig.part("unit\(job)_0",.zero,49)
                    if n==1 {rig.layer(.lids(job),.zero,49)}
                }
            }
        }
        snapshot("Bow") {
            game.fill(game.mid,300,game.w,600,0x243755)
            for i in 0..<5 {
                var model=Profile(job:2)
                model.worn=[Gear(slot:0,level:1+20*i,rarity:1)]
                for d in [-1.0,1] {
                    game.avatar(model,130+Double(i)*260-12*d,d>0 ? 325:38,205,d,1,HeroMotion(attack:0.39,style:.shoot))
                }
            }
        }
        for page in 0...2 {
            snapshot("Stride\(page)") {
                game.fill(game.mid,300,game.w,600,0x7190a6)
                for i in 0...9 where page*10+i<Species.all.count {
                    let id=page*10+i
                    let f=Foe(id,20,400,0,200)
                    for k in 0...3 {
                        let x=Double(i%2)*650+84+Double(k)*160,y=540-Double(i/2)*120
                        f.gait=Gait(phase:Double(k)/4,weight:k==0 ? 0:1)
                        if k==3 {f.strike=0.17}
                        game.b.age=Double(k)*0.1
                        game.creature(f,x,y-51,102)
                        game.fill(x,y-52,156,1,0xffffff)
                    }
                }
            }
        }
        snapshot("Royal") {
            game.fill(game.mid,300,game.w,600,0x131b38)
            for job in 0...3 {
                var model=Profile(job:job)
                for id in 0..<4 {
                    let g=Gear(slot:0,level:20+id*20,rarity:0,star:id%2==1,bossID:25+id)
                    model.worn=[g]
                    model.appearance=Appearance(hair:id,tone:job+3)
                    game.avatar(model,135+Double(id)*320,452-Double(job)*144,120)
                }
            }
        }
        snapshot("Run") {
            game.fill(game.mid,300,game.w,600,0x243755)
            for i in 0...15 {
                let x=148+Double(i%4)*315,y=460-Double(i/4)*147
                game.avatar(Profile(job:0),x,y,125,1,1,.running(Double(i)/16))
                game.fill(x,y,275,1,0x6699aa)
            }
        }
        var icons=Set<Int>(),motions=Set<Int>()
        snapshot("SkillCollection") {
            game.fill(game.mid,300,game.w,600,0x10162f)
            for job in 0...3 {
                let model=Profile(job:job)
                let y=521-Double(job)*147
                game.label(model.hero.hero,81,y+7,24,game.gold)
                for id in 0...11 {
                    let sk=model.skill(id)
                    let x=181+Double(id)*93+Double(id/3)*15
                    icons.insert(sk.icon)
                    game.skillIcon(sk,x,y+10,74)
                    game.label(sk.name,x,y-45,14,game.white,false,90)
                }
            }
        }
        snapshot("SpellCollection") {
            game.fill(game.mid,300,game.w,600,0x0e1029)
            for job in 0...3 {
                let model=Profile(job:job)
                for (col,id) in [3,6,7,9,10].enumerated() {
                    let sk=model.skill(id)
                    motions.insert(sk.spell!)
                    let x=Double(col)*256+138,y=498-Double(job)*144
                    game.box(x,y+19,246,138,15,0x242347,0x0f162c,0x384066)
                    let start=Joint(x-(sk.buff ? 0:35),y)
                    let end=Joint(x+(sk.buff ? 0:16),y)
                    var cast=Invocation(skill:sk,origin:start,target:end,dir:1)
                    cast.age=cast.duration*0.46
                    let heroShift=sk.buff ? 0.0:(sk.job==1 && sk.id==9 || sk.job==3 && sk.id==9 ? 18.0:6.0)
                    game.invocation(cast,start,end+Joint(0,heroShift),id==6 ? 0.195:0.32)
                    game.avatar(model,start.x,y-18,38)
                    game.label(sk.name,x,y-37,15,game.white,true)
                }
            }
        }
        precondition(icons.count==48 && motions.count==20)
        for job in 0...3 {
            snapshot("Hair\(job)") {
                game.fill(game.mid,300,game.w,600,0x293452)
                for n in Appearance.selectable {
                    var model=Profile(job:job)
                    model.worn=[]
                    model.appearance=Appearance(hair:n,tone:[0,4,8,2][job])
                    let x=Double(n%6)*212+119,y=455-Double(n/6)*148
                    game.avatar(model,x,y,130,job%2==0 ? 1:-1)
                    game.label(String(n),x-75,y+34,18,game.pale)
                }
            }
        }
        snapshot("OriginalStyles") {
            game.fill(game.mid,300,game.w,600,0x182339)
            for job in 0...3 {
                for i in 0...7 {
                    let x=Double(i)*158+93,y=436-Double(job)*141
                    var model=Profile(job:job)
                    model.worn=[];model.appearance=Appearance(hair:i%4,tone:4)
                    if i>=4 {model.looks.wearing[0]=job*3}
                    game.fill(x,y-2,148,1,0x53759f)
                    game.avatar(model,x,y,114,i<4 ? 1:-1)
                }
            }
        }
        snapshot("HatFit") {
            game.fill(game.mid,300,game.w,600,0x293452)
            for i in Appearance.selectable {
                var model=Profile(job:i%4)
                model.appearance=Appearance(hair:i,tone:4)
                model.worn=[]
                model.looks.wearing[0]=(i/3%4)*3
                game.avatar(model,Double(i%6)*212+119,432-Double(i/6)*140,114)
            }
        }
        for dir in [-1.0,1] {
            snapshot(dir>0 ? "AxiomHats":"AxiomHatsLeft") {
                game.fill(game.mid,300,game.w,600,0x293452)
                for i in Appearance.selectable {
                    var model=Profile(job:i%4)
                    model.appearance=Appearance(hair:i)
                    model.worn=[]
                    model.looks.wearing=[12,nil,14]
                    game.avatar(model,Double(i%6)*212+119,452-Double(i/6)*148,132,dir)
                }
            }
        }
        checkCrown(game)
        snapshot("AllEyes") {
            game.fill(game.mid,300,game.w,600,0x293452)
            for i in Appearance.selectable {
                let rig=RigPainter(game,Double(i%6)*212+119,516-Double(i/6)*147,217,1,1)
                let look=Appearance(hair:i,tone:4),mount=look.mount(game.paint.fetch(.head(look)))
                rig.layer(.head(look),.zero,mount.h,0,mount.u,mount.v)
                rig.layer(.lids(i),.zero,mount.h,0,mount.u,mount.v)
            }
        }
        for job in 0...3 {
            for n in Appearance.selectable {
                for hat in [nil,0,3,6,9,12] {
                    for dir in [-1.0,1] {
                        var model=Profile(job:job)
                        model.appearance=Appearance(hair:n,tone:4)
                        model.looks.wearing[0]=hat
                        var head:CGRect?,lids:CGRect?
                        game.draw={key,_,r,_,_,flip,_ in
                            if case .head(let option)=key {precondition(option.hair==n && flip==(dir<0));head=r}
                            if case .lids(let style)=key {precondition(style==n && flip==(dir<0));lids=r}
                        }
                        game.avatar(model,game.mid,210,110,dir,1,HeroMotion(attack:0.58,style:AttackStyle.slash.forJob(job)))
                        precondition(head != nil && (job==2 ? lids==nil:lids==head))
                    }
                }
            }
        }
        for job in 0...3 {
            for id in [3,6,7,9,10] {
                let skill=Profile(job:job).skill(id)
                for dir in [-1.0,1] {
                    for reduce in [false,true] {
                        game.b.p.reduced=reduce
                        var cast=Invocation(skill:skill,origin:Joint(650,274),target:Joint(650+dir*170,254),dir:dir)
                        var draws=0
                        game.draw={key,_,r,angle,alpha,_,_ in
                            precondition(r.midX.isFinite && r.midY.isFinite && angle.isFinite && alpha>0 && alpha<=1)
                            let asset=skill.wormhole ? "accretion":skill.meteor ? "spellMeteor":"spell"+String(job==3 && id==6 ? 18:skill.spell!)
                            if key == .art(asset) {draws+=1}
                        }
                        for n in 0...60 {
                            cast.age=cast.duration*Double(n)/60
                            game.invocation(cast,cast.origin,cast.target)
                        }
                        precondition(draws>(skill.meteor ? 20:30),"skill \(skill.name) frames \(draws)")
                    }
                }
            }
        }
        game.draw=nil
        print("48 distinct skill icons, 20 active effect keys, previews and 1056 hair/job/hat/direction poses passed.")
        print("Wardrobe, legacy save, boss loot, articulated rigs, left and right melee passed.")
        print("50 maps, 4 heroes, 25 species, 5 bosses, 3000 gear rolls, saves and render checks passed.")
    }
}

extension Checks {
    struct Part {
        let key:Ink, frame:CGRect, angle:Double, flip:Bool
    }
    // Check contact against the visible hair, including the open space inside
    // the crown. Merely overlapping the two texture rectangles allows a gap.
    static func checkCrown(_ game:Game) {
        defer {game.draw=nil}
        for n in Appearance.selectable {
            var model=Profile(job:n%4)
            model.appearance=Appearance(hair:n)
            let hair=game.paint.fetch(.head(model.appearance))
            let mask=canvas(Double(hair.width),Double(hair.height),1) {ctx,b in ctx.draw(hair,in:b)}
            let data=mask.dataProvider!.data!,pixels=CFDataGetBytePtr(data)!
            func verify(_ id:Int,_ draw:()->Void) {
                var head:Part?,hat:Part?
                game.draw={key,_,r,turn,_,flip,_ in
                    if case .head=key {head=Part(key:key,frame:r,angle:turn,flip:flip)}
                    if key == .art("look\(id)") {hat=Part(key:key,frame:r,angle:turn,flip:flip)}
                }
                draw()
                guard let h=head,let c=hat else {fatalError("Missing head or crown")}
                precondition(c.flip==h.flip && c.angle==h.angle)
                let delta=Joint(c.frame.midX-h.frame.midX,c.frame.midY-h.frame.midY).rotated(-h.angle)
                let scale=Double(mask.height)/h.frame.height
                // The inner band passes behind the jewel and above both temples.
                for u in [-0.18,0,0.18] {
                    let x=Int((h.frame.width/2+(h.flip ? -delta.x:delta.x)+u*c.frame.width)*scale)
                    let y=Int((h.frame.height/2-delta.y+0.10*c.frame.height)*scale)
                    precondition((0..<mask.width).contains(x) && (0..<mask.height).contains(y))
                    precondition(pixels[y*mask.bytesPerRow+x*4+3]>128,"Crown \(id) gap on style \(n), \(u)")
                }
                let eyeY=Double(Appearance.eyes[n].1)
                precondition((h.frame.height/2-delta.y+0.10*c.frame.height)*scale < eyeY-20)
            }
            for id in [0,3,6,9,12] {
                model.looks.wearing[0]=id
                verify(id) {game.hudHead(model,game.mid,300)}
                for dir in [-1.0,1] {
                    verify(id) {game.avatar(model,game.mid,210,110,dir)}
                    verify(id) {game.avatar(model,game.mid,210,110,dir,1,HeroMotion(attack:0.58,style:AttackStyle.slash.forJob(model.job)))}
                }
            }
        }
        print("All boss crowns, hair contact and eye clearance passed for all hairstyles in HUD, idle and attacks.")
    }
    static func checkRigs(_ game:Game) {
        let x0=game.mid, y0=215.0
        func close(_ x:Double,_ y:Double) {precondition(abs(x-y)<0.00001)}
        func measure(_ draw:()->Void)->[Part] {
            var parts=[Part]()
            game.draw={key,_,bounds,turn,_,flip,_ in
                switch key {
                case .art,.bow,.bossFace,.pauldron,.greave: parts.append(Part(key:key,frame:bounds,angle:turn,flip:flip))
                default:break
                }
            }
            draw();game.draw=nil
            return parts
        }
        // The overlapped ends must keep their centre but lose the square
        // corners that used to project past the bent knee.
        for job in 0..<4 {
            for part in ["Leg","Shin"] {
                let piece=game.paint.fetch(.art("starter\(job)"+part))
                let data=piece.dataProvider!.data!,pixels=CFDataGetBytePtr(data)!
                let y=part=="Shin" ? 2:piece.height-3
                func alpha(_ x:Int)->UInt8 {pixels[y*piece.bytesPerRow+x*4+3]}
                precondition(alpha(piece.width/2)>200)
                precondition(alpha(5)==0 && alpha(piece.width-6)==0)
            }
            let expected=[0,1,1,0][job]
            var player=Profile(job:job)
            precondition(player.appearance==Appearance(hair:expected))
            let id=UUID()
            for old in [2,3] {
                player.style=Appearance(hair:old,tone:6,photo:id)
                precondition(player.appearance==Appearance(hair:expected,photo:id))
            }
            let field=Battle(Profile(job:job))
            let baseSpeed=[315.0,295,330,330][job]
            close(field.p.speed,baseSpeed)
            close(DuelHero(field.p).speed,baseSpeed)
            var equipped=field.p
            let boots=Gear(slot:4,level:10,rarity:0)
            equipped.worn.append(boots)
            close(equipped.speed,baseSpeed+boots.speed)
            field.right=true
            for _ in 0..<60 {field.move(1.0/60)}
            let oldSpeed=field.p.speed*0.56
            close(field.vx,oldSpeed*1.4)
            let start=field.x
            // The hero moves, but a planted foot should stay at the same
            // world position, even when stride length increases at the cap.
            var plants=[Double?](repeating:nil,count:2),samples=0
            for _ in 0..<60 {
                field.move(1.0/60)
                let pose=HeroPose(job:job,motion:field.heroMotion)
                for (i,leg) in [pose.frontLeg,pose.rearLeg].enumerated() {
                    guard abs(leg.end.y-4.6)<1e-8 else {plants[i]=nil;continue}
                    let x=field.x+leg.end.x*HeroPose.height/100
                    if let previous=plants[i] {close(previous,x);samples+=1}
                    plants[i]=x
                }
            }
            precondition(samples>0)
            close(field.x-start,oldSpeed*1.4)
            var tips=[Joint](),wrists=[Joint](),second=[Joint]()
            for frame in 0...240 {
                let phase=Double(frame)/240
                let pose=HeroPose(job:job,motion:.running(phase))
                tips.append(pose.weaponTip)
                wrists.append(pose.palm)
                if job==3 {second.append(pose.rearArm.end)}
                let halfStep=HeroPose(job:job,motion:.running(phase+0.5))
                close(pose.rearLeg.end.x,halfStep.frontLeg.end.x)
                close(pose.rearLeg.end.y,halfStep.frontLeg.end.y)
                close(pose.rearLeg.lowerTurn,halfStep.frontLeg.lowerTurn)
                for (leg,offset) in [(pose.frontLeg,0.5),(pose.rearLeg,0.0)] {
                    let t=(phase+offset).truncatingRemainder(dividingBy:1)
                    precondition(leg.joint.y<pose.root.y-5 && leg.end.y<=10.001)
                    if t<=Gait.heroContact {
                        close(leg.end.y,4.6)
                        close(leg.end.x,-4+100*Gait.heroStride*(Gait.heroContact/2-t))
                    }
                }
            }
            for track in [tips,wrists,second] where !track.isEmpty {
                let xs=track.map(\.x),ys=track.map(\.y)
                precondition(xs.max()!-xs.min()!<2.8 && ys.max()!-ys.min()!<1.7)
            }
        }
        // Match the lower-leg centre to the boot opening in screen space,
        // including when the planted sole and the shin have different angles.
        for job in 0..<4 {
            let model=Profile(job:job)
            for i in 0...60 {
                let motion=i==0 ? HeroMotion():.running(Double(i)/60)
                for dir in [-1.0,1] {
                    let layers=measure {game.avatar(model,x0,y0,100,dir,1,motion)}
                    let skin=layers.filter{$0.key == .art("starterArm")}
                    let pose=HeroPose(job:job,motion:motion)
                    precondition(skin.count==2)
                    for (arm,bone) in zip(skin,[pose.shirtArm(near:false),pose.shirtArm(near:true)]) {
                        let elbow=Joint(arm.frame.midX,arm.frame.midY)+Joint(0,-0.32*arm.frame.height).rotated(arm.angle)
                        close(elbow.x,x0+dir*bone.joint.x)
                        close(elbow.y,y0+bone.joint.y)
                    }
                    let shins=layers.filter{$0.key == .art("starter\(job)Shin")}
                    let boots=layers.filter{$0.key == .art("starter\(job)Foot")}
                    precondition(shins.count==2 && boots.count==2)
                    if i>0 {
                        let next=HeroMotion.running(Double(i)/60+0.5)
                        let other=measure {game.avatar(model,x0,y0,100,dir,1,next)}.filter{$0.key == .art("starter\(job)Foot")}
                        // Compare the rendered toe, including the boot pivot and tilt.
                        func toe(_ foot:Part)->Joint {
                            Joint(foot.frame.midX,foot.frame.midY)+Joint(dir*foot.frame.width/2,0).rotated(foot.angle)
                        }
                        close((toe(boots[0])-toe(other[1])).length,0)
                    }
                    let sleeves=layers.indices.filter{layers[$0].key == .art("starter\(job)Sleeve")}
                    let gloves=layers.indices.filter{layers[$0].key == .art("starterGlove") || layers[$0].key == .art("starterPalm")}
                    precondition(gloves.count==2 && sleeves.count==2)
                    precondition(gloves[0]<sleeves[0] && gloves[1]<sleeves[1])
                    precondition(layers[gloves[0]].key == .art(job==3 ? "starterGlove":"starterPalm"))
                    precondition(layers[gloves[1]].key == .art("starterGlove"))
                    let shirt=layers.first{$0.key == .art("starter\(job)")}!
                    close(shirt.frame.height,42)
                    // Test the socket independently of the wrist and elbow.
                    let sleeve=layers[sleeves[1]]
                    let anchor=Joint(sleeve.frame.midX,sleeve.frame.midY)
                        + Joint(0,0.15*sleeve.frame.height).rotated(sleeve.angle)
                    let hole=pose.torso+Joint(-7.8,4.3).rotated(pose.lean)
                    close(anchor.x,x0+dir*hole.x)
                    close(anchor.y,y0+hole.y)
                    precondition(boots.allSatisfy{$0.frame.width<15})
                    for (shin,boot) in zip(shins,boots) {
                        let cuff=Joint(shin.frame.midX,shin.frame.midY)+Joint(0,-0.38*shin.frame.height).rotated(shin.angle)
                        let opening=Joint(boot.frame.midX,boot.frame.midY)+Joint(-dir*0.20*boot.frame.width,2.4-0.01*boot.frame.height).rotated(boot.angle)
                        close((cuff-opening).length,0)
                        if i==0 {precondition(abs(boot.frame.minY-y0)<0.1 && boot.angle==0)}
                    }
                }
            }
        }
        // In short sleeves the same shoulder and elbow must drive the fabric,
        // exposed skin and wrist, including a moving bow shoulder and a two-hand grip.
        for (job,style) in [(0,AttackStyle.slash),(0,.thrust),(1,.slash),(1,.thrust),(2,.shoot),(3,.nearCut),(3,.farCut)] {
            let model=Profile(job:job)
            for aim in (job==2 ? [-0.45,0,0.54]:[0]) {
                for running in [false,true] {
                    var previous=[Joint]()
                    for i in 0...240 {
                        let t=Double(i)/240
                        var motion=running ? HeroMotion.running(t):HeroMotion()
                        motion.attack=t;motion.style=style;motion.aim=aim
                        let pose=HeroPose(job:job,motion:motion,starter:true)
                        let arms=[pose.shirtArm(near:false),pose.shirtArm(near:true)]
                        if style == .thrust {
                            let arm=arms[1]
                            let elbow=(arm.joint-arm.start).rotated(-pose.lean)
                            // While pulling back to the belt, keep the elbow below
                            // the socket. The wrist must never pass through it.
                            if elbow.x<0 {precondition(elbow.y < -3)}
                            precondition((arm.end-arm.start).length>13)
                            if t==0 || t==1 || t==AttackStyle.contact {
                                let original=HeroPose(job:job,motion:motion)
                                close((pose.weaponTip-original.weaponTip).length,0)
                            }
                        }
                        for (side,arm) in arms.enumerated() {
                            let wrist=(side==0 ? pose.rearArm:pose.frontArm).end
                            close((wrist-arm.end).length,0)
                            close((arm.joint-arm.start).length,12.6)
                            close((arm.end-arm.joint).length,14.6)
                            if !previous.isEmpty {precondition((arm.joint-previous[side]).length<5)}
                        }
                        previous=arms.map(\.joint)
                        if i%4 != 0 {continue}
                        for dir in [-1.0,1] {
                            let layers=measure {game.avatar(model,x0,y0,100,dir,1,motion)}
                            let sleeves=layers.filter{$0.key == .art("starter\(job)Sleeve")}
                            let skin=layers.filter{$0.key == .art("starterArm")}
                            precondition(sleeves.count==2 && skin.count==2)
                            for (index,arm) in arms.enumerated() {
                                let sleeve=sleeves[index],upper=skin[index]
                                let anchor=Joint(sleeve.frame.midX,sleeve.frame.midY)+Joint(0,0.15*sleeve.frame.height).rotated(sleeve.angle)
                                let elbow=Joint(upper.frame.midX,upper.frame.midY)+Joint(0,-0.32*upper.frame.height).rotated(upper.angle)
                                close(anchor.x,x0+dir*arm.start.x);close(anchor.y,y0+arm.start.y)
                                close(elbow.x,x0+dir*arm.joint.x);close(elbow.y,y0+arm.joint.y)
                                close(sleeve.angle,dir*arm.upperTurn);close(upper.angle,sleeve.angle)
                            }
                            if job==2 && i==96 {precondition((arms[1].start-pose.torso).rotated(-pose.lean).x > -3)}
                            let forearms=layers.indices.filter{layers[$0].key == .art("starterForearm")}
                            precondition(forearms.count==(job==3 ? 0:1))
                            if let arm=forearms.first {
                                let shirt=layers.firstIndex{$0.key == .art("starter\(job)")}!
                                let palm=layers.firstIndex{$0.key == .art("starterPalm")}!
                                precondition(arm<shirt && (palm>shirt)==pose.braced)
                                precondition(layers[arm].frame==layers[palm].frame && layers[arm].angle==layers[palm].angle)
                            }
                        }
                    }
                }
            }
        }
        print("Short-sleeve shoulders, elbow continuity, mirrored grip and support-hand depth passed")
        // Compare draw calls by layer, since the far limb can share a texture
        // with the near one and have a different, fixed size.
        func verify(job:Int?=nil,glove:Ink?=nil,costume:Int?=nil,_ render:(Double,Double)->Void) {
            let idle=measure {render(0,1)}
            precondition(!idle.isEmpty)
            for i in 1...120 {
                let t=Double(i)/120
                let right=measure {render(t,1)}
                let left=measure {render(t,-1)}
                precondition(idle.count==right.count && idle.count==left.count)
                var expected=idle
                if let job=job,let glove=glove {
                    // Only the sword/staff supporting hand changes depth.
                    precondition(idle.filter{$0.key==glove}.count==(job==3 ? 2:1))
                    if job<2 && SwordGrip.support(t)>0.5 {
                        let offhand=expected.remove(at:expected.firstIndex{$0.key==glove}!)
                        expected.insert(offhand,at:costume==nil ? expected.count-1:expected.count)
                    }
                }
                if let costume {
                    let sleeve=Ink.art("dress\(costume)_sleeve")
                    let sleeves=right.indices.filter{right[$0].key == (costume==4 ? sleeve:.pauldron(sleeve))}
                    let hands=right.indices.filter{right[$0].key == .art("dress\(costume)_glove") || right[$0].key == .art("dress\(costume)_palm")}
                    precondition(sleeves.count==2 && hands.count==2)
                    for side in 0..<2 {
                        precondition(sleeves[side]<hands[side])
                        precondition(right[sleeves[side]].flip == (costume==4))
                    }
                }
                for k in expected.indices {
                    let a=right[k],b=left[k]
                    precondition(a.key==b.key && a.key==expected[k].key)
                    precondition(a.frame.size==expected[k].frame.size && b.frame.size==a.frame.size)
                    precondition(a.flip != b.flip)
                    close(a.frame.midX+b.frame.midX,x0*2)
                    close(a.frame.midY,b.frame.midY)
                    close(a.angle,-b.angle)
                }
            }
        }
        let time=game.b.age
        defer {game.b.age=time}
        for job in 0..<4 {
            for set in -1..<Wardrobe.colors.count {
                var p=Profile(job:job)
                if set>=0 {
                    p.looks.owned=Set(Wardrobe.names.indices)
                    p.looks.wearing=[set*3,set*3+1,set*3+2]
                }
                let glove=Regalia(p).glove(palm:job != 3)
                verify(job:job,glove:glove,costume:Regalia(p).costume) {t,dir in
                    var motion=t==0 ? HeroMotion():.running(t)
                    motion.airborne=t>0.75 ? sin((t-0.75)*4*Double.pi):0
                    if t>0 {motion.attack=t}
                    let pose=HeroPose(job:job,motion:motion)
                    for arm in [pose.frontArm,pose.rearArm] {
                        close((arm.start-arm.joint).length,14.6)
                        close((arm.end-arm.joint).length,17)
                    }
                    for leg in [pose.frontLeg,pose.rearLeg] {
                        close((leg.start-leg.joint).length,16.9)
                        close((leg.end-leg.joint).length,16.7)
                    }
                    if job==2 {close((pose.weaponTip-pose.nock).length,Bow.arrow)}
                    else {close((pose.weaponTip-pose.palm).length,pose.mount.reach)}
                    game.avatar(p,x0,y0,100,dir,1,motion)
                }
            }
        }
        for id in Species.all.indices {
            let f=Foe(id,60,400,0,200)
            verify {t,dir in
                f.face=dir
                f.gait=Gait(phase:t,weight:t>0 && Foe.strides[id] != nil ? 1:0)
                f.charge=0.4
                f.cast=t>0 && t<0.4 ? 0.4-t:0
                f.strike=t>=0.4 && t<0.68 ? 0.68-t:0
                game.b.age=t
                game.creature(f,x0,y0,f.info.size)
            }
        }
        // Count full steps, including wraps. Check both ankle targets so IK
        // cannot silently shorten a stride when movement buffs stack.
        for job in 0..<4 {
            let model=Profile(job:job),preview=FittingRoom(pose:.run)
            let speed=model.walkSpeed
            for fps in [30,60,120] {
                let dt=1/Double(fps)
                for v in [speed*0.5,speed,speed*2,speed*4] {
                    var gait=Gait(phase:0,weight:1),cycles=0.0
                    for _ in 0..<fps {
                        let before=gait.phase
                        gait.advanceHero(v*dt,dt)
                        cycles+=gait.phase-before+(gait.phase<before ? 1:0)
                        let pose=HeroPose(job:job,motion:HeroMotion(gait:gait))
                        for (leg,offset) in [(pose.frontLeg,0.5),(pose.rearLeg,0.0)] {
                            let goal=gait.heroFoot(offset)
                            close(leg.end.x,goal.x-4);close(leg.end.y,goal.y+4.6)
                            let t=(gait.phase+offset).truncatingRemainder(dividingBy:1)
                            if t<=gait.contact {
                                close(leg.end.y,4.6);close(leg.end.x+100*gait.cycle*t,12.5)
                            }
                        }
                    }
                    close(cycles,min(v/118.8,2.1))
                    if v==speed {
                        let sample=preview.motion(1,model:model).gait
                        close(sample.phase,gait.phase);close(sample.contact,gait.contact)
                    }
                    let stopped=gait.phase
                    for _ in 0..<fps {gait.advanceHero(0,dt)}
                    close(gait.phase,stopped);close(gait.weight,0)
                }
            }
        }
        var changing=Gait(phase:0.05,weight:1)
        for dx in [4.0,1.5,-1.5,-4.0] {
            let before=changing.heroFoot(0)
            changing.advanceHero(dx,1.0/120)
            close(changing.heroFoot(0).x+dx*100/108,before.x)
            close(changing.heroFoot(0).y,0)
        }
        print("Hero cadence, boosted contact and planted feet passed at 30, 60 and 120 FPS.")
        // The local displacement during stance cancels world travel.
        for (stride,contact) in Foe.strides.map({($0.value,Anatomy.all[$0.key] == .biped ? 0.51:0.55)}) {
            var gait=Gait(phase:0,weight:1)
            let length=100*stride
            let plant=gait.foot(0,length,contact,10)
            for n in 1...30 {
                let dx=contact*length/31
                gait.advance(dx,length,1.0/120)
                let p=gait.foot(0,length,contact,10)
                close(p.x+dx*Double(n),plant.x);close(p.y,0)
            }
        }
        // Check the actual IK endpoints, including the transitions to and
        // from a moving guard. A clamped arm must never slip along the hilt.
        for state in 0...3 {
            for phase in 0..<16 {
                var motion=state==0 ? HeroMotion():.running(Double(phase)/16)
                motion.airborne=state==2 ? 1:0
                motion.dash=state==3 ? 1:0
                for frame in 0...240 {
                    let t=Double(frame)/240
                    motion.attack=t
                    for action in [AttackStyle.slash,.thrust] {
                        motion.style=action
                        let p=HeroPose(job:0,motion:motion)
                        let mage=HeroPose(job:1,motion:motion)
                        precondition(p.frontArm.start==mage.frontArm.start && p.frontArm.joint==mage.frontArm.joint && p.palm==mage.palm)
                        precondition(p.braced==mage.braced)
                        precondition(p.rearArm.joint==mage.rearArm.joint && p.rearArm.end==mage.rearArm.end)
                        if action == .slash && (0.1...0.775).contains(t) || action == .thrust && (0.2...0.61).contains(t) {
                            close(p.weaponAngle,mage.weaponAngle)
                        }
                        close(p.guardAngle,mage.guardAngle)
                        let offset=(p.palm-p.rearArm.end).rotated(-p.weaponAngle)
                        if action == .slash {
                            precondition(offset.length>7)
                            if (0.10...0.775).contains(t) {
                                precondition(p.braced)
                                close(offset.x,8.6);close(offset.y,0)
                            }
                        } else {
                            precondition(!p.braced && offset.length>10)
                            let hilt=offset.x.clamped(-5,16)
                            precondition(hypot(offset.x-hilt,offset.y)>5)
                            if t==AttackStyle.contact {
                                precondition(p.rearArm.end.x<p.root.x && p.palm.x>p.root.x+30)
                            }
                        }
                    }
                }
            }
        }
        // Measure the final draw calls, including the image's own reflected
        // coordinate system for bows. Test every cosmetic tier in both directions.
        for motion in [HeroMotion(),.running(0.42),HeroMotion(attack:0.45),HeroMotion(airborne:1)] {
            let legacy=HeroPose(job:0,motion:motion)
            let plated=HeroPose(job:0,motion:motion,bladeArmor:true)
            for (a,b) in [(legacy.frontLeg,plated.frontLeg),(legacy.rearLeg,plated.rearLeg)] {
                precondition(a.end==b.end && a.joint==b.joint && a.start==b.start)
            }
            if motion.attack==nil && motion.airborne==0 && motion.gait.weight==0 {
                precondition(abs(plated.lean)<abs(legacy.lean) && abs(plated.head.x-plated.torso.x)<0.5)
            } else {precondition(plated.torso==legacy.torso && plated.palm==legacy.palm)}
        }
        for i in 0...120 {
            let t=Double(i)/120
            let near=HeroPose(job:3,motion:HeroMotion(attack:t,style:.nearCut)).frontArm
            let far=HeroPose(job:3,motion:HeroMotion(attack:t,style:.farCut)).rearArm
            let a=near.end-near.start,b=far.end-far.start
            precondition(a.x >= -7.1 && b.x>=0)
            if (0.2...0.72).contains(t) {close((a-b).length,0)}
        }
        let styles:[[AttackStyle]]=[[.slash,.thrust],[.slash,.thrust],[.shoot],[.nearCut,.farCut]]
        for job in 0..<4 {
            let idle=HeroPose(job:job,motion:HeroMotion())
            close(idle.weaponAngle*180/Double.pi,[-15.5,-11,-90,-22][job])
            // Across a full breath the left shin stays upright, the right
            // knee stays relaxed and both soles stay on the same ground line.
            for frame in 0..<120 {
                let time=Double(frame)*2*Double.pi/(1.10*120)
                let pose=HeroPose(job:job,motion:HeroMotion(idleTime:time))
                precondition((-2.3 ... -1.8).contains(pose.head.x-pose.root.x))
                let right=pose.frontLeg
                let bend=(right.upperTurn-right.lowerTurn)*180/Double.pi
                precondition((4...8).contains(bend))
                close((right.end-Joint(-13,4.6)).length,0)
                close((right.joint-idle.frontLeg.joint).length,0)
                let left=pose.rearLeg
                let leftBend=(left.upperTurn-left.lowerTurn)*180/Double.pi
                precondition((2...8).contains(leftBend) && abs(left.lowerTurn)<0.04)
                close((left.end-Joint(6,4.6)).length,0)
                close((left.joint-idle.rearLeg.joint).length,0)
            }
            // A relaxed hold keeps the fist ahead of the elbow without
            // changing the arm lengths or popping at the start of a swing.
            let arm=idle.frontArm
            let bend=arm.lowerTurn-arm.upperTurn
            precondition((0.60...0.80).contains(bend) && arm.end.x>arm.joint.x)
            for style in styles[job] {
                if style == .shoot {
                    // The legs follow locomotion only, including at the handoff
                    // to another shot or during the transition out of a stride.
                    let chained=AttackStep(.shoot,HeroMotion(attack:0.78,style:.shoot))
                    for i in 0...120 {
                        let t=Double(i)/120
                        for gait in [Gait(),Gait(phase:t,weight:0.5),Gait(phase:t,weight:1)] {
                            for air in [0.0,0.5,1] {
                                let standing=HeroMotion(gait:gait,airborne:air,idleTime:5*t)
                                let rest=HeroPose(job:job,motion:standing)
                                var shot=standing
                                shot.attack=t;shot.style=style;shot.aim=t-0.45;shot.previousStep=chained
                                let pose=HeroPose(job:job,motion:shot)
                                close(pose.heelRoll,0)
                                for (a,b) in [(pose.frontLeg,rest.frontLeg),(pose.rearLeg,rest.rearLeg)] {
                                    close((a.start-b.start).length,0)
                                    close((a.joint-b.joint).length,0)
                                    close((a.end-b.end).length,0)
                                }
                                if i==0 || i==120 {
                                    close((pose.head-rest.head).length,0)
                                    close((pose.palm-rest.palm).length,0)
                                    close((pose.rearArm.end-rest.rearArm.end).length,0)
                                    close(pose.weaponAngle,rest.weaponAngle)
                                }
                            }
                        }
                    }
                    continue
                }
                // Keep the follow-through and front leg. The back foot now pivots on its toe.
                let bottom=style.isCut ? Cut.bottom:AttackStyle.contact
                let hit=HeroPose(job:job,motion:HeroMotion(attack:bottom,style:style))
                close((hit.root-Joint(8,style.isCut ? 26.5:28)).length,0)
                let plantedToe=hit.frontLeg.end+AttackStep.toe.rotated(hit.heelRoll)
                close((plantedToe-Joint(-5.5,0)).length,0)
                let hitBend=hit.frontLeg.upperTurn-hit.frontLeg.lowerTurn
                precondition((0.68...0.85).contains(hitBend))
                close((hit.rearLeg.end-Joint(28,4.6)).length,0)
                var previous=hit,backLift=false,leadLift=false
                for i in 0...120 {
                    let t=Double(i)/120,clock=0.55+0.4*t
                    let pose=HeroPose(job:job,motion:HeroMotion(attack:t,style:style,idleTime:clock))
                    let toe=pose.frontLeg.end+AttackStep.toe.rotated(pose.heelRoll)
                    let bend=pose.frontLeg.upperTurn-pose.frontLeg.lowerTurn
                    precondition(toe.x >= -5.50001 && toe.y >= -1e-6 && bend<0.88)
                    if (0.20...bottom).contains(t) {close((toe-plantedToe).length,0)}
                    // Do not fold the knee again while collecting the back foot.
                    if t>=bottom {precondition(bend<hitBend+0.035)}
                    if t>=bottom {
                        let back=pose.frontLeg.end,lead=pose.rearLeg.end
                        close(min(back.y,lead.y),4.6)
                        precondition(back.x>=previous.frontLeg.end.x-1e-6 && lead.x<=previous.rearLeg.end.x+1e-6)
                        if back.y>4.7 {backLift=true;close(lead.x,hit.rearLeg.end.x)}
                        if lead.y>4.7 {leadLift=true;close(back.x,idle.frontLeg.end.x)}
                        for (leg,last) in [(pose.frontLeg,previous.frontLeg),(pose.rearLeg,previous.rearLeg)] {
                            close((leg.start-leg.joint).length,16.9)
                            close((leg.joint-leg.end).length,16.7)
                            precondition(leg.upperTurn>=leg.lowerTurn && (leg.joint-last.joint).length<1.3)
                            if i==120 {precondition((leg.joint-last.joint).length<0.1)}
                        }
                        previous=pose
                    }
                    if i==0 || i==120 {
                        let rest=HeroPose(job:job,motion:HeroMotion(idleTime:clock))
                        close((pose.root-rest.root).length,0)
                        close((pose.head-rest.head).length,0)
                        close(pose.lean,rest.lean)
                        close(pose.heelRoll,0)
                        for (a,b) in [(pose.frontLeg,rest.frontLeg),(pose.rearLeg,rest.rearLeg),
                                      (pose.frontArm,rest.frontArm),(pose.rearArm,rest.rearArm)] {
                            close((a.start-b.start).length,0)
                            close((a.joint-b.joint).length,0)
                            close((a.end-b.end).length,0)
                        }
                    }
                }
                precondition(backLift && leadLift)
            }
            let hand=idle.frontArm.end
            if job==2 {
                precondition(idle.palm==hand && idle.palm.x<idle.rearArm.end.x-16 && hand.y<26)
            } else {
                precondition(hand.x < -10 && (22...27).contains(hand.y))
            }
            if job==2 {
                close(idle.nock.x,idle.palm.x);close(idle.nock.y-idle.palm.y,Bow.depth)
            } else {precondition(idle.weaponTip.x>idle.palm.x && idle.weaponTip.y<idle.palm.y)}
            for style in styles[job] {
                var last=Double.infinity
                for i in 0...120 {
                    let t=Double(i)/120
                    let m=HeroMotion(attack:t,style:style)
                    let pose=HeroPose(job:job,motion:m)
                    let closed=style.isCut && t>=0.565 && t<0.72
                    precondition(pose.eyesClosed==closed)
                    if style.isCut && (0.20...0.565).contains(t) {
                        precondition(pose.weaponAngle<=last)
                        last=pose.weaponAngle
                    }
                    if style.isCut && (0.33...0.565).contains(t) && i>40 {
                        let prev=HeroPose(job:job,motion:HeroMotion(attack:t-1.0/120,style:style))
                        precondition(pose.weaponTip.y<prev.weaponTip.y)
                    }
                    for dir in [-1.0,1] {
                        var lids=false,ribbon=false,shaft=false
                        game.draw={key,_,r,angle,_,flip,_ in
                            switch key {
                            case .lids(let j):
                                precondition(j==Appearance.starter(job).hair && flip==(dir<0))
                                let look=Appearance(hair:j),m=look.mount(game.paint.fetch(Appearance.asset(j)))
                                let centre=pose.head+Joint((0.5-m.u)*r.width,(0.5-m.v)*r.height).rotated(pose.headTurn)
                                close(r.midX,x0+dir*centre.x);close(r.midY,y0+centre.y)
                                close(angle,dir*pose.headTurn);lids=true
                            case .flare(let name,_) where name.hasPrefix("cut"):
                                close(r.midX,x0+dir*pose.palm.x);close(r.midY,y0+pose.palm.y)
                                close(angle,dir*pose.weaponAngle)
                                precondition(flip==(dir<0));ribbon=true
                            case .shaft:
                                let tail=Joint(r.midX,r.midY)-Joint(dir*r.width/2,0).rotated(angle)
                                close(tail.x,x0+dir*pose.nock.x);close(tail.y,y0+pose.nock.y)
                                close(angle,dir*pose.weaponAngle);shaft=true
                            default:break
                            }
                        }
                        game.avatar(Profile(job:job),x0,y0,100,dir,1,m)
                        game.draw=nil
                        precondition(lids==closed && ribbon==((pose.slash?.light ?? 0)>0.005))
                        precondition(shaft==(style == .shoot && t>0.07 && t<0.45))
                    }
                }
                let wind=HeroPose(job:job,motion:HeroMotion(attack:0.20,style:style))
                let hit=HeroPose(job:job,motion:HeroMotion(attack:AttackStyle.contact,style:style))
                let low=HeroPose(job:job,motion:HeroMotion(attack:0.60,style:style))
                close(hit.weaponAngle,0)
                if style.isCut {
                    let top=HeroPose(job:job,motion:HeroMotion(attack:0.33,style:style))
                    precondition(top.weaponTip.y>100 && wind.weaponTip.x<wind.palm.x)
                    precondition(low.weaponTip.y<hand.y && low.eyesClosed)
                } else if style == .thrust {
                    close(wind.weaponAngle,0)
                    precondition(hit.weaponTip.x>wind.weaponTip.x+45 && hit.thrustLight>0.9)
                } else {
                    for a in [-0.45,0,0.54] {
                        let draw=HeroPose(job:job,motion:HeroMotion(attack:0.40,style:.shoot,aim:a))
                        close((draw.nock-draw.rearArm.end).length,0)
                        precondition(draw.palm==draw.frontArm.end && draw.palm.x>draw.rearArm.end.x)
                        precondition(hit.palm==hit.frontArm.end && (hit.nock-hit.rearArm.end).length>14)
                        close(draw.weaponAngle,a)
                        let pull=(draw.nock-draw.palm).rotated(-a)
                        close(pull.x,-35);close(pull.y,Bow.arrowRest)
                        close(hit.nock.x-hit.palm.x,-Bow.depth)
                        close(hit.nock.y-hit.palm.y,Bow.arrowRest)
                    }
                }
                for tier in 0..<10 {
                    var model=Profile(job:job)
                    model.worn=[Gear(slot:0,level:tier*10+1,rarity:0)]
                    for dir in [-1.0,1] {
                        for t in [0.0,0.20,0.33,0.45,0.565,1] {
                            let motion=HeroMotion(attack:t,style:style,aim:0.26)
                            let pose=HeroPose(job:job,motion:motion,tier:tier,starter:true)
                            let layers=measure {game.avatar(model,x0,y0,100,dir,1,motion)}
                            let weapons=layers.filter { part in
                                if case .bow=part.key {return true}
                                if case .art(let key)=part.key {return key.hasPrefix("arms") || key.hasPrefix("sword")}
                                return false
                            }
                            precondition(weapons.count==(job==3 ? 2:1))
                            if job<2 {
                                let blade=layers.firstIndex{$0.key==weapons[0].key}!
                                let gloves=layers.indices.filter{layers[$0].key == .art("starterGlove") || layers[$0].key == .art("starterPalm")}
                                let braced=style == .slash && (0.10...0.775).contains(t)
                                precondition(gloves.count==2 && gloves.filter{$0>blade}.count==(braced ? 2:1))
                                for (i,layer) in gloves.enumerated() {
                                    let part=layers[layer]
                                    let arm=(i==0)==braced ? pose.frontArm:pose.rearArm
                                    let isPalm=part.key == .art("starterPalm")
                                    precondition(isPalm==(arm.end==pose.rearArm.end))
                                    let grip=Joint(isPalm ? 0:dir*0.05*part.frame.width,-0.335*part.frame.height).rotated(part.angle)
                                    close(part.frame.midX+grip.x,x0+dir*arm.end.x)
                                    close(part.frame.midY+grip.y,y0+arm.end.y)
                                }
                            }
                            for (index,part) in weapons.enumerated() {
                                let w=part.frame.width,h=part.frame.height
                                let near=index==weapons.count-1
                                let wrist=(near ? pose.frontArm:pose.rearArm).end
                                let grip:Joint
                                if case .bow(let id)=part.key {
                                    precondition(id==5+tier/2 && part.flip==(dir>0))
                                    let bow=Bow.types[tier/2]
                                    grip=Joint(-dir*(bow.grip.x*h/164-w/2),bow.grip.y*h/164-h/2)
                                    close(part.angle,dir*(pose.weaponAngle-bow.axis))
                                    for pt in [bow.lower,bow.upper] {
                                        let tip=Joint(-dir*(pt.x*h/164-w/2),pt.y*h/164-h/2)-grip
                                        let aligned=tip.rotated(part.angle-dir*pose.weaponAngle)
                                        close(aligned.x,-dir*Bow.depth);close(abs(aligned.y),bow.halfSpan)
                                    }
                                } else {
                                    let mount=pose.mount
                                    grip=Joint(dir*(mount.gripX-0.5)*w,(mount.gripY-0.5)*h)
                                    close(part.angle,dir*(pose.angle(near:near)-mount.axis))
                                    precondition(part.flip==(dir<0))
                                }
                                let offset=grip.rotated(part.angle)
                                close(part.frame.midX+offset.x,x0+dir*wrist.x)
                                close(part.frame.midY+offset.y,y0+wrist.y)
                            }
                        }
                    }
                }
            }
        }
        for job in [1,2] {
            for dir in [-1.0,1] {
                let b=Battle(Profile(job:job))
                b.x=800
                let foe=Foe(2,35,800+dir*330,0,300)
                b.enemies=[foe];b.face=dir;b.use(-1)
                let kind:VFX=job==1 ? .star:.arrow
                precondition(!b.effects.contains{$0.kind==kind})
                for _ in 0..<40 {
                    b.tick(1.0/120)
                    if b.effects.contains(where:{$0.kind==kind}) {break}
                }
                let projectile=b.effects.first{$0.kind==kind}!
                let tip=HeroPose(job:job,motion:b.heroMotion).weaponTip
                close(projectile.x,b.x+dir*tip.x*HeroPose.height/100)
                close(projectile.y,b.y+tip.y*HeroPose.height/100)
                precondition(projectile.vx*dir>0 && abs(b.swingProgress-AttackStyle.contact)<0.03)
            }
        }
        for dir in [-1.0,1] {
            let b=Battle(Profile(job:2),seed:11)
            b.x=800
            b.face=dir;b.enemies=[Foe(2,35,800+dir*12,0,300)]
            b.use(-1)
            for _ in 0..<19 {b.tick(1.0/120)}
            let arrow=b.effects.first{$0.kind == .arrow}!
            precondition(arrow.vx*dir>0)
            let m=HeroMotion(attack:0.52,style:.shoot)
            var released=false
            game.draw={key,_,frame,_,_,flip,_ in
                if case .shaft=key {
                    precondition((frame.midX-x0)*dir>40 && flip==(dir<0))
                    released=true
                }
            }
            game.previewAvatar(b.p,x0,y0,106,dir,m)
            game.draw=nil
            precondition(released)
        }
        print("Point-blank shots and fitting room arrow flight passed in both directions.")
        print("Two-handed sword cuts and one-handed lunges passed while standing, running, jumping and dashing.")
        print("Base SPD, duel SPD, boots and archer leg invariance across aim, stride and air blends passed.")
        print("Low guard, overhead cut, 10 gear tiers, mirrored grips and ranged release passed.")
        print("Thrust reach, alternating hands, bowstring tips, arrow nock, eye timing and VFX alignment passed.")
        print("Rigid layers and mirrors passed for 4 jobs × 6 looks and 30 foes at 120 samples each.")
        print("Foot contact, segment lengths, weapon grips and left/right slash angles passed.")
    }
}
