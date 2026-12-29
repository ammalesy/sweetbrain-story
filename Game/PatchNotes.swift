import Foundation

struct PatchEntry:Decodable {
    let version,body:String
}
struct PatchPage:Decodable {
    let items:[PatchEntry]
    let more:Bool
}

enum PatchAction:Equatable {
    case refresh,list(Int),select(Int),read(Int)
}

struct PatchReader {
    struct Line {
        let text:String
        let heading:Bool
    }
    var request:UUID?
    var list=0,selected=0,page=0
    var feed:PatchPage?
    var pages=[[Line]]()
    mutating func select(_ index:Int) {
        guard let items=feed?.items,items.indices.contains(index) else {return}
        selected=index;page=0
        // Keep a heading and its paragraphs together when the section fits.
        // Split only long sections, preferring paragraph boundaries.
        let capacity=9
        var sections=[[[Line]]]()
        for raw in items[index].body.split(whereSeparator:{$0.isNewline}) {
            let title=raw.hasPrefix("# ")
            let text=String(title ? raw.dropFirst(2):raw).trimmingCharacters(in:.whitespaces)
            guard !text.isEmpty else {continue}
            if title || sections.isEmpty {sections.append([])}
            let lines=Paint.wrapped(text,size:title ? 20:18,width:604).map{Line(text:$0,heading:title)}
            sections[sections.count-1].append(lines)
        }
        pages=[]
        var current=[Line]()
        for section in sections {
            let length=section.reduce(0){$0+$1.count}
            if !current.isEmpty && current.count+length>capacity {
                pages.append(current);current=[]
            }
            for paragraph in section {
                if !current.isEmpty && current.count+paragraph.count>capacity && current.last?.heading==false {
                    pages.append(current);current=[]
                }
                for line in paragraph {
                    if current.count==capacity {pages.append(current);current=[]}
                    current.append(line)
                }
            }
        }
        if !current.isEmpty {pages.append(current)}
    }
}

extension Game {
    func loadPatches(_ index:Int) {
        let id=UUID()
        patches=PatchReader(request:id,list:index)
        guard let fetchPatches else {patches.request=nil;return}
        fetchPatches(index,language){ [weak self] feed in
            guard let self,self.b.screen == .patches,self.patches.request==id else {return}
            self.patches.request=nil
            guard let feed,feed.items.count<=5,feed.items.allSatisfy({
                $0.version.utf16.count<=14 && !$0.body.isEmpty && $0.body.utf16.count<=4000
            }) else {return}
            if index>0 && feed.items.isEmpty {self.loadPatches(0);return}
            self.patches.feed=feed
            self.patches.select(0)
        }
    }
    func patchAction(_ command:PatchAction) {
        guard b.screen == .patches,patches.request==nil else {return}
        switch command {
        case .refresh:loadPatches(0)
        case .list(let index):
            guard index>=0, index==patches.list-1 || (index==patches.list+1 && patches.feed?.more==true) else {return}
            loadPatches(index)
        case .select(let index):patches.select(index)
        case .read(let index):
            guard patches.pages.indices.contains(index) else {return}
            patches.page=index
        }
        clear();b.play(.tap)
    }
    func patchMenu() {
        let reader=patches
        let installed=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0.6"
        frame(tr("patch.title"),tr("patch.installed",installed,Game.clientBuild))
        if reader.request != nil {label(tr("patch.loading"),mid,296,22,pale);return}
        orb(.patch(.refresh),"arrow.clockwise",mid+336,518,44,0xa5e7ff)
        guard let feed=reader.feed,!feed.items.isEmpty else {
            symbol("newspaper.fill",mid,353,58,gold)
            label(tr(reader.feed==nil ? "patch.error":"patch.empty"),mid,288,22,pale)
            pill(.patch(.refresh),tr("patch.retry"),mid,213,192,true)
            return
        }

        let listX=mid-334,detailX=mid+114
        label(tr("patch.versions"),listX,438,21,gold)
        for (i,item) in feed.items.enumerated() {
            let y=377-Double(i)*63,active=i==reader.selected
            box(listX,y,206,53,15,active ? 0xffefa7:0x384e79,active ? 0xffb852:0x192845,active ? 0xfff4c7:0x586c92)
            label("v"+item.version,listX-5,y,21,active ? 0x472339:white,false,156)
            if active {symbol("chevron.right",listX+80,y,15,0x67322b)}
            button(.patch(.select(i)),listX,y,206,57)
        }
        if reader.list>0 || feed.more {
            if reader.list>0 {orb(.patch(.list(reader.list-1)),"chevron.left",listX-70,70,39)}
            label(tr("patch.page",reader.list+1),listX,70,16,pale,false,84)
            if feed.more {orb(.patch(.list(reader.list+1)),"chevron.right",listX+70,70,39)}
        }

        box(detailX,260,658,404,20,0x1d3157,0x0f1935,0x586f99)
        box(detailX,429,650,57,16,0x374e7c,0x28385d)
        symbol("newspaper.fill",detailX-289,429,31,gold)
        let current=feed.items[reader.selected].version
        label("Astra World  •  "+current,detailX,429,23,0xffe6a4,true,470)
        if reader.pages.indices.contains(reader.page) {
            for (i,line) in reader.pages[reader.page].enumerated() {
                let size=line.heading ? 20:18,color=line.heading ? 0x88efec:white
                let width=min(614,Double(paint.fetch(.label(line.text,size,color,false)).width)/2)
                label(line.text,detailX-307+width/2,373-Double(i)*29,size,color,false,614)
            }
        }
        let n=reader.page
        if reader.pages.count>1 {
            fill(detailX,111,603,1,0x627a9d,0.6)
            if n>0 {orb(.patch(.read(n-1)),"chevron.left",detailX-106,85,39)}
            label("\(n+1)  /  \(reader.pages.count)",detailX,85,17,pale)
            if n+1<reader.pages.count {orb(.patch(.read(n+1)),"chevron.right",detailX+106,85,39)}
        }
    }
}
