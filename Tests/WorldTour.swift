import Foundation
import CoreGraphics
import ImageIO

@main struct WorldTour {
    static let starts=[1,4,7,11,14,17,21,24,27,31,34,37,41,44,47,51]
    // Window openings should reveal the painted interior, even when boats or
    // clouds pass behind the building. Ignore the cutout around the silhouette.
    static func verifyInterior(_ rgba:UnsafePointer<UInt8>,_ w:Int,_ h:Int,_ name:String) {
        for y in stride(from:h/5,to:h*9/10,by:4) {
            for x in stride(from:w/5,to:w*4/5,by:4) {
                precondition(rgba[(y*w+x)*4+3]>=240,"Scene leaks through \(name) at (\(x),\(y))")
            }
        }
        // A solid wall in the lowest part of a facade must meet the ground
        // even on a raised deck where the road does not hide its back corner.
        for x in 0..<w {
            var wall=false
            for row in (h-w/10)..<h {
                let alpha=rgba[(row*w+x)*4+3]
                if wall {precondition(alpha>=150,"Open footing on \(name) at (\(x),\(row))")}
                if alpha>=200 {wall=true}
            }
        }
    }

    static func riverChecks(_ game:Game) {
        let furnished:Set<String>=["Palm","Loft","Brick","Breeze","Fern","Solar","Duck","Mango",
                               "Craft","Silk","Bloom","Bazaar","Cafe","Roast",
                               "Hotel","Lodge","Cabin","Garden","Villa"]
        let terminals=[Siam2126.station.asset,Siam2126.metro.asset]
        precondition(CampStreet(1).houses.suffix(2).map{$0.facade.asset}==terminals)
        for name in (0...2).map({"camp0House\($0)"}) {
            let art=game.paint.fetch(.art(name))
            let ctx=CGContext(data:nil,width:art.width,height:art.height,bitsPerComponent:8,bytesPerRow:art.width*4,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(art,in:CGRect(x:0,y:0,width:art.width,height:art.height))
            verifyInterior(ctx.data!.assumingMemoryBound(to:UInt8.self),art.width,art.height,name)
        }
        var inspected=Set<String>()
        for id in 1...20 {
            var old=Profile(job:0)
            let item=Gear(slot:0,level:1,rarity:1)
            old.highest=id;old.stage=id
            let street=Stage(id).street!
            if [1,4].contains(Stage(id).theme) {
                let stalls:Set<String>=["riverGrill","riverSatay","riverPadThai","riverSoup",
                                        "riverCurry","riverTea","riverDessert","neonGrill","neonNoodle","neonFruit"]
                precondition(street.banks.count>=2)
                for block in street.buildings where block.bottom==0 {
                    let left=block.x-block.width/2,right=block.x+block.width/2
                    if stalls.contains(block.facade.asset) {
                        precondition(street.banks.allSatisfy{!$0.contains(block.x)})
                    } else {
                        precondition(street.banks.contains{$0.contains(left) && $0.contains(right)},
                                     "Missing land below \(block.facade.asset) on \(id)")
                    }
                }
                for (a,b) in zip(street.banks,street.banks.dropFirst()) {
                    precondition(b.lowerBound-a.upperBound>=160)
                }
            } else {precondition(street.banks.isEmpty)}
            let pier=street.ledges.max{$0.y<$1.y}!.x
            old.piles=[GearPile(x:pier,y:1040,items:[item])]
            let field=Battle(old,seed:11)
            precondition(field.p.piles.count==1 && field.p.piles[0].items==[item])
            field.x=pier;field.y=field.p.piles[0].y
            precondition(field.ledges.contains{$0.y==field.y && $0.supports(pier)})
            field.collectGear()
            precondition(field.p.piles.isEmpty && field.p.bag.contains(item))
            let pillars=Dictionary(grouping:street.buildings,by:{$0.x})
            let xs=pillars.keys.sorted()
            for (left,right) in zip(xs,xs.dropFirst()) {
                let a=pillars[left]!.map(\.width).max()!,b=pillars[right]!.map(\.width).max()!
                precondition(left+a/2<right-b/2,"Overlap in stage \(id) at \(left) and \(right)")
            }
            if id<=6 || id>=11 {
                // Each district occupies a continuous stretch, with a raised cafe
                // classified by its tenant rather than its supporting deck.
                var runs=[String]()
                for x in xs {
                    let name=pillars[x]!.last!.facade.asset
                    let category:String
                    switch name {
                    case "neonHome","neonFlat","neonCondo","neonVilla":category="home"
                    case "neonStation","neonMetro":category="rail"
                    case "neonPier":category="pier"
                    case "neonView":category="view"
                    case "neonLodge","neonHotel":category="hotel"
                    case "neonArcade","neonCraft","neonSilk":category="shops"
                    case "neonGaruda":category="core"
                    case "riverShelter","riverTerminal","riverLanding":category="pier"
                    case "riverCraft","riverBazaar","riverSilk","riverBloom":category="gift"
                    case "riverPalm","riverLoft","riverBreeze","riverFern","riverBrick","riverSolar":category="home"
                    default:category="food"
                    }
                    if runs.last != category {runs.append(category)}
                }
                precondition(runs.count==Set(runs).count,"Split district in stage \(id)")
            }
            if id<=3 {
                let heights:[[Double]]=[[278,308,286,282,606,602,308,376,600,620],
                                        [498,550,535,621,638,625,576,526,558],
                                        [224,350,202,308,376,274,277,271,289,252,262]]
                precondition(street.buildings.map(\.height)==heights[id-1].map{$0*0.75})
                precondition(street.sellers.count==[6,0,6][id-1])
                for shop in street.buildings {
                    let expected=["riverDuck","riverMango","riverSatay","riverTea","riverSoup","riverPadThai",
                                  "riverGrill","riverCoffee","riverDessert","riverCurry"].contains(shop.facade.asset)
                    let sellers=street.sellers.filter{abs($0.x-shop.x)<shop.width/2}
                    precondition(sellers.count==(expected ? 1:0))
                    if let seller=sellers.first {precondition(game.paint.fetch(.art(seller.vendor.asset)).height>300)}
                }
            } else if id<=10 {
                let names=street.buildings.map{$0.facade.asset}
                if id<=6 {
                    precondition(street.sellers.count==[6,3,1][id-4])
                    precondition(names.contains("riverBazaar") && names.contains("riverWalkway"))
                    precondition(names.contains("riverLanding") || names.contains("riverJetty"))
                    precondition(street.buildings.contains{$0.bottom>0 && ["riverCafe","riverRoast"].contains($0.facade.asset)})
                } else {
                    precondition(names.filter{["riverHotel","riverLodge"].contains($0)}.count==[1,2,4,0][id-7])
                    precondition(names.contains("riverView") || id==9)
                }
            }
            if id>=11 {
                let rail=street.buildings.map{$0.facade.asset}.filter{terminals.contains($0)}
                precondition(rail.count==(id<=13 ? [1,3,2][id-11]:0))
                let counters:Set<String>=["neonStation","neonMetro","neonNoodle","neonGrill","neonFruit","neonCafe","neonCraft","neonSilk"]
                precondition(field.traveler.line==id+2)
                for language in Language.allCases {
                    let key="talk.\(id+2)"
                    let line=NSLocalizedString(key,bundle:language.resources(game.paint.root),comment:"")
                    precondition(!line.isEmpty && line != key)
                }
                for shop in street.buildings {
                    precondition(shop.facade.asset.hasPrefix("neon"))
                    guard counters.contains(shop.facade.asset) else {continue}
                    let staff=street.sellers.filter{abs($0.x-shop.x)<shop.width/2 && $0.y==shop.bottom}
                    precondition(staff.count==1 && staff[0].vendor.asset.hasPrefix("neon"))
                }
                if (14...16).contains(id) {
                    precondition(street.sellers.contains{$0.y>0 && $0.vendor == .coffee})
                    precondition(street.buildings.contains{$0.facade.asset=="neonPier"})
                }
            }
            for block in street.buildings {
                let art=game.paint.fetch(.art(block.facade.asset))
                precondition(block.facade.size==Joint(Double(art.width),Double(art.height)))
                let name=id>10 ? block.facade.asset:String(block.facade.asset.dropFirst("river".count))
                if id>3 || furnished.contains(name) {
                    let ctx=CGContext(data:nil,width:art.width,height:art.height,bitsPerComponent:8,bytesPerRow:art.width*4,
                                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                    ctx.draw(art,in:CGRect(x:0,y:0,width:art.width,height:art.height))
                    let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
                    if (furnished.contains(name) || Siam2126.solid.contains(name)) && inspected.insert(name).inserted {
                        verifyInterior(bytes,art.width,art.height,name)
                    }
                    for edge in block.facade.edges {
                        let row=Int(edge.row)
                        for x in Int(edge.left)..<Int(edge.right) {
                            precondition((row...row+3).contains{bytes[($0*art.width+x)*4+3]>128},
                                         "Unsupported edge at \(block.facade.asset) (\(x),\(row))")
                        }
                    }
                    if block.bottom>0 {
                        precondition(street.ledges.contains{$0.supports(block.x) && abs($0.y-block.bottom)<15})
                    }
                }
            }
            precondition(field.ledges.count==street.ledges.count)
            if id<=3 {precondition(field.ledges.count==[14,18,11][id-1])}
            precondition(street.patrols.count==Stage(id).count-22)
            for _ in 0..<5 {
                precondition(field.enemies.count==40 && field.enemies.filter{!$0.boss && $0.base==0}.count==22)
                for building in street.buildings where id<=3 || building.surfaces.last!.y==street.summit {
                    let patrols=field.enemies.filter { mob in
                        building.surfaces.contains {
                            $0.y==mob.base && $0.supports(mob.home-mob.range) && $0.supports(mob.home+mob.range)
                        }
                    }
                    precondition(!patrols.isEmpty)
                }
                for floor in street.patrols {
                    precondition(field.enemies.filter{$0.base==floor.y && floor.supports($0.home)}.count==1)
                }
                for foe in field.enemies where !foe.boss {field.recordKill(foe)}
                field.enemies.removeAll{!$0.boss};field.advanceSpawns(3.6)
            }
            precondition(field.seed==11)
            for fps in [30,60,120] {
                for ledge in field.ledges {
                    let lower=field.ledges.filter{$0.y<ledge.y && $0.supports(ledge.x)}.map(\.y).max() ?? 0
                    let step=field.climb(to:ledge,from:lower,at:ledge.x)!
                    precondition(ledge.supports(step.x))
                    var motion=PlatformMotion(),y=lower,vy=0.0
                    motion.jump()
                    for _ in 0..<(fps*2) {
                        motion.continueClimb(step,y:y,vy:vy)
                        _=motion.step(1/Double(fps),x:step.x,y:&y,vy:&vy,ledges:field.ledges)
                        if motion.grounded {break}
                    }
                    precondition(y==ledge.y && motion.grounded,"Stage \(id) \(fps) FPS from \(lower) to \(ledge) landed \(y)")
                }
            }
        }
        let b=game.b
        b.load(1);b.cam=0
        func traffic(_ t:Double)->[String:Double] {
            b.clock=t
            var boats=[String:Double](),river=false,market=false
            game.draw={ink,_,rect,_,_,_,_ in
                if ink == .art("vistaRiver") {river=true}
                if case .art(let name)=ink,name.hasPrefix("river"),name != "riverLongtail",name != "riverFerry",name != "riverMist",name != "riverAbutment" {market=true}
                if case .art(let name)=ink,name=="riverLongtail" || name=="riverFerry" {
                    boats[name]=rect.midX
                }
                if case .art(let name)=ink,name=="neonLongtail" || name=="neonFerry" {
                    precondition(b.stage.theme==3)
                    boats[name]=rect.midX
                }
                if b.stage.id<=3,b.camp==nil,ink == .art("path0") {precondition(rect.height==188)}
            }
            game.world();game.draw=nil
            precondition(river == (b.stage.id<=3))
            precondition(market == (b.stage.zone==0 && b.camp==nil))
            return boats
        }
        func checkTraffic(_ expected:Bool) {
            b.cam=0;b.camY=0;b.p.reduced=false
            func rail(_ time:Double)->CGRect? {
                b.clock=time
                var track=[CGRect](),train:CGRect?
                game.draw={ink,_,r,_,_,_,_ in
                    if ink == .skytrainBay {track.append(r)}
                    if ink == .art("neonExpress") {train=r}
                }
                game.sky(b.stage,0);game.draw=nil
                if b.stage.theme != 3 {
                    precondition(track.isEmpty && train==nil)
                    return nil
                }
                precondition(track.first!.minX<=0 && track.last!.maxX>=game.w)
                for (l,r) in zip(track,track.dropFirst()) {
                    precondition(l.maxX>=r.minX && l.maxY==r.maxY)
                }
                if let train {precondition(abs(train.minY-track[0].maxY)<1)}
                return train
            }
            let parked=rail(0)
            if b.stage.theme==3 {
                let moving=rail(0.25)!
                precondition(moving.midX>parked!.midX)
                for second in 15...45 {precondition(rail(Double(second))==nil)}
                for minute in [60.0,120.0] {
                    precondition(rail(minute-0.25)!.midX<parked!.midX)
                    precondition(rail(minute)==parked && rail(minute+0.25)==moving)
                }
                b.p.reduced=true
                precondition(rail(2)==parked && rail(30)==parked && rail(60.25)==parked)
                b.p.reduced=false
            }
            let start=traffic(0),end=traffic(1)
            if !expected {precondition(start.isEmpty && end.isEmpty);return}
            precondition(start.count==2 && end.count==2)
            let prefix=b.stage.theme==3 ? "neon":"river"
            precondition(end[prefix+"Longtail"]!>start[prefix+"Longtail"]! && end[prefix+"Ferry"]!<start[prefix+"Ferry"]!)
            b.p.reduced=true
            precondition(traffic(2)==start)
        }
        func checkDistrictMotion() {
            let market=b.stage.district==1
            func snapshot(_ t:Double)->[String:[Double]] {
                b.clock=t
                var positions=[String:[Double]]()
                game.draw={ink,_,rect,_,_,_,_ in
                    switch ink {
                    case .art("riverFruitBoat"),.art("neonBoatFruit"):positions["fruit"]=[rect.midX]
                    case .art("riverFlowerBoat"),.art("neonBoatFood"):positions["flowers"]=[rect.midX]
                    case .art("riverMist"):positions["clouds",default:[]].append(rect.midX)
                    case .pet(.hawk,.body):positions["birds",default:[]].append(rect.midX)
                    default:break
                    }
                }
                game.world();game.draw=nil
                return positions
            }
            b.cam=0;b.camY=0;b.p.reduced=false
            let a=snapshot(0),z=snapshot(1)
            if market {
                precondition(a.count==2 && z["fruit"]![0]>a["fruit"]![0] && z["flowers"]![0]<a["flowers"]![0])
                for (i,sprite) in (b.stage.zone==0 ? TownSprite.tourists:TownSprite.canalTourists).enumerated() {
                    b.cam=i==0 ? 0:b.worldWidth*0.53-game.w*0.5
                    var tracks=[Double]()
                    game.draw={ink,_,rect,_,_,_,_ in
                        if ink == .resident(sprite,.body) {tracks.append(rect.midX)}
                    }
                    for t in [0.0,1] {b.clock=t;game.world()}
                    game.draw=nil
                    precondition(tracks.count==2 && abs(tracks[1]-tracks[0])>20)
                }
            } else {
                precondition(a.count==2 && a["clouds"]?.count==2 && a["birds"]!.count>=3)
                precondition(a["clouds"] != z["clouds"] && a["birds"] != z["birds"])
            }
            b.cam=0;b.p.reduced=true
            precondition(snapshot(2)==snapshot(9))
        }
        func checkMarketFloor() {
            let street=b.stage.street!
            let span:Ink=b.stage.theme==4 ? .art("neonBridge"):.bridgeBay
            let bank:Ink=b.stage.theme==4 ? .art("neonBank"):.art("riverBank")
            var materials=Set<Ink>()
            var cursor=0.0
            game.draw={ink,_,r,_,_,_,_ in
                guard ink == span || ink == bank else {return}
                materials.insert(ink)
                precondition(r.minX<=cursor && r.minY<0 && r.maxY==164)
                cursor=r.maxX
                let onLand=street.banks.contains{$0.contains(r.midX+b.cam)}
                precondition(onLand == (ink == bank))
            }
            let end=b.worldWidth-game.w+13
            b.cam = -13
            while true {
                cursor=0
                game.drawTerrain(b.stage.theme,b.cam,145,street:street)
                precondition(cursor>=game.w,"Gap at market floor edge")
                if b.cam>=end {break}
                b.cam=min(end,b.cam+game.w*0.75)
            }
            precondition(materials.count==2)
            game.draw=nil;b.cam=0
        }
        func checkStreetArt() {
            var tags=[String:CGRect](),seen=Set<Int>()
            let vendors=b.camp==nil ? b.stage.street?.sellers ?? [] : []
            let end=max(0,b.worldWidth-game.w)
            b.cam=0
            game.draw={ink,_,rect,_,_,_,_ in
                guard case .art(let name)=ink else {return}
                if name.hasPrefix("bkkTag") {
                    precondition(rect.maxY<145 && rect.minY>45)
                    let world=rect.offsetBy(dx:b.cam,dy:0)
                    if let prior=tags[name] {precondition(abs(prior.midX-world.midX)<0.01)}
                    tags[name]=world
                }
                if name.hasPrefix("riverVendor") || vendors.contains(where:{$0.vendor.asset==name}) {
                    let x=rect.midX+b.cam
                    precondition(vendors.contains{$0.vendor.asset==name && abs($0.x-x)<1 && abs(rect.minY-145-$0.y)<1})
                    seen.insert(Int(x.rounded()))
                }
            }
            while true {
                game.world()
                if b.cam>=end {break}
                b.cam=min(end,b.cam+max(1,game.w*0.9))
            }
            game.draw=nil;b.cam=0
            precondition(seen==Set(vendors.map{Int($0.x.rounded())}))
            if b.stage.theme==0 {
                precondition(tags.count==2)
                let first=tags["bkkTagBKK1"]!,second=tags["bkkTagGang"]!
                precondition(first.intersects(second) && first.midX<second.midX && first.midY>second.midY)
                if b.camp != nil {
                    precondition(first.minX>CityCamp.width-1000 && second.minY>=85)
                } else {precondition(second.maxX<1000 && second.minY>=67)}
            } else {precondition(tags.isEmpty)}
        }
        // Relative scroll is the same at both ends despite the different street lengths.
        func riverFrame(camp:Bool)->[CGRect] {
            b.load(1,visit:camp ? CampVisit(origin:1,viaGate:true):nil)
            var views=[CGRect]()
            game.draw={ink,_,r,_,_,_,_ in if ink == .art("vistaRiver") {views.append(r)}}
            for height in [0.0,85.0,210.0] {
                b.camY=height
                for progress in [0.0,0.5,1.0] {
                    b.cam=(b.worldWidth-game.w)*progress
                    game.world()
                }
            }
            game.draw=nil
            precondition(views.count==9)
            return views
        }
        precondition(riverFrame(camp:true)==riverFrame(camp:false),"Camp must preserve the stage 01 spires")
        for id in [1,11,21,31,41] {
            b.load(id,visit:CampVisit(origin:id,viaGate:true))
            precondition(b.camp != nil)
            checkTraffic(id==1 || id==11)
            checkStreetArt()
        }
        for id in 1...20 {
            b.load(id)
            checkTraffic(b.stage.district==0)
            if b.stage.district>0 {checkDistrictMotion()}
            if [1,4].contains(Stage(id).theme) {checkMarketFloor()}
            checkStreetArt()
        }
        b.p.reduced=false;b.clock=0
        precondition(inspected==furnished.union(Siam2126.solid))
        print("PASS all 20 streets, market banks and crossings, grounded facades, furnished interiors, painted ledges, respawns, old loot, boats, tourists, birds, mist, reduced motion and district isolation")
    }

    static func inspect(_ game:Game) {
        riverChecks(game)
        let b=game.b
        b.p.highest=50
        var names=Set<String>(),inhabitants=Set<Int>()
        var layers=Set<Ink>()
        game.draw={key,_,_,_,_,_,_ in layers.insert(key)}
        for t in 0..<15 {
            for n in starts[t]..<starts[t+1] {
                b.load(n)
                let st=b.stage
                precondition(st.id==n && st.theme==t && st.variant==n-starts[t])
                precondition(names.insert(st.name).inserted)
                let boss=[10:25,20:26,30:27,40:28,50:29][n]
                precondition(st.boss==boss && st.pair.count==2 && st.pair[0] != st.pair[1])
                let normal=b.enemies.filter{!$0.boss}
                precondition(b.enemies.count==40 && normal.count==st.count && Set(normal.map{$0.species})==Set(st.pair))
                precondition(b.enemies.filter{$0.boss}.map{$0.species}==[boss].compactMap{$0})
                inhabitants.formUnion(b.enemies.map{$0.species})
                let drift=game.paint.fetch(.art("drift\(t)"))
                precondition(drift.width>70 && drift.height>70)
                for w in [1067.0,1300,1450] {
                    game.w=w
                    b.p.reduced=false
                    b.clock=5.7-Double(st.variant)*0.48-Double(st.variant)*1.45+0.15
                    layers.removeAll()
                    game.render()
                    precondition(layers.contains(.art(n<=3 ? "vistaRiver":"vista\(t)")))
                    if (4...6).contains(n) {
                        precondition(layers.contains(.bridgeBay) || layers.contains(.art("riverBank")))
                    } else if (14...16).contains(n) {
                        precondition(layers.contains(.art("neonBridge")) || layers.contains(.art("neonBank")))
                    } else {
                        precondition(layers.contains(.art(n<=3 ? "path0":n<=10 ? "pathEarth":(17...20).contains(n) ? "neonRock":"path\(t)")))
                        precondition(!layers.contains(.bridgeBay) && !layers.contains(.art("riverBank")))
                    }
                    if n>3 {precondition(!layers.contains(.art("riverFerry")) && !layers.contains(.art("riverLongtail")))}
                    precondition(layers.contains(.flare("fork",0x60beff)) == (44...46).contains(n))
                    b.p.reduced=true
                    layers.removeAll()
                    game.sky(st,1)
                    precondition(!layers.contains(.flare("fork",0x60beff)))
                }
            }
        }
        precondition(inhabitants==Set(0...29) && Set(Species.all.map{$0.name}).count==30)
        for i in inhabitants {
            let image=game.paint.fetch(.art("portrait\(i)"))
            precondition(image.width==image.height && image.width>=400)
            layers.removeAll()
            game.cardPortrait(i,300,300,240)
            precondition(layers.contains(.art("portrait\(i)")))
        }
        precondition(game.paint.cache.keys.filter{key in
            if case .art(let n)=key {return n.hasPrefix("path") || n.hasPrefix("vista")}
            return false
        }.count<=6)
        game.draw=nil
        game.w=1300
        b.p.reduced=false
        print("50 mapped stages at 3 widths, 15 scenery sets, 40 spawns per stage, 25 species, 5 bosses and 30 portraits passed.")
        print("Lightning on stages 44–46 only, reduced motion and scenery eviction passed.")
    }

    static func board(_ game:Game,_ maps:Bool) {
        let w=1700.0,h=maps ? 1480.0:2310.0
        let image=canvas(w,h,1) {g,bounds in
            g.drawLinearGradient(gradient(rgb(0x14142c),rgb(0x080f24)),start:.zero,end:CGPoint(x:w,y:h),options:[])
            func text(_ s:String,_ x:Double,_ y:Double,_ size:Int,_ color:Int,_ alignment:Double=0.5) {
                let img=game.paint.fetch(.label(s,size,color,false))
                let width=Double(img.width)*0.5
                g.draw(img,in:rect(x+(0.5-alignment)*width,h-y,width,Double(img.height)*0.5))
            }
            func tile(_ name:String,_ x:Double,_ y:Double,_ width:Double,_ height:Double,_ color:Int,_ border:Double) {
                let frame=CGRect(x:x,y:h-y-height,width:width,height:height)
                let shape=CGPath(roundedRect:frame,cornerWidth:17,cornerHeight:17,transform:nil)
                g.saveGState()
                g.addPath(shape);g.clip()
                g.draw(game.paint.fetch(.art(name)),in:frame)
                g.restoreGState()
                g.setStrokeColor(rgb(color));g.setLineWidth(border);g.addPath(shape);g.strokePath()
            }
            let gold=0xffda92,white=0xebf4ff
            text(Game.gameTitle.uppercased(),35,51,38,gold,0)
            text(maps ? "เส้นทางผจญภัย   /   50 ด่าน":"สมุดการ์ด   /   25 มอนสเตอร์   +   4 บอส",1665,51,31,white,1)
            g.setFillColor(rgb(0x38415c));g.fill(CGRect(x:36,y:h-92,width:1628,height:2))
            if maps {
                for t in 0..<15 {
                    let x=36+Double(t%3)*548,y=119+Double(t/3)*271
                    let n=starts[t],stage=Stage(n)
                    tile(stage.backdrop,x,y,532,217,0x475473,2)
                    text(String(format:"%02d – %02d",n,starts[t+1]-1),x+1,y+239,23,gold,0)
                    text(stage.area,x+534,y+239,24,white,1)
                }
            } else {
                for i in 0...29 {
                    let boss=i>=25
                    let x=boss ? 39+Double(i-25)*328:36+Double(i%5)*328
                    let y=boss ? 1865.0:117+Double(i/5)*346
                    let size=304.0
                    let species=Species.all[i]
                    tile("portrait\(i)",x,y,size,size,boss ? gold:species.color,boss ? 6:2)
                    text(boss ? "MAP \((i-24)*10)   /   \(species.name)":species.name,x+size/2,y+size+20,24,boss ? gold:white)
                }
            }
        }
        let file=URL(fileURLWithPath:"Preview/"+(maps ? "WorldTour":"WorldCards")+".png")
        let dest=CGImageDestinationCreateWithURL(file as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,image,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
    static func main() {
        let name="SBS.Test.Tour."+UUID().uuidString
        let defaults=UserDefaults(suiteName:name)!
        defer {defaults.removePersistentDomain(forName:name)}
        let game=Game(URL(fileURLWithPath:"Art",isDirectory:true),Saves(defaults))
        game.play(0)
        inspect(game)
        board(game,true)
        board(game,false)
    }
}
