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
            a.shieldTime=max(0,a.shieldTime-elapsed);a.root=max(0,a.root-elapsed)
            a.attack=max(0,a.attack-elapsed)
            for k in a.cooldown.indices where a.cooldown[k]>0 {a.cooldown[k]=max(0,a.cooldown[k]-elapsed)}
            for k in a.buff.indices where a.buff[k]>0 {a.buff[k]=max(0,a.buff[k]-elapsed)}
            frame.players[i]=a
        }
        for i in frame.effects.indices {frame.effects[i].age+=elapsed}
        visible=frame
    }
}

// A guest has two clocks. Opponents use the buffered snapshots above. Our
// own controls run at the local physics rate on a disposable copy of the
// fighter. The real match never steps on this phone.
final class DuelPrediction {
    private struct Input {
        let number:Int,at:Double,action:DuelMove
    }
    private let simulation:DuelMatch
    private var pending=[Input]()
    private var sequence=0,confirmed=0
    private var anchor=0.0,sinceState=0.0
    private var error=Joint.zero,cameraError=0.0,remaining=0.0
    private static let horizon=0.25,step=1.0/120
    private(set) var active=false
    private var overflow=false

    init(_ match:DuelMatch) {
        simulation=DuelMatch(match.heroes[0],match.heroes[1])
    }
    var fighter:DuelFighter {simulation.frame.players[1]}
    var position:Joint {Joint(fighter.x,fighter.y)+error}
    var viewLeft:Double {(fighter.viewLeft+cameraError).clamped(0,DuelMatch.width-DuelMatch.viewWidth)}

    // Commands are ordered by TCP. Never drop a release even if the host
    // stalls. On overflow wait for a complete acknowledgement before resuming.
    func issue(_ action:DuelMove,_ now:Double)->DuelPacket {
        sequence+=1
        if pending.count>=128 {pending.removeAll();overflow=true;active=false}
        if !overflow {
            pending.append(Input(number:sequence,at:now,action:action))
            if active && sinceState<Self.horizon {
                let before=fighter.x
                simulation.input(1,action)
                if abs(before-fighter.x)>80 {clearCorrection()}
            }
        }
        return .input(sequence,action)
    }
    private func clearCorrection() {
        error = .zero;cameraError=0;remaining=0
    }
    private func simulate(_ duration:Double) {
        var left=duration
        while left>1e-9 {
            let dt=min(Self.step,left)
            simulation.stepPreview(dt)
            left-=dt
        }
    }
    func accepts(_ ack:DuelAck)->Bool {
        (confirmed...sequence).contains(ack.sequence)
    }
    func reconcile(_ frame:DuelFrame,_ ack:DuelAck,_ now:Double) {
        if overflow {
            guard ack.sequence==sequence else {return}
            overflow=false;anchor=now-frame.time
        } else if ack.sequence>confirmed {
            guard let input=pending.first(where:{$0.number==ack.sequence}) else {return}
            // The host clock at consumption corresponds to our input instant.
            // Subtract host time already simulated, including held movement.
            anchor=input.at-ack.at
            pending.removeAll{$0.number<=ack.sequence}
        } else if !active {anchor=now-frame.time}
        confirmed=ack.sequence
        let old=position,oldCamera=viewLeft
        let fresh=active && sinceState<Self.horizon
        let prior=Joint(fighter.x,fighter.y),priorCamera=fighter.viewLeft
        simulation.restorePreview(frame,ack)
        // Never advance past a command the host has not consumed, even if
        // several snapshots arrive together or the estimated clocks drift.
        var t=max(now-Self.horizon,min(frame.time+anchor,pending.first?.at ?? now,now))
        for input in pending {
            let next=max(t,input.at)
            simulate(next-t)
            simulation.input(1,input.action)
            t=next
        }
        simulate(now-t)
        active=true;sinceState=0
        let corrected=Joint(fighter.x,fighter.y)
        let delta=old-corrected
        if !fresh || delta.length>80 || abs(oldCamera-fighter.viewLeft)>80 {
            clearCorrection()
        } else if (prior-corrected).length>0.0001 || abs(priorCamera-fighter.viewLeft)>0.0001 {
            error=delta;cameraError=oldCamera-fighter.viewLeft
            remaining=delta.length<=2 ? 0.04:0.12
        }
    }
    func tick(_ dt:Double) {
        guard active else {return}
        let advance=min(dt,max(0,Self.horizon-sinceState))
        sinceState+=dt
        simulate(advance)
        if remaining>0 {
            // Ease the rendered offset only. The next jump, dash and collision
            // always use the corrected simulation, even during a blend.
            let fraction=max(0,1-dt/remaining)
            error=error*(fraction*fraction)
            cameraError*=fraction*fraction
            remaining=max(0,remaining-dt)
        }
    }
    func overlay(_ frame:inout DuelFrame,_ authority:DuelFrame) {
        guard active else {return}
        let pose=fighter
        // Resources, protection, timers and hit results stay host-owned.
        var local=authority.players[1]
        local.x=position.x;local.y=position.y;local.scroll=viewLeft
        // Vanish changes appearance immediately on cast and on attack.
        // Rejections, hits and Seeker are corrected by the next host frame.
        if local.hidden != pose.hidden {local.buff[2]=pose.buff[2]}
        local.vy=pose.vy;local.motion=pose.motion;local.face=pose.face
        local.walking=pose.walking;local.stride=pose.stride;local.dash=pose.dash
        local.swing=pose.swing;local.swingLength=pose.swingLength;local.swings=pose.swings
        frame.players[1]=local
        // Replace only our casts. Keep both players' server damage numbers
        // and the other player's buffered effects, including projectiles.
        frame.effects.removeAll{$0.side==1 && $0.id>=0}
        frame.effects.append(contentsOf:simulation.frame.effects)
    }
}

