import DjilinkCore
import ServiceManagement
import SwiftUI

// MARK: Hero

struct FloatingGlass: ViewModifier {
    let highlighted: Bool
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular.tint(highlighted ? .accentColor : nil), in: .capsule)
        } else {
            content
                .background(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.regularMaterial), in: .capsule)
                .overlay(Capsule().strokeBorder(.separator))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
    }
}

/// Points at the Link button and reports what a press did. Not clickable.
struct LinkCallout: View {
    let model: Model
    /// An inactive window draws the tint grey, where white text would not be readable.
    @Environment(\.appearsActive) private var active
    var body: some View {
        let feedback = model.feedback
        let sent = if case .sent = feedback { true } else { false }
        let symbol = switch feedback {
        case nil: "link"
        case .sent: "checkmark"
        case .notSent: "exclamationmark.triangle"
        }
        let text = feedback.map(Model.text) ?? "Link"
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .imageScale(.small)
            Text(text).contentTransition(.opacity)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.body.weight(.medium))
        .foregroundStyle(sent && active ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 12)
        .frame(height: 30)
        .modifier(FloatingGlass(highlighted: sent))
        // As wide as its text, up to the room left beside the picture.
        .frame(width: 125, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(feedback == nil ? "Link button" : text)
    }
}

struct Hero: View {
    let model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let size = CGSize(width: 185, height: 200)          // the picture is 573 x 619
    private let button = UnitPoint(x: 0.965, y: 0.385)          // outer edge of the Link button

    var body: some View {
        VStack(spacing: 0) {
            picture
                .frame(width: size.width, height: size.height)
                .background(alignment: .bottom) { shadow }
                .saturation(model.showsDevice ? 1 : 0)      // also turns the green LED off
                .opacity(model.showsDevice ? 1 : 0.4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("DJI Mic Mini 2 transmitter. Link is the upper button on its side.")
                .overlay(alignment: .topLeading) {
                    if model.showsDevice {
                        LinkCallout(model: model)
                            .offset(x: size.width * button.x + 14, y: size.height * button.y - 15)
                            .transition(.opacity)
                    }
                }
                .padding(.bottom, 22)
            Text(model.headline).font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(model.status).font(.body).foregroundStyle(.secondary).padding(.top, 3)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: model.feedback)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: model.showsDevice)
    }

    /// A local photo if the build bundled one, otherwise a drawing.
    @ViewBuilder private var picture: some View {
        if let photo = Bundle.main.image(forResource: "device") {
            Image(nsImage: photo).resizable().interpolation(.high)
        } else {
            DeviceIllustration()
        }
    }

    private var shadow: some View {
        ZStack {
            Ellipse().fill(.black.opacity(0.22)).frame(width: 156, height: 18).blur(radius: 9).offset(y: 9)
            Ellipse().fill(.black.opacity(0.30)).frame(width: 128, height: 6).blur(radius: 3).offset(y: 2)
        }
        .accessibilityHidden(true)
    }
}

// MARK: Form

struct ActionPicker: View {
    @Bindable var model: Model
    var body: some View {
        Picker("When Pressed", selection: $model.choice) {
            ForEach(options, id: \.self) { Text($0.title).tag(Choice.action($0)) }
            Divider()
            Text("Record Shortcut…").tag(Choice.record)
        }
    }
    private var options: [Action] {
        var o: [Action] = [.fn, .rightCommand, .rightControl, .rightShift]
        if model.action != .off, !o.contains(model.action) { o.append(model.action) }
        return o + [.off]
    }
}

struct Recorder: View {
    let model: Model
    @FocusState private var focused: Bool
    var body: some View {
        LabeledContent("When Pressed") {
            HStack(spacing: 8) {
                TextField("Shortcut", text: .constant(""), prompt: Text("Type shortcut"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .frame(width: 130)
                    .focused($focused)
                    .accessibilityLabel("Type a shortcut to send when Link is pressed. Press Escape to cancel.")
                Button("Cancel", role: .cancel) { model.finishRecording(nil) }
                    .help("Cancel (Esc)")
            }
            .padding(.vertical, -2.5)   // same row height as the pop-up button, so the window doesn't jump
        }
        .onAppear { focused = true }
    }
}

struct SetupRow<Accessory: View>: View {
    let title: String, detail: String, symbol: String
    @ViewBuilder let accessory: Accessory
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).imageScale(.large).foregroundStyle(.secondary)
                .frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            accessory
        }
    }
}

struct PermissionRow: View {
    let title: String, detail: String, symbol: String
    let granted: Bool
    let request: () -> Void
    var body: some View {
        SetupRow(title: title, detail: detail, symbol: symbol) {
            if granted {
                Image(systemName: "checkmark.circle.fill").imageScale(.large).foregroundStyle(.green)
                    .accessibilityLabel("\(title) allowed")
            } else {
                Button("Open Settings", action: request)
                    .accessibilityLabel("Open Settings for \(title)")
            }
        }
    }
}

struct ContentView: View {
    @Bindable var model: Model
    var body: some View {
        VStack(spacing: 0) {
            Hero(model: model)
            Form {
                switch model.screen {
                case .oldVersion:
                    Section {
                        SetupRow(title: "Replace Older Version",
                                 detail: model.replaceError ?? "Stops it and imports its shortcut",
                                 symbol: "arrow.triangle.2.circlepath") {
                            Button("Replace") { model.replaceOldAgent() }
                        }
                    }
                case .permission:
                    Section {
                        PermissionRow(title: "Input Monitoring", detail: "Detects the Link button", symbol: "keyboard",
                                      granted: model.canListen, request: model.requestInputMonitoring)
                        PermissionRow(title: "Accessibility", detail: "Sends the key you choose", symbol: "accessibility",
                                      granted: model.canPost, request: model.requestAccessibility)
                    }
                case .normal:
                    Section {
                        if model.isRecording { Recorder(model: model) }
                        else { ActionPicker(model: model) }
                    } header: {
                        Text("Link Button")
                    } footer: {
                        Text("Don’t double-press Link. That switches the mic to Bluetooth.")
                            .foregroundStyle(.secondary)
                    }
                    Section {
                        Toggle("Play sound when pressed", isOn: $model.playSound)
                        Toggle(isOn: $model.openAtLogin) {
                            Text("Open at login")
                            if let error = model.loginError { Text(error) }
                        }
                        if model.loginStatus == .requiresApproval {
                            LabeledContent("Approval needed in Login Items") {
                                Button("Open Settings") { SMAppService.openSystemSettingsLoginItems() }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 460)
        .fixedSize()
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}
