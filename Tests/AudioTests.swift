import AVFoundation
import Foundation

@main struct AudioTests {
    static func exclusivePlayback() {
        var voices=EffectVoices()
        func node(_ cue:Cue,_ time:Double,_ duration:Double=0.6)->Int? {
            voices.next(for:cue,at:time,duration:duration)
        }
        let combat=node(.combat(.impact),0)!
        precondition(node(.combat(.miss),0.1)==combat)
        let spell=node(.combat(.skill("Meteor Storm")),0.2,1.96)!
        let boss=node(.combat(.boss(25,.quake)),0.2)!
        precondition(Set([combat,spell,boss]).count==3)
        for t in [0.21,0.275,0.34] {precondition(node(.skillImpact,t)==combat)}
        precondition(node(.combat(.impact),0.2)==nil && node(.combat(.miss),0.35)==nil)
        precondition(node(.combat(.skill("Vanish")),0.4,0.46)==spell)
        precondition(node(.combat(.impact),0.85)==nil)
        precondition(node(.combat(.impact),0.87)==combat)
        let movement=node(.jump,0.25)!
        precondition(movement==node(.jump,0.30) && ![combat,spell,boss].contains(movement))
        let drink=node(.event(.drink),0.3,0.7)!
        precondition(node(.event(.drink),0.3)==nil && node(.event(.drink),0.9)==nil)
        precondition(node(.event(.drink),1.01)==drink && ![movement,spell,combat,boss].contains(drink))
        let loot=node(.loot,1)!
        precondition(Set([combat,spell,boss,loot]).count==4)
        for _ in 0..<60 {
            let effect=node(.up,1)!
            precondition(effect != combat && effect != loot && node(.loot,1)==loot)
            precondition(node(.combat(.impact),1)==combat)
        }
    }

    static func basics(_ job:Int) {
        let battle=Battle(Profile(job:job),seed:44)
        var heard=[CombatSound]()
        battle.audio={if case .combat(let sound)=$0 {heard.append(sound)}}
        battle.enemies=[]
        battle.cast(0)
        precondition(heard.isEmpty)
        for _ in 0..<80 {battle.tick(1.0/120)}
        precondition(heard==[.miss])
        heard=[]
        let targets=(0..<3).map{Foe(0,1,battle.x+90+Double($0),0,0)}
        battle.enemies=targets
        battle.cast(0)
        precondition(heard.isEmpty)
        for _ in 0..<26 {battle.tick(1.0/120)}
        if job==1 || job==2 {precondition(heard.isEmpty)}
        for _ in 0..<54 {battle.tick(1.0/120)}
        precondition(heard==[.impact] && targets[0].hp<targets[0].full)
        if job==1 || job==2 {precondition(targets.allSatisfy{$0.hp<$0.full})}
        heard=[]
        let evasive=Foe(0,100,battle.x+90,0,0)
        precondition(battle.p.hitRate(evasive.reference,level:100)==0)
        battle.enemies=[evasive]
        battle.cast(0)
        for _ in 0..<80 {battle.tick(1.0/120)}
        precondition(heard==[.miss] && evasive.hp==evasive.full)
        heard=[]
        battle.p.levels.effects.muted=true
        battle.cast(0)
        for _ in 0..<80 {battle.tick(1.0/120)}
        precondition(heard.isEmpty)
    }

