import Foundation

enum DuelCommand:Equatable {
    case open,back,bots,choose(Int),difficulty(DuelDifficulty),fight
    case host,search,join(String),accept,exit,cancel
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
    private var previous:DuelFrame?,interpolation=0.0
    static let heroHeight=128.0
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
        link.close();linked=false;guest=nil;match=nil;models=[];previous=nil;result=nil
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
        match?.cue=cue;confirmExit=false;sendIn=0;previous=nil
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
            let last=match.frame
            if last.time<0 && ceil(-last.time) != ceil(-frame.time) {cue?(frame.time>=0 ? .ultimate:.tap)}
            let heard=last.sounds?.last?.sequence ?? 0
            for event in frame.sounds ?? [] where event.sequence>heard {
                cue?(event.cue(match.heroes))
            }
            previous=last;interpolation=0
            match.frame=frame
            finishIfNeeded()
        case .ping:break
        case .leave:lost()
        default:lost()
        }
    }
    func control(_ move:DuelMove) {
        guard page == .playing,let match,match.fighting else {return}
        if side==0 {match.input(0,move)} else {send(.move(move))}
    }
    func position(_ i:Int)->Joint {
        guard let match else {return .zero}
        let s=match.frame.players[i],point=Joint(s.x,s.y)
        guard side==1,let old=previous?.players[i],abs(s.x-old.x)<100 else {return point}
        return Joint(old.x,old.y).toward(point,min(1,interpolation/interval))
    }
    var viewLeft:Double {
        guard let s=match?.frame.players[side] else {return 0}
        guard side==1,let old=previous?.players[side],abs(s.x-old.x)<100 else {return s.viewLeft}
        return old.viewLeft+(s.viewLeft-old.viewLeft)*min(1,interpolation/interval)
    }
    // The arena scales horizontally with each phone. Follow the same
    // interpolated world positions as the renderer, before camera panning.
    private func walk(_ dt:Double,_ width:Double) {
        guard page == .playing,let match else {return}
        if lastX.isEmpty {lastX=match.frame.players.map(\.x)}
        for i in gaits.indices {
            let fighter=match.frame.players[i],x=position(i).x
            let dx=x-lastX[i]
            lastX[i]=x
            let walking=fighter.walking && fighter.motion.grounded && fighter.dash==0 && abs(dx)<100
            let distance=walking ? dx*fighter.face*width/DuelMatch.viewWidth:0
            gaits[i].advanceHero(distance,dt,height:Self.heroHeight)
        }
    }
    func tick(_ dt:Double,width:Double=DuelMatch.viewWidth) {
        defer {walk(dt,width)}
        clock+=dt;interpolation+=dt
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
        if sendIn<=0 || match.frame.winner != nil || match.frame.time==0 {
            send(.state(match.frame));sendIn=interval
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
