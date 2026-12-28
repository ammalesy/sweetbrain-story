import Foundation

enum DuelCommand:Equatable {
    case open,back,bots,choose(Int),difficulty(DuelDifficulty),fight
    case host,search,join(String),accept,exit,cancel
}

// Keep the authoritative state immediate for inputs and results. The guest
// renders one continuous host timeline even when TCP batches several frames.
struct DuelPlayback {
    private var frames=[DuelFrame]()
    private var cursor:Double?
    private(set) var visible:DuelFrame?
    private let delay=2.5/30.0 // 2.5 snapshots at 30 Hz
    mutating func append(_ frame:DuelFrame) {
        if let last=frames.last {
            guard frame.time>=last.time else {return}
            if frame.time-last.time>0.24 {
                frames.removeAll(keepingCapacity:true);cursor=nil;visible=nil
            } else if last.time==frame.time {frames.removeLast()}
        }
        frames.append(frame)
        if frames.count>12 {frames.removeFirst(frames.count-12)}
        if visible==nil || frame.winner != nil {visible=frame}
    }
    mutating func advance(_ dt:Double) {
        guard let latest=frames.last,latest.winner==nil else {return}
        let earliest=frames[0].time
        var t=cursor ?? (latest.time-delay)
        if cursor==nil && latest.time-earliest<delay-1e-9 {visible=frames[0];return}
        let lag=latest.time-t
        if lag>0.24 || t<earliest-1e-9 {
            t=max(earliest,latest.time-delay)
        } else {
            // A dead band lets the clock coast through normal arrival jitter.
            let rate=lag>delay+0.033 ? 1.04:lag<delay-0.033 ? 0.96:1
            t=min(latest.time,t+dt*rate)
        }
        cursor=t
        while frames.count>1 && frames[1].time<=t {frames.removeFirst()}
        var frame=frames[0]
        guard frames.count>1 else {visible=frame;return}
        let next=frames[1],elapsed=max(0,t-frame.time)
        let alpha=elapsed/(next.time-frame.time)
        frame.time=t
        for i in frame.players.indices {
            var a=frame.players[i]
            let b=next.players[i]
            if abs(b.x-a.x)<100 && abs(b.y-a.y)<100 {
                a.scroll=a.viewLeft+(b.viewLeft-a.viewLeft)*alpha
                a.x+=(b.x-a.x)*alpha;a.y+=(b.y-a.y)*alpha
                a.vy+=(b.vy-a.vy)*alpha
            }
            // Timers only count down. Never blend the end of one attack
            // toward a later attack, or introduce a buff before it is cast.
            a.swing=max(0,a.swing-elapsed);a.flinch=max(0,a.flinch-elapsed)
            a.dash=max(0,a.dash-elapsed);a.dodge=max(0,a.dodge-elapsed)
            a.shield=max(0,a.shield-elapsed);a.root=max(0,a.root-elapsed)
            a.attack=max(0,a.attack-elapsed)
            for k in a.cooldown.indices where a.cooldown[k]>0 {a.cooldown[k]=max(0,a.cooldown[k]-elapsed)}
            for k in a.buff.indices where a.buff[k]>0 {a.buff[k]=max(0,a.buff[k]-elapsed)}
            frame.players[i]=a
        }
        for i in frame.effects.indices {frame.effects[i].age+=elapsed}
        visible=frame
    }
}

