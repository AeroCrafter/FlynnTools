import SwiftUI

/// Everything about the connected iPhone on one page. Every value comes from the phone or from Apple's published data,
/// and the ⓘ beside it says which. Identifiers stay hidden until Reveal is pressed.
struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    @State private var angle: PhoneRender.Angle = .frontSide
    var body: some View {
        let s = app.device.snap
        Scroller {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    phoneColumn(s).frame(width: 268)
                    VStack(spacing: 16) {
                        InfoGrid(rows: DashboardRows.make(s, app: app))
                        StoragePanel(storage: DeviceFacts.storage(s.storage, s.details), chip: s.storage?["chip"])
                    }
                }
                ActionTiles()
                if !app.device.problems.isEmpty { problems }
            }
            .padding(20).frame(maxWidth: 1320, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private func phoneColumn(_ s: Snapshot) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                if let spec = s.spec {
                    PhonePicture(spec: spec, colour: app.colour(for: s), angle: angle).frame(height: 300)
                        .onTapGesture { angle = PhoneRender.Angle.allCases[(PhoneRender.Angle.allCases.firstIndex(of: angle)! + 1) % PhoneRender.Angle.allCases.count] }
                        .help("Click to turn it around")
                } else { Image(systemName: "iphone.gen3").font(.system(size: 100, weight: .ultraLight)).foregroundStyle(t.cDim).frame(height: 300) }
                Text(s.modelName ?? "iPhone").font(t.font(20, .bold)).foregroundStyle(t.cText).multilineTextAlignment(.center)
                Text([s.storage?["TotalDiskCapacity"]?.double.map(DeviceFacts.capacityName), s.info?["ProductVersion"]?.string.map { "iOS " + $0 }].compactMap { $0 }.joined(separator: " · ")).font(t.font(13)).foregroundStyle(t.cDim)
                if let spec = s.spec, PhoneAssembly.finishes(spec).count > 1 {
                    Menu {
                        ForEach(PhoneAssembly.finishes(spec), id: \.name) { f in Button(f.name) { app.setColour(f.name, for: s) } }
                    } label: { Label("Colour: \(app.colour(for: s))", systemImage: "paintpalette") }
                        .menuStyle(.borderlessButton).fixedSize().font(t.font(12)).help("The iPhone does not report its colour in a form FlynnTools can read, so choose it once and it is remembered.")
                }
                HStack(spacing: 6) {
                    Circle().fill(t.cGood).frame(width: 7, height: 7)
                    Text("Connected over \(app.device.transport ?? "unknown")").font(t.font(12)).foregroundStyle(t.cDim)
                    if let ms = s.pings.last { Text(String(format: "· %.0f ms", ms)).font(t.digits(12, .regular)).foregroundStyle(t.cDim) }
                }
            }
            .padding(16).frame(maxWidth: .infinity).card(t)
            BatteryCard(s: s)
        }
    }

    private var problems: some View {
        Panel("Some readings could not be taken") {
            ForEach(app.device.problems.sorted { $0.key < $1.key }, id: \.key) { k, v in Text("\(k): \(v)").font(t.font(12)).foregroundStyle(t.cDim).textSelection(.enabled) }
            Text("Unlock the iPhone and press Refresh. A cable is more reliable than Wi-Fi.").font(t.font(12)).foregroundStyle(t.cDim)
        }
    }
}

/// One line on the device page.
struct InfoRow: Identifiable {
    var id: String { label }
    let label: String
    let value: String?
    var tone: Tone = .plain
    /// What it means, and where it came from.
    let help: String
    var secret = false
    enum Tone { case plain, good, warn, bad, dim }
}

