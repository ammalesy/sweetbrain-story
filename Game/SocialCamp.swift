import Foundation

enum TownAction:Equatable {
    case view(String),browse(Int),invite,duel,chat,tray(Int),react(Int,Int)
}
struct TownSpeech:Decodable {
    var text:String?,emoji:Int?,motion:Int?
}
struct TownPose:Decodable {
    let x,y,face:Int
    let air:Bool
}
struct TownPerson:Decodable {
    let id,presence:String
    let pose:TownPose
    var hero:RankedHero?,speech:TownSpeech?,remaining:Double,mine:Bool?
}
// A public profile from a newer client can include an unfamiliar equipment
// encoding. Keep the room and the other guests online while it is refreshed.
extension TownPerson {
    init(from decoder:Decoder)throws {
        let data=try decoder.container(keyedBy:CodingKeys.self)
        id=try data.decode(String.self,forKey:.id)
        presence=try data.decode(String.self,forKey:.presence)
        pose=try data.decode(TownPose.self,forKey:.pose)
        mine=try data.decodeIfPresent(Bool.self,forKey:.mine)
        hero=try? data.decode(RankedHero.self,forKey:.hero)
        speech=try? data.decode(TownSpeech.self,forKey:.speech)
        remaining=try data.decode(Double.self,forKey:.remaining)
    }
    private enum CodingKeys:String,CodingKey {case id,presence,pose,mine,hero,speech,remaining}
}
final class Visitor {
    let id,presence:String,hero:RankedHero
    var model:Profile
    var pose:TownPose
    var x,y:Double
    var offset=0.0
    var displayX:Double {x+offset}
    var gait=Gait(),air=0.0,age=0.0
    var speech:TownSpeech?,remaining=0.0
    init(_ row:TownPerson,_ profile:RankedHero) {
        id=row.id;presence=row.presence;hero=profile;model=profile.model;pose=row.pose
        x=Double(pose.x);y=Double(pose.y)
    }
    func advance(_ dt:Double) {
        let old=x
        let dx=Double(pose.x)-x,dy=Double(pose.y)-y
        if abs(dx)>680 || abs(dy)>470 {
            x=Double(pose.x);y=Double(pose.y);gait=Gait()
        } else {
            x+=dx.clamped(-dt*560,dt*560)
            y+=dy.clamped(-dt*900,dt*900)
            gait.advanceHero(pose.air ? 0:x-old,dt)
        }
        air=(air+(pose.air ? 1.0:-1.0)*dt*8).clamped(0,1)
        age+=dt;remaining-=dt
        if remaining<=0 {speech=nil}
    }
}
final class SocialCamp {
    static let icons=["👋","❤️","👍","🎉","😆","😮","🔥","🙏"]
    static let faces=["😂","😭","😡"]
    weak var city:CityCamp?
    let visit=UUID().uuidString.lowercased()
    var zone=0,joined=false,solo=false,waiting=false
    var next=0.0,lastSeen=0.0,elapsed=0.0
    var request=0,failures=0
    var superseded=false
    var issue:String?
    var lastX = -1,lastY = -1
    var guests=[Visitor]()
    var speech:TownSpeech?,remaining=0.0
    var tray:Int?,selected:Visitor?,relation="",busy=false
    var online:Bool {joined && !solo}
    func packet(_ op:String)->[String:Any] {["op":op,"zone":zone,"visit":visit]}
    func apply(_ rows:[TownPerson]) {
        guests=rows.prefix(20).compactMap{row in
            guard row.mine != true,UUID(uuidString:row.id) != nil,UUID(uuidString:row.presence) != nil else {return nil}
            let item:Visitor
            if let prior=guests.first(where:{$0.id==row.id && $0.presence==row.presence}) {item=prior}
            else if let hero=row.hero,hero.valid {item=Visitor(row,hero)}
            else {return nil}
            item.pose=row.pose;item.remaining=min(10,row.remaining)
            item.speech=row.remaining>0 ? row.speech:nil
            return item
        }
    }
    // Separate stacked arrivals on the flat street, without changing network
    // coordinates, gait, or foot placement on roofs and while jumping.
    func arrange(_ localX:Double,_ localY:Double,_ dt:Double) {
        var taken=[localX]
        for guest in guests {
            var target=guest.x
            if localY<1,guest.y<1,!guest.pose.air {
                let side=localX>CityCamp.width/2 ? -1.0:1.0
                if abs(guest.x-localX)<68 {
                    for i in 1...20 {
                        let candidate=localX+side*Double(i)*98
                        if candidate<60 || candidate>CityCamp.width-60 {break}
                        if taken.allSatisfy({abs($0-candidate)>78}) {target=candidate;break}
                    }
                }
                taken.append(target)
            }
            let blend=guest.age==0 ? 1.0:min(1,dt*10)
            guest.offset+=(target-guest.displayX)*blend
        }
    }
    func announce(_ reply:SocialReply) {
        guard reply.ok==true else {return}
        speech=reply.speech;remaining=reply.remaining ?? 0
    }
}

