import Foundation
import CoreGraphics

struct NameEntry {
    let hero:Int,creating:Bool
    var text:String
    var checking=false
    var notice=""
    static let limit=12
    // Keep existing names intact when loading saves or reading another player's identity.
    static let legacyLimit=14
    var clean:String? {Self.validate(text,limit:Self.limit)}
    static func validate(_ text:String,limit:Int)->String? {
        let value=text.trimmingCharacters(in:.whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard (1...limit).contains(value.count),value.utf8.count<=128,
              !value.unicodeScalars.contains(where:{s in
                  s.properties.isBidiControl || s.properties.generalCategory == .control ||
                  s.properties.generalCategory == .lineSeparator || s.properties.generalCategory == .paragraphSeparator
              }),
              value.unicodeScalars.contains(where:{ !$0.properties.isWhitespace && !$0.properties.isDefaultIgnorableCodePoint && !$0.properties.isGraphemeExtend })
        else {return nil}
        return value
    }
}

extension Profile {
    var displayName:String {nickname ?? hero.hero}
}

extension Game {
    func startSelected() {
        guard b.screen == .select,entry==nil else {return}
        if saves.sharedName != nil && !needsName {
            var model=saves.loadOrCreate(selected)
            if model.lessons==nil {
                model.lessons=LessonRecord()
                saves.write(model)
            }
            play(selected);return
        }
        entry=NameEntry(hero:selected,creating:true,text:"",notice:needsName ? tr("name.taken"):"")
        clear()
    }
    func renameHero() {
        guard b.screen == .stats,formulaPage==nil,entry==nil else {return}
        entry=NameEntry(hero:p.job,creating:false,text:p.displayName)
        clear()
    }
    func endName(_ save:Bool) {
        guard let draft=entry,!draft.checking else {return}
        if save,let checkName,let name=draft.clean {
            entry?.checking=true;entry?.notice=""
            clear()
            checkName(draft.hero,name) { [weak self] error in
                guard let self,self.entry?.checking==true else {return}
                self.entry?.checking=false
                if let error {self.entry?.notice=self.tr(error);return}
                self.needsName=false
                self.completeName(true,draft)
            }
            return
        }
        completeName(save,draft)
    }
    private func completeName(_ save:Bool,_ draft:NameEntry) {
        if save {
            guard let name=draft.clean else {return}
            if draft.creating {
                guard b.screen == .select,selected==draft.hero else {return}
                saves.nameHeroes(name)
                var model=saves.loadOrCreate(draft.hero)
                model.nickname=name
                if model.lessons==nil {model.lessons=LessonRecord()}
                saves.write(model)
                profiles=(0...3).map{saves.load($0)}
            } else {
                guard b.screen == .stats,p.job==draft.hero else {return}
                saves.nameHeroes(name)
                b.p.nickname=name
                saves.write(p);profiles=(0...3).map{saves.load($0)}
            }
        }
        entry=nil;keyboardEdge=0;clear()
        if save && draft.creating {play(draft.hero)}
    }

