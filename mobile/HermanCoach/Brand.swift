import SwiftUI

// The same palette, fonts, and controls used in the CQI Now iPhone app.
enum Brand {
    static let cyan = Color(red: 5 / 255, green: 199 / 255, blue: 242 / 255)
    static let ink = Color(red: 14 / 255, green: 20 / 255, blue: 33 / 255)
    static let pale = Color(red: 237 / 255, green: 244 / 255, blue: 1)
    static let muted = Color(red: 107 / 255, green: 114 / 255, blue: 128 / 255)
    static let link = Color(red: 0, green: 110 / 255, blue: 137 / 255)
    static let line = Color(red: 226 / 255, green: 232 / 255, blue: 238 / 255)

    static func title(_ size: CGFloat = 30) -> Font {
        .custom("Montserrat-SemiBold", size: size, relativeTo: .title)
    }

    static func heading(_ size: CGFloat = 18) -> Font {
        .custom("Montserrat-Medium", size: size, relativeTo: .headline)
    }
}

struct CyanButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 24)
            .padding(.vertical, 15)
            .background(Brand.cyan, in: Capsule())
            .foregroundStyle(Brand.ink)
            .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

struct OutlineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 24)
            .padding(.vertical, 14)
            .background(.white, in: Capsule())
            .overlay(Capsule().stroke(Brand.line))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct BrandHeader: View {
    var environment = "PREVIEW"
    var body: some View {
        HStack {
            Image("HermanLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 174, height: 30)
                .accessibilityLabel("HermanScience")
            Spacer()
            Text(environment == "PRODUCTION" ? "COACH" : environment)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.8)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Brand.pale, in: Capsule())
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.white)
    }
}

struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(1.7)
            .foregroundStyle(Brand.link)
    }
}

struct CopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .padding(.horizontal, 6)
        }
        .foregroundStyle(Brand.link)
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .accessibilityIdentifier("copy-prompt")
        .onChange(of: text) { _, _ in copied = false }
        .task(id: copied) {
            if copied {
                try? await Task.sleep(for: .seconds(2))
                copied = false
            }
        }
    }
}

extension View {
    func coachCard(_ color: Color = .white) -> some View {
        padding(20)
            .background(color, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line.opacity(0.7)))
    }

    func accountField() -> some View {
        padding(16)
            .background(Brand.pale, in: RoundedRectangle(cornerRadius: 13))
    }
}
