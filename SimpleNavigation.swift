import SwiftUI

// Task-first entry points. Existing capability-backed detail screens remain unchanged.
struct SimpleDestination: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            HStack(spacing:12) {
                Image(systemName:icon).font(.system(size:19,weight:.medium))
                    .foregroundStyle(Palette.orange).frame(width:34,height:38)
                VStack(alignment:.leading,spacing:3) {
                    Text(title).font(.system(size:16,weight:.semibold)).foregroundStyle(Palette.text)
                    Text(subtitle).font(.caption).foregroundStyle(Palette.muted)
                }
                Spacer(minLength:8)
                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
            }.padding(12).frame(minHeight:58).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct SimplePageHeading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.system(size:35,weight:.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(Palette.muted)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct SimpleHome: View {
    @Bindable var model: ControlModel
    @Bindable var connection: HotwireConnection
    let open: (PageRoute)->Void
    let refresh: () async -> Void
    let selectWork: ()->Void
    @AppStorage("hotwire.selectedWorkspace") private var workspaceID=""
    @State private var recent:HotwireItem?
    @State private var legacyActivity=false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack(alignment:.top) {
                    SimplePageHeading(title:"HOTWIRE",subtitle:connection.gatewayReachable ? (connection.paired ? "MIATA connected" : "MIATA reachable - pairing required") : "MIATA unavailable")
                    Button { open(PageRoute(.garage)) } label: {
                        Image(systemName:"gearshape").font(.title2).frame(width:44,height:44)
                    }.buttonStyle(.plain).accessibilityLabel("Settings")
                }
                if !connection.paired {
                    SimpleDestination(title:"Connect MIATA",subtitle:"Check your connection and access",icon:"link") { open(PageRoute(.connection)) }.hotwireDataSurface()
                }
                if let notice=model.notice { footnote(notice) }
                AccentPanel {
                    Text("Continue working").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                    Text(recent?.title ?? "Your projects").font(.title2.bold())
                    footnote(recent?.subtitle ?? "Open a workspace to pick up where you left off.")
                    primary(recent == nil ? "Browse projects" : "Open workspace") {
                        if let recent, connection.supports("workspaces") { open(PageRoute(.changes,id:recent.id)) }
                        else { selectWork() }
                    }
                }
                sectionTitle("Quick actions")
                VStack(spacing:0) {
                    SimpleDestination(title:"New task",subtitle:"Describe what you want done",icon:"plus.circle") { open(PageRoute(.newRun)) }
                    Divider()
                    SimpleDestination(title:"Remote desktop",subtitle:"Connect to a supported device",icon:"display") { open(PageRoute(.remoteDevice)) }
                    Divider()
                    SimpleDestination(title:"Browse files",subtitle:"Connected storage",icon:"folder") { open(PageRoute(.storage)) }
                }.hotwireDataSurface()
                HStack {
                    sectionTitle("Needs your attention")
                    Spacer()
                    Text(HotwireStatePolicy.countLabel(model.approvalsState,count:model.approvals.count)).font(.caption).foregroundStyle(Palette.orange)
                }
                if model.approvalsState.canAct && connection.supports("approvals") {
                    if model.approvals.isEmpty { footnote("No pending approvals.") }
                    ForEach(model.approvals) { item in
                        SimpleDestination(title:item.title,subtitle:item.detail,icon:"bell") { open(PageRoute(.approval,id:item.id)) }.hotwireDataSurface()
                    }
                } else { footnote(model.approvalsState.label) }
                HStack {
                    sectionTitle("Active work")
                    Spacer()
                    Button("Activity & controls") { legacyActivity=true }.font(.caption.weight(.semibold)).foregroundStyle(Palette.orange)
                }
                if model.runsState.canAct && connection.supports("runs") {
                    RunList(runs:model.running,open:{ open(PageRoute(.runDetail,id:$0.id)) })
                } else { footnote(model.runsState.label) }
            }.padding(.horizontal,20).padding(.top,8).padding(.bottom,20)
        }
        .refreshable { await refresh(); await loadRecent() }
        .task(id:connection.capabilitySignature+"|"+workspaceID) { await loadRecent() }
        .sheet(isPresented:$legacyActivity) {
            VStack {
                HStack { Spacer(); Button("Done") { legacyActivity=false }.padding(16) }
                NowScreen(model:model,connection:connection,open:{ route in legacyActivity=false; open(route) },refresh:{ Task { await refresh() } })
            }.preferredColorScheme(.dark)
        }
    }
    private func loadRecent() async {
        recent=nil
        guard connection.supports("workspaces"), !workspaceID.isEmpty else { return }
        let signature=connection.capabilitySignature
        if let result=try? await connection.resource("workspaces"), !Task.isCancelled, connection.capabilitySignature == signature {
            recent=result.sections.flatMap(\.items).first { $0.id == workspaceID }
        }
    }
}

