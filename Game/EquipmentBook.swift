import Foundation

enum EquipmentAction:Equatable {
    case group(Bool),page(Int),entry(Int),slot(Int),weapon(Int),source(Int)
}

struct EquipmentBook {
    struct Entry {
        let level:Int,boss:Int?
        let pieces:[[GearPreview]]
        init(_ level:Int,_ boss:Int?=nil) {
            self.level=level;self.boss=boss
            pieces=GearPreview.pieces(level:level,boss:boss)
        }
    }
    struct Source {
        let id:Int,maps:String
    }
    // Loot bands do not depend on the player or the current monster catalog.
    // Only the source list changes when the server sends a revised catalog.
    static let regular=Set((1...100).map(Gear.equipmentLevel)).sorted().map{Entry($0)}
    static let bosses=Species.bosses.map{Entry(Gear.bossLevel($0),$0)}
    static let weapons=["equipment.sword","equipment.staff","equipment.bow","equipment.daggers"]
    static let pageSize=6
    private(set) var boss=false,index=0,slot=0,job:Int,source=0
    private(set) var sources:[Source]=[]
    var entries:[Entry] {boss ? Self.bosses:Self.regular}
    var entry:Entry {entries[index]}
    var page:Int {index/Self.pageSize}
    var pages:Int {(entries.count+Self.pageSize-1)/Self.pageSize}
    var visible:Range<Int> {page*Self.pageSize..<min(entries.count,(page+1)*Self.pageSize)}

    init(job:Int=0) {
        self.job=job
        refreshSources()
    }
    mutating func refreshSources() {
        let sites=MonsterCard.sources,selected=entry
        source=0
        sources=sites.indices.compactMap {id in
            if let owner=selected.boss {
                guard owner==id else {return nil}
            } else if Species.bosses.contains(id) {return nil}
            let maps=sites[id].filter{selected.boss != nil || Gear.equipmentLevel($0.level)==selected.level}.map(\.map).sorted()
            guard !maps.isEmpty else {return nil}
            return Source(id:id,maps:maps.map{String(format:"%02d",$0)}.joined(separator:", "))
        }
    }
    mutating func select(_ action:EquipmentAction)->Bool {
        switch action {
        case .group(let value):
            guard value != boss else {return false}
            boss=value;index=0;refreshSources()
        case .page(let n):
            guard (0..<pages).contains(n) else {return false}
            index=n*Self.pageSize;refreshSources()
        case .entry(let n):
            guard visible.contains(n) else {return false}
            index=n;refreshSources()
        case .slot(let n):
            guard Gear.slots.indices.contains(n) else {return false}
            slot=n
        case .weapon(let n):
            guard slot==0,Job.all.indices.contains(n) else {return false}
            job=n
        case .source(let n):
            guard sources.indices.contains(n) else {return false}
            source=n
        }
        return true
    }
}

extension Game {
    func equipmentMenu() {
        let book=equipmentBook,entry=book.entry
        frame(tr("equipment.title"),"")
        pill(.equipment(.group(false)),tr("equipment.general"),mid-81,519,270,!book.boss,true,49)
        pill(.equipment(.group(true)),tr("equipment.boss"),mid+205,519,270,book.boss,true,49)
        for slot in Gear.slots.indices {
            let x=mid+(Double(slot)-2.5)*151,active=book.slot==slot
            box(x,436,143,51,14,active ? 0x337d89:0x344b70,active ? 0x13465f:0x182645,active ? 0x80ffeb:0x566e95)
            picture(entry.pieces[slot][0].item,x-43,436,35,job:book.job)
            label(tr(GearPreview.slotNames[slot]),x+19,436,19,active ? 0xaaffec:white,false,88)
            button(.equipment(.slot(slot)),x,436,146,55)
        }
        equipmentList(mid-319)
        let x=mid+141,pair=entry.pieces[book.slot]
        equipmentHero(x,pair[0].item)
        equipmentTable(x,pair)
        equipmentSource(x)
        equipmentSet(x,pair[0].item)
    }

    private func equipmentList(_ x:Double) {
        let book=equipmentBook
        for i in book.visible {
            let row=Double(i-book.visible.lowerBound),entry=book.entries[i],active=i==book.index
            let y=book.boss ? 365-row*71:374-row*51
            let height=book.boss ? 63.0:46.0
            box(x,y,266,height,13,active ? 0x51496e:0x2c4165,active ? 0x342442:0x141f39,active ? gold:0x475e87)
            if active {fill(x-125,y,4,height-18,gold)}
            if let id=entry.boss {
                cardPortrait(id,x-89,y,52)
                label(Species.all[id].name,x+28,y+12,20,active ? gold:white,false,180)
                label("Lv. \(entry.level)",x+28,y-13,17,blue)
            } else {
                picture(entry.pieces[book.slot][0].item,x-96,y,33,job:book.job)
                label(entry.pieces[book.slot][0].item.name(for:book.job),x-14,y,19,active ? gold:white,false,112)
                label("Lv. \(entry.level)",x+84,y,17,active ? gold:blue,false,78)
            }
            button(.equipment(.entry(i)),x,y,266,height+3)
        }
        if book.pages>1 {
            orb(.equipment(.page((book.page+book.pages-1)%book.pages)),"chevron.left",x-101,70,41)
            orb(.equipment(.page((book.page+1)%book.pages)),"chevron.right",x+101,70,41)
            label("\(book.page+1)  /  \(book.pages)",x,70,19,pale)
        }
    }