final class DuelRoom {
    enum Page {case lobby,bots,host,search,connecting,approve,waiting,playing,lost}
    var page=Page.lobby
    private(set) var campTicket:CampTicket?
    func pair(_ ticket:CampTicket,hosting:Bool,network:Bool=true) {
        reset(hosting ? .host:.connecting)
        campTicket=ticket;side=hosting ? 0:1
        guard network else {return}
        if hosting {link.host(camp:ticket.service)}
        else {link.search(camp:ticket.service)}
    }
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
        guard result==nil,match.bot==nil,!match.frame.scoreless,match.frame.time>=DuelFrame.protectionDuration-1e-9 else {return}
        let outcome:PvPResult=winner==2 ? .draw:winner==side ? .win:.loss
        result=outcome
        finished?(outcome)
    }
    var clock=0.0
    private var silence=0.0,sendIn=0.0,pulse=0.0
    private var linked=false
    private var playback=DuelPlayback()
    private var prediction:DuelPrediction?
    static let heroHeight=HeroPose.height
    func display(_ match:DuelMatch)->DuelFrame {
        guard side==1,match.frame.winner==nil,var shown=playback.visible else {return match.frame}
        if shown.time>=0 {prediction?.overlay(&shown,match.frame)}
        return shown
    }
    private(set) var gaits=[Gait(),Gait()]
    private(set) var petReactions=[PetReaction(),PetReaction()]
    private(set) var walkers=[WalkingPet(),WalkingPet()]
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
            if self.side==1 {
                self.page = .waiting
                if let ticket=self.campTicket {self.send(.campJoin(ticket.guestProof,self.local))}
                else {self.send(.join(self.local))}
            }
        }
        link.packet={ [weak self] packet in self?.receive(packet) }
        link.failed={ [weak self] in self?.lost() }
    }
    func reset(_ next:Page = .lobby) {
        if next != .lost {campTicket=nil}
        link.close();linked=false;guest=nil;match=nil;models=[];playback=DuelPlayback();prediction=nil;result=nil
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
        match?.cue=cue;confirmExit=false;sendIn=0;playback=DuelPlayback();prediction=nil
        gaits=[Gait(),Gait()]
        petReactions=[PetReaction(),PetReaction()]
        walkers=[WalkingPet(),WalkingPet()]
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
        case .campJoin(let proof,let hero) where page == .host && side==0:
            guard let ticket=campTicket,proof==ticket.guestProof,ticket.matches(hero) else {lost();return}
            prepare(hero);page = .waiting;send(.campStart(ticket.hostProof,local))
        case .campStart(let proof,let hero) where page == .waiting && side==1 && match==nil:
            guard let ticket=campTicket,proof==ticket.hostProof,ticket.matches(hero) else {lost();return}
            prepare(hero);send(.ready)
        case .join(let hero) where campTicket==nil && page == .host && side==0 && hero.valid:
            guest=hero;page = .approve
        case .start(let hero) where campTicket==nil && page == .waiting && side==1 && hero.valid:
            prepare(hero);page = .playing;send(.ready)
        case .ready where page == .waiting && side==0:
            guard let match else {lost();return}
            page = .playing;send(.state(match.snapshot))
        case .input(let sequence,let move) where page == .playing && side==0:
            match?.accept(sequence,move)
        case .move(let move) where page == .playing && side==0:
            match?.input(1,move)
        case .state(let frame) where (page == .playing || (page == .waiting && campTicket != nil)) && side==1 && frame.valid:
            guard let match,frame.time>=match.frame.time,match.frame.winner==nil else {return}
            page = .playing
            let last=playback.visible ?? match.frame
            if let ack=frame.guest,frame.time>=0,frame.winner==nil {
                let predictor=prediction ?? DuelPrediction(match)
                guard predictor.accepts(ack) else {return}
                predictor.reconcile(frame,ack,clock)
                prediction=predictor
            } else {prediction=nil}
            playback.append(frame)
            match.frame=frame
            playChanges(last,playback.visible ?? frame,match)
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
        if side==0 {match.input(0,move)}
        else if let prediction {send(prediction.issue(move,clock))}
        else {send(.move(move))}
    }
    func position(_ i:Int)->Joint {
        guard let match else {return .zero}
        if side==1,match.frame.winner==nil,let visible=playback.visible {
            if i==side,visible.time>=0,let prediction,prediction.active {return prediction.position}
            return Joint(visible.players[i].x,visible.players[i].y)
        }
        return Joint(match.frame.players[i].x,match.frame.players[i].y)
    }
    var viewLeft:Double {
        guard let match else {return 0}
        if side==1,match.frame.winner==nil,let visible=playback.visible {
            if visible.time>=0,let prediction,prediction.active {return prediction.viewLeft}
            return visible.players[side].viewLeft
        }
        return match.frame.players[side].viewLeft
    }
    // Only read motion here. Avoid copying the effect list every physics step.
    private func walk(_ dt:Double,_ width:Double) {
        guard page == .playing,let match else {return}
        let frame=side==1 && match.frame.winner==nil ? playback.visible ?? match.frame:match.frame
        if lastX.isEmpty {lastX=frame.players.map(\.x)}
        for i in gaits.indices {
            let fighter:DuelFighter,x:Double
            if side==1,i==side,frame.time>=0,let prediction,prediction.active {
                fighter=prediction.fighter;x=prediction.position.x
            } else {fighter=frame.players[i];x=fighter.x}
            let dx=x-lastX[i]
            lastX[i]=x
            let walking=fighter.walking && fighter.motion.grounded && fighter.dash==0 && abs(dx)<100
            let distance=walking ? dx*fighter.face*width/DuelMatch.viewWidth:0
            gaits[i].advanceHero(distance,dt,height:Self.heroHeight)
            let hero=match.heroes[i]
            petReactions[i].advance(hero.pet,dt)
            walkers[i].advance(hero.pet,dt,x:x,y:position(i).y,velocity:fighter.vy,direction:fighter.face,
                               down:fighter.motion.grounded,wings:hero.costume[1],ledges:DuelMatch.ledges,
                               width:DuelMatch.width,scale:width/DuelMatch.viewWidth)
        }
    }
    func tick(_ dt:Double,width:Double=DuelMatch.viewWidth) {
        defer {walk(dt,width)}
        clock+=dt
        if side==1,let match {
            let last=playback.visible ?? match.frame
            prediction?.tick(dt)
            playback.advance(dt)
            playChanges(last,playback.visible ?? match.frame,match)
        }
        if (linked || page == .connecting) && (campTicket==nil || page == .playing) {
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
            send(.state(match.snapshot));sendIn=sendIn>0 || sendIn <= -interval ? interval:sendIn+interval
        }
    }
    func suspend() {
        if linked || page == .connecting {lost()}
        else if page == .host || page == .search {reset()}
    }
}

extension Game {
    func enterDuel(_ room:DuelRoom) {
        duel=room
        room.finished={ [weak self] result in
            guard let self else {return}
            var record=self.p.pvp ?? PvPRecord()
            record.add(result)
            self.b.p.pvp=record
            self.saves.write(self.p)
        }
        room.cue={ [weak self] sound in self?.b.play(sound) }
        room.match?.cue=room.cue
    }
    func duelAction(_ command:DuelCommand) {
        if command == .open {
            guard b.screen == .field,duel==nil,campDuel==nil else {return}
            enterDuel(DuelRoom(p))
        } else if command == .back && (duel?.page == .lobby || duel?.campTicket != nil) {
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