    static func awards(_ art:URL) throws {
        var voices=EffectVoices(),clips=Set<Data>()
        for sound in EventSound.allCases {
            let pcm=try sound.load(from:art)
            let data=UnsafeBufferPointer(start:pcm.floatChannelData![0],count:Int(pcm.frameLength))
            let peak=data.map{abs($0)}.max()!
            precondition(peak>0.002 && peak<1 && clips.insert(Data(buffer:data)).inserted)
            print(sound.filename,peak)
        }
        let coin=voices.next(for:.event(.gold),at:0,duration:0.28)!
        precondition(voices.next(for:.event(.gold),at:0.01,duration:0.28)==nil)
        precondition(voices.next(for:.event(.gold),at:0.15,duration:0.28)==coin)
        let key="Awards."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let game=Game(art,Saves(d))
        var heard=[Cue]()
        game.cues={heard.append($0)}
        game.play(0)
        heard=[]
        game.act(.menu(.bag));game.act(.resume)
        precondition(heard==[.event(.openPage),.event(.closePage)])
        let b=game.b
        b.p.baseXP=b.p.need-1;b.p.mastery.xp=b.p.mastery.need-1
        let coins=b.p.coins
        b.reward(Foe(0,1,b.x+90,0,0))
        precondition(b.p.coins>coins && !heard.contains(.event(.gold)) && heard.contains(.event(.level)))
        precondition(b.promotion?.job==true && b.promotion?.base==true)
        b.cardDrops=CardDrops()
        b.grantCard(Foe(0,1,b.x,0,0),milestone:true)
        precondition(heard.last == .event(.card))
        b.cardDrops=CardDrops();game.act(.menu(.bag))
        b.p.bag=[Gear(slot:1,level:1,rarity:0)]
        game.act(.gear(0));heard=[];game.act(.sell)
        precondition(heard.contains(.event(.gold)))
        b.p.stones.add(25)
        game.workshop=Workshop(mode:.forge,target:b.p.worn[0].id)
        heard=[]
        game.act(.smith(.strike));game.simulate(0.77)
        precondition(heard==[.event(.forge)])
        game.simulate(0.02);game.simulate(0.4)
        precondition(heard==[.event(.forge),.event(.success)])
        game.act(.smith(.done))
        #if DEBUG
        b.p.trialForge=Array(repeating:ForgeRate(success:0,lock:0),count:4)
        game.act(.smith(.strike));game.simulate(1.2)
        precondition(heard.last == .event(.failure))
        game.act(.smith(.done))
        #endif
        let stone=Affix(1,5)
        b.p.stones.add(1,option:stone)
        game.workshop=Workshop(mode:.review,target:b.p.worn[0].id,option:stone,snapshot:b.p.worn[0])
        game.act(.smith(.accept))
        precondition(heard.contains(.event(.fusion)) && !heard.contains(.event(.fusionSuccess)))
        game.simulate(0.76);precondition(!heard.contains(.event(.fusionSuccess)))
        game.simulate(0.03);game.simulate(1.0)
        precondition(heard.filter{$0 == .event(.fusionSuccess)}.count==1)
        print("PASS window pair, payouts, dual track, card, forge timing, fusion and voice limits")
    }

