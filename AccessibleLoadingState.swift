import SwiftUI

/// LoadingState tracks async data fetch progress with error recovery.
enum LoadingState<T> {
    case idle
    case loading
    case success(T)
    case failure(Error)
    
    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }
    
    var errorMessage: String? {
        if case .failure(let error) = self {
            return error.localizedDescription
        }
        return nil
    }
}

/// AccessibleLoadingOverlay displays a loading state with semantic accessibility labels.
/// Replaces silent data fetching with visible feedback and error recovery UI.
struct AccessibleLoadingOverlay<Content: View>: View {
    let state: LoadingState<Void>
    let onRetry: () -> Void
    @ViewBuilder let content: () -> Content
    
    var body: some View {
        ZStack(alignment: .center) {
            content()
                .disabled(state.isLoading)
                .opacity(state.isLoading ? 0.5 : 1)
            
            if state.isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(Palette.orange)
                    Text("Loading…")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.text)
                }
                .padding(24)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityLabel("Loading")
                .accessibilityHint("Please wait while data is being fetched.")
            }
            
            if let errorMsg = state.errorMessage {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(Palette.orange)
                        Text("Error")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                    }
                    Text(errorMsg)
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(3)
                    Button(action: onRetry) {
                        Text("Retry")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Palette.orange, in: Capsule())
                    }
                    .accessibilityLabel("Retry loading data")
                }
                .padding(16)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }
}

/// Semantic accessibility extensions for common controls.
extension Button {
    /// Marks a button with accessible context and hints.
    func accessibleAction(_ label: String, hint: String? = nil) -> some View {
        self
            .accessibilityLabel(label)
            .accessibilityHint(hint ?? "")
    }
}

extension Text {
    /// Marks a text element as a heading for screen reader hierarchy.
    func asHeading(_ level: Int = 1) -> some View {
        self.accessibilityAddTraits(.isHeader)
    }
    
    /// Provides semantic color meaning via text prefix (not color alone).
    func withStatusPrefix(_ status: String) -> some View {
        HStack(spacing: 4) {
            self
            Spacer()
            Text(status)
                .accessibilityHidden(true) // Hidden from screen readers; color alone is not enough
        }
    }
}

/// AccessibleProgressBar displays a percentage with both visual and semantic feedback.
struct AccessibleProgressBar: View {
    let percentage: Int
    let label: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.muted)
            
            HStack(spacing: 8) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Palette.raised)
                        Capsule()
                            .fill(Palette.green)
                            .frame(width: geometry.size.width * CGFloat(percentage) / 100)
                    }
                }
                .frame(height: 6)
                
                Text("\(percentage)%")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(minWidth: 35, alignment: .trailing)
            }
        }
        .accessibilityLabel(label)
        .accessibilityValue("\(percentage) percent")
    }
}
