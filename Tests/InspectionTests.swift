import Foundation
@main enum InspectionTests {
    static func main() throws {
        for model in FTModel.allCases {
            var x = FTInspection(model:model)
            let steps = x.steps
            precondition(Set(steps.map(\.id)).count == steps.count)
            precondition(steps.contains{$0.title=="Action button"} == (model != .fifteen))
            precondition(steps.contains{$0.title=="Camera Control"} == (model != .fifteen))
            precondition(x.verdict.hasPrefix("NOT YET"))
            for s in steps { x.mark(s,.pass,"") }
            precondition(x.verdict.hasPrefix("KEEP"))
            var later = FTInspection(model:model)
            later.created = x.created.addingTimeInterval(60)
            var prior = x
            prior.created = x.created.addingTimeInterval(-60)
            later.mark(steps[3],.problem,"")
            precondition(later.compare(to:prior)?.contains("New issue") == true)
            precondition(prior.compare(to:later) == nil)
            precondition(x.compare(to:x) == nil)
            precondition(later.compare(to:FTInspection(model:model == .fifteen ? .seventeen:.fifteen)) == nil)
            var optional = x
            optional.mark(steps.first{$0.title=="NFC"}!,.skipped,"")
            precondition(optional.verdict.hasPrefix("KEEP") && optional.verdict.contains("NFC"))
            var urgent = x
            urgent.mark(steps[0],.problem,"")
            precondition(urgent.verdict.hasPrefix("RETURN"))
            urgent.mark(steps[1],.problem,"")
            urgent.mark(steps[1],.pass,"")
            precondition(urgent.verdict.contains("Stop using"))
            let old = try JSONDecoder().decode(FTRecord.self,from:Data(#"{"outcome":"Worked","note":"","time":0}"#.utf8))
            precondition(old.evidence == nil)
            for (observation,expected) in [(FTObservation.skipped,"NOT YET"),(.uncertain,"NOT YET"),(.problem,"NOT YET"),(.problem,"RETURN"),(.pass,"NOT YET")] {
                x.mark(steps[2],observation,"test")
                precondition(x.verdict.hasPrefix(expected))
            }
            let y = try JSONDecoder().decode(FTInspection.self,from:JSONEncoder().encode(x))
            precondition(y.report == x.report)
            print(model.rawValue, steps.count,"workflow tests passed")
        }
    }
}
