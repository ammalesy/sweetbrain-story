import Foundation

extension Pattern {
    // The catalogue selects a signature move. Normal foes use only one
    // line of fire or one impact area, even for a multi-shot template.
    var single:Pattern {
        switch self {
        case .fan,.triple,.beam:return .bolt
        case .ring:return .mine
        default:return self
        }
    }
    var closeRange:Bool {self == .leap || self == .rush || self == .quake}
    // Quake is cast up close but damages the ground around the caster.
    var groundArea:Bool {self == .mine || self == .rain || self == .quake}
}

extension Foe {
    func leapLift(_ t:Double)->Double {pattern == .leap ? sin(t*Double.pi)*(boss ? 218:118):0}
    var rainSpread:Int {boss ? 3:0}
    var mineSpread:Int {boss ? 1:0}
    var mineRadius:Double {57}
    var rainRadius:Double {boss ? 24:17}
    var collisionWidth:Double {info.size*0.42+19}
    var quakeRadius:Double {boss ? 253:154}
    // Stagger adjacent spawns without consuming the loot or combat RNG.
    // Lock the move when casting starts. Preview uses offsets without advancing combat.
    func nextPattern(offset:Int=0)->Pattern {
        if boss {
            let moves=Species.cycles[species-25]
            return moves.isEmpty ? info.style:moves[(seq+offset)%moves.count]
        }
        let signature=info.style.single
        let melee:Pattern=signature.closeRange ? signature:(info.air || species%2==0 ? .leap:.rush)
        let ranged:Pattern=signature == .wave ? .wave:.bolt
        let area:Pattern=signature == .rain || signature == .mine ? signature:(species%2==0 ? .rain:.mine)
        let start=signature==melee ? 0:signature==ranged ? 1:2
        switch (start+seq+offset+max(0,spawnID)/2)%3 {
        case 0:return melee
        case 1:return ranged
        default:return area
        }
    }
}