enum DashboardRows {
    @MainActor static func make(_ s: Snapshot, app: AppModel) -> [InfoRow] {
        let i = s.info, d = s.details, b = s.backup, idn = app.device.identity
        func yes(_ v: Bool?, _ y: String = "Yes", _ n: String = "No") -> String? { v.map { $0 ? y : n } }
        let part = i?["ModelNumber"]?.string, region = i?["RegionInfo"]?.string
        let carriers = d?["carrierBundles"]?.array?.compactMap { $0["bundle"]?.string }.map(DeviceFacts.carrier) ?? []
        let mcc = d?["MobileSubscriberCountryCode"]?.string, mnc = d?["MobileSubscriberNetworkCode"]?.string
        let lock = d?["activationLock"]?.bool
        let signs = JailbreakSigns.count(s.signs)
        let serial = idn?["SerialNumber"]?.string
        let made = serial.flatMap { DeviceFacts.madeIn(serial: $0, launched: s.spec?.year) }
        let setup = d?["setupLastExit"]?.string.flatMap { ISO8601DateFormatter.local.date(from: $0) }
        var rows: [InfoRow] = [
            InfoRow(label: "Model", value: s.modelName.map { m in [m, s.storage?["TotalDiskCapacity"]?.double.map(DeviceFacts.capacityName)].compactMap { $0 }.joined(separator: ", ") }, help: "From the model code the iPhone reports (ProductType), matched to Apple's list of models."),
            InfoRow(label: "iOS", value: i?["ProductVersion"]?.string.map { v in v + (i?["BuildVersion"]?.string.map { " (\($0))" } ?? "") }, help: "The installed iOS version and build, as the iPhone reports them."),
            InfoRow(label: "Activation", value: i?["ActivationState"]?.string, tone: i?["ActivationState"]?.string == "Activated" ? .good : .warn, help: "Whether Apple has activated the phone. Anything other than Activated after setup means it cannot be used yet."),
            InfoRow(label: "Activation Lock", value: yes(lock, "On (Find My)", "Off"), tone: lock == true ? .warn : lock == false ? .good : .plain, help: "Read from the phone's own Find My flag. On means the owner's Apple Account is needed to erase and reuse it. Buying used? It must be Off, or turned off by the seller in front of you."),
            InfoRow(label: "Product type", value: i?["ProductType"]?.string, help: "Apple's internal model code, reported by the iPhone."),
            InfoRow(label: "Board", value: i?["HardwareModel"]?.string, help: "The logic board type, reported by the iPhone. It should belong to this model."),
            InfoRow(label: "Chip", value: s.spec.map { c in c.chip + (i?["HardwarePlatform"]?.string.map { " (\($0))" } ?? "") }, help: "The chip name comes from Apple's specifications for this model. The code in brackets is what the iPhone reports for its own chip."),
            InfoRow(label: "Part number", value: part.map { p in p + (region.map { " \($0)" } ?? "") + (DeviceFacts.partOrigin(p).map { ", \($0.lowercased())" } ?? "") }, help: "The sales part number. Its first letter shows how the phone was first sold: M in a shop, F refurbished by Apple, N an Apple replacement, P engraved."),
            InfoRow(label: "Sales region", value: region.map { r in DeviceFacts.region(r) ?? "Code \(r)" }, help: "Worked out from the end of the part number, which names the market the phone was made for. A code FlynnTools does not know is shown as it is."),
            InfoRow(label: "Regulatory model", value: d?["RegulatoryModelNumber"]?.string, help: "The A-number printed on the box and in Settings, General, About, Regulatory. Reported by the iPhone."),
            InfoRow(label: "Set up", value: setup.map { $0.formatted(date: .abbreviated, time: .omitted) }, help: "When the setup assistant last finished on this phone, as it records it. Usually the day it was set up for its current owner."),
            InfoRow(label: "Made", value: (s.spec?.year ?? 0) >= 2021 ? "Not encoded (random serial)" : serial == nil ? "Shown after Reveal" : made.map { "Week \($0.week), \(String($0.year)) (estimated)" } ?? "Not in this serial number", tone: (s.spec?.year ?? 0) >= 2021 || serial == nil ? .dim : .plain, help: "Serial numbers until 2021 encode the year and week the phone was made. Models from 2021 on have random serial numbers, so the date cannot be known from them."),
            InfoRow(label: "Battery health", value: s.healthEstimate.map { String(format: "%.0f%% (estimated)", $0) }, tone: (s.healthEstimate ?? 100) < 80 ? .warn : .good, help: "The capacity the battery gauge reports now, against its capacity when new. Settings, Battery shows Apple's own figure, which usually agrees within a few points."),
            InfoRow(label: "Charge cycles", value: s.cycles.map { c in "\(c.formatted())" + (s.ratedCycles.map { " of \($0.formatted()) rated" } ?? "") }, tone: (s.cycles ?? 0) > (s.ratedCycles ?? .max) ? .warn : .plain, help: "Full charges' worth of use, from the battery gauge. Apple rates the battery to keep 80% of its capacity after the rated number."),
            InfoRow(label: "Carrier settings", value: carriers.isEmpty ? nil : carriers.joined(separator: ", "), help: "The carrier settings installed on the iPhone, one per SIM. Read from their names."),
            InfoRow(label: "Network country", value: DeviceFacts.country(mcc: mcc).map { c in c + (mcc.map { m in " (\(m)\(mnc.map { "-\($0)" } ?? ""))" } ?? "") }, help: "From the mobile country and network codes of the active SIM. This names the network, never the subscriber."),
            InfoRow(label: "SIM", value: i?["SIMStatus"]?.string.map { st in st.replacingOccurrences(of: "kCTSIMSupportSIMStatus", with: "") + (i?["SIM2IsEmbedded"]?.bool == true ? ", eSIM supported" : "") }, help: "The state of the SIM, as the iPhone reports it."),
            InfoRow(label: "Modem firmware", value: i?["BasebandVersion"]?.string, help: "The software on the cellular modem. Blank on a phone with mobile service can point to a modem fault."),
            InfoRow(label: "Boot firmware", value: i?["FirmwareVersion"]?.string, help: "The version of iBoot, the iPhone's start-up firmware, as it reports it."),
            InfoRow(label: "Passcode", value: yes(i?["PasswordProtected"]?.bool, "Set", "Not shown while unlocked"), help: "The iPhone only tells a Mac about its passcode while it is locked. To check, open Settings, Face ID & Passcode on the phone."),
            InfoRow(label: "Developer Mode", value: yes(d?["developerMode"]?.bool, "On", "Off"), help: "Whether Developer Mode is on. It lowers some protections, so leave it off unless you need it."),
            InfoRow(label: "Jailbreak signs", value: signs.map { $0 == 0 ? "None found" : "\($0) found" }, tone: (signs ?? 0) > 0 ? .bad : signs == 0 ? .good : .plain, help: "FlynnTools looks for the apps and file access a jailbreak leaves behind. None found does not prove a phone was never jailbroken."),
            InfoRow(label: "Managed", value: s.management?["supervised"]?.bool.map { sup in sup ? "Supervised by an organisation" : "No" + ((s.management?["profileCount"]?.int ?? 0) > 0 ? ", \(s.management!["profileCount"]!.int!) profile(s)" : "") }, tone: s.management?["supervised"]?.bool == true ? .warn : .plain, help: "Whether a school or company manages the phone, and how many configuration profiles are installed."),
            InfoRow(label: "Backups", value: [yes(b?["cloud"]?.bool ?? d?["backup"]?["CloudBackupEnabled"]?.bool, "iCloud on", "iCloud off"), yes(b?["encrypted"]?.bool ?? d?["backup"]?["WillEncrypt"]?.bool, "Mac backups encrypted", "Mac backups not encrypted")].compactMap { $0 }.joined(separator: ", ").nilIfEmpty, help: "Whether iCloud Backup is on, and whether backups to a computer are encrypted. The phone does not say when the last backup was made."),
            InfoRow(label: "Language", value: d?["language"]?.string.map { l in Locale.current.localizedString(forIdentifier: l) ?? l }, help: "The iPhone's language."),
            InfoRow(label: "Screen", value: d?["screen"].flatMap { sc in sc["ScreenWidth"]?.int.flatMap { w in sc["ScreenHeight"]?.int.map { "\(w) × \($0) pixels" + (sc["ScreenScaleFactor"]?.double.map { String(format: " at %gx", $0) } ?? "") } } }, help: "The display's resolution, as the iPhone reports it."),
            InfoRow(label: "Wi-Fi connection", value: yes(d?["wifiSync"]?.bool, "Allowed", "Off"), help: "Whether this iPhone can be reached over Wi-Fi by a Mac it trusts."),
            InfoRow(label: "Serial number", value: serial, help: "Shown only after Reveal. Never saved or exported.", secret: true),
            InfoRow(label: "IMEI", value: idn?["InternationalMobileEquipmentIdentity"]?.string.map { a in [a, idn?["InternationalMobileEquipmentIdentity2"]?.string].compactMap { $0 }.joined(separator: ", ") }, help: "The modem's identity, for carrier and lost-or-stolen checks. Shown only after Reveal. Never saved or exported.", secret: true),
        ]
        // The dual-SIM line is only useful on phones that have a modem.
        if i?["TelephonyCapability"]?.bool == false { rows.removeAll { ["Carrier settings", "Network country", "SIM", "Modem firmware", "IMEI"].contains($0.label) } }
        return rows
    }
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
extension ISO8601DateFormatter {
    /// The phone writes local times without a zone.
    static let local: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]; f.timeZone = .current; return f }()
}

