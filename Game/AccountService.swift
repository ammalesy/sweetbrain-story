#if os(iOS)
import Foundation
import AuthenticationServices
import CryptoKit
import Security
import SwiftUI

private struct AccountReply:Decodable {
    var movedGuest:Bool?
    var deadline:Double?,deletionState:String?
    var worldBoss:RaidReply?
    var walk:WalkState?
    var warpUntil:Double?,warpRevision:Int?,warpSpent:Int?
    var social:SocialReply?
    var ranking:RankPage?
    var patches:PatchPage?
    var config:LiveRules?
    var monsters:MonsterCatalog?
    var needsName:Bool?,adminRevision:Int?
    var serverTime:Double?,bossTimes:[String:BossTime]?
    var token:String?, id:String?, username:String?, linked:Bool?
    var revision:Int?, save:String?, nonce:String?, error:String?, ok:Bool?
}
private struct AccountIssue:Error {
    let code:String
    init(_ code:String){self.code=code}
}
private struct LoginTicket:Codable {
    let token:String
    var apple:String?
    private static var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"com.nuizoro.sweetbrainstory.auth",
         kSecAttrAccount as String:"v1"]
    }
    static func read()->Self? {
        var q=query,result:CFTypeRef?
        q[kSecReturnData as String]=true
        guard SecItemCopyMatching(q as CFDictionary,&result)==errSecSuccess,let data=result as? Data else {return nil}
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    static func clear(){SecItemDelete(query as CFDictionary)}
    func save()throws {
        let values=[kSecValueData as String:try JSONEncoder().encode(self),
                    kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String:Any]
        var code=SecItemUpdate(Self.query as CFDictionary,values as CFDictionary)
        if code==errSecItemNotFound {
            code=SecItemAdd(Self.query.merging(values){_,v in v} as CFDictionary,nil)
        }
        guard code==errSecSuccess else {throw AccountIssue("keychain")}
    }
}

enum AstraWeb {
    static let home=URL(string:"https://www.astra-world.online/")!
    static let account=home.appendingPathComponent("api/account")
}

private enum AccountAPI {
    static let sessionEnded=Notification.Name("AstraWorld.sessionEnded")
    static let build=Game.clientBuild
    static let client:URLSession = {
        let config=URLSessionConfiguration.ephemeral
        config.urlCache=nil;config.httpShouldSetCookies=false
        config.timeoutIntervalForRequest=20;config.timeoutIntervalForResource=30
        return URLSession(configuration:config)
    }()
    static func call(_ action:String, _ body:[String:Any]=[:], token:String?=nil) async throws ->AccountReply {
        var request=URLRequest(url:AstraWeb.account)
        request.httpMethod="POST"
        if action=="buyWarp" || action=="worldBoss" || action=="walk" || action=="patches" {request.timeoutInterval=8}
        if action=="friends",let op=body["op"] as? String,["campJoin","campMove"].contains(op) {
            request.timeoutInterval=8
        }
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        if let token {request.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")}
        var payload=body
        payload["action"]=action
        if ["me","apple","register","login","save","moveGuest","ranking"].contains(action) ||
            (action=="friends" && (body["op"] as? String) != "disband") {
            payload["clientBuild"]=build
        }
        request.httpBody=try JSONSerialization.data(withJSONObject:payload)
        let (data,response)=try await client.data(for:request)
        guard let http=response as? HTTPURLResponse,http.url==request.url,data.count<4_500_000,
              let reply=try? JSONDecoder().decode(AccountReply.self,from:data) else {throw AccountIssue("network")}
        guard http.statusCode==200 else {
            // The regular five-second social heartbeat and raid sync cover
            // gameplay. All authenticated requests, including resume, use this path.
            if http.statusCode==401,reply.error=="session",let token,action != "logout" {
                await MainActor.run {
                    NotificationCenter.default.post(name:sessionEnded,object:token)
                }
            }
            throw AccountIssue(reply.error ?? "network")
        }
        return reply
    }
}

@MainActor
final class PlayerAccount:NSObject,ObservableObject,ASAuthorizationControllerDelegate,ASAuthorizationControllerPresentationContextProviding {
    @Published var busy=false
    @Published var notice=""
    @Published var linked=false
    @Published var accountName=""
    let mixer=Sounds()
    @Published var canResume=false
    @Published private(set) var returningGuest=false
    var linkingGuest:Bool {inMenu && store != nil && !signedIn}
    private let releasesKey="astra.guest.releases"
    private let movedKey="astra.guest.destination"
    @Published var conflict=false
    @Published var inMenu=false
    @Published var needsCredentials=false
    @Published var addingCredentials=false
    @Published var resettingPassword=false
    @Published var deletionNotice=""
    private let receiptKey="astra.closure.receipts"
    private var closingSession:String?
    @Published var syncText=""
    @Published var english=false
    private var ticket:LoginTicket?
    private var store:Saves?
    private var pending:AccountReply?
    private var uploading:Task<Void,Never>?
    private var timer:Task<Void,Never>?
    private var clockTask:Task<Void,Never>?
    private var priorityPending=false,committingWarp=false
    private var appleFlow:ASAuthorizationController?
    private var nonce:String?
    private var generation=0
    private var naming=false,needsRename=false,importingName=false
    private var policyTask:Task<Void,Never>?
    private var blocker:UIWindow?
    private var pollTask:Task<Void,Never>?
    private let catalogCache="astra.monsters.v1"
    private var policyTime=ProcessInfo.processInfo.systemUptime-120
    private let policyCache="astra.policy.v1"
    private let installed=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0"
    var versionText:String {"\(installed) (\(Game.clientBuild))"}
    private var guestKey:String {
        let d=UserDefaults.standard,k=Saves.guestOwner
        if let existing=d.string(forKey:k) {return existing}
        let value=(UUID().uuidString+UUID().uuidString).replacingOccurrences(of:"-",with:"").lowercased()
        d.set(value,forKey:k)
        return value
    }
    private weak var window:UIWindow?
    private weak var current:GameController?
    var signedIn:Bool {store?.accountID != nil}
    func t(_ th:String,_ en:String)->String {english ? en:th}