    private func equipmentHero(_ x:Double,_ item:Gear) {
        let book=equipmentBook,tint=book.boss ? gold:blue
        box(x,347,616,102,17,book.boss ? 0x533d63:0x264b70,0x161d3c,book.boss ? 0xbc915b:0x587ca3)
        light("haze",tint,x-242,347,154,0.35)
        picture(item,x-242,347,78,job:book.job)
        fill(x-181,347,1,72,0x8196c0,0.56)
        label(item.name(for:book.job),x+3,378,23,white,false,343)
        let rare=book.entry.pieces[book.slot][1].item
        label("★  "+rare.name(for:book.job),x+3,355,16,book.boss ? 0xffacae:0xe4bcff,false,343)
        box(x+227,369,121,34,15,0x202d4c,0x141c36,book.boss ? 0x966850:0x3c628d)
        label("Lv. \(item.level)",x+227,369,19,tint)
        if book.slot==0 {
            for i in Job.all.indices {
                let cx=x-112+Double(i)*115,active=i==book.job
                box(cx,321,107,36,11,active ? 0x357784:0x334769,active ? 0x194759:0x192640,active ? 0x7fe6dc:0x53688d)
                label(tr(EquipmentBook.weapons[i]),cx,321,17,active ? 0xb7ffef:pale,false,96)
                button(.equipment(.weapon(i)),cx,321,111,41)
            }
        } else {
            label(tr("equipment.range"),x+60,325,18,pale,false,430)
        }
    }

    private func equipmentTable(_ x:Double,_ pair:[GearPreview]) {
        let book=equipmentBook,stats=pair[1].values
        let kinds:[LootKind]=book.boss ? [.bossGear,.bossStar]:[.gear,.star]
        box(x,229,616,117,15,0x2b4064,0x131e38,0x51678d)
        label("+0",x-253,268,17,pale)
        label(tr("equipment.sale"),x+141,268,16,pale,false,94)
        label(tr("equipment.chance"),x+246,268,16,pale,false,111)
        fill(x,250,586,1,0x576e97)
        fill(x,213,586,1,0x354b71)
        let width=291.0/Double(stats.count)
        for (i,stat) in stats.enumerated() {
            let cx=x-198+(Double(i)+0.5)*width
            label(stat.stat,cx,268,17,blue,false,width-6)
        }
        for (row,preview) in pair.enumerated() {
            let star=preview.item.starred,y=star ? 192.0:232.0
            let tint=star ? (book.boss ? 0xffacae:0xe4bcff):white
            if star {symbol("star.fill",x-284,y,17,gold)}
            label(tr(star ? "equipment.star":"equipment.normal"),x-(star ? 241:252),y,17,tint,false,star ? 68:88)
            for (i,stat) in stats.enumerated() {
                let value=preview.values.first{$0.stat==stat.stat}?.range ?? "—"
                label(value,x-198+(Double(i)+0.5)*width,y,19,tint,false,width-6)
            }
            label(preview.item.sale.formatted(),x+141,y,18,gold,false,89)
            label(b.gearSlotChance(kinds[row]),x+246,y,18,tint,false,106)
        }
    }

    private func equipmentSource(_ x:Double) {
        let book=equipmentBook,n=book.sources.count
        box(x,135,616,54,13,0x293e60,0x162741,0x455f82)
        guard n>0 else {label(tr("equipment.none"),x,135,17,pale);return}
        let site=book.sources[book.source]
        label(tr("equipment.source"),x-252,135,17,blue,false,96)
        cardPortrait(site.id,x-171,135,44)
        label(Species.all[site.id].name,x-55,135,18,white,false,179)
        let maps=tr("hunt.map")+"  "+site.maps
        label(maps,x+(n>1 ? 138:171),135,17,gold,false,n>1 ? 193:257)
        if n>1 {
            label("\(book.source+1)/\(n)",x+252,135,14,pale)
            symbol("chevron.right",x+283,135,17,blue)
            button(.equipment(.source((book.source+1)%n)),x,135,616,54)
        }
    }

    private func equipmentSet(_ x:Double,_ item:Gear) {
        let worn=p.worn.filter{$0.setKey==item.setKey}.count
        box(x,75,616,51,13,0x253356,0x141d34,0x425779)
        label(tr("equipment.set")+" "+item.setName,x-214,85,17,gold,false,175)
        label(tr("equipment.worn")+"  \(worn)/6",x-214,64,15,pale,false,171)
        for (i,stat) in ["ATK +8%","HP +12%","CRIT +10%"].enumerated() {
            let target=(i+1)*2,cx=x-56+Double(i)*142,on=worn>=target
            fill(cx-69,75,1,27,0x53688b)
            box(cx-45,75,27,27,12,on ? 0x218377:0x2b4064,0x162644,on ? 0x73ffdc:0x5a749d)
            label(String(target),cx-45,75,15,on ? 0x9cffe1:blue)
            label(stat,cx+15,75,16,on ? 0x9cffe1:pale,false,96)
        }
    }
}