extension Game {
    func leaveTown() {
        let room=town
        guard room.joined || room.waiting || room.city != nil || room.solo else {return}
        town=SocialCamp()
        if b.screen == .visitor {b.screen = .field;clear()}
        if room.joined || room.waiting {friends.api?(room.packet("campLeave")){_ in}}
    }
    func updateTown(_ dt:Double) {
        guard let city=b.camp,duel==nil,b.screen != .select,
              let api=friends.api else {leaveTown();return}
        if town.city !== city {
            leaveTown()
            town.city=city;town.zone=city.zone
            saves.write(p)
        }
        let room=town
        guard !room.solo,!room.superseded else {return}
        if b.screen != .field {room.tray=nil}
        for guest in room.guests {guest.advance(dt)}
        room.arrange(b.x,b.y,dt)
        if room.waiting {
            room.elapsed+=dt
            if room.elapsed>12 {
                room.request+=1;room.waiting=false;room.next=0;room.issue="network"
            }
        }
        room.remaining-=dt
        if room.remaining<=0 {room.speech=nil}
        room.next-=dt;room.lastSeen+=dt
        if room.lastSeen>=18 && room.joined {
            room.guests=[];room.joined=false;room.tray=nil
            if b.screen == .visitor {act(.resume)}
        }
        let x=Int(b.x.clamped(0,CityCamp.width)),y=Int(b.y.clamped(0,1500))
        let moving=x != room.lastX || y != room.lastY
        if moving && room.online && !room.guests.isEmpty {room.next=min(room.next,0.14)}
        guard !room.waiting,room.next<=0 else {return}
        let entering = !room.joined
        var data=room.packet(entering ? "campJoin":"campMove")
        data["job"]=p.job;data["x"]=x;data["y"]=y;data["face"]=b.face<0 ? -1:1
        data["air"] = !b.grounded
        if entering {
            data["route"]=["stage":b.stage.id,"origin":city.visit.origin,"viaGate":city.visit.viaGate] as [String:Any]
        }
        data["known"]=room.guests.map(\.presence)
        room.request+=1;room.elapsed=0
        let request=room.request
        room.waiting=true;room.lastX=x;room.lastY=y
        api(data){[weak self] reply in
            guard room.request==request else {return}
            room.waiting=false
            guard let self,self.town===room,self.b.camp===city else {
                if entering && reply.people != nil {api(room.packet("campLeave")){_ in}}
                return
            }
            if reply.solo==true {
                room.solo=true;room.guests=[];room.joined=false
                self.b.toast(self.language == .th ? "แคมป์เต็ม  •  เล่นในแคมป์ส่วนตัว":"Camp full  •  Private visit")
                return
            }
            guard let rows=reply.people,rows.contains(where:{$0.mine==true}) else {
                room.issue=reply.error ?? "network"
                room.failures+=1
                room.next=min(15,Double(room.failures)*2)
                if reply.error=="otherVisit" {room.superseded=true}
                if reply.error=="expired" || reply.error=="session" || room.superseded {
                    if reply.error=="expired" {room.next=0}
                    room.joined=false;room.guests=[];room.tray=nil
                    if self.b.screen == .visitor {self.act(.resume)}
                }
                return
            }
            room.lastSeen=0;room.joined=true;room.issue=nil;room.failures=0
            room.apply(rows)
            room.arrange(self.b.x,self.b.y,0)
            let active=room.guests.contains{$0.pose.x != Int($0.x) || $0.pose.y != Int($0.y)}
            room.next=room.guests.isEmpty ? 1.85:(moving || active ? 0.19:0.65)
        }
    }
    func townAction(_ action:TownAction) {
        let room=town,th=language == .th
        guard b.camp != nil,duel==nil else {return}
        guard room.online,let api=friends.api else {
            if room.solo {b.toast(th ? "แคมป์เต็ม • เล่นในแคมป์ส่วนตัว":"Camp full • Private visit")}
            else if friends.api==nil || room.issue=="session" {
                b.toast(th ? "เข้าสู่ระบบเพื่อใช้แคมป์ออนไลน์":"Sign in to join online camps")
            } else if room.superseded {
                b.toast(th ? "ไอดีนี้เข้าแคมป์อื่นแล้ว • ใช้คนละไอดีเพื่อเล่นด้วยกัน":"Account active elsewhere • Use different accounts")
            } else if room.issue=="camp" || room.issue=="invalid" {
                b.toast(th ? "รอข้อมูลตัวละครและด่านจากเซิร์ฟเวอร์":"Waiting for saved hero and map")
            } else {
                b.toast(th ? "กำลังเชื่อมต่อแคมป์อีกครั้ง…":"Reconnecting to camp…")
                if !room.waiting && room.failures<3 {room.next=0}
            }
            return
        }
        switch action {
        case .view(let id):
            guard (b.screen == .field || b.screen == .visitor),let guest=room.guests.first(where:{$0.id==id}) else {return}
            room.selected=guest;room.relation="";room.busy=false
            last = .field;b.screen = .visitor;clear()
            var data=room.packet("campInspect");data["peer"]=id
            api(data){[weak self] result in
                guard let self,self.town===room,room.selected===guest,self.b.screen == .visitor else {return}
                guard let relation=result.relation else {
                    self.act(.resume);self.b.toast(th ? "ไม่พบผู้เล่นในแคมป์":"Player unavailable");return
                }
                room.relation=relation
            }
        case .browse(let step):
            guard b.screen == .visitor,!room.guests.isEmpty,!room.busy else {return}
            let i=room.guests.firstIndex(where:{$0.id==room.selected?.id}) ?? 0
            let n=room.guests.count
            townAction(.view(room.guests[(i+step+n)%n].id))
        case .invite:
            guard b.screen == .visitor,let guest=room.selected,!room.busy,
                  ["new","incoming","retry"].contains(room.relation) else {return}
            let accept=room.relation=="incoming"
            room.busy=true
            api(["op":accept ? "accept":"request","peer":guest.id]){[weak self] result in
                guard let self,self.town===room,room.selected===guest else {return}
                room.busy=false
                if result.ok==true {
                    room.relation=accept ? "friend":"sent";self.friends.epoch+=1;self.friends.refreshIn=0
                } else {room.relation="retry"}
            }
        case .duel:
            guard b.screen == .visitor else {return}
            act(.resume);duelAction(.open)
        case .tray(let kind):
            guard b.screen == .field else {return}
            clear();room.tray=room.tray==kind ? nil:kind
        case .react(let kind,let icon):
            guard b.screen == .field,room.tray==kind else {return}
            room.tray=nil;clear()
            var data=room.packet(kind==0 ? "campEmoji":"campMotion")
            data["icon"]=icon
            api(data){ [weak self] result in
                guard self?.town===room else {return}
                room.announce(result)
                if result.error != nil {self?.b.toast(th ? "ส่งไม่สำเร็จ":"Could not send")}
            }
        case .chat:
            guard b.screen == .field else {return}
            room.tray=nil;clear()
            let row=FriendRow(id:"camp",name:tr("camp.name.\(room.zone)"),state:"camp",level:1+room.guests.count,job:0)
            friends.conversation?(row,{ [weak self] body,done in
                guard self?.town===room,room.online else {done(SocialReply(error:"expired"));return}
                let sending=body["op"] as? String=="send"
                var packet=room.packet(sending ? "campSend":"campChat")
                for key in ["messageID","text","after"] {packet[key]=body[key]}
                api(packet){ [weak self] result in
                    guard self?.town===room,room.online else {done(SocialReply(error:"expired"));return}
                    if sending {room.announce(result)}
                    done(result)
                }
            })
        }
    }
    func visitorPanel() {
        guard let visitor=town.selected else {return}
        rankDetail(visitor.hero,0)
        if town.guests.count>1 {
            // New arrivals can share exactly the same gate coordinates.
            orb(.town(.browse(-1)),"chevron.left",mid-415,339,42,white,enabled:!town.busy)
            orb(.town(.browse(1)),"chevron.right",mid-209,339,42,white,enabled:!town.busy)
        }
    }
    func visitorButtons(_ x:Double) {
        let th=language == .th
        let title:String
        switch town.relation {
        case "friend":title=th ? "เป็นเพื่อนกันแล้ว":"Already friends"
        case "incoming":title=th ? "รับเป็นเพื่อน":"Accept request"
        case "sent":title=th ? "ส่งคำขอแล้ว":"Requested"
        case "new":title=th ? "เพิ่มเพื่อน":"Add friend"
        case "retry":title=th ? "ลองอีกครั้ง":"Try again"
        default:title="…"
        }
        let ready=["new","incoming","retry"].contains(town.relation) && !town.busy
        pill(.town(.invite),title,x,145,258,true,ready,54)
        pill(.town(.duel),"PvP Co-op",x,79,258,false,true,54)
    }
    func townBar() {
        let y=bottom+30,dim=town.online ? 0.94:0.55
        orb(.town(.chat),"bubble.left.and.bubble.right.fill",mid-62,y,44,blue,dim)
        orb(.town(.tray(0)),"face.smiling",mid,y,44,gold,dim)
        orb(.town(.tray(1)),"figure.dance",mid+62,y,44,0xbfffea,dim)
        if town.online {
            box(mid-130,y,67,29,12,0x1f4564,0x162342,0x7399bc)
            label("\(town.guests.count+1)/20",mid-130,y,15,0x99f6e1)
        } else {
            let icon=town.solo ? "person.fill":(friends.api==nil || town.issue=="session" ? "person.crop.circle.badge.exclamationmark":"arrow.triangle.2.circlepath")
            symbol(icon,mid-130,y,23,town.issue==nil ? pale:gold)
        }
        guard let tray=town.tray,town.online else {return}
        let icons=tray==0 ? SocialCamp.icons:SocialCamp.faces
        let pitch=tray==0 ? min(52.0,(right-mid-348)/4):114.0
        let quest=b.nearbyQuestNPC.flatMap{p.contact($0,preferred:b.focusedHandIn)} != nil
        let cy=y+68+(b.nearGate==nil ? 0:64)+(quest ? 64:0)
        box(mid,cy,Double(icons.count)*pitch+16,66,24,0x314673,0x111a38,0xb0c9f3)
        for (i,icon) in icons.enumerated() {
            let x=mid+(Double(i)-Double(icons.count-1)/2)*pitch
            label(icon,x,cy+(tray==0 ? 0:9),29,white,false,44)
            if tray==1 {
                let titles=language == .th ? ["หัวเราะ","ร้องไห้","โมโห"]:["Laugh","Cry","Angry"]
                label(titles[i],x,cy-17,15,gold,false,106)
            }
            button(.town(.react(tray,i)),x,cy,pitch,60)
        }
    }
    func townArt(_ scroll:Double,_ base:Double) {
        for visitor in town.guests {
            let x=visitor.displayX-scroll,y=base+visitor.y
            guard x > -180,x<w+180 else {continue}
            visitor.model.reduced=p.reduced
            let motion=HeroMotion(gait:visitor.gait,airborne:visitor.air,idleTime:p.reduced ? 0:visitor.age,
                                  emotion:visitor.speech?.motion)
            avatar(visitor.model,x,y,HeroPose.height,Double(visitor.pose.face),0.96,motion)
            let width=min(164,Double(paint.fetch(.label(visitor.hero.name,16,white,true)).width)*0.5+22)
            box(x,y-16,width,24,10,0x155c71,0x0e203f,0x6ef3db,0.95)
            label(visitor.hero.name,x,y-16,16,0xbaffec,true,width-12)
            if b.screen == .field {button(.town(.view(visitor.id)),x,y+48,90,144)}
        }
    }
    func townBubble(_ speech:TownSpeech?,_ x:Double,_ feet:Double,_ mine:Bool) {
        guard let speech,x>0,x<w else {return}
        let y=min(436,feet+HeroPose.height+56)
        if let text=speech.text {
            var lines=[String](),line=""
            for c in text.prefix(160) {
                line.append(c)
                if line.count>=32 {lines.append(line);line=""}
            }
            if !line.isEmpty {lines.append(line)}
            let height=Double(lines.count)*22+16
            let width=min(338,max(96,Double(lines.map{$0.count}.max() ?? 1)*14+28))
            let center=x.clamped(width/2+6,w-width/2-6),lineY=min(y,469-height)
            box(center,lineY+height/2-18,width,height,15,mine ? 0x294d79:0x305b66,0x101832,mine ? gold:0x8bf6cd,0.97)
            for (i,line) in lines.reversed().enumerated() {label(line,center,lineY+1+Double(i)*22,17,white,false,width-22)}
        } else {
            let icon=speech.emoji.flatMap{SocialCamp.icons.indices.contains($0) ? SocialCamp.icons[$0]:nil}
                ?? speech.motion.flatMap{SocialCamp.faces.indices.contains($0) ? SocialCamp.faces[$0]:nil}
            guard let icon else {return}
            box(x,y,53,52,22,0x344c78,0x111e3e,mine ? gold:0x8bf6cd,0.96)
            label(icon,x,y,33,white,false,46)
        }
    }
}