    var nameRect:CGRect {
        if keyboardEdge>90 {
            let gap=600-keyboardEdge
            return rect(mid-69,600-gap*0.51,510,min(77,max(54,gap*0.40)))
        }
        return rect(mid+143,324,464,77)
    }
    func namePage(_ draft:NameEntry) {
        let model=draft.creating ? (profiles[draft.hero] ?? Profile(job:draft.hero)):p
        let accent=model.hero.hue,t=model.reduced ? 0:b.clock
        sky(Stage(41),0.31,true)
        cover(0x110f34,0.58)
        let target=nameRect
        let title=tr(draft.creating ? "name.first":"name.change")
        let valid=draft.clean != nil && !draft.checking
        let showHint=(valid && draft.notice.isEmpty) || draft.text.isEmpty || draft.checking
        let hint=draft.checking ? tr("name.checking"):!draft.notice.isEmpty ? draft.notice:tr(showHint ? "name.hint":"name.invalid",NameEntry.limit)
        let caption=tr(draft.creating ? "name.begin":"name.save")
        let count="\(draft.text.trimmingCharacters(in:.whitespacesAndNewlines).count) / \(NameEntry.limit)"
        if keyboardEdge<=90 {
            let x=mid-263,y=mid+143
            box(mid,298,885,436,34,0x334873,0x13162e,0xffd991)
            box(mid,298,870,421,29,0x243960,0x0d132d,0x596b98)
            box(x,298,306,377,23,0x273d63,0x15152f,0x637aa8)
            light("haze",accent,x,321,355,0.65)
            light("sigil",accent,x,317,250,0.45,t*0.20)
            light("ring",accent,x,218,227,0.86,0,0.17)
            for i in 0...7 {
                let a=Double(i)*0.785+t*0.24
                light("star",i%2==0 ? gold:white,x+120*cos(a),319+112*sin(a),15+5*sin(a*6),0.8,a)
            }
            avatar(model,x-(model.job==0 ? 27:8),218,169)
            label(model.classTitle,x,157,22,gold,true,277)
            label(title,y,436,33,white,true,462)
            label(tr("name.subtitle"),y,392,18,pale,false,460)
            if saves.accountID != nil {
                label(language == .th ? "ชื่อนี้จะแสดงใน Ranking":"This name appears in Ranking",y,226,15,blue,false,444)
            }
            label(hint,y-34,257,17,showHint ? blue:0xff9b96,false,385)
            label(count,y+191,257,16,showHint ? gold:0xff9b96,false,70)
            pill(.closeName,tr("name.back"),y-145,170,150,false,true,60)
            pill(.saveName,caption,y+88,170,267,true,valid,60)
        } else {
            let gap=GameViewport.menuHeight-keyboardEdge,cy=target.midY
            box(mid,GameViewport.menuHeight-gap/2,895,gap-5,17,0x273958,0x0f1832,0x6c8fbc)
            label(title,mid,GameViewport.menuHeight-gap*0.16,20,gold,false,460)
            label(hint+"   •   "+count,mid,GameViewport.menuHeight-gap*0.85,16,showHint ? blue:0xff9b96,false,640)
            pill(.closeName,tr("name.back"),mid-383,cy,99,false,true,51)
            pill(.saveName,caption,mid+310,cy,213,true,valid,56)
        }
        box(target.midX,target.midY,target.width,target.height,17,0x111f3d,0x0e1832,showHint ? gold:0xff9388)
        symbol("pencil",target.minX+31,target.midY,25,gold)
        #if !os(iOS)
        label(draft.text,target.midX+15,target.midY,29,white,false,target.width-110)
        #endif
    }
}

#if os(iOS)
import UIKit
import SpriteKit

// Keep marked text intact for Thai and other composing keyboards. SpriteKit owns
// navigation and validation, UIKit owns the field, caret, selection and paste.
final class NameField:UITextField,UITextFieldDelegate {
    weak var game:Game?
    init(_ game:Game) {
        self.game=game
        super.init(frame:.zero)
        text=game.entry?.text
        accessibilityLabel=game.tr(game.entry?.creating == true ? "name.first":"name.change")
        accessibilityIdentifier="heroName"
        textColor = .white;tintColor = .systemYellow
        keyboardAppearance = .dark;returnKeyType = .done
        autocorrectionType = .no;spellCheckingType = .no
        autocapitalizationType = .none
        adjustsFontSizeToFitWidth=true;minimumFontSize=13
        textAlignment = .center;clearButtonMode = .whileEditing
        delegate=self
        addTarget(self,action:#selector(changed),for:.editingChanged)
    }
    required init?(coder:NSCoder) {fatalError("Programmatic field")}
    @objc private func changed() {
        guard game?.entry?.checking != true else {return}
        game?.entry?.notice=""
        // While composing, prevent a tap on Save from committing an older value.
        // UIKit retains the full composition and will report its committed text.
        guard markedTextRange==nil else {game?.entry?.text="";return}
        let input=text ?? ""
        // Limit the committed string by whole characters, including Thai combining marks.
        // Do not shorten a pre-existing name just because the keyboard was dismissed.
        let trimmed=input.trimmingCharacters(in:.whitespacesAndNewlines)
        let previous=game?.entry?.text ?? ""
        if trimmed.count>NameEntry.limit && input != previous && input.count>=previous.count {
            text=String(trimmed.prefix(NameEntry.limit))
        }
        game?.entry?.text=text ?? ""
    }
    func textFieldDidEndEditing(_ textField:UITextField) {changed()}
    func textFieldShouldReturn(_ textField:UITextField)->Bool {
        changed();resignFirstResponder();return true
    }
}
extension StoryScene {
    func alignNameField(in sk:SKView) {
        guard game.entry != nil else {
            if let field=nameField {
                field.resignFirstResponder();field.removeFromSuperview();nameField=nil
            }
            return
        }
        if nameField==nil {
            let field=NameField(game)
            sk.addSubview(field);nameField=field
        }
        nameField?.isUserInteractionEnabled=game.entry?.checking != true
        let k=sk.keyboardLayoutGuide.layoutFrame
        game.keyboardEdge=k.height>0 ? ((sk.bounds.height-k.minY)/ratio-game.panelOffset).clamped(0,475):0
        let r=game.nameRect.offsetBy(dx:0,dy:game.panelOffset)
        nameField?.frame=viewport.viewRect(CGRect(x:r.minX+54,y:r.minY,width:r.width-71,height:r.height))
        let size=CGFloat(max(17,ratio*29))
        if nameField?.font?.pointSize != size {nameField?.font = .systemFont(ofSize:size,weight:.bold)}
    }
}
#endif
