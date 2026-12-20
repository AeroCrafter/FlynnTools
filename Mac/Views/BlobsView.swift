import SwiftUI

struct BlobsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    private var store: BlobStore { app.blobs }
    private var spec: PhoneSpec? { app.device.snap.spec }
    private var productType: String? { app.device.snap.info?["ProductType"]?.string }

    var body: some View {
        Page("SHSH Blobs & Downgrade", "SHSH blobs are Apple's signed approval for one iOS version on one specific iPhone. FlynnTools can save real blobs for the versions Apple still signs, find blobs already on this Mac, and tell you honestly whether a downgrade is possible.") {
            downgrade
            if app.device.isConnected { signingStatus; identifiers } else { Panel("Save and check blobs") { Text("Connect the iPhone to save blobs or read its signing identifiers. Finding blobs already on this Mac works without it.").font(t.font(13)).foregroundStyle(t.cDim) } }
            finder
        }
    }

    // Not .fileImporter: with two on one view, SwiftUI only ever opens the last.
    private func folder(_ prompt: String, _ message: String) -> URL? {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = prompt; p.message = message
        return p.runModal() == .OK ? p.url : nil
    }
    private func save(_ releases: [Online.Signed]) {
        guard let to = folder("Save here", "Choose a folder for the SHSH blobs.") else { return }
        Task { await store.save(releases, to: to, device: app.device.snap.phone) }
    }

    // MARK: Downgrade verdict
    private var downgrade: some View {
        let verdict = Downgrade.assess(spec, signed: store.signed ?? [], current: app.device.snap.info?["ProductVersion"]?.string)
        return Panel("Can this iPhone be downgraded?") {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: verdict.canUseBlobs ? "exclamationmark.triangle.fill" : "xmark.octagon.fill").foregroundStyle(verdict.canUseBlobs ? t.cWarn : t.cBad)
                Text(verdict.headline).font(t.font(13, .medium)).foregroundStyle(t.cText).fixedSize(horizontal: false, vertical: true)
            }
            Bullets(title: "", items: verdict.reasons)
            if !verdict.possible.isEmpty { Bullets(title: "What you can do", items: verdict.possible) }
        }
    }

    // MARK: Signing status + save
    private var signingStatus: some View {
        Panel("Versions Apple signs now") {
            trailingCheck
            if let signed = store.signed, store.signedModel == productType {
                if signed.filter(\.signed).isEmpty { Text("Apple is not signing any version for this model right now.").font(t.font(12.5)).foregroundStyle(t.cDim) }
                ForEach(signed.filter(\.signed)) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) { Text("iOS \(row.version)").font(t.font(13, .medium)).foregroundStyle(t.cText); Text(row.build).font(t.digits(11)).foregroundStyle(t.cDim) }
                        Spacer()
                        if store.saving == row.version { ProgressView().controlSize(.small) }
                        else { Button("Save blob…") { save([row]) }.buttonStyle(FTButton()).disabled(row.url == nil || store.saving != nil) }
                    }
                    Rectangle().fill(t.cLine).frame(height: 1).opacity(0.5)
                }
                if signed.filter(\.signed).count > 1 {
                    Button("Save all signed…") { save(signed.filter(\.signed)) }.buttonStyle(FTButton()).disabled(store.saving != nil)
                }
                Text("Saved blobs use the phone's current nonce, so they are tied to this boot unless you also have a saved generator. They are still a genuine record of Apple's signature. They hold the main (AP) ticket only. From iOS 16 a restore also needs a Cryptex1 ticket, and the iPhone refuses to give out the code needed to save one.").font(t.font(11.5)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Press Check to ask Apple which versions it still signs for \(spec?.name ?? "this iPhone").").font(t.font(12.5)).foregroundStyle(t.cDim)
            }
            if let note = store.saveNote { Text(note).font(t.font(12)).foregroundStyle(t.cText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            if let problem = store.problem { Text(problem).font(t.font(12)).foregroundStyle(t.cBad).textSelection(.enabled) }
        }
    }
    @ViewBuilder private var trailingCheck: some View {
        HStack { Spacer()
            if store.checking { ProgressView().controlSize(.small) }
            Button(store.signed == nil ? "Check" : "Refresh") { Task { await store.checkSigned(productType) } }.buttonStyle(FTButton()).disabled(store.checking || productType == nil)
        }
    }

    // MARK: Signing identifiers (behind Reveal, like the identity reading)
    private var identifiers: some View {
        Panel("Your signing identifiers") {
            Text("These identify the phone to Apple's signing server. The ECID is a device identifier, so FlynnTools shows it only when you ask and never stores or sends it anywhere by itself.").font(t.font(12)).foregroundStyle(t.cDim).fixedSize(horizontal: false, vertical: true)
            if let id = store.identifiers {
                HStack(spacing: 22) {
                    Fact(label: "ECID", value: id["ecid"]?.string)
                    Fact(label: "Board", value: id["board"]?.string)
                }
                if let nonce = id["apNonce"]?.string { Fact(label: "Current ApNonce", value: nonce) }
                Button("Hide") { store.hideIdentifiers() }.buttonStyle(FTButton())
            } else {
                Button("Reveal") { Task { await store.reveal(app.device.snap.phone) } }.buttonStyle(FTButton()).disabled(store.revealing)
            }
        }
    }

    // MARK: Finder
    private var finder: some View {
        Panel("Blobs saved on this Mac") {
            HStack { Spacer()
                if store.scanning { ProgressView().controlSize(.small) }
                Button("Choose a folder…") { if let f = folder("Look here", "Choose a folder to search for SHSH blobs.") { store.scan([f]) } }.buttonStyle(FTButton())
                Button("Scan usual places") { store.scan() }.buttonStyle(FTButton()).disabled(store.scanning)
            }
            if let note = store.scanNote { Text(note).font(t.font(12.5)).foregroundStyle(t.cDim) }
            ForEach(store.found) { blob in
                HStack(alignment: .top) {
                    Image(systemName: blob.hasTicket ? "checkmark.seal.fill" : "doc").foregroundStyle(blob.hasTicket ? t.cGood : t.cDim)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(blob.title).font(t.font(12.5, .medium)).foregroundStyle(t.cText)
                        Text([blob.build, blob.ecid.map { "ECID " + $0 }].compactMap { $0 }.joined(separator: " · ")).font(t.digits(11)).foregroundStyle(t.cDim)
                        Text(blob.url.path).font(t.font(10.5)).foregroundStyle(t.cDim).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                    Spacer()
                    if !blob.hasTicket { Text("No ticket inside").font(t.font(10.5)).foregroundStyle(t.cWarn) }
                }
                Rectangle().fill(t.cLine).frame(height: 1).opacity(0.5)
            }
        }
    }
}
