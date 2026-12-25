import AppKit
import HoldPadCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var controller: PadController

    var body: some View {
        TabView {
            GeneralTab(store: store, controller: controller).tabItem { Label("General", systemImage: "gearshape") }
            LayoutsTab(store: store).tabItem { Label("Layouts", systemImage: "rectangle.grid.1x2") }
            ShapesTab(store: store, controller: controller).tabItem { Label("Shapes", systemImage: "scribble") }
        }
        .padding()
        .frame(minWidth: 720, minHeight: 520)
    }
}

// MARK: General

struct GeneralTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var controller: PadController
    @LocalState private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @LocalState private var loginError: String?

    var body: some View {
        Form {
            if !controller.hasPermission {
                Section {
                    Text("**Works now:** volume, brightness, playback, moving through videos, the screenshot toolbar, switching apps, Mission Control, and opening apps, links and Shortcuts.")
                    Text("**Needs permission:** anything that presses keys, such as copy, tabs, scrolling and zoom. Without it, a tap or click on the pad can also click what is under the pointer.")
                    Text("In macOS 27.3 and later this permission may be called System & App Protection Override. It gives an app access to all your data, so only allow it if you want these extras.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Ask macOS for Permission…") { controller.askForPermission() }
                        Button("Show HoldPad in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                    }
                } header: {
                    Label("Optional permission", systemImage: "lock")
                }
            }
            if controller.trackpadCount == 0 {
                Label("No trackpad found. HoldPad looks again when you connect one.", systemImage: "questionmark.circle")
            }
            Section("Activation") {
                Toggle("Enabled", isOn: $store.settings.enabled)
                Picker("Hold", selection: key(0)) {
                    ForEach(HoldKey.allCases) { Text($0.title).tag(Optional($0)) }
                }
                Picker("Together with", selection: key(1)) {
                    Text("Nothing else").tag(HoldKey?.none)
                    ForEach(HoldKey.allCases) { Text($0.title).tag(Optional($0)) }
                }
            }
            Section("Feedback") {
                Picker("Show on screen", selection: $store.settings.indicator) {
                    ForEach(IndicatorStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Position", selection: $store.settings.indicatorPosition) {
                    ForEach(IndicatorPosition.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .disabled(store.settings.indicator == .hidden)
                Toggle("Haptic ticks", isOn: $store.settings.haptics)
            }
            Section {
                Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: setLogin))
                if let loginError { LoginProblem(text: loginError) }
            }
        }
        .formStyle(.grouped)
    }

    private func key(_ index: Int) -> Binding<HoldKey?> {
        Binding {
            store.settings.holdKeys.indices.contains(index) ? store.settings.holdKeys[index] : nil
        } set: { new in
            var pair: [HoldKey?] = [store.settings.holdKeys.first, store.settings.holdKeys.dropFirst().first]
            pair[index] = new
            var keys: [HoldKey] = []
            for case let key? in pair where !keys.contains(key) { keys.append(key) }
            store.settings.holdKeys = keys
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            // macOS ties the entry to one build in one place, and refuses a newer build that has moved.
            loginError = (error as NSError).code == Int(EPERM) ? LoginProblem.staleEntry : error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

struct LoginProblem: View {
    static let staleEntry = "macOS refused, most likely because it still has an entry for an older copy of HoldPad. In Login Items, select HoldPad under Open at Login and click −. Then click + and choose this copy of HoldPad."
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}

// MARK: Layouts

struct LayoutsTab: View {
    @ObservedObject var store: SettingsStore
    @LocalState private var selection: UUID?
    @LocalState private var message: String?

    private var index: Int { store.settings.layouts.firstIndex { $0.id == selection } ?? 0 }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 8) {
                List(selection: $selection) {
                    ForEach(store.settings.layouts) { layout in
                        VStack(alignment: .leading) {
                            Text(layout.name)
                            Text(layout.id == store.settings.layouts[0].id ? "Everywhere else" : layout.bundleIDs.isEmpty ? "No apps yet" : "^[\(layout.bundleIDs.count) app](inflect: true)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(layout.id)
                    }
                }
                HStack {
                    Menu {
                        Button("Copy of Selected") { add(store.settings.layouts[index]) }
                        Divider()
                        ForEach(Templates.all) { template in Button(template.name) { add(template) } }
                        Divider()
                        Button("Import…", action: importLayout)
                    } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add layout").fixedSize()
                    Button { remove() } label: { Image(systemName: "minus") }
                        .disabled(index == 0).accessibilityLabel("Delete layout")
                    Spacer()
                    Button("Export…", action: exportLayout)
                }
            }
            .frame(width: 200)
            LayoutEditor(store: store, layout: $store.settings.layouts[index], isDefault: index == 0)
                .id(store.settings.layouts[index].id)
        }
        .onAppear { if selection == nil { selection = store.settings.layouts[0].id } }
        .alert("HoldPad", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {} message: { Text(message ?? "") }
    }

    private func add(_ layout: PadLayout) {
        LayoutFile(layout: layout, allShapes: store.settings.shapes).merge(into: &store.settings)
        selection = store.settings.layouts.last?.id
    }

    private func remove() {
        let i = index
        guard i > 0 else { return }
        selection = store.settings.layouts[i - 1].id
        store.settings.layouts.remove(at: i)
    }

    private func exportLayout() {
        let layout = store.settings.layouts[index]
        let panel = NSSavePanel()
        panel.nameFieldStringValue = layout.name + ".json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(LayoutFile(layout: layout, allShapes: store.settings.shapes)).write(to: url, options: .atomic)
        } catch { message = error.localizedDescription }
    }

    private func importLayout() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try JSONDecoder().decode(LayoutFile.self, from: Data(contentsOf: url))
            file.merge(into: &store.settings)
            selection = store.settings.layouts.last?.id
        } catch { message = "That file is not a HoldPad layout." }
    }
}

private struct LayoutEditor: View {
    @ObservedObject var store: SettingsStore
    @Binding var layout: PadLayout
    let isDefault: Bool

    var body: some View {
        Form {
            PadView(layout: layout).frame(width: 320, height: 200).frame(maxWidth: .infinity)
            Section {
                TextField("Name", text: $layout.name)
                if !isDefault { apps }
            }
            Section("Edge sliders") {
                slider("Left", .left)
                slider("Right", .right)
                slider("Bottom", .bottom)
            }
            Section("Top buttons") {
                Toggle("Use the top row", isOn: $layout.buttonsEnabled)
                if layout.buttonsEnabled {
                    ForEach($layout.buttons) { $button in
                        HStack {
                            ActionPicker(title: "Button \(1 + (layout.buttons.firstIndex { $0.id == button.id } ?? 0))", action: $button.action)
                            if layout.buttons.count <= 3 {
                                Slider(value: $button.width, in: 0.5...3).frame(width: 70).help("Width")
                                    .accessibilityLabel("Width")
                            }
                            Button { layout.buttons.removeAll { $0.id == button.id } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Remove button")
                        }
                    }
                    Button("Add Button") { layout.buttons.append(ButtonConfig(Action(.none))) }
                        .disabled(layout.buttons.count >= PadLayout.maxButtons)
                }
            }
            Section("Shapes") {
                Toggle("Draw in the middle", isOn: $layout.drawingEnabled)
                if layout.drawingEnabled {
                    if store.settings.shapes.isEmpty {
                        Text("Teach a shape in the Shapes tab, then choose what it does here.").foregroundStyle(.secondary)
                    }
                    ForEach(store.settings.shapes) { shape in
                        ActionPicker(title: shape.name, action: Binding {
                            layout.shapeActions[shape.id.uuidString] ?? Action(.none)
                        } set: {
                            layout.shapeActions[shape.id.uuidString] = $0.kind == .none ? nil : $0
                        })
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var apps: some View {
        ForEach(layout.bundleIDs, id: \.self) { id in
            HStack {
                let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                Text(url.map { FileManager.default.displayName(atPath: $0.path) } ?? id)
                    .foregroundStyle(url == nil ? .secondary : .primary)
                Spacer()
                Button { layout.bundleIDs.removeAll { $0 == id } } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Remove app")
            }
        }
        Button("Add App…") {
            guard let url = chooseFile([.application], in: "/Applications"),
                  let id = Bundle(url: url)?.bundleIdentifier else { return }
            // An app belongs to one layout, so choosing it here moves it.
            for i in store.settings.layouts.indices { store.settings.layouts[i].bundleIDs.removeAll { $0 == id } }
            layout.bundleIDs.append(id)
        }
    }

    @ViewBuilder private func slider(_ title: String, _ edge: PadEdge) -> some View {
        let config = $layout[edge]
        Picker(title, selection: config.kind) {
            ForEach(SliderKind.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        if config.wrappedValue.kind == .custom {
            ActionPicker(title: "    Up or right", action: config.increase)
            ActionPicker(title: "    Down or left", action: config.decrease)
        }
        if config.wrappedValue.kind != .off {
            let label = edge == .bottom ? "Height" : "Width"
            let size = config.wrappedValue.size ?? PadGeometry.standardSize(edge)
            LabeledContent("    " + label) {
                HStack {
                    Slider(value: Binding(get: { size }, set: { config.wrappedValue.size = $0 }), in: PadGeometry.sizes(edge))
                        .frame(width: 140).accessibilityLabel("\(title) \(label.lowercased())")
                    Text("\(Int((size * 100).rounded()))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                    Button { config.wrappedValue.size = nil } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(.borderless).disabled(config.wrappedValue.size == nil)
                        .help("Standard size").accessibilityLabel("Standard \(title.lowercased()) \(label.lowercased())")
                }
            }
        }
    }
}

private func chooseFile(_ types: [UTType], in folder: String? = nil) -> URL? {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = types
    panel.canChooseDirectories = types.contains(.folder)
    if let folder { panel.directoryURL = URL(fileURLWithPath: folder) }
    return panel.runModal() == .OK ? panel.url : nil
}

// MARK: Choosing an action

private struct ActionPicker: View {
    let title: String
    @Binding var action: Action
    @LocalState private var shortcuts: [String] = []

    var body: some View {
        VStack(alignment: .leading) {
            Picker(title, selection: $action.kind) {
                Text(ActionKind.none.title).tag(ActionKind.none)
                ForEach(ActionKind.groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                }
            }
            .onChange(of: action.kind) { action.value = "" }
            detail
        }
    }

    @ViewBuilder private var detail: some View {
        switch action.kind {
        case .openItem:
            HStack {
                Text(action.value.isEmpty ? "Nothing chosen" : action.title).foregroundStyle(.secondary)
                Spacer()
                Button("Choose…") { if let url = chooseFile([.item, .folder, .application]) { action.value = url.path } }
            }
        case .openLink: TextField("Link", text: $action.value, prompt: Text("https://example.com"))
        case .typeText: TextField("Text", text: $action.value, axis: .vertical)
        case .shortcut: ShortcutRecorder(combo: $action.combo)
        case .runShortcut:
            Picker("Shortcut", selection: $action.value) {
                Text("Choose…").tag("")
                if !action.value.isEmpty, !shortcuts.contains(action.value) { Text(action.value).tag(action.value) }
                ForEach(shortcuts, id: \.self) { Text($0).tag($0) }
            }
            .task { shortcuts = await Self.loadShortcuts() }
        default: EmptyView()
        }
    }

    private static func loadShortcuts() async -> [String] {
        await Task.detached {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return [] }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            var seen = Set<String>()
            return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).filter { seen.insert($0).inserted }
        }.value
    }
}

private struct ShortcutRecorder: View {
    @Binding var combo: KeyCombo?
    @LocalState private var monitor: Any?

    var body: some View {
        HStack {
            Text(monitor != nil ? "Press the keys…" : combo?.label ?? "Not set").foregroundStyle(.secondary)
            Spacer()
            Button(monitor == nil ? "Record" : "Cancel") { monitor == nil ? start() : stop() }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            combo = Self.combo(event)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static let names: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑", 122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    private static func combo(_ event: NSEvent) -> KeyCombo {
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command, .function])
        let key = names[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "?"
        return KeyCombo(keyCode: event.keyCode, modifiers: UInt64(flags.rawValue),
                        label: symbols.filter { flags.contains($0.0) }.map(\.1).joined() + key)
    }
}

// MARK: Shapes

struct ShapesTab: View {
    @ObservedObject var store: SettingsStore
    let controller: PadController
    @LocalState private var teaching = false
    @LocalState private var trying = false

    var body: some View {
        Form {
            Section {
                if store.settings.shapes.isEmpty {
                    Text("No shapes yet. Teach HoldPad any shape you can draw in one stroke.").foregroundStyle(.secondary)
                }
                ForEach($store.settings.shapes) { $shape in
                    HStack {
                        StrokeShape(points: shape.samples.first ?? [], fit: true)
                            .stroke(Color.accentColor, style: .init(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .frame(width: 36, height: 30)
                        TextField("Name", text: $shape.name).labelsHidden().frame(width: 110)
                        ActionPicker(title: "Action", action: action(for: shape.id))
                            .labelsHidden()
                        Spacer()
                        Button { delete(shape.id) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("Delete shape")
                    }
                }
                HStack {
                    Button("Teach a Shape…") { teaching = true }
                    Button("Try Them…") { trying = true }.disabled(store.settings.shapes.isEmpty)
                }
            } footer: {
                Text("Direction counts when you teach a shape. The actions here are for the default layout; other layouts have their own, in Layouts.")
                    .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $teaching) { TeachSheet(store: store, controller: controller) }
        .sheet(isPresented: $trying) { TrySheet(store: store, controller: controller) }
    }

    private func action(for id: UUID) -> Binding<Action> {
        Binding {
            store.settings.layouts[0].shapeActions[id.uuidString] ?? Action(.none)
        } set: {
            store.settings.layouts[0].shapeActions[id.uuidString] = $0.kind == .none ? nil : $0
        }
    }

    private func delete(_ id: UUID) {
        store.settings.shapes.removeAll { $0.id == id }
        for i in store.settings.layouts.indices { store.settings.layouts[i].shapeActions[id.uuidString] = nil }
    }
}

/// Says which shape HoldPad sees, without running anything.
struct TrySheet: View {
    @ObservedObject var store: SettingsStore
    let controller: PadController
    @Environment(\.dismiss) private var dismiss
    @LocalState private var answer: String?

    var body: some View {
        VStack(spacing: 14) {
            Text("Try your shapes").font(.title2.bold())
            Text("Hold \(store.settings.holdKeys.map(\.title).joined(separator: " + ")) and draw on the trackpad, or click and drag in the box. Nothing runs while this is open.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            DrawingBox(onStroke: test)
            Text(answer ?? "Draw something").font(.title3)
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { controller.captureStroke = test }
        .onDisappear { controller.captureStroke = nil }
    }

    private func test(_ points: [PadPoint]) {
        answer = ShapeMatcher.match(points, in: store.settings.shapes).map { "That is \($0.name)" } ?? "No clear match"
    }
}

/// A box to draw in with the pointer.
private struct DrawingBox: View {
    let onStroke: ([PadPoint]) -> Void
    @LocalState private var drawing: [PadPoint] = []

    var body: some View {
        RoundedRectangle(cornerRadius: 14).fill(.primary.opacity(0.06))
            .overlay(StrokeShape(points: drawing, fit: false)
                .stroke(Color.accentColor, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round)))
            .frame(width: 320, height: 200)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                // Same units as the pad: the height is 1 and up is positive.
                drawing.append(PadPoint(value.location.x / 200, 1 - value.location.y / 200))
            }.onEnded { _ in
                if ShapeMatcher.pathLength(drawing) >= 0.25 { onStroke(drawing) }
                drawing = []
            })
            .accessibilityLabel("Drawing area")
    }
}

struct TeachSheet: View {
    @ObservedObject var store: SettingsStore
    let controller: PadController
    @Environment(\.dismiss) private var dismiss
    @LocalState private var name = ""
    @LocalState private var samples: [[PadPoint]] = []
    @LocalState private var note: String?

    private var done: Bool { samples.count >= PadShape.samplesNeeded }
    private var similar: PadShape? { ShapeMatcher.similar(to: samples, in: store.settings.shapes) }

    var body: some View {
        VStack(spacing: 14) {
            Text("Draw it \(PadShape.samplesNeeded) times").font(.title2.bold())
            Text("Hold \(store.settings.holdKeys.map(\.title).joined(separator: " + ")) and draw on the trackpad, or click and drag in the box.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            DrawingBox(onStroke: add)
            HStack(spacing: 14) {
                ForEach(0..<PadShape.samplesNeeded, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(0.07)).frame(width: 60, height: 46)
                        .overlay {
                            if samples.indices.contains(i) {
                                StrokeShape(points: samples[i], fit: true)
                                    .stroke(Color.accentColor, style: .init(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).padding(8)
                            }
                        }
                }
            }
            if let similar {
                Label("This looks a lot like “\(similar.name)”. When a drawing could be either, nothing runs.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if let note {
                Text(note).foregroundStyle(.secondary)
            }
            TextField("Name", text: $name, prompt: Text("Name, such as Circle"))
            HStack {
                Button("Start Over") { samples = []; note = nil }.disabled(samples.isEmpty)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.settings.shapes.append(.init(name: name.trimmingCharacters(in: .whitespaces), samples: samples))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!done || name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { controller.captureStroke = add }
        .onDisappear { controller.captureStroke = nil }
    }

    private func add(_ raw: [PadPoint]) {
        guard !done, let sample = ShapeMatcher.normalize(raw) else { return }
        guard ShapeMatcher.isConsistent(sample, with: samples) else {
            note = "That one was different from the others. Try again, starting from the same place."
            return
        }
        samples.append(sample)
        note = nil
    }
}
