import SwiftUI

/// An inventory diagram, not a physical network topology or connectivity test.
struct MeshTopologyPanel:View {
    let nodes:[HotwireItem]
    let receivedAt:Date?
    let refresh:()->Void
    let canInspect:Bool
    let openNode:(HotwireItem)->Void
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body:some View {
        TimelineView(.periodic(from:.now,by:15)) { timeline in
            inventory(now:timeline.date)
        }
    }

    private func inventory(now:Date)->some View {
        let fresh=MeshPresentation.fresh(receivedAt:receivedAt,now:now)
        let reachable=nodes.filter{MeshPresentation.Status($0.status,receivedAt:receivedAt,now:now).reachable}.count
        return VStack(alignment:.leading,spacing:14) {
            VStack(spacing:14) {
                HStack {
                    VStack(alignment:.leading,spacing:3) {
                        Text("Your mesh").font(.title2.bold())
                        Text(fresh ? "Reported node inventory" : "Inventory snapshot stale").font(.caption).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Text(fresh ? String(reachable)+"/"+String(nodes.count) : "—")
                        .font(.title2.monospacedDigit().weight(.semibold))
                        .accessibilityLabel(fresh ? String(reachable)+" of "+String(nodes.count)+" nodes online or busy" : "Online count unknown; refresh inventory")
                }
                HStack {
                    if let receivedAt {
                        Text("Snapshot " + receivedAt.formatted(date:.omitted,time:.shortened))
                            .font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    HotwireActionButton(prominent:false,action:refresh) {
                        Label("Refresh",systemImage:"arrow.clockwise").font(.caption.weight(.semibold))
                            .padding(.vertical,5)
                    }
                }
                VStack(spacing:0) {
                    HStack(spacing:10) {
                        Image(systemName:"iphone.gen3")
                            .font(.system(size:26,weight:.medium))
                            .foregroundStyle(Palette.orange)
                        VStack(alignment:.leading,spacing:3) {
                            Text("MIATA").font(.headline)
                            Text("Coordinator").font(.caption).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength:4)
                        Image(systemName:"point.3.connected.trianglepath.dotted").foregroundStyle(Palette.muted)
                    }.padding(12).hotwireGlassCapsule()
                    if !nodes.isEmpty {
                        Rectangle().fill(.white.opacity(0.16)).frame(width:1,height:20)
                        Capsule().fill(.white.opacity(0.16)).frame(height:1).padding(.horizontal,24)
                    }
                }
                if nodes.isEmpty {
                    Text("No registered devices reported by MIATA.").font(.footnote).foregroundStyle(Palette.muted)
                        .frame(maxWidth:.infinity,alignment:.leading)
                } else {
                    let columns = dynamicType.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(),spacing:8),GridItem(.flexible(),spacing:8)]
                    LazyVGrid(columns:columns,spacing:8) {
                        ForEach(nodes) { node in
                            Button { openNode(node) } label: {
                                nodeTile(node,now:now)
                            }.buttonStyle(.plain).disabled(!canInspect)
                        }
                    }
                }
                Text("Lines represent registration with MIATA, not measured peer-to-peer connections.")
                    .font(.caption2).foregroundStyle(Palette.muted)
            }.padding(15).hotwireDataSurface(radius:26)
            if !canInspect && !nodes.isEmpty {
                Text("Node detail access is not granted.").font(.footnote).foregroundStyle(Palette.muted)
            }
        }
    }

    private func nodeTile(_ node:HotwireItem,now:Date)->some View {
        let status=MeshPresentation.Status(node.status,receivedAt:receivedAt,now:now)
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Image(systemName:"desktopcomputer").font(.title3).foregroundStyle(Palette.text)
                Spacer()
                Circle().fill(statusColor(status)).frame(width:8,height:8)
            }
            Text(node.title).font(.subheadline.weight(.semibold)).lineLimit(2)
            Text(status.label).font(.caption.weight(.medium)).foregroundStyle(statusColor(status))
            Text(node.subtitle).font(.caption2).foregroundStyle(Palette.muted).lineLimit(2)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
            .background(Palette.raised,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.white.opacity(0.07),lineWidth:1))
            .accessibilityElement(children:.combine)
    }

    private func statusColor(_ status:MeshPresentation.Status)->Color {
        switch status {
        case .online: Palette.green
        case .busy: Palette.orange
        case .uncertain,.draining: .yellow
        case .offline,.unknown,.stale: Palette.muted
        }
    }
}