    func start(in window:UIWindow) {
        self.window=window
        english=UserDefaults.standard.string(forKey:Language.preference)=="en"
        let saved=LoginTicket.read() != nil
        let visitor=Saves()
        // Finish a cleanup interrupted between storing the ticket and removing
        // guest slots. The marker is written only after a verified cloud restore.
        if saved,let id=visitor.defaults.string(forKey:movedKey),let target=try? CloudSave.open(id),
           target.defaults.integer(forKey:CloudSave.revisionKey)>0,visitor.discardGuest(movedTo:target) {
            visitor.defaults.removeObject(forKey:movedKey)
        }
        returningGuest = !saved && visitor.shouldResumeGuest
        canResume=saved || returningGuest
        retryReleases()
        NotificationCenter.default.addObserver(self,selector:#selector(credentialRevoked),
            name:ASAuthorizationAppleIDProvider.credentialRevokedNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(sessionEnded(_:)),
            name:AccountAPI.sessionEnded,object:nil)
        show()
        checkReceipts()
        if let data=UserDefaults.standard.data(forKey:catalogCache),
           let catalog=try? JSONDecoder().decode(MonsterCatalog.self,from:data) {
            MonsterIndex.current=MonsterIndex(catalog)
        }
        if let data=UserDefaults.standard.data(forKey:policyCache),let config=try? JSONDecoder().decode(LiveRules.self,from:data),config.valid { applyPolicy(config) }
        refreshPolicy(force:true)
        pollTask?.cancel()
        pollTask=Task { [weak self] in
            while !Task.isCancelled {
                do {try await Task.sleep(nanoseconds:60_000_000_000)} catch {return}
                guard let self else {return}
                if UIApplication.shared.applicationState == .active {self.refreshPolicy()}
            }
        }
    }
    func refreshPolicy(force:Bool=false){
        let now=ProcessInfo.processInfo.systemUptime
        guard policyTask==nil,force || now-policyTime>=55 else {return}
        policyTime=now
        policyTask=Task {
            defer {policyTask=nil}
            let known=MonsterIndex.current?.revision ?? 0
            guard let reply=try? await AccountAPI.call("policy",["creatures":true,"monsterRevision":known]),
                  let config=reply.config,config.valid else {return}
            var changed=LiveRules.current != config
            if let catalog=reply.monsters,let index=MonsterIndex(catalog) {
                MonsterIndex.current=index
                UserDefaults.standard.set(try? JSONEncoder().encode(catalog),forKey:catalogCache)
                changed=true
            }
            if LiveRules.current != config {UserDefaults.standard.set(try? JSONEncoder().encode(config),forKey:policyCache)}
            applyPolicy(config)
            if changed,let game=current?.level.game {
                game.b.enemies.forEach{$0.refreshStats()}
                let previous=game.guide
                game.guide=GuideSelection(previous.foe.species,previous.stage.id)
                game.guide.showWorldBoss=previous.showWorldBoss
                game.guide.showDrops=previous.showDrops
                game.guide.gearSlot=previous.gearSlot
                if game.b.screen == .equipmentBook {game.equipmentBook.refreshSources()}
            }
        }
    }
    private func applyPolicy(_ rules:LiveRules){
        LiveRules.current=rules
        if rules.shopRevision==nil {LiveRules.current.elixirPrice=20_000}
        guard rules.requiresUpdate(installed) else {
            if let blocker {blocker.isHidden=true;self.blocker=nil;window?.makeKey()}
            return
        }
        guard let scene=window?.windowScene else {return}
        current?.level.game.suspend()
        current?.level.game.duel?.suspend()
        flush(priority:true)
        let overlay=blocker ?? UIWindow(windowScene:scene)
        overlay.windowLevel = .alert + 1
        overlay.rootViewController=UIHostingController(rootView:UpdateRequired(installed:installed,minimum:rules.minimum,english:english){ [weak self] in self?.refreshPolicy(force:true) })
        blocker=overlay
        overlay.makeKeyAndVisible()
    }

