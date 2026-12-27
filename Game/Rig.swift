import Foundation

// A local pose is always Y-up. Distances are in hundredths of standing height.
// Horizontal reflection happens once at the renderer boundary.
struct Joint:Equatable,Codable {
    let x,y:Double
    init(_ x:Double,_ y:Double){self.x=x;self.y=y}
    static let zero=Joint(0,0)
    static func +(_ a:Joint,_ b:Joint)->Joint {Joint(a.x+b.x,a.y+b.y)}
    static func -(_ a:Joint,_ b:Joint)->Joint {Joint(a.x-b.x,a.y-b.y)}
    static func *(_ a:Joint,_ b:Double)->Joint {Joint(a.x*b,a.y*b)}
    func rotated(_ r:Double)->Joint {Joint(x*cos(r)-y*sin(r),x*sin(r)+y*cos(r))}
    func toward(_ other:Joint,_ amount:Double)->Joint {self+(other-self)*amount}
    var length:Double {hypot(x,y)}
    var angle:Double {atan2(y,x)}
}

func eased(_ v:Double,_ a:Double=0,_ b:Double=1)->Double {
    let t=((v-a)/(b-a)).clamped(0,1)
    return t*t*(3-2*t)
}

// A clamped two-link chain, including its reachable endpoint. Never resize a
// segment to reach a target. The bend sign selects the side of the elbow/knee.
struct Chain {
    let start,joint,end:Joint
    init(_ from:Joint,_ target:Joint,_ upper:Double,_ lower:Double,_ bend:Double) {
        start=from
        let vector=target-from
        let distance=vector.length.clamped(abs(upper-lower)+0.0001,upper+lower-0.0001)
        let axis=vector.length<0.0001 ? Joint(0,-1):vector*(1/vector.length)
        let along=(upper*upper-lower*lower+distance*distance)/(2*distance)
        let side=sqrt(max(0,upper*upper-along*along))
        joint=from+axis*along+Joint(-axis.y,axis.x)*(bend*side)
        end=from+axis*distance
    }
    var upperTurn:Double {(joint-start).angle+Double.pi/2}
    var lowerTurn:Double {(end-joint).angle+Double.pi/2}
}

struct Gait {
    var phase=0.0,weight=0.0
    // One cycle covers a left and a right step, measured in standing heights.
    static let heroStride=1.10,heroContact=0.30
    static let maxCyclesPerSecond=2.1
    private(set) var cycle=heroStride
    static let heroHeight=108.0
    // World distance per SPD point. Stats and network profiles stay in SPD.
    static let walkScale=0.784
    mutating func advance(_ delta:Double,_ stride:Double,_ dt:Double) {
        let moving=abs(delta)>0.0001 && stride>0
        if moving {
            phase+=delta/stride
            phase-=floor(phase)
        }
        weight=(weight+(moving ? dt/0.085 : -dt/0.115)).clamped(0,1)
    }
    // At high SPD, cover the extra distance in flight rather than cycling
    // the knees faster or stretching the leg beyond its reach.
    static func heroCycle(_ distance:Double,_ height:Double,_ dt:Double)->Double {
        guard dt>0 else {return heroStride}
        return max(heroStride,abs(distance)/(height*dt*maxCyclesPerSecond))
    }
    mutating func advanceHero(_ distance:Double,_ dt:Double,height:Double=heroHeight) {
        guard dt>0 else {return}
        if abs(distance)>0.0001 {
            let next=Self.heroCycle(distance,height,dt)
            // Preserve the planted foot when a speed buff starts or ends.
            if abs(next-cycle)>1e-6 {
                let half=phase>=0.5 ? 0.5:0
                let t=phase-half,oldContact=contact
                cycle=next
                phase=half+(t<oldContact ? t*contact/oldContact:
                    contact+(t-oldContact)*(0.5-contact)/(0.5-oldContact))
            }
        }
        advance(distance,height*cycle,dt)
    }
    var contact:Double {Self.heroContact*Self.heroStride/cycle}
    func heroFoot(_ offset:Double)->Joint {
        let t=phase+offset-floor(phase+offset)
        let length=100*cycle,reach=50*Self.heroStride*Self.heroContact
        if t<=contact {return Joint(reach-length*t,0)}
        // Brake just beyond toe-off and reverse that path before landing.
        // Position and velocity match at both ends of each arc.
        let travel=(t-contact)*length,flight=length-2*reach
        let turn=4.4,limit=reach+turn/2
        let edge=min(travel,flight-travel)
        let x:Double
        if edge<turn {
            x=(travel<flight/2 ? -1:1)*(reach+edge*(1-edge/(2*turn)))
        } else {
            x=limit*(2*eased(travel,turn,flight-turn)-1)
        }
        let lift=sin(.pi*travel/flight)
        return Joint(x,5.4*lift*lift)
    }
    // During contact, local foot velocity cancels world travel. Explicit
    // endpoint derivatives avoid popping on lift-off and touch-down.
    func foot(_ offset:Double,_ stride:Double,_ contact:Double,_ lift:Double)->Joint {
        let t=phase+offset-floor(phase+offset)
        let reach=stride*contact*0.5
        if t<=contact { return Joint(reach-t*stride,0) }
        let u=(t-contact)/(1-contact)
        let dx=reach*(2*eased(u)-1)-stride*(1-contact)*u*(1-u)*(1-2*u)
        let dy=sin(.pi*u)
        return Joint(dx,lift*dy*dy)
    }
}