    static func consumables(_ art:URL) {
        let key="AudioUse."+UUID().uuidString,d=UserDefaults(suiteName:key)!
        defer {d.removePersistentDomain(forName:key)}
        let game=Game(art,Saves(d))
        var heard=[Cue]()
        game.cues={heard.append($0)}
        game.play(0)
        let b=game.b
        heard=[]
        precondition(!b.drink(0) && heard.isEmpty)
        b.hp=1;b.mp=1;b.p.supplies.counts[6]=1;b.p.supplies.counts[7]=1
        for i in 0..<4 {game.act(.drink(i));game.act(.drink(i))}
        precondition(heard==Array(repeating:.event(.drink),count:4))
        game.act(.menu(.bag));game.act(.category(true))
        b.p.watch=EngineerWatch(day:1)
        b.p.dailyBoxes=1;b.p.dailyBottles=1;b.p.giftEXP=1;b.p.giftJob=1
        var bag=b.p.walkBag
        bag.delivered=[1,1,1,0,0,1];b.p.eventItems=bag
        func use(_ action:Action) {
            heard=[];game.act(action);game.act(action)
            precondition(heard==[.event(.success)],"Unexpected sound for \(action): \(heard)")
        }
        game.act(.watch(.inspect));use(.watch(.use(1)))
        for item in [WalkPrize.base,.job,.box,.gearBox] {
            game.act(.activity(.select(item)));use(.activity(.confirm(item)))
            game.walking.resetPanel()
        }
        for (open,consume) in [(DailyAction.gift(.base),DailyAction.useGift(.base)),(.gift(.job),.useGift(.job)),(.box,.openBox),(.bottle,.drink)] {
            game.act(.daily(open));use(.daily(consume));game.act(.daily(.back))
        }
        precondition(b.promotion != nil)
        print("PASS potion, buffs, watch, EXP, Job, card, equipment and gold box effects")
    }
    static func lifecycle() {
        var focus=AudioFocus()
        precondition(!focus.wantsPlayback)
        focus.scene(active:true)
        for _ in 0..<20 {
            let old=focus.generation
            precondition(focus.canRetry(old))
            focus.scene(active:false)
            focus.interruption(began:true)
            precondition(!focus.wantsPlayback)
            // Return with no interruption-ended notification.
            focus.scene(active:true)
            precondition(focus.wantsPlayback && !focus.canRetry(old))
            focus.interruption(began:true)
            precondition(!focus.wantsPlayback)
            focus.interruption(began:false)
            precondition(focus.wantsPlayback)
            focus.scene(active:false)
            focus.interruption(began:false)
            precondition(!focus.wantsPlayback)
            focus.scene(active:true)
        }
        print("PASS foreground, missing interruption end, stale retries and inactive interruption end")
    }

    static func hits() {
        for (job,id,count) in [(1,6,3),(0,9,1),(1,9,3),(2,9,1),(3,9,4)] {
            var profile=Profile(job:job)
            profile.level=100;profile.unlockedClass=3;profile.mastery.level=120;profile.recommend()
            profile.mastery.ranks[id]=1
            for n in [0,1,10] {
                let battle=Battle(profile,seed:44)
                let targets=(0..<n).map{Foe(0,1,battle.x+86+Double($0),0,0)}
                for f in targets {f.hp=1e8;f.stun=5}
                battle.enemies=targets
                var impacts=[Double]()
                battle.audio={cue in
                    if case .skillImpact=cue {impacts.append(battle.age)}
                    precondition(cue != .combat(.impact) && cue != .combat(.miss))
                }
                battle.cast(id)
                for _ in 0..<205 {battle.tick(1.0/120)}
                precondition(impacts.count==(n==0 ? 0:count))
                precondition(targets.allSatisfy{$0.hp<1e8})
                if n>0 && id==6 {
                    for (actual,expected) in zip(impacts,[0.6,0.8,1.0]) {
                        precondition(abs(actual-expected)<0.009)
                    }
                }
                battle.audio=nil
            }
        }
        let missed=Battle(Profile(job:1),seed:44)
        let target=Foe(0,100,missed.x+90,0,0)
        var sounds=[Cue]()
        missed.audio={sounds.append($0)}
        missed.resolve(Strike(id:5,x:target.x,y:target.mid,direction:1,delay:0,factor:1,phase:0,targets:[target]))
        precondition(target.hp==target.full && sounds.isEmpty)
        print("PASS one contact per connected phase for 1 and 10 targets, no contact for empty or evaded skills")
    }

    static func bossCasts()->Set<CombatSound> {
        var observed=Set<CombatSound>()
        for (i,patterns) in Species.cycles.enumerated() {
            let b=Battle(Profile(job:0),seed:710)
            for pattern in patterns {
                let boss=Foe(25+i,20+i*20,b.x+85,0,80)
                b.inv=10;boss.target=b.x;boss.pattern=pattern;boss.cast=0.1
                var heard=[Cue]()
                b.audio={heard.append($0)}
                b.think(boss,0.05)
                precondition(heard.isEmpty)
                b.think(boss,0.05)
                if boss.duration>0 {b.think(boss,boss.duration)}
                let sound=CombatSound.boss(25+i,pattern)
                precondition(heard==[.combat(sound)])
                observed.insert(sound)
            }
            let normal=Foe(0,1,b.x+85,0,0)
            normal.cast=0.01
            b.audio={_ in preconditionFailure("Ordinary enemy played a boss cue")}
            b.think(normal,0.02)
        }
        precondition(observed.count==21)
        print("PASS five boss rotations, one cue per release including fan, ring, quake and landing")
        return observed
    }

