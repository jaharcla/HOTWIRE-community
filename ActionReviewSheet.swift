import SwiftUI

@MainActor
struct ActionReviewSheet:View {
    let review:ActionReview
    @Bindable var connection:HotwireConnection
    let submitting:Bool
    let confirm:()->Void
    @Environment(\.dismiss) private var dismiss

    private var permitted:Bool {
        review.canSubmit(signature:connection.capabilitySignature,
            permitted:connection.permits(review.action.scope),alreadySubmitted:submitting)
    }

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    VStack(alignment:.leading,spacing:8) {
                        Image(systemName:review.destructive ? "exclamationmark.shield":"checkmark.shield")
                            .font(.system(size:34,weight:.medium))
                            .foregroundStyle(review.destructive ? .yellow:Palette.orange)
                            .frame(width:64,height:64).hotwireGlassCapsule()
                        Text(review.action.title).font(.largeTitle.bold())
                        Text(review.action.confirmation).font(.body).foregroundStyle(Palette.muted)
                    }
                    VStack(alignment:.leading,spacing:12) {
                        Text("Request details").font(.headline)
                        detail("Operation",review.action.id)
                        detail("Permission",review.action.scope)
                        detail("Target",review.item ?? "No item specified")
                        ForEach(review.fields.keys.sorted(),id:\.self) { key in
                            detail(key,ActionReview.redact(key,value:review.fields[key] ?? ""))
                        }
                    }.padding(16).hotwireDataSurface()
                    if !permitted && !submitting {
                        Label("Permission or pairing changed. Close and review again.",systemImage:"lock.shield")
                            .font(.footnote).foregroundStyle(.yellow)
                    }
                    Text("MIATA validates authorization again when this request is submitted. Confirmation applies only to the displayed operation.")
                        .font(.footnote).foregroundStyle(Palette.muted)
                }.padding(20)
            }
            .background(HotwireBackdrop())
            .safeAreaInset(edge:.bottom) {
                VStack(spacing:10) {
                    HotwireActionButton(prominent:true,action:confirm) {
                        HStack {
                            if submitting { ProgressView() }
                            Text(submitting ? "Submitting…" : review.action.title).font(.headline)
                        }.frame(maxWidth:.infinity).frame(minHeight:36)
                    }.disabled(!permitted)
                    HotwireActionButton(prominent:false,action:{ dismiss() }) {
                        Text("Back").font(.headline).frame(maxWidth:.infinity).frame(minHeight:36)
                    }.disabled(submitting)
                }.padding(16)
            }
            .navigationTitle("Review action").navigationBarTitleDisplayMode(.inline)
        }.preferredColorScheme(.dark)
    }

    private func detail(_ name:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:3) {
            Text(name).font(.caption).foregroundStyle(Palette.muted)
            Text(value).font(.system(.subheadline,design:.monospaced)).textSelection(.enabled)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
}
