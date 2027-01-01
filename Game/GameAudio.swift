import Foundation
import AVFoundation

extension CombatSound {
    var filename:String {
        switch self {
        case .impact:return "critical.wav"
        case .miss:return "miss_slash.wav"
        case .skill(let name):return "Skills/"+name.replacingOccurrences(of:" ",with:"-")+".wav"
        case .boss(let species,let pattern):
            let name=species==Species.axiom ? "Axiom":Species.builtIn[species].name.replacingOccurrences(of:" ",with:"-")
            return "Boss/\(name)-\(String(describing:pattern).capitalized).wav"
        }
    }

    func load(from art:URL) throws -> AVAudioPCMBuffer {
        let gain:Float
        switch self {
        case .impact:gain=0.34 * 0.70
        case .miss:gain=0.55
        case .skill:gain=0.50
        case .boss:gain=0.38
        }
        return try loadEffect(art,filename,gain)
    }
}

enum EventSound:String,CaseIterable {
    case openPage="open-page",closePage="close-page"
    case forge="Forge-Charge",success="Forge-Success",failure="Forge-Failure",fusion="Fusion",fusionSuccess="Fusion-Success"
    case gold="Gold",card="Card-Reveal",level="Level-Up",job="Job-Up",warp="Warp"
    case drink="Drink"
    var filename:String {"Events/"+rawValue+".wav"}
    var voice:Int {
        switch self {
        case .openPage,.closePage:return 0
        case .forge,.success,.failure,.fusion,.fusionSuccess:return 1
        case .gold:return 2
        case .card:return 3
        case .level,.job:return 4
        case .warp:return 5
        case .drink:return 6
        }
    }
    func load(from art:URL) throws -> AVAudioPCMBuffer {
        let gain:Float
        switch self {
        case .gold:gain=0.225
        case .drink:gain=0.32
        case .fusion:gain=0.22
        case .success,.fusionSuccess:gain=0.29
        case .openPage,.closePage:gain=0.50
        case .card,.level,.job:gain=0.48
        default:gain=0.39
        }
        return try loadEffect(art,filename,gain)
    }
}

// Share the mage's decoded Meteor Storm, but play it on the boss voice.
func loadWorldBossSounds(from art:URL,into clips:inout [Cue:AVAudioPCMBuffer]) {
    clips[.worldBoss(.rain)]=clips[.combat(.skill(Skill.names[1][6]))]
    for (pattern,name) in [(Pattern.beam,"laser_beam"),(.fan,"splash_atk")] {
        do {
            clips[.worldBoss(pattern)]=try loadEffect(art,"WorldBoss/"+name+".wav",0.38,maxFrames:4*44_100)
        } catch {print("Cannot load World Boss sound \(name): \(error)")}
    }
}

func loadPetSounds(from art:URL,into clips:inout [Cue:AVAudioPCMBuffer]) {
    do {
        clips[.dragonFire]=try loadEffect(art,"Pets/Dragon-Fire.wav",0.38)
    } catch {print("Cannot load dragon fire: \(error)")}
    do {
        clips[.wagyuWater]=try loadEffect(art,"Pets/Wagyu-Water.wav",0.38)
    } catch {print("Cannot load Wagyu water: \(error)")}
    clips[.dragonCharge]=PetBreath.chargeSound()
}

// Decode once into the mixer's mono format.
private func loadEffect(_ art:URL,_ filename:String,_ gain:Float,maxFrames:AVAudioFramePosition=88_200) throws -> AVAudioPCMBuffer {
    let url=art.appendingPathComponent("SFX",isDirectory:true).appendingPathComponent(filename)
    let file=try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
    let format=file.processingFormat
    guard format.sampleRate==44100,(1...2).contains(format.channelCount),
          file.length>0,file.length<=maxFrames,
          let source=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(file.length))
    else {throw CocoaError(.fileReadCorruptFile)}
    try file.read(into:source)
    guard source.frameLength==file.length,let channels=source.floatChannelData,
          let mono=AVAudioFormat(standardFormatWithSampleRate:format.sampleRate,channels:1),
          let clip=AVAudioPCMBuffer(pcmFormat:mono,frameCapacity:source.frameLength),
          let samples=clip.floatChannelData?[0] else {throw CocoaError(.fileReadCorruptFile)}
    clip.frameLength=source.frameLength
    let left=channels[0],right=channels[Int(format.channelCount)-1]
    for i in 0..<Int(clip.frameLength) {samples[i]=(left[i]+right[i])*(gain*0.5)}
    return clip
}

