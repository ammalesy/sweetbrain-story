import Foundation

struct DropSale:Codable,Equatable {
    enum Scope:Int,Codable,CaseIterable {case off,hunting,always}
    var scope=Scope.off
    var filter=GearFilter()
    func sells(_ gear:Gear,hunting:Bool)->Bool {
        (scope == .always || (scope == .hunting && hunting)) && filter.matches(gear)
    }
}

struct AutoOptions:Codable,Equatable {
    var hp=50,mp=50
    var walk=true,skills=true
    var dropSale:DropSale?
    var valid:Bool {(0...100).contains(hp) && (0...100).contains(mp) && (dropSale?.filter.valid ?? true)}
}

enum AutoCommand:Equatable {
    case open,adjust(Int,Int),walk,skills,reset,apply
    case sales,scope(DropSale.Scope),criteria(SaleAction)
}

extension Game {
    func editAuto(_ command:AutoCommand) {
        guard b.screen == .pause else {return}
        if command == .open {
            editingSales=false;autoDraft=p.autoOptions;clear();b.play(.tap);return
        }
        guard var next=autoDraft else {return}
        switch command {
        case .open:return
        case .adjust(let row,let by):
            guard [1,-1,10,-10].contains(by) else {return}
            if row==0 {next.hp=(next.hp+by).clamped(0,100)}
            if row==1 {next.mp=(next.mp+by).clamped(0,100)}
        case .walk:next.walk.toggle()
        case .skills:next.skills.toggle()
        case .sales:editingSales.toggle()
        case .scope(let scope):
            var rule=next.dropSale ?? DropSale()
            rule.scope=scope;next.dropSale=rule
        case .criteria(let change):
            var rule=next.dropSale ?? DropSale()
            rule.filter.change(change);next.dropSale=rule
        case .reset:next=AutoOptions()
        case .apply:
            b.configureAuto(next);saves.write(p)
            autoDraft=nil;clear();b.play(.tap);return
        }
        autoDraft=next;clear();b.play(.tap)
    }

    func autoMenu(_ options:AutoOptions) {
        let rule=options.dropSale ?? DropSale()
        frame(tr("auto.title"),"")
        let on=rule.scope != .off
        pill(.autoConfig(.sales),tr(editingSales ? "auto.controls":"auto.sales")+(editingSales ? "":"  •  "+tr(on ? "auto.on":"auto.off")),mid+231,519,282,on && !editingSales,true,48)
        label(tr(editingSales ? "auto.sales":"auto.hint"),mid-86,518,17,pale,false,312)
        if editingSales {saleOptions(rule)} else {huntOptions(options)}
        pill(.autoConfig(.reset),tr("auto.reset"),mid-292,89,240,false,true,50)
        pill(.resume,tr("auto.cancel"),mid,89,224,false,true,50)
        pill(.autoConfig(.apply),tr("auto.save"),mid+292,89,240,true,true,50)
    }
    private func saleOptions(_ rule:DropSale) {
        func choice(_ i:Int)->String {tr(["auto.noStar","sell.star","sell.all"][i])}
        for scope in DropSale.Scope.allCases {
            let i=scope.rawValue,x=mid+Double(i-1)*296
            pill(.autoConfig(.scope(scope)),tr(["auto.off","auto.hunting","auto.always"][i]),x,423,279,scope==rule.scope,true,51)
        }
        levelRange(rule.filter,342){.autoConfig(.criteria($0))}
        for i in 0...2 {
            let x=mid+Double(i-1)*296
            pill(.autoConfig(.criteria(.filter(i))),(i==1 ? "★  ":"")+choice(i),x,261,279,i==rule.filter.mode,true,51)
        }
        let on=rule.scope != .off
        box(mid,180,868,81,17,0x253858,0x111932,on ? 0xf6c871:0x576991)
        let summary=on ? tr("auto.saleRule",rule.filter.low,rule.filter.high,choice(rule.filter.mode)):tr("auto.saleOff")
        label(summary,mid,196,20,on ? gold:white,false,831)
        label(tr("auto.saleHint"),mid,163,17,pale,false,830)
    }
    private func huntOptions(_ options:AutoOptions) {
        for i in 0...1 {
            let y=411.0-Double(i)*106,hp=i==0
            let value=hp ? options.hp:options.mp
            let tint=hp ? 0xff91a8:0x82ddff
            box(mid,y,870,92,18,0x304169,0x111932,0x506797)
            light("haze",tint,mid-382,y,108,0.43)
            art("potion\(p.supplies.shortcuts[i])",mid-382,y,67)
            label(tr(hp ? "auto.hp":"auto.mp"),mid-220,y+17,19,white,false,205)
            bar(Double(value)/100,mid-317,y-15,194,15,hp ? 0xff527d:0x3abdf8)
            label(value==0 ? tr("auto.off"):"\(value)%",mid+156,y,28,value==0 ? pale:tint,false,105)
            for (j,n) in [-10,-1,1,10].enumerated() {
                let dx=[-41.0,42,272,355][j]
                pill(.autoConfig(.adjust(i,n)),n>0 ? "+\(n)":"\(n)",mid+dx,y,74,false,n>0 ? value<100:value>0,53)
            }
        }
        for i in 0...1 {
            let walk=i==0,on=walk ? options.walk:options.skills,x=mid+(walk ? -222.0:222)
            let command:AutoCommand=walk ? .walk:.skills
            box(x,192,425,91,17,on ? 0x2c535f:0x303859,0x131931,on ? 0x61e3cb:0x69789e)
            menuArt(walk ? 11:5,x-161,192,57)
            label(tr(walk ? "auto.walk":"auto.skills"),x-39,208,20,white,false,184)
            label(tr(walk ? "auto.moveNote":"auto.skillNote"),x-39,178,15,pale,false,184)
            box(x+132,192,118,48,24,on ? 0x6df4cf:0x475373,on ? 0x23ac93:0x25314c,on ? 0xbeffed:0x94a4ce)
            let sign=on ? 1.0:-1.0
            box(x+132+sign*34,192,36,36,18,0xffffff,0xd3e3fb)
            label(tr(on ? "auto.on":"auto.off"),x+132-sign*17,192,17,on ? navy:white,false,65)
            button(.autoConfig(command),x,192,425,91)
        }
    }
}