struct SimpleWork: View {
    @Bindable var model: ControlModel
    @Bindable var connection: HotwireConnection
    let open: (PageRoute)->Void
    @AppStorage("hotwire.selectedWorkspace") private var workspaceID=""
    @State private var projects:[HotwireItem]=[]
    @State private var loading=false
    @State private var error:String?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                SimplePageHeading(title:"Work",subtitle:"Projects, tasks and agent activity")
                primary("New task") { open(PageRoute(.newRun)) }
                sectionTitle("Projects")
                if loading { ProgressView().tint(Palette.orange) }
                else if let error { footnote(error); secondary("Retry") { Task { await load() } } }
                else if projects.isEmpty { footnote("No confirmed projects available.") }
                if !projects.isEmpty && connection.supports("workspaces") {
                    VStack(spacing:0) {
                        ForEach(projects) { item in
                            SimpleDestination(title:item.title,subtitle:item.subtitle,icon:"folder") {
                                workspaceID=item.id
                                open(PageRoute(.changes,id:item.id))
                            }
                        }
                    }.hotwireDataSurface()
                }
                sectionTitle("Agents & tasks")
                if model.runsState.canAct && connection.supports("runs") {
                    RunList(runs:model.running+model.queued,open:{ open(PageRoute(.runDetail,id:$0.id)) })
                } else { footnote(model.runsState.label) }
                SimpleDestination(title:"History",subtitle:"Past runs and outcomes",icon:"clock.arrow.circlepath") { open(PageRoute(.history)) }.hotwireDataSurface()
            }.padding(.horizontal,20).padding(.top,8).padding(.bottom,20)
        }.task(id:connection.capabilitySignature) { await load() }.refreshable { await load() }
    }
    private func load() async {
        projects=[]; error=nil
        guard connection.supports("workspaces") else { error="Project access is unavailable. Check MIATA pairing and permissions."; return }
        loading=true
        defer { loading=false }
        let signature=connection.capabilitySignature
        do {
            let result=try await connection.resource("workspaces")
            guard !Task.isCancelled, connection.capabilitySignature == signature else { return }
            projects=result.sections.flatMap(\.items)
        } catch { if !Task.isCancelled { self.error=error.localizedDescription } }
    }
}

struct SimpleLab: View {
    @Bindable var connection:HotwireConnection
    let open:(PageRoute)->Void
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                SimplePageHeading(title:"Lab",subtitle:"Devices, compute and connected services")
                SimpleDestination(title:"MIATA",subtitle:connection.paired ? "Connected - manage access" : "Check connection and pairing",icon:"iphone") { open(PageRoute(.connection)) }.hotwireDataSurface()
                sectionTitle("Compute")
                VStack(spacing:0) {
                    SimpleDestination(title:"Devices & cloud",subtitle:"Nodes, Codespaces and other cloud resources",icon:"server.rack") { open(PageRoute(.mesh)) }
                    Divider()
                    SimpleDestination(title:"Remote desktop",subtitle:"Operate a connected machine",icon:"display") { open(PageRoute(.remoteDevice)) }
                }.hotwireDataSurface()
                sectionTitle("Services")
                VStack(spacing:0) {
                    SimpleDestination(title:"Storage & files",subtitle:"Browse registered sources",icon:"externaldrive") { open(PageRoute(.storage)) }
                    Divider()
                    SimpleDestination(title:"AI providers",subtitle:"Models, routes and usage",icon:"cpu") { open(PageRoute(.models)) }
                    Divider()
                    SimpleDestination(title:"Tools & integrations",subtitle:"Discover and review capabilities",icon:"powerplug") { open(PageRoute(.installReview)) }
                    Divider()
                    SimpleDestination(title:"Network & diagnostics",subtitle:"Connection paths and node health",icon:"network") { open(PageRoute(.nodePaths)) }
                }.hotwireDataSurface()
                primary("Add resource") { open(PageRoute(.addConnection)) }
                SimpleDestination(title:"Advanced settings",subtitle:"Permissions, automation and system integrations",icon:"gearshape") { open(PageRoute(.garage)) }.hotwireDataSurface()
            }.padding(.horizontal,20).padding(.top,8).padding(.bottom,20)
        }
    }
}
