import Foundation

extension Gear {
    // Columns: sword, staff, bow, daggers, helm, armor, gloves, boots, ring.
    // The same weapon slot can be previewed by any job. Names are presentation
    // data only: neither the original gear ID nor the six-piece set changes.
    private static let fieldNames=[
        ["Berry","Dewdrop","Sprig","Briar","Budcap","Leafwrap","Thimble","Pipstep","Clover"],
        ["Bramble","Petalwish","Wildvine","Rosebite","Foxglove","Mossguard","Acorn","Fernskip","Bluebell"],
        ["Honeyedge","Nectar","Hivewind","Twin Sting","Beecrest","Ambercoat","Waxgrip","Pollen","Suncomb"],
        ["Moonfall","Selene","Crescent","Eclipse","Stargaze","Lunaveil","Pearlgrip","Mistwalk","Halo"],
        ["Thornbrand","Briarheart","Bramblewing","Barbs","Hazel","Rosemail","Vineclasp","Barkstride","Ivy Knot"],
        ["Sunforge","Gearlight","Sundial","Cogfang","Rivet","Brasswall","Anvil","Piston","Gyro"],
        ["Emberlash","Cinder","Fireflight","Ashfang","Flare","Pyreplate","Sparkhold","Coalstep","Afterglow"],
        ["Glacier","Snowbell","Hailstorm","Frostbite","Rime","Winterhide","Chillgrip","Icebound","Aurora"],
        ["Prism","Mirage","Lightbeam","Gemshard","Quartz","Opaline","Amethyst","Glimmer","Facet"],
        ["Nightfall","Twilight","Vesper","Shadefang","Omen","Duskveil","Gloom","Nightstep","Umbra"],
        ["Nova","Celestia","Orbit","Comet","Zenith","Stardust","Nebula","Skydrift","Infinity"]
    ]
    private static let bossNames=[
        ["Ivory","Lotus","White Rain","Twin Tusk","Royal Crest","Pearl Guard","Jade Palm","Cloudwalk","Siam Seal"],
        ["Garuda","Sunwing","Skyfire","Red Talon","Plume","Stormplate","Skyclaw","Firestep","Dawnseal"],
        ["Kagan","Spiritfire","Yokai","Oni Fang","Demonhorn","Iron Oath","Wrath","Ashstride","Soulbind"],
        ["Rift","Voidpulse","Starwyrm","Voidfang","Riftcrest","Wyrmhide","Drakeclaw","Voidstep","Abyss"],
        ["Axiom","Genesis","Radiance","Paradox","Empyrean","Eternity","Dominion","Ascension","Omega"]
    ]
    func name(for job:Int)->String {
        let column=slot==0 ? job:slot+3
        let prefix=starred ? "Rare ":""
        if let bossID {
            let title=Self.bossNames[bossID-Species.bosses.lowerBound][column]
            // Older or custom drops can belong to a different level band.
            return prefix+title+(level==Self.bossLevel(bossID) ? "":" \(level)")
        }
        return prefix+Self.fieldNames[level/10][column]
    }
    var name:String {name(for:0)}
}