final class DuelRoom {
    enum Page {case lobby,bots,host,search,connecting,approve,waiting,playing,lost}
    var page=Page.lobby
    let local:DuelHero
    let link=DuelLink()
    var job=Int.random(in:0...3),difficulty=DuelDifficulty.normal
    var guest:DuelHero?,match:DuelMatch?
    var models=[Profile]()
    var side=0,confirmExit=false
    var cue:((Cue)->Void)?
    var finished:((PvPResult)->Void)?
    private(set) var result:PvPResult?
    private func finishIfNeeded() {
        guard let match,let winner=match.frame.winner else {return}
        confirmExit=false
        guard result==nil,match.bot==nil,match.frame.time>=DuelFrame.protectionDuration-1e-9 else {return}
        let outcome:PvPResult=winner==2 ? .draw:winner==side ? .win:.loss
        result=outcome
        finished?(outcome)
    }
    var clock=0.0
    private var silence=0.0,sendIn=0.0,pulse=0.0
    private var linked=false
    private var playback=DuelPlayback()
    static let heroHeight=HeroPose.height
    func display(_ match:DuelMatch)->DuelFrame {
        if side==1,match.frame.winner==nil,let shown=playback.visible {return shown}
        return match.frame
    }
    private(set) var gaits=[Gait(),Gait()]
    private var lastX=[Double]()
    private let interval=1.0/30.0
    private let model:Profile
    private let send:(DuelPacket)->Void
    init(_ p:Profile,transmit:((DuelPacket)->Void)?=nil) {
        send=transmit ?? link.send
        model=p;local=DuelHero(p)
        link.connected={ [weak self] in
            guard let self else {return}
            self.linked=true;self.silence=0
            if self.side==1 {self.page = .waiting;self.send(.join(self.local))}
        }
        link.packet={ [weak self] packet in self?.receive(packet) }
        link.failed={ [weak self] in self?.lost() }
    }
    func reset(_ next:Page = .lobby) {
        link.close();linked=false;guest=nil;match=nil;models=[];playback=DuelPlayback();result=nil
        silence=0;sendIn=0;pulse=0;side=0;confirmExit=false;page=next
    }
    private func lost() {
        if match?.frame.winner != nil {link.close();linked=false;return}
        reset(.lost)
    }
    private func prepare(_ challenger:DuelHero,_ bot:DuelDifficulty?=nil) {
        result=nil
        let opponent=challenger.model
        models=side==0 ? [model,opponent]:[opponent,model]
        match=side==0 ? DuelMatch(local,challenger,bot:bot):DuelMatch(challenger,local)
        match?.cue=cue;confirmExit=false;sendIn=0;playback=DuelPlayback()
        gaits=[Gait(),Gait()]
        lastX=match?.frame.players.map(\.x) ?? []
    }
    func command(_ command:DuelCommand) {
        switch command {
        case .open:break
        case .back:reset()
        case .bots:reset(.bots)
        case .choose(let n):if Job.all.indices.contains(n) {job=n}
        case .difficulty(let d):difficulty=d
        case .fight:
            reset(.playing);prepare(.bot(job,against:local),difficulty)
        case .host:reset(.host);link.host()
        case .search:reset(.search);side=1;link.search()
        case .join(let code):
            guard page == .search else {return}
            page = .connecting;silence=0;link.join(code)
        case .accept:
            guard page == .approve,let guest else {return}
            prepare(guest);page = .waiting;send(.start(local))
        case .exit:confirmExit=true;control(.controls(0,false))
        case .cancel:confirmExit=false
        }
    }
    func receive(_ packet:DuelPacket) {
        silence=0
        switch packet {
        case .join(let hero) where page == .host && side==0 && hero.valid:
            guest=hero;page = .approve
        case .start(let hero) where page == .waiting && side==1 && hero.valid:
            prepare(hero);page = .playing;send(.ready)
        case .ready where page == .waiting && side==0:
            guard let match else {lost();return}
            page = .playing;send(.state(match.frame))
        case .move(let move) where page == .playing && side==0:
            match?.input(1,move)
        case .state(let frame) where page == .playing && side==1 && frame.valid:
            guard let match,frame.time>=match.frame.time,match.frame.winner==nil else {return}
            let last=display(match)
            playback.append(frame)
            match.frame=frame
            playChanges(last,display(match),match)
            finishIfNeeded()
        case .ping:break
        case .leave:lost()
        default:lost()
        }
    }
    private func playChanges(_ last:DuelFrame,_ frame:DuelFrame,_ match:DuelMatch) {
        if last.time<0 && ceil(-last.time) != ceil(-frame.time) {cue?(frame.time>=0 ? .ultimate:.tap)}
        let heard=last.sounds?.last?.sequence ?? 0
        for event in frame.sounds ?? [] where event.sequence>heard {cue?(event.cue(match.heroes))}
    }
    func control(_ move:DuelMove) {
        guard page == .playing,let match,match.fighting else {return}
        if side==0 {match.input(0,move)} else {send(.move(move))}
    }
    func position(_ i:Int)->Joint {
        guard let match else {return .zero}
        let s=display(match).players[i]
        return Joint(s.x,s.y)
    }
    var viewLeft:Double {
        guard let match else {return 0}
        return display(match).players[side].viewLeft
    }
    // The arena scales horizontally with each phone. Follow the same
    // interpolated world positions as the renderer, before camera panning.
    private func walk(_ dt:Double,_ width:Double) {
        guard page == .playing,let match else {return}
        let frame=display(match)
        if lastX.isEmpty {lastX=frame.players.map(\.x)}
        for i in gaits.indices {
            let fighter=frame.players[i],x=fighter.x
            let dx=x-lastX[i]
            lastX[i]=x
            let walking=fighter.walking && fighter.motion.grounded && fighter.dash==0 && abs(dx)<100
            let distance=walking ? dx*fighter.face*width/DuelMatch.viewWidth:0
            gaits[i].advanceHero(distance,dt,height:Self.heroHeight)
        }
    }
    func tick(_ dt:Double,width:Double=DuelMatch.viewWidth) {
        defer {walk(dt,width)}
        clock+=dt
        if side==1,let match {
            let last=display(match)
            playback.advance(dt)
            playChanges(last,display(match),match)
        }
        if linked || page == .connecting {
            silence+=dt;pulse+=dt
            if silence>10 {lost();return}
            if linked && pulse>=1 {pulse=0;send(.ping)}
        }
        guard page == .playing,side==0,let match,match.frame.winner==nil else {return}
        match.tick(dt)
        finishIfNeeded()
        guard linked else {return}
        sendIn-=dt
        if sendIn<=1e-9 || match.frame.winner != nil || match.frame.time==0 {
            send(.state(match.frame));sendIn=sendIn>0 || sendIn <= -interval ? interval:sendIn+interval
        }
    }
    func suspend() {
        if linked || page == .connecting {lost()}
        else if page == .host || page == .search {reset()}
    }
}

