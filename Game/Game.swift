import Foundation
import CoreGraphics

enum Action:Equatable {
    case bagCount(Int),bagResults(Int)
    case pet(PetAction),petBreath(PetKind)
    case patch(PatchAction)
    case raid(RaidAction)
    case watch(WatchAction)
    case account,leaveGuest,deleteAccount,rank(RankAction),friend(FriendAction),party,disbandParty,town(TownAction)
    case recallParty,cancelDisband,confirmDisband
    case quest(QuestAction),daily(DailyAction)
    case duel(DuelCommand)
    #if DEBUG
    case admin(AdminCommand)
    #endif
    case titles,equipTitle(HeroTitle)
    case changeName,saveName,closeName,tutorial(TutorialAction)
    case activity(EventAction),diamonds(DiamondAction)
    case autoConfig(AutoCommand)
    case guide(GuideAction)
    case equipment(EquipmentAction)
    case smith(SmithAction),formula(Int?)
    case bulk(SaleAction),language(Language)
    case openOrder(Int),cancelOrder
    case viewCard(Int),closeCard,skipDrop
    case albumTab(Int),cardPage(Int),pickCard(Int),toggleCard(Int),starCard(Int)
    case inspectBuff(Int)
    case toggleHunt,drink(Int),category(Bool),quantity(Int),purchase(Int),bind(Int)
    case previewSpell,warp,detailsClose,pickSkill(Int),assignSkill(Int),upgrade,refund
    case hairGroup(Int),hair(Int),tint(Int),camera,album,removePhoto
    case fashion,tryLook(Int),wearLook(Int),tryClass(Int),wearClass(Int),outfit(Int),backToBag
    case previewPose(FittingRoom.Pose),turnPreview,clearPreview
    case job(Int),start,joystick,hit,jump,evade,skill(Int),menu(Screen),resume,zone(Int),map(Int),travel,travelCamp(Int),speak(Int),
         attribute(Int,Int),recommend,best,sell,equip,gear(Int),page(Int),volume(SoundChannel),toggleAudio(SoundChannel),motion,again,next,heroes,off(Int),reset
}
struct Button {
    let action:Action
    let bounds:CGRect
}
// SpriteKit uses points. Fit the menu canvas on the short and long axes,
// then give the field and HUD all the remaining space without stretching.
struct GameViewport:Equatable {
    static let menuHeight=600.0
    let scale,width,height,inset,bottom,top,displayScale:Double
    let tablet,compactBoth:Bool

    init(size:CGSize,side:Double=0,top:Double=0,bottom:Double=0,tablet:Bool=false,displayScale:Double=1,
         compactBoth:Bool=false) {
        // The largest common panel is 966 wide. Leave room for margins,
        // seven menu columns, the minimap and the stats panel on a tablet.
        let available=max(1,size.width-2*side)
        let scale=min(max(1,size.height)/Self.menuHeight,available/(tablet ? 1152:990),
                      max(1,size.height-top-bottom)/554)
        self.scale=scale
        self.displayScale=displayScale
        width=size.width/scale
        height=max(Self.menuHeight,size.height/scale)
        inset=max(16,side/scale+7)
        self.bottom=max(12,bottom/scale)
        self.top=top/scale
        self.tablet=tablet
        self.compactBoth=compactBoth
    }
    var panelOffset:Double {
        let extra=height-Self.menuHeight
        // The 543-high panel already has 27 points of inset at either edge.
        let lower=max(0,bottom-26)
        return ((extra+bottom-top)/2).clamped(lower,min(extra+lower,extra+26-top))
    }
    func gamePoint(_ p:CGPoint)->CGPoint {CGPoint(x:p.x/scale,y:p.y/scale)}
    func viewRect(_ r:CGRect)->CGRect {
        CGRect(x:r.minX*scale,y:(height-r.maxY)*scale,width:r.width*scale,height:r.height*scale)
    }
}

final class Game {
    static let clientBuild=Int(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "") ?? 232
    static let gameTitle=Bundle.main.object(forInfoDictionaryKey:"CFBundleDisplayName") as? String ?? "Astra World"
    var accountPanel:(()->Void)?
    var requestGuestExit:(()->Void)?
    var requestDeletion:(()->Void)?
    var duel:DuelRoom?
    var campDuel:CampDuel?
    let friends=Friends()
    var disbandPrompt:PartyMembership?
    var town=SocialCamp()
    var petView=PetMenu(),petTrail=PetTrail()
    var patches=PatchReader()
    var fetchPatches:((Int,Language,@escaping (PatchPage?)->Void)->Void)?
    var ranking=RankingMenu()
    var fetchRanking:((String,Int,@escaping (RankPage?)->Void)->Void)?
    let saves:Saves
    var entry:NameEntry?
    var needsName=false
    var checkName:((Int,String,@escaping (String?)->Void)->Void)?
    var keyboardEdge=0.0
    var lesson:LessonRun?
    var lessonList=false
    var nextLessonAt=0.0
    var lessonWaitingSince:Double?
    var checkInView=CheckInView()
    var walking:Walking
    var astralTime=0.0,astralShock=0.0
    var b:Battle
    let raidMenu=RaidMenu()
    let paint:Paint
    var last=Screen.field,selected=0,zone=0,location=1,index=0,page=0,chosenSlot:Int?
    var consumables=false,itemPage=0,quantity=1,shopNotice="",shopFromBag=false
    #if DEBUG
    var adminDraft:AdminDraft?
    #endif
    var autoDraft:AutoOptions?,editingSales=false
    var workshop:Workshop?
    var formulaPage:Int?
    var showingTitles=false
    var apFeedback:String?
    var guide=GuideSelection()
    lazy var equipmentBook=EquipmentBook()
    var questView=QuestView()
    var dailyView=DailyView()
    var bagQuantity=1
    var bagRun:BagRun?
    var sale:BatchSale?
    var language:Language
    var words:Bundle
    var ordering:Int?
    var watchPrompt:WatchAction?
    var warpBuying=false
    var orderWarp:((Int,Int,@escaping (Int?)->Void)->Void)?
    var shopReturn:Screen?
    var gemMenu=DiamondMenu()
    var gemResult:DiamondResult?
    var purchaseResult:PurchaseResult?
    let gemStore=DiamondStore()
    var enlargedCard:Int?
    var cardGesture=CardGesture()
    var cardPose:CardPose?
    var groupOpacity=1.0
    var albumTab=0,albumPage=0,cardPick=0
    var skillPress=[Int:SkillPress]()
    var inspectID:Int?,inspectUntil=0.0
    var previewStart:Double?
    var selectedSkill=0,detailOpen=false
    var portraitError=""
    var clearPortraits:(()->Void)?
    var portrait:((Bool)->Void)?
    var hairGroup=0, dressing=false, fitting=FittingRoom()
    var profiles:[Profile?]=[]
    var warmArt:(([Ink])->Void)?
    var cues:((Cue)->Void)?
    var w=1300.0,inset=80.0,bottom=25.0
    private(set) var h=GameViewport.menuHeight
    private(set) var worldPixel=1.0
    private(set) var compactBoth=false
    private(set) var panelOffset=0.0,hudRise=0.0,barOffset=0.0
    private var drawOffset=0.0
    var canvasCenter:Double {h/2-drawOffset}

