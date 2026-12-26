import Foundation
import AVFoundation

extension CombatSound {
    var filename:String {"Astra-"+rawValue+".wav"}

    // Decode once into the same mono format as the effect player nodes.
    func load(from art:URL) throws -> AVAudioPCMBuffer {
        let url=art.appendingPathComponent("SFX",isDirectory:true).appendingPathComponent(filename)
        let file=try AVAudioFile(forReading:url)
        let format=file.processingFormat
        guard format.sampleRate==44100,format.channelCount==1,format.commonFormat == .pcmFormatFloat32,
              file.length>0,file.length<=44100,
              let clip=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(file.length))
        else {throw CocoaError(.fileReadCorruptFile)}
        try file.read(into:clip)
        guard clip.frameLength==file.length,let samples=clip.floatChannelData?[0]
        else {throw CocoaError(.fileReadCorruptFile)}
        // Leave headroom when weapon, contact and loot play together.
        let gain:Float
        switch self {
        case .impact:gain=0.53
        case .bow,.staff:gain=0.50
        case .daggers:gain=0.34
        default:gain=0.43
        }
        for i in 0..<Int(clip.frameLength) {samples[i]*=gain}
        return clip
    }
}

// Keep the contact transient audible even if a whole group drops loot in one frame.
struct EffectVoices {
    private var effect=0,impact=0
    private static let generalCount=8
    static let count=generalCount+3

    mutating func next(for cue:Cue)->Int {
        switch cue {
        case .combat(.impact):
            // Alternate so the previous hit can decay during rapid attacks.
            defer {impact=1-impact}
            return Self.generalCount+impact
        case .loot:
            // Simultaneous rewards share one chime instead of stacking identical waveforms.
            return Self.generalCount+2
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
    var musicTrack:String {b.screen == .select ? MapMusic.menuTrack:b.stage.bgm}

    private func volumeTrack(_ channel:SoundChannel)->CGRect {
        rect(mid+channel.offset+32,239,294,14)
    }
    func volumeControl(_ channel:SoundChannel) {
        let cx=mid+channel.offset,track=volumeTrack(channel)
        let value=p.levels[channel].value,ratio=Double(value)/100
        let color=channel == .music ? gold:0x77e1ff
        box(cx,254,412,84,17,0x2c4068,0x131e39,0x627ead)
        let icon=value==0 ? "speaker.slash.fill":(channel == .music ? "music.note":"speaker.wave.2.fill")
        orb(.toggleAudio(channel),icon,cx-164,254,56,value==0 ? pale:color)
        label(tr(channel == .music ? "audio.music":"audio.effects"),track.minX+85,271,19,white,false,180)
        label("\(value)%",track.maxX-31,271,20,color,false,75)
        bar(ratio,track.midX,track.midY,track.width+4,track.height,color)
        let x=track.minX+ratio*track.width
        let size=pressed.values.contains(.volume(channel)) ? 31.0:26.0
        box(x,track.midY-2,size,size,Int(size/2),navy,navy)
        box(x,track.midY,size,size,Int(size/2),0xffffff,color,0xffffff)
        button(.volume(channel),track.midX,254,320,82)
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

// Login, hero selection and the field share a player so changing screens need not restart a track.
final class MapMusic {
    static let menuTrack="osaka100year"
    private let root:URL
    private let queue=DispatchQueue(label:"world.astra.music",qos:.userInitiated)
    private let fade=0.65
    private var active=true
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
        generation+=1
        let token=generation
        guard let track else {replace(with:nil);return}
        let url=root.appendingPathComponent(track).appendingPathExtension("mp3")
        queue.async { [weak self] in
            do {
                let player=try MapMusic.prepare(url)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.generation==token else {return}
                    self.replace(with:player)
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
    private func replace(with player:AVAudioPlayer?) {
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
        if active {start()}
    }
    private func start() {
        guard let current,!current.isPlaying else {return}
        current.volume=0
        if current.play() {current.setVolume(gain,fadeDuration:fade)}
    }
    func pause() {
        active=false
        outgoing?.stop();outgoing=nil
        current?.pause()
    }
    func resume() {active=true;start()}
    deinit {current?.stop();outgoing?.stop()}
}