extension Game {
    func duelAction(_ command:DuelCommand) {
        if command == .open {
            guard b.screen == .field,duel==nil else {return}
            duel=DuelRoom(p)
            duel?.finished={ [weak self] result in
                guard let self else {return}
                var record=self.p.pvp ?? PvPRecord()
                record.add(result)
                self.b.p.pvp=record
                self.saves.write(self.p)
            }
            duel?.cue={ [weak self] sound in self?.b.play(sound) }
        } else if command == .back && duel?.page == .lobby {
            duel?.reset();duel=nil
        } else {duel?.command(command)}
        clear();b.play(.tap)
    }
    func duelControls() {
        guard let duel,!duel.confirmExit else {return}
        let axis=stick?.axis ?? 0
        let held=skillPress.values.contains{$0.immediate}
        duel.control(.controls(axis,held))
    }
    func duelTouch(_ id:Int,_ pt:CGPoint?,_ began:Bool) {
        guard let duel else {return}
        guard let pt else {
            let pending=skillPress.removeValue(forKey:id)
            if pressed.removeValue(forKey:id) != nil {duelControls()}
            if let press=pending,!press.immediate,duel.clock-press.began<SkillPress.delay {
                duel.control(.cast(press.skill))
            }
            return
        }
        let action=buttons.reversed().first{$0.bounds.contains(pt)}?.action
        if !began {
            if let press=skillPress[id],action != press.action {cancelTouch(id);return}
            return
        }
        guard let action else {return}
        if case .duel=action {act(action);return}
        guard let match=duel.match,match.fighting,!duel.confirmExit else {return}
        if action == .joystick {moveStick(id,pt);return}
        if let code=pressedSkill(action) {
            guard code>=0,match.frame.players[duel.side].cooldown[code]<=0 else {return}
            skillPress[id]=SkillPress(action:action,skill:code,began:duel.clock,immediate:code==0)
            pressed[id]=action
            if code==0 {duelControls()}
            return
        }
        pressed[id]=action
        switch action {
        case .jump:duel.control(.jump)
        case .evade:duel.control(.dash)
        default:break
        }
    }
}