extension Battle {
    // The camera follows at 42% and clamps at the map ends. The visible
    // distance to either side of the hero is therefore not a fixed radius.
    func bossInView(_ f:Foe)->Bool {
        let half=f.info.size*0.42,bottom=camY-145
        return f.boss && f.hp>0 && x>=cam && x<=cam+viewWidth &&
            f.x+half>=cam && f.x-half<=cam+viewWidth &&
            f.y+f.info.size>=bottom && f.y<=bottom+600
    }
    func think(_ f:Foe,_ dt:Double) {
        let oldX=f.x,ordinaryMove=f.flight==nil && !(f.escaping && f.fleeWait<=dt) && f.duration<=0 && f.cast<=0 && f.stun<=0
        defer {
            if let stride=Foe.strides[f.species] {
                f.gait.advance(ordinaryMove ? (f.x-oldX)*f.face:0,stride*f.info.size,dt)
            }
            // Hovering in place still counts as resting. Ease out as the next action starts.
            let resting=abs(f.x-oldX)<0.0001 && f.flight==nil && f.duration<=0 &&
                f.cast<=0 && f.strike<=0 && f.stun<=0 && f.flash<=0
            f.idleWeight=(f.idleWeight+dt*(resting ? 4 : -9)).clamped(0,1)
        }
        let attackStep=dt*f.attackRate
        f.flash-=dt;f.strike-=f.boss ? attackStep:dt;f.stun-=dt
        if f.stun>0 {return}
        if f.boss {
            let flying=flee(f,dt)
            recoverAfterEscape(f,dt)
            if flying {return}
        }
        let dx=x-f.x, distance=abs(dx),dy=y+43-f.mid
        let low=max(40,f.bounds.lowerBound),high=min(stage.width-40,f.bounds.upperBound)
        let c=f.info.color
        if f.duration>0 {
            f.moveAge+=f.boss ? attackStep:dt
            let t=min(1,f.moveAge/f.duration)
            if f.pattern == .beam {
                if t>=1 {f.duration=0}
                return
            }
            f.x=f.origin+(f.target-f.origin)*t
            f.y=f.takeoff+f.leapLift(t)
            if abs(dx)<f.collisionWidth && abs(dy)<f.info.size*0.38+38 {
                let before=hp
                hurt(f.damage,f.x,sourceLevel:f.level,fromBoss:f.boss,sourceAccuracy:f.reference.accuracy)
                if hp<before {contactArt(f,x,y)}
            }
            if f.boss && Int(age*120)%6==0 {fx(.smoke,f.x,f.y+15,c,f.info.size,0.2)}
            if t>=1 {
                f.duration=0;shake=max(shake,f.boss ? 6:1)
                if let art=f.motif {
                    fx(.monsterImpact(art),f.x,f.y+16,c,2*f.collisionWidth,0.35)
                } else {
                    fx(.burst,f.x,f.y+20,c,f.boss ? 248:126,0.3);sparks(f.x,f.y+13,c,11)
                }
                if f.boss {fire(f,.wave)}
            }
            return
        }
        if f.cast>0 {
            f.cast-=attackStep
            if f.cast<=1e-9 {
                f.cast=0
                f.strike=0.28; f.timer=f.boss ? 5.2:1.85+Double(f.species%5)*0.14
                // One release per cast, including fans, ground echoes and landing waves.
                if f.boss {play(.combat(.boss(f.species,f.pattern)))}
                fire(f,f.pattern);f.seq+=1
            }
            return
        }
        if f.info.air {
            let destination=f.base+42+sin(age*3.3+f.home)*12
            f.y+=(destination-f.y)*(1-expDecay(9*dt))
        } else if f.y != f.base {
            // An airborne species can be grounded by an admin while already spawned.
            f.y=f.base
        }
        if concealed || p.veiled {
            f.active=false
        } else if f.boss && bossInView(f) {
            f.active=true
        } else if abs(dy)>(f.boss ? 360:280) || distance>(f.boss ? 935:610) {
            f.active=false
        } else if distance<(f.boss ? 724:345) || f.hp<f.full {f.active=true}
        if f.active {
            f.timer-=attackStep
            f.face=dx>0 ? 1:-1
            let pattern=f.nextPattern()
            let melee=pattern.closeRange
            let gap = melee ? (pattern == .quake ? 92.0:157.0):262.0
            if distance>gap { f.x=(f.x+f.face*f.pace*dt*(f.fury ? 1.48:1)).clamped(low,high) }
            if f.timer<=1e-9 && (distance<(melee ? gap+82:581) || f.boss || f.timer < -2) {
                f.pattern = melee && (distance>gap+135 || abs(dy)>135) && !f.boss ? .bolt:pattern
                f.charge = f.boss ? 1.30:0.56+Double(f.species%4)*0.045
                f.cast=f.charge;f.aimY=y+44
                f.target=x
                if f.pattern == .rush || f.pattern == .leap {
                    f.target=(x+(f.pattern == .rush ? f.face*97:0)).clamped(low,high)
                }
                if f.boss {play(.warning)}
            }
        } else {
            f.patrolTime+=dt*(1.05+Double(f.species%5)*0.11)
            let amplitude=min(46,f.range)
            let target=f.home+amplitude*sin(f.patrolTime)*(Int(f.home)%2==0 ? -1:1)
            f.x+=(target-f.x).clamped(-dt*f.pace,dt*f.pace)
            if abs(f.x-oldX)>0.001 {f.face=f.x>oldX ? 1:-1}
        }
    }
    func fire(_ f:Foe,_ move:Pattern) {
        let boss=f.boss,pattern=boss ? move:move.single
        let hue=f.info.color,angle=atan2(f.aimY-f.mid,f.target-f.x)
        let v=f.shotSpeed
        func shot(_ px:Double,_ py:Double,_ a:Double,_ r:Double,_ delay:Double=0,_ speed:Double=1) {
            // At opposite screen edges a slow aimed shot can need more than
            // 3.1 s. Size its lifetime to the original aim, never track a dodge.
            let aimed=boss && (pattern == .fan || pattern == .bolt || pattern == .triple)
            // Keep travel distance constant as field projectile speeds change.
            let life=aimed ? max(3.1,hypot(f.target-px,f.aimY-py)/(v*speed)+0.1):3.1/f.projectileScale
            bullets.append(Bullet(x:px,y:py,vx:v*cos(a)*speed,vy:v*sin(a)*speed,damage:f.projectile,r:r,color:hue,life:life,kind:pattern,delay:delay,sourceLevel:f.level,spell:f.spell,fromBoss:f.boss,sourceAccuracy:f.reference.accuracy,motif:f.motif,began:age+delay))
        }
        if boss {fx(.seal,f.x,f.mid,hue,322,0.47);shake=5}
        sparks(f.x,f.mid,hue,boss ? 24:3)
        switch pattern {
        case .beam:
            // One damage check at release. The residual light never hits twice.
            f.duration=0.64;f.moveAge=0
            let beam=CoreBeam(f,worldWidth)
            if beam.hits(Joint(x,y+44)) {
                hurt(f.projectile,f.x,sourceLevel:f.level,spell:f.spell,fromBoss:true,sourceAccuracy:f.reference.accuracy)
            }
        case .leap,.rush:
            f.origin=f.x;f.takeoff=f.y;f.duration=pattern == .leap ? 0.52:0.35;f.moveAge=0
        case .fan,.ring,.bolt,.triple:
            let count = pattern == .bolt ? 1:pattern == .ring ? 18:pattern == .fan ? 9:3
            for i in 0..<count {
                let arc=pattern == .ring ? 2*Double.pi*Double(i)/Double(count) : (pattern == .fan ? Double(i-count/2)*0.255:0)
                shot(f.x,f.mid,angle+arc,boss ? 19:14,pattern == .triple ? 0.19*Double(i):0)
            }
        case .wave:
            if boss {
                for side in [-1.0,1] {
                    shot(f.x,f.y+27,side<0 ? .pi:0,30)
                    shot(f.x,f.y+27,side<0 ? .pi:0,26,0.32)
                }
            } else {shot(f.x,f.y+27,f.target<f.x ? .pi:0,20)}
        case .quake:
            let radius=f.quakeRadius
            if let art=f.motif {
                fx(.monsterImpact(art,ground:true),f.x,f.y+16,hue,2*radius,0.47)
            } else {fx(.columns,f.x,f.y+16,hue,radius*1.9,0.47)}
            if abs(x-f.x)<radius && abs(y-f.y)<94 {hurt(f.damage,f.x,sourceLevel:f.level,fromBoss:f.boss,sourceAccuracy:f.reference.accuracy)}
            if boss {fire(f,.wave)}
        case .mine:
            for n in -f.mineSpread...f.mineSpread {
                let tx=f.target+Double(n)*172
                if boss {fx(.whirl,tx,f.aimY,hue,157,0.69)}
                bullets.append(Bullet(x:tx,y:f.aimY,vx:0,vy:0,damage:f.projectile,r:f.mineRadius,color:hue,life:0.58,kind:.mine,sourceLevel:f.level,spell:f.spell,fromBoss:f.boss,sourceAccuracy:f.reference.accuracy,motif:f.motif,began:age))
            }
        case .rain:
            for i in -f.rainSpread...f.rainSpread {
                shot(f.target+Double(i)*121,f.aimY+420,-Double.pi/2,f.rainRadius,Double(abs(i))*0.08,1.34)
            }
        }
    }
}

