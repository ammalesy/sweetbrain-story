import Foundation
import CoreGraphics
import ImageIO

@main struct FashionTests {
    static func capture(_ game:Game,_ name:String,_ height:Double=600,_ body:(()->Void)?=nil) {
        let image=canvas(game.w,height,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            if let body=body {body()} else {game.render()}
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
    static func autoSales() {
        let legacy=Data(#"{"hp":55,"mp":12,"walk":true,"skills":true}"#.utf8)
        let options=try! JSONDecoder().decode(AutoOptions.self,from:legacy)
        precondition(options.valid && options.hp==55 && options.dropSale==nil)
        for scope in DropSale.Scope.allCases {
            for mode in 0...2 {
                let rule=DropSale(scope:scope,filter:GearFilter(low:20,high:50,mode:mode))
                for level in [19,20,50,59,60] {
                    for star in [false,true] {
                        var g=Gear(slot:1,level:level,rarity:4,star:star)
                        let match=level>=20 && level<60 && (mode==2 || mode==(star ? 1:0))
                        precondition(rule.sells(g,hunting:true)==(scope != .off && match))
                        precondition(rule.sells(g,hunting:false)==(scope == .always && match))
                        g.upgrade=Upgrade(rank:1)
                        precondition(!rule.sells(g,hunting:true))
                    }
                }
            }
        }
        #if DEBUG
        var p=Profile(job:0)
        p.level=100;p.mastery.level=100
        p.debugRates=LootKind.allCases.map{[LootKind.gear,.star,.bossGear,.bossStar].contains($0) ? 10000:0}
        let old=Gear(slot:1,level:20,rarity:0)
        p.bag=[old]
        let field=Battle(p,seed:123)
        let rule=DropSale(scope:.hunting,filter:GearFilter(low:20,high:50,mode:0))
        field.configureAuto(AutoOptions(dropSale:rule))
        field.toggleHunt()
        // A live boss level can differ from its fixed equipment tier. Garuda X always drops Lv.40.
        for f in [Foe(1,20,250,0,0),Foe(26,50,250,0,0)] {
            let coins=field.p.coins,gold=field.gold
            let value=Gear(slot:0,level:f.boss ? 40:20,rarity:0,bossID:f.boss ? f.species:nil).sale
            field.reward(f,persist:false)
            precondition(field.p.coins==coins+f.goldReward+value && field.gold==gold+f.goldReward+value)
            precondition(field.p.bag==Array(field.found.reversed())+[old] && field.found.last?.starred==true)
        }
        precondition(field.found.count==2)
        field.stopHunt()
        let foe=Foe(1,25,250,0,0)
        field.reward(foe,persist:false)
        precondition(field.found.count==4 && field.p.bag.count==5)
        field.configureAuto(AutoOptions(dropSale:DropSale(scope:.always,filter:GearFilter(mode:2))))
        while field.p.bag.count<150 {field.p.bag.append(Gear(slot:0,level:1,rarity:0))}
        let full=field.p.bag,prior=field.p.coins
        field.reward(foe,persist:false)
        precondition(field.p.bag==full && field.found.count==4 && field.p.piles.isEmpty)
        precondition(field.p.coins==prior+foe.goldReward+(1+10)*Gear(slot:0,level:20,rarity:0).sale)
        #endif
        print("Legacy AUTO settings, drop filters, boundaries, scopes and invested gear passed")
    }
    static func groundLoot(_ game:Game) {
        #if DEBUG
        var p=Profile(job:0)
        p.level=100;p.highest=50;p.stage=10
        p.bag=(0..<150).map{_ in Gear(slot:0,level:1,rarity:0)}
        let bag=p.bag
        p.debugRates=LootKind.allCases.map{[LootKind.bossStar,.gear].contains($0) ? 10000:0}
        let field=Battle(p,seed:0)
        game.b=field
        field.enemies=[]
        let foe=Foe(25,20,660,0,0)
        let other=Foe(1,19,864,0,0)
        let ledge=field.ledges[0]
        let flying=Foe(1,19,ledge.x,ledge.y,0)
        flying.y+=25
        var saved=0
        field.save={value in saved+=1;game.saves.write(value)}
        field.reward(foe);field.reward(foe);field.reward(other);field.reward(flying)
        let drops=field.p.piles
        precondition(drops.count==3 && drops[0].items.count==2 && drops[2].y==ledge.y)
        let blade=drops[0].items.last!
        precondition(blade.bossID==25 && blade.starred && blade.allAP==2)
        precondition(field.found.isEmpty && field.p.bag==bag && field.p.valid)
        precondition(field.p.coins==2*foe.goldReward+other.goldReward+flying.goldReward)
        field.x=foe.x;field.tick(1.0/60)
        precondition(field.p.bag==bag && field.pickups.isEmpty && saved==4)
        let copy=game.saves.load(0)!
        precondition(copy.piles.flatMap(\.items)==drops.flatMap(\.items) && copy.bag==bag)
        field.load(11);precondition(field.p.piles.isEmpty)
        field.load(10);field.enemies=[];precondition(field.p.piles[0].items.last==blade)
        field.x=510;field.messageTime=0;field.age=15
        capture(game,"GroundLoot")
        field.screen = .bag
        field.p.sell(0);field.tick(0.02)
        precondition(field.p.bag.count==149 && field.p.piles.count==3)
        field.screen = .field
        field.tick(1.0/60)
        precondition(field.p.bag.count==149 && field.pickups.isEmpty)
        field.p.autoOptions.dropSale=DropSale(scope:.always,filter:GearFilter(mode:2))
        field.right=true
        for _ in 0..<120 {
            field.tick(1.0/120)
            if !field.pickups.isEmpty {break}
        }
        precondition(field.p.bag.count==150 && field.p.bag[0]==blade && field.found==[blade])
        precondition(field.pickups.count==1 && field.p.piles[0].items.count==1 && saved==7)
        precondition(game.saves.load(0)!.piles[0].items==[drops[0].items[0]])
        for _ in 0..<18 {field.tick(1.0/120)}
        capture(game,"GroundPickup")
        for _ in 0..<35 {field.tick(1.0/120)}
        precondition(field.p.bag.count==150 && field.pickups.isEmpty && field.found==[blade])
        field.right=false;field.vx=0
        for _ in 0..<3 {field.p.sell(field.p.bag.count-1)}
        field.x=ledge.x;field.y=0;field.tick(0.01)
        precondition(field.p.bag.count==147)
        field.y=ledge.y;field.tick(0.01)
        precondition(field.p.bag.first==drops[2].items.first)
        field.y=0;field.x=foe.x;field.tick(0.01)
        field.x=other.x;field.tick(0.01)
        precondition(field.p.piles.isEmpty && field.p.bag.count==150 && field.p.valid)
        precondition(game.saves.load(0)?.bag==field.p.bag && field.found.count==4)
        print("Overflow preserves original bag and rolls, save, warp, partial pile, sale, walk-through pickup, raised platforms and exact-once credit passed")
        #endif
    }
    static func weaponArt(_ game:Game) {
        // Compare actual light draws at the same instant and weapon pose.
        func lightSample(_ job:Int,_ rank:Int,_ reduced:Bool,_ boss:Int?=nil)->(alphas:[Double],diameters:[Double]) {
            game.b.p.reduced=reduced
            var hero=Profile(job:job)
            hero.worn=[Gear(slot:0,level:80,rarity:0,bossID:boss,upgrade:Upgrade(rank:rank))]
            var alphas=[Double](),diameters=[Double]()
            game.draw={ink,_,rect,_,alpha,_,_ in
                switch ink {
                case .radiance:alphas.append(alpha)
                case .flare("glint",_):
                    alphas.append(alpha)
                    diameters.append(rect.width)
                default:break
                }
            }
            game.avatar(hero,500,180,140)
            game.draw=nil
            return (alphas,diameters)
        }
        let clock=game.b.clock
        game.b.clock=Double.pi/8.4 // First glint at the brightest frame.
        let sword=lightSample(0,20,false)
        precondition(sword.diameters.count>=7)
        for job in 0..<4 {
            for boss in [nil,28] {
                for reduced in [false,true] {
                    let full=lightSample(job,20,reduced,boss)
                    if reduced {
                        precondition(full.alphas.count==(job==3 ? 2:1) && full.diameters.isEmpty)
                    } else {
                        // Each weapon starts with a halo and then its first glint.
                        precondition(abs(full.alphas[1]-sword.alphas[1])<1e-9)
                        precondition(full.diameters.prefix(7)==sword.diameters.prefix(7))
                    }
                    for rank in 15...19 {
                        let sample=lightSample(job,rank,reduced,boss)
                        precondition(sample.alphas.count==full.alphas.count)
                        for (alpha,peak) in zip(sample.alphas,full.alphas) {
                            precondition(abs(alpha-peak*0.7)<1e-9)
                        }
                        precondition(sample.diameters.map{$0*2}==full.diameters)
                    }
                }
            }
        }
        game.b.clock=clock
        print("All four classes match sword glint sizes, +15 through +19 at 70% intensity and 50% diameter, reduced effects passed")
        game.b.p.reduced=false
        capture(game,"GoldComparison") {
            game.box(650,300,1300,600,0,0x1b143b,0x4c2646)
            for (i,rank) in [14,15,20].enumerated() {
                var hero=Profile(job:0)
                hero.worn=[Gear(slot:0,level:80,rarity:0,upgrade:Upgrade(rank:rank))]
                let x=Double(i)*434+132
                game.avatar(hero,x,135,290)
                game.label("+\(rank)",x+78,60,32,rank==14 ? game.white:game.gold)
            }
        }
        let ranks=[14,15,19,20]
        for job in 0..<4 {
            for boss in [nil,25,26,27,28,29] {
                for rank in ranks {
                    var hero=Profile(job:job)
                    let gear=Gear(slot:0,level:80,rarity:0,star:boss != nil,bossID:boss,upgrade:Upgrade(rank:rank))
                    hero.worn=[gear]
                    let glow:WeaponGlow?=rank<15 ? nil:boss==nil
                        ? (rank==20 ? .full:.standard):(rank==20 ? .crimsonFull:.crimson)
                    precondition(gear.weaponGlow==glow)
                    for sign in [-1.0,1] {
                        var halos=[WeaponGlow]()
                        var sparks=0,previous:CGRect?,pendingWeapon:Ink?
                        game.draw={ink,_,frame,_,_,_,_ in
                            if case .radiance(let source,let tier)=ink {
                                precondition(pendingWeapon==nil)
                                pendingWeapon=source
                                halos.append(tier)
                                previous=nil // Each dagger has its own path.
                            } else if case .flare("glint",let color)=ink {
                                precondition(pendingWeapon != nil,"Glint drawn over the weapon")
                                precondition(color==(boss==nil ? 0xffbd38:0xff1423))
                                if let last=previous {
                                    let gap=hypot(frame.midX-last.midX,frame.midY-last.midY)
                                    // Each falloff reaches 126 of 256 texture units.
                                    precondition(gap<(frame.width+last.width)*126/256,
                                                 "Separated glints for job \(job) +\(rank)")
                                }
                                previous=frame
                                sparks+=1
                            } else if ink==pendingWeapon {
                                precondition(previous != nil,"Weapon drawn before its glints")
                                pendingWeapon=nil
                            }
                        }
                        let clock=game.b.clock
                        for step in 0...8 {
                            game.b.clock=clock+Double(step)*0.18
                            halos.removeAll(keepingCapacity:true)
                            sparks=0
                            let motion=HeroMotion(attack:step==0 ? nil:Double(step)/8)
                            game.avatar(hero,500,180,140,sign,1,motion)
                            precondition(pendingWeapon==nil,"Missing weapon above glow")
                            precondition(halos==(glow.map{Array(repeating:$0,count:job==3 ? 2:1)} ?? []))
                            precondition(glow==nil ? sparks==0:sparks>=7*halos.count)
                        }
                        game.b.clock=clock
                        game.draw=nil
                    }
                }
            }
        }
        precondition(Gear(slot:1,level:1,rarity:0,upgrade:Upgrade(rank:20)).weaponGlow==nil)
        capture(game,"RoyalWeapons") {
            game.box(650,300,1300,600,0,0x42577b,0x141933)
            for row in 0..<3 {
                let rank=[0,15,20][row],foot=Double(2-row)*191+28
                game.fill(650,foot-2,1260,1,0x8499b9)
                game.label("+\(rank)",47,foot+80,24,[0xffffff,0xffc44b,0xffec9a][row])
                for job in 0..<4 {
                    var hero=Profile(job:job)
                    let g=Gear(slot:0,level:80,rarity:0,star:true,bossID:25+job,upgrade:Upgrade(rank:rank))
                    hero.worn=[g]
                    let left=Double(job)*305+138
                    game.avatar(hero,left,foot,142)
                    game.b.p.job=job
                    game.picture(g,left+157,foot+90,109)
                }
            }
        }
        print("Glints behind weapons through idle and attacks, four silhouettes, mirrors, both dagger hands, all boss colours and +14/+15/+19/+20 thresholds passed")
    }
    // The shin and boot rotate around different joints. Measure the opaque
    // shin silhouette in boot space, including when the trailing heel lifts.
    static func ankleClearance(_ game:Game) {
        var outlines=[Ink:[Joint]]()
        func edges(_ key:Ink,_ im:CGImage)->[Joint] {
            if let cached=outlines[key] {return cached}
            let w=im.width,h=im.height
            let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(im,in:CGRect(x:0,y:0,width:w,height:h))
            let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
            var result=[Joint]()
            for row in 0..<h {
                func opaque(_ x:Int)->Bool {bytes[(row*w+x)*4+3]>48}
                guard let left=(0..<w).first(where:opaque),let right=(0..<w).last(where:opaque) else {continue}
                for x in [left,right] {
                    result.append(Joint((Double(x)+0.5)/Double(w)-0.5,0.5-(Double(row)+0.5)/Double(h)))
                }
            }
            outlines[key]=result
            return result
        }
        var count=0
        for job in 0...3 {
            var model=Profile(job:job)
            model.level=100;model.unlockedClass=3;model.looks.owned=[14]
            let styles:[AttackStyle]=job==2 ? [.shoot]:job==3 ? [.nearCut,.farCut]:[.slash,.thrust]
            for tier in 1...4 {
                model.looks.classOutfit=min(3,tier)
                model.looks.wearing[2]=tier==4 ? 14:nil
                let outfit=Regalia(model)
                let family=tier==4 ? "dress4_":"unit\(job)_"
                let shin:Ink,boot:Ink
                if let armor=outfit.armorSet {
                    shin = .art(armor+"Shin")
                    boot = .art(armor+"Foot")
                } else {
                    shin = .greave(outfit.limb(family+"shin"))
                    boot = outfit.limb(family+"foot")
                }
                for index in 0...40 {
                    let phase=Double(index)/40
                    let motions=[HeroMotion(gait:Gait(phase:phase,weight:1))]+styles.map{HeroMotion(attack:phase,style:$0)}
                    for motion in motions {
                        for dir in [-1.0,1] {
                            var pair:(CGRect,Double,Bool)?,feet=0
                            game.draw={key,im,bounds,turn,_,flip,_ in
                                if key==shin {
                                    pair=(bounds,turn,flip)
                                    _=edges(key,im)
                                }
                                if key==boot {
                                    let (frame,angle,mirror)=pair!
                                    let center=Joint(frame.midX-bounds.midX,frame.midY-bounds.midY).rotated(-turn)
                                    let tilt=angle-turn,dx=sin(tilt)*frame.width*(mirror ? -1:1),dy=cos(tilt)*frame.height
                                    let lowest=outlines[shin]!.reduce(Double.infinity){min($0,$1.x*dx+$1.y*dy+center.y)}
                                    precondition(lowest >= -bounds.height*0.5,"shin through sole job \(job), tier \(tier), phase \(phase), \(lowest)")
                                    feet+=1;count+=1;pair=nil
                                }
                            }
                            game.avatar(model,350,100,100,dir,1,motion)
                            game.draw=nil
                            precondition(feet==2)
                        }
                    }
                }
            }
        }
        print("\(count) shin and boot pairs cleared the soles during runs and attacks")
    }
    // Trials and equipped upgrades must keep the Class 2 neck and arm sockets.
    static func swordFit(_ game:Game) {
        let motions=[HeroMotion(),HeroMotion(gait:Gait(phase:0.36,weight:1)),
                     HeroMotion(attack:0.45,style:.slash),HeroMotion(attack:0.6,style:.thrust)]
        for hair in [0,1] {
            var hero=Profile(job:0)
            hero.level=100;hero.unlockedClass=3;hero.appearance=Appearance(hair:hair)
            hero.looks.classOutfit=1
            let base=Regalia(hero)
            for motion in motions {
                func frames(_ preview:Int?=nil)->[CGRect] {
                    let outfit=Regalia(hero,previewClass:preview)
                    precondition(outfit.shoulder==base.shoulder)
                    var parts=[CGRect]()
                    game.draw={key,_,bounds,_,_,_,_ in
                        if key == .head(hero.appearance) || key == .art(outfit.torso) {parts.append(bounds)}
                    }
                    game.avatar(hero,350,100,120,1,1,motion,previewClass:preview)
                    game.draw=nil
                    precondition(parts.count==2)
                    return parts
                }
                hero.looks.classOutfit=1
                let reference=frames()
                for tier in 2...3 {
                    precondition(frames(tier)==reference)
                    hero.looks.classOutfit=tier
                    precondition(frames()==reference)
                }
            }
        }
    }
    static func classLooks(_ game:Game) {
        swordFit(game)
        for job in 0...3 {
            for tier in 1...3 {
                let prefix=["blade","mage","hunter","rogue"][job]+String(tier)
                for hair in 0...1 {
                    var hero=Profile(job:job)
                    hero.appearance=Appearance(hair:hair)
                    func layers(_ preview:Int?=nil)->[Ink] {
                        var keys=[Ink]()
                        game.draw={key,_,_,_,_,_,_ in keys.append(key)}
                        game.avatar(hero,350,100,120,previewClass:preview)
                        game.draw=nil
                        return keys
                    }
                    let trial=layers(tier)
                    precondition(Regalia(hero).starter)
                    hero.level=100;hero.unlockedClass=tier
                    let equipped=layers()
                    for keys in [trial,equipped] {
                        precondition(keys.contains(.head(hero.appearance)) && !keys.contains(.art("extra0")))
                        precondition(keys.contains(.art("regalia\(job)_\(tier)")))
                        precondition(keys.filter{$0 == .pauldron(.art(prefix+"Sleeve"))}.count==2)
                        for part in ["Glove","Palm","Leg","Shin","Foot"] where job != 3 || part != "Palm" {
                            precondition(keys.contains(.art(prefix+part)))
                        }
                    }
                    hero.looks.owned=[0];hero.looks.toggle(0)
                    precondition(layers().contains(.art("look0")) && layers(tier).contains(.art("look0")))
                }
            }
        }
    }
    static func main() {
        autoSales()
        let name="SBS.Test.Fashion."+UUID().uuidString
        let defaults=UserDefaults(suiteName:name)!
        defer {defaults.removePersistentDomain(forName:name)}
        let store=Saves(defaults),root=URL(fileURLWithPath:"Art",isDirectory:true)
        let game=Game(root,store)
        let fixture="SBS.Test.Drops."+UUID().uuidString
        let scratch=UserDefaults(suiteName:fixture)!
        defer {scratch.removePersistentDomain(forName:fixture)}
        let field=Game(root,Saves(scratch))
        groundLoot(field);weaponArt(field);ankleClearance(field);classLooks(field)
        game.play(0)
        let b=game.b
        func tap(_ a:Action) {
            game.render()
            guard let r=game.buttons.first(where:{$0.action==a})?.bounds else {fatalError("Missing \(a)")}
            game.touch(1,CGPoint(x:r.midX,y:r.midY),true);game.touch(1,nil)
        }
        b.p.highest=50
        var ground=0,raised=0
        for map in 1...50 {
            b.load(map)
            let seed=b.seed
            for _ in 0..<20 {
                let old=b.traveler.foot
                b.load(map)
                let spot=b.traveler.foot
                precondition((old-spot).length>=145,"Repeat location on map \(map)")
                precondition(spot.x>=380 && spot.x<=b.stage.width-495)
                if spot.y==0 {ground+=1}
                else {
                    raised+=1
                    precondition(b.ledges.contains{$0.y==spot.y && abs(spot.x-$0.x)<=$0.w/2-44})
                }
                precondition(b.gates.allSatisfy{abs($0.foot.y-spot.y)>=96 || abs($0.foot.x-spot.x)>=176})
                precondition(b.enemies.allSatisfy{abs($0.base-spot.y)>=96 || abs($0.home-spot.x)>=($0.boss ? 305:94)})
            }
            let npc=b.traveler
            var test=npc
            precondition(test.zone==b.stage.zone && test.sprite==TownSprite(zone:b.stage.zone,role:7,mountainGuide:(27...30).contains(b.stage.id)))
            for n in 1...18 {
                let previous=test.line
                test.update(Double(n)*10-0.001);precondition(test.line==previous)
                test.update(Double(n)*10);precondition(test.line != previous && test.lines.contains(test.line))
            }
            precondition(b.seed==seed && b.enemies.count==40)
        }
        precondition(raised>0 && ground>0)
        print("1000 randomized NPC placements with valid footing and distance from warps, previous positions and spawns:",ground,"ground,",raised,"platforms")
        b.load(1)
        let spot=b.traveler.foot
        b.cam=(spot.x-game.mid).clamped(0,b.stage.width-game.w)
        b.camY=max(0,spot.y-74)
        b.x=spot.x-115;b.y=spot.y
        capture(game,"Village")
        b.load(1)
        tap(.menu(.more));tap(.menu(.pause));capture(game,"SettingsTH")
        precondition(game.tr("settings")=="ตั้งค่า")
        tap(.language(.en));capture(game,"SettingsEN")
        precondition(Game(root,store).tr("settings")=="Settings")
        for key in ["admin.trial","admin.normal"] {precondition(game.tr(key,"Roux").contains("Roux"))}
        for i in 0...22 {precondition(!game.tr("talk.\(i)").hasPrefix("talk."))}
        func auto(_ command:AutoCommand) {tap(.autoConfig(command))}
        auto(.open)
        precondition(game.autoDraft==AutoOptions())
        capture(game,"AutoEN")
        auto(.sales);auto(.scope(.always));capture(game,"AutoSaleEN");auto(.sales)
        auto(.adjust(0,10));auto(.walk);tap(.resume)
        precondition(b.p.autoOptions==AutoOptions() && b.screen == .pause && game.autoDraft==nil)
        tap(.language(.th))
        auto(.open);auto(.adjust(0,10));auto(.adjust(0,1));auto(.adjust(1,-10));auto(.walk)
        capture(game,"AutoTH")
        auto(.apply)
        let custom=AutoOptions(hp:61,mp:40,walk:false,skills:true)
        precondition(store.load(0)?.autoOptions==custom && game.autoDraft==nil)
        auto(.open);auto(.sales);auto(.scope(.hunting))
        auto(.criteria(.lower(10)));auto(.criteria(.upper(-10)));auto(.criteria(.filter(1)))
        capture(game,"AutoSaleTH");auto(.apply)
        precondition(store.load(0)?.autoOptions.dropSale==DropSale(scope:.hunting,filter:GearFilter(low:11,high:90,mode:1)))
        auto(.open);auto(.skills);auto(.reset);auto(.apply)
        precondition(store.load(0)?.autoOptions==AutoOptions())
        auto(.open);auto(.walk);auto(.skills);auto(.apply)
        tap(.resume);tap(.toggleHunt)
        game.render()
        game.touch(1,game.stickCenter,true)
        game.touch(1,CGPoint(x:game.stickCenter.x+70,y:game.stickCenter.y))
        game.touch(1,nil)
        tap(.jump);tap(.evade)
        precondition(b.hunter.enabled && !b.autoWalk && !b.p.autoOptions.skills)
        tap(.toggleHunt)
        print("Thai and English AUTO menus, cancel, reset, save, manual controls and AUTO switch passed")
        print("50 map visitors, 900 timed dialogue transitions and persistent Thai/English settings passed")
        b.p.bag=[]
        let frames=[0x9eb4d0,0xbc7aff,0xffcd52,0xff4b60]
        for n in 0..<150 {
            let g=Gear(slot:n%6,level:n%100+1,rarity:n%5,star:n%2==1,bossID:n%4>1 ? 25:nil)
            precondition(g.frameColor==frames[n%4])
            b.p.bag.append(g)
        }
        precondition(Profile.bagLimit==150 && b.p.valid)
        store.write(b.p);precondition(store.load(0)?.bag==b.p.bag)
        tap(.menu(.bag));capture(game,"GearFrames")
        for n in 1...12 {tap(.page(n))}
        game.render();precondition(game.buttons.contains{$0.action == .gear(149)})
        b.p.stones.add(1);tap(.category(true));tap(.smith(.pick(-1)))
        for n in 1...12 {tap(.smith(.page(n)))}
        game.render();precondition(game.buttons.contains{$0.action == .smith(.target(b.p.bag[149].id))})
        tap(.smith(.back));tap(.resume)
        print("Four gear frames with five legacy rarity levels, full bag save, slot 150 in inventory and forge passed")
        b.p.bag=(0..<60).map{n in Gear(slot:n%6,level:1+n,rarity:0,star:n%2==1,bossID:n%9==0 ? 25:nil)}
        let pack=b.p.bag,worn=b.p.worn,coins=b.p.coins
        tap(.menu(.bag));capture(game,"BagMulti")
        func checkGearPage(_ number:Int,_ empty:Int) {
            var blanks=0
            game.draw={ink,_,rect,_,_,_,_ in
                if ink == .glyph("diamond",0x364769),rect.midX>game.mid {blanks+=1}
            }
            game.render();game.draw=nil
            precondition(game.page==number-1 && blanks==empty)
            precondition(!game.buttons.contains{$0.action == .page(-1) || $0.action == .page(13)})
            let actual=game.buttons.compactMap{button->Int? in
                if case .gear(let k)=button.action {return k}
                return nil
            }
            let start=12*(number-1)
            precondition(actual==Array(b.p.bag.indices.dropFirst(start).prefix(12)))
        }
        checkGearPage(1,0)
        for n in 1...12 {
            tap(.page(n));checkGearPage(n+1,n<5 ? 0:n==12 ? 6:12)
            if n==5 {capture(game,"GearEmpty60")}
        }
        capture(game,"GearLast60")
        game.act(.gear(149));precondition(!game.detailOpen)
        b.p.bag=[]
        for n in (0...11).reversed() {tap(.page(n));checkGearPage(n+1,12)}
        b.p.bag=pack+[Gear(slot:0,level:10,rarity:0)]
        for n in 1...5 {tap(.page(n))}
        checkGearPage(6,11)
        tap(.gear(60));tap(.sell);checkGearPage(6,12)
        precondition(b.p.bag==pack)
        b.p.coins=coins
        for n in (0...4).reversed() {tap(.page(n))}
        print("13 inventory pages at 60/150 and 0/150, six final slots, no empty gear actions, sale of page's last item passed")
        tap(.bulk(.open));tap(.bulk(.all))
        precondition(game.sale!.chosen.count==30)
        tap(.bulk(.lower(10)));precondition(game.sale!.chosen.isEmpty)
        for _ in 0..<5 {tap(.bulk(.upper(-10)))}
        tap(.bulk(.filter(1)));tap(.bulk(.all));tap(.bulk(.page(1)))
        let chosen=pack.filter{$0.level>=11 && $0.level<=50 && $0.starred}
        precondition(game.sale!.selected(pack)==chosen && chosen.count==20)
        tap(.bulk(.toggle(chosen[10].id)))
        capture(game,"BatchSale");tap(.bulk(.review));capture(game,"SaleConfirm")
        tap(.bulk(.back));precondition(b.p.coins==coins && b.p.bag==pack)
        tap(.bulk(.review));tap(.bulk(.confirm));game.act(.bulk(.confirm))
        let sold=chosen.filter{$0.id != chosen[10].id}
        precondition(b.p.worn==worn && b.p.bag==pack.filter{!sold.contains($0)})
        precondition(b.p.coins==coins+sold.reduce(0){$0+$1.sale} && store.load(0)?.bag==b.p.bag)
        tap(.bulk(.open));tap(.bulk(.filter(2)));tap(.bulk(.all));tap(.bulk(.review));tap(.bulk(.confirm))
        precondition(b.p.bag.isEmpty && b.p.worn==worn)
        print("Sale filters, cross-page selection, exclusions, cancellation, duplicate confirm and exact value passed")
        b.p.looks.owned=Set(0...11);b.p.level=70;b.p.unlockedClass=2
        tap(.fashion);tap(.tryLook(2));tap(.wearLook(2));tap(.wearLook(2))
        precondition(game.fitting.display(b.p).looks.wearing[2]==nil && Regalia(b.p).tier==2)
        tap(.outfit(4));capture(game,"AxiomFashion")
        precondition(game.fitting.display(b.p).looks.wearing==[12,13,14])
        // Select a class directly over a boss preview. Owned hat and wings stay equipped.
        b.p.looks.wearing=[3,7,11]
        let stats=b.p.strikePower
        let stored=store.realHero(0)?.looks
        tap(.tryClass(3))
        let preview=game.fitting.display(b.p)
        precondition(preview.classIndex==2 && preview.looks.wearing==[3,7,nil])
        precondition(Regalia(preview,previewClass:game.fitting.classPreview).tier==3)
        for pose in FittingRoom.Pose.allCases {
            tap(.previewPose(pose));tap(.turnPreview)
            game.render()
            precondition(game.fitting.classPreview==3 && !game.buttons.contains{$0.action == .wearClass(3)})
        }
        tap(.previewPose(.idle));tap(.turnPreview)
        capture(game,"ClassPreview")
        precondition(store.realHero(0)?.looks==stored)
        tap(.clearPreview)
        precondition(!game.fitting.hasPreview && game.fitting.display(b.p).looks==b.p.looks)
        game.act(.wearClass(3))
        precondition(b.p.looks.wearing==[3,7,11] && b.p.looks.classOutfit==nil)
        for tier in 0...2 {
            let before=b.p.looks
            tap(.tryClass(tier))
            precondition(b.p.looks==before)
            tap(.wearClass(tier))
            precondition(game.fitting.items==[nil,nil,nil] && b.p.looks.wearing==[3,7,nil])
            precondition(Regalia(b.p).tier==tier && b.p.classIndex==2 && b.p.strikePower==stats)
            let saved=try! JSONEncoder().encode(b.p)
            let loaded=try! JSONDecoder().decode(Profile.self,from:saved)
            precondition(Regalia(loaded).tier==tier && Regalia(DuelHero(loaded).model).tier==tier)
        }
        tap(.tryClass(0));tap(.wearClass(0));tap(.tryLook(2));tap(.wearLook(2))
        precondition(Regalia(b.p).costume==0)
        tap(.wearLook(2));precondition(Regalia(b.p).starter)
        tap(.wearLook(3));tap(.wearLook(7))
        let old=try! JSONDecoder().decode(Wardrobe.self,from:Data(#"{"owned":[],"wearing":[null,null,null]}"#.utf8))
        precondition(old.outfitTier(2)==2 && Wardrobe(classOutfit:3).outfitTier(1)==1)
        let remote=try! JSONDecoder().decode(RankAppearance.self,from:Data(#"{"hair":0,"tone":0,"costume":[null,null,null],"classOutfit":0}"#.utf8))
        precondition(remote.outfit.outfitTier(3)==0)
        capture(game,"SelectedClass")
        b.p.looks.classOutfit=nil
        tap(.tryClass(3));tap(.tryLook(2))
        precondition(game.fitting.classPreview==nil)
        tap(.tryClass(3));tap(.outfit(0))
        precondition(game.fitting.classPreview==nil && game.fitting.set==0)
        tap(.tryClass(3));tap(.backToBag);tap(.fashion)
        precondition(!game.fitting.hasPreview && b.p.looks.classOutfit==nil)
        tap(.backToBag);tap(.resume)
        let levels=Skill.gates
        for job in 0...3 {
            for (i,lv) in levels.enumerated() {
                var p=Profile(job:job)
                p.level=lv;p.unlockedClass=i;p.looks.owned=Set(Wardrobe.names.indices)
                let before=Regalia(p)
                precondition(before.tier==i)
                func checkBackAndSleeves(_ hero:Profile) {
                    var linings=0
                    game.draw={key,_,_,_,_,_,_ in
                        if case .art(let name)=key {
                            precondition(!name.hasPrefix("mantle") && !name.hasSuffix("_cape") && name != "look13")
                        }
                        if case .armLining=key {linings+=1}
                    }
                    game.avatar(hero,game.mid,100,110)
                    game.draw=nil
                    precondition(linings==(Regalia(hero).starter ? 0:2))
                }
                checkBackAndSleeves(p)
                if i>0 {precondition(before.torso=="regalia\(job)_\(i)")}
                for k in Wardrobe.colors.indices {
                    p.looks.toggle(3*k+2)
                    precondition(Regalia(p).torso=="dress\(k)_0")
                    checkBackAndSleeves(p)
                    p.looks.toggle(3*k+2)
                    precondition(Regalia(p).torso==before.torso)
                    let wing=3*k+1
                    p.looks.toggle(wing)
                    for d in [-1.0,1] {
                        var pair=[(Bool,Double)]()
                        game.draw={key,_,r,_,_,flip,_ in
                            if key == .art("look\(wing)") {pair.append((flip,r.midX))}
                        }
                        game.avatar(p,game.mid,100,110,d)
                        game.draw=nil
                        precondition(pair.count==2 && pair[0].0 != pair[1].0)
                        precondition((pair[1].1-pair[0].1)*d>65)
                    }
                    p.looks.toggle(wing)
                }
            }
        }
        game.w=1280
        capture(game,"Classes",1010) {
            // Screens taller than the playfield are split into rows by the context below.
            let paint=game.draw!
            for i in 0...3 {
                game.draw={key,im,r,a,o,f,z in paint(key,im,r.offsetBy(dx:0,dy:Double(3-i)*250),a,o,f,z)}
                game.fill(640,125,1280,255,0x10132a)
                for job in 0...3 {
                    var p=Profile(job:job);p.level=levels[i];p.unlockedClass=i;p.worn=[]
                    let x=Double(job)*320+160
                    game.box(x,125,308,241,20,0x333966,0x141830,0x655985)
                    game.light("haze",p.hero.hue,x,130,245,0.57)
                    game.light("ring",p.hero.hue,x,63,205,0.74,0,0.14)
                    game.avatar(p,x+7,62,161)
                    game.label(p.classTitle,x,35,21,game.white)
                    game.label("Lv. \(p.level)",x-109,215,16,game.gold)
                }
            }
        }
        capture(game,"Wings") {
            game.fill(640,300,1280,600,0x10132a)
            for k in 0...3 {
                var p=Profile(job:k);p.level=100
                p.looks.owned=Set(0...11);p.looks.wearing=[3*k,3*k+1,3*k+2]
                let x=Double(k%2)*640+320,y=Double(1-k/2)*300
                game.box(x,y+150,623,285,24,0x393f6a,0x171931,0x745b86)
                game.light("haze",Wardrobe.colors[k],x,y+150,388,0.4)
                game.light("ring",Wardrobe.colors[k],x,y+62,248,0.86,0,0.14)
                game.avatar(p,x,y+62,181,k%2==0 ? 1:-1)
                game.label(Wardrobe.names[3*k+1],x,y+32,22,game.white)
            }
        }
        print("16 job/class costumes, 64 fashion overrides, 128 wing orientations and wardrobe removal passed")
    }
}
