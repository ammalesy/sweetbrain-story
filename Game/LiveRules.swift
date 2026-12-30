import Foundation

// The server keys combat data by species and habitat. Level is editable and is never an ID.
struct HabitatStats:Codable {
    let map,level,hp,mp,atk,magic,def,mdef,acc,avoid,exp,job,gold:Int
    let speed:Double
    var valid:Bool {
        (1...100).contains(level) && (1...100_000_000).contains(hp) && (1...1_000_000).contains(atk)
        && (1...600).contains(speed) && [mp,magic,def,mdef,acc,avoid].allSatisfy{(0...1_000_000).contains($0)}
        && [exp,job,gold].allSatisfy{(0...10_000_000).contains($0)}
    }
    var reference:ClassicEnemy {
        ClassicEnemy("server",level,hp,mp,exp,atk,magic,def,mdef,nil,acc,avoid)
    }
}
struct CreatureDefinition:Codable {
    let id:Int,name:String,attack:String,style:Pattern,color:Int,size:Int,air:Bool,cycle:[Pattern],levels:[HabitatStats]
    func valid(for n:Int)->Bool {
        let sites=MonsterCard.builtInSources[n]
        guard id==n,(32...400).contains(size),(0...0xffffff).contains(color),
              [name,attack].allSatisfy({(1...40).contains($0.unicodeScalars.count) && !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}),
              sites.count==levels.count,zip(sites,levels).allSatisfy({$0.map==$1.map && $1.valid}) else {return false}
        if n<25 {return cycle.isEmpty && style != .beam}
        let moves=Species.builtInCycles[n-25]
        return cycle.count==moves.count && Set(cycle)==Set(moves) && cycle.first==style
    }
}
struct MonsterCatalog:Codable {
    let revision:Int
    let creatures:[CreatureDefinition]?
}
// Build the index once after validating the complete response, never during drawing.
final class MonsterIndex {
    static var current:MonsterIndex?
    let revision:Int
    let species:[Species],cycles:[[Pattern]],sites:[[(map:Int,level:Int)]]
    let zones:[ClosedRange<Int>]
    private let stats:[[Int:HabitatStats]]
    init?(_ data:MonsterCatalog) {
        guard data.revision>0,let rows=data.creatures,rows.count==Species.builtIn.count,
              rows.indices.allSatisfy({rows[$0].valid(for:$0)}) else {return nil}
        revision=data.revision
        zones=(0..<5).map{zone in
            let levels=rows.flatMap{$0.levels}.filter{($0.map-1)/10==zone}.map{$0.level}
            return levels.min()!...levels.max()!
        }
        species=rows.map{Species($0.name,$0.attack,$0.style,$0.color,Double($0.size),$0.levels[0].speed,$0.air)}
        cycles=rows.dropFirst(25).map{$0.cycle}
        sites=rows.map{$0.levels.map{(map:$0.map,level:$0.level)}}
        stats=rows.map{Dictionary(uniqueKeysWithValues:$0.levels.map{($0.map,$0)})}
    }
    func row(_ species:Int,_ map:Int)->HabitatStats? {stats[species][map]}
}


struct LiveRules:Codable,Equatable {
    static var current=LiveRules()
    var minimum=""
    var shopRevision:Int?
    var exp=100,job=100,gold=100,bossSeconds=600,watchPrice=1000,elixirPrice=20_000
    var drops=[200,25,200,25,1,1,800,300,100,800,300,100,200,100,500,25,500]
    var enemies=[String:[String:Int]]()
    private static func parts(_ text:String)->[Int]? {
        let parts=text.split(separator:".",omittingEmptySubsequences:false)
        guard (1...3).contains(parts.count),parts.allSatisfy({!$0.isEmpty && $0.count<=4 && $0.allSatisfy{$0.isASCII && $0.isNumber}}) else {return nil}
        return parts.compactMap{Int($0)}+Array(repeating:0,count:3-parts.count)
    }
    func requiresUpdate(_ version:String)->Bool {
        guard let floor=Self.parts(minimum),let installed=Self.parts(version) else {return false}
        return installed.lexicographicallyPrecedes(floor)
    }
    var valid:Bool {
        (minimum.isEmpty || Self.parts(minimum) != nil) && (30...86400).contains(bossSeconds)
        && [gold,exp,job].allSatisfy{(1...1000).contains($0)}
        && [watchPrice,elixirPrice].allSatisfy{(1...100000000).contains($0)}
        && drops.count==17 && drops.allSatisfy{(0...10000).contains($0)}
        && [0..<2,2..<4,6..<12,13..<15].allSatisfy{drops[$0].reduce(0,+)<=10000}
        && enemies.allSatisfy{key,values in
            guard let i=Int(key),Species.all.indices.contains(i) else {return false}
            return values.allSatisfy { field,n in
                ["hp","atk","def","speed","avoid","gold","exp","job"].contains(field) &&
                ((["def","avoid"].contains(field) ? 0:1)...(field=="speed" ? 300:1000)).contains(n)
            }
        }
    }
    func rate(_ id:Int,_ field:String)->Int {enemies[String(id)]?[field] ?? 100}
    func scaled(_ value:Int,_ id:Int,_ field:String,_ global:Int=100)->Int {
        let n=rate(id,field)*global
        return value==0 || n==0 ? 0:max(1,(value*n+5000)/10000)
    }
    func enemy(_ base:ClassicEnemy,_ species:Int)->ClassicEnemy {
        guard enemies[String(species)] != nil else {return base}
        func apply(_ n:Int,_ k:String)->Int {scaled(n,species,k)}
        return ClassicEnemy(base.source,base.sourceLevel,apply(base.hp,"hp"),base.mp,base.exp,
            apply(base.physical,"atk"),apply(base.magic,"atk"),apply(base.armor,"def"),
            apply(base.resistance,"def"),base.speed,base.accuracy,apply(base.avoid,"avoid"))
    }
}

