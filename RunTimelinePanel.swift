import SwiftUI

struct RunAssignmentPanel:View {
    let resource:HotwireResource
    let runID:String
    private var assignment:HotwireItem? {
        resource.sections.flatMap(\.items).first{$0.id==runID}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Execution route").font(.headline)
            if let assignment {
                DisclosureGroup {
                    VStack(alignment:.leading,spacing:8) {
                        Text(assignment.title).font(.subheadline)
                        Text(assignment.subtitle).font(.caption).foregroundStyle(Palette.muted)
                        Text("Only the assigned route is reported. Additional worker relationships are not available.")
                            .font(.caption).foregroundStyle(Palette.muted)
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.top,8)
                } label: {
                    HStack(spacing:10) {
                        Image(systemName:"point.3.connected.trianglepath.dotted").foregroundStyle(Palette.orange)
                        Text("MIATA").font(.subheadline.weight(.semibold))
                        Image(systemName:"arrow.right").font(.caption).foregroundStyle(Palette.muted)
                        Text(assignment.subtitle).font(.caption).lineLimit(2)
                    }
                }.tint(Palette.orange)
            } else {
                Text("No execution assignment returned.").font(.caption).foregroundStyle(Palette.muted)
            }
        }.padding(15).hotwireDataSurface()
    }
}

struct RunTimelinePanel:View {
    let history:RunEventHistory?
    let state:RunStreamState
    let issue:String?
    let reconnect:()->Void
    @State private var showAll=false
    private var events:[HotwireEvent] { history?.events ?? [] }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text("Execution timeline").font(.title2.bold())
                    Label(state.rawValue,systemImage:state == .receiving ? "waveform.path" : "clock")
                        .font(.caption).foregroundStyle(state == .receiving ? Palette.green:Palette.muted)
                }
                Spacer(minLength:4)
                HotwireActionButton(prominent:false,action:reconnect) {
                    Image(systemName:"arrow.clockwise").font(.body.weight(.semibold)).frame(minWidth:28,minHeight:32)
                }.accessibilityLabel("Reconnect event stream")
            }
            if let issue { Text(issue).font(.footnote).foregroundStyle(Palette.muted) }
            if let omitted=history?.omitted,omitted>0 {
                Text("Showing recent events; "+String(omitted)+" earlier events are omitted from this view.")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
            if events.isEmpty {
                Text("No events received.").font(.footnote).foregroundStyle(Palette.muted)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(15).hotwireDataSurface()
            } else {
                let visible=showAll ? events : Array(events.suffix(20))
                if events.count>20 {
                    Button(showAll ? "Show recent 20" : "Show all "+String(events.count)+" retained events") { showAll.toggle() }
                        .font(.caption.weight(.semibold)).tint(Palette.orange)
                }
                LazyVStack(alignment:.leading,spacing:0) {
                    ForEach(visible,id:\.id) { event in
                        RunTimelineRow(event:event,last:event.id==visible.last?.id)
                    }
                }.padding(12).hotwireDataSurface()
            }
        }
    }
}

private struct RunTimelineRow:View {
    let event:HotwireEvent
    let last:Bool
    private var tint:Color {
        switch event.status.lowercased() {
        case "succeeded","completed": Palette.green
        case "failed","denied","degraded": .yellow
        case "running","dispatching": Palette.orange
        default: Palette.muted
        }
    }
    var body:some View {
        HStack(alignment:.top,spacing:10) {
            VStack(spacing:3) {
                Circle().fill(tint).frame(width:8,height:8).padding(.top,6)
                if !last { Rectangle().fill(.white.opacity(0.14)).frame(width:1).frame(maxHeight:.infinity) }
            }.frame(width:12)
            DisclosureGroup {
                Text(event.message.isEmpty ? "No message reported.":event.message)
                    .font(.system(.footnote,design:.monospaced)).textSelection(.enabled)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,8)
            } label: {
                VStack(alignment:.leading,spacing:4) {
                    HStack {
                        Text(event.status.replacingOccurrences(of:"_",with:" ").capitalized).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("#"+event.id).font(.caption2.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    Text(event.message.isEmpty ? "No message reported.":event.message)
                        .font(.caption).foregroundStyle(Palette.muted).lineLimit(2)
                }
            }.tint(Palette.orange).padding(.bottom,12)
        }
    }
}