    func resize(_ viewport:GameViewport) {
        w=viewport.width;h=viewport.height;inset=viewport.inset;bottom=viewport.bottom
        worldPixel=1/(viewport.scale*viewport.displayScale)
        compactBoth=viewport.compactBoth
        panelOffset=viewport.panelOffset
        hudRise=h-GameViewport.menuHeight-viewport.top
        barOffset=viewport.tablet ? viewport.bottom:0
        if viewport.tablet {bottom+=19}
        b.viewWidth=w;b.viewHeight=h
    }
    // Translate complete layers, including their hit boxes, in the same pass.
    func shifted(_ offset:Double,_ body:()->Void) {
        let prior=drawOffset
        drawOffset=offset
        defer {drawOffset=prior}
        body()
    }
    func cover(_ color:Int,_ opacity:Double=1) {
        fill(mid,canvasCenter,w,h,color,opacity)
    }
    let white=0xfffbfa,gold=0xffdb82,blue=0x92dfff,pale=0xc1d4f4,navy=0x111731
    var mid:Double {w/2}
    var right:Double {w-inset}
    var p:Profile {b.p}
    var buttons=[Button]()
    var pressed=[Int:Action]()
    var stick:WalkStick?
    var draw:((Ink,CGImage,CGRect,Double,Double,Bool,Bool)->Void)?
    init(_ root:URL,_ store:Saves = Saves()) {
        let choice=Language(rawValue:store.defaults.string(forKey:Language.preference) ?? "th") ?? .th
        language=choice;words=choice.resources(root)
        paint=Paint(root);saves=store;walking=store.walking()
        selected=store.defaults.integer(forKey:"lastHero").clamped(0,3)
        profiles=(0...3).map{store.load($0)}
        b=Battle(profiles[selected] ?? Profile(job:selected),server:store.bossClock)
        b.screen = .select
        b.audio={ [weak self] value in self?.cues?(value) }
        walking.changed={ [weak self] state in self?.claimWalkRewards(state) }
        gemStore.attach(self)
    }
    func play(_ hero:Int) {
        raidMenu.resetHero()
        petView=PetMenu();petTrail=PetTrail()
        purchaseResult=nil;disbandPrompt=nil;dailyView=DailyView()
        bagRun=nil;bagQuantity=1
        watchPrompt=nil;entry=nil;lesson=nil;lessonList=false;nextLessonAt=0;lessonWaitingSince=nil;keyboardEdge=0
        checkInView=CheckInView()
        var profile=saves.loadOrCreate(hero)
        profile.checkIn=saves.checkIns(for:hero)
        if profile.checkIn==nil,let today=saves.bossClock.estimate.flatMap(EngineerWatch.day(at:)) {
            profile.checkIn=CheckIn(start:today)
        }
        let previousGold=profile.coins,previousGems=profile.walkBag.diamonds
        if !saves.isPractice(hero),let ledger=walking.ledger {profile.receive(ledger,owner:saves.accountID)}
        walking.resetPanel()
        let prizes=profile.migrateBestiary()
        b=Battle(profile,server:saves.bossClock)
        b.warpAllowed={ [weak saves] in (saves?.warpRemaining(hero) ?? 0)>0 }
        friends.beginCharacter(hero)
        b.partyChanged={ [weak self] ally,foe in
            guard let self else {return}
            self.friends.record(ally,foe,self.saves)
            if ally.hp<=0 {self.sendPartyReport()}
        }
        b.cardDrops=prizes
        b.save={ [weak self] value in self?.saves.write(value) }
        b.audio={ [weak self] value in self?.cues?(value) }
        saves.write(b.p);prepareSpells()
        restoreDiamondResult()
        receivedDiamonds(p.walkBag.diamonds-previousGems,job:hero)
        if previousGold<p.coins {b.play(.event(.gold))}
        if prizes.current != nil {b.play(.event(.card))} else {b.play(.tap)}
        if p.points>=5 {b.toast(tr("stats.new",p.points))}
        detailOpen=false;dressing=false;last = .field;selected=hero;clear()
    }
    // Decode spell artwork on entry or when a loadout has changed.
    func prepareSpells() {
        var keys=[Ink]()
        if b.camp==nil {
            for id in b.stage.pair {
                if let art=MonsterArt(rawValue:id) {keys += [.monster(art),.wake(art)]}
            }
        }
        for id in p.mastery.slots where id>=0 {
            guard let spell=p.skill(id).spell else {continue}
            let key=Ink.art("spell\(p.job==3 && id==6 ? 18:spell)")
            let portal=id==9 && p.job==1
            keys.append(portal ? .art("accretion"):key)
            if portal {
                keys += [0x71dfff,0xff67eb,0xd39cff].map{Ink.flare("ray",$0)}
            }
            if id==6 && p.job==1 {keys.append(.art("spellMeteor"))}
            if id==6 && p.job==0 {keys.append(.art("spell0"))}
        }
        for key in keys {_=paint.fetch(key)}
        warmArt?(keys)
    }
    func clear(){stick=nil;resetCardGesture();skillPress.removeAll();inspectID=nil;pressed.removeAll();buttons.removeAll();b.release()}
    // A defeat or stage clear can now interrupt a modal interaction. Discard
    // its controls and drafts so no pending menu action consumes a retry tap.
    private func leaveFieldMenus() {
        workshop=nil;sale=nil;detailOpen=false;chosenSlot=nil;dressing=false
        bagRun=nil;bagQuantity=1;watchPrompt=nil;walking.resetPanel()
        dailyView=DailyView();questView=QuestView();petView=PetMenu()
        autoDraft=nil;lessonList=false;entry=nil;keyboardEdge=0
        #if DEBUG
        adminDraft=nil
        #endif
        showingTitles=false;formulaPage=nil;previewStart=nil;enlargedCard=nil
        disbandPrompt=nil;shopFromBag=false;shopReturn=nil;ordering=nil
        gemMenu=DiamondMenu();raidMenu.confirmingSweep=false
        last = .field;clear()
    }
    func simulate(_ dt:Double) {
        if b.runsWorld && duel==nil {petTrail.advance(b,dt,sound:b.play)}
        if b.screen == .pets {petView.tickFlight(dt,sound:b.play)}
        if b.screen != .select,p.checkIn==nil,b.dailyDay != nil {beginCheckIn()}
        if b.raid != nil {simulateRaid(dt);return}
        if b.screen == .worldBoss {pollRaidMenu()}
        else if b.screen == .field,duel==nil,entry==nil,!b.cardDrops.requiresClose {pollRaidShortcut()}
        updateFriends(dt)
        updateTown(dt)
        if campDuel != nil || !town.mail.isEmpty {updateCampDuel()}
        if campDuel != nil {b.clock+=dt;return}
        if let pending=disbandPrompt,pending != activeParty {disbandPrompt=nil;clear()}
        if bagRun?.finished==false {advanceBagRun()}
        if let duel {duel.tick(dt,width:w)} else {
            // A system sheet owns input until it returns. Ordinary game panels
            // leave the simulation running, including AUTO, buffs and respawns.
            if gemStore.awaitingApple || warpBuying || raidMenu.starting || entry?.checking==true {
                b.clock+=dt;return
            }
            let wasPlaying=b.runsWorld
            b.tick(dt,covered:showingReceipt || disbandPrompt != nil)
            if wasPlaying && (b.screen == .defeat || b.screen == .clear) {
                leaveFieldMenus();return
            }
            // An attack held while approaching a resident must not turn into
            // a conversation or fire on release after the button changes.
            if b.camp != nil,!skillPress.isEmpty,b.nearQA || b.camp?.nearby(b.x,b.y) != nil {
                for (finger,press) in skillPress where press.action == .hit {cancelTouch(finger)}
            }
        }
        if let bench=workshop,let sound=bench.pendingSound,b.clock-bench.started>=Workshop.chargeTime {
            workshop?.pendingSound=nil
            b.play(.event(sound))
        }
    }
    func suspend(temporaryInterruption:Bool=false){
        // iOS temporarily deactivates the scene for Local Network approval.
        // Keep the existing wall-clock deadline, but don't cancel the pairing
        // until the scene actually enters the background.
        if temporaryInterruption,campDuel?.stage == .pairing {clear();return}
        if campDuel != nil {answerCampDuel(false)}
        leaveTown()
        sendPartyReport()
        if let duel {
            duel.control(.controls(0,false));clear();return
        }
        if b.raid != nil {sendRaid("sync");saves.write(p);clear();return}
        if !showingReceipt && disbandPrompt==nil && lesson==nil && b.screen == .field && b.cleared<=0 && !b.cardDrops.requiresClose {b.pauseForInterruption();last = .field}
        if b.screen != .select {saves.write(p)}
        clear()
    }
    func touch(_ id:Int,_ pt:CGPoint?,_ began:Bool=false) {
        guard !gemStore.awaitingApple,b.raid?.countdown==nil else {return}
        if disbandPrompt != nil || campDuel != nil {
            if began,let pt,let button=buttons.first(where:{$0.bounds.contains(pt)}) {act(button.action)}
            return
        }
        if showingReceipt {
            if began,let pt,let hit=buttons.last(where:{$0.bounds.contains(pt)}) {
                act(hit.action)
            }
            return
        }
        if stick?.finger==id {
            if let pt {moveStick(id,pt)}
            else {stick=nil;sync()}
            return
        }
        if duel != nil {duelTouch(id,pt,began);return}
        if entry != nil || lesson != nil || lessonList {
            guard began,let pt,let action=buttons.reversed().first(where:{$0.bounds.contains(pt)})?.action else {return}
            switch action {
            case .tutorial,.saveName,.closeName:act(action)
            default:break
            }
            return
        }
        if case .volume(let channel)=pressed[id] {
            if let pt {adjustVolume(channel,pt.x)}
            else {finishVolume(id,channel,preview:true)}
            return
        }
        if touchCard(id,pt,began) {return}
        guard let pt=pt else {
            let pending=skillPress.removeValue(forKey:id)
            pressed[id]=nil;sync()
            if let press=pending,!press.immediate,b.screen == .field,b.clock-press.began<SkillPress.delay {
                act(press.action)
            }
            return
        }
        let action=buttons.reversed().first{$0.bounds.contains(pt)}?.action
        if b.screen == .more && began && action==nil {act(.resume);return}
        if !began {
            if let press=skillPress[id],action != press.action {cancelTouch(id);return}
            sync();return
        }
        if b.screen == .field && action != inspectID.map(Action.inspectBuff) {inspectID=nil}
        guard let a=action else {return}
        if a == .joystick {
            guard b.screen == .field,b.cleared<=0,!b.cardDrops.requiresClose else {return}
            moveStick(id,pt);return
        }
        if case .volume(let channel)=a {
            pressed[id]=a;adjustVolume(channel,pt.x);return
        }
        if b.screen == .field,let skill=pressedSkill(a) {
            // A touch that began on cooldown must not fire on release, even
            // if the timer expired while the finger was still down.
            guard skill>=0,b.remaining(skill)<=0 else {return}
            let quick=skill==0
            skillPress[id]=SkillPress(action:a,skill:skill,began:b.clock,immediate:quick)
            pressed[id]=a;sync()
            if quick {act(a)}
            return
        }
        pressed[id]=a;sync();act(a)
    }
    func sync() {
        if duel != nil {duelControls();return}
        b.left=stick?.axis == -1;b.right=stick?.axis == 1;b.held=skillPress.values.contains{$0.immediate}
    }
    func act(_ a:Action) {
        if b.raid != nil {
            if b.raid?.countdown != nil {return}
            if b.raid?.closing==true && a != .raid(.leave) {return}
            switch a {
            case .raid,.petBreath,.hit,.jump,.skill,.evade,.drink,.joystick,.toggleHunt,.inspectBuff:break
            default:return
            }
        }
        if b.screen == .worldBoss {
            if raidMenu.starting {return}
            if raidMenu.confirmingSweep {
                if a == .resume || a == .raid(.cancelSweep) {raidAction(.cancelSweep)}
                else if a == .raid(.confirmSweep) {raidAction(.confirmSweep)}
                return
            }
            if raidMenu.receipt != nil {
                if a == .resume || a == .raid(.acknowledge) {raidAction(.acknowledge)}
                return
            }
        }
        if campDuel != nil {
            if case .town(.challenge(let accept))=a {answerCampDuel(accept)}
            return
        }
        guard !warpBuying,!gemStore.awaitingApple else {return}
        if let pending=disbandPrompt {
            guard a == .confirmDisband || a == .cancelDisband || a == .resume else {return}
            disbandPrompt=nil;clear()
            if a == .confirmDisband {disbandParty(pending)}
            else {b.play(.event(.closePage))}
            return
        }
        if showingReceipt {
            if case .diamonds(.rollPage(let n))=a,let result=purchaseResult,
               (0...result.lastPage).contains(n) {
                purchaseResult?.page=n;clear();return
            }
            if a == .diamonds(.acknowledge) {
                if purchaseResult != nil {
                    purchaseResult=nil;clear();b.play(.event(.closePage))
                } else {dismissDiamondResult()}
            }
            return
        }
        if b.screen == .shop,gemMenu.gearIndex != nil || gemMenu.starterReview != nil {
            if a == .resume {diamondAction(.cancel)}
            else if case .diamonds(let action)=a {diamondAction(action)}
            return
        }
        if b.screen == .field && a != .skipDrop && (b.cleared>0 || b.cardDrops.requiresClose) {return}
        if b.screen != .field {
            switch a {
            case .hit,.jump,.evade,.joystick,.skill,.drink,.warp,.toggleHunt:return
            default:break
            }
        }
        // Dispatch the selected shortcut exactly like a field tap, including
        // the field-only checks for friends, the equipment book and PvP.
        if b.screen == .more,case .tutorial(let command)=a,lesson != nil {
            coach(command);return
        }
        if b.screen == .more {
            guard a == .resume || Self.moreItems.contains(where:{$0.action==a}) else {return}
            b.screen = .field;last = .field;clear()
            if a == .resume {b.play(.event(.closePage));return}
        }
        if bagRun != nil {bagRunAction(a);return}
        if case .bagCount(let count)=a {
            guard let source=bagUse,count>0,count<=source.limit(p) else {return}
            bagQuantity=count;clear();b.play(.tap);return
        }
        if petView.opening && b.screen == .bag {
            if a == .pet(.open) {startBagRun(.petBox)}
            if a == .resume || a == .pet(.cancel) {petView.opening=false;bagQuantity=1;clear()}
            return
        }
        if b.screen == .events && walking.exchanging {return}
        if b.screen == .events && walking.consentPrompt {
            switch a {
            case .activity(.sharing(let allowed)):walking.setSharing(allowed)
            case .activity(.cancel),.resume:walking.consentPrompt=false
            default:return
            }
            clear();return
        }
        if b.screen == .events,checkInView.receipt != nil {
            if a == .activity(.closeGift) || a == .resume {
                checkInView.receipt=nil;clear();b.play(.tap)
            }
            return
        }
        if b.screen == .daily {
            switch a {
            case .resume:dailyAction(.back)
            case .daily(let command):dailyAction(command)
            default:break
            }
            return
        }
        let old=b.screen,oldHP=p.maxHP
        let previous=b,depth=windowDepth,coins=p.coins,outer=b.pendingFeedback==nil
        if outer {b.pendingFeedback = .automatic}
        defer {
            if outer {
                let feedback=previous.pendingFeedback
                previous.pendingFeedback=nil
                if feedback == .item {previous.play(.event(.success))}
                else if b===previous && !showingReceipt {
                    let next=windowDepth
                    if coins<p.coins {b.play(.event(.gold))}
                    if next != depth {b.play(.event(next>depth ? .openPage:.closePage))}
                    else if next>0 && old != b.screen {b.play(.event(a == .resume ? .closePage:.openPage))}
                    else if feedback == .tap && coins>=p.coins {b.play(.tap)}
                }
            }
        }
        if watchPrompt != nil {
            if case .watch(let command)=a {watchAction(command)}
            else if a == .resume {watchAction(.cancel)}
            return
        }
        var eventGems=0
        var adjustedAP=false
        var persist=true
        switch a {
        case .petBreath(let kind):
            if b.screen == .field,p.activePet == kind {
                if petTrail.kind != kind {petTrail.advance(b,1.0/120)}
                if let cue=petTrail.breathe() {b.play(cue)}
            } else if b.screen == .pets,!petView.readingStory,petView.sending==nil,petView.receipt==nil,enlargedCard==nil {
                if petView.preview==nil {petAction(.preview(kind))}
                if petView.preview == kind,let cue=petView.breath.start(kind) {b.play(cue)}
            }
            return
        case .raid(let action):raidAction(action);return
        case .menu(.worldBoss):raidAction(.open);return
        case .watch(let command):watchAction(command);return
        case .town(let command):townAction(command);return
        case .friend(let command):friendAction(command);return
        case .disbandParty:
            guard old == .field || old == .friends,let member=activeParty,friends.api != nil else {return}
            disbandPrompt=member;clear();b.play(.event(.openPage));return
        case .cancelDisband,.confirmDisband:return
        case .recallParty:
            guard old == .field,b.camp==nil,b.hp>0,let ally=b.ally,ally.hp>0,
                  friends.expires.map({$0>friends.elapsed}) ?? true else {return}
            ally.recall(b);return
        case .rank(let command):rankingAction(command);return
        case .deleteAccount:
            guard old == .pause,autoDraft==nil,saves.accountID != nil,let requestDeletion else {return}
            clear();b.play(.tap);requestDeletion();return
        case .leaveGuest:
            guard old == .pause,autoDraft==nil,saves.accountID==nil,let requestGuestExit else {return}
            clear();b.play(.tap);requestGuestExit();return
        case .account:
            guard old == .select || (old == .pause && autoDraft==nil && saves.accountID==nil) else {return}
            if old == .pause {saves.write(p)}
            clear();accountPanel?();return
        case .daily(let command):dailyAction(command);return
        case .quest(let action):questAction(action);return
        #if DEBUG
        case .admin(let command):adminAction(command);return
        #endif
        case .duel(let command):duelAction(command);return
        case .smith(let action):smith(action);return
        case .titles:
            guard old == .stats,formulaPage==nil else {return}
            showingTitles=true;clear();b.play(.tap);return
        case .equipTitle(let choice):
            guard old == .stats,showingTitles,choice.unlocked(p) else {return}
            b.p.titleID=choice.rawValue;clear()
        case .formula(let tab):
            guard b.screen == .stats else {return}
            formulaPage=tab;clear();b.play(.tap);return
        case .activity(let command):eventAction(command);return
        case .diamonds(let command):diamondAction(command);return
        case .equipment(let command):
            guard b.screen == .equipmentBook,equipmentBook.select(command) else {return}
            clear();b.play(.tap);return
        case .guide(let command):browse(command);return
        case .autoConfig(let command):editAuto(command);return
        case .bulk(let command):sellBatch(command);return
        case .language(let choice):
            guard old == .pause else {return}
            language=choice;words=choice.resources(paint.root)
            saves.defaults.set(choice.rawValue,forKey:Language.preference);saves.saved?()
            clear();b.play(.tap);return
        case .job(let i):selected=i;persist=false
        case .start:startSelected();return
        case .changeName:renameHero();return
        case .saveName:endName(true);return
        case .closeName:endName(false);return
        case .tutorial(let command):coach(command);return
        case .inspectBuff(let id):
            inspectID=inspectID==id ? nil:id;inspectUntil=b.clock+5;return
        case .skipDrop:
            if old == .field {
                let modal=b.cardDrops.requiresClose
                b.cardDrops.skip()
                if b.cardDrops.current != nil {b.play(.event(.card))}
                if modal || b.cardDrops.requiresClose {clear()} else {resetCardGesture()}
            }
            return
        case .viewCard(let id):
            guard Species.all.indices.contains(id) else {return}
            if old == .album {
                if enlargedCard==nil && albumTab != 2 {cardPick=id}
            } else {
                guard old == .pets,petView.dropCards.contains(id) else {return}
            }
            enlargedCard=id;clear();b.play(.tap);return
        case .closeCard:
            walking.resultCard=nil;enlargedCard=nil;clear();return
        case .albumTab(let tab):
            albumTab=tab;albumPage=0;cardPick=tab==1 ? 25:0;clear();return
        case .cardPage(let next):
            albumPage=next;cardPick=next*10;clear();return
        case .pickCard(let id):
            cardPick=id
            if albumTab==2 {albumTab=id>=25 ? 1:0;albumPage=id>=25 ? 0:id/10}
            clear();return
        case .toggleCard(let id),.starCard(let id):
            guard old == .album else {return}
            let hpRate=b.hp/p.maxHP,mpRate=b.mp/p.maxMP
            if a == .toggleCard(id) {
                guard b.p.book.toggle(id) else {return}
            } else {
                guard b.p.book.upgrade(id) else {return}
                b.play(.up)
            }
            b.hp=p.maxHP*hpRate;b.mp=p.maxMP*mpRate
            clear();saves.write(p);b.play(.tap);return
        case .toggleHunt:
            b.toggleHunt();persist=false
        case .joystick:return // Continuous input is handled by moveStick.
        case .hit:
            guard b.camp?.nearby(b.x,b.y)==nil else {return}
            b.use(-1);return
        case .jump:b.manualMovement();b.jump();return
        case .evade:b.manualMovement();b.evade();return
        case .drink(let row):b.drink(row);return
        case .category(let tab):walking.resetPanel();itemPage=0;consumables=tab;detailOpen=false;clear();persist=false
        case .openOrder(let id):
            guard old == .shop,gemMenu.page == .potions,ordering==nil,
                  p.supplies.counts.indices.contains(id) || ForgeTool(rawValue:id) != nil else {return}
            ordering=id;quantity=1;shopNotice="";clear();persist=false
        case .cancelOrder:ordering=nil;quantity=1;clear();persist=false
        case .quantity(let count):
            guard let id=ordering else {return}
            quantity=count.clamped(1,max(1,p.buyLimit(id,pass:b.warpAllowed())));persist=false
        case .purchase(let id):
            guard old == .shop,gemMenu.page == .potions,ordering==id else {return}
            buyPotion(id,quantity)
            return
        case .bind(let id):
            guard old == .bag,consumables,(0..<Supply.attack).contains(id),p.supplies.counts[id]>0 else {return}
            b.p.supplies.shortcuts[id/3]=id
        case .skill(let n):b.use(n);return
        case .warp:b.warp();clear();return
        case .previewSpell:
            previewStart=previewStart==nil ? b.clock:nil
            buttons.removeAll();persist=false
        case .pickSkill(let id):
            guard p.mastery.ranks.indices.contains(id) || (Skill.card(id) && p.skillRank(id)>0) else {return}
            selectedSkill=id;persist=false
        case .assignSkill(let slot):b.p.bindSkill(selectedSkill,to:slot)
        case .upgrade:b.p.mastery.learn(selectedSkill,base:p.trainingLevel)
        case .refund:b.p.mastery.reset();b.shield=0;b.oathShield=0;b.buffs=Array(repeating:0,count:12);b.queue.removeAll{$0.id>=20}
        case .hairGroup(let index):hairGroup=index;persist=false
        case .hair(let hair):
            guard Appearance.selectable.contains(hair) else {return}
            b.p.appearance.hair=hair
        case .tint(let tone):
            guard p.appearance.canDye,Appearance.dyes.indices.contains(tone) else {return}
            b.p.appearance.tone=tone
            paint.cache=paint.cache.filter {if case .head(let a)=$0.key {return a.tone==tone};return true}
            clearPortraits?()
        case .camera,.album:clear();portrait?(a == .camera);return
        case .removePhoto:changeFace(nil);return
        case .detailsClose:detailOpen=false;clear();return
        case .fashion:
            dressing=true;fitting=FittingRoom()
            if let id=b.foundLook {fitting.select(id)}
            persist=false;clear()
        case .tryLook(let id):
            fitting.select(id);persist=false
        case .outfit(let set):
            fitting.trySet(set);persist=false
        case .previewPose(let pose):
            fitting.pose=pose;fitting.started=b.clock;persist=false
        case .turnPreview:
            fitting.facing *= -1;persist=false
        case .clearPreview:
            fitting.clear();persist=false
        case .tryClass(let tier):
            guard old == .bag,dressing,(0...3).contains(tier) else {return}
            fitting.tryClass(tier);persist=false
        case .wearClass(let tier):
            guard old == .bag,dressing,(0...3).contains(tier),tier<=p.classIndex else {return}
            b.p.looks.classOutfit=tier
            b.p.looks.wearing[2]=nil
            fitting.clear()
        case .wearLook(let id):
            guard p.looks.owned.contains(id) else {return}
            b.p.looks.toggle(id)
            if id%3==2 {fitting.classPreview=nil}
            fitting.items[id%3]=nil;fitting.selected=nil
        case .backToBag:
            dressing=false;persist=false;clear()
        case .menu(.more):
            guard old == .field else {return}
            town.tray=nil;last = .field;b.screen = .more;persist=false
        case .party,.menu(.friends):
            guard old == .field else {return}
            dressing=false;detailOpen=false;portraitError=""
            last=old;b.screen = .friends;persist=false
            openFriends(party:a == .party)
        case .bagCount,.bagResults:return
        case .pet(let action):petAction(action);return
        case .menu(.pets):
            guard old == .field else {return}
            last = .field;b.screen = .pets;persist=false
            petView=PetMenu()
            if saves.bossClock.estimate==nil {saves.bossClock.refresh()}
        case .patch(let command):patchAction(command);return
        case .menu(.patches):
            guard old == .field else {return}
            last = .field;b.screen = .patches;persist=false
            loadPatches(0)
        case .menu(.equipmentBook):
            guard old == .field else {return}
            equipmentBook=EquipmentBook(job:p.job)
            b.screen = .equipmentBook;persist=false
        case .menu(.daily):return
        case .menu(let m):
            dressing=false;detailOpen=false;portraitError=""
            if m == .ranking {
                guard old == .field else {return}
                ranking=RankingMenu()
                refreshRanks()
                persist=false
            }
            if m == .quests {
                guard old == .field else {return}
                questView=QuestView(selected:p.journal.active.last ?? p.classOffer?.id)
            }
            if m == .events {
                guard old == .field else {return}
                beginCheckIn()
                checkInView=CheckInView(calendar:checkInActive)
                walking.open();walking.animateAt=b.clock
                if !saves.isPractice(p.job),let value=walking.ledger {
                    let before=p.walkBag.diamonds
                    b.p.receive(value,owner:saves.accountID)
                    eventGems=p.walkBag.diamonds-before
                }
            }
            if m == .bestiary {guide=GuideSelection(b.stage.pair[0],b.stage.id)}
            if m == .bag {consumables=false;itemPage=0;walking.resetPanel()}
            if m == .album {enlargedCard=nil;albumTab=0;albumPage=0;cardPick=0}
            if m == .shop {shopReturn=nil;gemMenu=DiamondMenu();ordering=nil;shopFromBag=old == .bag;quantity=1;shopNotice=""}
            if m == .skills {selectedSkill=Skill.cardSkills.first{p.skillRank($0)>0 && !p.mastery.slots.contains($0)} ?? 0}
            if m == .studio {fitting=FittingRoom();hairGroup=p.appearance.group}
            if b.screen != .stats && b.screen != .bag && b.screen != .studio && b.screen != .skills {last=b.screen}
            b.screen=m;zone=b.stage.zone;location=b.stage.id;index=0;page=0;chosenSlot=nil
        case .resume:
            // Keep the level-up effect and sound for the return to the field.
            if old == .pets,enlargedCard != nil {enlargedCard=nil;clear();return}
            if old == .pets,petView.readingStory {petView.readingStory=false;clear();return}
            if old == .pets,petView.preview != nil {petView.preview=nil;clear();return}
            if old == .pets && (petView.sending != nil || petView.receipt != nil) {
                petView.sending=nil;petView.receipt=nil;petView.notice=nil;clear();return
            }
            if old == .quests,questView.page == .result,let prior=questView.levelUpFromClass {
                b.applyLevelUp(from:prior,base:true,job:false)
                questView.levelUpFromClass=nil
            }
            if old == .friends {
                if friends.detail != nil {friends.detail=nil;clear();return}
                persist=false
            }
            if old == .ranking {
                if ranking.focus != nil {ranking.focus=nil;clear();return}
                ranking=RankingMenu();persist=false
            }
            if walking.prompt != nil || walking.questBox != nil || walking.resultCard != nil || walking.resultGear != nil {
                walking.resetPanel();clear();return
            }
            if old == .stats,showingTitles {showingTitles=false;clear();b.play(.tap);return}
            if old == .stats,formulaPage != nil {formulaPage=nil;clear();return}
            if old == .bag,workshop != nil {smith(.back);return}
            if autoDraft != nil {autoDraft=nil;clear();return}
            #if DEBUG
            if adminDraft != nil {adminDraft=nil;clear();return}
            #endif
            if old == .patches {patches=PatchReader();b.screen = .field;persist=false}
            else if old == .equipmentBook {b.screen = .field;persist=false}
            else if old == .shop,let back=shopReturn {b.screen=back;shopReturn=nil}
            else if old == .shop && shopFromBag {b.screen = .bag;shopFromBag=false}
            else {b.screen=last;last = .field}
        case .map(let n):location=n;persist=false
        case .zone(let n):zone=n;location=zone*10+1;persist=false
        case .travelCamp(let target):
            guard old == .atlas,b.warpAllowed(),target==zone,p.hasVisitedCamp(target) else {return}
            let first=target*10+1
            b.load(first,visit:CampVisit(origin:first,viaGate:true))
            b.showWarpArrival();last = .field
        case .travel:
            guard old == .atlas,b.warpAllowed(),p.hasVisited(location) else {return}
            b.load(location);last = .field
        case .speak(let i):
            guard old == .field,let city=b.camp,city.nearby(b.x,b.y)==i else {return}
            if i==CityCamp.engineerIndex,let npc=b.nearbyQuestNPC,let q=p.contact(npc) {
                questAction(.meet(q.id));return
            }
            city.speak(i,b.age);b.play(.tap);return
        case .attribute,.recommend,.reset:
            let previous=p
            switch a {
            case .attribute(let i,let count):b.p.raise(i,by:count)
            case .recommend:b.p.recommend()
            default:b.p.attributes=[0,0,0,0]
            }
            adjustedAP=true
            apFeedback=apSummary(previous)
        case .best:b.p.best();chosenSlot=nil
        case .sell:
            guard old == .bag,detailOpen,workshop==nil,chosenSlot==nil,p.bag.indices.contains(index),
                  !p.bag[index].isProtected,!p.bag[index].invested else {return}
            detailOpen=false;clear();b.p.sell(index)
        case .equip:
            detailOpen=false;clear()
            if let s=chosenSlot,let k=p.worn.firstIndex(where:{$0.slot==s}),p.bag.count<Profile.bagLimit {
                let g=b.p.worn.remove(at:k);b.p.bag.insert(g,at:0);index=0;chosenSlot=nil
            } else if chosenSlot==nil { b.p.equip(index) }
        case .gear(let i):
            guard p.bag.indices.contains(i) else {return}
            detailOpen=true;clear();index=i;chosenSlot=nil;persist=false
        case .off(let i):detailOpen=true;clear();chosenSlot=i;persist=false
        case .page(let n):
            page=n.clamped(0,Self.lastGearPage)
            index=page*Self.gearPerPage;chosenSlot=nil;persist=false
        case .volume:return // Sliders use the finger position, not a discrete action.
        case .toggleAudio(let channel):b.p.levels[channel].toggle(channel)
        case .motion:b.p.reduced.toggle()
        case .again:b.load(b.stage.id,visit:b.p.campVisit,secret:b.p.secretVisit);last = .field
        case .next:
            if b.stage.hasNext {
                guard old == .clear,p.hasVisited(b.stage.id+1) else {return}
                b.load(b.stage.id+1)
            }
            else {location=50;zone=4;last = .clear;b.screen = .atlas}
        case .heroes:
            saves.write(p);profiles=(0...3).map{saves.load($0)};b.screen = .select;persist=false
        }
        index=min(index,max(0,p.bag.count-1))
        if old != b.screen {workshop=nil;showingTitles=false;formulaPage=nil;apFeedback=nil;sale=nil;previewStart=nil;clear();if b.screen == .field {prepareSpells()}}
        if persist {
            let newHP=p.maxHP
            // Free AP resets must not be a way to heal between hits.
            if adjustedAP && newHP != oldHP {
                b.hp=min(newHP,(b.hp/oldHP)*newHP)
            } else {
                b.hp=min(newHP,b.hp+max(0,newHP-oldHP))
            }
            b.mp=min(b.mp,p.maxMP)
            saves.write(p)
            receivedDiamonds(eventGems,job:p.job)
        }
        b.play(.tap)
    }
    func send(_ ink:Ink,_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ a:Double=1,_ turn:Double=0,_ flip:Bool=false,_ plus:Bool=false) {
        if a<=0 || width<=0 || height<=0 {return}
        let screenY=y+drawOffset
        if x+width<0 || x-width>w || screenY+height<0 || screenY-height>h {
            // A rotated, narrow effect may still span the screen vertically.
            let radius=(width+height)*0.5
            if turn==0 || x+radius<0 || x-radius>w || screenY+radius<0 || screenY-radius>h {return}
        }
        let opacity=min(1,a*groupOpacity)
        if let pose=cardPose {
            let point=pose.center(x,y)
            draw?(ink,paint.fetch(ink),rect(point.x,point.y+drawOffset,width*pose.scale,height*pose.scale),turn+pose.angle,opacity,flip,plus)
        } else {
            draw?(ink,paint.fetch(ink),rect(x,screenY,width,height),turn,opacity,flip,plus)
        }
    }
    func box(_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ r:Int,_ top:Int,_ base:Int,_ edge:Int = -1,_ a:Double=1) {
        send(.panel(Int(width.rounded()),Int(height.rounded()),r,top,base,edge),x,y,width,height,a)
    }
    func fill(_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ hue:Int,_ a:Double=1) {
        send(.panel(4,4,0,hue,hue,-1),x,y,width,height,a)
    }
    func label(_ text:String,_ x:Double,_ y:Double,_ size:Int,_ color:Int=0xffffff,_ outline:Bool=false,_ maxWidth:Double=999,_ a:Double=1) {
        if text.isEmpty{return}
        let key=Ink.label(text,size,color,outline),im=paint.fetch(key)
        let s=min(0.5,maxWidth/Double(im.width))
        send(key,x,y,Double(im.width)*s,Double(im.height)*s,a)
    }
    func symbol(_ name:String,_ x:Double,_ y:Double,_ size:Double,_ c:Int=0xffffff) {
        send(.glyph(name,c),x,y,size,size)
    }
    func art(_ name:String,_ x:Double,_ y:Double,_ size:Double,_ a:Double=1,_ angle:Double=0,_ flip:Bool=false,_ stretch:Double=1) {
        if name.hasPrefix("look"),let id=Int(name.dropFirst(4)),id%3==1 {
            wingIcon(name,x,y,size,a,angle);return
        }
        let i=paint.fetch(.art(name))
        send(.art(name),x,y,Double(i.width)/Double(i.height)*size*stretch,size,a,angle,flip)
    }
    func light(_ key:String,_ color:Int,_ x:Double,_ y:Double,_ size:Double,_ alpha:Double=1,_ angle:Double=0,_ ratio:Double=1,_ flip:Bool=false,_ plus:Bool=true) {
        send(.flare(key,color),x,y,size,size*ratio,alpha,angle,flip,plus)
    }
    func button(_ a:Action,_ x:Double,_ y:Double,_ width:Double,_ height:Double) {
        buttons.append(Button(action:a,bounds:rect(x,y+drawOffset,width,height)))
    }
    func bar(_ ratio:Double,_ px:Double,_ py:Double,_ width:Double,_ height:Double,_ c:Int) {
        let value=ratio.clamped(0,1)*(width-4)
        box(px,py,width,height,Int(height/2),0x0e1026,0x181833)
        if value>0.1 {
            let cx=px-width/2+2+value/2
            send(.panel(140,14,6,c,c,-1),cx,py,value,height-4)
            fill(cx,py+height*0.19,value*0.96,1.6,white,0.4)
        }
    }
    func render() {
        buttons.removeAll(keepingCapacity:true);b.viewWidth=w;b.viewHeight=h
        if let duel {duelPage(duel);return}
        if let entry {shifted(panelOffset) {namePage(entry)};return}
        if b.screen == .select {shifted(panelOffset) {heroSelect()};return}
        if lessonList {shifted(panelOffset) {tutorialIndex()};return}
        if b.raid==nil && !showingReceipt && disbandPrompt==nil && campDuel==nil {offerLesson()}
        defer {
            if let lesson {spotlight(lesson)}
            shifted(panelOffset) {
                if let campDuel {campDuelPanel(campDuel)}
                if disbandPrompt != nil {disbandPanel()}
                else if let purchaseResult {purchasePanel(purchaseResult)}
                else if showingDiamondResult {diamondResultPanel()}
                if gemStore.awaitingApple {appleWaitPanel()}
            }
        }
        if b.screen == .events {shifted(panelOffset) {eventMenu()};return}
        if b.screen == .stats,formulaPage != nil {shifted(panelOffset) {stats()};return}
        world()
        if b.screen == .field {
            if !b.cardDrops.requiresClose {hud();skillInspection()}
            shifted(panelOffset) {dropShowcase()};return
        }
        shifted(panelOffset) {renderMenu()}
    }
    private func renderMenu() {
        if let run=bagRun {bagResults(run);return}
        if b.screen == .more {moreMenu();return}
        cover(0x0a0b22,0.65)
        switch b.screen {
        case .worldBoss:worldBossMenu()
        case .visitor:visitorPanel()
        case .friends:friendsMenu()
        case .ranking:rankingMenu()
        case .pause:pause()
        case .stats:stats()
        case .skills:skillMenu()
        case .studio:studio()
        case .bag:bag()
        case .shop:shopMenu()
        case .album:
            album()
            if let id=enlargedCard {fullCard(id)}
        case .bestiary:bestiaryMenu()
        case .pets:petMenu()
        case .patches:patchMenu()
        case .equipmentBook:equipmentMenu()
        case .daily:dailyMenu()
        case .quests:questMenu()
        case .atlas:atlas()
        case .defeat,.clear:summary()
        default:break
        }
    }
}
