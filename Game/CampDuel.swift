import Foundation

// One small, server-timestamped message per directed pair of seats. Seat
// numbers are reused, so both visit sessions must still match.
struct CampSignal:Decodable {
    enum Kind:String,Decodable {case offer,accept,decline,cancel,fail}
    let s,r,id:String,kind:Kind,t:Double
    static let offerTime=30.0,pairTime=12.0
    func valid(at now:Double)->Bool {
        UUID(uuidString:s) != nil && UUID(uuidString:r) != nil && s != r &&
        id.utf8.count==32 && id.utf8.allSatisfy{(48...57).contains($0) || (97...102).contains($0)}
        && now-t >= -3000 && now-t < Self.offerTime*1000
    }
}

struct CampTicket {
    let id,name:String,job:Int
    // Only the rendezvous prefix is advertised by Bonjour. Each side must
    // also supply its own unpublished part over the local connection.
    var service:String {"Camp-"+id.prefix(8)}
    var hostProof:String {String(id.dropFirst(8).prefix(12))}
    var guestProof:String {String(id.suffix(12))}
    func matches(_ hero:DuelHero)->Bool {hero.valid && hero.name==name && hero.job==job}
}

final class CampDuel {
    enum Stage {case outgoing,incoming,pairing,failed,declined,expired}
    let peer:Visitor,ticket:CampTicket,seat:Int,target:String,visit:String
    private(set) var stage:Stage,room:DuelRoom?
    private var deadline:TimeInterval
    var left:Int {max(0,Int(ceil(deadline-ProcessInfo.processInfo.systemUptime)))}
    init(_ peer:Visitor,_ visit:String,_ incoming:CampSignal?=nil,age:Double=0) {
        self.peer=peer;seat=peer.seat ?? 0;target=peer.session ?? "";self.visit=visit
        ticket=CampTicket(id:incoming?.id ?? UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:""),
                          name:peer.hero.name,job:peer.hero.job)
        stage=incoming==nil ? .outgoing:.incoming
        deadline=ProcessInfo.processInfo.systemUptime+CampSignal.offerTime-max(0,age)
    }
    func accepts(_ from:Int,_ message:CampSignal)->Bool {
        from==seat && message.s==target && message.r==visit && message.id==ticket.id
    }
    func pair(_ profile:Profile,network:Bool=true) {
        guard stage == .outgoing || stage == .incoming else {return}
        let hosting=stage == .outgoing
        stage = .pairing
        deadline=ProcessInfo.processInfo.systemUptime+CampSignal.pairTime
        let room=DuelRoom(profile)
        self.room=room
        room.pair(ticket,hosting:hosting,network:network)
    }
    func stop(_ reason:Stage) {
        room?.reset();room=nil;stage=reason
    }
    func send(_ kind:CampSignal.Kind,_ bridge:CampBridge) {
        guard !visit.isEmpty,bridge.session==visit,!target.isEmpty else {stop(.failed);return}
        let sent=stage
        bridge.signal(seat,target,ticket.id,kind){[weak self] ok in
            guard let self,!ok,self.stage==sent,kind == .offer || kind == .accept else {return}
            self.stop(.failed)
        }
    }
    func expired(at now:TimeInterval=ProcessInfo.processInfo.systemUptime)->Bool {now>=deadline}
}

