import Foundation

enum TownAction:Equatable {
    case view(String),browse(Int),invite,duel,chat,tray(Int),react(Int,Int)
}
struct TownSpeech:Decodable {
    var text:String?,emoji:Int?,motion:Int?
}
struct TownPose:Decodable,Equatable {
    let x,y,face:Int
    let air:Bool
    var session:String?,ready:Bool?
}
struct TownPerson:Decodable {
    let id,presence:String
    let pose:TownPose
    var seat:Int?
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
        seat=try data.decodeIfPresent(Int.self,forKey:.seat)
        mine=try data.decodeIfPresent(Bool.self,forKey:.mine)
        hero=try? data.decode(RankedHero.self,forKey:.hero)
        speech=try? data.decode(TownSpeech.self,forKey:.speech)
        remaining=try data.decode(Double.self,forKey:.remaining)
    }
    private enum CodingKeys:String,CodingKey {case id,presence,pose,seat,mine,hero,speech,remaining}
}
final class Visitor {
    let id,presence:String,hero:RankedHero
    var seat:Int?,session:String?
    var model:Profile
    private(set) var pose:TownPose
    var x,y:Double
    var gait=Gait(),air=0.0,age=0.0
    var speech:TownSpeech?,remaining=0.0
    // Play a short timeline on the scene clock. Server timestamps determine
    // spacing, never a device wall clock or the gap between render frames.
    private struct Sample {
        let end,x:Double
        let face:Int
    }
    private var path=[Sample]()
    private var lastStamp:Double?,lastAction:Double?
    private var lastArrival=0.0,interval=0.15
    private(set) var facing:Int
    // Horizontal snapshots are buffered, but jump velocity must start on
    // receipt. Never stretch a takeoff or landing to a walking interval.
    private var airborne=false,verticalSpeed=0.0,correction=0.0
    private func heightSample(_ next:TownPose,_ gap:Double,_ warp:Bool) {
        let height=Double(next.y),dy=height-Double(pose.y)
        let rise=PlatformMotion.riseGravity,fall=PlatformMotion.fallGravity
        if warp || !next.air {
            y=height;verticalSpeed=0;correction=0;airborne=next.air
            return
        }
        let dt=gap.clamped(0.055,0.38)
        // Infer a second impulse from the change in velocity. This also
        // works with old clients, which send only height and airborne state.
        let gravity=dy>0 ? rise:fall
        let speed=dy/dt-gravity*dt*0.5
        if !pose.air || gap>0.45 {
            let impulse=PlatformMotion.impulse
            verticalSpeed=dy>0 ? sqrt(max(0,impulse*impulse-2*rise*dy)) : -sqrt(2*fall*abs(dy))
            if dy==0 {verticalSpeed = -115}
            y=height;correction=0
        } else {
            let jumped=speed>verticalSpeed+320 && (dy>0 || verticalSpeed < -380)
            verticalSpeed=(jumped ? max(speed,PlatformMotion.impulse-rise*dt):speed).clamped(-2600,PlatformMotion.impulse)
            correction=height-y
            if abs(correction)>100 {y=height;correction=0}
        }
        airborne=true
    }
    private func advanceHeight(_ dt:Double) {
        guard airborne,age-lastArrival<=0.23 else {return}
        var left=dt
        while left>0.000001 {
            let step=min(left,1.0/120)
            PlatformMotion.verticalStep(step,y:&y,vy:&verticalSpeed)
            let adjust=correction*(1-exp(-step/0.042))
            y=(y+adjust).clamped(0,Stage.ceiling)
            correction-=adjust;left-=step
        }
    }
    struct Show {
        let skill:Skill,style:AttackStyle,dir:Double
        let start,duration:Double
        let invocation:Invocation?
        let effects:[Effect]
        var double:Bool {skill.job==3 && skill.id==1}
        var strike:Bool {!skill.buff && !Skill.card(skill.id)}
    }
    private(set) var shows=[Show]()
    init(_ row:TownPerson,_ profile:RankedHero) {
        id=row.id;presence=row.presence;hero=profile;model=profile.model;pose=row.pose
        x=Double(pose.x);y=Double(pose.y);facing=pose.face;airborne=pose.air
    }
    func receive(_ next:TownPose,stamp:Double?=nil,action:Int?=nil,at:Double?=nil,width:Double=1230) {
        if let stamp,let lastStamp,stamp<=lastStamp {return}
        if stamp==nil && next==pose {return}
        let elapsed=age-lastArrival
        let delta:Double
        if let stamp,let lastStamp {delta=(stamp-lastStamp)/1000}
        else {delta=elapsed}
        lastStamp=stamp;lastArrival=age
        let fx=Double(next.x),fy=Double(next.y)
        let fresh=at.map{$0 > (lastAction ?? -.infinity)} ?? false
        if fresh {lastAction=at}
        let warp=abs(fx-x)>680 || abs(fy-y)>470 || (fresh && action==Skill.teleport)
        heightSample(next,delta,warp)
        pose=next
        if warp {
            x=fx;facing=next.face
            gait=Gait()
        }
        if delta>0.06 && delta<0.4 {interval+=(delta-interval)*0.22}
        // Ease drift back toward a one-packet buffer. Rebase after idle or
        // a stalled connection instead of replaying the entire silent gap.
        let buffer=(interval+0.055).clamped(0.16,0.31)
        let still=fx==x && path.count<=1
        let end:Double
        if warp || still {
            path.removeAll()
            end=age
        }
        else if let last=path.last,last.end>age,elapsed<0.5,delta<0.5,path.count<8 {
            let predicted=last.end+delta
            end=max(last.end+0.04, predicted+(age+buffer-predicted).clamped(-0.012,0.012))
        } else {
            path=[Sample(end:age,x:x,face:facing)]
            end=age+buffer
        }
        path.append(Sample(end:end,x:fx,face:next.face))
        guard fresh,let action,CampAction.valid(action) else {return}
        let skill=Skill(job:model.job,id:action%16,rank:1)
        let alternate=action>=16
        let thrust=(skill.id==0 && alternate) || (skill.id==1 && model.job==1)
        let style:AttackStyle=model.job==3 && alternate ? .farCut:(thrust ? AttackStyle.thrust:.slash).forJob(model.job)
        let duration=skill.id==0 ? min(0.40,model.hero.delay-0.01):(model.job==3 && skill.id==1 ? 0.36:0.34)
        if shows.count>=4 {shows.removeFirst()}
        let dir=Double(next.face),feet=Joint(fx,fy)
        let origin=feet+Joint(0,54)
        var cast:Invocation?,effects=[Effect]()
        if skill.id==6 || skill.id==9 {
            // Reconstruct the caster's viewport once, using the receiving
            // screen width. Scrolling later must not move the spell.
            let left=FieldCamera.left(at:fx,viewWidth:width,worldWidth:CityCamp.width)
            let bottom=(fy-71).clamped(0,Stage.ceiling-150)-145
            let field=MasterField(origin:feet+Joint(0,60),dir:dir,left:left,bottom:bottom,width:width)
            let target=skill.id==6 ? Joint(field.edge,field.origin.y):field.supremeFocus(skill)
            cast=Invocation(skill:skill,origin:field.origin,target:target,dir:dir,field:field)
        } else if skill.spell != nil {
            cast=Invocation(skill:skill,origin:origin,target:origin,dir:dir)
        } else {
            effects=castEffects(skill,style,feet,dir,duration)
        }
        shows.append(Show(skill:skill,style:style,dir:dir,start:end,duration:duration,
                          invocation:cast,effects:effects))
    }
    // Build cosmetic events once at cast time. Use the same target as an
    // untargeted cast in Battle and never call Battle.cast for another player.
    private func castEffects(_ skill:Skill,_ style:AttackStyle,_ feet:Joint,_ dir:Double,_ duration:Double)->[Effect] {
        var result=[Effect]()
        let center=feet+Joint(0,50),target=center+Joint(dir*min(model.hero.reach,275),0)
        let color=model.hero.hue,contact=duration*AttackStyle.contact
        func emit(_ kind:VFX,_ at:Joint,_ tint:Int,_ size:Double,_ life:Double,
                  _ delay:Double=0,_ angle:Double=0,_ velocity:Joint = .zero) {
            result.append(Effect(kind:kind,x:at.x,y:at.y,color:tint,size:size,life:life,age: -delay,
                                 vx:velocity.x,vy:velocity.y,angle:angle))
        }
        if skill.id==Skill.teleport {emit(.portal,feet+Joint(0,51),skill.color,162,0.44,0,dir)}
        else if skill.id==Skill.seeker {
            emit(.seal,feet+Joint(0,54),skill.color,145,0.4)
            emit(.scan,feet+Joint(0,54),skill.color,0,0.48,0,dir)
        } else if skill.buff {emit(.smoke,center,0x928eff,169,0.38)}
        else {
            let id=skill.id==0 ? -1:skill.job*3+skill.id-1
            if skill.id != 0 {emit(.seal,center,color,182,0.51)}
            switch id {
            case 0:emit(.wave,center+Joint(dir*64,0),color,169,0.22,contact,dir,Joint(dir*232,0))
            case 1:emit(.columns,target,0xffd045,260,0.52)
            case 4:emit(.whirl,target,color,338,0.95)
            case 9:
                for n in 0...1 {
                    emit(.wave,target,n==0 ? 0x958bff:0xff568c,140,0.19,
                         duration*(AttackStyle.contact+Double(n))*0.5,n==0 ? 1:-1)
                }
            default:
                if skill.job==1 || skill.job==2 {
                    let launch=HeroMotion(attack:AttackStyle.contact,style:style)
                    let shot=ShotArt(model,launch,feet,dir,id,target)
                    for n in 0..<shot.count {
                        var fx=shot.projectile(n)
                        fx.age-=contact;result.append(fx)
                    }
                    if id==7 {emit(.root,target,color,389,0.6,contact+shot.flight)}
                    if id==3 {
                        emit(.burst,target,0x88dfff,295,0.36,contact+shot.flight)
                        for n in 0..<6 {
                            let ray=Joint(285,0).rotated(Double(n)*Double.pi/3)
                            emit(.star,target,0xfdb5ff,55,0.36,contact+shot.flight,ray.angle,ray)
                        }
                    }
                }
            }
        }
        return result
    }
    func advance(_ dt:Double) {
        age+=dt;remaining-=dt
        if remaining<=0 {speech=nil}
        if !shows.isEmpty {shows.removeAll{age-$0.start>1.5}}
        while path.count>1 && path[1].end<=age {path.removeFirst()}
        advanceHeight(dt)
        let old=x
        if let first=path.first {
            let next=path.count>1 ? path[1]:first
            let t=path.count>1 ? ((age-first.end)/(next.end-first.end)).clamped(0,1):1
            let tx=first.x+(next.x-first.x)*t
            // Absorb position quantization and short network bursts without
            // predicting past a stop or through a platform.
            let weight=1-exp(-dt/0.038)
            x=abs(tx-x)<0.15 ? tx:x+(tx-x)*weight
            facing=next.face
        }
        gait.advanceHero(airborne ? 0:(x-old)*Double(facing),dt)
        air=(air+(airborne ? 1.0:-1.0)*dt*12).clamped(0,1)
    }
    var motion:HeroMotion {
        var motion=HeroMotion(gait:gait,airborne:air,idleTime:model.reduced ? 0:age,emotion:speech?.motion)
        guard let show=shows.last(where:{$0.strike && $0.start<=age && age-$0.start<$0.duration}) else {return motion}
        let phase=(age-show.start)/show.duration
        motion.style=show.style
        motion.attack=phase
        motion.heavy=show.skill.id==1 && (model.job==0 || model.job==3)
        if show.double {
            motion.doubleCutProgress=phase
            motion.attack=phase<0.5 ? phase*2:phase*2-1
            if phase>=0.5 {motion.style=show.style.otherHand}
        }
        return motion
    }
}
final class SocialCamp {
    let bridge=CampBridge()
    init(){bridge.room=self}
    weak var city:CityCamp?
    let visit=UUID().uuidString.lowercased()
    var viewWidth=1230.0
    var zone=0,joined=false,solo=false,waiting=false
    var next=0.0,lastSeen=0.0,elapsed=0.0
    var request=0,failures=0
    // A quiet member still owns a seat and can chat. "solo" is reserved
    // for overflow, where there is no seat and no online room at all.
    var checkingPresence=true
    func quiet() {
        bridge.stop()
        checkingPresence=true;guests=[];selected=nil;lastX = -1;lastY = -1
    }
    var superseded=false
    var issue:String?
    var lastX = -1,lastY = -1
    var guests=[Visitor]()
    var speech:TownSpeech?,remaining=0.0
    var tray:Int?,selected:Visitor?,relation="",busy=false
    var online:Bool {joined && !solo}
    // The strip belongs to one camp visit. Keep the last line after its
    // ten-second speech bubble expires, even if the speaker leaves.
    private(set) var latest:DirectMessage?
    private var sentText:String?
    private var previewCache:(text:String,width:Double,line:String)?
    private var previewWaiting=false,previewLoaded=false
    private var previewDelay=0.0
    private var chatReads=0
    func previewLine(_ text:String,width:Double)->String {
        if let cached=previewCache,cached.width==width,cached.text==text {return cached.line}
        let line=Paint.chatPreview(text,width:width)
        previewCache=(text,width,line)
        return line
    }
    func previewText(_ player:String)->String? {
        if let sentText {return player+"  ·  "+sentText}
        guard let latest else {return nil}
        let sender=latest.name ?? (latest.mine ? player:"")
        return (sender.isEmpty ? "":sender+"  ·  ")+latest.text
    }
    private func receive(_ result:SocialReply) {
        guard result.error==nil,let messages=result.messages else {return}
        previewLoaded=true
        guard let last=messages.last else {return}
        if let current=latest {
            guard last.time>current.time || (last.time==current.time && last.id>current.id) else {return}
        }
        latest=last;sentText=nil
        if bridge.connected && !last.mine {next=min(next,0.1)}
    }
    func beginRead() {chatReads+=1}
    func finishRead(_ result:SocialReply) {
        chatReads-=1
        receive(result)
        previewDelay=1
    }
    func updatePreview(_ dt:Double,_ api:SocialCall) {
        previewDelay-=dt
        guard online,(!checkingPresence || !previewLoaded),chatReads==0,!previewWaiting,previewDelay<=0 else {return}
        var query=packet("campChat")
        if previewLoaded {query["after"]=latest?.id ?? ""}
        previewWaiting=true
        // A single long poll uses the same authenticated room as the sheet.
        // Throttle busy rooms so previews leave room for sends and reactions.
        api(query){[weak self] result in
            guard let self else {return}
            self.previewWaiting=false
            self.previewDelay=result.error==nil ? 5:15
            guard self.online else {return}
            self.receive(result)
        }
    }
    func packet(_ op:String)->[String:Any] {["op":op,"zone":zone,"visit":visit]}
    func apply(_ rows:[TownPerson]) {
        guests=rows.prefix(20).compactMap{row in
            guard row.mine != true,!bridge.hidden(row),UUID(uuidString:row.id) != nil,UUID(uuidString:row.presence) != nil else {return nil}
            let item:Visitor
            if let prior=guests.first(where:{$0.id==row.id && $0.presence==row.presence}) {item=prior}
            else if let hero=row.hero,hero.valid {item=Visitor(row,hero)}
            else {return nil}
            item.seat=row.seat;item.session=row.pose.session
            item.remaining=min(10,row.remaining)
            item.speech=row.remaining>0 ? row.speech:nil
            if row.pose.ready != true || !bridge.overlay(item) {item.receive(row.pose)}
            return item
        }
    }
    private var wrapped=[String:[String]]()
    func lines(_ text:String)->[String] {
        if let lines=wrapped[text] {return lines}
        if wrapped.count>=40 {wrapped.removeAll(keepingCapacity:true)}
        let lines=Paint.chatLines(text)
        wrapped[text]=lines
        return lines
    }
    func announce(_ reply:SocialReply) {
        guard reply.ok==true else {return}
        speech=reply.speech;remaining=reply.remaining ?? 0
        if let text=reply.speech?.text {
            if latest?.mine != true || latest?.text != text {sentText=text}
            previewDelay=0
        }
    }
}