    // The name and the complete candidate save are committed as one revision.
    // Do not change the displayed name until the server grants the claim.
    private func nameHero(_ job:Int,_ name:String,_ done:@escaping (String?)->Void) {
        guard let target=store,!naming else {done("name.retry");return}
        naming=true
        Task {
            defer {naming=false}
            do {
                if let session=ticket {
                    await uploading?.value
                    guard self.store===target else {return}
                    let snapshot=CloudSave(target,naming:job,name:name)
                    var request:[String:Any]=["revision":target.defaults.integer(forKey:CloudSave.revisionKey),
                         "save":try snapshot.encode()]
                    if importingName {request["guestKey"]=guestKey}
                    let reply=try await AccountAPI.call("save",request,token:session.token)
                    guard self.store===target,let revision=reply.revision else {throw AccountIssue("network")}
                    target.defaults.set(revision,forKey:CloudSave.revisionKey)
                    target.defaults.set(2,forKey:CloudSave.formatKey)
                    setClock(reply,target)
                    needsRename=false;importingName=false
                    target.defaults.removeObject(forKey:"guest.pendingName")
                } else {
                    let reply=try await AccountAPI.call("guestName",["name":name,"guestKey":guestKey])
                    guard self.store===target,!target.discardedGuest,reply.ok==true else {throw AccountIssue("network")}
                    target.defaults.set(name,forKey:"guest.confirmedName")
                }
                done(nil)
                if signedIn {syncSoon()}
            } catch {
                let code=(error as? AccountIssue)?.code
                done(code=="duplicateName" ? "name.taken":code=="conflict" ? "name.conflict":"name.retry")
            }
        }
    }
    @objc private func sessionEnded(_ note:Notification) {
        // A delayed reply for an old token must never end a newer login.
        guard let rejected=note.object as? String,ticket?.token==rejected,closingSession != rejected else {return}
        if let game=current?.level.game {
            english=game.language == .en
            game.friends.api=nil
            game.raidMenu.api=nil
            game.leaveTown()
            game.duel?.suspend()
            if game.b.screen != .select {
                store?.prioritySave=nil
                store?.write(game.p)
            }
        }
        exitSession()
        notice=t("บัญชีนี้เข้าสู่ระบบจากเครื่องอื่นหรือเซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่",
                 "This account signed in elsewhere or the session expired. Please sign in again.")
    }
    @objc private func credentialRevoked(){
        guard ticket?.apple != nil || LoginTicket.read()?.apple != nil else {return}
        exitSession()
    }
    private func show(){
        mixer.menu()
        let page=UIHostingController(rootView:AccountView(model:self))
        page.view.backgroundColor = .black
        window?.rootViewController=page
    }
    func guest(){
        guard !busy,!signedIn,!inMenu else {return}
        UserDefaults.standard.set(true,forKey:Saves.guestActive)
        returningGuest=true;canResume=true
        store=Saves();ticket=nil;needsCredentials=false
        play()
    }
    private func retryReleases() {
        let d=UserDefaults.standard
        guard let keys=d.stringArray(forKey:releasesKey),!keys.isEmpty else {return}
        Task {
            for key in keys {
                guard let ack=try? await AccountAPI.call("releaseGuest",["guestKey":key]),ack.ok==true else {continue}
                d.set((d.stringArray(forKey:releasesKey) ?? []).filter{$0 != key},forKey:releasesKey)
            }
        }
    }
    func confirmGuestExit(){
        guard !signedIn,returningGuest,!inMenu,!busy,!naming,let host=window?.rootViewController,
              host.presentedViewController==nil else {return}
        if let current {english=current.level.game.language == .en}
        let alert=UIAlertController(title:t("ออกจากการเยี่ยมชม?","Exit guest mode?"),
            message:t("ตัวละคร ไอเท็ม และเพชรของผู้เยี่ยมชมจะถูกลบถาวรจากเครื่องนี้ หากต้องการเก็บไว้ ให้ยกเลิกแล้วเลือกเชื่อมบัญชี",
                      "Guest heroes, items and diamonds will be permanently removed from this device. Cancel and link an account to keep them."),
            preferredStyle:.alert)
        alert.addAction(UIAlertAction(title:t("ยกเลิก","Cancel"),style:.cancel))
        alert.addAction(UIAlertAction(title:t("ลบและออก","Delete and exit"),style:.destructive){[weak self] _ in
            guard let self,self.returningGuest,!self.signedIn,!self.busy else {return}
            let source=self.store ?? Saves(),d=source.defaults
            let key=d.string(forKey:Saves.guestOwner)
            guard source.discardGuest() else {
                self.notice=self.t("ล้างข้อมูลไม่ได้ กรุณาปลดล็อกแล้วลองใหม่","Unlock the device and try again.")
                return
            }
            if let key {
                d.set((d.stringArray(forKey:self.releasesKey) ?? [])+[key],forKey:self.releasesKey)
                self.retryReleases()
            }
            d.removeObject(forKey:self.movedKey)
            self.returningGuest=false
            self.exitSession()
        })
        host.present(alert,animated:true)
    }
    private func play(){
        guard let store else {return}
        store.bossClock.request={ [weak self,weak store] in
            guard let self,let store,self.store===store else {return}
            self.refreshClock()
        }
        let controller=GameController(store:store,mixer:mixer)
        controller.level.game.accountPanel={ [weak self] in self?.menu() }
        current=controller
        let game=controller.level.game
        game.fetchPatches={ page,language,done in
            Task { @MainActor in
                let reply=try? await AccountAPI.call("patches",["language":language.rawValue,"page":page])
                done(reply?.patches)
            }
        }
        game.needsName=needsRename
        game.checkName={ [weak self] job,name,done in self?.nameHero(job,name,done) }
        if needsRename {
            game.entry=NameEntry(hero:game.selected,creating:true,text:"",notice:game.tr("name.taken"))
        }
        inMenu=false;notice=""
        window?.rootViewController=controller
        if signedIn {
            game.requestDeletion={ [weak self,weak controller] in
                guard let self,let controller,self.current===controller else {return}
                self.presentDeletion(controller)
            }
            game.walking.api={ [weak self,weak store] body,done in
                Task { @MainActor in
                    guard let self,let store,self.store===store,let session=self.ticket else {done(nil);return}
                    let reply=try? await AccountAPI.call("walk",body,token:session.token)
                    guard self.store===store,self.ticket?.token==session.token else {done(nil);return}
                    done(reply?.walk)
                }
            }
            game.orderWarp={ [weak self,weak store] job,count,done in
                Task { @MainActor in
                    guard let self,let store,self.store===store else {done(nil);return}
                    await self.buyWarp(store,job:job,count:count,done:done)
                }
            }
            game.raidMenu.api={ [weak self,weak store] body,done in
                Task { @MainActor in
                    guard let self,let store,self.store===store,let session=self.ticket else {done(nil);return}
                    if let op=body["op"] as? String,op=="start" || op=="sweep" {
                        guard await self.drain(store),self.store===store,self.ticket?.token==session.token else {done(nil);return}
                    }
                    let result=try? await AccountAPI.call("worldBoss",body,token:session.token)
                    guard self.store===store,self.ticket?.token==session.token else {done(nil);return}
                    done(result?.worldBoss)
                }
            }
            game.friends.api={ [weak self,weak store] body,done in
                Task { @MainActor in
                    guard let self,let store,self.store===store,let session=self.ticket else {return}
                    do {
                        // The server projects a visitor from the saved slot at admission.
                        // Wait for a pending pet change before caching that appearance.
                        if body["op"] as? String=="campJoin" {
                            self.flush(priority:true)
                            await self.uploading?.value
                            guard self.store===store,self.ticket?.token==session.token else {return}
                        }
                        if body["op"] as? String=="borrow",body["resume"]==nil {
                            // Register the selected slot before the server charges its time.
                            self.flush(priority:true)
                            await self.uploading?.value
                            guard self.store===store,self.ticket?.token==session.token else {return}
                        }
                        let reply=try await AccountAPI.call("friends",body,token:session.token)
                        guard self.store===store,self.ticket?.token==session.token else {return}
                        done(reply.social ?? SocialReply(error:"network"))
                    } catch {
                        guard self.store===store,self.ticket?.token==session.token else {return}
                        done(SocialReply(error:(error as? AccountIssue)?.code ?? "network"))
                    }
                }
            }
            controller.level.game.fetchRanking={ [weak self,weak store] sort,page,done in
                Task { @MainActor in
                    guard let self,let store,self.store===store,let session=self.ticket else {done(nil);return}
                    // Include the just-finished match even if the save debounce hasn't fired.
                    for _ in 0..<2 where store.defaults.bool(forKey:CloudSave.dirtyKey) {
                        self.flush()
                        await self.uploading?.value
                    }
                    guard self.store===store,self.ticket?.token==session.token else {done(nil);return}
                    let reply=try? await AccountAPI.call("ranking",["sort":sort,"page":page],token:session.token)
                    done(self.store===store ? reply?.ranking:nil)
                }
            }
            store.saved={ [weak self,weak store] in
                guard let self,let store,self.store === store else {return}
                self.changed()
            }
            store.prioritySave={ [weak self,weak store] in
                guard let self,let store,self.store===store else {return}
                self.flush(priority:true)
            }
            store.confirmDelivery={ [weak self,weak store] in
                guard let self,let store,self.store===store else {return false}
                return await self.drain(store)
            }
            syncSoon()
        } else {
            game.requestGuestExit={ [weak self,weak controller] in
                guard let self,let controller,self.current===controller else {return}
                self.confirmGuestExit()
            }
            refreshClock()
        }
    }
    private func setClock(_ reply:AccountReply,_ store:Saves) {
        guard let seconds=reply.serverTime else {return}
        let revision=reply.revision ?? 0
        if let until=reply.warpUntil,until.isFinite,revision>=store.bossClock.revision {
            store.accountWarpUntil=max(store.accountWarpUntil ?? 0,until)
        }
        store.bossClock.accept(seconds,revision:revision,times:reply.bossTimes ?? [:])
    }
    func refreshClock() {
        refreshPolicy()
        guard let target=store,pending==nil,clockTask==nil else {return}
        let session=ticket
        clockTask=Task {
            defer {if self.store===target {self.clockTask=nil}}
            guard let reply=try? await AccountAPI.call("clock",token:session?.token),self.store===target else {return}
            if target.accountID != nil && reply.revision != target.defaults.integer(forKey:CloudSave.revisionKey) {
                if self.uploading==nil {self.syncText=self.t("เซฟเปลี่ยน กรุณาเข้าบัญชีใหม่","Save changed. Sign in again.")}
                return
            }
            self.setClock(reply,target)
        }
    }
    private func menu(){
        guard let current,current.presentedViewController==nil,!busy,!naming else {return}
        english=current.level.game.language == .en
        notice="";inMenu=true
        let page=UIHostingController(rootView:AccountView(model:self))
        page.modalPresentationStyle = .overFullScreen
        current.present(page,animated:true)
        if signedIn {flush()}
    }
    func back(){guard !busy else {return};resettingPassword=false;current?.dismiss(animated:true);inMenu=false;addingCredentials=false;notice=""}
    private func run(_ block:@escaping @MainActor () async throws ->Void){
        guard !busy else {return}
        busy=true;notice=""
        Task {
            defer {busy=false}
            do {try await block()}
            catch {report(error)}
        }
    }
    private func report(_ error:Error) {
        switch (error as? AccountIssue)?.code {
        case "occupied":notice=t("บัญชีนี้มีตัวละครแล้ว กรุณาเลือกบัญชีว่าง เซฟผู้เยี่ยมชมยังอยู่ครบ","That account has heroes. Choose an empty account. Your guest save is intact.")
        case "moved":notice=t("เซฟนี้ย้ายแล้ว กรุณาเชื่อมบัญชีเดิมอีกครั้ง","This save was moved. Reconnect to the same account.")
        case "duplicateName","invalidName":notice=t("ยืนยันชื่อไม่ได้ กรุณาเปลี่ยนชื่อตัวละครก่อนเชื่อมบัญชี","Please rename your guest hero before linking.")
        case "session" where linkingGuest:notice=t("กรุณาเชื่อมบัญชีเดิมอีกครั้ง เซฟยังอยู่ในเครื่อง","Reconnect to the same account. Your save is still here.")
        case "session":
            exitSession();notice=t("เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่","Session expired. Please sign in again.")
        case "changePassword":
            resettingPassword=true
            notice=t("บัญชีกู้คืนแล้ว กรุณาตั้งรหัสผ่านใหม่ก่อนเล่น","Choose a new password to complete recovery.")
        case "denied":notice=t("ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง","Incorrect username or password.")
        case "credentials":notice=t("ใช้ชื่อ 4–24 ตัวและรหัสผ่าน 12–128 ตัว","Use a 4–24 character name and a 12–128 character password.")
        case "taken":notice=t("ชื่อผู้ใช้นี้ถูกใช้แล้ว","Username already taken.")
        case "limited":notice=t("ลองใหม่อีกครั้งใน 10 นาที","Try again in 10 minutes.")
        case "linked":notice=t("Apple ID นี้ผูกกับบัญชีเกมแล้ว","This Apple ID is already linked to a game account.")
        case "apple":notice=t("ยืนยัน Apple ไม่สำเร็จ กรุณาลองอีกครั้ง","Apple verification failed. Please retry.")
        case "recent":notice=t("เพื่อความปลอดภัย ให้ออกจากระบบแล้วเข้าสู่ระบบอีกครั้งก่อนทำรายการ","Sign out and sign in again to confirm this action.")
        case "keychain":notice=t("บันทึกเซสชันไม่ได้ กรุณาปลดล็อกอุปกรณ์","Unlock your device to store the session.")
        case "conflict": notice=t("เซฟต่างกัน กรุณาเข้าบัญชีใหม่เพื่อเลือกเซฟ","Save conflict. Sign in again to choose a save.")
        default:
            if error is CloudSave.Failure || error is DecodingError {
                notice=t("ตรวจเซฟไม่ผ่าน เก็บเซฟเดิมไว้แล้ว","Save could not be verified. Local data preserved.")
            } else {notice=t("เชื่อมต่อไม่ได้ กรุณาลองอีกครั้ง","Connection failed. Please try again.")}
        }
    }
    func password(_ name:String,_ pass:String,register:Bool,replacement:String?=nil){
        run {
            var body:[String:Any]=["username":name,"password":pass]
            if self.linkingGuest {body["linkGuest"]=true;body["guestKey"]=self.guestKey}
            if let replacement {body["newPassword"]=replacement}
            let result=try await AccountAPI.call(register ? "register":"login",body)
            self.resettingPassword=false
            try await self.finishLogin(result,apple:nil)
        }
    }
    func resume(){
        if returningGuest {guest();return}
        run {
            guard let saved=LoginTicket.read() else {throw AccountIssue("session")}
            if let apple=saved.apple {
                let status=try await ASAuthorizationAppleIDProvider().credentialState(forUserID:apple)
                guard status == .authorized else {throw AccountIssue("session")}
            }
            let data=try await AccountAPI.call("me",token:saved.token)
            try self.begin(data,apple:saved.apple,existing:saved)
        }
    }
    func logoutSavedSession(){
        guard canResume,!busy,!inMenu,ticket==nil else {return}
        if returningGuest {confirmGuestExit();return}
        let saved=LoginTicket.read()
        // Leave the device signed out even if the network is currently unavailable.
        LoginTicket.clear()
        canResume=false
        notice=""
        if let saved {Task {_ = try? await AccountAPI.call("logout",token:saved.token)}}
    }
    func addPassword(_ name:String,_ pass:String){
        run {
            guard let token=self.ticket?.token,self.needsCredentials else {return}
            let result=try await AccountAPI.call("setPassword",["username":name,"password":pass],token:token)
            guard result.id==self.store?.accountID,let username=result.username else {throw AccountIssue("invalid")}
            self.accountName=username
            self.needsCredentials=false;self.addingCredentials=false
            self.notice=self.t("ใช้ได้ทั้งชื่อผู้ใช้และ Apple แล้ว","You can now use your password or Apple.")
        }
    }
    func apple() {
        if signedIn && linked {report(AccountIssue("linked"));return}
        guard !busy,appleFlow==nil,window != nil,pending==nil else {return}
        busy=true;notice=""
        let original=ticket?.token
        Task {
            do {
                let v=try await AccountAPI.call("challenge")
                guard self.ticket?.token==original else {return}
                guard let seed=v.nonce else {throw AccountIssue("apple")}
                nonce=seed
                let request=ASAuthorizationAppleIDProvider().createRequest()
                request.nonce=SHA256.hash(data:Data(seed.utf8)).map{String(format:"%02x",$0)}.joined()
                let controller=ASAuthorizationController(authorizationRequests:[request])
                controller.delegate=self;controller.presentationContextProvider=self
                appleFlow=controller
                controller.performRequests()
            } catch {busy=false;report(error)}
        }
    }
    func presentationAnchor(for controller:ASAuthorizationController)->ASPresentationAnchor {window!}
    func authorizationController(controller:ASAuthorizationController,didCompleteWithError error:Error){
        guard controller===appleFlow else {return}
        busy=false;appleFlow=nil;nonce=nil
        if (error as? ASAuthorizationError)?.code != .canceled {report(AccountIssue("apple"))}
    }
    func authorizationController(controller:ASAuthorizationController,didCompleteWithAuthorization authorization:ASAuthorization){
        guard controller===appleFlow else {return}
        busy=false;appleFlow=nil
        guard let challenge=nonce,let credential=authorization.credential as? ASAuthorizationAppleIDCredential,
              let raw=credential.identityToken,let jwt=String(data:raw,encoding:.utf8) else {report(AccountIssue("apple"));return}
        nonce=nil
        run {
            let link=self.signedIn
            var body:[String:Any]=["nonce":challenge,"identityToken":jwt]
            if self.linkingGuest {body["linkGuest"]=true;body["guestKey"]=self.guestKey}
            let result=try await AccountAPI.call(link ? "link":"apple",body,token:link ? self.ticket?.token:nil)
            if link {
                guard result.id==self.store?.accountID,result.linked==true else {throw AccountIssue("apple")}
                self.linked=true;self.ticket?.apple=credential.user
                try self.ticket?.save()
                self.notice=self.t("เชื่อม Apple สำเร็จแล้ว","Apple Account linked.")
            } else {try await self.finishLogin(result,apple:credential.user)}
        }
    }