// All attack durations use the boss's combat clock. Relocation instead
// runs on the same unscaled field clock as movement and respawns.
struct BossFlight:Codable {
    let origin:Joint,destination:Double
    var elapsed=0.0
    static let duration=1.12,interval=30.0
    var t:Double {(elapsed/Self.duration).clamped(0,1)}
    var lift:Double {sin(.pi*t)}
    var tuck:Double {eased(t,0,0.18)*(1-eased(t,0.78,1))}
}
extension Battle {
    // Recovery follows field time, independent of attack speed and distance.
    private func recoverAfterEscape(_ f:Foe,_ dt:Double) {
        guard let clock=f.recoveryClock else {return}
        guard f.hp>0,f.hp<f.full else {f.recoveryClock=nil;return}
        let elapsed=clock+dt
        let ticks=floor(elapsed+1e-9)
        f.recoveryClock=max(0,elapsed-ticks)
        guard ticks>0 else {return}
        let restored=min(f.full-f.hp,f.full*0.02*ticks)
        f.hp+=restored
        if f.hp>=f.full {f.recoveryClock=nil}
        fx(.number,f.x,f.mid+74,0x78ffc3,25,0.8,0,68,0,"+\(Int(restored).formatted())")
        if !p.reduced {fx(.seal,f.x,f.mid,0x56ffbe,f.info.size*1.2,0.45)}
    }
    private func flee(_ f:Foe,_ dt:Double)->Bool {
        // The cooldown continues even when healing takes HP above 10%.
        f.fleeWait=max(0,f.fleeWait-dt)
        guard f.flight != nil || f.escaping else {return false}
        if f.flight==nil {
            guard f.fleeWait<=1e-8 else {return false}
            // Move to a reachable patch of the continuous ground lane.
            // Keep clear of both gates, the hero and the last combat site.
            let choices=stride(from:310.0,through:stage.width-310,by:50).filter {
                abs($0-f.x)>stage.width*0.23 && abs($0-x)>780
            }
            guard !choices.isEmpty else {return false}
            let next=choices[random(choices.count)]
            f.flight=BossFlight(origin:Joint(f.x,f.y),destination:next)
            f.fleeWait=BossFlight.interval
            f.recoveryClock=0
            f.face=next>f.x ? 1:-1
            f.cast=0;f.duration=0;f.moveAge=0;f.strike=0;f.active=false
            f.timer=max(f.timer,1.2)
            play(.warning);sparks(f.x,f.y+26,f.info.color,23)
            fx(.seal,f.x,f.y+28,f.info.color,240,0.35)
        }
        guard var arc=f.flight else {return false}
        arc.elapsed+=dt
        let tx=arc.destination
        let landing=f.base+(f.info.air ? 42:0)
        let old=Joint(f.x,f.mid)
        f.x=arc.origin.x+(tx-arc.origin.x)*eased(arc.t,0.05,0.95)
        // A low takeoff gives the player a clear view below the HUD.
        let arcHeight=arc.lift*(104+114*eased(arc.t,0.14,0.49))
        f.y=arc.origin.y+(landing-arc.origin.y)*eased(arc.t)+arcHeight
        if !p.reduced && Int(arc.elapsed*30)>Int((arc.elapsed-dt)*30) {
            let trail=old-Joint(f.x,f.mid)
            fx(.spark,old.x,old.y,f.info.color,64,0.26,trail.x*2,trail.y*2,trail.angle)
            fx(.smoke,old.x,old.y-52,f.info.color,118,0.2)
        }
        f.flight=arc
        if arc.t>=1 {
            f.flight=nil;f.home=tx;f.y=landing;f.patrolTime=0
            f.face=x<tx ? -1:1
            sparks(tx,landing+18,f.info.color,18)
            fx(.burst,tx,landing+12,f.info.color,190,0.33)
        }
        return true
    }
}

// The emitter sits on the ruby in the chest. Use the locked aim for both
// the warning and the hit test, extending the ray to the map boundary.
struct CoreBeam {
    let start,axis:Joint
    let length:Double
    let radius=53.0
    init(_ f:Foe,_ width:Double) {
        start=Joint(f.x+f.face*f.info.size*0.047,f.y+f.info.size*0.65)
        let vector=Joint(f.face*max(76,(f.target-start.x)*f.face),f.aimY-start.y)
        axis=vector*(1/vector.length)
        length=max(0,((f.face>0 ? width:0)-start.x)/axis.x)
    }
    func hits(_ target:Joint)->Bool {
        let v=target-start
        return (0...length).contains(v.x*axis.x+v.y*axis.y) && v.x*axis.x>=0 &&
            abs(v.x*axis.y-v.y*axis.x)<=radius+18
    }
}
