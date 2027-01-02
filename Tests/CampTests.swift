import Foundation
import CoreGraphics
import ImageIO

@main struct CampTests {
    static func capture(_ game:Game,_ name:String,_ height:Double=600,_ body:(()->Void)?=nil) {
        let image=canvas(game.w,height,1.5) {ctx,_ in
            game.draw={_,im,r,z,a,flip,plus in
                ctx.saveGState();ctx.setAlpha(a);ctx.translateBy(x:r.midX,y:r.midY)
                ctx.rotate(by:z);if flip {ctx.scaleBy(x:-1,y:1)}
                if plus {ctx.setBlendMode(.plusLighter)}
                ctx.draw(im,in:rect(0,0,r.width,r.height));ctx.restoreGState()
            }
            if let body=body {body()} else {game.render()}
            game.draw=nil
        }
        let url=URL(fileURLWithPath:"Preview/\(name).png")
        let out=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(out,image,nil);precondition(CGImageDestinationFinalize(out))
    }

    static func checkRoutes(_ game:Game) {
        let b=game.b
        func tap(_ action:Action) {
            game.render()
            guard let hit=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action)")}
            if action == .warp {
                precondition(hit.bounds.width<=164 && hit.bounds.height==48)
                let overlapping=game.buttons.filter{$0.bounds.intersects(hit.bounds)}
                precondition(overlapping.last?.action == .warp)
                precondition(overlapping.dropLast().allSatisfy{$0.action == .toggleHunt})
            }
            game.touch(1,CGPoint(x:hit.bounds.midX,y:hit.bounds.midY),true);game.touch(1,nil)
        }
        func checkPreviewOnly(_ n:Int) {
            game.render()
            precondition(game.location==n && !b.p.hasVisited(n))
            precondition(!game.buttons.contains{$0.action == .travel})
            game.act(.travel)
            precondition(b.screen == .atlas && !b.p.hasVisited(n))
        }
        var old=Profile(job:0)
        old.highest=11;old.stage=11;old.campVisit=CampVisit(origin:10,viaGate:true)
        precondition(Battle(old).p.visitedFields==Array(1...10))
        old.campVisit=nil;old.stage=3
        precondition(Battle(old).p.visitedFields==Array(1...10))
        old.stage=11
        precondition(Battle(old).p.visitedFields==Array(1...11))

