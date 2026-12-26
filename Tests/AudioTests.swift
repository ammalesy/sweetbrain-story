import AVFoundation
import Foundation

@main struct AudioTests {
    static func contactMix(_ art:URL) throws {
        let hit=try CombatSound.impact.load(from:art)
        let rate=hit.format.sampleRate
        let window=Int(rate*0.06)
        let contact=hit.floatChannelData![0]
        let energy=(0..<window).reduce(0.0){$0+Double(contact[$1])*Double(contact[$1])}
        let weapons:[(CombatSound,Int)]=[(.slash,0),(.thrust,0),(.staff,1),(.bow,2),(.daggers,3)]
        for (name,job) in weapons {
            let sound=try name.load(from:art)
            let swing=min(0.40,Job.all[job].delay-0.01)
            let flight=job==1 || job==2 ? 0.115:0
            let start=Int((swing*AttackStyle.contact+flight)*rate)
            let blade=sound.floatChannelData![0]
            var weaponEnergy=0.0
            for i in 0..<Int(hit.frameLength) {
                let v=start+i<Int(sound.frameLength) ? blade[start+i]:0
                if i<window {weaponEnergy+=Double(v)*Double(v)}
                precondition(abs(v+contact[i])<0.85)
            }
            // At least 6 dB above the coincident swing during the first 60 ms.
            precondition(energy>=4*weaponEnergy,"Impact masked by \(name)")
        }
        var voices=EffectVoices()
        let first=voices.next(for:.combat(.impact))
        let second=voices.next(for:.combat(.impact))
        precondition(first != second)
        let rewards=voices.next(for:.loot)
        for _ in 0..<60 {
            precondition(voices.next(for:.loot)==rewards)
            for voice in [rewards,voices.next(for:.up),voices.next(for:.combat(.slash))] {
                precondition((0..<EffectVoices.count).contains(voice) && voice != first && voice != second)
            }
        }
        print("PASS impact level and headroom across five attacks, isolated from simultaneous loot")
    }

    static func combat(_ art:URL) throws {
        try contactMix(art)
        let files=try FileManager.default.contentsOfDirectory(atPath:art.appendingPathComponent("SFX").path)
        precondition(Set(files.filter{$0.hasSuffix(".wav")})==Set(CombatSound.allCases.map{$0.filename}))
        for sound in CombatSound.allCases {
            let pcm=try sound.load(from:art)
            precondition(pcm.format==AVAudioFormat(standardFormatWithSampleRate:44100,channels:1))
            let samples=UnsafeBufferPointer(start:pcm.floatChannelData![0],count:Int(pcm.frameLength))
            let peak=samples.map{abs($0)}.max()!
            precondition((0.1...0.4).contains(peak) && samples.first==0 && samples.last==0)
        }
        var blades=Set<Cue>()
        for job in 0...3 {
            let battle=Battle(Profile(job:job),seed:44)
            var heard=[Cue]()
            battle.audio={heard.append($0)}
            battle.enemies=[]
            for _ in 0..<(job==0 ? 12:1) {
                battle.cast(0)
                let expected:Cue=job==0
                    ? .combat(battle.heroMotion.style == .slash ? .slash:.thrust)
                    : [.combat(.staff),.combat(.bow),.combat(.daggers)][job-1]
                if job==0 {blades.insert(expected)}
                for _ in 0..<80 {battle.tick(1.0/120)}
                precondition(heard==[expected],"Miss played unexpected cues: \(heard)")
                heard=[]
            }
            battle.p.levels.effects.muted=true
            battle.cast(0)
            precondition(heard.isEmpty)
        }
        precondition(blades==[.combat(.slash),.combat(.thrust)])
        let battle=Battle(Profile(job:1),seed:44)
        var impacts=0
        battle.audio={if $0 == .combat(.impact) {impacts+=1}}
        let targets=(0..<3).map{Foe(0,1,battle.x+90+Double($0),0,0)}
        battle.enemies=targets
        battle.cast(0)
        for _ in 0..<26 {battle.tick(1.0/120)}
        precondition(impacts==0)
        for _ in 0..<17 {battle.tick(1.0/120)}
        precondition(impacts==1 && targets.allSatisfy{$0.hp<$0.full})
        print("PASS six WAV effects, sword motion, weapon selection, mute, misses and single impact after projectile flight")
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
