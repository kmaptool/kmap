import Foundation

/// Not routable.
struct AerialwayPass: RulePass {
    let words: StyleWords

    var rules: String {
        let cableCar = words("aerialway.cable-car")
        let chairLift = words("aerialway.chairlift")
        let dragLift = words("aerialway.drag-lift")
        let zipLine = words("aerialway.zip-line")
        return """
            # --- kmap: aerialways ---------------------------------------------
            # Cable cars on 0x38, lifts on 0x25. Not routable.

            (aerialway=cable_car | aerialway=gondola | aerialway=mixed_lift | aerialway=funicular) & name!=* { name '\(cableCar)' }
            aerialway=chair_lift & name!=* { name '\(chairLift)' }
            (aerialway=drag_lift | aerialway=t-bar | aerialway=j-bar | aerialway=platter | aerialway=rope_tow | aerialway=magic_carpet) & name!=* { name '\(dragLift)' }
            aerialway=zip_line & name!=* { name '\(zipLine)' }

            (aerialway=cable_car | aerialway=gondola | aerialway=mixed_lift | aerialway=funicular) [0x38 resolution 20]  # kmap: not the lift's number
            aerialway=chair_lift [0x25 resolution 20]
            (aerialway=drag_lift | aerialway=t-bar | aerialway=j-bar | aerialway=platter | aerialway=rope_tow | aerialway=magic_carpet | aerialway=zip_line) [0x25 resolution 21]
            aerialway=goods [0x25 resolution 23]
            """
    }

    func apply(to files: RuleFiles, log: Log) throws {
        guard try files.insertBeforeFinalize(rules, marked: "# --- kmap: aerialways", into: "lines") else { return }
        log.append("aerialways drawn: cable cars, chair lifts, drag lifts")
    }
}