extension Game {
    func requestCampDuel(_ peer:Visitor) {
        guard campDuel==nil,duel==nil,b.screen == .field else {return}
        let invite=CampDuel(peer,town.bridge.session ?? "")
        campDuel=invite;clear();town.tray=nil
        invite.send(.offer,town.bridge)
    }
    func answerCampDuel(_ accepted:Bool) {
        guard let invite=campDuel else {return}
        clear();b.play(.tap)
        switch invite.stage {
        case .incoming:
            if accepted {
                guard !invite.expired(),town.bridge.session==invite.visit,
                      town.guests.contains(where:{$0.seat==invite.seat && $0.session==invite.target})
                else {invite.stop(.failed);return}
                invite.pair(p);invite.send(.accept,town.bridge);return
            }
            invite.send(.decline,town.bridge)
        case .outgoing:invite.send(.cancel,town.bridge)
        case .pairing:invite.send(.fail,town.bridge)
        default:break
        }
        invite.stop(.expired);campDuel=nil
    }
    private func readChallenges(_ uptime:Double) {
        guard let session=town.bridge.session,!town.mail.isEmpty else {return}
        for (from,(msg,received,initialAge)) in town.mail {
            let age=initialAge+max(0,uptime-received)
            guard msg.r==session,age<CampSignal.offerTime else {town.mail[from]=nil;continue}
            if msg.kind == .offer {
                guard msg.t > (town.lastOffer[from] ?? 0) else {town.mail[from]=nil;continue}
                guard let peer=town.guests.first(where:{$0.seat==from && $0.session==msg.s}) else {continue}
                town.lastOffer[from]=msg.t;town.mail[from]=nil
                guard campDuel==nil,duel==nil,b.screen == .field || b.screen == .visitor,
                      entry==nil,!lessonList,lesson==nil,disbandPrompt==nil,!showingReceipt,
                      watchPrompt==nil,!warpBuying,!b.cardDrops.requiresClose,b.cleared<=0 else {
                    town.bridge.signal(from,msg.s,msg.id,.decline);continue
                }
                if b.screen == .visitor {act(.resume)}
                clear();town.tray=nil;b.play(.tap)
                campDuel=CampDuel(peer,session,msg,age:age)
                continue
            }
            town.mail[from]=nil
            guard let invite=campDuel,invite.accepts(from,msg) else {continue}
            switch (msg.kind,invite.stage) {
            case (.accept,.outgoing):
                if invite.expired() {invite.send(.fail,town.bridge);invite.stop(.failed)}
                else {invite.pair(p)}
            case (.decline,.outgoing):invite.stop(.declined)
            case (.cancel,.incoming):invite.stop(.expired);campDuel=nil;clear()
            case (.fail,.pairing),(.fail,.outgoing),(.cancel,.pairing):invite.stop(.failed)
            default:break
            }
        }
    }
    func updateCampDuel(now:Double=ProcessInfo.processInfo.systemUptime) {
        readChallenges(now)
        guard let invite=campDuel else {return}
        switch invite.stage {
        case .pairing:
            // Keep the camp subscription until both phones have exchanged
            // the room handshake. The match itself uses DuelLink exclusively.
            guard let room=invite.room,!invite.expired(at:now),room.page != .lost else {
                invite.send(.fail,town.bridge);invite.stop(.failed);clear();return
            }
            if room.page == .playing {
                campDuel=nil;clear();enterDuel(room);leaveTown()
            }
        case .outgoing,.incoming:
            if invite.expired(at:now) {
                if invite.stage == .outgoing {invite.send(.cancel,town.bridge);invite.stop(.expired)}
                else {campDuel=nil}
                clear()
            } else if town.bridge.session != invite.visit || !town.guests.contains(where:{$0.seat==invite.seat && $0.session==invite.target}) {
                invite.stop(.failed)
            }
        default:break
        }
    }
    func campDuelPanel(_ invite:CampDuel) {
        buttons.removeAll()
        let th=language == .th,stage=invite.stage
        let title:String,detail:String
        switch stage {
        case .incoming:
            title=th ? "คำท้าดวล":"Duel invitation"
            detail=th ? "ท้าคุณดวล 2 นาที ผ่าน Wi-Fi เดียวกัน":"Challenges you to a 2-minute duel on the same Wi-Fi"
        case .outgoing:
            title=th ? "ส่งคำท้าดวลแล้ว":"Challenge sent"
            detail=th ? "รอการตอบรับ • ต้องใช้ Wi-Fi เดียวกัน":"Waiting for a reply • Same Wi-Fi required"
        case .pairing:
            title=th ? "กำลังจับคู่":"Pairing"
            detail=th ? "กำลังค้นหาอีกเครื่องบน Wi-Fi เดียวกัน":"Looking for the other player on this Wi-Fi"
        case .failed:
            title=th ? "จับคู่ไม่สำเร็จ":"Matchmaking failed"
            detail=th ? "คุณจะต้องอยู่ใกล้กันและเชื่อมต่อ Wi-Fi เดียวกัน":"Stay nearby and connect to the same Wi-Fi network."
        case .declined:
            title=th ? "ปฏิเสธคำท้า":"Challenge declined"
            detail=th ? "ผู้เล่นยังไม่พร้อมดวลในตอนนี้":"This player is not ready to duel."
        case .expired:
            title=th ? "คำท้าหมดเวลา":"Invitation expired"
            detail=th ? "ไม่ได้รับคำตอบภายใน 30 วินาที":"No reply within 30 seconds."
        }
        let waiting=stage == .outgoing || stage == .incoming || stage == .pairing
        fill(mid,300,w,600,0x0b1026,0.68)
        box(mid,300,604,328,30,0x34496d,0x101936,0xffda8a)
        box(mid,300,592,316,25,0x293e65,0x111c3c,0x798fb1)
        label("PvP Co-op",mid,429,18,0x92e6ff,true)
        label(title,mid,389,31,stage == .failed ? 0xff9b9b:0xffe596,true,550)
        box(mid,325,414,60,20,0x182443,0x182443,0x516d99)
        label(invite.ticket.name,mid-49,325,24,0xffffff,true,286)
        label("Lv. \(invite.peer.hero.level)",mid+142,325,19,0x97eaff,true,102)
        label(detail,mid,263,21,0xe0eeff,false,556)
        if waiting {label("\(invite.left)s",mid+244,424,18,0xffde87,true)}
        let no=stage == .incoming ? (th ? "ปฏิเสธ":"Decline"):waiting ? (th ? "ยกเลิก":"Cancel"):(th ? "ตกลง":"OK")
        pill(.town(.challenge(false)),no,mid-(stage == .incoming ? 126:0),196,228,!waiting)
        if stage == .incoming {
            pill(.town(.challenge(true)),th ? "รับคำท้า":"Accept",mid+126,196,228,true)
        }
    }
}
