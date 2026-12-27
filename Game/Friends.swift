import Foundation

struct FriendRow:Decodable {
    let id,name,state:String
    let level,job:Int
    var unread:Bool?,online:Bool?
    var valid:Bool {UUID(uuidString:id) != nil && name.utf8.count<=128 && Job.all.indices.contains(job) && (1...100).contains(level)}
}
struct DirectMessage:Decodable,Identifiable {
    let id,text:String
    let time:Int
    let mine:Bool
    var name:String?
}
struct SocialReply:Decodable {
    var error:String?,ok:Bool?,pending:Bool?,rows:[FriendRow]?,hero:RankedHero?
    var totals:[Int]?,cooldown:Double?,owner:String?,lease:String?,life:Double?,seq:Int?,build:PartyBuild?
    var messages:[DirectMessage]?
    var unread:Bool?,unreadID:String?,cleared:Bool?
    var people:[TownPerson]?,solo:Bool?,relation:String?,speech:TownSpeech?,remaining:Double?
}
typealias SocialCall=([String:Any],@escaping (SocialReply)->Void)->Void
enum FriendAction:Equatable {
    case tab(Int),page(Int),search,refresh,view(String),chat(String),borrow(String),request(String),respond(String,Bool)
}

// A sealed batch stays identical on retry even as more kills arrive. The
// persisted queue is scoped to the signed-in game account, not the device.
struct PartyReport:Codable {
    let lease:String,seq:Int
    var life:Double,kills:[[Int]],sealed=false
    var disband:Bool?
}
final class Friends {
    var api:SocialCall?
    var prompt:((String,@escaping (String)->Void)->Void)?
    var conversation:((FriendRow,@escaping SocialCall)->Void)?
    var rows=[FriendRow](),results=[FriendRow](),tab=0,page=0,pending=false
    var detail:RankedHero?,peer="",query="",notice="",owner:String?
    var unread=false,partyMode=false
    var hasAlerts:Bool {pending || unread}
    var epoch=0
    var busy=false,checking=false,sending=false
    var refreshIn=0.0,sendIn=0.0
    private var presenceUntil=0.0
    func receivedPresence() {presenceUntil=ProcessInfo.processInfo.systemUptime+20}
    func online(_ row:FriendRow)->Bool {
        row.state=="friend" && row.online==true && ProcessInfo.processInfo.systemUptime<presenceUntil
    }
    var waitUntil=0.0
    var remaining:Int {max(0,Int(ceil(waitUntil-ProcessInfo.processInfo.systemUptime)))}
    var timer:String {String(format:"%02d:%02d",remaining/60,remaining%60)}
    var visible:[FriendRow] {
        tab==2 ? results:rows.filter{tab==0 ? $0.state=="friend":$0.state != "friend"}
    }
    var inbox:[PartyReport]=[]
    var lastSequence=0
    var loaded=false
    static let key="astra.party.reports.1"
    func restore(_ store:Saves) {
        guard !loaded else {return}
        loaded=true
        guard let data=store.defaults.data(forKey:Self.key),
              let queue=try? JSONDecoder().decode([PartyReport].self,from:data) else {return}
        inbox=queue
    }
    func persist(_ store:Saves) {
        if inbox.isEmpty {store.defaults.removeObject(forKey:Self.key)}
        else {store.defaults.set(try? JSONEncoder().encode(inbox),forKey:Self.key)}
    }
    func record(_ ally:Companion,_ foe:Foe?,_ store:Saves) {
        let life=(ally.hp/ally.maxHP).clamped(0,1)
        if inbox.last?.sealed != false || inbox.last?.lease != ally.lease || (inbox.last?.kills.count ?? 0)>=80 {
            lastSequence+=1
            inbox.append(PartyReport(lease:ally.lease,seq:lastSequence,life:life,kills:[]))
        }
        let index=inbox.count-1
        inbox[index].life=life
        if let foe {inbox[index].kills.append([foe.species,foe.mapID])}
        persist(store)
        if life==0 {
            owner=nil;waitUntil=ProcessInfo.processInfo.systemUptime+1800;sendIn=0
        }
    }
}
extension Game {
    func disbandParty() {
        let f=friends
        guard b.screen == .field,let ally=b.ally,ally.hp>0,f.api != nil else {return}
        // Queue after the last HP/kill report so offline disbands survive a
        // restart and earned XP is credited before the lease is released.
        f.restore(saves)
        f.epoch+=1;f.owner=nil;b.ally=nil
        f.inbox.append(PartyReport(lease:ally.lease,seq:f.lastSequence,life:1,kills:[],sealed:true,disband:true))
        f.persist(saves);f.sendIn=0
        sendPartyReport()
        b.toast(language == .en ? "Party disbanded":"ยุบ Party แล้ว")
    }
    func sendPartyReport() {
        let f=friends
        guard let api=f.api,!f.sending,!f.inbox.isEmpty else {return}
        f.sending=true;f.inbox[0].sealed=true;f.persist(saves)
        let report=f.inbox[0]
        let packet:[String:Any]=report.disband==true ? ["op":"disband","lease":report.lease]:
            ["op":"report","lease":report.lease,"seq":report.seq,"life":report.life,"kills":report.kills]
        api(packet){ [weak self] reply in
            guard let self else {return}
            f.sending=false
            if reply.ok==true || reply.error=="lease" {
                if !f.inbox.isEmpty {f.inbox.removeFirst()}
                if reply.error=="lease" {
                    f.inbox.removeAll{$0.lease==report.lease}
                    if self.b.ally?.lease==report.lease {self.b.ally=nil}
                    f.refreshIn=0
                }
                f.persist(self.saves)
                f.sendIn=f.inbox.first?.life==0 || f.inbox.last?.disband==true ? 0:6
                if report.disband==true {f.epoch+=1;f.refreshIn=0}
                if report.life==0 {f.refreshIn=0}
            } else {f.sendIn=5}
        }
    }
    func updateFriends(_ dt:Double) {
        let f=friends
        guard let api=f.api else {return}
        f.restore(saves)
        f.sendIn-=dt;f.refreshIn-=dt
        if !f.inbox.isEmpty && f.sendIn<=0 {sendPartyReport()}
        guard f.refreshIn<=0,!f.busy,!f.checking else {return}
        f.checking=true
        let epoch=f.epoch
        // Keep the authenticated session visible during PvP and hero selection,
        // but never apply party rewards to a duel or a preview hero.
        let open=b.screen == .friends && f.detail==nil && duel==nil
        f.refreshIn=5
        api(["op":open ? "state":"badge"]){ [weak self] reply in
            f.checking=false
            guard let self,!f.busy,f.epoch==epoch,reply.error==nil,
                  self.b.screen != .select,self.duel==nil else {return}
            self.syncFriends(reply)
        }
    }
    private func syncFriends(_ data:SocialReply) {
        let f=friends
        if let rows=data.rows {
            f.receivedPresence()
            f.rows=rows.filter{$0.valid}
            f.results=f.results.map{r in f.rows.first{$0.id==r.id} ?? r}
        }
        if let pending=data.pending {f.pending=pending}
        if let unread=data.unread {f.unread=unread}
        if let totals=data.totals {creditParty(totals)}
        if let cooldown=data.cooldown,f.inbox.isEmpty {
            f.waitUntil=ProcessInfo.processInfo.systemUptime+cooldown
            f.owner=data.owner
            if b.ally?.lease != data.lease {b.ally=nil}
            if b.ally==nil,let owner=data.owner,let lease=data.lease,b.screen != .select,!saves.isPractice(p.job) {
                recruit(owner,resume:lease)
            }
        }
    }
    // Total earned and amount applied to this hero are monotonic. Save the
    // watermark and XP together, so a crash or repeated poll cannot double-pay.
    func creditParty(_ totals:[Int]) {
        guard totals.count==4,b.screen != .select,duel==nil else {return}
        for job in 0..<4 where totals[job]>0 && !saves.isPractice(job) {
            let current=job==p.job
            guard var model=current ? p:saves.realHero(job) else {continue}
            let paid=model.partyPaid ?? 0
            guard paid>=0,totals[job]>paid,totals[job]<=9_007_199_254_740_991 else {continue}
            let amount=totals[job]-paid,prior=model.classIndex
            model.partyPaid=totals[job]
            let up=model.gain(amount)
            if current {
                b.p=model
                if up && b.screen != .defeat {b.applyLevelUp(from:prior,base:true,job:false)}
                b.toast("Party  •  +\(amount.formatted()) EXP")
            }
            saves.write(model,selectHero:false)
        }
    }
    func openFriends(party:Bool=false) {
        let f=friends
        f.partyMode=party
        f.detail=nil;f.page=0;f.tab=(!party && f.pending && !f.unread) ? 1:0;f.notice=""
        fetchFriends(opening:true)
    }
    private func fetchFriends(opening:Bool=false) {
        let f=friends
        guard let api=f.api,!f.busy else {return}
        f.epoch+=1;f.busy=true;f.refreshIn=5
        api(["op":"state"]){[weak self] reply in
            f.busy=false
            guard let self,reply.error==nil else {f.notice="โหลดข้อมูลไม่สำเร็จ";return}
            self.syncFriends(reply)
            if opening && !f.partyMode {f.tab=f.pending && !f.unread ? 1:0}
        }
    }
    private func recruit(_ id:String,resume:String?=nil) {
        let f=friends
        guard let api=f.api,!f.busy,f.remaining==0,b.ally==nil,f.inbox.isEmpty,
              !saves.isPractice(p.job) else {return}
        f.epoch+=1;f.busy=true
        var packet:[String:Any]=["op":"borrow","peer":id]
        if let resume {packet["resume"]=resume}
        api(packet){ [weak self] data in
            f.busy=false
            guard let self else {return}
            guard let hero=data.hero,let model=data.build?.model(hero),let lease=data.lease,let seq=data.seq,
                  let life=data.life,life>0,life<=1,data.owner==id else {
                f.notice=data.error=="cooldown" ? "ยังยืมเพื่อนไม่ได้":"ยืมเพื่อนไม่สำเร็จ"
                f.detail=nil;f.refreshIn=resume != nil ? 5:1;return
            }
            f.owner=id;f.lastSequence=seq;f.detail=nil
            guard self.b.screen != .select,!self.saves.isPractice(self.p.job) else {return}
            if resume==nil && self.b.screen == .friends {self.act(.resume)}
            self.b.ally=Companion(model,lease:lease,owner:id,life:life)
            self.b.toast(hero.name+"  •  เข้า Party แล้ว")
        }
    }
    func friendAction(_ action:FriendAction) {
        let f=friends
        guard b.screen == .friends,!f.busy,let api=f.api else {return}
        f.notice=""
        f.epoch+=1
        switch action {
        case .refresh:fetchFriends()
        case .tab(let tab):f.tab=tab;f.page=0
        case .page(let page):f.page=max(0,page)
        case .borrow(let id):recruit(id)
        case .chat(let id):
            guard let row=f.visible.first(where:{$0.id==id && $0.state=="friend"}) else {return}
            clear()
            f.conversation?(row,{[weak f] packet,done in
                api(packet){reply in
                    if let f,packet["op"] as? String=="read",reply.ok==true {
                        // Ignore an older badge response that was in flight during acknowledgement.
                        f.epoch+=1;f.refreshIn=0
                        if reply.cleared==true {
                            if let i=f.rows.firstIndex(where:{$0.id==id}) {f.rows[i].unread=false}
                            if let i=f.results.firstIndex(where:{$0.id==id}) {f.results[i].unread=false}
                            f.unread=f.rows.contains{$0.unread==true}
                        }
                    }
                    done(reply)
                }
            })
        case .search:
            f.prompt?(f.query){value in
                let name=value.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !name.isEmpty else {return}
                f.query=name;f.busy=true;f.page=0;f.tab=2
                api(["op":"search","name":name]){reply in
                    if reply.rows != nil {f.receivedPresence()}
                    f.busy=false;f.results=reply.rows?.filter{$0.valid} ?? []
                    if reply.error != nil {f.notice="ค้นหาไม่สำเร็จ"}
                }
            }
        case .view(let id):
            f.busy=true
            api(["op":"profile","peer":id]){ [weak self] data in
                f.busy=false
                guard self?.b.screen == .friends,let hero=data.hero,hero.valid else {f.notice="โหลดข้อมูลไม่สำเร็จ";return}
                f.peer=id;f.detail=hero
            }
        case .request(let id),.respond(let id,_):
            let op:String
            if case let .respond(_,accept)=action {op=accept ? "accept":"reject"} else {op="request"}
            f.busy=true
            api(["op":op,"peer":id]){ [weak self] reply in
                f.busy=false
                if reply.ok==true {
                    f.results.removeAll{$0.id==id};f.page=0;f.tab=op=="accept" ? 0:1
                } else {f.notice="รายการเปลี่ยนแล้ว ลองใหม่อีกครั้ง"}
                self?.fetchFriends()
            }
        }
        clear()
    }
    private func borrowButton(_ id:String,_ x:Double,_ y:Double,_ width:Double,_ height:Double) {
        let f=friends,th=language == .th
        let reason:String?
        if f.remaining>0 {reason=f.timer}
        else if f.owner != nil || b.ally != nil {reason=th ? "มี Party แล้ว":"In party"}
        else if saves.isPractice(p.job) {reason=th ? "โหมดทดลอง":"Practice"}
        else if f.busy || !f.inbox.isEmpty {reason="…"}
        else {reason=nil}
        pill(.friend(.borrow(id)),reason ?? (th ? "ยืมเข้า Party":"Borrow hero"),x,y,width,true,reason==nil,height)
    }
    func friendsMenu() {
        let f=friends,th=language == .th,party=f.partyMode && f.tab==0
        if let hero=f.detail {
            rankDetail(hero,0)
            borrowButton(f.peer,mid+266,517,216,48)
            return
        }
        let state=f.remaining>0 ? "Party  •  "+f.timer:f.owner.flatMap{owner in f.rows.first{$0.id==owner}.map{"Party  •  "+$0.name}}
        frame(party ? "Party":(th ? "เพื่อน":"Friends"),state ?? (th ? "ยืมเพื่อนร่วมสู้  •  แบ่ง EXP ให้เพื่อน 30%":"Borrow a hero  •  Friend earns 30% EXP"))
        guard f.api != nil else {
            symbol("person.2.fill",mid,325,70,gold)
            label(th ? "เข้าสู่ระบบเพื่อเพิ่มเพื่อน":"Sign in to add friends",mid,243,24,pale);return
        }
        orb(.friend(.refresh),"arrow.clockwise",mid+342,517,48,blue,enabled:!f.busy)
        let counts=[f.rows.filter{$0.unread==true}.count,f.rows.filter{$0.state=="incoming"}.count,0]
        let tabs=th ? ["เพื่อน","คำขอ","ค้นหา"]:["Friends","Requests","Search"]
        for i in 0...2 {
            let x=mid+Double(i-1)*294
            let title=tabs[i]+(counts[i]>0 ? "  (\(counts[i]))":"")
            pill(.friend(i==2 ? .search:.tab(i)),title,x,436,279,i==f.tab,!f.busy,48)
            if counts[i]>0 {alertDot(x+120,451)}
        }
        let rows=f.visible,pages=max(1,(rows.count+4)/5)
        f.page=min(f.page,pages-1)
        if rows.isEmpty {
            symbol(f.tab==1 ? "envelope.open.fill":"person.2.fill",mid,298,53,blue)
            let empty=th ? ["กดค้นหาเพื่อเพิ่มเพื่อน","ยังไม่มีคำขอ","ไม่พบผู้เล่น"]:["Search for a friend","No requests","No players found"]
            label(f.busy ? "…":empty[f.tab],mid,218,22,pale)
        }
        for (i,row) in rows.dropFirst(f.page*5).prefix(5).enumerated() {
            let y=366-Double(i)*58,hue=Job.all[row.job].hue
            box(mid,y,872,54,14,0x304469,0x182648,f.owner==row.id ? gold:0x49628a)
            symbol(f.owner==row.id ? "person.2.fill":"person.fill",mid-400,y,28,hue)
            if row.state=="friend" {
                let online=f.online(row)
                let status=online ? (th ? "ออนไลน์":"Online"):(th ? "ออฟไลน์":"Offline")
                let color=online ? 0x7dffc1:0xb6c3d9
                label(row.name,mid-255,y+10,20,white,false,230)
                let width=Double(paint.fetch(.label(status,14,color,false)).width)/2
                box(mid-255-width/2,y-12,13,13,6,online ? 0x74ffb1:0xbac6d4,
                    online ? 0x00c978:0x7588a5,online ? 0xb3ffdc:0xc2ccdb)
                label(status,mid-246,y-12,14,color)
            } else {label(row.name,mid-255,y,21,white,false,245)}
            let incoming=row.state=="incoming"
            let alert=incoming || row.unread==true
            label("Lv. \(row.level)  •  "+(th ? Job.all[row.job].title:["Blade","Mage","Archer","Ninja"][row.job]),mid-22,alert ? y+10:y,16,hue,false,203)
            if alert {
                let title=incoming ? (th ? "คำขอใหม่":"New request"):(th ? "ข้อความใหม่":"New message")
                label(title,mid-22,y-11,16,0xffb4ae,true,168)
                alertDot(mid-374,y+11)
            }
            switch row.state {
            case "friend":
                button(.friend(.view(row.id)),mid-155,y,552,54)
                pill(.friend(.view(row.id)),th ? "ดูข้อมูล":"Profile",mid+179,y,153,false,!f.busy,40)
                if party {borrowButton(row.id,mid+349,y,146,40)}
                else {pill(.friend(.chat(row.id)),th ? "แชต":"Chat",mid+349,y,146,true,!f.busy,40)}
            case "incoming":
                pill(.friend(.respond(row.id,false)),th ? "ปฏิเสธ":"Reject",mid+179,y,153,false,!f.busy,40)
                pill(.friend(.respond(row.id,true)),th ? "ยอมรับ":"Accept",mid+349,y,146,true,!f.busy,40)
            case "new":pill(.friend(.request(row.id)),th ? "เพิ่มเพื่อน":"Add friend",mid+308,y,212,true,!f.busy,40)
            default:label(th ? "ส่งคำขอแล้ว":"Requested",mid+301,y,19,gold)
            }
        }
        orb(.friend(.page(f.page-1)),"chevron.left",mid-403,75,43,white,enabled:f.page>0)
        orb(.friend(.page(f.page+1)),"chevron.right",mid+403,75,43,white,enabled:f.page+1<pages)
        let hint=f.tab==2 ? "   •   "+f.query:""
        label(f.notice.isEmpty ? "\(f.page+1) / \(pages)"+hint:f.notice,mid,75,17,pale,false,674)
    }
}

