import SwiftUI

struct CloudInventoryCard:View {
    let item:HotwireItem
    let receivedAt:Date?
    let canInspect:Bool
    let canRefresh:Bool
    let checking:Bool
    let inspect:()->Void
    let refresh:(HotwireAction)->Void
    private var action:HotwireAction? { item.actions?.first{$0.id=="cloud-refresh"} }
    private var symbol:String {
        switch item.title.lowercased() {
        case "codespaces":"chevron.left.forwardslash.chevron.right"
        case "colab":"cpu"
        case "kaggle":"chart.bar.xaxis"
        default:"cloud"
        }
    }
    var body:some View {
        TimelineView(.periodic(from:.now,by:15)) { timeline in
            let fresh=MeshPresentation.fresh(receivedAt:receivedAt,now:timeline.date)
            let state=CloudInventoryPolicy.State(item.status,fresh:fresh)
            VStack(alignment:.leading,spacing:12) {
                HStack(alignment:.top,spacing:12) {
                    Image(systemName:symbol).font(.system(size:24,weight:.medium))
                        .foregroundStyle(Palette.orange).frame(width:48,height:48)
                        .background(Palette.raised,in:RoundedRectangle(cornerRadius:15))
                    VStack(alignment:.leading,spacing:4) {
                        Text(CloudInventoryPolicy.name(item)).font(.headline)
                        Text(checking ? "Checking inventory":state.label).font(.caption.weight(.semibold))
                            .foregroundStyle(state == .unavailable ? .yellow:Palette.muted)
                    }
                    Spacer(minLength:0)
                    if checking || state == .pending { ProgressView().controlSize(.small) }
                }
                Text(item.subtitle).font(.footnote).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal:false,vertical:true)
                HStack {
                    if canInspect {
                        HotwireActionButton(prominent:false,action:inspect) {
                            Label("Details",systemImage:"info.circle").font(.caption.weight(.semibold)).frame(minHeight:32)
                        }
                    }
                    Spacer(minLength:4)
                    if let action {
                        HotwireActionButton(prominent:false,action:{refresh(action)}) {
                            Label("Check",systemImage:"arrow.clockwise").font(.caption.weight(.semibold)).frame(minHeight:32)
                        }.disabled(!canRefresh || checking || state == .pending || !fresh)
                    }
                }
                if !fresh { Text("Pull to refresh before requesting another check.").font(.caption2).foregroundStyle(Palette.muted) }
                else if action==nil { Text("No inventory-check action reported.").font(.caption2).foregroundStyle(Palette.muted) }
            }.padding(15).hotwireDataSurface()
        }
    }
}

struct CloudInventoryDetail:View {
    let resource:HotwireResource
    let sourceID:String
    let receivedAt:Date?
    let canRefresh:Bool
    let checking:Bool
    let notice:String?
    let refresh:(HotwireAction)->Void
    @Bindable var connection:HotwireConnection
    let openRun:(String)->Void
    @State private var stopTarget:HotwireItem?
    private var registered:Bool {
        resource.values?.first{$0.label=="Stop capability"}?.value=="Registered"
    }
    private var item:HotwireItem? {
        CloudInventoryPolicy.target(resource.sections.flatMap(\.items),id:sourceID)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            if let item {
                CloudInventoryCard(item:item,receivedAt:receivedAt,canInspect:false,
                    canRefresh:canRefresh,checking:checking,inspect:{},refresh:refresh)
                AccentPanel {
                    Text("Provider details").font(.headline)
                    ForEach(resource.values ?? []) { value in
                        MetricLine(label:value.label,value:value.value)
                    }
                    Text("Authentication and inventory observations do not establish compute availability, account quota or cost.")
                        .font(.caption).foregroundStyle(Palette.muted)
                }
                if item.title.lowercased()=="codespaces" {
                    if let section=resource.sections.first(where:{$0.id=="codespaces"}) {
                        VStack(alignment:.leading,spacing:12) {
                            Text("Codespaces").font(.title2.bold())
                            Text("Last reported inventory, not a live compute or quota check.").font(.caption).foregroundStyle(Palette.muted)
                            if section.items.isEmpty {
                                Text("No Codespaces in the returned list.").font(.footnote).foregroundStyle(Palette.muted)
                            }
                            ForEach(section.items) { space in
                                DisclosureGroup {
                                    VStack(alignment:.leading,spacing:8) {
                                        Text(space.title).font(.system(.footnote,design:.monospaced)).textSelection(.enabled)
                                        Text(space.subtitle).font(.footnote).textSelection(.enabled)
                                        Text("Reported state: "+(space.status ?? "unknown")).font(.caption)
                                        if registered && connection.permits("cloud:stop") && space.status?.lowercased()=="available" {
                                            HotwireActionButton(prominent:false,action:{stopTarget=space}) {
                                                Label("Review stop",systemImage:"stop.circle").font(.subheadline.weight(.semibold)).frame(minHeight:32)
                                            }
                                        } else {
                                            Text(registered ? "Stop-only permission or eligible state required." : "Stop capability not registered on the worker.")
                                                .font(.caption).foregroundStyle(Palette.muted)
                                        }
                                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.top,8)
                                } label: {
                                    HStack(alignment:.top,spacing:10) {
                                        Image(systemName:"chevron.left.forwardslash.chevron.right").foregroundStyle(Palette.orange)
                                        VStack(alignment:.leading,spacing:4) {
                                            Text(space.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                                            Text(space.subtitle).font(.caption).foregroundStyle(Palette.muted)
                                            Text(space.status ?? "unknown").font(.caption.weight(.medium)).foregroundStyle(Palette.muted)
                                        }
                                        Spacer(minLength:0)
                                    }
                                }.tint(Palette.orange).padding(12).hotwireDataSurface(radius:16)
                            }
                        }
                    } else {
                        Text("No validated Codespace list has been returned. Request an inventory check.").font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
                if let notice { Text(notice).font(.footnote).foregroundStyle(Palette.muted) }
                Label("Starting or creating cloud compute is not enabled",systemImage:"lock.shield")
                    .font(.footnote).foregroundStyle(Palette.muted)
            } else {
                Text("MIATA did not return this cloud source.").font(.footnote).foregroundStyle(Palette.muted)
            }
        }.sheet(item:$stopTarget) { space in
            CloudStopPlanSheet(sourceID:sourceID,space:space,connection:connection,openRun:openRun)
        }
    }
}