struct EffectVoices {
    private var effect=0
    private var skillUntil=0.0
    private static let generalCount=8
    static let contact=generalCount
    private static let eventBase=generalCount+4
    private static let movement=eventBase+7
    static let duoContact=movement+1,duoCast=movement+2
    static let pet=movement+3
    static let petVolume:Float=0.60
    static let count=pet+1
    private var duoUntil=0.0
    private var nextCoin=0.0
    private var drinkUntil=0.0

    // Every strike replaces the previous contact. A spell can still be heard
    // through its own hits, without letting a late basic mask the spell.
    mutating func next(for cue:Cue,at now:Double,duration:Double)->Int? {
        switch cue {
        case .dragonCharge,.dragonFire,.wagyuWater:return Self.pet
        case .event(let sound):
            if sound == .gold {
                guard now>=nextCoin else {return nil}
                nextCoin=now+0.105
            }
            // AUTO can restore HP and MP in the same frame. Let one gulp finish.
            if sound == .drink {
                guard now>=drinkUntil else {return nil}
                drinkUntil=now+duration
            }
            return Self.eventBase+sound.voice
        case .duo(.skill):
            duoUntil=now+duration
            return Self.duoCast
        case .duoImpact:return Self.duoContact
        case .duo:return now<duoUntil ? nil:Self.duoContact
        case .combat(.skill):
            skillUntil=now+duration
            return Self.generalCount+1
        case .skillImpact:
            return Self.contact
        case .combat(.impact),.combat(.miss):
            return now<skillUntil ? nil:Self.contact
        case .combat(.boss),.worldBoss:
            return Self.generalCount+2
        case .loot:
            return Self.generalCount+3
        case .jump:
            // Reuse the miss sample without cutting off a hit or stacking rapid jumps.
            return Self.movement
        default:
            defer {effect=(effect+1)%Self.generalCount}
            return effect
        }
    }
}

enum SoundChannel {
    case music, effects
    var initial:Int {self == .music ? 65:100}
    var offset:Double {self == .music ? -215:215}
}

struct ChannelVolume:Codable,Equatable {
    var percent:Int
    var muted=false
    var value:Int {muted ? 0:percent.clamped(0,100)}
    var gain:Float {
        let position=Float(value)/100
        return position*position
    }
    mutating func toggle(_ channel:SoundChannel) {
        if percent<=0 {percent=channel.initial;muted=false}
        else {muted.toggle()}
    }
}

struct SoundLevels:Codable,Equatable {
    var music=ChannelVolume(percent:SoundChannel.music.initial)
    var effects=ChannelVolume(percent:SoundChannel.effects.initial)
    subscript(channel:SoundChannel)->ChannelVolume {
        get {channel == .music ? music:effects}
        set {if channel == .music {music=newValue} else {effects=newValue}}
    }
}

extension Profile {
    var levels:SoundLevels {
        get {
            if let soundLevels {return soundLevels}
            var defaults=SoundLevels()
            defaults.music.muted=muted
            defaults.effects.muted=muted
            return defaults
        }
        set {soundLevels=newValue;muted=false}
    }
}

extension Game {
    var musicTrack:String {
        if b.screen == .select {return MapMusic.menuTrack}
        return b.raid == nil ? b.stage.bgm:MapMusic.worldBossTrack
    }

    private func volumeTrack(_ channel:SoundChannel)->CGRect {
        rect(mid+channel.offset+32,317,294,14)
    }
    func volumeControl(_ channel:SoundChannel) {
        let cx=mid+channel.offset,track=volumeTrack(channel),y=track.midY+15
        let value=p.levels[channel].value,ratio=Double(value)/100
        let color=channel == .music ? gold:0x77e1ff
        box(cx,y,412,84,17,0x2c4068,0x131e39,0x627ead)
        let icon=value==0 ? "speaker.slash.fill":(channel == .music ? "music.note":"speaker.wave.2.fill")
        orb(.toggleAudio(channel),icon,cx-164,y,56,value==0 ? pale:color)
        label(tr(channel == .music ? "audio.music":"audio.effects"),track.minX+85,y+17,19,white,false,180)
        label("\(value)%",track.maxX-31,y+17,20,color,false,75)
        bar(ratio,track.midX,track.midY,track.width+4,track.height,color)
        let x=track.minX+ratio*track.width
        let size=pressed.values.contains(.volume(channel)) ? 31.0:26.0
        box(x,track.midY-2,size,size,Int(size/2),navy,navy)
        box(x,track.midY,size,size,Int(size/2),0xffffff,color,0xffffff)
        button(.volume(channel),track.midX,y,320,82)
    }
    func adjustVolume(_ channel:SoundChannel,_ x:Double) {
        let track=volumeTrack(channel)
        let value=Int((((x-track.minX)/track.width).clamped(0,1)*100).rounded())
        b.p.levels[channel]=ChannelVolume(percent:value)
    }
    func finishVolume(_ finger:Int,_ channel:SoundChannel,preview:Bool) {
        pressed[finger]=nil
        saves.write(p)
        if preview && channel == .effects {b.play(.tap)}
    }
}

