import UIKit
import SpriteKit
import AVFoundation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application:UIApplication, configurationForConnecting connectingSceneSession:UISceneSession, options:UIScene.ConnectionOptions)->UISceneConfiguration {
        let config=UISceneConfiguration(name:"Game",sessionRole:connectingSceneSession.role)
        config.delegateClass=GameWindow.self
        return config
    }
}
final class GameWindow:UIResponder,UIWindowSceneDelegate {
    var window:UIWindow?
    let accounts=PlayerAccount()
    func scene(_ scene:UIScene,willConnectTo session:UISceneSession,options connectionOptions:UIScene.ConnectionOptions) {
        guard let ws=scene as? UIWindowScene else{return}
        let win=UIWindow(windowScene:ws)
        self.window=win
        accounts.start(in:win)
        win.makeKeyAndVisible()
    }
    func sceneWillResignActive(_ scene:UIScene) {
        accounts.mixer.suspend()
        (window?.rootViewController as? GameController)?.level.game.suspend(temporaryInterruption:true)
        accounts.flush(priority:true)
    }
    func sceneDidEnterBackground(_ scene:UIScene) {
        accounts.mixer.enterBackground()
        if let game=(window?.rootViewController as? GameController)?.level.game {
            if game.campDuel != nil {game.suspend()}
            game.duel?.suspend()
        }
    }
    func sceneDidBecomeActive(_ scene:UIScene) {
        accounts.mixer.resume()
        accounts.refreshPolicy(force:true)
        accounts.refreshClock()
        if let scene=(window?.rootViewController as? GameController)?.level {
            scene.previous=0
            scene.game.friends.refreshIn=0
            if scene.game.b.screen == .events {scene.game.walking.refreshIfDue()}
        }
    }
}
final class GameController:UIViewController {
    let level:StoryScene
    init(store:Saves,mixer:Sounds) {
        level=StoryScene(store:store,mixer:mixer)
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) {nil}
    override var supportedInterfaceOrientations:UIInterfaceOrientationMask{.landscape}
    override var preferredInterfaceOrientationForPresentation:UIInterfaceOrientation{.landscapeRight}
    override var prefersStatusBarHidden:Bool{true}
    override var prefersHomeIndicatorAutoHidden:Bool{true}
    override var preferredScreenEdgesDeferringSystemGestures:UIRectEdge{[.bottom]}
    override func loadView() {
        let sk=SKView()
        sk.isMultipleTouchEnabled=true
        sk.ignoresSiblingOrder=true
        sk.preferredFramesPerSecond=60
        level.scaleMode = .resizeFill
        view=sk
        level.game.portrait={ [weak self] camera in self?.chooseFace(camera:camera) }
        level.game.clearPortraits={ [weak self] in
            guard let scene=self?.level else {return}
            scene.textures=scene.textures.filter {if case .head = $0.key {return false};return true}
        }
        bindFriends()
        sk.presentScene(level)
    }
    override func didReceiveMemoryWarning(){
        super.didReceiveMemoryWarning()
        level.purge()
    }
}

