import Foundation
#if os(iOS)
import FirebaseCore
import FirebaseAuth
import FirebaseDatabase
#endif

struct CampPass:Decodable {
    let projectID,appID,apiKey,databaseURL,session:String
    let seat:Int
    var valid:Bool {
        projectID=="freitag-radar" && databaseURL=="https://freitag-radar-default-rtdb.asia-southeast1.firebasedatabase.app"
        && appID=="1:388907590280:ios:ba6e1413c43ddfaaa7f53d" && !apiKey.isEmpty
        && UUID(uuidString:session) != nil && (1...20).contains(seat)
    }
}

struct CampFrame:Decodable {
    let session:String
    let x,y,face:Int
    let air:Bool
    let t:Double
    var e:Int?,at:Double?
    var pose:TownPose {TownPose(x:x,y:y,face:face,air:air)}
    var valid:Bool {
        UUID(uuidString:session) != nil && (0...3150).contains(x) && (0...1500).contains(y)
        && (face == -1 || face == 1) && t.isFinite && (e.map{(0...10).contains($0)} ?? true)
    }
}

enum CampEvent {
    case identity(String),connected,offline,failed
    case frame(Int,CampFrame,Double),removed(Int,String)
}
protocol CampLink:AnyObject {
    func identify(_ pass:CampPass,_ zone:Int,_ emit:@escaping (CampEvent)->Void)
    func listen()
    func send(_ pose:TownPose,_ emote:Int?)
    func stop()
}

// One bridge belongs to exactly one gate visit. SQL remains the authority for
// profiles and membership. No realtime packet can create a player.
final class CampBridge {
    weak var room:SocialCamp?
    var makeLink:()->CampLink? = {
        #if os(iOS)
        return FirebaseCampLink()
        #else
        return nil
        #endif
    }
    private var link:CampLink?,pass:CampPass?
    private var generation=0,approved=false
    private var ticks=0.0,refresh=0.0,delay=0.0,connecting=0.0
    private var last:TownPose?,reaction:Int?
    private var frames=[Int:(packet:CampFrame,expiry:Double)]()
    private var departed=[Int:String]()
    private(set) var proof:String?,connected=false
    private(set) var mixed=true
    var active:Bool {connected && !mixed}

    func stop() {
        generation+=1
        link?.stop();link=nil;pass=nil;approved=false;connected=false;proof=nil
        frames.removeAll();departed.removeAll();last=nil;reaction=nil;mixed=true
        delay=0;connecting=0;refresh=0
    }
    deinit {link?.stop()}
    private func retry() {
        stop();refresh=20;room?.next=0
    }
    func request(_ packet:inout [String:Any],entering:Bool) {
        packet["live"]=1
        packet["ready"]=connected
        if entering {return}
        if let proof,refresh<=0 {
            packet["proof"]=proof;packet["renew"]=true
        } else if link==nil && refresh<=0 {
            packet["ticket"]=true
            refresh=30
        }
    }
    func accept(_ reply:SocialReply,renewing:Bool) {
        mixed=reply.mixed ?? true
        if let pass=reply.campPass,pass.valid,link==nil,let room,let next=makeLink(){
            self.pass=pass;link=next;connecting=10
            let epoch=generation
            next.identify(pass,room.zone){[weak self] event in
                guard let self,self.generation==epoch else {return}
                self.receive(event)
            }
        }
        if renewing {
            guard reply.renewed==true else {retry();return}
            refresh=6
            if !approved {approved=true;link?.listen()}
        }
    }
    private func receive(_ event:CampEvent) {
        guard let room,room.online,let pass else {return}
        switch event {
        case .identity(let id):
            proof=id;refresh=0;room.next=0
        case .connected:
            guard approved else {return}
            connected=true;connecting=0;last=nil;delay=0;room.next=0
        case .offline:
            connected=false;last=nil;frames.removeAll();departed.removeAll()
            connecting=9;room.next=0
        case .failed: retry()
        case .frame(let seat,let packet,let serverNow):
            guard approved,seat != pass.seat,(1...20).contains(seat),packet.valid else {return}
            if let old=frames[seat]?.packet,old.t>=packet.t {return}
            departed[seat]=nil
            let remaining=min(4,max(0,4+((packet.at ?? 0)-serverNow)/1000))
            frames[seat]=(packet,ticks+remaining)
            if let guest=room.guests.first(where:{$0.seat==seat && $0.session==packet.session}) {
                overlay(guest)
            } else if serverNow-packet.t<18000 {room.next=min(room.next,0.35)}
        case .removed(let seat,let session):
            guard seat != pass.seat,frames[seat]?.packet.session==session else {return}
            frames[seat]=nil;departed[seat]=session
            room.guests.removeAll{$0.seat==seat && $0.session==session}
            room.next=min(room.next,0.4)
        }
    }
    func overlay(_ guest:Visitor) {
        guard let seat=guest.seat,let entry=frames[seat],entry.packet.session==guest.session else {return}
        guest.pose=entry.packet.pose
        if let code=entry.packet.e,entry.expiry>ticks {
            guest.remaining=entry.expiry-ticks
            guest.speech=code<8 ? TownSpeech(emoji:code):TownSpeech(motion:code-8)
        }
    }
    func hidden(_ row:TownPerson)->Bool {
        guard connected,let seat=row.seat,let session=row.pose.session,row.pose.ready==true else {return false}
        return departed[seat]==session
    }
    func react(_ kind:Int,_ index:Int)->Bool {
        guard connected,(kind==0 && (0...7).contains(index)) || (kind==1 && (0...2).contains(index)) else {return false}
        reaction=kind==0 ? index:8+index
        return true
    }
    func tick(_ dt:Double,_ pose:TownPose) {
        ticks+=dt;refresh-=dt;delay-=dt
        if connecting>0 {
            connecting-=dt
            if connecting<=0 {retry();return}
        }
        if proof != nil && refresh<=0 && room?.failures==0 {room?.next=0}
        guard connected,delay<=0,pose != last || reaction != nil else {return}
        link?.send(pose,reaction);last=pose;reaction=nil;delay=0.16
    }
}