struct MeshResourceMetrics:View {
    let values:[HotwireValue]
    private func value(_ label:String)->String? {
        values.first{$0.label.caseInsensitiveCompare(label) == .orderedSame}?.value
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Resource capacity").font(.headline)
            let ram=MeshPresentation.capacity(total:value("Memory"),available:value("Available memory"))
            let disk=MeshPresentation.capacity(total:value("Storage"),available:value("Free storage"))
            metric("Available memory",fraction:ram?.fraction,detail:ram?.description)
            metric("Free storage",fraction:disk?.fraction,detail:disk?.description)
            metric("CPU utilization",fraction:MeshPresentation.percentage(value("CPU utilization")),detail:value("CPU utilization"))
            Text("Last reported by node. Values are not reserved capacity.").font(.caption2).foregroundStyle(Palette.muted)
        }.padding(15).hotwireDataSurface(radius:22)
    }
    private func metric(_ label:String,fraction:Double?,detail:String?)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(label).font(.subheadline.weight(.medium))
            if let fraction {
                ProgressView(value:fraction).tint(Palette.orange)
                Text(detail ?? "Not reported").font(.caption).foregroundStyle(Palette.muted)
            } else {
                Text("Not reported or invalid").font(.caption).foregroundStyle(Palette.muted)
            }
        }.accessibilityElement(children:.combine)
    }
}

struct MeshNodeDetail:View {
    let resource:HotwireResource
    let nodeID:String
    let receivedAt:Date?
    let refresh:()->Void

    private var node:HotwireItem? { resource.sections.flatMap(\.items).first{$0.id==nodeID} }
    private func metric(_ key:String)->String? { resource.values?.first{$0.label.caseInsensitiveCompare(key) == .orderedSame}?.value }

    var body:some View {
        TimelineView(.periodic(from:.now,by:15)) { timeline in
            let status=MeshPresentation.Status(node?.status,receivedAt:receivedAt,now:timeline.date)
            VStack(alignment:.leading,spacing:12) {
                AccentPanel {
                    HStack(alignment:.center) {
                        Image(systemName:"desktopcomputer").font(.largeTitle).foregroundStyle(Palette.orange)
                        VStack(alignment:.leading,spacing:4) {
                            Text(node?.title ?? nodeID).font(.title2.bold())
                            Text(status.label).font(.subheadline.weight(.semibold)).foregroundStyle(status.reachable ? Palette.green:Palette.muted)
                        }
                        Spacer(minLength:0)
                    }
                    HotwireActionButton(prominent:false,action:refresh) {
                        Label("Refresh",systemImage:"arrow.clockwise").font(.subheadline)
                            .frame(maxWidth:.infinity).padding(.vertical,4)
                    }
                    if let receivedAt {
                        Text("Snapshot "+receivedAt.formatted(date:.omitted,time:.shortened)).font(.caption).foregroundStyle(Palette.muted)
                    }
                }
                if node == nil {
                    Text("MIATA did not return this node.").font(.footnote).foregroundStyle(Palette.muted)
                } else {
                    VStack(alignment:.leading,spacing:10) {
                        Text("Connection").font(.headline)
                        ForEach(["Connection","Latency","Last seen","Battery"],id:\.self) { key in
                            MetricLine(label:key,value:metric(key) ?? "Not reported")
                        }
                        if status == .stale { Text("Historical snapshot — refresh before relying on it.").font(.caption).foregroundStyle(Palette.muted) }
                        else if !status.reachable { Text("Node is not confirmed ready for work.").font(.caption).foregroundStyle(Palette.muted) }
                    }.padding(15).hotwireDataSurface()
                    if let maintenance=metric("Maintenance") {
                        VStack(alignment:.leading,spacing:10) {
                            Label("Maintenance",systemImage:"wrench.and.screwdriver").font(.headline)
                            MetricLine(label:"Reported mode",value:maintenance)
                            ForEach(["Queued jobs","Active jobs","Uncertain jobs"],id:\.self) {key in
                                MetricLine(label:key,value:metric(key) ?? "Not reported")
                            }
                            if status == .stale {
                                Text("Historical status. Refresh to inspect current maintenance state.").font(.caption).foregroundStyle(Palette.muted)
                            } else if maintenance=="Draining" {
                                Text("New assignments are paused. Queued work is preserved. Maintenance changes are controlled locally on MIATA.").font(.caption).foregroundStyle(Palette.muted)
                            }
                        }.padding(15).hotwireDataSurface()
                    }
                    if status.reachable {
                        MeshResourceMetrics(values:resource.values ?? [])
                    } else {
                        Text("Resource meters hidden until a current online or busy status is reported.").font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
            }
        }
    }
}
