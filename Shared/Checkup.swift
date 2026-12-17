import Foundation

enum FTModel: String, CaseIterable, Codable {
    case fifteen = "iPhone 15", seventeen = "iPhone 17", eighteen = "iPhone 18 Pro"
    var lenses: [String] { ["Front","0.5× Ultra Wide","1× Main"] + (self == .eighteen ? ["Rear telephoto"] : []) }
}
struct FTStep: Identifiable {
    let group, title, instruction: String
    var optional: Bool {
        ["Wireless charging","USB data","Face ID","Receiver","Proximity","Mobile data","NFC","Bluetooth"].contains(title)
    }
    var immediate:Bool { ["Order match","Setup","Swelling or separation"].contains(title) }
    var id: String { group + "/" + title }
    init(_ group:String,_ title:String,_ instruction:String) {
        self.group = group; self.title = title; self.instruction = instruction
    }
}
enum FTObservation:String,Codable,CaseIterable {
    case pass = "Worked", problem = "Issue", uncertain = "Unsure", skipped = "Skipped"
}
struct FTRecord:Codable {
    let outcome: FTObservation
    let note:String
    let time:Date
    var evidence:String?
}
struct FTInspection:Codable,Identifiable {
    var id = UUID()
    let model: FTModel
    var created = Date()
    var log = [String:[FTRecord]]()
    var steps:[FTStep] {
        var list:[FTStep] = []
        func add(_ group:String,_ title:String,_ detail:String) { list.append(FTStep(group,title,detail)) }
        add("Arrival","Order match","Compare the box, receipt, colour and storage with Settings → General → About. Confirm the selected model before continuing.")
        add("Arrival","Swelling or separation","Check for bulging, lifting glass or separation. If present, stop using and charging the phone. Report Issue and contact the seller.")
        add("Arrival","Enclosure","Under angled light inspect the frame, back glass, camera surrounds and seams. Stop if glass is lifting or there is visible swelling.")
        add("Arrival","Display glass","Check the unlit screen under angled light for scratches, cracks and separation.")
        add("Arrival","Setup","Check that setup completes without asking for someone else’s Apple Account or unexpected organisation management.")
        add("Arrival","Parts and service","In Settings → General → About, check for unexpected parts or unfinished repairs. Absence of a history section alone cannot verify originality.")
        add("Arrival","Battery condition","Open Settings → Battery → Battery Health. Record maximum capacity, cycles and first use. Flag service warnings or a history inconsistent with the sale.")
        for button in ["up","down"] {
            add("Controls","Volume "+button,"With audio playing quietly at mid-level, press volume "+button+" once. Check that the indicator moves one step in that direction.")
        }
        add("Controls","Side button","Press once to sleep, then again to wake. Unlock and return here.")
        if model == .fifteen {
            add("Controls","Ring/Silent switch","Move the switch both ways. Check the on-screen status and return it to your preferred position.")
        } else {
            add("Controls","Action button","Check its assigned action in Settings. With a harmless action such as Torch assigned, press and hold. Verify it runs, then restore your preference.")
            add("Controls","Camera Control","Check Settings for the assigned app and click count. Click Camera Control as configured, take a photo and try a light press. Slide only if your model and settings offer it.")
        }
        add("Controls","Haptics","Preview a vibration pattern in Sounds & Haptics. Feel for a consistent response without buzzing.")
        for (title,detail) in [
            ("USB-C power","Connect a known working cable and charger. Check for a stable charging indication below the charge limit. Unplug and repeat with the connector reversed."),
            ("USB data","Use a data-capable cable to your own Mac. Verify Finder sees the phone and stays connected."),
            ("Wireless charging","Use a compatible charging pad with USB disconnected. Check the indicator, then remove the phone."),
            ("Charge trend","Below the configured limit, note the percentage, charge for ten minutes with screen off and compare. Retry with another cable if unchanged.") ] {add("Power",title,detail)}
        for (title,detail) in [
            ("Pixels","Inspect black, white, red, green and blue full-screen fields. Note any persistent bright or dark points."),
            ("Uniformity","Inspect grey and white fields at two comfortable brightness levels. Look for persistent patches, lines or tint."),
            ("Touch","Draw continuous lines across the entire display horizontally and vertically. Repeat missing areas after rotating."),
            ("Multi-touch","Pinch, rotate and pan a photo with two fingers. Check all corners."),
            ("Brightness","With auto-brightness enabled, move between a shaded and brighter room. Allow time for adjustment."),
            ("Rotation","Disable orientation lock and rotate a photo both ways. Check it follows the handset.") ] {add("Screen",title,detail)}
        for lens in model.lenses {
            add("Imaging",lens+" photo","Select "+lens+" in bright light. Photograph printed text and inspect centre and corners at full size. Repeat with a clean lens.")
            add("Imaging",lens+" video","Record ten seconds with "+lens+" while slowly panning. Play it back and check for freezes, jumps, audio dropouts and fixed spots.")
        }
        if model == .eighteen {
            add("Imaging","Main aperture","In Camera, use the Main camera’s manual aperture control. Keep focus fixed on a nearby subject with a distant background. Compare photos at the widest and narrowest settings, inspect background detail and the recorded f-numbers, then restore Auto. Auto exposure can compensate for brightness.")
        }
        add("Imaging","Torch","Toggle the torch in Control Centre while pointed away from eyes. Adjust intensity and turn off.")
        add("Imaging","Face ID","If enrolled, lock and unlock looking at the phone. Verify Face ID succeeds without entering a passcode. Skip if not enrolled.")
        add("Imaging","Portrait depth","Try a front Portrait photo in good light. Inspect subject edges against the background. Retry with a plain background.")
        for (title,detail) in [
            ("Microphone","Record a sentence in Voice Memos. Listen through known working headphones for clipping or muffling."),
            ("Speakers","Play familiar stereo audio at moderate volume without Bluetooth. Check the lower speaker and top receiver for rattling."),
            ("Receiver","On a normal call to a willing contact, listen with speakerphone off and check that you are heard clearly."),
            ("Proximity","During the call, raise the phone to your ear and move it away. Check the screen turns off and returns.") ] {add("Sound",title,detail)}
        for (title,detail) in [
            ("Wi-Fi","Connect to a known network and load a fresh page with mobile data off. Restore your settings."),
            ("Bluetooth","Pair your own headphones, play audio and reconnect. Verify both channels."),
            ("Mobile data","With an active plan and Wi-Fi off, check a fresh webpage loads where coverage is good. Restore Wi-Fi."),
            ("Location","Outdoors, check Maps against a known landmark and inspect the accuracy circle."),
            ("Compass","Away from magnets, compare Compass with a known direction and turn 90 degrees."),
            ("Motion","Use Measure → Level against a known level reference and reverse the handset. Repeat without a case."),
            ("NFC","Read a known compatible non-payment NFC tag. Skip if no reference tag is available."),
            ("Stability","Review the session for unexpected restarts, touch freezes or temperature warnings. Record what was running.") ] {add("Connections",title,detail)}
        return list
    }
    mutating func mark(_ step:FTStep,_ result:FTObservation,_ note:String, evidence:String? = nil) {
        log[step.id,default:[]].append(FTRecord(outcome:result,note:note,time:Date(),evidence:evidence))
    }
    func latest(_ step:FTStep)->FTObservation? { log[step.id]?.last?.outcome }
    var passed:Int { steps.filter { latest($0) == .pass }.count }
    var verdict:String {
        let all = steps
        if log["Arrival/Swelling or separation"]?.contains(where:{$0.outcome == .problem}) == true {
            return "RETURN · Stop using and charging the phone. Ask the seller about safe collection."
        }
        if let s = all.first(where:{$0.immediate && latest($0) == .problem}) {
            return "RETURN · "+s.title+" issue. Contact the seller before transferring data."
        }
        if let s = all.first(where:{ (log[$0.id] ?? []).suffix(2).filter{$0.outcome == .problem}.count == 2 }) {
            return "RETURN / EXCHANGE suggested · repeated "+s.title+" issue. Show the seller your evidence. This does not establish a hardware cause."
        }
        if all.contains(where:{latest($0) == .problem}) { return "NOT YET · investigate flagged checks and retest if safe." }
        if all.contains(where:{log[$0.id]?.contains(where:{$0.outcome == .problem}) == true}) {return "NOT YET · review earlier issues. A later pass cannot rule out intermittent faults."}
        guard all.allSatisfy({latest($0) == .pass || ($0.optional && latest($0) == .skipped)}) else { return "NOT YET · incomplete or uncertain checks." }
        let missed = all.filter {latest($0) == .skipped}.map{$0.title}
        return "KEEP appears reasonable for checked functions only." + (missed.isEmpty ? "" : " Not checked: "+missed.joined(separator:", "))
    }
    var report:String {
        var lines = ["FlynnTools • New Phone Checkup",model.rawValue,created.formatted(),"Manual observations only · "+verdict]
        for s in steps {
            lines.append("\n"+s.id)
            if let records = log[s.id] { for r in records { lines.append(r.time.formatted()+" · "+r.outcome.rawValue+" "+r.note+" "+(r.evidence ?? "")) } }
            else { lines.append("Untested") }
        }
        return lines.joined(separator:"\n")
    }
}

extension FTInspection {
    /// Manual comparison only. A baseline is chosen explicitly; model alone cannot identify a handset.
    func compare(to earlier:FTInspection)->String? {
        guard id != earlier.id, model == earlier.model, created > earlier.created else {return nil}
        var lines = ["FlynnTools • "+model.rawValue,"User-selected comparison • handset identity unverified",
                     "Before "+earlier.created.formatted()+" • After "+created.formatted()]
        var same = 0, unknown = 0
        for step in steps {
            guard let before = earlier.latest(step), let after = latest(step),
                  let prior = earlier.log[step.id]?.last, prior.time < created,
                  [FTObservation.pass,.problem].contains(before), [FTObservation.pass,.problem].contains(after)
            else {unknown += 1; continue}
            if before == .pass && after == .pass {same += 1;continue}
            let change = before == after ? "Still reported" : after == .problem ? "New issue" : "Worked on retest"
            lines.append(change+" • "+step.title)
        }
        lines.append("\(same) worked in both sessions • \(unknown) without comparable evidence")
        lines.append("Only the last observation per check is compared. Review both histories for earlier problems and differences in conditions. Changes alone do not identify the cause.")
        return lines.joined(separator:"\n")
    }
}