struct RigPainter {
    let game:Game
    var bank=0.0,showcase=false
    let x,y,scale,dir,alpha:Double
    init(_ game:Game,_ x:Double,_ y:Double,_ height:Double,_ direction:Double,_ alpha:Double=1) {
        self.game=game;self.x=x;self.y=y;scale=height/100;dir=direction;self.alpha=alpha
    }
    func point(_ p:Joint)->Joint {
        let pivot=Joint(0,50)
        let q=bank==0 ? p:pivot+(p-pivot).rotated(bank)
        return Joint(x+dir*q.x*scale,y+q.y*scale)
    }
    // Anchor is fractional, measured from the bottom-left of source art.
    func part(_ name:String,_ at:Joint,_ height:Double,_ turn:Double=0,
              _ u:Double=0.5,_ v:Double=0.5,_ opacity:Double=1,_ reverse:Bool=false,_ widthFactor:Double=1) {
        layer(.art(name),at,height,turn,u,v,opacity,reverse,widthFactor)
    }
    func layer(_ k:Ink,_ at:Joint,_ height:Double,_ turn:Double=0,
               _ u:Double=0.5,_ v:Double=0.5,_ opacity:Double=1,_ reverse:Bool=false,_ widthFactor:Double=1,
               glow:WeaponGlow?=nil,glints:WeaponGlints?=nil) {
        let im=game.paint.fetch(k)
        let width=height*Double(im.width)/Double(im.height)*widthFactor
        let center=point(at+Joint((0.5-u)*width*(reverse ? -1:1),(0.5-v)*height).rotated(turn))
        let rotation=(turn+bank)*dir,flip=(dir<0) != reverse
        if let glow {
            // Let the weapon's own silhouette occlude both layers of light.
            game.glow(k,glow,center.x,center.y,width*scale,height*scale,opacity*alpha,rotation,flip)
            if showcase {
                // A second, broader contour keeps the gold readable at portrait size.
                // The held weapon and the near hand are still drawn over both layers.
                game.glow(k,glow,center.x,center.y,width*scale,height*scale,opacity*alpha*0.56,rotation,flip,bloom:true)
            }
            if let glints,!game.p.reduced {
                let points=glints.points(game.paint,k,height)
                game.weaponGlints(points,glints.overlap(points.count),glow,center,rotation,flip,scale,opacity*alpha)
            }
        }
        game.send(k,center.x,center.y,width*scale,height*scale,opacity*alpha,rotation,flip)
    }
    func string(_ a:Joint,_ b:Joint) {
        let p=point((a+b)*0.5)
        game.send(.panel(4,4,0,0xfff7ca,0x97ffe7,-1),p.x,p.y,(b-a).length*scale,0.94*scale,alpha,(b-a).angle*dir)
    }
}