// A scene can return without receiving the matching interruption-end notification.
// Every new foreground pass gets a fresh activation attempt. Ignore obsolete retries.
struct AudioFocus {
    private(set) var foreground=false
    private(set) var interrupted=false
    private(set) var generation=0
    var wantsPlayback:Bool {foreground && !interrupted}

    mutating func scene(active:Bool) {
        foreground=active
        interrupted=false
        generation+=1
    }
    mutating func interruption(began:Bool) {
        interrupted=began
        generation+=1
    }
    func canRetry(_ token:Int)->Bool {wantsPlayback && generation==token}
}

// Login, hero selection and the field share a player so changing screens need not restart a track.
final class MapMusic {
    static let menuTrack="osaka100year"
    static let worldBossTrack="Beneath_the_Crumbled_Sky"
    private let root:URL
    private let queue=DispatchQueue(label:"world.astra.music",qos:.userInitiated)
    private let fade=0.65
    private var active=false
    private var current:AVAudioPlayer?
    private var outgoing:AVAudioPlayer?
    private var requested:String?
    private var generation=0
    private var gain:Float=0

    init(root:URL) {self.root=root.appendingPathComponent("BGM",isDirectory:true)}
    static func prepare(_ url:URL) throws -> AVAudioPlayer {
        let player=try AVAudioPlayer(contentsOf:url,fileTypeHint:AVFileType.mp3.rawValue)
        player.numberOfLoops = -1
        player.volume=0
        player.prepareToPlay()
        return player
    }
    func update(track:String?,volume:Float) {
        if volume != gain {
            gain=volume
            if active {current?.setVolume(gain,fadeDuration:0.045)}
            if gain==0 {outgoing?.stop();outgoing=nil}
        }
        guard requested != track else {return}
        requested=track
        load(track)
    }
    private func load(_ track:String?,retry:Bool=true,position:TimeInterval=0) {
        generation+=1
        let token=generation
        guard let track,active else {replace(with:nil);return}
        let url=root.appendingPathComponent(track).appendingPathExtension("mp3")
        queue.async { [weak self] in
            do {
                let player=try MapMusic.prepare(url)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.generation==token else {return}
                    if position>0 {player.currentTime=position}
                    self.replace(with:player,retry:retry)
                }
            } catch {
                NSLog("Cannot load music %@ (%@)",track,error.localizedDescription)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.generation==token else {return}
                    self.replace(with:nil)
                }
            }
        }
    }
    private func replace(with player:AVAudioPlayer?,retry:Bool=true) {
        outgoing?.stop()
        outgoing=current
        current=player
        if let previous=outgoing {
            if active && gain>0 {
                previous.setVolume(0,fadeDuration:fade)
                DispatchQueue.main.asyncAfter(deadline:.now()+fade) { [weak self,weak previous] in
                    guard let self,let previous,self.outgoing===previous else {return}
                    previous.stop()
                    self.outgoing=nil
                }
            } else {previous.stop();outgoing=nil}
        }
        if active {start(retry:retry)}
    }
    private func start(retry:Bool) {
        guard let current else {return}
        if !current.isPlaying {
            current.volume=0
            guard current.play() else {
                // A player from before suspension may no longer be usable.
                if retry {load(requested,retry:false,position:current.currentTime)}
                return
            }
        }
        current.setVolume(gain,fadeDuration:fade)
        #if DEBUG
        print("[Audio] BGM playing: \(current.isPlaying), gain: \(gain)")
        #endif
    }
    func pause() {
        active=false
        outgoing?.stop();outgoing=nil
        current?.pause()
    }
    func resume() {
        active=true
        if current==nil,requested != nil {load(requested)}
        else {start(retry:true)}
    }
    deinit {current?.stop();outgoing?.stop()}
}