    static func worldBoss(_ art:URL) throws {
        let meteor=CombatSound.skill("Meteor Storm")
        let sample=try meteor.load(from:art)
        var clips=[Cue.combat(meteor):sample]
        loadWorldBossSounds(from:art,into:&clips)
        precondition(clips[.worldBoss(.rain)] === sample)
        let astra=clips[.worldBoss(.beam)]!
        loadPetSounds(from:art,into:&clips)
        let water=clips[.wagyuWater]!
        precondition(water.format.sampleRate==44100 && water.frameLength==52920 && water !== clips[.dragonFire])
        let waterPeak=UnsafeBufferPointer(start:water.floatChannelData![0],count:Int(water.frameLength)).map{abs($0)}.max()!
        precondition(abs(waterPeak*EffectVoices.petVolume-0.18)<0.005)
        let fire=clips[.dragonFire]!
        precondition(clips[.worldBoss(.beam)] === astra && fire !== astra)
        precondition(fire.format.sampleRate==44100 && fire.frameLength==52920)
        let peak=UnsafeBufferPointer(start:fire.floatChannelData![0],count:Int(fire.frameLength)).map{abs($0)}.max()!
        precondition(EffectVoices.petVolume==0.60 && abs(peak*EffectVoices.petVolume-0.18)<0.002)
        let charge=clips[.dragonCharge]!
        precondition(abs(Double(charge.frameLength)/charge.format.sampleRate-PetBreath.charge)<0.001)
        var voices=EffectVoices()
        let skill=voices.next(for:.combat(meteor),at:0,duration:1.96)
        let boss=voices.next(for:.combat(.boss(25,.quake)),at:0,duration:1)
        let pet=voices.next(for:.dragonCharge,at:0,duration:PetBreath.charge)!
        precondition(pet==EffectVoices.pet && pet != boss && pet != skill)
        precondition(voices.next(for:.dragonFire,at:PetBreath.charge,duration:1.20)==pet)
        precondition(voices.next(for:.wagyuWater,at:PetBreath.charge,duration:1.20)==pet)
        for pattern in [Pattern.rain,.beam,.fan] {
            let cue=Cue.worldBoss(pattern)
            let clip=clips[cue]!
            if pattern != .rain {
                let samples=UnsafeBufferPointer(start:clip.floatChannelData![0],count:Int(clip.frameLength))
                precondition(abs(samples.map{abs($0)}.max()!-0.30)<0.002)
                precondition(clip.frameLength==(pattern == .beam ? 38_016:134_784))
            }
            precondition(voices.next(for:cue,at:0.1,duration:1)==boss && boss != skill)
            let battle=Battle(Profile(job:0)),fight=WorldFight(UUID(),0)
            fight.setup(battle,WorldFight.maxHP)
            battle.inv=100
            var heard=[Cue]()
            battle.audio={heard.append($0)}
            fight.targets=[battle.x-186,battle.x,battle.x+186]
            fight.pattern=pattern
            fight.tell=0.01
            for _ in 0..<90 {
                battle.age+=1.0/60
                fight.advance(battle,1.0/60)
            }
            precondition(heard==[cue])
            battle.p.levels.effects.muted=true
            battle.play(cue)
            precondition(heard==[cue])
        }
        print("PASS World Boss beam, spread and shared Meteor Storm, one sound per cast, mute and separate voice")
    }

