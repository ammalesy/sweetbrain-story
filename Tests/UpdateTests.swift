import Foundation
import CoreGraphics
import ImageIO

@main struct UpdateTests {
    static let tako=MonsterCard.takomaru,tele=Skill.teleport
    static func sample(_ job:Int,_ stars:Int=1)->Profile {
        var p=Profile(job:job)
        p.nickname="Nui";p.lessons=LessonRecord(muted:true)
        p.level=100;p.unlockedClass=3;p.mastery.level=120
        for id in [1,2,3,6,9] {p.mastery.learn(id,base:100)}
        for _ in 0..<15 {p.book.collect(tako,MonsterCard(id:tako).minimum)}
        for _ in 1..<stars {precondition(p.book.upgrade(tako))}
        precondition(p.book.toggle(tako) && p.valid && p.teleportRank==stars)
        return p
    }
    static func slots() throws {
        for job in 0...3 {
            var p=sample(job)
            for old in [[0,1,2,3],[6,1,2,3],[2,0,-1,-1]] {
                p.mastery.slots=old
                let saved=try JSONEncoder().encode(p)
                let hero=try JSONDecoder().decode(Profile.self,from:saved)
                precondition(hero.valid && hero.mastery.slots==old+[old.contains(0) ? -1:0])
            }
            p=sample(job)
            let full=p.mastery.slots
            p.bindSkill(tele,to:0);precondition(p.mastery.slots==full)
            for slot in 0..<5 {
                p.bindSkill(0,to:slot)
                precondition(p.mastery.slots[slot]==0 && p.mastery.slots.filter{$0==0}.count==1 && p.valid)
            }
            for rank in 1...5 {
                let cool=7-Double(rank-1)*0.5
                for direction in [-1.0,1] {
                    let slot=direction<0 ? 4:0
                    p=sample(job,rank)
                    p.bindSkill(tele,to:4);p.bindSkill(tele,to:slot)
                    let b=Battle(p)
                    b.x=2500;b.y=220;b.grounded=false;b.face=direction;b.viewWidth=1300;b.mp=0
                    b.activate(slot)
                    precondition(abs(b.x-2500-direction*910)<0.001 && b.y==220 && b.mp==0)
                    precondition(b.remaining(tele)==cool && b.p.valid)
                    let position=b.x
                    b.p.book.toggle(tako)
                    precondition(b.slotID(slot) == -1 && b.p.valid && b.p.mastery.slots[slot] == -1)
                    b.timers(0.25);b.cast(tele)
                    precondition(b.x==position && b.remaining(tele)==cool-0.25)
                    b.p.book.toggle(tako);precondition(b.slotID(slot) == -1)
                    b.p.bindSkill(tele,to:slot)
                    b.cast(tele);precondition(b.x==position)
                    b.timers(cool-0.25)
                    b.x=direction>0 ? b.stage.width-50:50;b.cast(tele)
                    precondition(b.x==(direction>0 ? b.stage.width-38:38))
                    b.timers(cool);b.cast(tele);precondition(b.remaining(tele)==0)
                }
            }
        }
        print("4 jobs: legacy migration, exactly one movable basic, 5 ranks, both directions, map limits and cooldown across deactivation passed")
    }
    static func descent() {
        var hero=sample(0)
        hero.highest=50
        let b=Battle(hero)
        var cases=0,gaps=0
        for map in 1...50 {
            b.load(map)
            for ledge in b.ledges {
                let lower=b.ledges.filter{$0.y<ledge.y}
                let nextRow=lower.map{$0.y}.max() ?? 0
                for fraction in [-0.499,0,0.499] {
                    let start=ledge.x+fraction*ledge.w
                    let target=lower.filter{$0.supports(start)}.map{$0.y}.max() ?? 0
                    if target<nextRow {gaps+=1}
                    b.x=start;b.y=ledge.y;b.grounded=true
                    b.left=fraction<0;b.right=fraction>0
                    b.vx=315;b.vy=0;b.buffer=0.1;b.descend()
                    precondition(!b.grounded && b.buffer==0)
                    for frame in 1...240 {
                        if frame==6 {b.descend()}
                        let prev=b.y
                        b.move(1/120.0)
                        precondition(b.x==start && b.vx==0 && b.y<prev,"map \(map) moved sideways \(start) -> \(b.x)")
                        if b.grounded {break}
                    }
                    precondition(b.grounded && b.y==target,"map \(map) y \(ledge.y) got \(b.y) expected \(target)")
                    cases+=1
                }
            }
        }
        precondition(gaps>0 && gaps<cases)
        b.release()
        b.y=0;b.descend();precondition(b.grounded && b.y==0)
        b.x=b.ledges[0].x;b.y=b.ledges[0].y;b.toggleHunt();b.descend()
        precondition(!b.autoWalk)
        b.move(1/60.0);b.jump();b.move(1/60.0);precondition(b.vy>0)
        // The next platform starts at x=500. A small gap must never pull
        // the player sideways. A second tap in midair cannot skip the landing.
        b.ledges=[Ledge(x:500,y:450,w:300),Ledge(x:600,y:300,w:200),Ledge(x:500,y:150,w:200)]
        for hz in [30.0,60,120] {
            for x in [390.0,499.99,500,620] {
                b.x=x;b.y=450;b.vy=0;b.grounded=true;b.right=true;b.dash=0.1;b.descend()
                for _ in 0..<120 where !b.grounded {
                    b.descend();b.move(1/hz)
                    precondition(b.x==x)
                }
                precondition(b.grounded && b.y==(x>=500 ? 300:x>=400 ? 150:0))
                b.move(1/hz);precondition(b.x>x)
            }
        }
        print("\(cases) vertical drops on all 50 maps including \(gaps) gaps, no drift, held directions, edge contact, 30/60/120 Hz, ground, repeated taps, AUTO and interruption passed")
    }
    static func motion() {
        for job in 0...3 {
            let b=Battle(sample(job));b.enemies=[]
            let rest=HeroPose(job:job,motion:b.heroMotion)
            var blink=false
            for frame in 0..<610 {
                b.tick(1/120.0)
                if b.heroMotion.blinkEyes {blink=true}
                if frame==80 {
                    let now=HeroPose(job:job,motion:b.heroMotion)
                    precondition(now.head != rest.head && (now.frontLeg.end-rest.frontLeg.end).length<0.001)
                }
            }
            precondition(blink)
            for contact in [false,true] {
                b.hurt(2,0,contact:contact)
                let hp=b.hp
                precondition(b.inv==1 && b.blink==1 && HeroPose(job:job,motion:b.heroMotion).eyesClosed)
                for _ in 1...119 {
                    b.tick(1/120.0);b.hurt(2,0,contact:!contact)
                    precondition(b.hp==hp && b.inv>0)
                }
                b.tick(1/120.0)
                precondition(b.inv==0 && b.heroOpacity==1)
            }
        }
        print("Planted idle, blink, pain and 120 Hz one-second immunity from both hit types passed")
    }
    static func snapshot(_ g:Game,_ name:String,_ body:()->Void) {
        let image=canvas(g.w,600,1.4) {ctx,_ in
            g.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            body();g.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
    static func staffs(_ g:Game) {
        let measurements=WeaponMount.Staff.designs
        let poses:[HeroMotion]=[HeroMotion(),.running(0.35),HeroMotion(airborne:1),
                               HeroMotion(attack:0.45,style:.thrust),HeroMotion(attack:0.565,style:.slash)]
        let transitions:[HeroMotion]=[AttackStyle.slash,.thrust].flatMap { style -> [HeroMotion] in
            [0.1,0.85,1.0].map {HeroMotion(attack:$0,style:style)}
        }
        let samples=poses+transitions+[HeroMotion(attack:AttackStyle.contact,style:.slash)]
        let idle=(0..<32).map {HeroMotion(idleTime:Double($0)*0.18)}
        let running=(0..<32).map {HeroMotion.running(Double($0)/32)}
        var model=sample(1)
        var count=0
        for tier in 0..<10 {
            let layout=measurements[tier/2]
            let unit=61/layout.source.y
            let raw=(layout.focus-layout.grip).length*unit
            let priorOffset=[51.0,52,45.5,61,55][tier/2]
            let expectedReach=raw+(WeaponMount.Staff.extra-priorOffset+8)*unit
            let focus=layout.focus+layout.extensionVector
            let name="arms\(tier/2)"
            // A rim may extend slightly past the foot line. Check the downward
            // pitch and focus independently of decorative pixels.
            let texture=g.paint.fetch(.art(name))
            let data=texture.dataProvider!.data!
            let bytes=CFDataGetBytePtr(data)!
            var rim=[Joint]()
            for x in 0..<texture.width {
                for y in (0..<texture.height).reversed() where bytes[y*texture.bytesPerRow+x*4+3]>96 {
                    rim.append(Joint(Double(x)+0.5,Double(texture.height-y)-0.5))
                    break
                }
            }
            for m in idle {
                let pose=HeroPose(job:1,motion:m,tier:tier)
                let sword=HeroPose(job:0,motion:m,tier:tier)
                let hand=Joint(pose.mount.gripX*layout.size.x,pose.mount.gripY*layout.size.y)
                let low=pose.palm.y+rim.map {($0-hand).rotated(pose.weaponAngle-layout.axis).y*unit}.min()!
                let target=pose.palm+Joint(expectedReach,0).rotated(pose.weaponAngle)
                precondition(pose.weaponAngle < -0.1 && pose.weaponTip.y>0 && sword.weaponTip.y>0)
                precondition(low >= -5,"\(name) unexpected rim height \(low)")
                precondition((pose.weaponTip-target).length<0.001)
            }
            for m in idle+running+samples {
                let pose=HeroPose(job:1,motion:m,tier:tier)
                let sword=HeroPose(job:0,motion:m,tier:tier)
                precondition(pose.guardAngle==sword.guardAngle)
                precondition(pose.frontArm.start==sword.frontArm.start && pose.frontArm.joint==sword.frontArm.joint)
                precondition(pose.palm==sword.palm && pose.rearArm.end==sword.rearArm.end)
                precondition(pose.rearArm.joint==sword.rearArm.joint)
                precondition(abs(pose.mount.reach-expectedReach)<0.001)
            }
            for boss in [nil,25,26,27,28,29] as [Int?] {
                for star in [false,true] {
                    let item=Gear(slot:0,level:1+tier*10,rarity:0,star:star,bossID:boss)
                    let key=item.texture(name)
                    let im=g.paint.fetch(key)
                    let size=item.royal ? Joint(200,418):layout.size
                    let orb=item.royal ? Joint(100,351):focus
                    let axis=item.royal ? Double.pi/2:layout.axis
                    precondition(Double(im.width)==size.x && Double(im.height)==size.y)
                    model.worn=[item]
                    let rest=HeroPose(job:1,motion:HeroMotion(),tier:tier,royal:item.royal).mount
                    for style in [AttackStyle.slash,.thrust] {
                        for frame in 0...120 {
                            let motion=HeroMotion(attack:Double(frame)/120,style:style)
                            let mount=HeroPose(job:1,motion:motion,tier:tier,royal:item.royal).mount
                            precondition(mount.gripX==rest.gripX && mount.gripY==rest.gripY && mount.reach==rest.reach)
                        }
                    }
                    for motion in samples {
                        let pose=HeroPose(job:1,motion:motion,tier:tier,royal:item.royal)
                        let mount=pose.mount
                        for sign in [-1.0,1] {
                            var found=0
                            g.draw={ink,_,rect,rotation,_,flip,_ in
                                guard ink==key else {return}
                                let grip=Joint(sign*(mount.gripX-0.5)*rect.width,(mount.gripY-0.5)*rect.height)
                                let center=Joint(rect.midX,rect.midY)
                                let wrist=center+grip.rotated(rotation)
                                let gem=center+Joint(sign*(orb.x-size.x/2),orb.y-size.y/2).rotated(rotation)*(mount.height/size.y)
                                precondition(abs(rotation+sign*axis-sign*pose.weaponAngle)<0.001)
                                precondition(flip==(sign<0) && abs(rect.height-mount.height)<0.001)
                                precondition((wrist-Joint(400+sign*pose.palm.x,100+pose.palm.y)).length<0.001)
                                precondition((gem-Joint(400+sign*pose.weaponTip.x,100+pose.weaponTip.y)).length<0.001)
                                found+=1
                            }
                            g.avatar(model,400,100,100,sign,1,motion)
                            g.draw=nil
                            precondition(found==1);count+=1
                        }
                    }
                }
            }
        }
        snapshot(g,"StaffLengths") {
            g.box(650,300,1300,600,0,0x394677,0x161831)
            for (index,motion) in poses.enumerated() {
                let y=Double(4-index)*120+14
                g.box(650,y-2,1290,2,0,0x7684ad,0x7684ad)
                for i in 0..<5 {
                    let item=Gear(slot:0,level:i*20+1,rarity:0,star:index==1 || index==4,bossID:index>=3 ? 25+i%4:nil)
                    model.worn=[item]
                    let x=Double(i)*256+65
                    g.avatar(model,x,y,98,1,1,motion)
                    g.picture(item,x+153,y+54,76)
                }
            }
        }
        print("\(count) staff poses passed for 10 equipment tiers, normal, star and 5 boss finishes, mirrored sword angles, grips and spell origins")
    }
    static func bowHands(_ g:Game) {
        var count=0
        for i in 0...120 {
            let phase=Double(i)/120
            for motion in [HeroMotion(idleTime:phase*6),.running(phase),HeroMotion(airborne:1)] {
                let pose=HeroPose(job:2,motion:motion)
                precondition(pose.weaponAngle == -Double.pi/2 && pose.palm==pose.frontArm.end)
                let shoulder=(pose.frontArm.start-pose.torso).rotated(-pose.lean)
                precondition((shoulder-Joint(-9.6,7.9)).length<0.01)
                let hand=pose.palm-pose.frontArm.start
                let free=pose.rearArm.end-pose.rearArm.start
                precondition(abs(hand.x)<=10.001 && hand.y < -22)
                precondition(abs(free.x)<=15.001 && free.y < -22)
                precondition(pose.palm.x<pose.rearArm.end.x && abs(pose.nock.x-pose.palm.x)<0.001)
                if motion.gait.weight==0 && motion.airborne==0 {
                    precondition((hand-Joint(4.25,-29.1)).length<0.001)
                }
            }
        }
        for angle in [-0.45,0,0.54] {
            for i in 0...120 {
                let t=Double(i)/120
                for var motion in [HeroMotion(),HeroMotion.running(t),HeroMotion(airborne:1)] {
                    motion.attack=t;motion.aim=angle;motion.style = .shoot
                    let pose=HeroPose(job:2,motion:motion)
                    precondition(!pose.rearActive && pose.palm==pose.frontArm.end)
                    if (0.16...0.405).contains(t) {
                        precondition((pose.palm-pose.nock).length>=Bow.depth)
                        precondition((pose.nock-pose.rearArm.end).length<0.001,"draw at \(t) angle \(angle)")
                    }
                    if t==AttackStyle.contact {
                        precondition((pose.nock-pose.rearArm.end).length>14 && pose.arrowAlpha==0)
                        precondition(abs(pose.weaponAngle-angle)<0.001)
                    }
                    count+=1
                }
            }
        }
        // Check the actual curved tips, which can extend below the string.
        for (i,bow) in (Bow.types+[Bow.royal]).enumerated() {
            let gear=Gear(slot:0,level:1,rarity:0,bossID:i==Bow.types.count ? 28:nil)
            let im=g.paint.fetch(gear.texture("arms\(bow.asset)",bow.asset))
            let data=im.dataProvider!.data!,bytes=CFDataGetBytePtr(data)!
            var rim=[Joint]()
            for x in 0..<im.width {
                // Either end of the column can be lowest as the sprite rolls.
                let covered=(0..<im.height).filter{bytes[$0*im.bytesPerRow+4*x+3]>96}
                guard let top=covered.first,let bottom=covered.last else {continue}
                for y in [top,bottom] {
                    let delta=Joint(Double(x)+0.5,Double(im.height-y)-0.5)-bow.grip
                    rim.append(Joint(-delta.x,delta.y).rotated(-bow.axis)*(Bow.height/164))
                }
            }
            precondition(!rim.isEmpty)
            for step in 0...120 {
                let t=Double(step)/120
                for aim in [-0.45,-0.22,-0.15,0,0.54] {
                    var motion=HeroMotion.running(t)
                    motion.aim=aim
                    for attack in [nil,t,AttackStyle.contact] {
                        motion.attack=attack
                        let p=HeroPose(job:2,motion:motion,tier:2*min(i,4),royal:gear.royal)
                        let low=rim.map{$0.rotated(p.weaponAngle).y}.min()!+p.palm.y
                        precondition(low>0,"Bow \(bow.asset) clearance \(low) at \(t), \(aim)")
                    }
                }
            }
        }
        // Exercise the class-4 armor and costume cuffs as well as the
        // plain outfit. The string must never paint across the gripping arm.
        for look in -1...Wardrobe.colors.count {
            var archer=look<0 ? Profile(job:2):sample(2)
            if look>0 {let k=look-1;archer.looks.wearing=[k*3,k*3+1,k*3+2]}
            let outfit=Regalia(archer)
            let cuff=outfit.glove(palm:false),palm=outfit.glove(palm:true)
            precondition(cuff != palm)
            let sleeve=outfit.armorSet.map{Ink.art($0+"Sleeve")} ?? outfit.limb(outfit.starter ? outfit.torso+"Sleeve":outfit.costume.map{"dress\($0)_sleeve"} ?? "unit2_2")
            let string=Ink.panel(4,4,0,0xfff7ca,0x97ffe7,-1)
            for i in 0..<5 {
                archer.worn=[Gear(slot:0,level:i*20+1,rarity:0)]
                for dir in [-1.0,1] {
                    for m in [HeroMotion(),.running(0.415),HeroMotion(airborne:1),HeroMotion(attack:0.40),HeroMotion(attack:0.88)] {
                        var keys=[Ink]()
                        g.draw={k,_,_,_,_,_,_ in keys.append(k)}
                        g.avatar(archer,400,100,100,dir,1,m)
                        g.draw=nil
                        let gloves=keys.indices.filter{keys[$0]==cuff || keys[$0]==palm}
                        let arms=keys.indices.filter{keys[$0]==(outfit.openCuff && !outfit.starter ? .pauldron(sleeve):sleeve)}
                        let strings=keys.indices.filter{keys[$0]==string}
                        let chest=keys.firstIndex(of:.art(outfit.torso))!
                        let bow=keys.firstIndex(of:.bow(i+5))!
                        precondition(arms.count==2 && gloves.count==2 && strings.count==2)
                        precondition(arms[0]<chest && gloves[0]<chest && strings[1]<bow && bow<gloves[1])
                        precondition(chest<arms[1])
                        for i in 0..<2 {
                            precondition((arms[i]<gloves[i]) == (outfit.costume != nil))
                        }
                        precondition(keys[gloves[0]]==palm && keys[gloves[1]]==cuff)
                        let head=keys.firstIndex(of:.head(archer.appearance))!
                        precondition(head<strings[0] && head<bow)
                        if m.attack==0.40 {
                            let shaft=keys.firstIndex(of:.shaft)!
                            precondition(bow<shaft && shaft<gloves[1])
                        }
                    }
                }
            }
        }
        snapshot(g,"BowHands") {
            g.box(650,300,1300,600,0,0x394677,0x161831)
            for row in 0..<3 {
                var model=sample(2)
                model.worn=[Gear(slot:0,level:1+row*40,rarity:0,star:row==2,bossID:row==1 ? 26:nil)]
                let sign=row==1 ? -1.0:1.0
                let angles=[0.0,0.0,0.22]
                for (i,t) in [0.0,0.10,0.20,0.40,0.45,0.90].enumerated() {
                    let pose=HeroMotion(attack:t,style:.shoot,aim:angles[row])
                    g.avatar(model,108+216*Double(i),Double(2-row)*200+22,155,sign,1,pose)
                }
            }
        }
        print("\(count) bow samples passed: horizontal carry, centred grip, relaxed free arm, arrow draw and tip clearance")
    }
    static func dashArt(_ g:Game) {
        let original=g.b
        defer {g.b=original;g.draw=nil}
        for job in 0..<4 {
            for camp in [false,true] {
                let b=Battle(sample(job),seed:98)
                g.b=b
                if camp {b.load(1,visit:CampVisit(origin:1,viaGate:true))}
                b.enemies=[];b.age=2;b.inv=0;b.x=440;b.cam=0
                let start=b.x,dir=b.face
                var rings=0
                g.draw={ink,_,bounds,_,_,_,_ in
                    if ink == .flare("ring",b.p.hero.hue) && bounds.width==141 {rings+=1}
                }
                b.evade()
                let hp=b.hp
                for frame in 0...34 {
                    if frame>0 {b.tick(1.0/120)}
                    g.world()
                    b.hurt(5,0)
                    precondition(rings==0 && b.hp==hp && b.inv>0)
                    if frame==12 {precondition(abs(b.x-start-dir*98)<0.01 && b.dash>0)}
                }
                precondition(b.dash<=0 && b.dodge>0)
                b.tick(1.0/120)
                precondition(b.inv==0)
                // The general evasion indicator should still work after Dash.
                b.inv=0.64;g.world()
                precondition(rings==1)
            }
        }
        print("Dash hides the immunity ring through recovery in fields and camps while retaining speed and protection")
    }
    static func levelArt(_ g:Game) {
        let original=g.b
        defer {g.b=original;g.draw=nil}
        let b=Battle(Profile(job:0),seed:98)
        g.b=b;b.x=420;b.enemies=[];b.age=3;b.inv=0
        for reduced in [false,true] {
            b.p.reduced=reduced
            for (base,job) in [(true,false),(false,true),(true,true)] {
                let color=base ? 0xfff3b2:0xb6ffff
                for phase in [0.05,0.20,0.36,0.55,0.80,0.97] {
                    b.promotion=nil
                    var feet=[CGRect](),ground=0
                    g.draw={key,_,bounds,angle,_,_,_ in
                        if key == .art("starter0Foot") {feet.append(bounds)}
                        if key == .flare("sigil",color) {
                            precondition(angle==0 && abs(bounds.height/bounds.width-0.30)<0.0001)
                            ground+=1
                        }
                    }
                    g.world()
                    let before=feet
                    feet.removeAll()
                    b.promotion=Promotion(start:b.age-phase*Promotion.duration,base:base,job:job)
                    g.world()
                    precondition(before.count==2 && feet==before && ground==1)
                }
            }
        }
        print("Level and job celebrations keep both feet planted and the ground sigil horizontal")
    }
    static func gameTests() {
        let key="UpdateTest."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        saves.write(sample(1,3));g.play(1)
        staffs(g);bowHands(g);dashArt(g);levelArt(g)
        func press(_ action:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==action})?.bounds else {fatalError("Missing \(action) on \(g.b.screen)")}
            g.touch(21,CGPoint(x:r.midX,y:r.midY),true)
        }
        func tap(_ action:Action) {press(action);g.touch(21,nil)}
        func bounds(){
            g.render()
            for (i,btn) in g.buttons.enumerated() {
                let r=btn.bounds
                precondition(r.minX>=0 && r.maxX<=g.w && r.minY>=0 && r.maxY<=600,"\(btn.action) \(r)")
                for b in g.buttons.dropFirst(i+1) {
                    let overlap=r.intersection(b.bounds)
                    precondition(overlap.width<1 || overlap.height<1,"\(btn.action) overlaps \(b.action): \(overlap)")
                }
            }
        }
        tap(.menu(.more));tap(.menu(.skills));tap(.pickSkill(tele));tap(.assignSkill(4))
        tap(.pickSkill(0));tap(.assignSkill(2));tap(.pickSkill(tele))
        precondition(saves.load(1)!.mastery.slots==[2,1,0,3,tele])
        for (width,inset) in [(1067.0,20.0),(1440,92),(1300,80)] {g.w=width;g.inset=inset;bounds()}
        snapshot(g,"TeleportSkills"){g.render()}
        tap(.resume)
        let l=g.b.ledges[2]
        g.b.x=l.x;g.b.y=l.y;g.b.camY=l.y-60
        for (width,inset) in [(1067.0,20.0),(1440,92),(1300,80)] {g.w=width;g.inset=inset;bounds()}
        let pad=g.buttons.first{$0.action == .joystick}!.bounds
        let jump=g.buttons.first{$0.action == .jump}!.bounds
        precondition(pad.maxX<g.mid && jump.minX>g.mid && jump.width>=100)
        snapshot(g,"TeleportHUD"){g.render()}
        press(.joystick)
        g.touch(21,CGPoint(x:pad.midX,y:pad.minY));g.touch(21,nil)
        precondition(!g.b.grounded)
        let x=g.b.x
        press(.skill(3));g.b.clock+=0.5;g.render()
        precondition(g.heldSkill==tele);g.touch(21,nil);precondition(g.b.x==x)
        tap(.skill(3));precondition(abs(g.b.x-x-910)<0.001 && g.b.remaining(tele)==6,"start \(x) landing \(g.b.x) cd \(g.b.remaining(tele)) width \(g.b.viewWidth) facing \(g.b.face) slot \(g.b.slotID(4))")
        press(.skill(1));precondition(g.b.held);g.touch(21,nil)
        tap(.menu(.more));tap(.menu(.album));g.act(.toggleCard(tako));precondition(g.b.slotID(4) == -1)
        g.enlargedCard=tako;g.render()
        for source in 0...1 {
            if source==1 {
                g.act(.closeCard);g.act(.resume)
                g.b.p.book.collect(25,20);g.b.cardDrops.enqueue(25,true);g.b.cardDrops.advance(0.5)
            }
            g.touch(42,CGPoint(x:g.mid,y:300),true);g.touch(42,CGPoint(x:g.mid+100,y:321))
            var sigil=0,frame=0
            g.draw={ink,_,_,_,_,_,_ in
                if case .flare("sigil",_)=ink,g.cardPose==nil {sigil+=1}
                if case .cardFrame=ink {frame+=1}
                if g.cardPose != nil,case .flare(let key,_)=ink {precondition(key != "star")}
            }
            g.render();g.draw=nil
            precondition(sigil>=1 && frame==1)
            snapshot(g,source==0 ? "Takomaru":"BossShadow"){g.render()}
            g.touch(42,nil)
        }
        g.act(.skipDrop)
        tap(.menu(.more));tap(.menu(.skills));g.render()
        precondition(!g.buttons.contains{$0.action == .pickSkill(tele)})
        tap(.resume)
        snapshot(g,"Expressions"){
            g.fill(g.mid,300,g.w,600,0x233351)
            for job in 0...3 {
                for (i,m) in [HeroMotion(idleTime:0.7),HeroMotion(blinkEyes:true),HeroMotion(airborne:1),HeroMotion(hurt:1)].enumerated() {
                    var hero=Profile(job:job)
                    if job==2 {hero.appearance.hair=6}
                    g.avatar(hero,Double(i)*300+174,Double(3-job)*144+12,135,1,1,m)
                }
            }
        }
        print("Skill HUD, menu, drag, skill inspection, card activation, held attack, down touch and single-frame preview without foreground sparkles passed")
        #if DEBUG
        let disk=TestWalkStorage(defaults:defaults)
        let reader:WalkReader={_,_,reply in reply(.days([2000]))}
        g.walking=Walking(disk,reader)
        saves.beginTrial(g.p);g.play(1)
        tap(.menu(.more));tap(.menu(.events));tap(.activity(.sync));tap(.activity(.select(.base)))
        precondition(g.walking.balance==2000 && saves.isPractice(1))
        tap(.activity(.mainSave(.base)))
        precondition(!saves.isPractice(1) && g.walking.prompt == .base && g.walking.balance==2000)
        var other=Profile(job:0)
        let session=Walking(disk,reader)
        precondition(session.redeem(.job,hero:&other))
        tap(.activity(.confirm(.base)))
        precondition(g.walking.balance==0 && saves.load(1)!.walkBag.count(.base)==1)
        precondition(!session.redeem(.job,hero:&other))
        g.act(.activity(.confirm(.base)))
        precondition(g.walking.balance==0 && g.p.walkBag.count(.base)==1)
        print("Real-save redirect from admin, reconfirmation, stale balance, exact-price purchase and second debit protection passed")
        #endif
    }
    static func main() throws {
        setbuf(stdout,nil)
        try slots();descent();motion();gameTests()
    }
}
