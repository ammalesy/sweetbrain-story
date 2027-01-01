import Foundation
import CoreGraphics
import ImageIO

@main struct PetTests {
    static func checkHuntCredit(_ hero:Profile,_ clock:BossClock) throws {
        let trip=hero.kennel.trips[0]
        let hunts=trip.hunts!
        let a=hunts[0],b=hunts[1]
        precondition(hunts.map(\.species)==Stage(trip.map).pair && a.kills>1 && b.kills>1)
        var p=hero
        p.bestiary=Bestiary(party:Species.all.indices.map{$0==a.species ? 49_999:$0==b.species ? 149_999:0})
        let original=p
        let receipt=p.claimPet(trip.id,server:clock)!
        precondition(receipt.progress.map(\.prizes)==[[.second],[.card]])
        precondition(p.bestiary!.counts[a.species]==49_999+a.kills && p.bestiary!.counts[b.species]==149_999+b.kills)
        precondition(p.bestiary!.total==original.bestiary!.total+trip.kills && p.bestiary!.attackPercent==6)
        precondition(p.book.copies[b.species]==trip.loot.cards[b.species]! && p.book.levels[b.species]==b.level)
        precondition(p.book.copies[a.species]==trip.loot.cards[a.species]!-1)
        precondition(p.bestiary!.counts.dropFirst(25).allSatisfy{$0==0})
        var loaded=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(p))
        precondition(loaded.claimPet(trip.id,server:clock)==nil && loaded.bestiary==p.bestiary && loaded.book==p.book)

        var full=original
        full.stones.stones=StonePouch.limit
        precondition(full.claimPet(trip.id,server:clock)==nil && full.kennel==original.kennel)
        precondition(full.bestiary==original.bestiary && full.coins==original.coins && full.book==original.book)
        full.stones=original.stones
        precondition(full.claimPet(trip.id,server:clock) != nil && full.bestiary==p.bestiary)

        // Build 200 recorded a total only. The original snapshot must survive
        // re-encoding until the server allows the trip to be claimed.
        var raw=try JSONSerialization.jsonObject(with:JSONEncoder().encode(trip)) as! [String:Any]
        raw.removeValue(forKey:"hunts")
        raw.removeValue(forKey:"missed")
        let legacy=try JSONDecoder().decode(PetTrip.self,from:JSONSerialization.data(withJSONObject:raw))
        var old=hero
        old.kennel.trips[0]=legacy
        precondition(legacy.valid && legacy.hunts==nil && old.valid)
        let credit=old.claimPet(trip.id,server:clock)!
        precondition(credit.progress.map(\.hunt)==hunts && old.bestiary!.total==legacy.kills)
        precondition(old.claimPet(trip.id,server:clock)==nil)

