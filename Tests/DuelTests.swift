import Foundation
import CoreGraphics
import ImageIO
import Network

@main struct DuelTests {
    static let dt=1.0/120
    static func hero(_ job:Int)->Profile {
        var p=Profile(job:job)
        p.level=100;p.mastery.level=100;p.recommend()
        for id in [2,3,6,9] {p.mastery.learn(id,base:p.level)}
        p.worn=[Gear(slot:0,level:100,rarity:4)]
        return p
    }
    static func rules() {
        for job in 0...3 {
            let p=hero(job),player=DuelHero(p)
            precondition(player.valid && player.maxHP==p.maxHP*10)
            for level in DuelDifficulty.allCases {
                let bot=DuelHero.bot(job,against:player)
                precondition(bot.valid && bot.level==p.level && bot.job==job)
                let m=DuelMatch(player,bot,bot:level)
                for n in 0..<600 {
                    m.input(0,.controls(1,true));m.input(1,.cast(9));m.input(0,.jump)
                    precondition(!m.fighting && m.frame.time<0 && m.frame.players[0].x==238)
                    precondition(m.frame.players[0].hp==player.maxHP && m.frame.players[1].hp==bot.health*10)
                    if n%120==0 {precondition(Int(ceil(-m.frame.time-1e-7))==5-n/120)}
                    m.tick(dt)
                }
                precondition(m.frame.time==0 && m.fighting && m.frame.players[0].y==0 && m.frame.effects.isEmpty)
                for tick in 0..<120*160 {
                    m.tick(dt)
                    if tick%120==0 {precondition(m.frame.valid)}
                    if m.frame.winner != nil {break}
                }
                precondition(m.frame.winner==1,"inactive player should lose to \(job) \(level)")
                let end=m.frame.time
                m.input(0,.cast(9));m.tick(dt);precondition(end==m.frame.time)
            }
            let m=DuelMatch(player,DuelHero(hero(3)))
            m.frame.time=0;m.frame.players[1].x=350
            m.input(0,.cast(3))
            precondition(m.frame.players[0].buff[3]==120 && m.frame.players[0].cooldown[3]==60)
            m.input(1,.cast(2))
            precondition(m.frame.players[1].buff[2]==10 && m.frame.players[1].cooldown[2]==15)
            m.input(0,.cast(9))
            for _ in 0..<1200 {m.tick(dt)}
            precondition(m.frame.players[1].hp==m.heroes[1].maxHP && !m.frame.players[1].hidden)
            m.input(0,.controls(0,true))
            for _ in 0..<120 {m.tick(dt)}
            precondition(m.frame.players[1].hp<m.heroes[1].maxHP)
            m.input(0,.controls(0,false));m.input(0,.jump)
            for _ in 0..<24 {m.tick(dt)}
            precondition(m.frame.players[0].y>0)
            m.input(0,.dash);precondition(m.frame.players[0].immune)
        }
        print("PASS all classes, bot tiers, 5s gate, HP x10, buffs, movement, knockout")
    }
    static func wire() throws {
        var p=hero(2)
        p.appearance.photo=UUID()
        let player=DuelHero(p)
        var stream=DuelStream()
        let data=try DuelStream.encode(.join(player))
        precondition(!String(decoding:data,as:UTF8.self).contains(p.appearance.photo!.uuidString))
        let empty=try stream.read(data.prefix(12))
        precondition(empty.isEmpty)
        let pair=try stream.read(data.dropFirst(12)+data)
        precondition(pair.count==2)
        guard case let .join(decoded)=pair[0] else {fatalError()}
        precondition(decoded.valid && decoded.model.appearance.photo==nil)
        do {_=try stream.read(Data(repeating:1,count:DuelStream.limit));fatalError()} catch DuelStream.Failure.oversized {}
        var bad=player;bad.slots[1]=Int.max;precondition(!bad.valid)
        // The real room state machine on both sides, including the actual wire
        // encoder, fragmented reads, ready gate, heartbeats and final result.
        var toHost=Data(),toGuest=Data()
        let host=DuelRoom(hero(0)){toGuest.append(try! DuelStream.encode($0))}
        let guest=DuelRoom(hero(2)){toHost.append(try! DuelStream.encode($0))}
        var clientStream=DuelStream(),serverStream=DuelStream()
        func flush() throws {
            if !toHost.isEmpty {
                let data=toHost;toHost.removeAll()
                for packet in try serverStream.read(data) {host.link.packet?(packet)}
            }
            if !toGuest.isEmpty {
                let data=toGuest;toGuest.removeAll()
                for fragment in [data.prefix(5),data.dropFirst(5)] {
                    for packet in try clientStream.read(fragment) {guest.link.packet?(packet)}
                }
            }
        }
        host.page = .host;guest.page = .connecting;guest.side=1
        host.link.connected?();guest.link.connected?();try flush()
        precondition(host.page == .approve && guest.page == .waiting && host.match==nil)
        host.command(.accept);try flush();try flush()
        precondition(host.page == .playing && guest.page == .playing)
        guest.control(.controls(-1,true))
        precondition(toHost.isEmpty)
        for step in 0..<120*110 {
            if step==610 {guest.control(.controls(-1,true))}
            host.tick(dt);guest.tick(dt);try flush()
            if host.match?.frame.winner != nil {break}
        }
        guard let h=host.match,let g=guest.match else {fatalError("Disconnected during duel")}
        precondition(h.frame.winner==1 && g.frame.winner==1)
        for i in 0...1 {
            precondition(g.frame.players[i].hp==h.frame.players[i].hp && g.frame.players[i].x==h.frame.players[i].x)
        }
        host.link.failed?();precondition(host.match?.frame.winner==1)
        host.reset(.host);host.receive(.state(g.frame));precondition(host.page == .lost)
        guest.reset(.connecting);guest.tick(11);precondition(guest.page == .lost)
        print("PASS host/guest handshake, guest controls, frame sync, disconnection and validation")
    }
    static func network() throws {
        // Exercise actual TCP framing and input delivery without a second device.
        let listener=try NWListener(using:DuelLink.parameters)
        let host=DuelRoom(hero(0)),guest=DuelRoom(hero(2))
        host.page = .host;guest.page = .connecting;guest.side=1
        defer {listener.cancel();host.reset();guest.reset()}
        listener.newConnectionHandler={host.link.connect($0)}
        listener.stateUpdateHandler={state in
            if case .ready=state,let port=listener.port {
                guest.link.connect(NWConnection(host:"127.0.0.1",port:port,using:DuelLink.parameters))
            }
            if case .failed(let error)=state {print("Loopback failed \(error)")}
        }
        listener.start(queue:.main)
        func waitFor(_ condition:()->Bool) {
            let until=Date().addingTimeInterval(4)
            while !condition() && Date()<until {RunLoop.main.run(until:Date().addingTimeInterval(0.01))}
            precondition(condition(),"Network step failed \(host.page) / \(guest.page)")
        }
        waitFor{host.page == .approve}
        host.command(.accept)
        waitFor{host.page == .playing && guest.page == .playing}
        for _ in 0..<600 {host.tick(dt)}
        waitFor{guest.match!.fighting}
        guest.control(.controls(-1,true))
        waitFor{host.tick(dt);return host.match!.frame.players[1].x<840}
        for _ in 0..<120 {host.tick(dt)}
        waitFor{guest.match!.frame.players[0].hp<host.local.maxHP}
        host.reset()
        waitFor{guest.page == .lost}
        print("PASS physical TCP loopback, two endpoints and disconnect")
    }
    static func ui() {
        let key="DuelTests."+UUID().uuidString,defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let saves=Saves(defaults)
        var p=hero(0);p.nickname="Roux"
        p.looks=Wardrobe(owned:[0,1,2],wearing:[0,1,2])
        saves.write(p)
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),saves)
        game.play(0)
        let field=game.b
        field.hp-=12
        let hp=field.hp,age=field.age,coins=field.p.coins
        func press(_ a:Action) {
            game.render()
            guard let button=game.buttons.first(where:{$0.action==a}) else {fatalError("Missing \(a)")}
            game.touch(91,CGPoint(x:button.bounds.midX,y:button.bounds.midY),true)
        }
        func tap(_ a:Action) {press(a);game.touch(91,nil)}
        snapshot(game,"DuelMain")
        tap(.duel(.open))
        snapshot(game,"DuelLobby")
        tap(.duel(.bots));tap(.duel(.choose(1)));tap(.duel(.difficulty(.hard)))
        snapshot(game,"DuelBot")
        tap(.duel(.fight))
        let room=game.duel!,m=room.match!
        precondition(m.heroes[1].job==1 && m.bot == .hard)
        for _ in 0..<265 {game.simulate(dt)}
        snapshot(game,"DuelCount")
        for _ in 0..<335 {game.simulate(dt)}
        snapshot(game,"DuelPlay")
        press(.walk(1));for _ in 0..<37 {game.simulate(dt)};game.touch(91,nil)
        precondition(m.frame.players[0].x>238)
        for (n,id) in [2,3,6,9].enumerated() {
            tap(.skill(n))
            precondition(m.frame.players[0].cooldown[id]>0)
            for _ in 0..<45 {game.simulate(dt)}
        }
        snapshot(game,"DuelSpells")
        game.w=1067;game.inset=16;game.bottom=12
        snapshot(game,"DuelNarrow")
        tap(.duel(.exit));tap(.duel(.cancel))
        m.frame.players[1].hp=0
        snapshot(game,"DuelWon")
        tap(.duel(.fight));precondition(room.match!.frame.time == -5)
        tap(.duel(.exit));tap(.duel(.back));tap(.duel(.back))
        precondition(game.duel==nil && field===game.b && field.age==age && field.hp==hp && field.p.coins==coins)
        print("PASS lobby, class selection, controls, replay, snapshots, preserved campaign")
    }
    static func main() throws {
        setbuf(stdout,nil)
        if CommandLine.arguments.contains("--network") {try network();return}
        rules();try wire();ui()
    }
    static func snapshot(_ game:Game,_ name:String) {
        let image=canvas(game.w,600,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            game.render();game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }
}