/// Two columns of label and value, each with an explanation.
struct InfoGrid: View {
    let rows: [InfoRow]
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        let half = (rows.count + 1) / 2
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("This iPhone").font(t.font(15, .semibold)).foregroundStyle(t.cText)
                Spacer()
                Button(app.device.identity == nil ? "Reveal serial and IMEI" : "Hide serial and IMEI") {
                    if app.device.identity == nil { Task { await app.device.revealIdentity() } } else { app.device.hideIdentity() }
                }.buttonStyle(FTButton()).help("Shown only on this screen. Never saved, exported or sent.")
                Button { copy() } label: { Image(systemName: "doc.on.doc") }.buttonStyle(FTButton()).help("Copy these details, without the serial number and IMEI").accessibilityLabel("Copy details")
            }
            HStack(alignment: .top, spacing: 18) {
                column(Array(rows.prefix(half)))
                Rectangle().fill(t.cLine).frame(width: 1)
                column(Array(rows.dropFirst(half)))
            }
        }
        .padding(16).card(t)
    }
    private func column(_ r: [InfoRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(r.enumerated()), id: \.element.id) { n, row in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.label).font(t.font(12)).foregroundStyle(t.cDim).frame(width: 118, alignment: .leading)
                    Group {
                        if row.secret && row.value == nil { Text("Hidden").foregroundStyle(t.cDim.opacity(0.8)) }
                        else { Text(row.value ?? "Not reported").foregroundStyle(row.value == nil ? t.cDim.opacity(0.8) : color(row.tone)) }
                    }
                    .font(t.digits(12.5, row.value == nil ? .regular : .medium)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                    InfoDot(text: row.help)
                }
                .padding(.vertical, 6.5).padding(.horizontal, 6)
                .background(n.isMultiple(of: 2) ? t.cLine.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityElement(children: .combine)
            }
        }.frame(maxWidth: .infinity)
    }
    private func color(_ tone: InfoRow.Tone) -> Color { switch tone { case .plain: t.cText; case .good: t.cGood; case .warn: t.cWarn; case .bad: t.cBad; case .dim: t.cDim } }
    private func copy() {
        let text = rows.filter { !$0.secret }.map { "\($0.label): \($0.value ?? "Not reported")" }.joined(separator: "\n")
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
    }
}

