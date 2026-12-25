import AppKit
import SwiftUI

/// The choices shown in the window. Every change is passed on at once; there is no Save button.
@MainActor
final class SettingsModel: ObservableObject {
    @Published var holdKey: HoldKey { didSet { onChange(self) } }
    @Published var gain: Double { didSet { onChange(self) } }
    @Published var buttons: ButtonChoices { didSet { onChange(self) } }
    @Published var shapes: ShapeChoices { didSet { onChange(self) } }
    @Published var palette: Palette
    private let onChange: (SettingsModel) -> Void

    init(holdKey: HoldKey, gain: Double, buttons: ButtonChoices, shapes: ShapeChoices, palette: Palette,
         onChange: @escaping (SettingsModel) -> Void) {
        self.holdKey = holdKey; self.gain = gain; self.buttons = buttons; self.shapes = shapes
        self.palette = palette; self.onChange = onChange
    }

    var standard: Bool {
        holdKey == .rightCommand && gain == PadEngine.standardGain && buttons == ButtonChoices() && shapes == ShapeChoices()
    }
    func restore() {
        holdKey = .rightCommand; gain = PadEngine.standardGain; buttons = ButtonChoices(); shapes = ShapeChoices()
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @State var shown: Shape?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                PadPreview(picture: picture)
                    .frame(width: 440, height: 290)
                    .background(Color(red: Palette.ground.r, green: Palette.ground.g, blue: Palette.ground.b))
                    .clipShape(RoundedRectangle(cornerRadius: PadView.corner, style: .continuous))
                    .padding(.top, 20)
                    .accessibilityHidden(true)
                Form {
                    Picker("Hold", selection: $model.holdKey) {
                        ForEach(HoldKey.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Slider(value: $model.gain, in: PadEngine.gainRange) { Text("Slider speed") }
                        minimumValueLabel: { Text("Slow").font(.caption) }
                        maximumValueLabel: { Text("Fast").font(.caption) }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .scrollDisabled(true)
                HStack {
                    Button("Restore Defaults") { model.restore() }.disabled(model.standard)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .frame(width: 480)
            Form {
                Section("Buttons") {
                    ForEach(ButtonChoices.names.indices, id: \.self) { index in
                        ActionPicker(selection: Binding(get: { model.buttons.action(at: index) },
                                                        set: { model.buttons.set($0, at: index) })) {
                            Text(ButtonChoices.names[index])
                        }
                    }
                }
                Section("Shapes") {
                    ForEach(Shape.allCases, id: \.self) { shape in
                        ActionPicker(selection: Binding(get: { model.shapes.action(for: shape) },
                                                        set: { model.shapes.set($0, for: shape) })) {
                            ShapeGlyph(shape: shape)
                                .frame(width: 20, height: 20)
                                .accessibilityElement()
                                .accessibilityLabel(shape.title)
                        }
                        .onHover { inside in
                            if inside { shown = shape } else if shown == shape { shown = nil }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .frame(width: 400)
        }
        .frame(height: 480)
    }

    /// The pad as it will look, with the shape you are pointing at drawn on it.
    private var picture: PadPicture {
        var p = PadPicture(buttons: model.buttons, shapes: model.shapes, brightness: 0.7, volume: 0.45, palette: model.palette)
        if let shown {
            p.line = shown.example
            p.preview = shown
            p.zone = .middle
            p.finger = p.line.last.map { Finger(id: 0, x: $0.x, y: $0.y) }
        }
        return p
    }
}

private struct ActionPicker<Name: View>: View {
    @Binding var selection: PadAction
    @ViewBuilder var name: Name

    var body: some View {
        Picker(selection: $selection) {
            ForEach(PadAction.allCases, id: \.self) { action in
                if action == .nothing { Divider() }
                Text(action.title).tag(action)
            }
        } label: { name }
    }
}

private struct ShapeGlyph: View {
    let shape: Shape
    var body: some View {
        GeometryReader { box in
            Path { path in
                let spots = shape.example.map { CGPoint(x: $0.x * ShapeReader.aspect, y: $0.y) }
                let left = spots.map(\.x).min() ?? 0, right = spots.map(\.x).max() ?? 1
                let low = spots.map(\.y).min() ?? 0, high = spots.map(\.y).max() ?? 1
                let scale = min(box.size.width / (right - left), box.size.height / (high - low))
                path.addLines(spots.map {
                    CGPoint(x: box.size.width / 2 + ($0.x - (left + right) / 2) * scale,
                            y: box.size.height / 2 - ($0.y - (low + high) / 2) * scale)
                })
            }
            .stroke(.primary, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct PadPreview: NSViewRepresentable {
    let picture: PadPicture
    func makeNSView(context: Context) -> PadView { PadView(frame: NSRect(x: 0, y: 0, width: 440, height: 290)) }
    func updateNSView(_ view: PadView, context: Context) {
        view.picture = picture
        view.needsDisplay = true
    }
}

/// Opens the one settings window.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?
    private var model: SettingsModel?

    func show() {
        let controller = Controller.shared
        controller.wallpaper.refresh()
        if window == nil {
            let model = SettingsModel(holdKey: controller.holdKey, gain: controller.gain, buttons: controller.buttons,
                                      shapes: controller.shapes, palette: controller.wallpaper.palette) { model in
                // Only what changed: setting the hold key also lets go of the pad.
                if controller.holdKey != model.holdKey { controller.holdKey = model.holdKey }
                if controller.gain != model.gain { controller.gain = model.gain }
                if controller.buttons != model.buttons { controller.buttons = model.buttons }
                if controller.shapes != model.shapes { controller.shapes = model.shapes }
            }
            let host = NSHostingController(rootView: SettingsView(model: model))
            let window = NSWindow(contentViewController: host)
            window.title = "Brindle Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            self.model = model
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func paletteChanged() { model?.palette = Controller.shared.wallpaper.palette }
}