#if os(iOS)
import SwiftUI
import UIKit

extension GameController {
    func bindFriends() {
        let social=level.game.friends
        social.prompt={ [weak self] value,done in
            guard let self,self.presentedViewController==nil else {return}
            let thai=self.level.game.language == .th
            let alert=UIAlertController(title:thai ? "ค้นหาเพื่อน":"Find friends",message:thai ? "กรอกชื่อหรือบางส่วนของชื่อในเกม":"Enter all or part of a player name",preferredStyle:.alert)
            alert.addTextField{field in
                field.text=value;field.placeholder=thai ? "ชื่อตัวละคร":"Character name"
                field.autocorrectionType = .no;field.returnKeyType = .search
            }
            alert.addAction(UIAlertAction(title:thai ? "ยกเลิก":"Cancel",style:.cancel))
            alert.addAction(UIAlertAction(title:thai ? "ค้นหา":"Search",style:.default){ [weak alert] _ in
                if let name=alert?.textFields?.first?.text {done(String(name.prefix(14)))}
            })
            self.present(alert,animated:true)
        }
        social.conversation={ [weak self] row,call in
            guard let self,self.presentedViewController==nil else {return}
            let view=PartyChat(friend:row,api:call,thai:self.level.game.language == .th)
            let chat=UIHostingController(rootView:view)
            chat.modalPresentationStyle = .overFullScreen
            chat.modalTransitionStyle = .crossDissolve
            chat.view.backgroundColor = .clear
            self.present(chat,animated:true)
        }
    }
}

