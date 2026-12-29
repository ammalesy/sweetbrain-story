#if os(iOS)
import SwiftUI
import AuthenticationServices

private struct AppleAccountButton:UIViewRepresentable {
    let signup:Bool
    let action:()->Void
    final class Coordinator:NSObject {
        let action:()->Void
        init(_ action:@escaping ()->Void){self.action=action}
        @objc func tapped(){action()}
    }
    func makeCoordinator()->Coordinator {Coordinator(action)}
    func makeUIView(context:Context)->ASAuthorizationAppleIDButton {
        let button=ASAuthorizationAppleIDButton(type:signup ? .signUp:.signIn,style:.white)
        button.cornerRadius=13
        button.addTarget(context.coordinator,action:#selector(Coordinator.tapped),for:.touchUpInside)
        return button
    }
    func sizeThatFits(_ proposal:ProposedViewSize,uiView:ASAuthorizationAppleIDButton,context:Context)->CGSize? {
        guard let width=proposal.width,width.isFinite else {return nil}
        return CGSize(width:width,height:46)
    }
    func updateUIView(_ uiView:ASAuthorizationAppleIDButton,context:Context){}
}

struct DeletionPanel:View {
    @ObservedObject var model:PlayerAccount
    let choice:AccountClosure
    let confirm:(String)->Void
    @Environment(\.dismiss) private var dismiss
    private final class Entry:ObservableObject { @Published var text="" }
    @StateObject private var entry=Entry()
    @FocusState private var typing:Bool