#if os(iOS)
import SwiftUI
struct UpdateRequired:View {
    let installed:String,minimum:String,english:Bool
    let refresh:()->Void
    private final class StoreLink:ObservableObject {@Published var failed=false}
    @StateObject private var link=StoreLink()
    private let amber=Color(red:1,green:0.84,blue:0.47)
    var body:some View {
        ZStack {
            LinearGradient(colors:[Color(red:0.035,green:0.045,blue:0.16),Color(red:0.16,green:0.1,blue:0.29)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea()
            RadialGradient(colors:[.indigo.opacity(0.65),.clear],center:.center,startRadius:5,endRadius:435).ignoresSafeArea()
            HStack(spacing:28){
                ZStack {
                    ForEach(0..<3,id:\.self) { i in
                        Circle().stroke(amber.opacity(0.12+Double(i)*0.09),lineWidth:1).frame(width:CGFloat(105+22*i))
                    }
                    Image(systemName:"sparkles").font(.system(size:26)).offset(x:50,y:-51)
                    Image(systemName:"arrow.up.circle.fill").font(.system(size:88,weight:.light)).shadow(color:.purple,radius:22)
                    Image(systemName:"sparkle").offset(x:-48,y:44)
                }.foregroundStyle(amber).frame(width:145,height:155).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:9) {
                    Text("ASTRA WORLD").font(.caption.bold()).tracking(3).foregroundStyle(amber)
                    Text(english ? "An update is required":"มีอัปเดตใหม่สำหรับนักผจญภัย").font(.title2.bold()).minimumScaleFactor(0.65).lineLimit(1)
                    Text(english ? "Update the game to keep playing.":"อัปเดตเกมเพื่อกลับเข้าสู่โลก Astra").font(.subheadline)
                    Text("\(installed)   →   \(minimum)+").font(.system(.body,design:.rounded).bold()).foregroundStyle(amber)
                    SwiftUI.Button {
                        let store=URL(string:"https://apps.apple.com/app/id6852351495")!
                        UIApplication.shared.open(store){ok in link.failed = !ok}
                    } label:{
                        Label(english ? "Open App Store":"อัปเดตที่ App Store",systemImage:"arrow.up.right.square.fill")
                            .font(.headline).foregroundStyle(.black).frame(maxWidth:.infinity,minHeight:45)
                            .background(LinearGradient(colors:[.yellow,amber],startPoint:.leading,endPoint:.trailing),in:Capsule())
                    }
                    SwiftUI.Button(action:refresh){Text(english ? "Check again":"ตรวจสอบอีกครั้ง").font(.footnote.bold()).frame(maxWidth:.infinity,minHeight:30)}
                    if link.failed {Text(english ? "Open Astra World in the App Store":"ค้นหา Astra World ใน App Store").font(.caption)}
                }.frame(maxWidth:340)
            }.padding(23).foregroundStyle(.white)
             .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:26))
             .overlay(RoundedRectangle(cornerRadius:26).stroke(amber.opacity(0.69),lineWidth:1))
             .padding(.horizontal,18)
        }.preferredColorScheme(.dark)
    }
}
#endif