    private func finishLogin(_ reply:AccountReply,apple:String?) async throws {
        guard linkingGuest,let source=store else {try begin(reply,apple:apple);return}
        guard let id=reply.id,let token=reply.token,let revision=reply.revision,
              let alreadyMoved=reply.movedGuest else {throw AccountIssue("network")}
        let target=try CloudSave.open(id)
        var accepted=reply
        let snapshot=CloudSave(source)
        if !alreadyMoved {
            guard revision==0,reply.save==nil,CloudSave(target).empty else {throw AccountIssue("occupied")}
            if !snapshot.empty {
                let raw=try snapshot.encode()
                guard let name=source.sharedName else {throw AccountIssue("invalidName")}
                // Older saves may predate guest name reservations.
                if source.defaults.string(forKey:"guest.confirmedName") != name {
                    let claim=try await AccountAPI.call("guestName",["guestKey":guestKey,"name":name])
                    guard claim.ok==true else {throw AccountIssue("network")}
                    source.defaults.set(name,forKey:"guest.confirmedName")
                }
                let ack=try await AccountAPI.call("moveGuest",["guestKey":guestKey,"revision":0,"save":raw],token:token)
                guard ack.movedGuest==true,ack.id==id,ack.revision==1 else {throw AccountIssue("network")}
                accepted.revision=ack.revision;accepted.save=raw
                accepted.serverTime=ack.serverTime;accepted.bossTimes=ack.bossTimes
            }
        }
        guard store===source,linkingGuest else {throw AccountIssue("session")}
        var restored=target
        if alreadyMoved || !snapshot.empty {
            guard let raw=accepted.save,let rev=accepted.revision,rev>0,
                  target.defaults.integer(forKey:CloudSave.revisionKey)<=rev,
                  !target.defaults.bool(forKey:CloudSave.dirtyKey) || CloudSave(target).empty else {throw AccountIssue("occupied")}
            restored=try CloudSave.restore(raw,to:target,revision:rev,fromGuest:source)
            source.defaults.set(id,forKey:movedKey)
        }
        let session=LoginTicket(token:token,apple:apple)
        try session.save()
        guard source.discardGuest(movedTo:restored) else {LoginTicket.clear();throw AccountIssue("keychain")}
        source.defaults.removeObject(forKey:movedKey)
        clockTask?.cancel();clockTask=nil
        current?.dismiss(animated:false)
        try begin(accepted,apple:apple,existing:session)
    }