    private func t(_ th:String,_ en:String)->String {model.t(th,en)}
    var body:some View {
        ZStack {
            Color.black.opacity(0.68).ignoresSafeArea().onTapGesture {typing=false}
            ScrollView {
                VStack(spacing:12) {
                    Label(t("ลบบัญชี","Delete account"),systemImage:"trash")
                        .font(.title3.bold()).foregroundStyle(Color(red:1,green:0.53,blue:0.57))
                    Text(t("เมื่อยืนยันจะออกจากระบบทันที คุณมีเวลา 30 วันเพื่อติดต่อผู้ดูแลขอกู้บัญชี หลังจากนั้นระบบจะลบทุกตัวละคร ไอเทม และเซฟอย่างถาวรในรอบรายวัน",
                           "You’ll be signed out immediately. Contact support within 30 days to recover your account. After that, the next daily cleanup permanently deletes all heroes, items and saves."))
                    if model.linked {
                        Text(t("Apple ID จะถูกปลดจากบัญชีนี้ หากใช้เข้าเกมอีกครั้งจะเริ่มบัญชีใหม่","Your Apple ID will be unlinked. Signing in with it again starts a new account."))
                    }
                    Text(t("กรอก ID นี้เพื่อยืนยัน","Enter this ID to confirm")).font(.subheadline.bold())
                    Text(verbatim:choice.confirmation).font(.system(.body,design:.monospaced).bold())
                        .lineLimit(1).minimumScaleFactor(0.62).textSelection(.enabled).foregroundStyle(.yellow)
                    TextField("ID",text:$entry.text).keyboardType(.asciiCapable).autocorrectionDisabled()
                        .textInputAutocapitalization(.never).focused($typing).submitLabel(.done).onSubmit {typing=false}
                        .multilineTextAlignment(.center).padding(10).background(.black.opacity(0.42),in:RoundedRectangle(cornerRadius:10))
                        .accessibilityIdentifier("account.confirmID").onChange(of:entry.text){_ in model.notice=""}
                    if !model.notice.isEmpty {Text(model.notice).foregroundStyle(.yellow)}
                    else if !entry.text.isEmpty && !choice.matches(entry.text) {
                        Text(t("ID ไม่ตรงกับบัญชีนี้","ID does not match.")).foregroundStyle(.orange)
                    }
                    HStack {
                        SwiftUI.Button(t("ยกเลิก","Cancel")){dismiss()}.frame(maxWidth:.infinity,minHeight:44)
                        SwiftUI.Button {typing=false;confirm(entry.text)} label:{
                            HStack {if model.busy {ProgressView().tint(.white)}
                                Text(t("ยืนยันลบบัญชี","Confirm deletion")).bold()
                            }.frame(maxWidth:.infinity,minHeight:44)
                                .background(Color(red:0.74,green:0.10,blue:0.18),in:RoundedRectangle(cornerRadius:12))
                        }.disabled(!choice.matches(entry.text)).opacity(choice.matches(entry.text) ? 1:0.44)
                            .accessibilityIdentifier("account.confirmDeletion")
                    }
                }.disabled(model.busy).padding(20)
            }.frame(maxWidth:448,maxHeight:model.linked ? 418:375)
                .background(Color(red:0.09,green:0.14,blue:0.26),in:RoundedRectangle(cornerRadius:21))
                .overlay(RoundedRectangle(cornerRadius:21).stroke(.white.opacity(0.3)))
                .padding(.vertical,10).font(.subheadline).multilineTextAlignment(.center)
                .scrollDismissesKeyboard(.interactively)
        }.foregroundStyle(.white).preferredColorScheme(.dark)
    }
}

struct AccountView:View {
    @ObservedObject var model:PlayerAccount
    private final class FormState:ObservableObject {
        @Published var signup=false
        @Published var name=""
        @Published var password=""
        @Published var confirm=""
        @Published var validation=""
        @Published var replacement=""
    }
    @StateObject private var form=FormState()
    @FocusState private var focus:Input?
    private enum Input:Hashable {case name,password,confirm}
    private let ink=Color(red:0.06,green:0.08,blue:0.20)
    private let gold=Color(red:1,green:0.87,blue:0.57)
    private let frost=Color(red:0.79,green:0.88,blue:1)
    private func t(_ th:String,_ en:String)->String {model.t(th,en)}
    private var account:Bool {model.inMenu && model.signedIn && !model.conflict}
    private var title:String {
        if model.resettingPassword {return t("เปลี่ยนรหัสผ่าน","Change password")}
        if model.addingCredentials {return t("ตั้งรหัสผ่าน","Set password")}
        if account {return t("บัญชีของฉัน","My account")}
        return form.signup ? t("สร้างบัญชี","Create account"):t("เข้าสู่ระบบ","Sign in")
    }
    private static let background:UIImage?={
        guard let file=Bundle.main.url(forResource:"vista12",withExtension:"png",subdirectory:"Art") else {return nil}
        return UIImage(contentsOfFile:file.path)
    }()
    var body:some View {
        Group {
            if model.canResume && !model.inMenu {returningPlayer}
            else {accountForm}
        }
        .alert(t("สถานะการลบบัญชี","Account deletion"),isPresented:Binding(
            get:{!model.deletionNotice.isEmpty && !model.inMenu},set:{if !$0 {model.deletionNotice=""}})){
            SwiftUI.Button(t("ตกลง","OK")){model.deletionNotice=""}
        } message:{Text(model.deletionNotice)}
        .overlay(alignment:.bottomLeading) {
            if !model.inMenu && focus==nil {
                Text(verbatim:model.versionText)
                    .font(.system(size:12,weight:.semibold,design:.rounded).monospacedDigit())
                    .foregroundStyle(frost)
                    .shadow(color:ink,radius:2,y:1)
                    .padding(.leading,16).padding(.bottom,10)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("account.version")
            }
        }
        .onAppear {if model.linkingGuest {form.signup=true}}
        .background {
            ZStack {
                ink
                if let image=Self.background { Image(uiImage:image).resizable().scaledToFill() }
                LinearGradient(colors:[ink.opacity(0.1),ink.opacity(0.30),ink.opacity(0.85)],startPoint:.top,endPoint:.bottom)
            }.ignoresSafeArea().ignoresSafeArea(.keyboard)
        }
        .foregroundStyle(.white).tint(gold).preferredColorScheme(.dark)
        .alert(t("พบสองเซฟ","Choose your save"),isPresented:$model.conflict){
            SwiftUI.Button(t("ใช้เซฟออนไลน์","Use cloud save")){model.choose(cloud:true)}
            SwiftUI.Button(t("ใช้เซฟในเครื่อง","Keep local save"),role:.destructive){model.choose()}
            SwiftUI.Button(t("ยกเลิก","Cancel"),role:.cancel){model.cancelChoice()}
        } message:{Text(t("มีการเล่นจากอีกเครื่อง เลือกเซฟที่จะใช้แทนอีกชุด","Progress changed on another device. The selected save will replace the other one."))}
    }
    private var returningPlayer:some View {
        VStack(spacing:14) {
            HStack(spacing:12) {
                Image(systemName:"sparkle").font(.title2)
                Text("Astra World").font(.system(size:54,weight:.black,design:.rounded))
                    .minimumScaleFactor(0.65).lineLimit(1)
                Image(systemName:"sparkle").font(.title2)
            }
            .foregroundStyle(Color(red:1,green:0.94,blue:0.77)).shadow(color:ink,radius:4,y:3)
            HStack {line;Image(systemName:"diamond.fill").font(.system(size:8));line}
                .foregroundStyle(gold).frame(maxWidth:240)
            VStack(spacing:12) {
                if !model.notice.isEmpty {
                    Text(model.notice).font(.subheadline).foregroundStyle(gold)
                        .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                }
                primary(t("เริ่มเกม","Start Game")){model.resume()}
                    .accessibilityIdentifier("account.startGame")
                    .overlay(alignment:.trailing) {
                        if model.busy {ProgressView().tint(ink).padding(.trailing,16)}
                    }
            }
            .padding(16).frame(maxWidth:332)
            .background(ink.opacity(0.83),in:RoundedRectangle(cornerRadius:23))
            .overlay(RoundedRectangle(cornerRadius:23).stroke(gold.opacity(0.8),lineWidth:1.5))
            .shadow(color:.black.opacity(0.36),radius:10,y:5)
        }
        .padding(.horizontal,20).frame(maxWidth:.infinity,maxHeight:.infinity)
        .overlay(alignment:.topTrailing) {
            SwiftUI.Button {model.logoutSavedSession()} label:{
                Image(systemName:"rectangle.portrait.and.arrow.right")
                    .font(.system(size:20,weight:.bold)).foregroundStyle(.white)
                    .frame(width:46,height:46)
                    .background(LinearGradient(colors:[Color(red:0.94,green:0.27,blue:0.29),
                                                       Color(red:0.68,green:0.06,blue:0.16)],
                                               startPoint:.top,endPoint:.bottom),in:Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.68),lineWidth:1.5))
                    .shadow(color:ink.opacity(0.55),radius:4,y:2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.returningGuest ? t("ออกจากการเยี่ยมชม","Exit guest mode"):t("ออกจากระบบ","Logout"))
            .accessibilityIdentifier("account.logout")
            .padding(.top,12).padding(.trailing,16)
        }
        .disabled(model.busy)
    }
    private var accountForm:some View {
        GeometryReader { geo in
            let height=geo.size.height
            let width=min(370,geo.size.width*0.51)
            HStack(spacing:18){
                VStack(spacing:9){
                    Spacer(minLength:4)
                    HStack(spacing:10) {
                        Image(systemName:"sparkle").font(.title3)
                        Text("Astra World").font(.system(size:52,weight:.black,design:.rounded))
                            .minimumScaleFactor(0.44).lineLimit(1).layoutPriority(1)
                        Image(systemName:"sparkle").font(.title3)
                    }.foregroundStyle(Color(red:1,green:0.94,blue:0.77)).shadow(color:ink,radius:4,y:3)
                    HStack {line;Image(systemName:"diamond.fill").font(.system(size:8));line}
                        .foregroundStyle(gold).frame(maxWidth:220)
                    if height>220 {
                        Text(account ? model.accountName:t("เลือกเส้นทางของคุณ","Choose your path"))
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.75).shadow(radius:3)
                    }
                    Spacer(minLength:4)
                    if !model.inMenu {
                        SwiftUI.Button {focus=nil;model.guest()} label:{
                            Label(t("เล่นแบบผู้เยี่ยมชม","Play as guest"),systemImage:"person.crop.circle")
                                .font(.subheadline.bold()).padding(.horizontal,16).frame(minHeight:44)
                                .background(ink.opacity(0.78),in:Capsule())
                                .overlay(Capsule().stroke(frost.opacity(0.55)))
                        }
                    } else {
                        SwiftUI.Button {model.back()} label:{
                            Label(t("กลับ","Back"),systemImage:"chevron.left")
                                .font(.subheadline.bold()).padding(.horizontal,16).frame(minHeight:44)
                                .background(ink.opacity(0.8),in:Capsule())
                        }
                    }
                    HStack(spacing:12) {
                        Link(t("ความเป็นส่วนตัว","Privacy"),destination:AstraWeb.home)
                        Text("✦").foregroundStyle(gold)
                        Link(t("ช่วยเหลือ","Support"),destination:URL(string:"https://ammalesy.github.io/astra-world/")!)
                    }.font(.footnote.weight(.medium)).shadow(color:.black,radius:2).frame(minHeight:32)
                }
                .padding(.bottom,model.inMenu || focus != nil ? 0:26)
                .frame(maxWidth:.infinity).contentShape(Rectangle()).onTapGesture {focus=nil}
                ScrollViewReader { proxy in
                    ScrollView(.vertical,showsIndicators:false) {
                        VStack(spacing:height>360 ? 10:7) {
                            HStack {
                                Text(model.linkingGuest && !model.resettingPassword ? t("เชื่อมบัญชี","Link account"):title).font(.system(size:22,weight:.bold)).foregroundStyle(gold)
                                Spacer()
                                if model.busy {ProgressView().tint(.white)}
                                else if model.resettingPassword {
                                    SwiftUI.Button(t("ยกเลิก","Cancel")){
                                        model.resettingPassword=false;model.notice="";form.validation=""
                                        form.replacement="";form.password="";form.confirm="";focus=nil
                                    }
                                } else if model.addingCredentials {
                                    SwiftUI.Button(t("ยกเลิก","Cancel")) {
                                        model.addingCredentials=false;form.signup=false;form.validation=""
                                        form.password="";form.confirm="";focus=nil
                                    }
                                } else if !account {
                                    SwiftUI.Button(form.signup ? t("เข้าสู่ระบบ","Sign in"):t("สมัครสมาชิก","Sign up")){
                                        form.signup.toggle();form.validation="";model.notice="";form.password="";form.confirm="";focus=nil
                                    }.font(.subheadline.bold()).foregroundStyle(frost).frame(minHeight:34)
                                }
                            }
                            if !form.validation.isEmpty || !model.notice.isEmpty {
                                Text(form.validation.isEmpty ? model.notice:form.validation)
                                    .font(.footnote.weight(.medium)).foregroundStyle(gold).fixedSize(horizontal:false,vertical:true)
                            }
                            if account && !model.addingCredentials {management} else {credentials}
                        }.frame(maxWidth:.infinity).padding(.horizontal,16).padding(.vertical,12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of:focus){input in if let input {withAnimation{proxy.scrollTo(input,anchor:.center)}}}
                }
                .frame(width:width,height:max(95,min(height-14,model.linkingGuest ? 498:form.signup ? 437:account ? 356:392)))
                .background(LinearGradient(colors:[Color(red:0.14,green:0.20,blue:0.39).opacity(0.98),ink.opacity(0.98)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:23))
                .overlay(RoundedRectangle(cornerRadius:23).stroke(gold.opacity(0.8),lineWidth:1.5))
                .shadow(color:.black.opacity(0.36),radius:10,y:5)
            }
            .padding(.horizontal,max(12,geo.size.width*0.035)).frame(width:geo.size.width,height:geo.size.height)
            .disabled(model.busy)
        }
    }
    private var line:some View {Rectangle().frame(height:1)}
    private func input<V:View>(_ icon:String,_ kind:Input,@ViewBuilder _ text:()->V)->some View {
        HStack(spacing:10) {
            Image(systemName:icon).font(.system(size:15)).foregroundStyle(frost).frame(width:19)
            text().focused($focus,equals:kind).font(.system(size:16))
        }.padding(.horizontal,12).frame(height:44)
            .background(ink.opacity(0.78),in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).stroke(focus==kind ? gold:frost.opacity(0.27)))
            .id(kind)
    }
    private func primary(_ label:String,_ callback:@escaping ()->Void)->some View {
        SwiftUI.Button(action:callback) {
            Text(label).font(.headline).foregroundStyle(ink)
                .frame(maxWidth:.infinity,minHeight:46)
                .background(LinearGradient(colors:[Color(red:1,green:0.93,blue:0.69),Color(red:1,green:0.71,blue:0.29)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:13))
        }
    }
    private var appleButton:some View {
        AppleAccountButton(signup:form.signup,action:{focus=nil;form.validation="";model.apple()})
            .id(form.signup).frame(maxWidth:.infinity).frame(height:46)
    }
    @ViewBuilder private var credentials:some View {
        if model.linkingGuest && !model.resettingPassword {
            Text(t("ย้ายตัวละคร ไอเท็ม และเพชรทั้งหมดไปบัญชีว่างได้ครั้งเดียว เมื่อสำเร็จ เซฟผู้เยี่ยมชมจะถูกลบจากเครื่อง",
                   "Move all heroes, items and diamonds once to an empty account. The guest save is removed after the transfer succeeds."))
                .font(.caption).foregroundStyle(frost).fixedSize(horizontal:false,vertical:true)
            appleButton
            HStack {line;Text(t("หรือใช้ชื่อผู้ใช้และรหัสผ่าน","or use a username and password")).font(.caption);line}
                .foregroundStyle(frost.opacity(0.82))
        }
        input("person",.name){
            TextField(t("ชื่อผู้ใช้","Username"),text:$form.name)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                .textContentType(.username).submitLabel(.next).onSubmit{focus = .password}
        }
        input("lock",.password){
            SecureField(model.resettingPassword ? t("รหัสชั่วคราว","Temporary password"):t("รหัสผ่าน","Password"),text:$form.password)
                .textContentType(form.signup ? .newPassword:.password)
                .submitLabel(form.signup ? .next:.go).onSubmit{if form.signup {focus = .confirm}else if !model.resettingPassword {submit()}}
        }
        if model.resettingPassword {
            SecureField(t("รหัสผ่านใหม่ 12–128 ตัว","New password (12–128 characters)"),text:$form.replacement)
                .textContentType(.newPassword).padding(12).background(ink,in:RoundedRectangle(cornerRadius:12))
        }
        if form.signup || model.resettingPassword {
            input("checkmark.shield",.confirm) {
                SecureField(t("ยืนยันรหัสผ่าน","Confirm password"),text:$form.confirm)
                    .textContentType(.newPassword).submitLabel(.go).onSubmit{submit()}
            }
            Text(t("ชื่อ 4–24 ตัว (A–Z, 0–9, _) • รหัสผ่าน 12–128 ตัว","Username 4–24 (A–Z, 0–9, _) • Password 12–128"))
                .font(.caption).foregroundStyle(frost)
        }
        primary(model.linkingGuest && !model.resettingPassword
            ? (form.signup ? t("สมัครและเชื่อมบัญชี","Create and link account"):t("เชื่อมกับบัญชีเดิม","Link existing account"))
            : title,submit)
        if !model.linkingGuest && !model.addingCredentials && !model.resettingPassword {
        HStack {line;Text(t("หรือ","or")).font(.caption).fixedSize();line}.foregroundStyle(frost.opacity(0.72))
        appleButton
        Text(t("มีบัญชีเดิม? เข้าด้วยรหัสผ่านก่อน แล้วเชื่อม Apple ที่เมนูบัญชี","Already registered? Sign in with your password first, then link Apple under Account."))
            .font(.caption).foregroundStyle(frost).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func submit(){
        let user=form.name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard user.range(of:"^[A-Za-z0-9_]{4,24}$",options:.regularExpression) != nil,
              (12...128).contains(form.password.utf16.count),!form.password.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            form.validation=t("ชื่อผู้ใช้ 4–24 ตัว (A–Z, 0–9, _) รหัสผ่าน 12–128 ตัว","Use 4–24 letters, numbers or _ and a 12–128 character password.");return
        }
        if model.resettingPassword {
            guard (12...128).contains(form.replacement.utf16.count),form.replacement==form.confirm,
                  form.replacement != form.password,!form.replacement.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                form.validation=t("กรอกรหัสใหม่ 12–128 ตัวให้ตรงกันและต่างจากรหัสชั่วคราว","Enter the same new password twice. It must differ from the temporary password.")
                return
            }
            form.validation="";focus=nil
            model.password(user,form.password,register:false,replacement:form.replacement)
            form.password="";form.replacement="";form.confirm=""
            return
        }
        guard !form.signup || form.password==form.confirm else {form.validation=t("รหัสผ่านไม่ตรงกัน","Passwords do not match.");return}
        form.validation="";focus=nil
        if model.addingCredentials {model.addPassword(user,form.password)}
        else {model.password(user,form.password,register:form.signup)}
        form.password="";form.confirm=""
    }
    @ViewBuilder private var management:some View {
        HStack {
            Label(model.syncText,systemImage:"icloud")
            Spacer()
            SwiftUI.Button(t("ซิงก์ตอนนี้","Sync now")){model.flush()}.foregroundStyle(gold)
        }.font(.footnote.bold()).frame(minHeight:36)
        if model.needsCredentials {
            SwiftUI.Button(t("เพิ่มชื่อผู้ใช้และรหัสผ่าน","Add username and password")){
                form.signup=true;model.addingCredentials=true;model.notice="";form.validation=""
            }.frame(minHeight:44).foregroundStyle(gold)
        }
        if model.linked {
            Label(t("เชื่อม Apple แล้ว","Apple Account linked"),systemImage:"checkmark.seal.fill").foregroundStyle(frost).frame(height:44)
        } else {
            Text(t("เชื่อม Apple กับบัญชีนี้","Link Apple to this player")).font(.subheadline)
            appleButton
        }
        primary(t("ออกจากระบบ","Sign out")){model.signOut()}
    }
}
#endif