/// ⓘ, with the explanation on hover and on click.
struct InfoDot: View {
    let text: String
    @Environment(\.ft) private var t
    @State private var open = false
    var body: some View {
        Button { open.toggle() } label: { Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(t.cDim.opacity(0.7)) }
            .buttonStyle(.plain).help(text).accessibilityLabel("About this reading")
            .popover(isPresented: $open, arrowEdge: .trailing) { Text(text).font(t.font(12.5)).foregroundStyle(t.cText).padding(14).frame(width: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
    }
}

/// Storage split into system, photos, other, space iOS can clear, and free space.
struct StoragePanel: View {
    let storage: DeviceFacts.Storage?
    var chip: JSON? = nil
    @Environment(\.ft) private var t
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Storage").font(t.font(15, .semibold)).foregroundStyle(t.cText)
                Spacer()
                if let s = storage { Text("\(Snapshot.gb(s.free)) free of \(DeviceFacts.capacityName(s.capacity))").font(t.digits(12.5)).foregroundStyle(t.cDim) }
                InfoDot(text: "From the iPhone's disk usage report. \u{201C}iOS can clear\u{201D} is space held by caches and offloadable data that iOS frees by itself when needed. Settings, General, iPhone Storage is the reference.")
            }
            if let s = storage {
                let parts: [(String, Double, Color)] = [("System", s.system, t.cDim), ("Photos and videos", s.photos ?? 0, t.cAccent2), (s.photos == nil ? "Apps and data" : "Apps and other data", s.other, t.cAccent), ("iOS can clear", s.clearable, t.cWarn.opacity(0.7)), ("Free", s.free, t.cLine)]
                GeometryReader { g in
                    HStack(spacing: 2) {
                        ForEach(parts.filter { $0.1 > 0 }, id: \.0) { p in
                            RoundedRectangle(cornerRadius: 3).fill(p.2).frame(width: max(3, (g.size.width - 10) * p.1 / s.capacity)).help("\(p.0): \(Snapshot.gb(p.1))")
                        }
                    }
                }.frame(height: 16).clipShape(RoundedRectangle(cornerRadius: 5))
                HStack(spacing: 16) {
                    ForEach(parts, id: \.0) { p in HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(p.2).frame(width: 9, height: 9); Text(p.0).foregroundStyle(t.cDim); Text(Snapshot.gb(p.1)).foregroundStyle(t.cText) }.font(t.digits(11.5, .regular)).fixedSize() }
                }
            } else { Text("The iPhone did not report its storage.").font(t.font(12.5)).foregroundStyle(t.cDim) }
            if let c = chip, let line = DeviceFacts.chipLine(c) {
                HStack(spacing: 6) {
                    Image(systemName: "memorychip").foregroundStyle(t.cDim)
                    Text(line).foregroundStyle(t.cText)
                    InfoDot(text: "As the storage controller describes its chip. The maker is the one the controller names; TLC stores three bits in each cell.")
                }.font(t.font(12))
            }
        }
        .padding(16).card(t)
    }
}

