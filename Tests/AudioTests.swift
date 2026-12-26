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
        precondition(node(.combat(.skill("Meteor Storm")),0.2,1.33)==combat)
        precondition(node(.combat(.impact),0.2)==nil && node(.combat(.miss),0.35)==nil)
        precondition(node(.combat(.skill("Vanish")),0.4,0.46)==combat)
        precondition(node(.combat(.impact),0.85)==nil)
        precondition(node(.combat(.impact),0.87)==combat)
        let loot=node(.loot,1)!
        precondition(loot != combat)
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

    static func combat(_ art:URL) throws {
        exclusivePlayback()
        precondition(CombatSound.impact.filename=="critical.wav")
        precondition(CombatSound.miss.filename=="Astra-Sword-Thrust.wav")
        let sounds=CombatSound.allCases
        precondition(sounds.count==32 && Set(sounds.map{$0.filename}).count==32)
        var waveforms=Set<Data>()
        for sound in sounds {
            let pcm=try sound.load(from:art)
            precondition(pcm.format==AVAudioFormat(standardFormatWithSampleRate:44100,channels:1))
            let samples=UnsafeBufferPointer(start:pcm.floatChannelData![0],count:Int(pcm.frameLength))
            let peak=samples.map{abs($0)}.max()!
            precondition((0.30...0.45).contains(peak))
            precondition(waveforms.insert(Data(buffer:samples)).inserted)
        }
        var observed=Set<CombatSound>()
        for job in 0...3 {
            basics(job)
            var p=Profile(job:job)
            p.level=100;p.mastery.level=120;p.recommend()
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
        precondition(observed==Set(sounds).subtracting([.miss,.impact]))
        print("PASS 32 distinct WAVs, four classes, empty/evaded/connected attacks, flight, 30 skills, mute and priority")
    }
    static func main() throws {
        let art=URL(fileURLWithPath:"Art",isDirectory:true)
        try combat(art)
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
            if zone<4 {
                let boss=first+9
                game.b.load(boss,secret:SecretVisit(map:boss,regularKills:0,bossSlain:false))
                precondition(game.b.inSecret && game.musicTrack==tracks.last)
            }
        }
        let files=try FileManager.default.contentsOfDirectory(atPath:art.appendingPathComponent("BGM").path)
        precondition(Set(files.filter{$0.hasSuffix(".mp3")})==Set(districts.joined().map{$0+".mp3"}))
        for name in districts.joined() {
            let url=art.appendingPathComponent("BGM/"+name+".mp3")
            let file=try AVAudioFile(forReading:url)
            precondition(Double(file.length)>file.processingFormat.sampleRate*30)
            let player=try MapMusic.prepare(url)
            precondition(player.duration>30 && player.numberOfLoops == -1 && player.volume==0)
        }
        print("Opened all 15 MP3s in AVAudioPlayer with infinite looping. Verified 50 fields, 5 camps and 4 hidden floors.")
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
                for action in [Action.volume(.music),.volume(.effects),.toggleAudio(.music),.toggleAudio(.effects)] {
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
