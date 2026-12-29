import SwiftUI

/// A plain drawing of the transmitter, without any logo. Laid out on a 573 x 619 grid,
/// with the Link button where the callout expects it (outer edge 0.965, 0.385).
struct DeviceIllustration: View {
    var body: some View {
        GeometryReader { g in
            let s = g.size.width / 573
            ZStack(alignment: .topLeading) {
                // Body and right side.
                RoundedRectangle(cornerRadius: 130 * s, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.84), Color(white: 0.68)], startPoint: .top, endPoint: .bottom))
                    .place(0, 0, 565, 619, s)
                // Front face.
                RoundedRectangle(cornerRadius: 128 * s, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.90), Color(white: 0.76)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 128 * s, style: .continuous)
                        .strokeBorder(.white.opacity(0.7), lineWidth: 6 * s))
                    .place(4, 14, 450, 594, s)
                RoundedRectangle(cornerRadius: 100 * s, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.87), Color(white: 0.80)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.10), radius: 8 * s, y: 3 * s)
                    .place(34, 44, 392, 532, s)
                // Status light.
                Capsule().fill(Color(red: 0.2, green: 0.9, blue: 0.3))
                    .shadow(color: .green.opacity(0.8), radius: 10 * s)
                    .place(474, 60, 46, 26, s)
                // Link button, with two upright chain links.
                button {
                    ZStack {
                        Capsule().stroke(lineWidth: 7 * s).frame(width: 22 * s, height: 44 * s).offset(y: -16 * s)
                        Capsule().stroke(lineWidth: 7 * s).frame(width: 22 * s, height: 44 * s).offset(y: 16 * s)
                    }
                }
                .place(488, 162, 65, 152, s)
                // Power button.
                button { Image(systemName: "power").font(.system(size: 40 * s, weight: .bold)) }
                    .place(492, 354, 60, 112, s)
            }
        }
    }

    private func button(@ViewBuilder symbol: () -> some View) -> some View {
        Capsule()
            .fill(Color(white: 0.46))
            .overlay(Capsule().strokeBorder(Color(white: 0.6), lineWidth: 2))
            .overlay { symbol().foregroundStyle(Color(white: 0.86)) }
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

private extension View {
    func place(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ s: CGFloat) -> some View {
        frame(width: width * s, height: height * s).offset(x: x * s, y: y * s)
    }
}