#if os(iOS)
private final class FirebaseCampLink:CampLink {
    private var database:Database?,poses:DatabaseReference?,mine:DatabaseReference?
    private var connectedRef:DatabaseReference?,offsetRef:DatabaseReference?
    private var emit:((CampEvent)->Void)?
    private var session="",offset=0.0,serial=0
    private var writing=false,published=false
    private var pending:(TownPose,Int?)?
    private var refresh:Timer?
    func identify(_ pass:CampPass,_ zone:Int,_ emit:@escaping (CampEvent)->Void) {
        let name="AstraWorldCamp"
        if FirebaseApp.app(name:name)==nil {
            let options=FirebaseOptions(googleAppID:pass.appID,gcmSenderID:"388907590280")
            options.projectID=pass.projectID;options.apiKey=pass.apiKey;options.databaseURL=pass.databaseURL
            FirebaseApp.configure(name:name,options:options)
        }
        guard let app=FirebaseApp.app(name:name) else {emit(.failed);return}
        self.emit=emit;session=pass.session
        let auth=Auth.auth(app:app)
        func use(_ user:FirebaseAuth.User,_ client:FirebaseCampLink) {
            guard user.isAnonymous else {client.emit?(.failed);return}
            let db=Database.database(app:app)
            client.database=db
            client.poses=db.reference(withPath:"astraWorld/campLive/\(zone)/poses")
            client.mine=client.poses?.child(String(pass.seat))
            client.identifyUser(user)
            client.refresh=Timer.scheduledTimer(withTimeInterval:2700,repeats:true){[weak client] _ in
                client?.identifyUser(user)
            }
        }
        if let user=auth.currentUser {use(user,self)}
        else {
            auth.signInAnonymously { [weak self] result,_ in
                guard let self,self.emit != nil else {return}
                guard let user=result?.user else {self.emit?(.failed);return}
                use(user,self)
            }
        }
    }
    private func identifyUser(_ user:FirebaseAuth.User) {
        user.getIDTokenForcingRefresh(true) { [weak self] token,_ in
            if let token {self?.emit?(.identity(token))} else {self?.emit?(.failed)}
        }
    }
    func listen() {
        guard let db=database,let poses else {return}
        db.goOnline()
        offsetRef=db.reference(withPath:".info/serverTimeOffset")
        offsetRef?.observe(.value){[weak self] snap in self?.offset=snap.value as? Double ?? 0}
        for event in [DataEventType.childAdded,.childChanged,.childRemoved] {
            poses.observe(event,with:{ [weak self] snap in
                guard let self,let seat=Int(snap.key),let value=snap.value as? [String:Any],
                    let data=try? JSONSerialization.data(withJSONObject:value),
                    let frame=try? JSONDecoder().decode(CampFrame.self,from:data) else {return}
                let now=Date().timeIntervalSince1970*1000+self.offset
                self.emit?(event == .childRemoved ? .removed(seat,frame.session):.frame(seat,frame,now))
            },withCancel:{[weak self] _ in self?.emit?(.failed)})
        }
        connectedRef=db.reference(withPath:".info/connected")
        connectedRef?.observe(.value){ [weak self] snap in
            guard let self else {return}
            self.serial+=1
            let connection=self.serial
            guard snap.value as? Bool==true else {
                self.pending=nil;self.writing=false;self.published=false
                self.emit?(.offline);return
            }
            self.mine?.onDisconnectRemoveValue { [weak self] error,_ in
                guard let self,self.serial==connection else {return}
                self.emit?(error==nil ? .connected:.failed)
            }
        }
    }
    func send(_ pose:TownPose,_ emote:Int?) {
        if writing {pending=(pose,emote ?? pending?.1);return}
        var values:[String:Any]=["x":pose.x,"y":pose.y,"air":pose.air,"face":pose.face,"session":session,"t":ServerValue.timestamp()]
        if let emote {values["e"]=emote;values["at"]=ServerValue.timestamp()}
        let connection=serial
        writing=true
        let finish:(Error?,DatabaseReference)->Void = { [weak self] error,_ in
            guard let self,self.serial==connection else {return}
            if error != nil {self.emit?(.failed);return}
            self.published=true
            // Keep only the most recent position while the previous packet
            // settles. Keep its reaction even if a later step arrives.
            DispatchQueue.main.asyncAfter(deadline:.now()+0.08){ [weak self] in
                guard let self,self.serial==connection,self.emit != nil else {return}
                self.writing=false
                if let pending=self.pending {
                    self.pending=nil
                    self.send(pending.0,pending.1)
                }
            }
        }
        if published {mine?.updateChildValues(values,withCompletionBlock:finish)}
        else {mine?.setValue(values,withCompletionBlock:finish)}
    }
    func stop() {
        emit=nil;serial+=1;refresh?.invalidate();refresh=nil;pending=nil
        poses?.removeAllObservers();connectedRef?.removeAllObservers();offsetRef?.removeAllObservers()
        database?.goOffline();database?.purgeOutstandingWrites()
        database=nil;poses=nil;mine=nil
    }
}
#endif