struct BatteryCard: View {
    let s: Snapshot
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Battery").font(t.font(15, .semibold)).foregroundStyle(t.cText); Spacer(); Button("Battery Lab") { app.go(.battery) }.buttonStyle(.plain).font(t.font(12)).foregroundStyle(t.cAccent) }
            HStack(spacing: 14) {
                HealthDial(value: s.healthEstimate).frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 6) {
                    Fact(label: "Charge", value: s.percent.map { "\(Int($0))%" + (s.charging == true ? ", charging" : s.external == true ? ", plugged in" : "") })
                    Fact(label: "Temperature", value: s.celsius.map { String(format: "%.1f °C", $0) })
                    Fact(label: "Capacity", value: s.nominalCapacity.flatMap { n in s.designCapacity.map { String(format: "%.0f of %.0f mAh", n, $0) } })
                }
            }
            if let p = s.percent, p < 15, s.external != true { Label("Low battery. Plug it in so readings and tests are not cut short.", systemImage: "battery.25percent").font(t.font(12)).foregroundStyle(t.cWarn).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(16).card(t)
    }
}

/// The things people do most, one click each. Anything that changes the phone goes through Command Centre's confirmation.
struct ActionTiles: View {
    @Environment(AppModel.self) private var app
    @Environment(\.ft) private var t
    private struct Tile: Identifiable { var id: String { title }; let title: String, icon: String, tint: Bool; let run: () -> Void }
    var body: some View {
        let tiles: [Tile] = [
            Tile(title: "Full check", icon: "bolt.badge.checkmark", tint: true) { app.go(.automated); Task { await app.scan(.standard) } },
            Tile(title: "Used-phone checkup", icon: "shippingbox", tint: false) { app.go(.checkup) },
            Tile(title: "Back up", icon: "externaldrive.badge.timemachine", tint: false) { app.go(.backup) },
            Tile(title: "Copy photos", icon: "photo.on.rectangle.angled", tint: false) { app.go(.rescue) },
            Tile(title: "Apps", icon: "square.grid.2x2", tint: false) { app.go(.apps) },
            Tile(title: "Save SHSH blobs", icon: "signature", tint: false) { app.go(.blobs) },
            Tile(title: "Live log", icon: "text.alignleft", tint: false) { app.go(.log) },
            Tile(title: "Report", icon: "doc.richtext", tint: false) { app.go(.reports) },
            Tile(title: "Restart", icon: "arrow.clockwise", tint: false) { app.command(power: "restart") },
            Tile(title: "Shut down", icon: "power", tint: false) { app.command(power: "shutdown") },
            Tile(title: "Recovery mode", icon: "lifepreserver", tint: false) { app.command(power: "enter_recovery") },
            Tile(title: "All readings", icon: "list.bullet.rectangle", tint: false) { app.go(.information) },
        ]
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 10)], spacing: 10) {
            ForEach(tiles) { tile in
                Button(action: tile.run) {
                    VStack(spacing: 8) {
                        Image(systemName: tile.icon).font(.system(size: 20, weight: .medium)).foregroundStyle(tile.tint ? Color.white : t.cAccent)
                            .frame(width: 42, height: 42).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(tile.tint ? AnyShapeStyle(LinearGradient(colors: [t.cAccent, t.cAccent2], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(t.cAccent.opacity(0.13))))
                        Text(tile.title).font(t.font(12, .medium)).foregroundStyle(t.cText).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }.padding(.vertical, 12).padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 92).card(t).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}