final class StoryScene:SKScene {
    let game:Game
    let mixer:Sounds
    init(store:Saves,mixer:Sounds) {
        game=Game(Bundle.main.resourceURL!.appendingPathComponent("Art"),store)
        self.mixer=mixer
        super.init(size:CGSize(width:1300,height:600))
    }
    required init?(coder:NSCoder) {nil}
    let astral=AstralShader()
    var nameField:NameField?
    var previous=0.0,bank=0.0
    var sprites=[SKSpriteNode](),textures=[Ink:SKTexture]()
    var used=0, prior=0
    #if DEBUG
    var lastSlowLog=0.0
    #endif
    var keys=[ObjectIdentifier:Int](),nextKey=0
    private(set) var viewport=GameViewport(size:CGSize(width:1300,height:600))
    var ratio:Double {viewport.scale}
    override func didMove(to view:SKView) {
        backgroundColor = .black
        game.warmArt={ [weak self] keys in
            guard let self=self else {return}
            var incoming=[SKTexture]()
            for key in keys where self.textures[key]==nil {
                let texture=SKTexture(cgImage:self.game.paint.fetch(key))
                texture.filteringMode = .linear
                self.textures[key]=texture;incoming.append(texture)
            }
            if !incoming.isEmpty {SKTexture.preload(incoming,withCompletionHandler:{})}
        }
        game.paint.evicted={ [weak self] key in self?.textures[key]=nil }
        game.cues={ [weak self] cue in
            guard let self else {return}
            self.mixer.play(cue,gain:self.game.p.levels.effects.gain)
        }
        game.draw={ [weak self] key,im,r,turn,a,flip,add in
            self?.place(key,im,r,turn,a,flip,add)
        }
    }
    func purge(){
        textures.removeAll()
        game.paint.purge()
        for (i,node) in sprites.enumerated() where i>=used {node.texture=nil}
    }
    func place(_ key:Ink,_ im:CGImage,_ r:CGRect,_ turn:Double,_ a:Double,_ flip:Bool,_ add:Bool) {
        if used==sprites.count {
            let node=SKSpriteNode()
            node.zPosition=CGFloat(used)
            sprites.append(node)
            addChild(node)
        }
        let sprite=sprites[used]
        used+=1
        if textures[key]==nil {
            let tex=SKTexture(cgImage:im)
            tex.filteringMode = .linear
            textures[key]=tex
        }
        sprite.isHidden=false
        sprite.texture=textures[key]
        sprite.position=CGPoint(x:r.midX*ratio,y:r.midY*ratio)
        sprite.size=CGSize(width:r.width*ratio,height:r.height*ratio)
        sprite.xScale=flip ? -1:1
        sprite.alpha=a
        sprite.zRotation=turn
        sprite.blendMode=add ? .add:.alpha
        // Nodes are pooled. Do not leak a custom fragment shader into HUD or other art.
        if key == .art("accretion") {
            astral.apply(sprite,time:game.astralTime,pulse:game.astralShock)
        } else if sprite.shader != nil {sprite.shader=nil}
    }
    override func update(_ currentTime:TimeInterval) {
        guard let sk=view,size.width>0,size.height>0 else{return}
        guard sk.window?.windowScene?.activationState == .foregroundActive,
              sk.window?.isKeyWindow==true else {previous=0;bank=0;return}
        let edge=sk.safeAreaInsets,traits=sk.traitCollection
        let next=GameViewport(size:size,side:max(edge.left,edge.right),top:edge.top,
                              bottom:edge.bottom,tablet:traits.userInterfaceIdiom == .pad,
                              displayScale:sk.contentScaleFactor,
                              compactBoth:traits.horizontalSizeClass == .compact && traits.verticalSizeClass == .compact)
        if previous==0 || viewport != next {
            for id in keys.values {game.cancelTouch(id)}
            keys.removeAll()
            viewport=next
            game.resize(next)
        }
        alignNameField(in:sk)
        let elapsed=previous>0 ? max(0,currentTime-previous):0
        let dt=min(0.067,elapsed)
        #if DEBUG
        let frameStart=ProcessInfo.processInfo.systemUptime
        #endif
        previous=currentTime
        bank+=dt
        let step=1.0/120.0
        let before=game.b.screen
        while bank>=step {game.simulate(step);bank-=step}
        if before != game.b.screen {game.clear();keys.removeAll()}
        let animatedPet=game.b.screen == .pets && game.petView.preview != nil && !game.p.reduced
        let animatedFitting=game.b.screen == .bag && ((game.workshop?.mode == .forge && !game.p.reduced) || (game.dressing && game.fitting.pose != .idle))
        sk.preferredFramesPerSecond = game.b.screen == .field || game.enlargedCard != nil || animatedFitting || animatedPet || game.previewStart != nil ? 60:30
        used=0
        if game.b.screen == .select {mixer.menu()}
        else {mixer.update(game.musicTrack,game.p.levels)}
        if game.b.ally?.visible(in:game.b) != true {mixer.silenceDuo()}
        game.render()
        if prior>used {
            for i in used..<prior {sprites[i].isHidden=true;sprites[i].texture=nil}
        }
        prior=used
        #if DEBUG
        // Isolate CPU stalls from long presentation intervals on real devices.
        let renderTime=ProcessInfo.processInfo.systemUptime-frameStart
        if (elapsed>0.05 || renderTime>0.033),currentTime-lastSlowLog>1,
           before == .field,game.b.screen == .field,game.b.stage.boss != nil {
            let b=game.b
            print("[BossFrame] map=\(b.stage.id) gapMs=\(Int(elapsed*1000)) cpuMs=\(Int(renderTime*1000)) skill=\(b.swingID) casts=\(b.invocations.count) fx=\(b.effects.count) nodes=\(used) textures=\(textures.count)")
            lastSlowLog=currentTime
        }
        #endif

    }
    func point(_ touch:UITouch)->CGPoint {
        viewport.gamePoint(touch.location(in:self))
    }
    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?) {
        for t in touches {nextKey+=1;keys[ObjectIdentifier(t)]=nextKey;game.touch(nextKey,point(t),true)}
    }
    override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?) {
        for t in touches {if let key=keys[ObjectIdentifier(t)] {game.touch(key,point(t))}}
    }
    override func touchesEnded(_ touches:Set<UITouch>,with event:UIEvent?) {
        for t in touches {if let key=keys.removeValue(forKey:ObjectIdentifier(t)) {game.touch(key,nil)}}
    }
    override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent?) {for t in touches {if let key=keys.removeValue(forKey:ObjectIdentifier(t)) {game.cancelTouch(key)}}}
}
final class Sounds {
    let engine=AVAudioEngine()
    let music=MapMusic(root:Bundle.main.resourceURL!.appendingPathComponent("Art"))
    private let session=AVAudioSession.sharedInstance()
    private var focus=AudioFocus()
    private var observation:NSObjectProtocol?
    private var effectGain:Float=1
    // No player is selected at cold launch. Retain only the last audible setting,
    // including zero, separately from every account's save.
    private static let menuKey="audio.menu.music.v1"
    private var menuVolume=ChannelVolume(percent:UserDefaults.standard.object(forKey:Sounds.menuKey) as? Int ?? SoundChannel.music.initial)
    let format=AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
    var nodes=[AVAudioPlayerNode](),clips=[Cue:AVAudioPCMBuffer]()
    private var voices=EffectVoices()
    init(){
        observation=NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,
            object:session,queue:.main) { [weak self] note in
            guard let self,let raw=note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type=AVAudioSession.InterruptionType(rawValue:raw) else {return}
            self.focus.interruption(began:type == .began)
            if type == .began {self.pausePlayback()}
            else if self.focus.wantsPlayback {self.activate()}
        }
        for _ in 0..<EffectVoices.count {
            let node=AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node,to:engine.mainMixerNode,format:format)
            nodes.append(node)
        }
        let notes:[(Cue,(Double,Double,Double,Double))]=[
          (.hit,(310,74,0.14,0.62)),(.cast,(525,1240,0.29,0.05)),(.ultimate,(176,60,0.66,0.21)),
          (.hurt,(163,49,0.21,0.4)),(.loot,(900,1430,0.16,0)),(.up,(523,1046,0.51,0)),(.win,(392,988,0.94,0.025)),
          (.tap,(510,620,0.064,0.02)),(.warning,(160,172,0.35,0.05))]
        for (cue,v) in notes {
            let count=AVAudioFrameCount(44100*v.2)
            let pcm=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:count)!
            pcm.frameLength=count
            var phase=0.0
            for i in 0..<Int(count) {
                let t=Double(i)/Double(count)
                var f=v.0+(v.1-v.0)*t
                if cue == .up || cue == .win {f=v.0 * [1.0,1.25,1.5,2.0][min(3,Int(t*4))]}
                phase+=f*2*Double.pi/44100
                let envelope=min(1,t*46)*pow(1-t,1.6)
                let sample=sin(phase)+0.24*sin(phase*2.01)+Double.random(in:-1...1)*v.3
                pcm.floatChannelData![0][i]=Float(sample*envelope*0.22)
            }
            clips[cue]=pcm
        }
        let art=Bundle.main.resourceURL!.appendingPathComponent("Art",isDirectory:true)
        for sound in CombatSound.allCases {
            do {clips[.combat(sound)]=try sound.load(from:art)}
            catch {
                print("Cannot load combat sound \(sound.filename): \(error)")
            }
        }
        for sound in EventSound.allCases {
            do {clips[.event(sound)]=try sound.load(from:art)}
            catch {print("Cannot load event sound \(sound.filename): \(error)")}
        }
        loadWorldBossSounds(from:art,into:&clips)
        loadPetSounds(from:art,into:&clips)
        nodes[EffectVoices.pet].volume=EffectVoices.petVolume
        clips[.jump]=clips[.combat(.miss)]
        clips[.skillImpact]=clips[.combat(.impact)]
        for sound in CombatSound.allCases {clips[.duo(sound)]=clips[.combat(sound)]}
        clips[.duoImpact]=clips[.skillImpact]
        for i in [EffectVoices.duoContact,EffectVoices.duoCast] {nodes[i].volume=0.70}
    }
    func silenceDuo() {
        for i in [EffectVoices.duoContact,EffectVoices.duoCast] where nodes[i].isPlaying {nodes[i].stop()}
    }
    deinit {if let observation {NotificationCenter.default.removeObserver(observation)}}
    private func pausePlayback() {
        music.pause()
        for node in nodes {node.stop()}
        voices=EffectVoices()
        engine.pause()
    }
    func suspend() {
        focus.scene(active:false)
        pausePlayback()
    }
    func enterBackground() {
        if focus.foreground {suspend()}
        do {try session.setActive(false,options:.notifyOthersOnDeactivation)}
        catch {NSLog("Audio deactivation: %@",error.localizedDescription)}
    }
    func resume() {
        focus.scene(active:true)
        activate()
    }
    private func activate(attempt:Int=0) {
        guard focus.wantsPlayback else {return}
        do {
            // Ambient already mixes with other apps and honors the silent switch.
            if session.category != .ambient {try session.setCategory(.ambient,mode:.default)}
            try session.setActive(true)
            music.resume()
            if !engine.isRunning {try engine.start()}
            engine.mainMixerNode.outputVolume=effectGain
            #if DEBUG
            print("[Audio] Session active, engine running: \(engine.isRunning), combat: \(CombatSound.allCases.filter{clips[.combat($0)] != nil}.count), events: \(EventSound.allCases.filter{clips[.event($0)] != nil}.count)")
            #endif
        } catch {
            // The system can still be handing back the route when the scene becomes active.
            let token=focus.generation
            let delays=[0.15,0.5,1.0,2.0]
            guard attempt<delays.count else {
                NSLog("Cannot resume game audio: %@",error.localizedDescription)
                return
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+delays[attempt]) { [weak self] in
                guard let self,self.focus.canRetry(token) else {return}
                self.activate(attempt:attempt+1)
            }
        }
    }
    func menu() {music.update(track:MapMusic.menuTrack,volume:menuVolume.gain)}
    func update(_ track:String,_ levels:SoundLevels) {
        if menuVolume.value != levels.music.value {
            menuVolume=ChannelVolume(percent:levels.music.value)
            UserDefaults.standard.set(menuVolume.value,forKey:Self.menuKey)
        }
        music.update(track:track,volume:levels.music.gain)
        effects(levels.effects.gain)
    }
    private func effects(_ gain:Float) {
        guard gain != effectGain else {return}
        effectGain=gain
        engine.mainMixerNode.outputVolume=gain
    }
    func play(_ cue:Cue,gain:Float) {
        guard focus.wantsPlayback,gain>0,let clip=clips[cue] else {return}
        effects(gain)
        if !engine.isRunning {do{try engine.start()}catch{return}}
        let duration=Double(clip.frameLength)/clip.format.sampleRate
        guard let index=voices.next(for:cue,at:ProcessInfo.processInfo.systemUptime,duration:duration) else {return}
        if case .duo(.skill)=cue {nodes[EffectVoices.duoContact].stop()}
        if case .combat(.skill)=cue {nodes[EffectVoices.contact].stop()}
        let node=nodes[index]
        node.scheduleBuffer(clip,at:nil,options:.interrupts,completionHandler:nil)
        if !node.isPlaying {node.play()}
        let heavy=cue.heavy
        if heavy || cue == .hurt {
            DispatchQueue.main.async { UIImpactFeedbackGenerator(style:heavy ? .heavy:.light).impactOccurred() }
        }
    }
}