    private func begin(_ reply:AccountReply,apple:String?,existing:LoginTicket?=nil)throws {
        guard let id=reply.id,let token=reply.token ?? existing?.token,let rev=reply.revision else {throw AccountIssue("invalid")}
        if let old=LoginTicket.read(),old.token != token {
            Task {_ = try? await AccountAPI.call("logout",token:old.token)}
        }
        let target=try CloudSave.open(id)
        let session=LoginTicket(token:token,apple:apple)
        let d=target.defaults
        let localRev=d.integer(forKey:CloudSave.revisionKey)
        guard localRev<=rev else {throw CloudSave.Failure.conflict}
        if existing==nil {try session.save()}
        canResume=true;ticket=session;store=target;pending=reply
        accountName=reply.username ?? "Apple";linked=reply.linked ?? false;needsCredentials=reply.username==nil
        let local=CloudSave(target)
        // If the app closed after the server debited the wallet but before
        // we saw its reply, restore the paid revision before enabling travel.
        if max(reply.adminRevision ?? 0,reply.warpRevision ?? 0)>localRev {
            do {try enter(useRemote:true)}
            catch {cancelChoice();throw error}
            return
        }
        if rev>localRev && d.bool(forKey:CloudSave.dirtyKey) && !local.empty {
            conflict=true;return
        }
        do {try enter(useRemote:rev>localRev || (local.empty && rev>0))}
        catch {cancelChoice();throw error}
    }
    private func enter(useRemote:Bool=false)throws {
        guard let target=store,let rev=pending?.revision else {throw AccountIssue("invalid")}
        if useRemote {
            guard let save=pending?.save else {throw CloudSave.Failure.invalid}
            store=try CloudSave.restore(save,to:target,revision:rev)
        } else {target.defaults.set(rev,forKey:CloudSave.revisionKey)}
        guard let actual=store,let reply=pending else {throw AccountIssue("invalid")}
        if !useRemote && rev>0 && actual.defaults.integer(forKey:CloudSave.formatKey)<2 {
            actual.defaults.set(true,forKey:CloudSave.dirtyKey)
        }
        needsRename=reply.needsName==true
        returningGuest=false
        UserDefaults.standard.set(false,forKey:Saves.guestActive)
        importingName=actual.defaults.bool(forKey:"guest.pendingName")
        setClock(reply,actual)
        pending=nil;conflict=false
        syncText=rev==0 ? t("รอเซฟแรก","Waiting for first save"):t("ซิงก์แล้ว","Synced")
        play()
        flush()
    }
    func choose(cloud:Bool=false){
        do {try enter(useRemote:cloud)}
        catch {exitSession();report(error)}
    }
    func cancelChoice(){
        if let token=ticket?.token {Task {_ = try? await AccountAPI.call("logout",token:token)}}
        exitSession()
    }
    private func changed(){
        guard let store,signedIn else {return}
        store.defaults.set(true,forKey:CloudSave.dirtyKey)
        generation+=1
        syncSoon()
    }
    private func syncSoon(){
        guard timer==nil else {return}
        timer=Task { [weak self] in
            try? await Task.sleep(nanoseconds:15_000_000_000)
            guard !Task.isCancelled else {return}
            self?.timer=nil
            self?.flush()
        }
    }
    private func drain(_ target:Saves) async ->Bool {
        for _ in 0..<3 where store===target && target.defaults.bool(forKey:CloudSave.dirtyKey) {
            let revision=target.defaults.integer(forKey:CloudSave.revisionKey)
            flush()
            await uploading?.value
            if revision==target.defaults.integer(forKey:CloudSave.revisionKey) {break}
        }
        return store===target && !target.defaults.bool(forKey:CloudSave.dirtyKey)
    }
    private func buyWarp(_ target:Saves,job:Int,count:Int,done:@escaping (Int?)->Void) async {
        guard let session=ticket,!committingWarp,await drain(target),
              self.store===target,!target.isPractice(job),let hero=target.realHero(job),
              count>0,count<=hero.diamondLimit(.warp) else {done(nil);return}
        // Serialize purchases with saves. A lost reply is retried with the
        // same order ID and revision, never as a second purchase.
        committingWarp=true
        defer {
            committingWarp=false
            if store===target && target.defaults.bool(forKey:CloudSave.dirtyKey) {flush(priority:true)}
        }
        let revision=target.defaults.integer(forKey:CloudSave.revisionKey)
        let body:[String:Any]=["job":job,"count":count,"revision":revision,"order":UUID().uuidString,"unitPrice":DiamondItem.warp.price]
        let expected=hero.walkBag.wallet.spent+count*DiamondItem.warp.price
        for attempt in 0..<2 {
            do {
                let reply=try await AccountAPI.call("buyWarp",body,token:session.token)
                guard store===target,ticket?.token==session.token,reply.id==target.accountID,
                      reply.revision==revision+1,reply.warpUntil != nil,reply.warpSpent==expected else {break}
                setClock(reply,target)
                // Commit the debit locally before advancing the revision. An
                // interrupted write is repaired by warpRevision on login.
                done(expected)
                if target.realHero(job)?.walkBag.wallet.spent==expected {
                    target.defaults.set(revision+1,forKey:CloudSave.revisionKey)
                }
                return
            } catch {
                guard attempt==0,store===target,ticket?.token==session.token,
                      (error as? AccountIssue)?.code ?? "network" == "network" else {break}
            }
        }
        done(nil)
    }
    func flush(priority:Bool=false){
        guard !committingWarp else {return}
        if uploading != nil && priority {priorityPending=true}
        guard !naming,!needsRename,let target=store,let session=ticket,uploading==nil,pending==nil,
              target.defaults.bool(forKey:CloudSave.dirtyKey) else {return}
        let version=generation
        let revision=target.defaults.integer(forKey:CloudSave.revisionKey)
        uploading=Task {
            defer {
                if self.store===target {
                    self.uploading=nil
                    if self.priorityPending {
                        self.priorityPending=false
                        self.flush()
                    }
                }
            }
            do {
                let snap=CloudSave(target)
                guard !snap.empty else {return}
                syncText=t("กำลังซิงก์…","Syncing…")
                let data=try snap.encode()
                var body:[String:Any]=["revision":revision,"save":data]
                if importingName {body["guestKey"]=guestKey}
                let result=try await AccountAPI.call("save",body,token:session.token)
                guard store===target,let rev=result.revision else {return}
                importingName=false
                target.defaults.removeObject(forKey:"guest.pendingName")
                target.defaults.set(rev,forKey:CloudSave.revisionKey)
                target.defaults.set(snap.format,forKey:CloudSave.formatKey)
                setClock(result,target)
                target.defaults.set(generation != version,forKey:CloudSave.dirtyKey)
                syncText=t("ซิงก์แล้ว","Synced")
                if version != generation {syncSoon()}
            } catch {
                guard store===target else {return}
                let code=(error as? AccountIssue)?.code
                if code=="duplicateName" || code=="invalidName" {
                    needsRename=true
                    if let g=current?.level.game {
                        g.needsName=true
                        if g.entry==nil {
                            if g.b.screen != .select {g.suspend();g.b.screen = .select}
                            g.entry=NameEntry(hero:g.selected,creating:true,text:"",notice:g.tr("name.taken"))
                        }
                    }
                    syncText=t("กรุณาเลือกชื่อใหม่","Choose a new name")
                } else if code=="conflict" {
                    syncText=t("กรุณาเข้าสู่ระบบใหม่","Please sign in again")
                    notice=t("เก็บเซฟในเครื่องแล้ว กรุณาเข้าสู่ระบบใหม่","Saved locally. Please sign in again.")
                } else {
                    syncText=t("เซฟในเครื่อง · รอซิงก์","Local save · Sync pending")
                    syncSoon()
                }
            }
        }
    }
    func signOut(){
        run {
            var saved=true
            if let target=self.store,self.signedIn {saved=await self.drain(target)}
            if let token=self.ticket?.token {_ = try? await AccountAPI.call("logout",token:token)}
            self.exitSession()
            if !saved {self.notice=self.t("ยังซิงก์ไม่สำเร็จ เซฟยังอยู่ในเครื่อง","Sync pending. Local progress retained.")}
        }
    }
    private func presentDeletion(_ controller:GameController){
        guard !busy,controller.presentedViewController==nil,let id=store?.accountID,let session=ticket else {return}
        english=controller.level.game.language == .en
        notice=""
        let choice=AccountClosure(id:id,username:needsCredentials ? nil:accountName)
        let panel=UIHostingController(rootView:DeletionPanel(model:self,choice:choice,confirm:{[weak self] text in
            self?.deleteAccount(choice,text,session.token)
        }))
        panel.modalPresentationStyle = .overFullScreen
        panel.view.backgroundColor = .clear
        controller.present(panel,animated:false)
    }