        precondition(b.camp?.zone==0 && b.p.visitedFields.isEmpty && b.p.hasVisitedCamp(0))
        precondition(!Battle(old).p.hasVisitedCamp(1)) // Stage alone is not a camp.
        old.campVisit=CampVisit(origin:10,viaGate:true)
        precondition(Battle(old).p.hasVisitedCamp(1))
        func legacy(_ fields:[Int],_ camps:[Int]?=nil)->Profile {
            var raw=try! JSONSerialization.jsonObject(with:JSONEncoder().encode(Profile(job:2))) as! [String:Any]
            raw["highest"]=50;raw["mapVisits"]=fields;raw["campVisits"]=camps
            return try! JSONDecoder().decode(Profile.self,from:JSONSerialization.data(withJSONObject:raw))
        }
        let veteran=Battle(legacy([1,10,11,20,21,31,40]))
        precondition((0..<5).filter(veteran.p.hasVisitedCamp)==[0,1,2])
        veteran.load(30);veteran.load(31)
        precondition(!veteran.p.hasVisitedCamp(3) && !veteran.p.hasVisitedCamp(4))
        precondition(!legacy([],[0,0]).valid && !legacy([],[5]).valid && !legacy([],[-1]).valid)
        var accepted=legacy([])
        let job=Quest.byID[20]!
        precondition(accepted.transact(job,at:job.giver) && Battle(accepted).p.hasVisitedCamp(2))
        b.p.lessons=LessonRecord(muted:true)
        tap(.menu(.atlas));checkPreviewOnly(1)
        let button=game.buttons.first{$0.action == .travelCamp(0)}!.bounds
        precondition(button.maxX<game.buttons.first{$0.action == .map(1)}!.bounds.minX)
        capture(game,"AtlasCamp")
        tap(.zone(1));checkPreviewOnly(11)
        precondition(!game.buttons.contains{$0.action == .travelCamp(1)})
        game.act(.travelCamp(1));game.act(.travelCamp(0))
        precondition(b.screen == .atlas && b.camp?.zone==0 && !b.p.hasVisitedCamp(1))
        capture(game,"AtlasLocked")
        tap(.zone(0));tap(.travelCamp(0))
        precondition(b.camp?.zone==0 && b.p.visitedFields.isEmpty)
        tap(.warp)
        precondition(b.p.visitedFields==[1] && game.saves.load(b.p.job)?.visitedFields==[1])
        tap(.menu(.atlas));tap(.map(2));checkPreviewOnly(2);tap(.resume)
        var warpCount=0
        let prior=b.audio
        b.audio={if $0 == .event(.warp) {warpCount+=1}}
        defer {b.audio=prior}
        for last in [10,20,30,40] {
            b.load(last)
            let gate=b.gates.first{$0.to==last+1}!
            b.x=gate.foot.x;b.y=gate.foot.y
            let before=warpCount
            tap(.warp)
            precondition(b.camp != nil && warpCount==before+1 && b.p.hasVisited(last))
            tap(.menu(.atlas));checkPreviewOnly(last+1);tap(.resume)
            let resumed=Battle(game.saves.load(b.p.job)!)
            precondition(resumed.camp != nil && !resumed.p.hasVisited(last+1))
            let zone=last/10
            precondition(resumed.p.hasVisitedCamp(zone))
            b.load(1)
            tap(.menu(.atlas));tap(.zone(zone));checkPreviewOnly(last+1)
            precondition(game.buttons.first{$0.action == .travelCamp(zone)}!.bounds.maxX <
                         game.buttons.first{$0.action == .map(last+1)}!.bounds.minX)
            if zone==2 {capture(game,"AtlasTravel")}
            tap(.travelCamp(zone))
            precondition(b.screen == .field && b.camp?.zone==zone && !b.p.hasVisited(last+1))
            precondition(game.saves.load(b.p.job)?.campVisit?.firstMap(saved:last+1)==last+1)
            resumed.warp()
            precondition(resumed.stage.id==last && !resumed.p.hasVisited(last+1))
            let exit=b.gates.first{$0.to==last+1}!
            b.x=exit.foot.x;b.y=exit.foot.y;tap(.warp)
            precondition(b.camp==nil && b.stage.id==last+1 && b.p.hasVisited(last+1))
            precondition(game.saves.load(b.p.job)?.hasVisited(last+1)==true)
        }
        precondition(!b.p.hasVisited(2))
        let copy=try! JSONDecoder().decode(CloudSave.self,from:Data(CloudSave(game.saves).encode().utf8))
        precondition(copy.valid && (0..<5).allSatisfy(copy.heroes[0]!.hasVisitedCamp))
        precondition(!game.saves.loadOrCreate(1).hasVisitedCamp(4))
        let entrances=[1,10,11,20,21,30,31,40,41]
        for map in 1...50 {
            b.load(map)
            precondition(b.gates.filter{$0.campMap != nil}.count==(entrances.contains(map) ? 1:0))
        }
        for origin in entrances {
            b.load(origin)
            let first=origin%10==0 ? origin+1:origin
            let gate=b.gates.first{$0.campMap==first}!
            b.x=gate.foot.x;b.y=gate.foot.y
            let before=warpCount
            tap(.warp)
            precondition(warpCount==before+1)
            precondition(b.camp?.zone==Stage(first).zone && b.enemies.isEmpty)
            precondition(b.nearGate?.to==origin && b.nearGate?.foot==Joint(b.x,b.y))
            precondition(b.gates.map(\.to)==(first==1 ? [1]:[first,first-1]))
            precondition(b.cam==FieldCamera.left(at:b.x,viewWidth:b.viewWidth,worldWidth:CityCamp.width))
            let resume=Battle(game.saves.load(b.p.job)!)
            precondition(resume.camp?.visit==CampVisit(origin:origin,viaGate:true))
            precondition(resume.nearGate?.to==origin && resume.x==b.x && resume.y==b.y)
            resume.warp()
            precondition(resume.camp==nil && resume.stage.id==origin && resume.nearGate?.foot==gate.foot)
            b.x=1400;game.render()
            precondition(!game.buttons.contains{$0.action == .warp})
            b.warp();precondition(b.camp != nil)
            let exit=b.gates.first{$0.to==gate.to}!
            b.x=exit.foot.x;b.y=exit.foot.y;tap(.warp)
            precondition(b.camp==nil && b.stage.id==gate.to && b.nearGate?.to==origin && b.enemies.count==40)
            precondition(b.nearGate?.foot==Joint(b.x,b.y) && game.saves.load(b.p.job)?.campVisit==nil)
        }
        // A saved reverse crossing from build 57 used the previous field as its stage.
        b.load(10,visit:CampVisit(origin:11,viaGate:true))
        precondition(b.stage.id==11 && b.camp?.zone==1 && b.nearGate?.to==11)
        b.load(17,visit:CampVisit(origin:17,viaGate:false))
        precondition(b.camp==nil && b.p.campVisit==nil && b.stage.id==17)
        b.load(10);b.screen = .clear;game.act(.next)
        precondition(b.camp==nil && b.stage.id==11)
        tap(.menu(.atlas));tap(.map(17));tap(.travel)
        precondition(b.camp==nil && b.stage.id==17)
        tap(.menu(.atlas));tap(.zone(3));tap(.map(31));tap(.travel)
        precondition(b.camp==nil && b.stage.id==31)
        enter(b,31)
        tap(.menu(.bag));tap(.resume)
        precondition(b.camp?.zone==3 && b.screen == .field)
        b.x=b.camp!.people[0].foot.x
        tap(.speak(0));precondition(b.camp?.speaking==0)
        tap(.speak(0));precondition(b.camp?.line==1)
        tap(.menu(.atlas));tap(.zone(4));tap(.map(48));tap(.travel)
        precondition(b.camp==nil && b.stage.id==48 && b.p.highest==50)
        print("9 physical entrances, 4 open camp gates, visit-only atlas, U-turns, saved arrivals, atlas, next and chat passed")
    }

    static func enter(_ b:Battle,_ first:Int) {
        b.load(max(1,first-1))
        let gate=b.gates.first{$0.campMap==first}!
        b.x=gate.foot.x;b.y=gate.foot.y;b.warp()
    }

    static func checkStreet(_ game:Game,_ city:CityCamp) {
        let houses=city.street.houses,prefix="camp\(city.zone)"
        if city.zone==0 || city.zone==1 {
            let homes=Stage(2).street!.buildings.map(\.height)
            let range=homes.min()!...homes.max()!
            for house in houses {
                precondition(house.x>=house.width/2 && house.x+house.width/2<=CityCamp.width)
                if house.facade.asset=="camp0House1" {precondition(range.contains(house.height))}
                else {precondition(house.height>=300)}
            }
            for (a,b) in zip(houses,houses.dropFirst()) {
                precondition(b.x-a.x>(a.width+b.width)/2+30)
            }
        }
        precondition(houses.count==[6,6,8,8,4][city.zone] && city.ledges.count==[14,14,18,18,12][city.zone])
        if city.zone==4 {
            let palace=houses[1]
            precondition(palace.facade.asset=="skyPalace" && palace.x==CityCamp.width/2)
            precondition(palace.width>1100 && palace.height>600 && palace.surfaces.count==6)
            precondition(houses.allSatisfy{$0.height>420})
            precondition(SkyCitadel.signX==CityCamp.width/2-850)
            precondition(SkyCitadel.signX-100>houses[0].x+houses[0].width/2)
            precondition(SkyCitadel.signX+100<palace.x-palace.width/2)
        }
        if (2...3).contains(city.zone) {
            precondition(houses.allSatisfy{$0.x>=$0.width/2 && $0.x+$0.width/2<=CityCamp.width})
            precondition(houses.map{$0.facade.asset}==["jpOffice","jpWest","jpFlats","jpEast","jpOak","jpOak","jpGrill","jpMetro"].map{city.zone==3 ? JapanStreet.robotic($0):$0})
            for i in [0,2,4] {
                let a=houses[i],b=houses[i+1]
                let gap=b.x-a.x-(a.width+b.width)/2
                precondition((0...12).contains(gap) && a.height==b.height)
                precondition(a.height==JapanStreet.storey*Double(a.surfaces.count))
            }
        }
        for (a,b) in zip(houses,houses.dropFirst()) {
            precondition(a.hook(1).x < b.hook(-1).x)
            for left in a.surfaces {
                precondition(b.surfaces.allSatisfy{left.x+left.w/2 < $0.x-$0.w/2})
            }
        }
        var drawn=Set<Double>()
        // Check the actual render transforms, including the arrival camera
        // at the right edge. No floating shelves or parallax houses.
        for scroll in [0.0,925,CityCamp.width-game.w] {
            let base=scroll==925 ? -80.0:145.0
            game.draw={ink,im,r,_,_,flip,_ in
                guard case .art(let name)=ink else {return}
                precondition(name != prefix+"Bridge")
                guard houses.contains(where:{$0.facade.asset==name}) else {return}
                let house=houses.first{abs($0.x-r.midX-scroll)<0.001}!
                precondition(name==house.facade.asset && r.minY==base && r.height==house.height)
                precondition(abs(r.width-house.width)<0.001 && flip==house.mirrored)
                precondition(house.facade.size==Joint(Double(im.width),Double(im.height)))
                drawn.insert(house.x)
            }
            game.campTown(city,scroll,base)
            game.draw=nil
        }
        precondition(drawn.count==houses.count)
        for house in houses {
            let im=game.paint.fetch(.art(house.facade.asset))
            let ctx=CGContext(data:nil,width:im.width,height:im.height,bitsPerComponent:8,bytesPerRow:im.width*4,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(im,in:CGRect(x:0,y:0,width:im.width,height:im.height))
            let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
            for floor in house.surfaces {
                precondition(city.ledges.contains{$0.x==floor.x && $0.y==floor.y && $0.w==floor.w})
                let dx=(floor.x-house.x)*(house.mirrored ? -1:1)
                let left=Int(((house.width/2+dx-floor.w/2)/house.scale).rounded())
                let right=Int(((house.width/2+dx+floor.w/2)/house.scale).rounded())
                let row=Int(((house.height-floor.y)/house.scale).rounded())
                precondition(left>=0 && left<right && right<=im.width && row>=0 && row+3<im.height)
                for x in left..<right {
                    precondition((row...row+3).contains{bytes[($0*im.width+x)*4+3]>128},
                                 "Unsupported roof at \(house.facade.asset) (\(x),\(row))")
                }
            }
        }
        print("Zone \(city.zone): all \(houses.count) facades grounded, all \(city.ledges.count) walking surfaces backed by building pixels")
    }

    static func checkTown(_ game:Game,_ city:CityCamp) {
        let b=game.b,z=city.zone
        let seed=b.seed,foot=city.people.map(\.foot)
        checkStreet(game,city)
        let upstairs=[[1,4],[1,4,5],[1,4],[1,4],[1,4,5]]
        precondition(city.people.filter{$0.home.y>0}.map(\.sprite.role)==upstairs[z])
        precondition(city.people.filter{$0.sprite.animal}.count==2)
        let hostsEngineer=z==0 || z==2
        precondition(city.people.count==(hostsEngineer ? 8:7))
        precondition(city.people.indices.filter{city.people[$0].sprite.engineer} == (hostsEngineer ? [CityCamp.engineerIndex]:[]))
        for npc in city.people {
            let sprite=npc.sprite
            let ratio=sprite.height/(sprite.animal ? 122:HeroPose.height)
            if sprite.large {
                precondition(npc.home.y==0 && ratio==1)
                let art=game.paint.fetch(.art(sprite.asset))
                let radius=npc.radius+sprite.height*Double(art.width)/Double(art.height)/2
                let clearance=sprite.height
                precondition(city.ledges.allSatisfy{$0.y>clearance || abs($0.x-npc.home.x)>$0.w/2+radius})
            } else if sprite.small {precondition(ratio==0.5)}
            else {precondition(ratio==1)}
            precondition(npc.radius>0)
            if npc.home.y>0 {
                precondition(city.ledges.contains{$0.y==npc.home.y && $0.supports(npc.home.x-npc.radius) && $0.supports(npc.home.x+npc.radius)})
            }
        }
        for (i,npc) in city.people.enumerated() {
            for other in city.people.dropFirst(i+1) where other.home.y==npc.home.y {
                precondition(abs(other.home.x-npc.home.x)>other.radius+npc.radius+146)
            }
            precondition(city.gates.allSatisfy{npc.home.y>0 || abs($0.foot.x-npc.home.x)>npc.radius+146})
        }
        b.toggleHunt();b.cast(0);b.cast(Skill.teleport)
        let item=Gear(slot:0,level:1,rarity:0)
        b.p.piles=[GearPile(x:b.x,y:0,items:[item])]
        for _ in 0..<240 {b.tick(1.0/60)}
        precondition(b.enemies.isEmpty && b.invocations.isEmpty && b.queue.isEmpty && !b.hunter.enabled)
        precondition(b.hp==b.p.maxHP && b.seed==seed && b.p.piles.count==1)
        b.p.piles=[]
        precondition(city.people.indices.contains{abs(city.people[$0].foot.x-foot[$0].x)>10})
        for (i,npc) in city.people.enumerated() {
            precondition(npc.foot.y==0 || city.ledges.contains{$0.y==npc.foot.y && $0.supports(npc.foot.x)})
            b.x=npc.foot.x;b.y=npc.foot.y;game.act(.speak(i))
            precondition(city.speaking==i && city.line==0)
            game.act(.speak(i));precondition(city.line==1)
        }
        b.x=200;b.y=0;b.tick(0.02)
        precondition(city.speaking==nil)
        for l in city.ledges {
            let lower=city.ledges.filter{$0.y<l.y && abs($0.x-l.x)<(l.w+$0.w)*0.5}.max{$0.y<$1.y}
            let y=lower?.y ?? 0
            let tallAwning=(z>=2 && l.y-y>PlatformMotion.singleRise) || z==0 && y==0 && city.street.houses.contains {
                $0.facade.asset=="camp0House2" && $0.surfaces.first?.x==l.x
            }
            let maxRise=tallAwning ? PlatformMotion.doubleRise:PlatformMotion.singleRise
            precondition((68...maxRise).contains(l.y-y),"No approach to \(z) at \(l.x)")
            if let start=lower {
                b.x=(max(start.x-start.w/2,l.x-l.w/2)+min(start.x+start.w/2,l.x+l.w/2))/2
            } else {b.x=l.x}
            for fps in [30,60,120] {
                let dt=1.0/Double(fps)
                b.y=y;b.vx=0;b.vy=0;b.grounded=true;b.jump()
                var secondJump=tallAwning
                for _ in 0...fps*2 {
                    if secondJump && b.y>=y+112 && b.vy>0 {b.jump();secondJump=false}
                    b.tick(dt);if b.grounded {break}
                }
                precondition(b.grounded && b.y==l.y && b.y-b.camY<180,
                             "Zone \(z) at \(l.x), \(fps) FPS: expected \(l.y), landed at \(b.y)")
                b.descend()
                for _ in 0...fps {b.tick(dt);if b.grounded {break}}
                precondition(b.grounded && b.y==y)
            }
        }
        b.x=430;b.y=0;b.grounded=true;b.jump()
        for _ in 0..<40 {b.tick(1.0/120)}
        b.jump();b.tick(1.0/120)
        precondition(b.vy>800)
        for _ in 0..<240 {b.tick(1.0/120)}
        b.right=true
        for _ in 0..<2200 {b.tick(1.0/120);if b.nearGate != nil {break}}
        precondition(b.nearGate?.to==b.stage.id && b.y==0)
        b.release();b.vx=0
        b.p.reduced=true
        let still=city.people.map{$0.foot.x}
        for _ in 0..<120 {b.tick(1.0/60)}
        precondition(still==city.people.map{$0.foot.x})
        b.p.reduced=false
        // The roaming Engineer can reach the gate during the jump sweep.
        // Put the walker at home to test the unobstructed gate controls.
        if hostsEngineer {city.people[CityCamp.engineerIndex].foot=city.people[CityCamp.engineerIndex].home}
        for language in Language.allCases {
            game.act(.menu(.pause));game.act(.language(language));game.act(.resume)
            precondition(game.language==language && b.screen == .field)
            for role in 0...7 {
                let key=TownSprite(zone:z,role:role).nameKey
                precondition(!game.tr(key).isEmpty && game.tr(key) != key)
            }
            for key in ["camp.name.\(z)"]+city.street.spots.indices.flatMap({["camp.chat.\(z).\($0)","camp.tip.\($0)"]}) {
                precondition(game.tr(key) != key)
            }
            for width in [1067.0,1300,1440] {
                game.w=width
                b.cam=FieldCamera.left(at:b.x,viewWidth:width,worldWidth:b.worldWidth)
                game.render()
                let portal=game.buttons.first{$0.action == .warp}!.bounds
                precondition(abs(portal.midX-(b.nearGate!.foot.x-b.cam))<50 && portal.minY>=145-b.camY+119)
                for (i,button) in game.buttons.enumerated() {
                    let r=button.bounds
                    precondition(r.minX>=0 && r.minY>=0 && r.maxX<=width && r.maxY<=600)
                    for other in game.buttons.dropFirst(i+1) {
                        let overlap=r.intersection(other.bounds)
                        precondition(overlap.width<1 || overlap.height<1,"\(button.action) vs \(other.action)")
                    }
                }
                precondition(game.buttons.contains{$0.action == .hit})
                precondition(!game.buttons.contains{$0.action == .toggleHunt})
                precondition(game.buttons.filter{$0.action == .menu(.skills)}.count>=4)
                for row in 0...1 {precondition(game.buttons.contains{$0.action == .drink(row)})}
            }
        }
        game.act(.menu(.pause));game.act(.language(.th));game.act(.resume);game.w=1300
        print("Zone \(z): \(city.ledges.count) ascents and descents at 30/60/120 FPS, double jump, street to gate, safe area, walking, reduced motion and bilingual HUD passed")
    }

    // Rasterize the same transforms as SpriteKit. Two rectangles can intersect
    // even when the opaque part of a foot has detached from the costume.
    static func coverage(_ image:CGImage,_ r:CGRect,_ turn:Double,_ flip:Bool)->Set<Int> {
        let n=192
        let ctx=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x:r.midX-505+96,y:r.midY-200+20)
        ctx.rotate(by:turn)
        if flip {ctx.scaleBy(x:-1,y:1)}
        ctx.draw(image,in:rect(0,0,r.width,r.height))
        let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
        var visible=Set<Int>()
        for p in 0..<(n*n) where bytes[p*4+3]>64 {visible.insert(p)}
        return visible
    }

    static func checkSprites(_ game:Game) {
        var files=Set<String>()
        // Check the neck, hips and far legs in both directions, including
        // the stationary performance and the reduced-motion silhouette.
        for z in 0..<5 {
            for i in Array(0..<8)+(z==1 ? [9,10]:z==2 ? [TownSprite.engineerRole]:[]) {
                let npc=TownSprite(zone:z,role:i)
                precondition(files.insert(npc.asset).inserted)
                let raw=game.paint.fetch(.art(npc.asset))
                precondition(raw.width>170 && raw.height>299)
                let size=CGSize(width:raw.width,height:raw.height)
                let count=npc.winged ? (i==1 ? 3:2):npc.animal ? 4:2
                precondition(npc.legs.count==count && Set(npc.legs.map(\.part)).count==count)
                for leg in npc.legs {
                    let layer=game.paint.fetch(.resident(npc,leg.part)),crop=leg.frame(size)
                    precondition(crop.width==Double(layer.width) && crop.height==Double(layer.height))
                    precondition(CGRect(origin:.zero,size:size).contains(crop))
                }
                for dir in [-1.0,1] {
                    game.b.p.reduced=true
                    let urban=(z==2 || z==3) && !npc.animal
                    var still=0
                    game.draw={ink,_,r,turn,_,flip,_ in
                        if urban {
                            guard case .resident(let who,_)=ink else {preconditionFailure()}
                            precondition(who==npc)
                        } else {precondition(ink == .art(npc.asset) && r.height==npc.height && r.minY==200)}
                        precondition(turn==0 && flip==(dir<0))
                        still+=1
                    }
                    game.residentArt(npc,505,200,dir,1)
                    game.draw=nil
                    game.b.p.reduced=false
                    precondition(still==(urban ? count+2:1))
                    for frame in 0..<32 {
                        var bounds=CGRect.null,soles=CGRect.null,parts=[ResidentPart:Double]()
                        var pixels=[ResidentPart:Set<Int>]()
                        game.draw={ink,image,r,turn,_,flip,_ in
                            if case .resident(_,let part)=ink {
                                parts[part]=turn
                                if part == .body || part == .head {
                                    if urban {
                                        let span=part == .head ? npc.collar.y:1-npc.collar.y
                                        precondition(abs(r.height*span-(part == .head ? 49:HeroPose.height-49))<0.001)
                                    } else {precondition(r.height==npc.height)}
                                }
                                else {soles=soles.union(r)}
                                pixels[part]=coverage(image,r,turn,flip)
                            }
                            precondition(flip==(dir<0))
                            bounds=bounds.union(r)
                        }
                        let phase=Double(frame%16)/16
                        let gait=Gait(phase:phase,weight:frame<16 ? 1:0)
                        game.residentArt(npc,505,200,dir,phase*6,gait,speaking:true)
                        game.draw=nil
                        precondition(parts.count==count+2 && parts[.head] != parts[.body])
                        for (part,mask) in pixels where part != .body {
                            precondition(!mask.isDisjoint(with:pixels[.body]!),"Detached \(npc) \(part) frame \(frame)")
                        }
                        if urban {
                            let visible=pixels.values.reduce(into:Set<Int>()){$0.formUnion($1)}
                            let rows=visible.map{$0/192}
                            precondition(abs(Double(rows.max()!-rows.min()!+1)-HeroPose.height)<5)
                            precondition(pixels[.head]!.count>1200 && pixels[.body]!.count>720)
                        } else {
                            precondition(abs(bounds.height-npc.height)<npc.height*0.05 && abs(bounds.midX-505)<npc.height*0.15,"\(npc) frame \(frame) bounds \(bounds)")
                        }
                        precondition(abs(soles.minY-200)<(npc.performer ? 23:npc.winged ? 9:npc.height*0.035),"\(npc) frame \(frame) soles \(soles.minY)")
                    }
                }
            }
        }
        for rider in 0...1 {
            for robot in [false,true] {
                for step in 0..<162 {
                    let near=CyclePose(distance:Double(step),rider:rider,robot:robot,far:false)
                    let far=CyclePose(distance:Double(step),rider:rider,robot:robot,far:true)
                    precondition((near.pedal.toward(far.pedal,0.5)-near.hub).length<0.0001)
                    for pose in [near,far] {
                        precondition(abs((pose.knee-pose.hip).length-CyclePose.thigh)<0.0001)
                        precondition(abs((pose.knee-pose.ankle).length-CyclePose.calf)<0.0001)
                        precondition(pose.knee.x>pose.hip.x && pose.pedal.y>0.06)
                    }
                }
            }
        }
        precondition(files.count==43)
        game.paint.purge()
        print("43 residents, travellers and tourists, 2,752 walking and stationary poses with connected joints, 86 reduced-motion poses passed")
    }

    static func checkRenderedNameSize(_ game:Game) {
        for (screen,display) in [(CGSize(width:1180,height:820),2.0),(CGSize(width:852,height:393),3.0)] {
            let viewport=GameViewport(size:screen,tablet:display==2,displayScale:display)
            game.resize(viewport)
            let pixels=viewport.scale*display
            var texts=["Nuizoro","Quality Assurance","Engineer","ขวัญ","เจ้านิล","กุ้งเกี๊ยว","ดา","WWWWWWWWWWWW"]
            for lang in ["th","en"] {
                let file=URL(fileURLWithPath:lang+".lproj/Localizable.strings")
                let entries=try! PropertyListSerialization.propertyList(from:Data(contentsOf:file),format:nil) as! [String:String]
                texts += entries.filter{$0.key.hasPrefix("camp.local.")}.map{$0.value}
            }
            for text in texts {
                var background:CGRect?,checked=false
                game.draw={key,image,r,_,_,_,_ in
                    if case .nameplate=key {background=r}
                    guard case .label(_,let size,_,let outlined)=key,let plate=background else {return}
                    let factor=2*r.height/Double(image.height)
                    precondition(size==16 && outlined && abs(factor-0.7)<0.001,text)
                    precondition(abs(plate.height-18.9)<0.001 && plate.midY==r.midY,text)
                    let visible=game.paint.labelSizes[key]!
                    precondition(abs((plate.width-visible.width*factor)*pixels/2-8)<0.01,text)
                    precondition(visible.height*factor<=plate.height+0.001,text)
                    checked=true
                }
                game.characterName(text,500,300,0xffffff)
                precondition(checked)
            }
            game.draw=nil
            print("Verified \(texts.count) names at \(screen) with equal rendered scale, height and side padding")
        }
    }

    static func checkNames(_ game:Game,_ sprite:TownSprite,_ foot:Joint) {
        let b=game.b,npcName=game.tr(sprite.nameKey),playerName=game.p.displayName
        b.cam=FieldCamera.left(at:foot.x,viewWidth:game.w,worldWidth:b.worldWidth)
        b.camY=max(0,foot.y-71)
        let x=foot.x-b.cam,y=foot.y+145-b.camY
        for dx in [-152.0,-42,0,42,152] {
            b.x=foot.x+dx;b.y=foot.y
            var npc=[CGRect](),hero=[CGRect](),nameBackground:CGRect?,npcBackground:CGRect?,heroBackground:CGRect?
            var order=[String]()
            game.draw={ink,_,r,_,alpha,_,_ in
                if case .nameplate=ink {nameBackground=r}
                guard case .label(let name,let size,_,let outlined)=ink,alpha>0 else {return}
                if name==npcName || name==playerName {precondition(size==16 && outlined)}
                if name==npcName {npc.append(r);order.append(name);npcBackground=nameBackground}
                if name==playerName {hero.append(r);order.append(name);heroBackground=nameBackground}
            }
            game.world()
            game.draw=nil
            precondition(npc.count==1 && hero.count==1)
            let plate=sprite.nameplate(at:foot)
            precondition(abs(plate.width-184.0*0.7)<0.01)
            precondition(abs(plate.height-27.0*0.7)<0.01)
            precondition(abs(npc[0].midX-x)<0.01 && abs(npc[0].midY-y+16.0*0.7)<0.01)
            guard let frame=npcBackground else {fatalError("Missing NPC name background")}
            precondition(abs(frame.height-plate.height)<0.001 && frame.height==heroBackground?.height)
            precondition(abs(npc[0].height-hero[0].height)<0.001)
            precondition(abs(frame.midX-x)<0.01 && abs(frame.midY-npc[0].midY)<0.01)
            precondition(order == [npcName,playerName])
            precondition(abs(hero[0].midX-x-dx)<0.01 && abs(hero[0].midY-y+16*0.7)<0.01)
            if dx==0 {precondition(npc[0].intersects(hero[0]))}
        }
    }

    static func checkControls(_ game:Game) {
        let b=game.b
        b.p.level=100;b.p.unlockedClass=3;b.p.mastery.level=120
        for id in [1,3,6,9] {b.p.mastery.learn(id,base:100)}
        func bounds(_ action:Action)->CGRect {
            guard let button=game.buttons.first(where:{$0.action==action}) else {fatalError("Missing \(action)")}
            return button.bounds
        }
        func press(_ action:Action) {
            let r=bounds(action)
            game.touch(7,CGPoint(x:r.midX,y:r.midY),true)
        }
        func tap(_ action:Action) {press(action);game.touch(7,nil)}
        let fixed:[Action]=[.drink(0),.drink(1),.skill(0),.skill(1),.skill(2),.skill(3),.evade,.jump]
        b.load(1);game.render()
        let standard=fixed.map(bounds),primary=bounds(.hit)
        for z in 0..<5 {
            enter(b,z*10+1);game.render()
            let city=b.camp!,entry=Joint(b.x,b.y)
            precondition(fixed.map(bounds)==standard && bounds(.hit)==primary)
            press(.hit)
            precondition(b.swing>0 && b.held)
            for (i,npc) in city.people.enumerated() {
                b.x=npc.foot.x;b.y=npc.foot.y
                game.simulate(1.0/120);game.render()
                precondition(!b.held && city.speaking==nil && !game.buttons.contains{$0.action == .hit})
                precondition(bounds(.speak(i))==primary && fixed.map(bounds)==standard)
                game.touch(7,nil);tap(.speak(i))
                precondition(city.speaking==i)
                b.x=entry.x;b.y=entry.y
                game.simulate(1.0/120);game.render()
                precondition(city.speaking==nil && bounds(.hit)==primary && fixed.map(bounds)==standard)
            }
            for _ in 0..<120 {game.simulate(1.0/120)}
            precondition(b.queue.isEmpty && b.enemies.isEmpty)
        }
        let city=b.camp!,npc=city.people[0]
        b.x=npc.foot.x;b.y=npc.foot.y;game.render()
        tap(.skill(0))
        precondition(b.mp==b.p.maxMP-Double(b.p.skill(1).mp) && b.remaining(1)>0)
        tap(.skill(1));precondition(b.buffs[3]>0)
        b.hp=1;b.mp=0
        let stock=b.p.supplies.counts
        tap(.drink(0));tap(.drink(1))
        precondition(b.hp>1 && b.mp>0 && b.p.supplies.counts[0]==stock[0]-1 && b.p.supplies.counts[3]==stock[3]-1)
        for _ in 0..<120 {game.simulate(1.0/120)}
        precondition(b.queue.isEmpty && b.enemies.isEmpty && city.speaking==nil)
        for id in [MonsterCard.daruma,MonsterCard.takomaru] {
            b.p.book.collect(id,MonsterCard(id:id).minimum);precondition(b.p.book.toggle(id))
        }
        b.p.bindSkill(Skill.seeker,to:1);b.p.bindSkill(Skill.teleport,to:2)
        b.x=b.worldWidth-120;b.y=0;b.face=1;game.render()
        tap(.skill(0));tap(.skill(1))
        precondition(b.x==b.worldWidth-38 && b.cam==b.worldWidth-game.w)
        b.timers(1)
        for id in Skill.cardSkills {precondition(b.remaining(id)==b.p.skill(id).cooldown-1)}
        print("Camp pad matches field, 37 NPC switches, held attack cancellation, potions, buffs and card skills passed")
    }

    static func main() {
        let suite="SBS.Camp."+UUID().uuidString,root=URL(fileURLWithPath:"Art",isDirectory:true)
        let db=UserDefaults(suiteName:suite)!
        defer {db.removePersistentDomain(forName:suite)}
        let saves=Saves(db),game=Game(root,saves)
        game.w=1300;game.play(0)
        let b=game.b
        b.p.nickname="Roux"
        let signed=Game(root,Saves(db,accountID:UUID().uuidString))
        checkRenderedNameSize(signed)
        var requests=0
        signed.requestDeletion={requests+=1}
        signed.act(.deleteAccount)
        precondition(requests==0)
        signed.b.screen = .pause
        signed.settings()
        precondition(signed.buttons.contains{$0.action == .deleteAccount})
        signed.act(.deleteAccount)
        precondition(requests==1)
        precondition(!signed.buttons.contains{$0.action == .leaveGuest})
        var links=0,exits=0
        game.accountPanel={links+=1}
        game.requestGuestExit={exits+=1}
        let old=b.screen
        b.screen = .select
        game.act(.account);game.act(.leaveGuest)
        precondition(links==1 && exits==0)
        b.screen = .pause
        game.settings()
        precondition(game.buttons.contains{$0.action == .account} && game.buttons.contains{$0.action == .leaveGuest})
        precondition(!game.buttons.contains{$0.action == .deleteAccount})
        game.act(.account);game.act(.leaveGuest)
        precondition(links==2 && exits==1)
        b.screen=old;game.accountPanel=nil;game.requestGuestExit=nil
        checkSprites(game)
        precondition(!b.warpAllowed())
        // Atlas travel requires a purchased pass. Walking through a gate remains free.
        db.set(saves.warpNow!+Saves.warpPeriod,forKey:"shop.warp.guest")
        precondition(b.warpAllowed())
        checkRoutes(game)
        for z in 0..<5 {
            let target=z*10+1
            b.load(target)
            checkNames(game,b.traveler.sprite,b.traveler.foot)
            enter(b,target)
            for npc in b.camp!.people {checkNames(game,npc.sprite,npc.foot)}
            let city=b.camp!
            precondition(abs(city.qa.plate.width-184*0.7)<0.01 && abs(city.qa.plate.height-27*0.7)<0.01)
            if city.people.indices.contains(CityCamp.engineerIndex) {
                let foot=Joint(city.qa.x,0)
                city.people[CityCamp.engineerIndex].foot=foot
                let engineer=city.people[CityCamp.engineerIndex].sprite.nameplate(at:foot)
                precondition(city.qa.plate==engineer)
            }
            print("Zone \(z): player name stays centered and in front of resident and traveller names")
            enter(b,target)
            checkTown(game,b.camp!)
            enter(b,target)
            game.render()
            for _ in 0..<144 {b.tick(1.0/60)}
            capture(game,"Camp\(z)Entry")
            b.x=690;b.cam=0
            capture(game,"Camp\(z)")
            let animal=b.camp!.people.first{$0.sprite.animal}!
            b.x=animal.foot.x-126;b.y=animal.foot.y;b.camY=max(0,b.y-71)
            b.cam=FieldCamera.left(at:b.x,viewWidth:game.w,worldWidth:b.worldWidth)
            capture(game,"Camp\(z)Pet")
            let summit=b.camp!.people[4].home
            b.x=summit.x-94;b.y=summit.y;b.camY=b.y-71;b.cam=min(CityCamp.width-game.w,b.x-game.mid)
            for _ in 0..<50 {b.tick(1.0/60)}
            game.act(.speak(4));precondition(b.camp?.speaking==4)
            capture(game,"Camp\(z)High")
            b.x=b.gates[0].foot.x;b.y=0;b.camY=0;b.cam=CityCamp.width-game.w;b.tick(1.0/60)
            capture(game,"Camp\(z)Exit")
            b.x=415;b.y=0;b.cam=0;b.tick(1.0/60)
            game.w=1067;game.inset=16;game.bottom=12
            game.act(.menu(.pause));game.act(.language(.en));game.act(.resume)
            if z==3 {capture(game,"CompactEnglish")}
            game.act(.menu(.pause));game.act(.language(.th));game.act(.resume)
            game.w=1300;game.inset=80;game.bottom=25
            let townAssets=game.paint.cache.keys.compactMap {ink -> String? in
                if case .art(let name)=ink,name.hasPrefix("camp") {return name}
                return nil
            }
            // The modern riverfront has street lights but no hanging lanterns or curbside props.
            let fixtures = z<=1 ? ["Post"]:[]
            let names = (z==0 ? ["House0","House1","House2"]:[]) + fixtures
            if z==4 {
                precondition(city.street.houses.allSatisfy{game.paint.cache[.art($0.facade.asset)] != nil})
                precondition(game.paint.cache[.art("skySign")] != nil)
            }
            if (1...3).contains(z) {
                precondition(game.paint.cache[.art(z==1 ? "neonQA":z==2 ? "jpQA":"neoQA")] != nil)
                precondition(city.street.houses.allSatisfy{game.paint.cache[.art($0.facade.asset)] != nil})
            } else {precondition(game.paint.cache[.art("neonQA")]==nil)}
            let expected = Set(names.map{"camp\(z)"+$0} + ((1...3).contains(z) ? []:["campQualityAssurance"]))
            precondition(Set(townAssets)==expected, "Unexpected camp assets for zone \(z): \(townAssets)")
        }
        b.x=b.gates[0].foot.x;b.y=0;game.act(.warp);game.render()
        precondition(!game.paint.cache.keys.contains{if case .art(let name)=$0 {return name.hasPrefix("camp")};return false})
        precondition(!game.paint.cache.keys.contains{if case .qa=$0 {return true};return false})
        print("All camps captured, old town art released on zone changes and field entry")
        checkControls(game)
    }
}