    static func combat(_ art:URL) throws {
        exclusivePlayback();lifecycle();hits()
        precondition(CombatSound.impact.filename=="critical.wav")
        precondition(CombatSound.miss.filename=="miss_slash.wav")
        let sounds=CombatSound.allCases
        precondition(sounds.count==53 && Set(sounds.map{$0.filename}).count==53)
        var waveforms=Set<Data>()
        for sound in sounds {
            let pcm=try sound.load(from:art)
            precondition(pcm.format==AVAudioFormat(standardFormatWithSampleRate:44100,channels:1))
            let samples=UnsafeBufferPointer(start:pcm.floatChannelData![0],count:Int(pcm.frameLength))
            let peak=samples.map{abs($0)}.max()!
            switch sound {
            case .impact:precondition(abs(peak/0.34-0.70)<0.001)
            case .miss:precondition(abs(peak-0.417)<0.001)
            case .skill:precondition(abs(peak-0.395)<0.001)
            case .boss:precondition(abs(peak-0.30)<0.002)
            }
            precondition(waveforms.insert(Data(buffer:samples)).inserted)
        }
        var observed=Set<CombatSound>()
        for job in 0...3 {
            basics(job)
            var p=Profile(job:job)
            p.level=100;p.unlockedClass=3;p.mastery.level=120;p.recommend()
            p.cardBook=CardBook()
            for card in [MonsterCard.daruma,MonsterCard.takomaru] {
                p.cardBook?.collect(card,100);p.cardBook?.toggle(card)
            }
            for id in 1...Skill.seeker where Skill.active(id) {
                if !Skill.card(id) {p.mastery.ranks[id]=1}
                let battle=Battle(p,seed:44)
                let target=Foe(0,1,battle.x+90,0,0)
                target.hp=1e8
                battle.enemies=[target]
                let sound=CombatSound.skill(p.skill(id).name)
                var heard=[Cue]()
                battle.audio={heard.append($0)}
                if !Skill.card(id) {
                    battle.mp=0;battle.cast(id);precondition(heard.isEmpty)
                    battle.mp=p.maxMP
                }
                battle.cast(id);battle.cast(id)
                precondition(heard==[.combat(sound)] && heard[0].heavy==(id==9))
                for _ in 0..<166 {battle.tick(1.0/120)}
                precondition(heard.filter{if case .combat=$0 {return true};return false}==[.combat(sound)])
                observed.insert(sound)
            }
        }
        precondition(observed.count==30)
        precondition(observed.union(bossCasts())==Set(sounds).subtracting([.miss,.impact]))
        print("PASS 52 distinct WAVs, four classes, empty/evaded/connected attacks, flight, 30 skills, mute and priority")
    }
    static func main() throws {
        let art=URL(fileURLWithPath:"Art",isDirectory:true)
        let b=Battle(Profile(job:0))
        var moves=0
        b.audio={if $0 == .jump {moves+=1}}
        for _ in 0..<3 {b.jump();b.move(1.0/60)}
        precondition(moves==2)
        b.evade();b.evade()
        precondition(moves==3)
        try worldBoss(art)
        try combat(art)
        try awards(art);consumables(art)
        let districts=[
            ["bkk_new","market","mountain"],["bkk100year","market100year","mountain100year"],
            ["tokyo","osaka","fuji"],["tokyo100year","osaka100year","fuji100year"],
            ["Citi_Clouds","Citi_Clouds_thunder","Citi_Clouds_god"]]
        let key="AudioTest."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var hero=Profile(job:1)
        hero.highest=50;hero.secretPass=true
        saves.write(hero)
        let game=Game(art,saves)
        precondition(game.musicTrack=="osaka100year")
        game.play(1)
        for (zone,tracks) in districts.enumerated() {
            let first=zone*10+1
            game.b.load(first,visit:CampVisit(origin:first,viaGate:true))
            precondition(game.b.camp != nil && game.musicTrack==tracks.first)
            for n in 1...10 {
                game.b.load(zone*10+n)
                let expected=tracks[n<=3 ? 0:n<=6 ? 1:2]
                precondition(game.musicTrack==expected)
                game.b.screen = .pause
                precondition(game.musicTrack==expected)
            }
            let boss=first+9
            game.b.load(boss,secret:SecretVisit(map:boss,regularKills:0,bossSlain:false))
            precondition(game.b.inSecret && game.musicTrack==tracks.last)
        }
        let files=try FileManager.default.contentsOfDirectory(atPath:art.appendingPathComponent("BGM").path)
        let allTracks=Array(districts.joined())+[MapMusic.worldBossTrack]
        precondition(Set(files.filter{$0.hasSuffix(".mp3")})==Set(allTracks.map{$0+".mp3"}))
        for name in allTracks {
            let url=art.appendingPathComponent("BGM/"+name+".mp3")
            let file=try AVAudioFile(forReading:url)
            precondition(Double(file.length)>file.processingFormat.sampleRate*30)
            let player=try MapMusic.prepare(url)
            precondition(player.duration>30 && player.numberOfLoops == -1 && player.volume==0)
        }
        print("Opened all 16 MP3s in AVAudioPlayer with infinite looping. Verified 50 fields, 5 camps and 5 hidden floors.")
        let original=Profile(job:0)
        precondition(original.levels.music.value==65 && original.levels.effects.value==100)
        var legacy=original
        legacy.muted=true
        let oldData=try JSONEncoder().encode(legacy)
        precondition(!String(decoding:oldData,as:UTF8.self).contains("soundLevels"))
        game.b.p=try JSONDecoder().decode(Profile.self,from:oldData)
        precondition(game.p.levels.music.value==0 && game.p.levels.effects.value==0)
        game.b.screen = .pause
        var taps=0
        game.cues={if $0 == .tap {taps+=1}}
        func center(_ a:Action)->CGPoint {
            let r=game.buttons.first(where:{$0.action==a})!.bounds
            return CGPoint(x:r.midX,y:r.midY)
        }
        for lang in [Language.en,.th] {
            game.language=lang;game.words=lang.resources(art)
            for w in [1067.0,1300,1440] {
                game.w=w
                game.render()
                precondition(!game.buttons.contains{$0.action == .again})
                for action in [Action.volume(.music),.volume(.effects),.toggleAudio(.music),.toggleAudio(.effects),
                               .language(.th),.language(.en),.autoConfig(.open),.motion,.tutorial(.open),.heroes,.resume] {
                    let rect=game.buttons.first(where:{$0.action==action})!.bounds
                    precondition(!game.buttons.contains{$0.action != action && $0.bounds.intersects(rect)})
                }
                let music=center(.volume(.music)),fx=center(.volume(.effects))
                game.touch(1,music,true)
                precondition(game.p.levels.music.value==50 && game.p.levels.effects.value==0)
                game.touch(1,CGPoint(x:w,y:171))
                precondition(game.p.levels.music.value==100)
                game.touch(1,music);game.touch(1,nil)
                game.touch(2,fx,true);game.touch(2,nil)
                precondition(game.p.levels.effects.gain==0.25 && taps>0)
                game.touch(3,center(.toggleAudio(.music)),true);game.touch(3,nil)
                precondition(game.p.levels.music.value==0 && game.p.levels.effects.value==50)
                game.touch(4,center(.toggleAudio(.music)),true);game.touch(4,nil)
                game.touch(5,fx,true);game.touch(5,.zero);game.cancelTouch(5)
                let count=taps
                game.b.play(.tap)
                precondition(game.p.levels.music.value==50 && game.p.levels.effects.value==0 && taps==count)
                precondition(Saves(defaults).load(0)?.levels==game.p.levels && game.pressed.isEmpty)
            }
        }
        let data=try JSONEncoder().encode(CloudSave(saves))
        let restored=try JSONDecoder().decode(CloudSave.self,from:data)
        precondition(restored.heroes[0]?.levels==game.p.levels)
        game.act(.heroes)
        precondition(game.musicTrack=="osaka100year")
        print("TH/EN sliders, mute, effect preview, save/reload, cloud data and old muted saves passed.")
    }
}