    private func checkReceipts(){
        let receipts=UserDefaults.standard.stringArray(forKey:receiptKey) ?? []
        guard !receipts.isEmpty else {return}
        Task {
            for receipt in receipts {
                guard let reply=try? await AccountAPI.call("deletionStatus",["receipt":receipt]) else {continue}
                switch reply.deletionState {
                case "erased":deletionNotice=t("ลบบัญชีและเซฟถาวรแล้ว","Your account and save have been permanently deleted.")
                case "restored":deletionNotice=t("กู้คืนบัญชีแล้ว เข้าด้วย ID และรหัสผ่าน","Account restored. Use your username and password.")
                case "pending":
                    if let deadline=reply.deadline {deletionNotice=deadlineMessage(deadline)}
                    continue
                default:continue
                }
                updateReceipt(receipt,keep:false)
            }
        }
    }
    private func deadlineMessage(_ seconds:Double)->String {
        let date=Date(timeIntervalSince1970:seconds).formatted(date:.abbreviated,time:.shortened)
        return t("ปิดบัญชีแล้ว กู้ได้ก่อน "+date+" หลังจากนั้นจะลบถาวร","Account closed. Recover before "+date+" or it will be permanently deleted.")
    }
    private func updateReceipt(_ key:String,keep:Bool){
        let db=UserDefaults.standard
        var receipts=(db.stringArray(forKey:receiptKey) ?? []).filter{$0 != key}
        if keep {receipts.append(key)}
        db.set(receipts,forKey:receiptKey)
    }