extension Game {
    func leaveTown() {
        let room=town
        guard room.joined || room.waiting || room.city != nil || room.solo else {return}
        var departure=room.packet("campLeave")
        departure["proof"]=room.bridge.proof
        room.bridge.stop()
        town=SocialCamp()
        if b.screen == .visitor {b.screen = .field;clear()}
        if room.joined || room.waiting {friends.api?(departure){_ in}}
    }
    func updateTown(_ dt:Double) {
        let action=b.campAction;b.campAction=nil
        guard let city=b.camp,duel==nil,b.screen != .select,
              let api=friends.api else {leaveTown();return}
        if town.city !== city {
            leaveTown()
            town.city=city;town.zone=city.zone
            saves.write(p)
        }
        let room=town
        guard !room.solo,!room.superseded else {return}
        // Firebase can remove the last guest before the next API refresh.
        if b.screen == .visitor && room.selected == nil {act(.resume)}
        room.viewWidth=w
        if b.screen != .field {room.tray=nil}
        for guest in room.guests {guest.advance(dt)}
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
            room.quiet();room.joined=false;room.tray=nil
            if b.screen == .visitor {act(.resume)}
        }
        if b.screen == .field {room.updatePreview(dt,api)}
        let x=Int(b.x.clamped(0,CityCamp.width)),y=Int(b.y.clamped(0,1500))
        let moving=x != room.lastX || y != room.lastY
        let pose=TownPose(x:x,y:y,face:b.face<0 ? -1:1,air:!b.grounded)
        if !room.checkingPresence {room.bridge.tick(dt,pose,action)}
        if !room.bridge.active && moving && room.online && !room.guests.isEmpty {room.next=min(room.next,0.14)}
        guard !room.waiting,room.next<=0 else {return}
        let entering = !room.joined
        var data=room.packet(entering ? "campJoin":"campMove")
        let discovering=entering || room.checkingPresence
        if discovering {
            data["presenceOnly"]=true;data["live"]=1
        } else {
            room.bridge.request(&data,entering:false)
            data["pauseWhenAlone"]=true
            data["x"]=x;data["y"]=y;data["face"]=pose.face;data["air"]=pose.air
            data["known"]=room.guests.map(\.presence)
            room.lastX=x;room.lastY=y
        }
        let renewing=data["renew"] as? Bool==true
        if entering {
            data["job"]=p.job
            data["route"]=["stage":b.stage.id,"origin":city.visit.origin,"viaGate":city.visit.viaGate] as [String:Any]
        }
        room.request+=1;room.elapsed=0
        let request=room.request
        room.waiting=true
        api(data){[weak self] reply in
            guard room.request==request else {return}
            room.waiting=false
            guard let self,self.town===room,self.b.camp===city else {
                if entering && (reply.people != nil || reply.alone != nil) {api(room.packet("campLeave")){_ in}}
                return
            }
            if reply.solo==true {
                room.bridge.stop();room.solo=true;room.guests=[];room.joined=false
                self.b.toast(self.language == .th ? "แคมป์เต็ม  •  เล่นในแคมป์ส่วนตัว":"Camp full  •  Private visit")
                return
            }
            if let alone=reply.alone {
                room.lastSeen=0;room.joined=true;room.issue=nil;room.failures=0
                if alone {
                    if !room.checkingPresence {room.quiet()}
                    if self.b.screen == .visitor {self.act(.resume)}
                    room.next=4
                } else {
                    room.checkingPresence=false
                    room.next=0
                }
                if entering,self.b.screen == .field {room.updatePreview(0,api)}
                return
            }
            guard let rows=reply.people,rows.contains(where:{$0.mine==true}) else {
                room.issue=reply.error ?? "network"
                room.failures+=1
                room.next=min(15,Double(room.failures)*2)
                if reply.error=="otherVisit" {room.superseded=true}
                if reply.error=="expired" || reply.error=="session" || room.superseded {
                    if reply.error=="expired" {room.next=0}
                    room.quiet();room.joined=false;room.tray=nil
                    if self.b.screen == .visitor {self.act(.resume)}
                }
                return
            }
            room.lastSeen=0;room.joined=true;room.issue=nil;room.failures=0
            room.checkingPresence=false
            room.bridge.accept(reply,renewing:renewing)
            room.apply(rows)
            if entering,self.b.screen == .field {room.updatePreview(0,api)}
            let active=room.guests.contains{$0.pose.x != Int($0.x) || $0.pose.y != Int($0.y)}
            room.next=room.bridge.active ? 6:(room.guests.isEmpty ? 1.85:(moving || active ? 0.19:0.65))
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
            if room.checkingPresence || room.bridge.react(kind,icon) {
                room.speech=kind==0 ? TownSpeech(emoji:icon):TownSpeech(motion:icon)
                room.remaining=4
                if room.checkingPresence || room.bridge.active {return}
            }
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
                if !sending {room.beginRead()}
                api(packet){ [weak self] result in
                    if !sending {room.finishRead(result)}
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
    var campBarY:Double {max(48,bottom+30)}
    func townBar() {
        let y=campBarY,dim=town.online ? 0.94:0.55
        let smileX=min(mid+110,right-420)
        let left=stickCenter.x+WalkStick.radius+12
        let width=smileX-34-left
        let chat=Action.town(.chat),center=left+width/2
        box(center,y,width,42,17,0x080c16,0x02040a,0x526481,pressed.values.contains(chat) ? 0.94:0.78)
        let icon=town.online ? "bubble.left.and.bubble.right.fill":
            town.solo ? "person.fill":(friends.api==nil || town.issue=="session" ? "person.crop.circle.badge.exclamationmark":"arrow.triangle.2.circlepath")
        symbol(icon,left+23,y,21,town.online ? 0x90e3ff:pale)
        let th=language == .th
        let message=town.online ? town.previewText(p.displayName):nil
        let hint=town.solo ? (th ? "แคมป์ส่วนตัว":"Private camp"):(th ? "แชตแคมป์":"Camp chat")
        let line=town.previewLine(message ?? hint,width:width-68)
        let color=message==nil ? pale:white
        let textWidth=min(width-68,Double(paint.fetch(.label(line,16,color,false)).width)/2)
        label(line,left+40+textWidth/2,y,16,color,false,width-68)
        symbol("chevron.right",left+width-16,y,12,pale)
        button(chat,center,y,width,48)
        let smile=Action.town(.tray(0))
        let size=pressed.values.contains(smile) ? 40.0:44.0
        box(smileX,y,size,size,Int(size/2),0x343e68,0x111630,town.tray==0 ? gold:0xb3d0fc,dim)
        send(.campSticker(.laugh,0),smileX,y,36,36,dim)
        button(smile,smileX,y,52,52)
        orb(.town(.tray(1)),"figure.dance",smileX+60,y,44,0xbfffea,dim)
        guard let tray=town.tray,town.online else {return}
        let titles=language == .th ? ["หัวเราะ","ร้องไห้","โมโห"]:["Laugh","Cry","Angry"]
        let count=tray==0 ? CampSticker.allCases.count:titles.count
        let quest=b.nearbyQuestNPC.flatMap{p.contact($0,preferred:b.focusedHandIn)} != nil
        let space=2*(right-mid-344)
        let rows=tray==0 && space<8*48+16 ? 2:1
        let columns=count/rows
        let pitch=min(tray==0 ? 58.0:114.0,(space-16)/Double(columns))
        let step=tray==0 ? 56.0:70.0
        let height=step*Double(rows)+12
        let cy=y+35+height/2+(b.nearGate==nil ? 0:64)+(quest ? 64:0)
        box(mid,cy,Double(columns)*pitch+16,height,20,0x314673,0x111a38,0xb0c9f3)
        for i in 0..<count {
            let x=mid+(Double(i%columns)-Double(columns-1)/2)*pitch
            let py=cy+(Double(rows-1)/2-Double(i/columns))*step
            if tray==0 {
                sticker(CampSticker.allCases[i],x,py,min(51,pitch-3),b.clock+Double(i)*0.17)
            } else {
                hudHead(p,x,py+10,size:43,emotion:i)
                label(titles[i],x,py-23,15,gold,false,pitch-4)
            }
            button(.town(.react(tray,i)),x,py,pitch,step)
        }
    }
    private func showCampSkills(_ guest:Visitor,_ scroll:Double,_ base:Double) {
        let shift=Joint(-scroll,base)
        for show in guest.shows {
            let elapsed=guest.age-show.start
            guard elapsed>=0 else {continue}
            if var event=show.invocation,elapsed<event.duration {
                event.age=elapsed
                let start=event.skill.buff ? Joint(guest.x,guest.y+54):event.origin
                invocation(event,start+shift,event.target+shift)
            }
            for var fx in show.effects {
                fx.age+=elapsed
                guard fx.age>=0,fx.age<fx.life else {continue}
                fx.x+=fx.vx*fx.age;fx.y+=fx.vy*fx.age
                effect(fx,scroll,base)
            }
        }
    }
    func townArt(_ scroll:Double,_ base:Double) {
        for visitor in town.guests {
            let x=visitor.x-scroll,y=base+visitor.y
            guard x > -180,x<w+180 else {continue}
            visitor.model.reduced=p.reduced
            showCampSkills(visitor,scroll,base)
            avatar(visitor.model,x,y,HeroPose.height,Double(visitor.facing),0.96,visitor.motion)
            let width=min(164,Double(paint.fetch(.label(visitor.hero.name,16,white,true)).width)*0.5+22)
            box(x,y-16,width,24,10,0x155c71,0x0e203f,0x6ef3db,0.95)
            label(visitor.hero.name,x,y-16,16,0xbaffec,true,width-12)
            if b.screen == .field {button(.town(.view(visitor.id)),x,y+48,90,144)}
        }
    }
}
