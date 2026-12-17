import SwiftUI

struct CheckupView: View {
    var evidence: ((FTStep) -> String?)? = nil
    @AppStorage("FTInspection.archive.1") private var archive = Data()
    @InspectionState private var sessions:[FTInspection] = []
    @InspectionState private var index = 0
    @InspectionState private var note = ""
    @InspectionState private var issue = ""
    @InspectionState private var ready = false
    @InspectionState private var summary = false
    @InspectionState private var comparison = ""
    @InspectionState private var comparing = false
    private func save() {
        do { archive = try JSONEncoder().encode(sessions) }
        catch { issue = error.localizedDescription }
    }
    private func reset() { index = 0; note = ""; summary = false }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Label("New Phone Checkup",systemImage:"checklist.checked").font(.title2.bold())
                Text("Inspect before migrating your data. Some checks require setup, a plan or accessories. These are your observations. Skip anything unavailable or unsafe.").foregroundStyle(.secondary)
                if !issue.isEmpty { Text(issue).foregroundStyle(.orange) }
                HStack {
                    Menu("Start inspection") {
                        ForEach(FTModel.allCases,id:\.self) { model in
                            Button(model.rawValue) { sessions.insert(FTInspection(model:model),at:0); reset(); save() }
                        }
                    }.buttonStyle(.borderedProminent).disabled(!ready)
                    if sessions.count > 1 {
                        Menu("History") {
                            ForEach(sessions) { item in
                                Button(item.model.rawValue+" · "+item.created.formatted()) {
                                    sessions.removeAll{$0.id == item.id}; sessions.insert(item,at:0); reset(); summary = true; save()
                                }
                            }
                        }
                    }
                }
                if let inspection = sessions.first { content(inspection) }
                else { ContentUnavailableView("Choose your model",systemImage:"iphone.gen3",description:Text("Start a separate inspection for each handset.")) }
            }.padding(22).frame(maxWidth:760,alignment:.leading).frame(maxWidth:.infinity)
        }.sheet(isPresented:$comparing) {
            VStack(alignment:.leading,spacing:14) {
                Text("Before and after").font(.title.bold())
                ScrollView { Text(comparison).lineSpacing(5).textSelection(.enabled) }
                HStack {
                    ShareLink(item:comparison)
                    Spacer()
                    Button("Done"){comparing = false}
                }
            }.padding(24).frame(minWidth:300,minHeight:380)
        }.onAppear {
            guard !ready else { return }
            do {
                if !archive.isEmpty { sessions = try JSONDecoder().decode([FTInspection].self,from:archive) }
                if let x = sessions.first { index = x.steps.firstIndex{ x.latest($0) == nil } ?? 0; summary = x.log.count == x.steps.count }
                ready = true
            } catch { issue = "Could not read history. Saving disabled to protect it." }
        }
    }
    @ViewBuilder private func content(_ x:FTInspection)->some View {
        let steps = x.steps
        let step = steps[index]
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(x.model.rawValue).font(.headline)
                Spacer()
                Text("\(x.passed) / \(steps.count) worked").monospacedDigit()
            }
            ProgressView(value:Double(x.passed),total:Double(steps.count))
            Text(x.verdict).font(.callout.weight(.medium))
            actionBar(x)
        }.padding().background(.thinMaterial,in:RoundedRectangle(cornerRadius:16))
        stepsView(x,steps,step)
    }
    private func actionBar(_ x:FTInspection)->some View {
            HStack {
                Button(summary ? "Resume" : "Review checks") { summary.toggle() }
                let earlier = sessions.filter{$0.model == x.model && $0.created < x.created}
                if !earlier.isEmpty {
                    Menu("Compare") {
                        Text("Choose an earlier session for this handset")
                        ForEach(earlier) { prior in
                            Button(prior.created.formatted(date:.abbreviated,time:.standard)) {
                                if let report = x.compare(to:prior) { comparison = report; comparing = true }
                            }
                        }
                    }
                }
                Spacer()
                ShareLink(item:x.report) { Image(systemName:"square.and.arrow.up").accessibilityLabel("Share notes") }
            }
    }
    @ViewBuilder private func stepsView(_ x:FTInspection,_ steps:[FTStep],_ step:FTStep)->some View {
        if x.log["Arrival/Swelling or separation"]?.contains(where:{$0.outcome == .problem}) == true {
            Text("Inspection stopped for safety. Do not continue testing this handset.").foregroundStyle(.orange)
        } else if summary {
            ForEach(steps.indices,id:\.self) { i in
                Button { index = i; note = ""; summary = false } label:{
                    HStack {
                        Text(steps[i].title)
                        Spacer()
                        Text(x.latest(steps[i])?.rawValue ?? "Untested").foregroundStyle(.secondary)
                        Image(systemName:"chevron.right")
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider()
            }
        } else {
            Text("\(step.group.uppercased())   •   \(index+1) OF \(steps.count)").font(.caption.bold()).foregroundStyle(.tint)
            if step.optional { Text("Optional • skipping leaves this function unverified.").font(.caption) }
            if let value = evidence?(step) { Text(value).font(.callout.monospacedDigit()) }
            Text(step.title).font(.title.bold())
            Text(step.instruction).font(.body).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
            if let records = x.log[step.id] {
                ForEach(records.indices,id:\.self) { i in
                    Text(records[i].time.formatted()+"   "+records[i].outcome.rawValue+"  "+records[i].note).font(.caption).foregroundStyle(.secondary)
                }
            }
            TextField("Optional evidence • avoid personal details",text:$note,axis:.vertical).textFieldStyle(.roundedBorder)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                ForEach(FTObservation.allCases,id:\.self) { result in
                    Button {
                        sessions[0].mark(step,result,note,evidence:evidence?(step)); note = ""; save()
                        if result == .problem && step.immediate { summary = true } else if index+1 < steps.count { index += 1 } else { summary = true }
                    } label: { Text(result.rawValue).frame(maxWidth:.infinity,minHeight:30) }
                    .buttonStyle(.bordered).tint(result == .problem ? Color.orange : Color.accentColor)
                }
            }
            Button("Previous") { index -= 1; note = "" }.disabled(index == 0)
        }
    }
}

// Explicit property wrapper for standalone Command Line Tools without the State macro plugin.
typealias InspectionState<Value> = SwiftUI.State<Value>