    private func deleteAccount(_ choice:AccountClosure,_ text:String,_ token:String){
        guard choice.matches(text),let target=store,target.accountID==choice.id,
              ticket?.token==token,!busy,!committingWarp,let game=current?.level.game else {return}
        game.saves.write(game.p)
        run {
            guard await self.drain(target),self.store===target,self.ticket?.token==token else {
                self.notice=self.t("ซิงก์เซฟไม่สำเร็จ ยังไม่ได้ลบบัญชี","Save sync failed. Your account was not deleted.")
                return
            }
            let key=UUID().uuidString,wasLinked=self.linked
            self.updateReceipt(key,keep:true)
            self.closingSession=token
            defer {self.closingSession=nil}
            let deadline:Double
            do {
                let result=try await AccountAPI.call("scheduleDeletion",["accountID":choice.id,"confirm":text,"receipt":key],token:token)
                guard result.ok==true,let end=result.deadline else {throw AccountIssue("invalid")}
                deadline=end
            } catch {
                // Recover a committed request whose HTTP response was interrupted.
                let status=try? await AccountAPI.call("deletionStatus",["receipt":key])
                guard status?.deletionState=="pending",let end=status?.deadline else {
                    if status?.deletionState=="unknown" {self.updateReceipt(key,keep:false)}
                    throw error
                }
                deadline=end
            }
            guard self.store===target,self.ticket?.token==token else {return}
            game.friends.api=nil;game.raidMenu.api=nil;game.leaveTown();game.duel?.suspend()
            target.saved=nil;target.prioritySave=nil
            CloudSave.erase(target)
            self.exitSession()
            self.deletionNotice=self.deadlineMessage(deadline)
            if wasLinked {
                self.notice=self.t("ตัดการเชื่อมแล้ว ถอนสิทธิ์ Astra World ได้ที่การตั้งค่า Apple > ลงชื่อเข้าด้วย Apple","Unlinked. Revoke Astra World in Settings > Apple Account > Sign in with Apple.")
            }
        }
    }
    private func exitSession(){
        appleFlow?.delegate=nil;appleFlow?.cancel();appleFlow=nil;nonce=nil;busy=false
        store?.saved=nil;store?.prioritySave=nil;store?.confirmDelivery=nil
        clockTask?.cancel();clockTask=nil;priorityPending=false
        timer?.cancel();timer=nil;uploading?.cancel();uploading=nil
        LoginTicket.clear()
        needsRename=false;importingName=false
        store=nil;ticket=nil;pending=nil;canResume=false;inMenu=false;needsCredentials=false;addingCredentials=false;linked=false;resettingPassword=false
        conflict=false;notice="";syncText=""
        current?.dismiss(animated:false);current=nil
        show()
    }
}
#endif