private final class ChatState:ObservableObject {
    @Published var history=[DirectMessage]()
    @Published var draft=""
    @Published var notice=""
    @Published var sending=false
    @Published var live=false
    @Published var loaded=false
    @Published var run=UUID()
}
private struct PartyChat:View {
    let friend:FriendRow,api:SocialCall,thai:Bool
    @Environment(\.dismiss) var dismiss
    @StateObject private var chat=ChatState()
    @FocusState private var typing:Bool
    @Environment(\.scenePhase) var phase
    private var isTown:Bool {friend.state=="camp"}
    private var limit:Int {isTown ? 160:500}
    private let gold=Color(red:1,green:0.84,blue:0.54)
    private let sky=Color(red:0.56,green:0.88,blue:1)
    var body:some View {
        ZStack {
            Color.black.opacity(0.69).ignoresSafeArea()
            VStack(spacing:7) {
                HStack(spacing:10) {
                    Image(systemName:"bubble.left.and.bubble.right.fill").foregroundColor(sky)
                    Text(friend.name).font(.headline).foregroundColor(gold)
                    Text(isTown ? "\(friend.level) / 20":"Lv. \(friend.level)").foregroundColor(sky).font(.caption)
                    Spacer()
                    if !chat.notice.isEmpty {Text(chat.notice).font(.caption).foregroundColor(.pink)}
                    SwiftUI.Button{chat.live=false;chat.run=UUID();dismiss()} label:{
                        Image(systemName:"xmark.circle.fill").font(.title2).frame(width:44,height:40)
                    }.accessibilityLabel(thai ? "ปิด":"Close")
                }
                Divider().overlay(sky.opacity(0.45))
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing:7) {
                            if !chat.loaded {ProgressView().tint(gold)}
                            else if chat.history.isEmpty {
                                Text(thai ? (isTown ? "ทักทายคนในแคมป์":"เริ่มบทสนทนากับเพื่อน"):"Start a conversation").foregroundColor(sky).padding()
                            }
                            ForEach(chat.history) { msg in
                                HStack(alignment:.bottom,spacing:6) {
                                    if msg.mine {Spacer(minLength:52)}
                                    Text(verbatim:(msg.name.map{"\($0)  •  "} ?? "")+msg.text).font(.callout).padding(.horizontal,12).padding(.vertical,7)
                                        .foregroundColor(msg.mine ? Color.black:.white)
                                        .background(msg.mine ? sky:Color.white.opacity(0.14),in:RoundedRectangle(cornerRadius:14))
                                    Text(Date(timeIntervalSince1970:Double(msg.time)/1000),style:.time).font(.caption2).foregroundColor(.white.opacity(0.7))
                                    if !msg.mine {Spacer(minLength:52)}
                                }.id(msg.id)
                            }
                        }.padding(.vertical,4)
                    }.onChange(of:chat.history.last?.id){id in if let id {reader.scrollTo(id,anchor:.bottom)}}
                }
                HStack {
                    TextField(thai ? "พิมพ์ข้อความ…":"Message…",text:$chat.draft).focused($typing)
                        .padding(.horizontal,12).frame(minHeight:52)
                        .background(.black.opacity(0.26),in:RoundedRectangle(cornerRadius:14))
                        .disabled(chat.sending).submitLabel(.send).onSubmit{send()}
                    SwiftUI.Button(action:send) {
                        Image(systemName:"paperplane.fill").font(.title3).foregroundColor(.black)
                            .frame(width:56,height:42).background(gold,in:Capsule())
                    }.disabled(chat.sending || trimmed.isEmpty || trimmed.utf16.count>limit)
                        .accessibilityLabel(thai ? "ส่ง":"Send")
                }
            }
            .padding(.horizontal,17).padding(.vertical,8)
            .frame(maxWidth:720,maxHeight:460)
            .background(LinearGradient(colors:[Color(red:0.17,green:0.23,blue:0.40),Color(red:0.06,green:0.09,blue:0.21)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:24))
            .overlay(RoundedRectangle(cornerRadius:24).stroke(gold.opacity(0.75),lineWidth:1))
            .padding(.horizontal,18).padding(.vertical,6)
        }.foregroundColor(.white).preferredColorScheme(.dark)
        .onAppear{chat.live=true;begin()}
        .onDisappear{chat.live=false;chat.run=UUID()}
        .onChange(of:phase){value in if value == .active {begin()} else {chat.run=UUID()}}
    }
    private var trimmed:String {chat.draft.components(separatedBy:.newlines).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)}
    private func begin() {
        guard chat.live else {return}
        let key=UUID();chat.run=key
        read(key)
    }
    private func read(_ key:UUID) {
        guard chat.live,chat.run==key else {return}
        var body:[String:Any]=["op":"chat","peer":friend.id]
        if !isTown {body["receipts"]=true}
        if chat.loaded {body["after"]=chat.history.last?.id ?? ""}
        api(body){data in
            guard chat.live,chat.run==key else {return}
            if isTown && data.error=="expired" {chat.live=false;dismiss();return}
            if let messages=data.messages {
                chat.history=messages;chat.loaded=true
                if !isTown,let cursor=data.unreadID {
                    // Only acknowledge a delivered window of the visible conversation.
                    DispatchQueue.main.async {
                        guard chat.live,chat.run==key,phase == .active else {return}
                        api(["op":"read","peer":friend.id,"messageID":cursor]){_ in}
                    }
                }
            }
            let retry=data.error != nil
            chat.notice=retry ? (thai ? "กำลังเชื่อมต่ออีกครั้ง…":"Reconnecting…"):""
            DispatchQueue.main.asyncAfter(deadline:.now()+(retry ? 3:0.18)){read(key)}
        }
    }
    private func send() {
        guard !chat.sending,!trimmed.isEmpty else {return}
        guard trimmed.utf16.count<=limit else {chat.notice=thai ? "ข้อความยาวเกินไป":"Message too long";return}
        typing=false
        chat.sending=true
        api(["op":"send","peer":friend.id,"messageID":UUID().uuidString.lowercased(),"text":trimmed]){reply in
            chat.sending=false
            if reply.ok==true {chat.draft="";chat.notice=""}
            else {chat.notice=thai ? "ส่งไม่สำเร็จ ลองอีกครั้ง":"Could not send. Retry."}
        }
    }
}
#endif
