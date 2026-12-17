import SwiftUI

/// Glass is reserved for interactive chrome; data surfaces stay opaque for readability.
struct HotwireBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        ZStack {
            Palette.canvas
            if !reduceTransparency {
                RadialGradient(colors:[Color(hex:0x39241F),Palette.canvas.opacity(0)],
                               center:.topLeading,startRadius:8,endRadius:410)
                RadialGradient(colors:[Color(hex:0x252732).opacity(0.7),Palette.canvas.opacity(0)],
                               center:.bottomTrailing,startRadius:0,endRadius:330)
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}

private struct HotwireGlassCapsule: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content:Content)->some View {
        if reduceTransparency {
            content.background(Palette.raised,in:Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.18),lineWidth:1))
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular,in:Capsule())
        } else {
            content.background(.ultraThinMaterial,in:Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.16),lineWidth:1))
        }
    }
}

extension View {
    func hotwireGlassCapsule()->some View { modifier(HotwireGlassCapsule()) }
    func hotwireDataSurface(radius:CGFloat=22)->some View {
        background(Palette.surface,in:RoundedRectangle(cornerRadius:radius))
            .overlay(RoundedRectangle(cornerRadius:radius).strokeBorder(.white.opacity(0.09),lineWidth:1))
    }
}

struct HotwireActionButton<Label:View>:View {
    let prominent:Bool
    var circular:Bool=false
    let action:()->Void
    @ViewBuilder let label:Label
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body:some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            if prominent {
                Button(action:action) { label }
                    .buttonStyle(.glassProminent).tint(Palette.orange)
                    .buttonBorderShape(circular ? .circle : .capsule)
            } else {
                Button(action:action) { label }
                    .buttonStyle(.glass)
                    .buttonBorderShape(circular ? .circle : .capsule)
            }
        } else {
            Button(action:action) {
                label
                    .foregroundStyle(prominent ? Color(hex:0x1B0A03):Palette.text)
                    .background {
                        if prominent { Capsule().fill(Palette.orange) }
                        else if reduceTransparency { Capsule().fill(Palette.raised) }
                        else { Capsule().fill(.ultraThinMaterial) }
                    }
                    .overlay(Capsule().strokeBorder(.white.opacity(0.12),lineWidth:1))
            }.buttonStyle(.plain)
        }
    }
}