        // Earlier guaranteed cards must not be paid a second time.
        var prior=original
        let record=try JSONSerialization.data(withJSONObject:["counts":original.bestiary!.counts,"cardTarget":25_000])
        prior.bestiary=try JSONDecoder().decode(Bestiary.self,from:record)
        _=prior.migrateBestiary()
        let previous=prior.claimPet(trip.id,server:clock)!
        precondition(previous.progress[1].prizes.isEmpty && prior.book.copies[b.species]==p.book.copies[b.species]-1)
        var batch=Bestiary()
        precondition(batch.record(a.species,kills:51_000)==[.first,.second] && batch.attackPercent==3)
        precondition(batch.record(a.species,kills:0).isEmpty && batch.total==51_000)
        raw["missed"]=trip.missed
        raw["hunts"]=[["species":25,"level":10,"kills":a.kills],["species":b.species,"level":b.level,"kills":b.kills]]
        let forged=try JSONDecoder().decode(PetTrip.self,from:JSONSerialization.data(withJSONObject:raw))
        precondition(!forged.valid)
        print("PASS pet hunt credit, milestones, legacy trips, full inventory, saved claims and retries")
    }

    static func main() throws {
        precondition((0...9).map(Supply.cost)==[15,100,8000,15,100,8000,20000,20000,2500000,2500000])
        precondition(PetKind.allCases.map(\.oddsLabel)==["30%","30%","30%","5%","5%"])
        precondition(PetKind.allCases.map{k in (0..<60).filter{PetKind.hatch($0)==k}.count}==[18,18,18,3,3])
        var older=Profile(job:0)
        older.kennel.counts=[3,1,0,5];older.kennel.boxes=1;older.kennel.active = .dragon
        var migrated=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(older))
        precondition(migrated.valid && !migrated.kennel.owns(.wagyu) && migrated.kennel.stars(.wagyu)==0)
        precondition(migrated.hatchPet(59) == .wagyu && migrated.kennel.counts==[3,1,0,5,1])
        precondition(migrated.valid && migrated.activePet == .dragon && migrated.petPower==0)
        for job in 0...3 {
            let base=Profile(job:job)
            for rank in 0...6 {
                var cat=base
                cat.kennel[.wagyu]=rank+1;cat.kennel.toggle(.wagyu)
                let power=Double(100+30*rank)
                precondition(cat.atk==base.atk+power && cat.defense==base.defense+power)
                precondition(cat.petAP==5 && cat.speed==base.speed && DuelHero(cat).pet == .wagyu)
                cat.kennel.toggle(.wagyu)
                precondition(cat.atk==base.atk && cat.defense==base.defense && cat.petAP==0)
            }
        }
        print("PASS Wagyu legacy save, fixed ALL AP, flat ATK/DEF at every star, all classes and dismissal")
        var hero=Profile(job:0)
        let plain=hero
        for job in 0...3 {
            let base=Profile(job:job)
            let control=Battle(base)
            control.cast(0)
            precondition(control.attack>0 && control.swing>0)
            for rank in 0...6 {
                var rider=base
                rider.kennel.counts[PetKind.dragon.rawValue]=rank+1
                rider.kennel.active = .dragon
                let field=Battle(rider)
                field.right=true
                for _ in 0..<60 {field.move(1.0/60)}
                let expected=base.walkSpeed*Double(110+rank)/100
                precondition(abs(field.vx-expected)<0.001)
                precondition(abs(DuelHero(rider).speed*Gait.walkScale-expected)<0.001)
                field.cast(0)
                precondition(field.attack==control.attack && field.swing==control.swing)
            }
        }
        print("PASS dragon movement +10...16% with unchanged normal attack delay and swing for all four jobs")
        var bag=WalkBag();bag.wallet.purchased=47_952;hero.eventItems=bag
        precondition(!hero.buyWithDiamonds(.petBox,quantity:49))
        precondition(hero.buyWithDiamonds(.petBox,quantity:48) && hero.walkBag.diamonds==0)
        for k in PetKind.allCases {
            for rank in 0...6 {
                let before=hero.walkBag.diamonds
                precondition(hero.hatchPet([0,18,36,54,57][k.rawValue])==k && hero.walkBag.diamonds==before)
                if rank==0 {hero.kennel.toggle(k)}
                precondition(hero.kennel.stars(k)==rank && hero.activePet==k)
                precondition((0..<4).allSatisfy{hero.stat($0)==plain.stat($0)+5+(k == .wagyu ? 0:rank)})
                precondition(abs(hero.speed-plain.speed*(k == .dragon ? 1.1+Double(rank)/100:1))<0.001)
                precondition(hero.points==plain.points)
            }
            let balance=hero.walkBag.diamonds
            precondition(hero.hatchPet([0,18,36,54,57][k.rawValue])==k && hero.walkBag.diamonds==balance+500)
        }
        precondition(hero.kennel.boxes==8 && hero.kennel.refunds==5)
        var run=BagRun(source:.petBox,requested:8,before:hero)
        run.advance(&hero,draw:{_ in 59});run.advance(&hero)
        precondition(hero.walkBag.diamonds==6500 && hero.kennel.boxes==0 && hero.kennel.refunds==13)
        precondition(hero.valid && hero.hatchPet(0)==nil)
        var capped=hero
        let initialBalance=capped.walkBag.diamonds
        precondition(capped.buyWithDiamonds(.petBox) && capped.hatchPet(56) == .dragon)
        precondition(capped.walkBag.diamonds==initialBalance-499 && capped.kennel.stars(.dragon)==6)
        var lastStar=hero
        lastStar.kennel.counts[3]=6
        lastStar.kennel.boxes=2
        precondition(lastStar.hatchPet(56) == .dragon && lastStar.walkBag.diamonds==initialBalance)
        precondition(lastStar.hatchPet(56) == .dragon && lastStar.walkBag.diamonds==initialBalance+500)
        hero.level=100;hero.highest=50;hero.recommend();hero.worn=[Gear(slot:0,level:100,rarity:4)]
        let clock=BossClock(signedIn:true,elapsed:{0})
        precondition(!hero.dispatchPet(.husky,map:1,server:clock,pass:true))
        clock.accept(100)
        precondition(PetHunt.missRange(1_000)==10...100)
        precondition(PetHunt.missRange(0)==0...0 && PetHunt.missRange(9)==0...0)
        precondition(PetHunt.missRange(10)==1...1 && PetHunt.missRange(101)==2...10)
        for n in 10...30_000 {
            let range=PetHunt.missRange(n)
            precondition(range.lowerBound*100>=n && range.upperBound*10<=n)
        }
        let normal=LiveRules.current
        LiveRules.current.drops=[10000,0,10000,0,1,10000,0,0,0,0,0,0,0,1,10000,0,10000]
        // Three field basis points become 100 card outcomes per million on
        // a normal trip and 120 on Wagyu's trip, irrespective of battle pet.
        for kind in PetKind.allCases {
            let denominator=kind.adventureCardDenominator
            precondition(3*1_000_000/denominator == (kind == .wagyu ? 120:100))
            for rate in [0,1,3] {
                LiveRules.current.drops[LootKind.monsterCard.rawValue]=rate
                for roll in [max(0,rate-1),rate] {
                    var check=hero
                    check.kennel.active = kind == .wagyu ? .dragon:.wagyu
                    var boosted=0
                    precondition(check.dispatchPet(kind,map:1,server:clock,pass:true,draw:{n in
                        if n==25_000 {boosted+=1}
                        return n==25_000 || n==30_000 ? roll:n-1
                    }))
                    let trip=check.kennel.trip(kind)!
                    precondition(boosted == (kind == .wagyu ? trip.kills:0))
                    precondition(trip.loot.cards.values.reduce(0,+) == (roll<rate ? trip.kills:0))
                    precondition(trip.loot.ore == (roll==0 ? trip.kills:0))
                }
            }
        }
        LiveRules.current.drops[LootKind.monsterCard.rawValue]=1
        print("PASS Wagyu adventure card rate x1.2, zero rate, other pets and independent stones")
        for (i,k) in PetKind.allCases.enumerated() {
            let map=(i+1)*10
            let plan=PetHunt.plan(hero,Stage(map))
            precondition(plan.count==2 && plan.allSatisfy{!$0.foe.boss})
            precondition(hero.dispatchPet(k,map:map,server:clock,pass:false,draw:{n in n==30_000 || n==25_000 ? 0:n-1}),"map \(map) counts \(hero.kennel.counts) plan \(plan.map{[$0.seconds,Double($0.kills),Double($0.foe.species)]})")
            precondition(!hero.dispatchPet(k,map:map+1,server:clock,pass:false))
            let trip=hero.kennel.trip(k)!
            let planned=plan.reduce(0){$0+$1.kills}
            let least=PetHunt.resolve(plan,draw:{_ in 0})
            precondition(least.missed==(planned+99)/100 && least.hunts[0].kills==plan[0].kills-least.missed)
            precondition(trip.missed==planned/10 && trip.kills+trip.missed! == planned)
            precondition(trip.hunts![0].kills==plan[0].kills && trip.hunts![1].kills==plan[1].kills-planned/10)
            precondition(trip.hunts?.map(\.level)==plan.map{$0.foe.level})
            precondition(trip.loot.ore==trip.kills && trip.loot.cards.values.reduce(0,+)==trip.kills)
            precondition(trip.loot.cards.keys.allSatisfy{$0<25} && trip.loot.options.isEmpty)
            let originalGold=zip(plan,trip.hunts!).reduce(0){$0+$1.1.kills*$1.0.foe.goldReward}
            precondition(trip.loot.gold==originalGold/10 && trip.loot.potions.allSatisfy{$0==0})
            if i==0 {precondition(!hero.dispatchPet(.hawk,map:map,server:clock,pass:true))}
        }
        if ProcessInfo.processInfo.environment["SNAP"] != nil {
            try JSONEncoder().encode(hero).write(to:URL(fileURLWithPath:"Preview/pets-fixture.json"))
        }
        var full=hero,extra=PetLoot()
        full.supplies.counts[0]=Supplies.limit
        extra.potions[0]=12_000;extra.gold=6
        precondition(extra.deliver(&full) && full.valid && full.coins==hero.coins+6)
        full.useBottle(0)
        precondition(full.kennel.sparePotions?[0]==11_999 && full.supplies.counts[0]==Supplies.limit)
        let back=try JSONDecoder().decode(Profile.self,from:JSONEncoder().encode(hero))
        precondition(back.valid && back.pets==hero.pets && back.activePet == .wagyu && back.kennel.trips.count==5)
        precondition(PetKind(rawValue:2) == .hawk && back.kennel.stars(.hawk)==6)
        precondition(back.kennel.trip(.hawk)?.map==30)
        let trip=back.kennel.trips[0],before=hero.coins
        var times=[String:BossTime]()
        times["pet:0:10"]=BossTime(until:18110,id:trip.id)
        clock.accept(18109,revision:1,times:times)
        precondition(hero.claimPet(trip.id,server:clock)==nil && hero.bestiary==nil)
        clock.accept(18110,revision:1,times:times)
        try checkHuntCredit(back,clock)
        precondition(hero.claimPet(trip.id,server:clock)?.trip==trip)
        precondition(hero.bestiary?.total==trip.kills)
        precondition(hero.claimPet(trip.id,server:clock)==nil && hero.coins==before+trip.loot.gold)
        precondition(hero.bag.isEmpty && hero.baseXP==0 && hero.stones.stones==trip.kills)
        precondition(hero.dispatchPet(.husky,map:10,server:clock,pass:true,draw:{n in n==30000 ? 1:n-1}))
        precondition(hero.kennel.trip(.husky)!.loot.ore==0 && hero.kennel.trip(.husky)!.loot.cards.isEmpty)
        let boosted=hero.kennel.trip(.husky)!.loot
        let original=zip(PetHunt.plan(hero,Stage(10)),hero.kennel.trip(.husky)!.hunts!).reduce(0){$0+$1.1.kills*$1.0.foe.goldReward}
        precondition(boosted.gold==original*3/10 && boosted.potions.allSatisfy{$0==0})
        let forced=PetLoot.hunt(PetHunt.plan(hero,Stage(1)),kind:.husky,pass:false,draw:{_ in 0})
        precondition(forced.potions.allSatisfy{$0==0})
        LiveRules.current=normal
        for job in 0...3 {
            var model=Profile(job:job);model.level=100;model.recommend()
            for n in 1...50 {
                let plan=PetHunt.plan(model,Stage(n))
                let resolved=PetHunt.resolve(plan,draw:{Int.random(in:0..<$0)})
                precondition(zip(plan,resolved.hunts).allSatisfy{(0...$0.kills).contains($1.kills)})
                precondition(plan.reduce(0){$0+$1.kills}==resolved.hunts.reduce(0){$0+$1.kills}+resolved.missed)
                precondition(plan.map{$0.foe.species}==Stage(n).pair && plan.allSatisfy{$0.seconds>0 && $0.kills>=0 && $0.kills<=30000})
            }
        }
        print("PASS rates, all four classes and 50 fields, six stars, refunds, no bosses, unique dispatch and server deadlines")
        try interface()
    }
    // At full tuck the hock rotates behind the thigh. Check the painted edges,
    // since joint positions alone cannot detect stray fur above the haunch.
    static func checkTuckedLegs(_ g:Game,_ k:PetKind) {
        let w=320,h=250
        for face in [-1.0,1.0] {
            for velocity in [-0.72,-0.4,-0.14,0.0,0.02,0.18,0.4,0.64] {
                func mask(_ part:PetPart,front:Bool=false)->[UInt8] {
                    var pixels=[UInt8](repeating:0,count:w*h)
                    pixels.withUnsafeMutableBytes { bytes in
                        let c=CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,
                                        bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),
                                        bitmapInfo:CGImageAlphaInfo.none.rawValue)!
                        c.translateBy(x:160+face*(front ? -90:110)-530,y:30-220)
                        g.draw={ink,img,r,z,_,flip,_ in
                            guard case let .pet(_,a)=ink,a==part else {return}
                            c.translateBy(x:r.midX,y:r.midY);c.rotate(by:z)
                            if flip {c.scaleBy(x:-1,y:1)}
                            c.clip(to:rect(0,0,r.width,r.height),mask:img)
                            c.setFillColor(gray:1,alpha:1);c.fill(rect(0,0,r.width,r.height))
                        }
                        g.drawPet(k,530,220,320,face,3.1,leap:PetLeap(air:1,vertical:velocity))
                        g.draw=nil
                    }
                    return pixels
                }
                if abs(velocity)<=0.18 {
                    // At full tuck both shoulders must stay attached. The far
                    // leg should emerge under the chest, inside the ruff's edge.
                    let chest=mask(.body,front:true),leg=mask(.farFront,front:true)
                    let near=mask(.front,front:true)
                    var farOverlap=0,nearOverlap=0,leadingEdge=0
                    for i in leg.indices {
                        if chest[i]>96 {
                            if leg[i]>96 {farOverlap+=1}
                            if near[i]>96 {nearOverlap+=1}
                        } else if leg[i]>96 && i/w<145 {
                            leadingEdge=max(leadingEdge,face>0 ? i%w:w-1-i%w)
                        }
                    }
                    // In this 320px projection the collar hangs beyond x=188.
                    precondition(farOverlap>100 && nearOverlap>100 && (1...188).contains(leadingEdge),
                                 "\(k) foreleg at \(velocity), face \(face): edge \(leadingEdge)")
                }
                let upper=mask(.back),lower=mask(.hock)
                var overlap=0,protrusion=0
                for x in 0..<w {
                    var top=h,edge=h
                    for y in 0..<h {
                        let i=y*w+x
                        if upper[i]>96 {top=min(top,y)}
                        if lower[i]>96 {
                            edge=min(edge,y)
                            if upper[i]>96 {overlap+=1}
                        }
                    }
                    if top<h {protrusion=max(protrusion,top-edge)}
                }
                precondition(overlap>40 && protrusion<=1,
                             "\(k) hock at \(velocity), face \(face): overlap \(overlap), protrusion \(protrusion)")
            }
        }
    }
    static func checkFlightDuringAttacks(_ g:Game) {
        defer {g.draw=nil}
        for k in [PetKind.hawk,.dragon] {
            for wing:Int? in [nil,1,4,7,10,13] {
                for air in [0.0,0.5,1.0] {
                    var trail=PetTrail()
                    trail.advance(k,1.0/60,x:520,y:0,direction:1,down:air==0,wings:wing,ledges:[],width:1100)
                    // Hold the pet's own animation time fixed while the attack progresses.
                    func body(_ motion:HeroMotion)->CGRect {
                        var frame=CGRect.null
                        g.draw={ink,_,r,_,_,_,_ in
                            if case .pet(let kind,.body)=ink,kind==k {frame=r}
                        }
                        g.petFollower(trail,0,120,1.4,motion:motion,wings:wing)
                        precondition(!frame.isNull)
                        return frame
                    }
                    var motion=HeroMotion(airborne:air)
                    let rest=body(motion)
                    for step in 0...16 {
                        motion.attack=Double(step)/16
                        precondition(body(motion)==rest,"Flying pet followed the rider's attack")
                    }
                }
            }
        }
        print("PASS independent hawk and dragon flight across attacks, jumps and all five wing sets")
    }

    static func checkWagyu(_ g:Game) {
        for hz in [30,60,120] {
            var timer=PetBreath(),starts=[Int](),heard=[Cue]()
            for frame in 1...126*hz {
                if let cue=timer.advance(.wagyu,1/Double(hz)) {
                    heard.append(cue)
                    if cue == .dragonCharge {starts.append(frame)}
                }
            }
            precondition(starts==[60*hz,120*hz] && timer.pose==nil)
            precondition(heard==[.dragonCharge,.wagyuWater,.dragonCharge,.wagyuWater])
        }
        var timer=PetBreath()
        _=timer.advance(.wagyu,59)
        precondition(timer.start(.wagyu) == .dragonCharge && timer.advance(.wagyu,1)==nil)
        precondition(timer.start(.wagyu)==nil && timer.pose?.age==1)
        precondition(timer.advance(.wagyu,0.55) == .wagyuWater)
        precondition(timer.advance(.dragon,1)==nil && timer.pose==nil)
        precondition(timer.advance(.dragon,59) == .dragonCharge)
        precondition(timer.advance(.wagyu,1)==nil && timer.pose==nil)

        let b=g.b,original=b.p,x=b.x,audio=b.audio
        defer {b.p=original;b.x=x;b.audio=audio;g.petTrail=PetTrail();g.draw=nil;g.buttons.removeAll()}
        var cues=[Cue]()
        b.audio={cues.append($0)}
        b.x=g.mid;b.p.kennel[.wagyu]=1;b.p.kennel.active = .wagyu
        g.petTrail.advance(b,0.01);g.render()
        let target=g.buttons.first{$0.action == .petBreath(.wagyu)}!.bounds
        func tap() {g.touch(46,CGPoint(x:target.midX,y:target.midY),true);g.touch(46,nil)}
        tap()
        precondition(g.petTrail.breath.pose?.age==0)
        let start=g.petTrail.point
        b.x+=18;g.petTrail.advance(b,1,sound:b.play)
        tap()
        precondition((start-g.petTrail.point).length>10 && g.petTrail.breath.pose?.age==1)
        var effects=[WaterArt]()
        g.draw={ink,_,_,_,_,_,_ in if case let .water(part)=ink {effects.append(part)}}
        g.buttons.removeAll()
        g.petFollower(g.petTrail,0,80,b.clock,motion:b.heroMotion,wings:nil)
        precondition(!g.buttons.contains{$0.action == .petBreath(.wagyu)})
        precondition(!effects.isEmpty && effects.allSatisfy{$0 == .orbit || $0 == .drop})
        precondition(!effects.contains(.ray))
        g.petTrail.advance(b,0.85,sound:b.play)
        g.petFollower(b.x-500,80)
        precondition(effects.filter{$0 == .ray}.count==2 && cues==[.dragonCharge,.wagyuWater])
        g.petTrail.advance(b,1.2,sound:b.play)
        precondition(g.petTrail.breath.pose==nil)

        for reduced in [false,true] {
            b.p.reduced=reduced
            for face in [-1.0,1.0] {
                for i in 1...82 {
                    let pose=BreathPose(age:PetBreath.charge+Double(i)/100)
                    var eyes=[Joint](),sources=[Joint](),ends=[Joint]()
                    var origin=Joint.zero,water=0.0,fire=0.0
                    g.draw={ink,_,r,angle,_,flip,_ in
                        let middle=Joint(r.midX,r.midY)
                        let half=Joint(face*r.width/2,0).rotated(angle)
                        if ink == .pet(.wagyu,.head) {
                            let scale=r.width/553
                            eyes=[Joint(12,60),Joint(136,67)].map {
                                middle+Joint(face*$0.x*scale,$0.y*scale).rotated(angle)
                            }
                        }
                        if ink == .water(.ray) {
                            precondition(flip == (face<0))
                            sources.append(middle-half);ends.append(middle+half)
                        }
                        if ink == .breath(.waterFlame),r.width>water {
                            water=r.width;origin=middle-half;precondition(flip == (face<0))
                        }
                        if ink == .breath(.flame) {fire=max(fire,r.width)}
                    }
                    var gait=Gait()
                    gait.weight=1;gait.phase=Double(i%23)/23
                    for kind in [PetKind.wagyu,.dragon] {
                        g.drawPet(kind,500,90,kind.fieldHeight,face,pose.age,gait:gait,breath:pose)
                    }
                    precondition(eyes.count==2 && sources.count==2 && (eyes[0]-eyes[1]).length>8)
                    for j in 0...1 {
                        precondition((eyes[j]-sources[j]).length<1e-6)
                        precondition((ends[j]-origin).length<1e-6 && (origin.x-eyes[j].x)*face>0)
                    }
                    precondition(water>0 && abs(water-fire)<1e-6)
                }
            }
        }
        for reduced in [false,true] {
            b.p.reduced=reduced
            for face in [-1.0,1.0] {
                var angles=[Double]()
                var lidSteps=Set<Int>()
                for frame in 0..<180 {
                    let time=Double(frame)/30
                    var parts=[PetPart:(Joint,Double)]()
                    let pose=frame<90 ? nil:BreathPose(age:time-3)
                    g.draw={ink,_,r,angle,alpha,flip,_ in
                        if case let .pet(.wagyu,part)=ink {
                            precondition(flip == (face<0) && alpha==0.75)
                            parts[part]=(Joint(r.midX,r.midY),angle)
                        }
                        if case let .water(part)=ink,let pose,pose.fired<=0 {
                            precondition(part == .orbit || part == .drop)
                        }
                    }
                    var gait=Gait()
                    gait.weight=frame<30 ? 0:1;gait.phase=time.truncatingRemainder(dividingBy:1)
                    g.drawPet(.wagyu,500,90,70,face,time,gait:gait,opacity:0.75,breath:pose)
                    let (body,rock)=parts[.body]!,rider=parts[.angus]!,tail=parts[.angusTail]!
                    let step=reduced ? 0:WagyuRig.eyeStep(time)
                    let strips=parts.keys.filter{if case .angusEyes=$0 {return true};return false}
                    if step>0 {
                        precondition(strips == [.angusEyes(step)])
                        let strip=parts[.angusEyes(step)]!
                        let eyeOffset=(strip.0-rider.0).rotated(-rider.1)
                        precondition(strip.1==rider.1 && (15...17).contains(eyeOffset.x*face) && abs(eyeOffset.y)<1)
                        lidSteps.insert(step)
                    } else {precondition(strips.isEmpty)}
                    let offset=(rider.0-body).rotated(-rock)
                    precondition((23...30).contains(offset.y) && abs(offset.x)<9)
                    precondition((tail.0-rider.0).x*face < -15)
                    // The striped tail must stay behind the rump and curl upward
                    // throughout the stride and the full windup/recoil cycle.
                    let wagyuTail=parts[.tail]!
                    let back=(wagyuTail.0-body).rotated(-rock)
                    precondition(back.x*face < -42 && (1.1...1.8).contains((wagyuTail.1-rock)*face))
                    precondition((tail.0-wagyuTail.0).x*face > 10)
                    angles.append(tail.1-rock)
                }
                let swing=angles.max()!-angles.min()!
                precondition(reduced ? swing<0.0001:swing>0.6)
                precondition(reduced ? lidSteps.isEmpty:lidSteps.contains(WagyuRig.lidSteps) && lidSteps.count>=8)
            }
        }
        for t in [0.0,8.6,17.2] {
            precondition(WagyuRig.eyeStep(t)==0 && WagyuRig.eyeStep(t+2)==WagyuRig.lidSteps)
            precondition(WagyuRig.eyeStep(t+2.45)==0 && WagyuRig.eyeStep(t+2.8)==WagyuRig.lidSteps)
            precondition(WagyuRig.eyeStep(t+4)==0)
        }
        print("PASS Angus wakes and blinks on Wagyu through movement, charge, mirrored tail swings and reduced motion")
        print("PASS Wagyu eye anchors, merged blue jet, minute cadence, tap, mirrored dragon reach and reduced motion")
    }

    static func checkDragonBreath(_ g:Game) {
        let old=g.p,b=g.b
        defer {b.p=old;g.petTrail=PetTrail();g.draw=nil}
        b.p.kennel.counts=[1,1,1,1,1]
        for hz in [30,60,120] {
            var timer=PetBreath(),heard=[Cue]()
            for frame in 1...125*hz {
                if let cue=timer.advance(.dragon,1/Double(hz)) {
                    let expected=60*(heard.count/2+1)*hz+(heard.count%2==0 ? 0:Int(ceil(PetBreath.charge*Double(hz))))
                    precondition(frame==expected)
                    heard.append(cue)
                }
                if frame<60*hz {precondition(timer.pose==nil)}
            }
            precondition(heard==[.dragonCharge,.dragonFire,.dragonCharge,.dragonFire] && timer.pose==nil)
        }
        var timer=PetBreath()
        for other:PetKind? in [.husky,.siamese,.hawk,nil] {
            precondition(timer.advance(.dragon,60) == .dragonCharge)
            precondition(timer.advance(other,120)==nil && timer.pose==nil)
            precondition(timer.advance(.dragon,1)==nil)
            _=timer.advance(nil,1)
        }
        b.p.kennel.active = .dragon
        var heard=[Cue]()
        func step(_ dt:Double) {g.petTrail.advance(b,dt,sound:{heard.append($0)})}
        step(59.8);step(0.2);step(1)
        precondition(g.petTrail.reaction.icon==nil && heard==[.dragonCharge])
        var jaws=0,flames=0
        g.draw={ink,_,_,_,_,_,_ in
            if case .pet(.dragon,.jaw)=ink {jaws+=1}
            if case .breath(.flame)=ink {flames+=1}
        }
        g.petFollower(b.x-500,80)
        precondition(jaws==1 && flames==0)
        step(0.8)
        for _ in 0..<2 {g.petFollower(b.x-500,80)}
        precondition(flames>0 && heard==[.dragonCharge,.dragonFire])
        step(1.3)
        precondition(g.petTrail.breath.pose==nil && g.petTrail.reaction.icon != nil)
        let oldAudio=b.audio
        defer {b.audio=oldAudio}
        b.audio={heard.append($0)}
        let startX=b.x
        defer {b.x=startX}
        b.x=g.mid;step(0.01)
        g.render()
        let target=g.buttons.first{$0.action == .petBreath(.dragon)}!.bounds
        func touchDragon() {
            g.touch(44,CGPoint(x:target.midX,y:target.midY),true)
            g.touch(44,nil)
        }
        heard.removeAll()
        touchDragon();step(1);touchDragon();step(0.6)
        precondition(heard==[.dragonCharge,.dragonFire])
        step(2);step(53.3)
        precondition(heard==[.dragonCharge,.dragonFire,.dragonCharge])
        g.buttons.removeAll()
        g.petFollower(g.petTrail,0,80,b.clock,motion:b.heroMotion,wings:nil)
        precondition(!g.buttons.contains{$0.action == .petBreath(.dragon)})
        var overlap=PetBreath()
        _=overlap.advance(.dragon,59)
        precondition(overlap.start(.dragon) == .dragonCharge && overlap.advance(.dragon,1)==nil)
        precondition(overlap.advance(.dragon,0.56) == .dragonFire)
        let room=DuelRoom(g.p)
        g.enterDuel(room);room.command(.fight)
        for _ in 0..<620 {g.simulate(1.0/120)}
        g.render()
        let targets=g.buttons.filter{$0.action == .petBreath(.dragon)}
        precondition(targets.count==1)
        let hit=targets[0].bounds
        g.touch(45,CGPoint(x:hit.midX,y:hit.midY),true);g.touch(45,nil)
        precondition(room.petTrails[room.side].breath.pose != nil)
        precondition(room.petTrails[1-room.side].breath.pose==nil)
        g.duel=nil;g.clear()
        print("PASS dragon-only minute cadence, jaw, flame, audio, sticker handoff and follower resets")
    }

    static func checkReactions(_ g:Game) {
        let original=g.b.p
        defer {g.b.p=original;g.petTrail=PetTrail();g.draw=nil}
        g.b.p.kennel.counts=[1,1,1,1,1]
        for k in PetKind.allCases {
            for hz in [30,60,120] {
                let dt=1/Double(hz)
                var timer=PetReaction()
                for _ in 1..<(30*hz) {timer.advance(k,dt)}
                precondition(timer.icon==nil)
                timer.advance(k,dt)
                let first=timer.icon!
                for _ in 1..<(4*hz) {timer.advance(k,dt)}
                precondition(timer.icon==first)
                timer.advance(k,dt)
                precondition(timer.icon==nil)
                timer.advance(k,26.05)
                precondition(timer.icon != nil && timer.icon != first && abs(timer.age-0.05)<0.000001)
                timer.advance(k == .dragon ? .hawk:.dragon,0.1)
                precondition(timer.icon==nil)
                timer.advance(nil,31)
                precondition(timer.icon==nil)
            }
            g.b.p.kennel.active=k
            g.petTrail=PetTrail()
            var icons=[CampSticker]()
            g.draw={ink,_,r,_,opacity,_,_ in
                if case let .campSticker(icon,frame)=ink {
                    precondition((0..<CampSticker.frames).contains(frame) && opacity>0)
                    precondition(r.minY>90+k.altitude+k.fieldHeight)
                    icons.append(icon)
                }
            }
            let scroll=g.b.x-530
            g.petTrail.advance(g.b,29.95)
            g.petFollower(scroll,90)
            precondition(icons.isEmpty)
            g.petTrail.advance(g.b,0.35)
            for _ in 0..<2 {g.petFollower(scroll,90)}
            precondition(icons.count==2 && icons[0]==icons[1])
            g.petTrail.advance(g.b,4)
            g.petFollower(scroll,90)
            precondition(icons.count==2)
            g.draw=nil
        }
        print("PASS deployed pets use camp stickers every 30s for 4s, stable across draws, reset on swaps at 30/60/120 Hz")
    }
    // Reconstruct positions from the actual draw calls, including mirroring
    // and depth scaling, to detect drifting shoulders or separated pinions.
    static func checkFalcon(_ g:Game) {
        // Depth comes from scale and layer order, not a different feather tint.
        let pairs:[(PetPart,PetPart)]=[(.wing,.farWing),(.wrist,.farWrist),(.tips,.farTips)]
        for (near,far) in pairs {
            let front=g.paint.fetch(.pet(.hawk,near)),back=g.paint.fetch(.pet(.hawk,far))
            precondition(CFEqual(front.dataProvider!.data!,back.dataProvider!.data!))
        }
        for face in [-1.0,1.0] {
            var turn=[PetPart:Double]()
            var world=[PetPart:(Joint)->Joint]()
            g.draw={ink,_,r,angle,_,flip,_ in
                guard case let .pet(.hawk,part)=ink else {return}
                let s=PetArt.frame(.hawk,part)
                turn[part]=angle*face
                world[part]={p in
                    let d=Joint((p.x-s.midX)*r.width/s.width*(flip ? -1:1),(s.midY-p.y)*r.height/s.height)
                    return Joint(r.midX,r.midY)+d.rotated(angle)
                }
            }
            for i in 0..<96 {
                let phase=Double(i)*2*Double.pi/96
                world.removeAll()
                g.drawPet(.hawk,400,200,190,face,phase/8)
                for far in [true,false] {
                    let arm:PetPart=far ? .farWing:.wing
                    let wrist:PetPart=far ? .farWrist:.wrist
                    let tip:PetPart=far ? .farTips:.tips
                    let elbow=Joint(297,900),hand=Joint(253,793)
                    let root=world[.body]!(Joint(far ? 374:367,far ? 970:972))
                    precondition((world[arm]!(Joint(367,972))-root).length<0.001)
                    precondition((world[arm]!(elbow)-world[wrist]!(elbow)).length<0.001)
                    precondition((world[wrist]!(hand)-world[tip]!(hand)).length<0.001)
                    let sign:Double=far ? -1:1
                    let angle=(turn[arm]!-turn[.body]!)*sign
                    if i==24 {precondition(angle<0.03)}
                    if i==72 {precondition(angle>1.1)}
                    if i==0 { // Wrist rises while primary feathers still point down.
                        precondition((turn[tip]!-turn[wrist]!)*sign>0.45)
                        precondition((turn[wrist]!-turn[arm]!)*sign>0.10)
                    }
                }
            }
            g.draw=nil
        }
        print("PASS matching falcon wing colors, mirrored shoulders, elbow and wrist continuity, feather lag and airborne warp effects")
    }
    static func interface() throws {
        let key="PetTests."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let saves=Saves(d)
        var hero=Profile(job:0)
        hero.nickname="Tester";hero.level=100;hero.highest=50;hero.recommend();hero.lessons=LessonRecord(muted:true)
        var bag=WalkBag();bag.wallet.purchased=100_000;hero.eventItems=bag
        saves.write(hero)
        saves.bossClock=BossClock(signedIn:false,elapsed:{0})
        saves.bossClock.accept(1800000000)
        let g=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        g.play(0)
        checkReactions(g)
        checkWagyu(g)
        checkDragonBreath(g)
        precondition(PetKind.husky.fieldHeight==82.5 && PetKind.siamese.fieldHeight==60)
        precondition(PetKind.dragon.fieldHeight==146 && PetKind.hawk.fieldHeight==76.8)
        for k in [PetKind.husky,.siamese] {
            checkTuckedLegs(g,k)
            let hip=k == .husky ? Joint(185,-354):Joint(527,-578)
            for j in 0..<120 {
                let face=j<60 ? 1.0 : -1.0
                var points=[PetPart:Joint]()
                g.draw={ink,_,r,z,_,flip,_ in
                    guard case let .pet(_,a)=ink else {return}
                    let source=PetArt.frame(k,a)
                    let delta=hip-Joint(source.midX,-source.midY)
                    points[a]=Joint(r.midX,r.midY)+Joint(flip ? -delta.x:delta.x,delta.y).rotated(z)
                }
                var gait=Gait()
                gait.phase=Double(j%60)/60;gait.weight=1
                g.drawPet(k,540,40,k.artHeight,face,Double(j)/24,gait:gait)
                precondition((points[.body]!-points[.back]!).length<0.001)
                precondition(points[.hock] != nil && points[.paw] != nil)
            }
        }
        g.draw=nil
        for k in [PetKind.husky,.siamese] {
            for hz in [30,60,120] {
                var model=hero
                model.kennel.counts=[1,1,1,1,1];model.kennel.active=k
                let b=Battle(model),dt=1.0/Double(hz)
                b.load(1);b.ledges=[];b.enemies=[]
                var trail=PetTrail()
                func tick() {
                    trail.advance(b,dt);b.move(dt);b.age+=dt
                }
                for _ in 0..<hz {tick()}
                b.jump()
                let start=trail.point
                for j in 0..<(2*hz) {
                    if j==hz/3 {b.jump()}
                    tick()
                    precondition(trail.point==start && trail.warp.opacity==1)
                }
                precondition(b.grounded)

                // Remain on the old floor until both paws fit behind the rider.
                b.x=600;b.ledges=[Ledge(x:806,y:152,w:472)]
                b.p.looks=Wardrobe(owned:[12,13,14],wearing:[12,13,14])
                for _ in 0..<hz {tick()}
                let origin=trail.point
                b.jump()
                for _ in 0..<(2*hz) {
                    tick()
                    precondition(trail.point==origin && trail.warp.opacity==1)
                }
                precondition(b.y==152 && trail.point.y==0)
                let gap=k.followDistance(13)
                precondition(gap==(k == .husky ? 162:142) && k.trailingDistance==(k == .husky ? 95:84))
                b.x=570+gap+25
                for _ in 0..<hz {tick();precondition(trail.point==origin)}
                b.x=840
                var dimmed=false
                for _ in 0..<hz {
                    tick()
                    if trail.warp.opacity<0.2 && trail.warp.light>0.5 {dimmed=true}
                    precondition(trail.point.y==0 || trail.point.y==152)
                }
                precondition(dimmed && trail.point==Joint(840-gap,152))
                b.x=996
                for _ in 0..<hz {tick()}
                let held=trail.point
                b.face = -1
                for _ in 0..<hz {
                    tick()
                    precondition(trail.point==held && trail.warp.opacity==1 && trail.warp.light==0)
                }
                // Until the new side is supported and the pet has fully faded,
                // passing through its sprite must not displace its feet.
                for _ in 0..<45 {
                    b.x-=4;tick()
                    if trail.face==1 {precondition(trail.point==held)}
                    precondition(trail.point.y==152)
                }
                for _ in 0..<hz {tick()}
                precondition(trail.face == -1 && abs(trail.point.x-b.x-gap)<0.01)
                b.face=1;tick();b.face = -1
                for _ in 0..<hz {tick()}
                precondition(trail.face == -1 && trail.warp.opacity==1)
                b.descend()
                for _ in 0..<hz {
                    tick()
                    if !b.grounded {precondition(trail.point.y==152)}
                }
                precondition(trail.point.y==0)
                b.load(2);tick()
                precondition(trail.point.y==0)
            }
        }
        print("PASS grounded waits, double jumps, footprint checks, blocked turns and warp at 30/60/120 Hz")
        for hz in [30,60,120] {
            let dt=1.0/Double(hz)
            for k in [PetKind.husky,.siamese,.wagyu] {
                for dir in [-1.0,1.0] {
                    var path=PetTrail()
                    let ledge=Ledge(x:850,y:151,w:300)
                    func advance(_ x:Double,_ facing:Double) {
                        path.advance(k,dt,x:x,y:151,direction:facing,down:true,wings:13,
                                     ledges:[ledge],width:1800)
                    }
                    let edge=850+147*dir
                    advance(edge,dir)
                    let held=path.point
                    let crossing=Int(k.followDistance(13))+4
                    for i in 0...crossing {
                        advance(edge-Double(i)*dir,-dir)
                        precondition(path.point==held && path.face==dir && path.warp.opacity==1)
                        precondition(path.gait.weight==0 && path.warp.light==0)
                    }
                    precondition((edge-Double(crossing)*dir-held.x)*dir<0)
                    // Losing the new foothold before the handoff cancels the relocation.
                    let valid=850-72*dir
                    advance(valid,-dir)
                    precondition(path.warp.opacity<1 && path.point==held)
                    for _ in 0..<hz {advance(850,-dir);precondition(path.point==held)}
                    precondition(path.warp.opacity==1)
                    for _ in 0..<hz {
                        let old=path.point
                        advance(valid,-dir)
                        if path.point != old {precondition(path.warp.opacity==0)}
                    }
                    precondition(path.face == -dir && path.point==Joint(valid+dir*k.followDistance(13),151))
                }
            }
            for k in [PetKind.hawk,.dragon] {
                var path=PetTrail()
                func fly(_ x:Double,_ y:Double,_ facing:Double) {
                    path.advance(k,dt,x:x,y:y,direction:facing,down:false,wings:13,ledges:[],width:1800)
                }
                fly(900,100,1)
                fly(900,100,-1)
                for _ in 0..<hz {fly(900,100,1);precondition(path.face==1)}
                precondition(path.warp.opacity==1)
                for dir in [-1.0,1.0] {
                    var changes=0
                    for i in 0..<hz {
                        let x=900+dir*Double(i)*110*dt,y=100+75*sin(Double(i)*dt*6)
                        let old=path.face
                        fly(x,y,dir)
                        precondition(path.point.y==y && (x-path.point.x)*path.face>=k.trailingDistance-12.01)
                        if path.face != old {
                            precondition(path.warp.opacity==0 && path.warp.light==1)
                            changes+=1
                        }
                    }
                    precondition(changes==1 && path.face==dir && path.warp.opacity==1)
                }
            }
        }
        print("PASS narrow platform pass-through, cancelled warps and airborne turn fades at 30/60/120 Hz")
        for k in PetKind.allCases {
            var lights=[String]()
            g.draw={ink,_,_,_,_,_,_ in
                if case let .flare(name,_)=ink {lights.append(name)}
            }
            g.petWarpLight(k,400,200,1,1)
            precondition(lights.prefix(2)==["ring","haze"])
            precondition(lights.filter{$0=="star"}.count==(k.airborne ? 0:6))
        }
        g.draw=nil
        checkFalcon(g)
        checkFlightDuringAttacks(g)
        let runner=Battle(hero)
        for k in PetKind.allCases {
            runner.p.kennel.counts=[1,1,1,1,1];runner.p.kennel.active=k
            runner.x=300;runner.y=0;runner.face=1
            var trail=PetTrail()
            trail.advance(runner,1.0/60)
            precondition(trail.kind==k && trail.point.x==runner.x-k.trailingDistance)
            if !k.airborne {precondition(k.trailingDistance>73 && k.altitude==0)}
            for _ in 0..<30 {runner.x+=3;trail.advance(runner,1.0/60)}
            precondition(trail.gait.weight==1 && trail.point.x<runner.x)
            if k.airborne {
                runner.y=170;trail.advance(runner,1.0/60)
                precondition(trail.point.y==runner.y && k.altitude==PetKind.dragon.altitude)
                precondition(k.trailingDistance==PetKind.dragon.trailingDistance && k.altitude<HeroPose.height)
                precondition(runner.x-trail.point.x<=k.trailingDistance+12)
                // Both flying pets follow the rider down immediately, even while turning.
                runner.y=0;runner.face = -1
                trail.advance(runner,1.0/60)
                precondition(trail.point.y==runner.y && trail.face==1 && trail.warp.opacity<1)
            }
            runner.face = -1
            for _ in 0..<110 {trail.advance(runner,1.0/60)}
            precondition(trail.face == -1 && trail.gait.weight==0 && trail.point.x>runner.x)
            var pieces=[PetPart:Double]()
            g.draw={ink,_,_,rotation,_,_,_ in
                if case let .pet(_,part)=ink {pieces[part]=rotation}
            }
            g.drawPet(k,400,200,100,1,0)
            precondition(pieces[.body] != nil && pieces[.eyes]==nil)
            let joint:PetPart = k == .hawk ? .wing:.tail
            let rest=pieces[joint]
            g.drawPet(k,400,200,100,1,2.67-0.76*Double(k.rawValue))
            precondition(pieces[.eyes] != nil && pieces[joint] != rest)
            g.draw=nil
        }
        print("PASS companion spacing, jumps, facing, gait, wing or tail motion and blink for all five pets")
        func tap(_ a:Action) {
            g.render()
            guard let r=g.buttons.first(where:{$0.action==a})?.bounds else {fatalError("missing \(a) \(g.b.screen) \(g.buttons.map(\.action))")}
            g.touch(1,CGPoint(x:r.midX,y:r.midY),true);g.touch(1,nil)
        }
        func preview(_ name:String) {
            for (size,tablet) in [(CGSize(width:844,height:390),false),(CGSize(width:1180,height:820),true)] {
                let v=GameViewport(size:size,side:tablet ? 0:47,bottom:20,tablet:tablet)
                g.resize(v)
                var cardBonuses=[CGRect]()
                let bonus=g.tr("pet.wagyuAdventure")
                let pic=canvas(g.w,g.h,0.78){c,_ in
                    g.draw={ink,img,r,z,a,flip,plus in
                        if case .label(let text,_,_,_)=ink,text==bonus {cardBonuses.append(r)}
                        c.saveGState();c.setAlpha(a);c.translateBy(x:r.midX,y:r.midY);c.rotate(by:z)
                        if flip {c.scaleBy(x:-1,y:1)}
                        if plus {c.setBlendMode(.plusLighter)}
                        c.draw(img,in:rect(0,0,r.width,r.height));c.restoreGState()
                    }
                    g.render();g.draw=nil
                }
                if ["empty","team","away","ready","english"].contains(name) {
                    let chest=g.buttons.first{$0.action == .pet(.shop) || $0.action == .pet(.bag)}!.bounds
                    precondition(abs(chest.maxX-g.mid-443.5)<0.1)
                    precondition(cardBonuses.count==1)
                    let bonusRect=cardBonuses[0]
                    let eye=g.buttons.first{$0.action == .pet(.preview(.wagyu))}!.bounds
                    precondition(bonusRect.minX>=eye.minX && bonusRect.maxX<=eye.maxX+122)
                    precondition(!g.buttons.contains{$0.bounds.intersects(bonusRect)})
                }
                for (i,button) in g.buttons.enumerated() where g.b.screen != .field {
                    // Full-card viewer has an intentional background tap-to-close target.
                    if g.enlargedCard != nil && i==0 && button.action == .closeCard {continue}
                    let r=v.viewRect(button.bounds)
                    precondition(r.minX>=0 && r.maxX<=size.width && r.minY>=0 && r.maxY<=size.height)
                    for other in g.buttons.dropFirst(i+1) {precondition(!button.bounds.intersects(other.bounds),"\(button.action) overlaps \(other.action)")}
                }
                if ProcessInfo.processInfo.environment["SNAP"] != nil {
                    let file=URL(fileURLWithPath:"Preview/pets-\(name)-\(Int(size.width)).png")
                    let out=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
                    CGImageDestinationAddImage(out,pic,nil);precondition(CGImageDestinationFinalize(out))
                }
            }
        }
        tap(.menu(.more));preview("more");tap(.menu(.pets));preview("empty")
        let initial=g.p.pets
        let language=g.language,clock=g.b.clock
        g.b.clock=2
        for lang in Language.allCases {
            g.language=lang;g.words=lang.resources(g.paint.root)
            tap(.pet(.preview(.husky)));tap(.pet(.turn));tap(.pet(.pose(.run)))
            tap(.pet(.story))
            for kind in PetKind.allCases {
                precondition(g.petView.readingStory && g.petView.preview==kind)
                let story=g.tr(kind.key+".story")
                precondition((4...6).contains(story.split(separator:"|").count))
                precondition(g.tr(kind.key+".title") != kind.key+".title")
                preview("story-\(lang.rawValue)-\(kind.rawValue)")
                precondition(g.buttons.allSatisfy{if case .pet(.preview)=$0.action {return true};return $0.action == .resume})
                if kind != .wagyu {tap(.pet(.preview(PetKind(rawValue:kind.rawValue+1)!)))}
            }
            g.petAction(.fight(.wagyu));g.act(.petBreath(.wagyu))
            precondition(g.petView.breath.pose==nil)
            tap(.resume)
            precondition(!g.petView.readingStory && g.petView.preview == .wagyu)
            precondition(g.petView.trial.facing == -1 && g.petView.trial.pose == .run)
            tap(.pet(.story));tap(.pet(.preview(.husky)));tap(.pet(.preview(.wagyu)))
            tap(.resume);tap(.resume)
            precondition(g.petView.preview==nil && g.p.pets==initial && saves.load(g.p.job)?.pets==initial)
        }
        g.language=language;g.words=language.resources(g.paint.root);g.b.clock=clock
        print("PASS all five stories in both languages, locked previews, paging, return and save isolation")
        tap(.petBreath(.wagyu))
        precondition(g.petView.preview == .wagyu && g.petView.breath.pose?.age==0)
        g.petView.tickFlight(2);preview("wagyu-water")
        tap(.petBreath(.wagyu));precondition(g.petView.breath.pose?.age==2)
        tap(.resume)
        tap(.petBreath(.dragon))
        precondition(g.petView.preview == .dragon && g.petView.breath.pose != nil)
        g.petView.tickFlight(3)
        tap(.petBreath(.dragon));preview("dragon")
        precondition(g.petView.breath.pose != nil)
        for dir in [-1.0,1.0] {
            tap(.pet(.turn))
            g.petView.tickFlight(1.0/60)
            precondition(g.petView.flightFace != dir && g.petView.flightWarp.opacity<1)
            for _ in 0..<40 {g.petView.tickFlight(1.0/60)}
            precondition(g.petView.flightFace==dir && g.petView.flightWarp.opacity==1)
        }
        tap(.pet(.preview(.wagyu)));tap(.pet(.pose(.run)));preview("wagyu")
        tap(.pet(.preview(.husky)));tap(.pet(.pose(.run)));preview("running")
        tap(.pet(.turn));tap(.pet(.pose(.strike)));preview("strike")
        precondition(g.petView.trial.facing == -1 && g.petView.trial.pose == .strike)
        tap(.resume)
        precondition(g.petView.preview==nil && g.p.pets==initial && saves.load(g.p.job)?.pets==initial)
        tap(.pet(.shop));preview("purchase");tap(.diamonds(.quantity(.petBox,11)))
        tap(.diamonds(.confirm(.item(.petBox))))
        precondition(g.purchaseResult?.cost==10_989 && g.p.walkBag.diamonds==89_011)
        tap(.diamonds(.acknowledge));preview("shop")
        tap(.resume);tap(.pet(.bag));tap(.pet(.inspect));preview("unbox");tap(.bagCount(11));tap(.bagCount(10));tap(.pet(.open));preview("result")
        precondition(g.p.kennel.boxes==1 && g.bagRun?.used==10)
        tap(.activity(.cancel));tap(.pet(.inspect));tap(.pet(.open))
        precondition(g.p.kennel.boxes==0 && g.bagRun?.used==1)
        tap(.activity(.cancel));tap(.resume)
        g.b.p.kennel.counts=[7,3,2,4,2];saves.write(g.p)
        tap(.menu(.more));tap(.menu(.pets));tap(.pet(.fight(.dragon)));preview("team")
        tap(.pet(.choose(.wagyu)));preview("wagyu-map");tap(.pet(.cancel))
        tap(.pet(.choose(.dragon)));tap(.pet(.zone(0)));tap(.pet(.map(10)));preview("map")
        let choice=g.cardPick,stock=g.p.pets
        for n in 1...50 {
            g.petAction(.map(n))
            g.render()
            let ids=g.buttons.compactMap{item->Int? in
                if case .viewCard(let id)=item.action {return id}
                return nil
            }
            precondition(ids==Stage(n).pair && ids.allSatisfy{$0<25})
        }
        tap(.pet(.map(45)));preview("sky")
        tap(.viewCard(Stage(45).pair[0]));preview("drop")
        tap(.viewCard(Stage(45).pair[1]))
        precondition(g.enlargedCard==Stage(45).pair[1])
        tap(.closeCard)
        precondition(g.petView.map==45 && g.enlargedCard==nil && g.cardPick==choice)
        precondition(g.petView.sending == .dragon && g.p.pets==stock)
        tap(.pet(.zone(0)));tap(.pet(.map(10)))
        tap(.pet(.send(.dragon,10)))
        precondition(g.p.activePet == .dragon && g.p.kennel.trips.count==1 && !g.petsDue)
        tap(.pet(.choose(.husky)));tap(.pet(.zone(0)));tap(.pet(.map(10)));g.render()
        precondition(!g.buttons.contains{$0.action == .pet(.send(.husky,10))})
        tap(.pet(.map(1)));tap(.pet(.send(.husky,1)))
        tap(.pet(.choose(.wagyu)));tap(.pet(.zone(0)));tap(.pet(.map(2)));tap(.pet(.send(.wagyu,2)));preview("away")
        precondition(g.p.kennel.trip(.wagyu)?.map==2)
        let away=g.p.pets
        tap(.pet(.preview(.husky)));tap(.pet(.preview(.siamese)));tap(.pet(.preview(.hawk)));preview("hawk")
        tap(.resume)
        precondition(g.p.pets==away && g.p.activePet == .dragon && saves.load(g.p.job)?.pets==away)
        print("PASS all 50 stage card pairs, selection restore and non-destructive pet previews")
        tap(.resume);g.simulate(0.02);preview("field")
        saves.bossClock.accept(1800018001)
        precondition(g.petsDue)
        tap(.menu(.more));preview("badge");tap(.menu(.pets));preview("ready")
        for trip in g.p.kennel.trips {
            let before=g.p.bestiary ?? Bestiary()
            tap(.pet(.collect(trip.id)));preview("receipt")
            precondition(g.petView.receipt?.trip==trip)
            let saved=saves.load(g.p.job)!.bestiary!
            precondition(saved==g.p.bestiary && saved.total==before.total+trip.kills)
            for row in trip.hunts! {
                precondition(saved.counts[row.species]==before.counts[row.species]+row.kills)
            }
            tap(.resume)
        }
        precondition(!g.petsDue && saves.load(0)?.pets==g.p.pets)
        g.language = .en;g.words=Language.en.resources(g.paint.root);preview("english")
        print("PASS shop, bag single/multi-open, deploy, travel, red dots, claim and iPhone/iPad geometry")
    }
}
