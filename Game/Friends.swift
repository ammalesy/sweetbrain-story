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
    var duoGems:[Int]?,duoSeconds:Double?,duoActive:Double?,duoReset:Double?,mana:Double?
    var duoLimit:Int?
    var cooldown:Double?,owner:String?,lease:String?,life:Double?,seq:Int?,build:PartyBuild?
    var messages:[DirectMessage]?
    var unread:Bool?,unreadID:String?,cleared:Bool?
    var campPass:CampPass?,mixed:Bool?,renewed:Bool?
    var people:[TownPerson]?,solo:Bool?,alone:Bool?,relation:String?,speech:TownSpeech?,remaining:Double?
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
    var confirmedBuild:Int?
    var mana:Double?
}
// A live server lease exists independently of the combat rig. A delayed
// or failed hero download must never leave an owner without a release key.
struct PartyMembership:Equatable {
    let owner,lease:String
}
final class Friends {
    static let maxLevelGap=25
    static func canBorrow(level:Int,friendLevel:Int)->Bool {
        abs(level-friendLevel)<=maxLevelGap
    }
    var api:SocialCall?
    var prompt:((String,@escaping (String)->Void)->Void)?
    var conversation:((FriendRow,@escaping SocialCall)->Void)?
    var rows=[FriendRow](),results=[FriendRow](),tab=0,page=0,pending=false
    var detail:RankedHero?,peer="",query="",notice=""
    var membership:PartyMembership?
    var unread=false,partyMode=false
    var hasAlerts:Bool {pending || unread}
    // A read can outlive its chat sheet. Keep its lifetime independent of
    // profile requests, Duo leases and the currently selected friend tab.
    private(set) var readRevision=0
    private var reading=[String:String]()
    func displayed(_ peer:String,_ data:SocialReply,after:String?) {
        guard data.error==nil,let messages=data.messages,!messages.isEmpty else {return}
        // Firebase can deliver the new text just before the inbox write.
        // The server only clears an exact match for this peer and message.
        let incoming=messages.last{!$0.mine}?.id
        let changed=after != nil && messages.last?.id != after
        let flagged=rows.contains{$0.id==peer && $0.unread==true}
        guard let cursor=data.unreadID ?? (flagged || changed ? incoming:nil),
              !cursor.isEmpty,reading[peer] != cursor,api != nil else {return}
        reading[peer]=cursor
        readRevision+=1
        if flagged {clearMessage(peer)}
        acknowledge(peer,cursor,retries:2)
    }
    private func clearMessage(_ peer:String) {
        if let i=rows.firstIndex(where:{$0.id==peer}) {rows[i].unread=false}
        if let i=results.firstIndex(where:{$0.id==peer}) {results[i].unread=false}
        unread=rows.contains{$0.unread==true}
    }
    private func acknowledge(_ peer:String,_ cursor:String,retries:Int) {
        guard reading[peer]==cursor,let api else {return}
        api(["op":"read","peer":peer,"messageID":cursor]){[weak self] reply in
            guard let self,self.reading[peer]==cursor else {return}
            if reply.ok != true,retries>0 {
                DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in
                    self?.acknowledge(peer,cursor,retries:retries-1)
                }
                return
            }
            self.reading[peer]=nil
            self.readRevision+=1
            if reply.cleared==true {self.clearMessage(peer)}
            // A different device may have read it, or a newer message arrived.
            self.refreshIn=0
        }
    }
    func syncInbox(_ data:SocialReply,revision:Int) {
        if let pending=data.pending {self.pending=pending}
        let fresh=revision==readRevision
        if let list=data.rows {
            receivedPresence()
            let previous=rows
            rows=list.filter{$0.valid}.map { row in
                var item=row
                if reading[row.id] != nil {item.unread=false}
                else if !fresh {item.unread=previous.first{$0.id==row.id}?.unread}
                return item
            }
            results=results.map{r in rows.first{$0.id==r.id} ?? r}
            unread=rows.contains{$0.unread==true}
        } else if fresh,reading.isEmpty,let unread=data.unread {self.unread=unread}
    }
    var epoch=0
    var busy=false,checking=false,sending=false
    var refreshIn=0.0,sendIn=0.0
    private var presenceUntil=0.0
    func receivedPresence() {presenceUntil=ProcessInfo.processInfo.systemUptime+20}
    func online(_ row:FriendRow)->Bool {
        row.state=="friend" && row.online==true && ProcessInfo.processInfo.systemUptime<presenceUntil
    }
    private let origin=ContinuousClock.now
    var elapsed:Double {
        let v=origin.duration(to:ContinuousClock.now).components
        return Double(v.seconds)+Double(v.attoseconds)/1e18
    }
    var borrower:Int?
    private var balance=0.0,anchor=0.0
    private(set) var dailyHours:Int?
    private(set) var expires:Double?,reset:Double?
    var waitUntil=0.0
    func beginCharacter(_ job:Int) {
        epoch+=1;borrower=job;membership=nil;refreshIn=0
        expires=nil;reset=nil;balance=0;waitUntil=0;detail=nil;dailyHours=nil
    }
    func acceptTime(_ data:SocialReply,at start:Double) {
        guard let left=data.duoSeconds,let midnight=data.duoReset,let active=data.duoActive,
              (0...7200).contains(left),(0...86400).contains(midnight),(0...left).contains(active) else {return}
        // Prefer the server quota even if only a few minutes are left.
        if let limit=data.duoLimit,[3600,7200].contains(limit),left<=Double(limit) {dailyHours=limit/3600}
        else {dailyHours=left>3600 ? 2:nil}
        anchor=start;balance=left;reset=start+midnight
        expires=active>0 ? start+active:nil
    }
    var available:Double {max(0,balance-(expires==nil ? 0:max(0,elapsed-anchor)))}
    static let disbandCost=600.0
    func stopTime(penalty:Double=0) {balance=max(0,available-penalty);expires=nil}
    var durationText:String {
        guard reset != nil else {return "–:––:––"}
        let n=Int(ceil(available))
        return String(format:"%d:%02d:%02d",n/3600,n/60%60,n%60)
    }
    var exhausted:Bool {reset != nil && available<=0}
    func expired()->Bool {
        let now=elapsed
        if let midnight=reset,now>=midnight {refreshIn=0;reset=nil}
        guard let end=expires,now>=end else {return false}
        stopTime();membership=nil;epoch+=1;refreshIn=0
        if let midnight=reset {waitUntil=max(waitUntil,midnight)}
        return true
    }
    var remaining:Int {max(0,Int(ceil(waitUntil-elapsed)))}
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
        inbox[index].life=life;inbox[index].mana=(ally.mp/ally.maxMP).clamped(0,1)
        if let foe {inbox[index].kills.append([foe.species,foe.mapID])}
        persist(store)
        if life==0 {
            membership=nil;stopTime();waitUntil=elapsed+1800;sendIn=0
        }
    }
}
extension Game {
    var activeParty:PartyMembership? {
        if let ally=b.ally,ally.hp>0 {return PartyMembership(owner:ally.owner,lease:ally.lease)}
        return friends.membership
    }
    var partyMemberName:String? {
        guard let party=activeParty else {return nil}
        if let ally=b.ally,ally.lease==party.lease {return ally.model.displayName}
        if let row=friends.rows.first(where:{$0.id==party.owner}) {return row.name}
        return language == .en ? "Companion":"เพื่อนร่วมทีม"
    }
    func disbandParty(_ party:PartyMembership) {
        let f=friends
        guard b.screen == .field || b.screen == .friends,activeParty==party,f.api != nil else {return}
        if f.expired() {b.ally=nil;return}
        // Queue after the last HP/kill report so offline disbands survive a
        // restart and a pending death report takes precedence over a release.
        f.restore(saves)
        f.epoch+=1;f.membership=nil;f.stopTime(penalty:Friends.disbandCost);b.ally=nil
        if f.exhausted,let reset=f.reset {f.waitUntil=reset}
        f.inbox.append(PartyReport(lease:party.lease,seq:f.lastSequence,life:1,kills:[],sealed:true,
                                   disband:true,confirmedBuild:Game.clientBuild))
        f.persist(saves);f.sendIn=0
        sendPartyReport()
        let message=language == .en ? "Duo disbanded":"ยุบ Duo แล้ว"
        if b.screen == .friends {f.detail=nil;f.notice=message;clear()}
        else {b.toast(message)}
    }
    func sendPartyReport() {
        let f=friends
        guard let api=f.api,!f.sending,!f.inbox.isEmpty else {return}
        f.sending=true;f.inbox[0].sealed=true;f.persist(saves)
        let report=f.inbox[0]
        let start=f.elapsed,job=f.borrower
        var packet:[String:Any]=report.disband==true ? ["op":"disband","lease":report.lease]:
            ["op":"report","lease":report.lease,"seq":report.seq,"life":report.life,"kills":report.kills]
        if let mana=report.mana {packet["mana"]=mana}
        // Preserve the version that displayed the warning, even after a relaunch.
        if report.disband==true,let build=report.confirmedBuild {packet["clientBuild"]=build}
        api(packet){ [weak self] reply in
            guard let self else {return}
            f.sending=false
            if reply.ok==true || reply.error=="lease" {
                if !f.inbox.isEmpty {f.inbox.removeFirst()}
                if reply.error=="lease" {
                    f.inbox.removeAll{$0.lease==report.lease}
                    if self.b.ally?.lease==report.lease {self.b.ally=nil}
                    if f.membership?.lease==report.lease {f.membership=nil;f.stopTime()}
                    f.refreshIn=0
                }
                f.persist(self.saves)
                f.sendIn=f.inbox.first?.life==0 || f.inbox.last?.disband==true ? 0:6
                if report.disband==true {
                    if job==f.borrower {
                        f.acceptTime(reply,at:start)
                        if let cooldown=reply.cooldown {f.waitUntil=start+cooldown}
                    }
                    f.epoch+=1;f.refreshIn=0
                }
                if report.life==0 {f.refreshIn=0}
            } else {f.sendIn=5}
        }
    }
    func updateFriends(_ dt:Double) {
        let f=friends
        guard let api=f.api else {return}
        f.restore(saves)
        if f.expired() {
            b.ally=nil
            b.toast(language == .th ? "หมดเวลา Duo แล้ว":"Duo time ended")
        }
        f.sendIn-=dt;f.refreshIn-=dt
        if !f.inbox.isEmpty && f.sendIn<=0 {sendPartyReport()}
        guard f.refreshIn<=0,!f.busy,!f.checking else {return}
        f.checking=true
        let epoch=f.epoch,start=f.elapsed,revision=f.readRevision
        // Keep the authenticated session visible during PvP and hero selection,
        // but never apply party rewards to a duel or a preview hero.
        let open=b.screen == .friends && f.detail==nil && duel==nil
        f.refreshIn=5
        api(["op":open ? "state":"badge","borrower":p.job]){ [weak self] reply in
            f.checking=false
            guard let self,!f.busy,f.epoch==epoch,reply.error==nil,
                  self.b.screen != .select,self.duel==nil else {return}
            self.syncFriends(reply,at:start,revision:revision)
        }
    }
    private func syncFriends(_ data:SocialReply,at start:Double,revision:Int) {
        let f=friends
        f.syncInbox(data,revision:revision)
        if let gems=data.duoGems {creditDuo(gems)}
        if let cooldown=data.cooldown,f.inbox.isEmpty {
            f.acceptTime(data,at:start)
            f.waitUntil=f.elapsed+cooldown
            guard cooldown<=0,let owner=data.owner,let lease=data.lease else {
                f.membership=nil;b.ally=nil;return
            }
            f.membership=PartyMembership(owner:owner,lease:lease)
            if b.ally?.lease != lease || b.ally?.owner != owner {b.ally=nil}
            if b.ally==nil,b.screen != .select,!saves.isPractice(p.job) {
                recruit(owner,resume:lease)
            }
        }
    }
    // Store the cumulative grant in the wallet itself. Replaying a poll,
    // changing jobs or restoring a save cannot pay a second time.
    func creditDuo(_ grants:[Int]) {
        guard grants.count==4,b.screen != .select,duel==nil else {return}
        for job in 0..<4 where grants[job]>0 && grants[job]<=WalkLedger.upperBound && grants[job]%2==0 && !saves.isPractice(job) {
            guard var hero=job==p.job ? p:saves.realHero(job) else {continue}
            let delta=grants[job]-(hero.walkBag.wallet.duo ?? 0)
            guard delta>0 else {continue}
            var bag=hero.walkBag
            bag.wallet.duo=grants[job];hero.eventItems=bag
            guard hero.valid else {continue}
            saves.write(hero,selectHero:false)
            if job==p.job {b.p=hero}
            if profiles.indices.contains(job) {profiles[job]=hero}
            receivedDiamonds(delta,job:job)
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
        let epoch=f.epoch,start=f.elapsed,revision=f.readRevision
        api(["op":"state","borrower":p.job]){[weak self] reply in
            f.busy=false
            guard epoch==f.epoch else {return}
            guard let self,reply.error==nil else {f.notice="โหลดข้อมูลไม่สำเร็จ";return}
            self.syncFriends(reply,at:start,revision:revision)
            if opening && !f.partyMode {f.tab=f.pending && !f.unread ? 1:0}
        }
    }
    private func recruit(_ id:String,resume:String?=nil) {
        let f=friends
        guard let api=f.api,!f.busy,f.remaining==0,!f.exhausted,b.ally==nil,f.inbox.isEmpty,
              !saves.isPractice(p.job) else {return}
        if let resume {
            guard f.membership==PartyMembership(owner:id,lease:resume) else {return}
        } else {
            guard f.membership==nil else {return}
            // The profile may be newer than the list. Resume is a separate
            // path so gaining a level never interrupts an existing Duo.
            let level=f.detail != nil && f.peer==id ? f.detail?.level:
                f.visible.first(where:{$0.id==id && $0.state=="friend"})?.level
            guard let level else {return}
            guard Friends.canBorrow(level:p.level,friendLevel:level) else {
                f.notice=duoLevelMessage
                return
            }
        }
        f.epoch+=1;f.busy=true
        let epoch=f.epoch,start=f.elapsed
        var packet:[String:Any]=["op":"borrow","peer":id,"borrower":p.job]
        if let resume {packet["resume"]=resume}
        api(packet){ [weak self] data in
            f.busy=false
            // A disband can finish before this resume request returns.
            guard let self,epoch==f.epoch else {return}
            guard data.error==nil,let lease=data.lease,resume==nil || resume==lease,
                  let life=data.life,life>0,life<=1,data.owner==id else {
                if data.error=="lease" {f.membership=nil;f.stopTime();f.refreshIn=0}
                else {f.refreshIn=resume != nil ? 5:1}
                if resume==nil {
                    switch data.error {
                    case "duoLevel":f.notice=self.duoLevelMessage;f.refreshIn=0
                    case "cooldown":f.notice="ยังยืมเพื่อนไม่ได้"
                    default:f.notice="ยืมเพื่อนไม่สำเร็จ"
                    }
                    f.detail=nil
                }
                return
            }
            f.acceptTime(data,at:start)
            f.membership=PartyMembership(owner:id,lease:lease)
            guard let hero=data.hero,let model=data.build?.model(hero),let seq=data.seq else {
                f.notice=self.language == .en ? "Could not load companion":"โหลดตัวละครเพื่อนไม่สำเร็จ"
                f.refreshIn=5;return
            }
            f.lastSequence=seq
            if resume==nil {f.detail=nil}
            guard self.b.screen != .select,!self.saves.isPractice(self.p.job) else {return}
            if resume==nil && self.b.screen == .friends {self.act(.resume)}
            self.b.ally=Companion(model,lease:lease,owner:id,life:life,mana:data.mana ?? 1)
            self.b.toast(hero.name+"  •  เข้า Duo แล้ว")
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
            f.conversation?(row,api)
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
            let epoch=f.epoch
            api(["op":"profile","peer":id]){ [weak self] data in
                f.busy=false
                guard epoch==f.epoch else {return}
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
    func disbandButton(_ x:Double,_ y:Double,_ width:Double,_ height:Double) {
        let compact=width<=46
        box(x,y,compact ? 39:58,height,12,0xb74359,0x642139,0xff9ca9)
        symbol("person.fill.xmark",x,y,compact ? 26:32,0xffeced)
        button(.disbandParty,x,y,compact ? 44:64,max(46,height))
    }
    func disbandPanel() {
        buttons.removeAll(keepingCapacity:true)
        cover(0x060920,0.81)
        box(mid,296,596,364,27,0x100f27,0x080c22)
        box(mid,300,596,364,27,0x344e7a,0x111b37,0xffd580)
        box(mid,430,57,51,15,0xab4659,0x67223b,0xff9ca9)
        symbol("person.fill.xmark",mid,430,34,0xffeeeb)
        label(tr("duo.end",partyMemberName ?? "Duo"),mid,373,26,white,true,540)
        box(mid,309,510,58,16,0x39253f,0x281b36,0xa96372)
        symbol("clock.fill",mid-200,309,27,0xffae88)
        label(tr("duo.penalty",Int(Friends.disbandCost/60)),mid+20,309,21,0xffce96,true,398)
        label(tr("duo.limit"),mid,251,17,pale,false,536)
        pill(.cancelDisband,tr("walk.cancel"),mid-129,182,239,false,true,55)
        pill(.confirmDisband,tr("quest.ok"),mid+129,182,239,true,true,55)
    }
    private var duoLevelMessage:String {
        language == .th ? "เลเวลต้องห่างกันไม่เกิน \(Friends.maxLevelGap) เลเวล":
            "Base levels must be within \(Friends.maxLevelGap) levels of each other"
    }
    private func borrowButton(_ id:String,level:Int,_ x:Double,_ y:Double,_ width:Double,_ height:Double) {
        let f=friends,th=language == .th
        if activeParty?.owner==id {
            disbandButton(x,y,width,height)
            return
        }
        let reason:String?
        if f.exhausted {reason=th ? "หมดเวลาวันนี้":"Daily limit"}
        else if f.remaining>0 {reason=f.timer}
        else if f.inbox.last?.disband==true {reason=th ? "กำลังยุบ…":"Disbanding…"}
        else if activeParty != nil {reason=th ? "Duo เต็ม":"Duo full"}
        else if saves.isPractice(p.job) {reason=th ? "โหมดทดลอง":"Practice"}
        else if !Friends.canBorrow(level:p.level,friendLevel:level) {
            reason=th ? "ห่างเกิน \(Friends.maxLevelGap) Lv.":"Gap > \(Friends.maxLevelGap) Lv."
        }
        else if f.busy || !f.inbox.isEmpty {reason="…"}
        else {reason=nil}
        pill(.friend(.borrow(id)),reason ?? (th ? "ยืมเข้า Duo":"Borrow hero"),x,y,width,true,reason==nil,height)
    }
    func friendsMenu() {
        let f=friends,th=language == .th,party=f.partyMode && f.tab==0
        if let hero=f.detail {
            rankDetail(hero,0)
            borrowButton(f.peer,level:hero.level,mid+266,517,216,48)
            return
        }
        let rows=f.visible,pages=max(1,(rows.count+4)/5)
        f.page=min(f.page,pages-1)
        let visible=rows.dropFirst(f.page*5).prefix(5)
        let heading=party ? "Duo":(th ? "เพื่อน":"Friends")
        if let name=partyMemberName {
            // Keep the action reachable even if the borrowed player is on
            // another page, absent from the list, or their rig is still loading.
            let onPage=party && visible.contains{$0.id==activeParty?.owner}
            frame(heading,"")
            let center=mid+(onPage ? 43:-52)
            label(p.displayName+"  +  "+name,center,530,20,0x93fff3,true,onPage ? 465:344)
            label((th ? "เวลาที่เหลือวันนี้  ":"Time left today  ")+f.durationText,center,504,16,gold,true,328)
            if !onPage {disbandButton(mid+218,517,150,44)}
        } else {
            frame(heading,"")
            let hours=f.dailyHours ?? (b.warpAllowed() ? 2:1)
            let caption=f.exhausted ? (th ? "ยืมได้อีกครั้งตอนเที่ยงคืน":"Resets at midnight ICT"):
                f.remaining>0 ? (th ? "รอ  ":"Cooldown  ")+f.timer:(th ? "ยืมได้วันละ \(hours) ชั่วโมง":hours==1 ? "1 hour per day":"\(hours) hours per day")
            label(caption,mid+39,530,19,white,true,454)
            label((th ? "เวลาที่เหลือวันนี้  ":"Time left today  ")+f.durationText,mid+39,504,16,gold,true,454)
        }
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
        if rows.isEmpty {
            symbol(f.tab==1 ? "envelope.open.fill":"person.2.fill",mid,298,53,blue)
            let empty=th ? ["กดค้นหาเพื่อเพิ่มเพื่อน","ยังไม่มีคำขอ","ไม่พบผู้เล่น"]:["Search for a friend","No requests","No players found"]
            label(f.busy ? "…":empty[f.tab],mid,218,22,pale)
        }
        for (i,row) in visible.enumerated() {
            let y=366-Double(i)*58,hue=Job.all[row.job].hue
            box(mid,y,872,54,14,0x304469,0x182648,activeParty?.owner==row.id ? gold:0x49628a)
            symbol(activeParty?.owner==row.id ? "person.2.fill":"person.fill",mid-400,y,28,hue)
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
                if party {borrowButton(row.id,level:row.level,mid+349,y,146,40)}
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
        let hint=f.tab==2 ? "   •   "+f.query:(party && activeParty==nil ? "   •   "+duoLevelMessage:"")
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
                if let name=alert?.textFields?.first?.text {done(String(name.prefix(NameEntry.legacyLimit)))}
            })
            self.present(alert,animated:true)
        }
        social.conversation={ [weak self,weak social] row,call in
            guard let self,self.presentedViewController==nil else {return}
            let view=PartyChat(friend:row,api:call,thai:self.level.game.language == .th,
                foreground:{ [weak self] in self?.view.window?.windowScene?.activationState == .foregroundActive },
                displayed:{ [weak social] data,after in social?.displayed(row.id,data,after:after) })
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
    let foreground:()->Bool,displayed:(SocialReply,String?)->Void
    @Environment(\.dismiss) var dismiss
    @StateObject private var chat=ChatState()
    @FocusState private var typing:Bool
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
                    if !isTown {Text("Lv. \(friend.level)").foregroundColor(sky).font(.caption)}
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
                                        .fixedSize(horizontal:false,vertical:true)
                                        .background(msg.mine ? sky:Color.white.opacity(0.14),in:RoundedRectangle(cornerRadius:14))
                                        .frame(maxWidth:440,alignment:msg.mine ? .trailing:.leading)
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
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.willResignActiveNotification)){_ in chat.run=UUID()}
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)){_ in begin()}
    }
    private var trimmed:String {chat.draft.components(separatedBy:.newlines).joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)}
    private func begin() {
        guard chat.live else {return}
        let key=UUID();chat.run=key
        read(key)
    }
    private func read(_ key:UUID) {
        guard chat.live,chat.run==key,foreground() else {return}
        var body:[String:Any]=["op":"chat","peer":friend.id]
        if !isTown {body["receipts"]=true}
        if chat.loaded {body["after"]=chat.history.last?.id ?? ""}
        api(body){data in
            guard chat.live,chat.run==key,foreground() else {return}
            if isTown && data.error=="expired" {chat.live=false;dismiss();return}
            if let messages=data.messages {
                let after=chat.loaded ? chat.history.last?.id ?? "":nil
                chat.history=messages;chat.loaded=true
                if !isTown {displayed(data,after)}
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
