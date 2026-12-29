import Foundation

extension Game {
    func atlas(){
        let st=Stage(location)
        let range=MonsterIndex.current?.zones[zone] ?? ((zone*20+1)...(zone*20+20))
        frame("แผนที่โลก","\(st.area)   •   เลเวล \(range.lowerBound)–\(range.upperBound)")
        for i in 0..<5 {
            let x=mid+Double(i-2)*174
            pill(.zone(i),Stage.chapters[i],x,430,161,i==zone)
        }
        let campX=mid-387,here=b.camp?.zone==zone,visited=p.hasVisitedCamp(zone)
        let pass=b.warpAllowed(),openCamp=visited && pass
        let tint=openCamp ? 0x93fff3:0x9baac7
        box(campX,347,88,66,16,openCamp ? 0x246370:0x34425f,openCamp ? 0x103547:0x162039,
            here ? gold:openCamp ? 0x70dcd5:0x546882)
        symbol(openCamp ? "tent.fill":"lock.fill",campX,359,23,here ? gold:tint)
        label(tr("camp.gate"),campX,334,17,here ? gold:tint,false,77)
        if here {symbol("diamond.fill",campX,311,13,gold)}
        if visited {button(pass ? .travelCamp(zone):.diamonds(.offerWarp),campX,347,94,75)}
        for i in 0..<10 {
            let n=zone*10+i+1,x=mid-299+Double(i)*77.5
            let pick=n==location,open=p.hasVisited(n)
            let c=Stage(n).boss != nil ? 0xff7f96:pick ? gold:0x8eabd2
            box(x,347,67,66,16,pick ? 0x995e54:0x34486a,pick ? 0x693444:0x14203b,c,open || pick ? 1:0.65)
            label(String(format:"%02d",n),x,351,23,c)
            if !open {symbol("lock.fill",x,328,13,pale)}
            if b.camp==nil && n==b.stage.id {symbol("diamond.fill",x,311,13,gold)}
            button(.map(n),x,347,75,75)
        }
        let cx=mid-224
        box(cx,218,415,147,15,0x334674,0x0f1429,0x6984b1)
        send(.art(st.backdrop),cx,218,400,131)
        fill(cx,218,400,131,0x0a1436,0.29)
        label(st.name,cx,235,27,white,true)
        var levels=st.pair.enumerated().map{MonsterIndex.current?.row($1,st.id)?.level ?? st.levels[$0]}
        if let id=st.boss {levels.append(MonsterIndex.current?.row(id,st.id)?.level ?? st.id*2)}
        levels.sort()
        label("Lv. \(levels[0]) – \(levels[1])",cx,204,20,gold,true)
        label("\(Int(st.width)) × \(Int(st.summit))   •   \(st.platforms.count) แท่น",cx,171,17,white,true)
        var foes=st.pair
        if let boss=st.boss {foes.append(boss)}
        for (n,id) in foes.enumerated() {
            let x=mid+221+(Double(n)-Double(foes.count-1)/2)*151,f=Species.all[id]
            art("foe\(id)_0",x,252,id>=25 ? 91:76)
            let level=id>=25 ? st.id*2:st.levels[n]
            let hp=Foe.maxHealth(species:id,level:level)
            label((id>=25 ? "♛ ":"")+f.name,x,191,17,id>=25 ? 0xff8f9e:white,false,147)
            label("HP \(hp.formatted())",x,168,16,id>=25 ? 0xffad99:gold,true,139)
            label(id>=25 ? "BOSS":f.style.single.name,x,146,14,pale)
            symbol("plus.magnifyingglass",x+49,282,23,white)
            button(.guide(.entry(id)),x,219,148,164)
        }
        let open=p.hasVisited(location)
        label(tr("atlas.visited",p.visitedFields.count),cx,106,18,pale,false,400)
        send(.art("engineerPass"),cx-112,77,36,24)
        label(warpStatus,cx+18,77,16,pass ? 0x91f6dd:gold,false,225)
        if open && !pass {warpShopButton(mid+221,90,335)}
        else {pill(.travel,tr(open ? "atlas.travel":"atlas.unvisited"),mid+221,90,335,true,open)}
    }
}
