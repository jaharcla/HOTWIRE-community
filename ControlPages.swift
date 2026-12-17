import SwiftUI
import UIKit

enum ControlPage: String, Hashable {
    case newRun, limits, approval, runDetail, history, changes, context, mesh, nodePaths
    case offline, addConnection, garage, models, permissions, recipes, automations
    case hunter, installReview, remoteDevice, iosExtensions, connection, workspaces, storage

    var title: String {
        switch self {
        case .newRun: "New task"
        case .limits: "Run limits"
        case .approval: "Needs you"
        case .runDetail: "Run detail"
        case .history: "Run history"
        case .changes: "Work"
        case .context: "Context"
        case .mesh: "Devices & cloud"
        case .nodePaths: "Connection paths"
        case .offline: "Now"
        case .addConnection: "Add connection"
        case .garage: "Settings & tools"
        case .models: "Models & quotas"
        case .permissions: "Permissions"
        case .recipes: "Recipes"
        case .automations: "Automations"
        case .hunter: "Hunter"
        case .installReview: "Review capability"
        case .remoteDevice: "MSI desktop"
        case .iosExtensions: "iOS integration"
        case .connection: "MIATA connection"
        case .workspaces: "Work"
        case .storage: "Storage"
        }
    }

    var subtitle: String {
        switch self {
        case .newRun: "Describe a goal. MIATA resolves the route."
        case .limits: "Enforced policies, not estimates."
        case .approval: "Review the action before allowing it."
        case .runDetail: "Execution, workers and recovery."
        case .history: "Inspect outcomes and recover work."
        case .changes: "Project workspace"
        case .context: "Choose what agents can see."
        case .mesh: "Devices and capabilities, separately."
        case .nodePaths: "Remote worker · path management"
        case .offline: "MIATA cannot be reached"
        case .addConnection: "Choose what you want to connect."
        case .garage: "Everything that makes MIATA more capable."
        case .models: "Routing that respects your allowances."
        case .permissions: "Tool scope · per agent and workspace"
        case .recipes: "Reusable plans with limits built in."
        case .automations: "Inbound triggers and scheduled recipes."
        case .hunter: "Findings, not another dashboard."
        case .installReview: "MCP / GitHub repository"
        case .remoteDevice: "Screenpipe desktop feed"
        case .iosExtensions: "Control your cloud beyond the app."
        case .connection: "Pair with your private MIATA endpoint."
        case .workspaces: "Project workspaces"
        case .storage: "Browse registered storage sources."
        }
    }

    var parent: String? {
        switch self {
        case .newRun, .approval, .runDetail, .history, .garage, .mesh, .workspaces, .storage, .connection: "Back"
        case .limits: "New run"
        case .changes: "Projects"
        case .context: "Back"
        case .nodePaths, .addConnection: "Lab"
        case .remoteDevice: "MSI"
        case .models, .permissions, .recipes, .automations, .hunter, .installReview, .iosExtensions: "Back"
        default: nil
        }
    }

    var resource: String {
        switch self {
        case .limits: "limits"
        case .approval: "approvals"
        case .runDetail, .history: "runs"
        case .changes: "work-changes"
        case .context: "context"
        case .mesh: "mesh"
        case .nodePaths: "node-paths"
        case .models: "models"
        case .permissions: "permissions"
        case .recipes: "recipes"
        case .automations: "automations"
        case .hunter: "hunter"
        case .installReview: "install-review"
        case .remoteDevice: "remote-device"
        case .iosExtensions: "ios-extensions"
        case .workspaces: "workspaces"
        case .storage: "storage"
        default: rawValue
        }
    }
}

struct PageRoute: Hashable {
    let page: ControlPage
    var id: String?
    var plan: HotwirePlan?
    init(_ page: ControlPage, id: String? = nil, plan: HotwirePlan? = nil) { self.page = page; self.id = id; self.plan = plan }
}

private struct LinkRow: Identifiable {
    let title: String
    let subtitle: String
    let icon: String
    let page: ControlPage
    var id: String { title }
}

private struct LinkGroup: Identifiable {
    let title: String
    let rows: [LinkRow]
    var id: String { title }
}

private let garageGroups: [LinkGroup] = [
    .init(title:"Intelligence", rows:[
        .init(title:"Models & quotas", subtitle:"Providers, combos, fallbacks", icon:"cpu", page:.models),
        .init(title:"MCPs & skills", subtitle:"Discover, review and install", icon:"powerplug", page:.installReview),
        .init(title:"Memory & storage", subtitle:"Contexts, artifacts, backups", icon:"folder", page:.context)
    ]),
    .init(title:"Execution", rows:[
        .init(title:"Recipes", subtitle:"Saved goals and limits", icon:"bolt", page:.recipes),
        .init(title:"Compute & runtimes", subtitle:"Local and remote workers", icon:"server.rack", page:.mesh),
        .init(title:"Automations", subtitle:"Schedules, webhooks, events", icon:"waveform.path", page:.automations)
    ]),
    .init(title:"Control", rows:[
        .init(title:"Permissions & audit", subtitle:"Access rules and activity", icon:"lock", page:.permissions),
        .init(title:"Hunter inbox", subtitle:"Opportunity discovery", icon:"magnifyingglass", page:.hunter),
        .init(title:"iOS extensions", subtitle:"System actions and live activity", icon:"iphone", page:.iosExtensions)
    ])
]

private let connectionGroups: [LinkGroup] = [
    .init(title:"Devices", rows:[
        .init(title:"Pair with MIATA", subtitle:"Verify private endpoint and credential", icon:"server.rack", page:.connection),
        .init(title:"Discover devices", subtitle:"Authorized node inventory", icon:"network", page:.mesh)
    ]),
    .init(title:"Services", rows:[
        .init(title:"Model provider", subtitle:"Review available routes", icon:"cpu", page:.models),
        .init(title:"MCP or skill", subtitle:"Review source and permissions", icon:"powerplug", page:.installReview),
        .init(title:"Storage", subtitle:"Browse registered sources", icon:"cloud", page:.storage),
        .init(title:"Compute", subtitle:"Review remote nodes", icon:"server.rack", page:.nodePaths),
        .init(title:"Agent", subtitle:"Review agent access", icon:"person.crop.circle", page:.permissions),
        .init(title:"Tunnel", subtitle:"Review private connection", icon:"network", page:.connection)
    ])
]

struct ControlPageView: View {
    let route: PageRoute
    @Bindable var connection: HotwireConnection
    let open: (PageRoute) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var resource: HotwireResource?
    @State private var error: String?
    @State private var loading = false
    @State private var loadEpoch = UUID()
    @State private var resourceReceivedAt:Date?
    @State private var selected: HotwireAction?
    @State private var actionReview:ActionReview?
    @State private var queuedReview:ActionReview?
    @State private var submittingAction=false
    @State private var cloudChecking:String?
    @State private var cloudNotice:String?
    @State private var selectedItem: String?
    @State private var editingAction: HotwireAction?
    @State private var actionFields: [String:String] = [:]
    @State private var actionError: String?
    @State private var segment = "Changes"
    @State private var credential = ""
    @State private var editingCredential = false
    @State private var pairingBusy = false
    @State private var streamTask: Task<Void, Never>?
    @State private var runHistory:RunEventHistory?
    @State private var streamEpoch=UUID()
    @State private var streamState:RunStreamState = .paused
    @State private var streamIssue:String?
    @State private var selectedResourceID: String?
    @State private var selectedResourceDetail: HotwireResource?
    @State private var artifactFile: ArtifactFile?
    @State private var informationItem: HotwireItem?
    @State private var informationValues: [HotwireValue] = []
    @State private var informationError: String?
    @State private var workspaces: [HotwireItem] = []
    @State private var selectedWorkspace: HotwireItem?
    @State private var workspaceReport: WorkspaceInspection?
    @State private var workspacePath = ""
    @State private var workspaceBusy = false
    @State private var resolvedDebugRun = false
    @AppStorage("hotwire.selectedWorkspace") private var workspaceID = ""

    private var page: ControlPage { route.page }
    private var groups: [LinkGroup] {
        switch page {
        case .garage: garageGroups
        case .addConnection: connectionGroups
        default: []
        }
    }

    var body: some View {
        Group {
            if page == .newRun {
                if route.plan != nil || route.id != nil {
                    NewRunWorkflow(connection: connection, open: open, initialPlan:route.plan, initialWorkspace:route.id)
                } else {
                    NativeAgentRunPanel(connection:connection,fullScreen:true)
                        .toolbar(.hidden,for:.tabBar)
                }
            } else if page == .storage {
                StorageBrowserView(connection:connection,open:open)
            } else if page == .limits {
                NewRunWorkflow(connection:connection,open:open,initialEditor:.limits)
            } else {
                ScrollView(showsIndicators:false) {
                    VStack(alignment:.leading, spacing:11) {
                        header
                        if page == .changes {
                            if let workspace = selectedWorkspace?.id {
                                primary("New task in this project") { open(PageRoute(.newRun,id:workspace)) }
                            }
                            HStack(spacing:2) {
                                ForEach(["Files","Changes","Terminal","Context"], id:\.self) { value in
                                    Button {
                                        if value == "Context" { open(PageRoute(.context)) }
                                        else { segment=value; workspaceReport=nil; workspacePath=""; Task { await load() } }
                                    } label: {
                                        Text(value).font(.system(size:14,weight:.medium))
                                            .frame(maxWidth:.infinity).frame(height:34)
                                            .background(segment == value ? Color(hex:0x454042) : .clear,in:RoundedRectangle(cornerRadius:8))
                                    }.buttonStyle(.plain)
                                }
                            }.padding(2).background(Color(hex:0x282526),in:RoundedRectangle(cornerRadius:11))
                        }
                        if !groups.isEmpty {
                            ForEach(groups) { group in
                                sectionTitle(group.title)
                                VStack(spacing:0) {
                                    ForEach(group.rows) { row in
                                        Button { open(PageRoute(row.page)) } label: {
                                            ControlRow(title:row.title, subtitle:row.subtitle, icon:row.icon)
                                        }.buttonStyle(.plain)
                                    }
                                }.hotwireDataSurface(radius:18)
                            }
                            footnote(page == .garage ? "New modules appear when capabilities are verified." : "Review dependencies, scope, cost and live connectivity before activation.")
                        } else if page == .connection {
                            pairingContent
                        } else if page == .offline {
                            offlineContent
                        } else if page == .installReview {
                            ExtensionDiscoveryPanel(connection:connection)
                            MCPReviewPanel(connection:connection)
                            if resource != nil { resourceContent }
                        } else if page == .remoteDevice {
                            ScreenpipeDesktopPanel(connection:connection)
                        } else if page == .iosExtensions {
                            SystemIntegrationContent()
                        } else if page == .changes && resource == nil && !loading && !workspaces.isEmpty {
                            workReviewUnavailable
                        } else if resource == nil && !loading && !(page == .models && !connection.inferenceModels.isEmpty) {
                            UnavailablePageContent(page:page, open:open, retry:{
                                Task { await connection.refresh(); await load() }
                            })
                        } else {
                            resourceContent
                        }
                    }.padding(.horizontal,20).padding(.top,4).padding(.bottom,18)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await load() }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task(id:route) { if page != .newRun { await load() } }
        .onChange(of:connection.capabilitySignature) { _, signature in
            if signature != "unpaired" { Task { await load() } }
            else { loadEpoch=UUID(); resource=nil; selectedResourceDetail=nil; loading=false; stopStream(clear:true) }
        }
        .onDisappear { stopStream(clear:false) }
        .onChange(of:selected) { _, action in
            guard let action else { return }
            let review=ActionReview(action:action,item:selectedItem,fields:actionFields,capabilitySignature:connection.capabilitySignature)
            selected=nil
            guard !submittingAction,actionReview==nil else { return }
            if editingAction != nil { queuedReview=review }
            else { actionReview=review }
        }
        .sheet(item:$actionReview) { review in
            ActionReviewSheet(review:review,connection:connection,submitting:submittingAction,
                confirm:{ Task { await submitReview(review) } })
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(submittingAction)
        }
        .sheet(item:$artifactFile) { file in
            NavigationStack {
                VStack(alignment:.leading,spacing:16) {
                    Text(file.url.lastPathComponent).font(.headline)
                    ShareLink(item:file.url) { Label("Share artifact",systemImage:"square.and.arrow.up") }
                    Spacer()
                }.padding(20)
                .navigationTitle("Artifact")
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { artifactFile=nil } } }
            }.preferredColorScheme(.dark)
        }
        .sheet(item:$informationItem) { item in
            NavigationStack {
                VStack(alignment:.leading,spacing:12) {
                    AccentPanel {
                        Text(item.title).font(.system(size:22,weight:.bold)).textSelection(.enabled)
                        footnote(item.subtitle)
                        if let status=item.status { MetricLine(label:"Status",value:status) }
                        ForEach(informationValues) { value in MetricLine(label:value.label,value:value.value) }
                        if let informationError { footnote(informationError) }
                        if let text=item.text { textBlock(text) }
                    }
                    Spacer()
                }.padding(20)
                .navigationTitle("Model route")
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { informationItem=nil } } }
            }.preferredColorScheme(.dark)
        }
        .sheet(item:$editingAction,onDismiss:{
            if let review=queuedReview { queuedReview=nil;actionReview=review }
        }) { action in
            ActionFieldsSheet(action:action) { fields in
                actionFields=fields.merging(actionFields,uniquingKeysWith:{ new,_ in new })
                queuedReview=ActionReview(action:action,item:selectedItem,fields:actionFields,capabilitySignature:connection.capabilitySignature)
            }
        }
        .alert("MIATA",isPresented:Binding(get:{ actionError != nil },set:{ if !$0 { actionError=nil } })) {
            Button("OK",role:.cancel) { actionError=nil }
        } message: { Text(actionError ?? "") }
    }

    private var workReviewUnavailable: some View {
        VStack(alignment:.leading,spacing:11) {
            AccentPanel {
                Text("Review summary").font(.system(size:23,weight:.bold))
                footnote("Workspace changes have not been reported by MIATA.")
                if let selectedWorkspace { MetricLine(label:"Workspace",value:selectedWorkspace.title) }
            }
            sectionTitle(segment == "Changes" ? "Review changes" : segment)
            if segment == "Changes" {
                textBlock("Diff not reported")
                HStack(spacing:10) {
                    primary("Approve patch") {}.disabled(true)
                    secondary("Request edits") {}.disabled(true)
                }
            } else {
                footnote("This workspace capability is unavailable on MIATA.")
            }
            if connection.supports("runs") {
                secondary("View run history") { open(PageRoute(.history)) }
            }
            secondary("Project context") { open(PageRoute(.context)) }
        }
    }

    private var header: some View {
        VStack(alignment:.leading,spacing:3) {
            if page == .changes && !workspaces.isEmpty {
                Menu {
                    ForEach(workspaces) { workspace in
                        Button(workspace.title) {
                            selectedWorkspace=workspace
                            workspaceID=workspace.id
                            resource=nil; workspaceReport=nil; workspacePath=""
                            selectedResourceID=nil; selectedResourceDetail=nil
                            Task { await load() }
                        }
                    }
                } label: {
                    Text(selectedWorkspace?.title ?? "Project").font(.system(size:35,weight:.bold)).foregroundStyle(Palette.text)
                }
            } else {
                Text(page == .runDetail ? resource?.goal ?? page.title : [.approval,.history,.context,.mesh,.models,.permissions,.recipes,.automations,.hunter,.installReview,.remoteDevice,.nodePaths].contains(page) ? page.title : resource?.title ?? page.title)
                    .font(.system(size:35,weight:.bold)).lineLimit(2)
            }
            Text(page == .approval ? page.subtitle : selectedWorkspace?.subtitle ?? resource?.subtitle ?? page.subtitle)
                .font(.system(size:14)).foregroundStyle(Palette.muted)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private var resourceContent: some View {
        VStack(alignment:.leading,spacing:11) {
            if page == .approval, let resource {
                approvalContent(resource)
            } else if page == .changes, let resource {
                workspaceContent(resource)
            } else if page == .runDetail, let resource, let id=route.id {
                runDetailContent(resource,id:id)
            } else if page == .mesh, let resource {
                let items=resource.sections.flatMap(\.items)
                let nodes=MeshPresentation.nodes(items)
                let cloud=items.filter { $0.id.hasPrefix("cloud.") }
                MeshTopologyPanel(nodes:nodes,receivedAt:resourceReceivedAt,refresh:{ Task { await load() } },canInspect:connection.supports("node-paths"),openNode:{ node in
                    open(PageRoute(.nodePaths,id:node.id))
                })
                if connection.supports("node-paths") {
                    secondary("Connection paths") { open(PageRoute(.nodePaths)) }
                }
                if connection.permits("mesh:read") {
                    NativeAgentRunPanel(connection:connection)
                    NativeCodespacesPanel(connection:connection)
                }
                if !cloud.isEmpty {
                    DisclosureGroup("Other cloud connections") {
                        cloudRows(cloud)
                    }.padding(14).hotwireDataSurface()
                }
                sectionTitle("Capabilities")
                navigationRows(garageGroups[0].rows)
                secondary("Add connection") { open(PageRoute(.addConnection)) }
            } else if page == .nodePaths, let resource {
                let items=resource.sections.flatMap(\.items)
                let paths=MeshPresentation.nodes(items)
                let cloud=items.filter{$0.id.hasPrefix("cloud.")}
                if let id=route.id,id.hasPrefix("cloud.") {
                    CloudInventoryDetail(resource:resource,sourceID:id,receivedAt:resourceReceivedAt,
                        canRefresh:connection.permits("mesh:read"),checking:cloudChecking==id,notice:cloudNotice,
                        refresh:{ action in choose(action,item:id) },connection:connection,
                        openRun:{ run in open(PageRoute(.runDetail,id:run));open(PageRoute(.approval,id:run)) })
                } else if let id=route.id {
                    MeshNodeDetail(resource:resource,nodeID:id,receivedAt:resourceReceivedAt,refresh:{ Task { await load() } })
                } else {
                    AccentPanel {
                        Text("Connection paths").font(.title2.bold())
                        footnote("Reported transport and latency for registered devices.")
                    }
                    if paths.isEmpty { footnote("No connection paths reported.") }
                    VStack(spacing:0) {
                        ForEach(paths) { path in
                            Button { open(PageRoute(.nodePaths,id:path.id)) } label: {
                                ControlRow(title:path.title,subtitle:path.subtitle,icon:"network",status:path.status)
                            }.buttonStyle(.plain)
                        }
                    }.hotwireDataSurface(radius:18)
                    if !cloud.isEmpty {
                        sectionTitle("Cloud inventory")
                        cloudRows(cloud)
                    }
                }
            } else if page == .hunter, let resource {
                sectionTitle("New findings")
                if let detail=selectedResourceDetail ?? (route.id == nil ? nil : resource), let id=selectedResourceID ?? route.id {
                    let item=resource.sections.flatMap(\.items).first { $0.id == id }
                    AccentPanel {
                        if let status=item?.status {
                            Text(status.replacingOccurrences(of:"_",with:" ").capitalized)
                                .font(.system(size:12,weight:.semibold)).foregroundStyle(Color(hex:0xFFD078))
                        }
                        Text(item?.title ?? detail.title ?? "Finding").font(.system(size:24,weight:.bold))
                        if let subtitle=item?.subtitle { footnote(subtitle) }
                        if let summary=detail.summary { footnote(summary) }
                        ForEach(detail.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                    }
                    if let text=detail.text { textBlock(text) }
                    actionButtons(detail.availableActions(for:id),item:id)
                } else if resource.sections.flatMap(\.items).isEmpty {
                    footnote("No findings reported by MIATA.")
                }
                if route.id == nil {
                    resourceSections(resource)
                    actionButtons(resource.availableActions(for:nil),item:nil)
                }
            } else if [.recipes,.automations].contains(page), let resource, route.id == nil {
                let items=resource.sections.flatMap(\.items)
                sectionTitle(page == .recipes ? "Saved recipes" : "Enabled")
                if items.isEmpty {
                    Text(page == .recipes ? "No saved recipes" : "No automations reported")
                        .font(.system(size:15)).foregroundStyle(Palette.muted)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(15)
                        .hotwireDataSurface(radius:18)
                } else { resourceSections(resource) }
                if page == .automations { sectionTitle("Trigger setup") }
                if let detail=selectedResourceDetail, let id=selectedResourceID {
                    let item=items.first { $0.id == id }
                    AccentPanel {
                        Text(item?.title ?? detail.title ?? page.title).font(.system(size:23,weight:.bold))
                        if let subtitle=item?.subtitle { footnote(subtitle) }
                        if let goal=detail.goal { Text(goal).font(.system(size:16,weight:.semibold)) }
                        ForEach(detail.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                    }
                    actionButtons(detail.availableActions(for:id),item:id)
                } else if page == .recipes {
                    AccentPanel {
                        Text("Recipe details").font(.system(size:23,weight:.bold))
                        footnote("Select a saved recipe to review its goal and limits.")
                    }
                } else {
                    AccentPanel {
                        Text("When an event arrives").font(.system(size:23,weight:.bold))
                        footnote("Review the recipe, limits and approval before activation.")
                    }
                }
                actionButtons(resource.availableActions(for:nil),item:nil)
            } else if page == .permissions, let resource {
                AccentPanel {
                    Text("Agent access").font(.system(size:23,weight:.bold))
                    footnote("Tool scope · per agent and workspace")
                    ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                }
                if resource.sections.flatMap(\.items).isEmpty { footnote("No access rules reported.") }
                else { resourceSections(resource) }
                if !resource.sections.contains(where:{ $0.id.lowercased().contains("audit") }) {
                    sectionTitle("Audit log")
                    footnote("Audit events have not been reported by MIATA.")
                }
                actionButtons(resource.availableActions(for:route.id),item:route.id)
            } else if page == .context, let resource, let id=route.id, connection.supports("context") {
                ContextPolicyEditor(resource:resource,workspace:id,connection:connection) { action,fields in
                    guard connection.permits(action.scope) else { return }
                    selectedItem=id; actionFields=fields; selected=action
                }
            } else if page == .context && (route.id == nil || !connection.supports("context")), let resource {
                AccentPanel {
                    Text(route.id == nil ? "Project context" : resource.title ?? "Project context").font(.system(size:23,weight:.bold))
                    if let id=route.id {
                        Text(id).font(.system(size:17,weight:.semibold))
                        if let subtitle=resource.subtitle { footnote(subtitle) }
                        ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                    } else {
                        footnote("Select a registered workspace for New run.")
                    }
                    MetricLine(label:"Personal memory",value:"Not reported")
                    MetricLine(label:"Project memory",value:"Not reported")
                    MetricLine(label:"Agent checkpoints",value:"Not reported")
                }
                if route.id == nil {
                    sectionTitle("Available workspaces")
                    resourceSections(resource)
                } else if let id=route.id {
                    primary("Apply context") {
                        workspaceID=id
                        dismiss()
                    }
                }
                sectionTitle("Available context")
                VStack(spacing:0) {
                    ForEach(["Project decisions","Last checkpoint","Other projects","Credentials"],id:\.self) { name in
                        Button { actionError="Project policy editing requires MIATA context support." } label: {
                            ControlRow(title:name,subtitle:"Policy not reported",icon:"folder")
                        }.buttonStyle(.plain)
                    }
                }.hotwireDataSurface(radius:18)
                if connection.supports("storage") {
                    secondary("Browse storage") { open(PageRoute(.storage)) }
                }
                footnote(connection.supports("context") ? "Select a workspace to edit its policy." : "Project policy editing requires MIATA context support.")
            } else if page == .models && resource == nil && !connection.inferenceModels.isEmpty {
                inferenceDiagnosticsPanel
                AccentPanel {
                    Text("Spend not reported").font(.system(size:23,weight:.bold))
                    footnote("Quota and paid fallback require MIATA usage reporting.")
                }
                sectionTitle("Available routes")
                VStack(spacing:0) {
                    ForEach(connection.inferenceModels,id:\.self) { model in
                        ControlRow(title:model,subtitle:"Inference catalog - read only",icon:"cpu")
                    }
                }.hotwireDataSurface(radius:18)
            } else if let resource {
                if page == .history {
                    historyContent(resource)
                } else {
                    if page == .models { inferenceDiagnosticsPanel }
                    if ![.recipes,.automations].contains(page) { resourcePanel(resource) }
                    resourceSections(resource)
                    if let detail=selectedResourceDetail, let id=selectedResourceID {
                        sectionTitle(page == .changes ? "Diff" : "Selected item")
                        resourcePanel(detail)
                        if let text=detail.text {
                            if page == .changes { DiffExcerpt(text:text) }
                            else { textBlock(text) }
                        }
                        actionButtons(detail.availableActions(for:id),item:id)
                    }
                    if [.recipes,.automations].contains(page) { resourcePanel(resource) }
                    if let text = resource.text, page != .approval {
                        if page == .changes { DiffExcerpt(text:text) }
                        else { textBlock(text) }
                    }
                    actionButtons(resource.availableActions(for:route.id),item:route.id)
                }
                if page == .mesh {
                    sectionTitle("Capabilities")
                    navigationRows(garageGroups[0].rows)
                    secondary("Add connection") { open(PageRoute(.addConnection)) }
                }
                if page == .runDetail, let id = route.id {
                    if resource.status == "pending_approval" {
                        primary("Review approval") { open(PageRoute(.approval,id:id)) }
                    }
                    if !(runHistory?.events ?? []).isEmpty {
                        sectionTitle("Execution log")
                        textBlock((runHistory?.events ?? []).map(\.message).joined(separator:"\n"))
                    }
                    if connection.permits("runs:read") {
                        Button("Reconnect stream") { startStream(id) }.foregroundStyle(Palette.orange)
                    }
                    if let error { footnote(error) }
                }
            } else {
                if loading { ProgressView().frame(maxWidth:.infinity).padding(20) }
                else {
                    AccentPanel {
                        Text("Capability unavailable").font(.system(size:23,weight:.bold))
                        Text(error ?? "MIATA has not advertised this capability.")
                            .font(.system(size:14)).foregroundStyle(Palette.muted)
                        primary("Retry") { Task { await connection.refresh(); await load() } }
                    }
                    if !connection.paired { secondary("Pair with MIATA") { open(PageRoute(.connection)) } }
                }
            }
            if page == .mesh && resource == nil {
                sectionTitle("Capabilities")
                ForEach(garageGroups[0].rows) { row in
                    Button { open(PageRoute(row.page)) } label: {
                        ControlRow(title:row.title,subtitle:row.subtitle,icon:row.icon)
                            .hotwireDataSurface(radius:18)
                    }.buttonStyle(.plain)
                }
                secondary("Add connection") { open(PageRoute(.addConnection)) }
            }
            if page == .changes { secondary("Project context") { open(PageRoute(.context)) } }
        }
    }

    private func workspaceContent(_ resource:HotwireResource) -> some View {
        VStack(alignment:.leading,spacing:11) {
            let workspace=selectedWorkspace?.id ?? route.id
            if segment == "Changes" {
                AccentPanel {
                    Text("Review summary").font(.system(size:24,weight:.bold))
                    if let paths=workspaceReport?.paths { footnote("\(paths.count) reported changes") }
                    else { footnote("Inspect the workspace to report changes.") }
                    if let revision=workspaceReport?.revision { MetricLine(label:"Revision",value:String(revision.prefix(12))) }
                }
                sectionTitle("Review changes")
                VStack(spacing:0) {
                    ForEach(workspaceReport?.paths ?? [],id:\.self) { path in
                        ControlRow(title:path,subtitle:"Tracked change",icon:"folder")
                    }
                }.hotwireDataSurface(radius:18)
                if let diff=workspaceReport?.diff { DiffExcerpt(text:diff) }
                if let revision=workspaceReport?.revision, let workspace, connection.permits("work-changes:write") {
                    HStack(spacing:10) {
                        primary("Approve review") { reviewWorkspace(workspace,revision:revision,decision:"approve") }
                        secondary("Request edits") { reviewWorkspace(workspace,revision:revision,decision:"request-edits") }
                    }
                    footnote("Records the review without applying or reverting files.")
                }
            } else {
                sectionTitle(segment)
                if segment == "Files" {
                    if !workspacePath.isEmpty {
                        secondary("Parent folder") {
                            let parent=workspacePath.split(separator:"/").dropLast().joined(separator:"/")
                            Task { await inspectWorkspace(view:"files",path:parent) }
                        }
                    }
                    VStack(spacing:0) {
                        ForEach(workspaceReport?.entries ?? [],id:\.path) { entry in
                            Button { Task { await inspectWorkspace(view:"files",path:entry.path) } } label: {
                                ControlRow(title:entry.path,subtitle:entry.directory ? "Folder" : "File preview",icon:"folder")
                            }.buttonStyle(.plain)
                        }
                    }.hotwireDataSurface(radius:18)
                    if let text=workspaceReport?.text { textBlock(text) }
                } else {
                    if let text=resource.text ?? resource.sections.flatMap(\.items).compactMap(\.text).first { textBlock(text) }
                }
            }
            if segment != "Terminal", workspace != nil {
                secondary(workspaceBusy ? "Inspecting…" : "Refresh " + segment.lowercased()) {
                    Task { await inspectWorkspace(view:segment.lowercased(),path:workspacePath) }
                }.disabled(workspaceBusy)
            }
            if workspaceReport?.truncated == true { footnote("The reported result was truncated.") }
            if let error { footnote(error) }
            secondary("Project context") { open(PageRoute(.context)) }
        }
    }

    private func reviewWorkspace(_ workspace:String,revision:String,decision:String) {
        guard connection.permits("work-changes:write"), connection.permits("work-changes:read") else { return }
        selectedItem=workspace
        actionFields=["revision":revision,"decision":decision]
        selected=HotwireAction(id:"workspace-review",title:decision == "approve" ? "Approve review" : "Request edits",
            scope:"work-changes:write",confirmation:"Record this decision for the reviewed revision?",fields:nil)
    }

    private func inspectWorkspace(view:String,path:String) async {
        guard !workspaceBusy, let workspace=selectedWorkspace?.id ?? route.id else { return }
        let scope=view == "files" ? "work-files:read" : "work-changes:read"
        guard connection.permits(scope) else { return }
        workspaceBusy=true; error=nil
        defer { workspaceBusy=false }
        do {
            let action=HotwireAction(id:"workspace-inspect",title:"Inspect",scope:scope,confirmation:"",fields:nil)
            let fields=view == "files" ? ["view":view,"path":path] : ["view":view]
            let data=try await connection.perform(action,item:workspace,fields:fields)
            let job=try JSONDecoder().decode(WorkspaceInspectionJob.self,from:data)
            guard UUID(uuidString:job.jobId) != nil else { throw HotwireAPIError.invalidIdentifier }
            for _ in 0..<30 {
                try await Task.sleep(nanoseconds:1_000_000_000)
                let data=try await connection.request("v1/hotwire/workspace/jobs/" + job.jobId)
                let status=try JSONDecoder().decode(WorkspaceInspectionStatus.self,from:data)
                guard status.id.caseInsensitiveCompare(job.jobId) == .orderedSame,
                      status.workspace == workspace, status.view == view else { throw URLError(.badServerResponse) }
                if ["failed","cancelled","canceled"].contains(status.status) { throw HotwireAPIError.unavailable }
                if status.status == "succeeded", let report=status.result {
                    guard segment.lowercased() == view, (selectedWorkspace?.id ?? route.id) == workspace else { return }
                    workspaceReport=report; workspacePath=path
                    return
                }
            }
            error="Inspection was submitted. Refresh to check the result."
        } catch { if !Task.isCancelled { self.error=error.localizedDescription } }
    }

    @ViewBuilder private func approvalContent(_ resource: HotwireResource) -> some View {
        if let id=route.id {
            let request=resource.sections.flatMap(\.items).first { $0.id == id }
            let actions=resource.availableActions(for:id)
            AccentPanel {
                Text("Needs attention").font(.system(size:12,weight:.semibold))
                    .foregroundStyle(Color(hex:0xFFD078))
                    .padding(.horizontal,9).frame(height:27)
                    .background(Color(hex:0x282526),in:Capsule())
                Text(resource.summary ?? "Run approval").font(.system(size:24,weight:.bold))
                if let request {
                    Text(request.title).font(.system(size:18,weight:.semibold)).textSelection(.enabled)
                    if !request.subtitle.isEmpty { footnote(request.subtitle) }
                }
                if let command=resource.text, !command.isEmpty {
                    Text(command).font(.system(size:19,weight:.semibold,design:.monospaced)).textSelection(.enabled)
                }
                ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
            }
            sectionTitle("Authorization")
            VStack(spacing:0) {
                Button { open(PageRoute(.permissions)) } label: {
                    ControlRow(title:"Review access",subtitle:"Inspect requested permissions",icon:"folder")
                }.buttonStyle(.plain)
            }.hotwireDataSurface(radius:18)
            if !actions.isEmpty { actionButtons(actions,item:id) }
            footnote("Expanded scope requires a new decision.")
        } else {
            if resource.sections.flatMap(\.items).isEmpty {
                AccentPanel {
                    Text("No pending approvals").font(.system(size:23,weight:.bold))
                    footnote("Requests appear here when a run needs your decision.")
                }
            } else { resourceSections(resource) }
        }
    }

    private func runDetailContent(_ resource:HotwireResource,id:String) -> some View {
        VStack(alignment:.leading,spacing:11) {
            AccentPanel {
                HStack {
                    Text(CloudLifecyclePresentation.headline(status:resource.status,values:resource.values))
                        .font(.system(size:24,weight:.bold))
                    Spacer()
                    if let progress=resource.progress { footnote("\(progress.completed) / \(progress.total)") }
                }
                if let progress=resource.progress, progress.total > 0 {
                    ProgressView(value:Double(min(max(progress.completed,0),progress.total)),total:Double(progress.total))
                        .tint(Palette.orange)
                }
                ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                if let boundaries=resource.boundaries {
                    ForEach(["context","cost","minutes","workers"].filter { boundaries[$0] != nil },id:\.self) { key in
                        MetricLine(label:key.capitalized,value:boundaries[key] ?? "")
                    }
                }
            }
            if CloudLifecyclePresentation.metric(resource.values,"Lifecycle action")=="Stop Codespace" {
                AccentPanel {
                    Label("Lifecycle verification",systemImage:"checkmark.shield").font(.headline)
                    footnote("A completed worker does not prove that the Codespace shut down. A newer matching inventory observation is required.")
                    if let source=CloudLifecyclePresentation.source(resource.values),connection.supports("node-paths") {
                        secondary("Inspect cloud inventory") {open(PageRoute(.nodePaths,id:source))}
                    }
                    secondary("Refresh run observation") {Task {await load()}}
                }
            }
            RunAssignmentPanel(resource:resource,runID:id)
            resourceSections(resource,excluding:id)
            if resource.status == "pending_approval" {
                primary("Review approval") { open(PageRoute(.approval,id:id)) }
            }
            actionButtons(resource.availableActions(for:id),item:id)
            if connection.permits("runs:read") {
                RunTimelinePanel(history:runHistory,state:streamState,issue:streamIssue,
                    reconnect:{ startStream(id) })
            }
            if let error { footnote(error) }
        }
    }

    @ViewBuilder private func resourcePanel(_ resource: HotwireResource) -> some View {
        if resource.summary != nil || resource.values?.isEmpty == false || resource.quotas?.isEmpty == false ||
            resource.previewBase64 != nil || resource.status != nil || resource.progress != nil || page == .approval {
            AccentPanel {
                if let summary=resource.summary ?? ([.approval,.history,.runDetail].contains(page) ? resource.title : nil) {
                    HStack {
                        Text(summary).font(.system(size:23,weight:.bold))
                        Spacer()
                        if let status=resource.status {
                            Text(status).font(.system(size:12,weight:.semibold)).foregroundStyle(Palette.orange)
                                .padding(.horizontal,9).frame(height:27).background(Palette.raised,in:Capsule())
                        }
                    }
                }
                if let progress=resource.progress, progress.total > 0 {
                    ProgressView(value:Double(min(max(progress.completed,0),progress.total)),total:Double(progress.total))
                        .tint(Palette.orange)
                }
                if page == .approval, let command=resource.text {
                    Text(command).font(.system(size:19,weight:.semibold,design:.monospaced)).textSelection(.enabled)
                }
                ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                ForEach(resource.quotas ?? []) { quota in
                    HStack {
                        Text(quota.label).font(.system(size:14))
                        Spacer()
                        Text(quota.detail).font(.system(size:13)).foregroundStyle(Palette.muted)
                    }
                    if let remaining=quota.remaining, remaining.isFinite {
                        ProgressView(value:min(max(remaining,0),100),total:100).tint(Palette.green)
                    }
                }
                if page == .remoteDevice, let encoded=resource.previewBase64,
                   encoded.utf8.count < 6_000_000, let bytes=Data(base64Encoded:encoded),
                   let image=UIImage(data:bytes) {
                    Image(uiImage:image).resizable().scaledToFit()
                        .frame(maxWidth:.infinity).frame(maxHeight:320)
                }
            }
        }
    }

    private func resourceSections(_ resource: HotwireResource, excluding:String? = nil) -> some View {
        ForEach(resource.sections) { section in
            let items=section.items.filter { $0.id != excluding }
            if !items.isEmpty {
            sectionTitle(section.title)
            VStack(spacing:0) {
                ForEach(items) { item in
                    if item.id.hasPrefix("cloud.") {
                        cloudRows([item])
                    } else {
                    Button {
                        if page == .runDetail, let run=route.id, section.id == "artifacts" || section.title.lowercased().contains("artifact") {
                            Task {
                                do { artifactFile=ArtifactFile(url:try await connection.artifact(run:run,name:item.title.contains(".") ? item.title : item.id)) }
                                catch { actionError=error.localizedDescription }
                            }
                        } else if page == .history || (route.id == nil && [.changes,.recipes,.automations,.installReview].contains(page)) {
                            Task { await selectResource(item.id) }
                        } else { openItem(item) }
                    } label: {
                        ControlRow(title:(item.depth ?? 0) > 0 ? "↳ " + item.title : item.title,
                                   subtitle:item.subtitle,icon:page == .models ? "cpu" : item.symbol ?? "folder",status:item.status)
                    }.buttonStyle(.plain)
                    }
                }
            }.hotwireDataSurface(radius:18)
            }
        }
    }

    private func cloudRows(_ items:[HotwireItem]) -> some View {
        VStack(alignment:.leading,spacing:10) {
            ForEach(CloudInventoryPolicy.sources(items)) { item in
                CloudInventoryCard(item:item,receivedAt:resourceReceivedAt,
                    canInspect:connection.supports("node-paths"),canRefresh:connection.permits("mesh:read"),
                    checking:cloudChecking==item.id,
                    inspect:{ open(PageRoute(.nodePaths,id:item.id)) },
                    refresh:{ action in choose(action,item:item.id) })
            }
            if let cloudNotice { footnote(cloudNotice) }
            footnote("Inventory checks only. Cloud execution is not enabled by MIATA's current API.")
        }
    }

    private func historyContent(_ resource: HotwireResource) -> some View {
        VStack(alignment:.leading,spacing:11) {
            resourceSections(resource)
            if let detail=selectedResourceDetail, let id=selectedResourceID {
                sectionTitle("Selected result")
                let item=resource.sections.flatMap(\.items).first { $0.id == id }
                AccentPanel {
                    Text(item?.title ?? detail.title ?? "Run").font(.system(size:23,weight:.bold)).lineLimit(3)
                    if let subtitle=item?.subtitle { footnote(subtitle) }
                    if let status=detail.status { MetricLine(label:"Status",value:status) }
                    ForEach(detail.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
                }
                actionButtons(detail.availableActions(for:id),item:id)
                secondary("View logs") { open(PageRoute(.runDetail,id:id)) }
            }
        }
    }

    private func selectResource(_ id: String) async {
        do {
            let detail=try await connection.resource(page == .history ? "runs" : page.resource,id:id)
            selectedResourceID=id; selectedResourceDetail=detail
        } catch { actionError=error.localizedDescription }
    }

    private var pairingContent: some View {
        VStack(alignment:.leading,spacing:11) {
            AccentPanel {
                Text(connection.status).font(.system(size:20,weight:.semibold))
                footnote("Private endpoint - 100.93.189.86:20128")
                if let capabilities=connection.capabilities {
                    MetricLine(label:"Contract version",value:String(capabilities.version))
                    MetricLine(label:"Resources",value:String(capabilities.resources.count))
                    MetricLine(label:"Scopes",value:String(capabilities.scopes.count))
                }
                if let error=connection.controlError { footnote(error) }
            }
            if let capabilities=connection.capabilities {
                DisclosureGroup("Permissions ("+String(capabilities.scopes.count)+")") {
                    textBlock(capabilities.scopes.sorted().joined(separator:"\n"))
                }.padding(14).hotwireDataSurface()
            }
            if connection.paired {
                Text("Connected to MIATA").font(.headline).foregroundStyle(Palette.green)
                primary("Refresh connection") {Task {await connection.refresh()}}
            }
            DisclosureGroup("Pairing & recovery") {
            VStack(alignment:.leading,spacing:11) {
            sectionTitle("Trusted USB enrollment")
            TextBlockEnrollment()
            primary("Check enrollment") { Task { await connection.refresh() } }
            sectionTitle("Existing control credential")
            SecureField("MIATA control credential",text:$credential)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(15).background(Palette.surface,in:RoundedRectangle(cornerRadius:14))
            primary("Verify and save") {
                pairingBusy=true
                Task {
                    defer { pairingBusy=false }
                    do {
                        try await connection.verifyControlKey(credential)
                        credential=""
                        await connection.refresh()
                    } catch { actionError=error.localizedDescription }
                }
            }.disabled(credential.isEmpty || pairingBusy)
            }.padding(.top,8)
            }.padding(14).hotwireDataSurface()
        }
    }

    private var offlineContent: some View {
        VStack(alignment:.leading,spacing:11) {
            AccentPanel {
                Text("Offline").font(.caption.weight(.semibold)).foregroundStyle(.red)
                Text("You're disconnected.").font(.system(size:27,weight:.bold))
                footnote("Pending jobs are not confirmed running.")
                primary("Reconnect") { Task { await connection.refresh() } }
            }
            sectionTitle("Recovery")
            secondary("Pair again") { open(PageRoute(.connection)) }
        }
    }

    private func openItem(_ item: HotwireItem) {
        if let destination = item.destination, let target = ControlPage(rawValue:destination) {
            open(PageRoute(target,id:item.id))
        } else if page == .workspaces {
            open(PageRoute(.changes,id:item.id))
        } else if page == .models {
            informationItem=item
            informationValues=[]; informationError=nil
            Task {
                do {
                    let detail=try await connection.resource("models",id:item.id.replacingOccurrences(of:"/",with:"_"))
                    if informationItem?.id == item.id { informationValues=detail.values ?? [] }
                } catch {
                    if informationItem?.id == item.id { informationError=error.localizedDescription }
                }
            }
        } else if page == .approval {
            open(PageRoute(.approval,id:item.id))
        } else if page == .history || page == .mesh {
            open(PageRoute(page == .history ? .runDetail : page == .mesh ? .nodePaths : .context,id:item.id))
        } else if route.id == nil && [.changes,.recipes,.automations,.hunter,.models,.permissions,.context,.workspaces].contains(page) {
            open(PageRoute(page,id:item.id))
        } else if let action = item.actions?.first {
            choose(action,item:item.id)
        } else {
            actionError = item.text ?? item.subtitle
        }
    }

    private func actionButtons(_ actions: [HotwireAction], item: String?) -> some View {
        Group {
            if [.approval,.changes,.installReview,.hunter,.remoteDevice].contains(page), actions.count == 2 {
                HStack(spacing:10) {
                    primary(actions[0].title) { choose(actions[0],item:item) }
                        .disabled(!connection.permits(actions[0].scope))
                    secondary(actions[1].title) { choose(actions[1],item:item) }
                        .disabled(!connection.permits(actions[1].scope))
                }
            } else {
                VStack(spacing:10) {
            ForEach(Array(actions.enumerated()),id:\.element.id) { index, action in
                if index == 0 {
                    primary(action.title) { choose(action,item:item) }.disabled(!connection.permits(action.scope))
                } else {
                    secondary(action.title) { choose(action,item:item) }.disabled(!connection.permits(action.scope))
                }
            }
                }
            }
        }
    }

    private func navigationRows(_ rows:[LinkRow]) -> some View {
        VStack(spacing:0) {
            ForEach(rows) { row in
                Button { open(PageRoute(row.page)) } label: {
                    ControlRow(title:row.title,subtitle:row.subtitle,icon:row.icon)
                }.buttonStyle(.plain)
            }
        }.hotwireDataSurface(radius:18)
    }

    private func submitReview(_ review:ActionReview) async {
        guard actionReview?.id==review.id,
              review.canSubmit(signature:connection.capabilitySignature,permitted:connection.permits(review.action.scope),alreadySubmitted:submittingAction) else { return }
        submittingAction=true
        defer { submittingAction=false }
        do {
            let action=review.action
            let data=try await connection.perform(action,item:review.item,fields:review.fields)
            actionReview=nil
            if ["recipe-use","automation-run"].contains(action.id) {
                let plan=try JSONDecoder().decode(HotwirePlan.self,from:data)
                guard plan.goal?.isEmpty==false,plan.boundaries != nil else { throw HotwireAPIError.unavailable }
                open(PageRoute(.newRun,plan:plan))
            } else if action.id=="hunter-refresh" { await pollHunter() }
            else if action.id=="cloud-refresh",let id=review.item {
                let result=try JSONDecoder().decode([String:String].self,from:data)
                guard let job=result["jobId"],!job.isEmpty else { throw HotwireAPIError.unavailable }
                await pollCloud(target:id,job:job)
            }
            else if page == .approval { dismiss() }
            else { await load() }
        } catch {
            actionReview=nil
            actionError="Action outcome not confirmed. Refresh MIATA state before retrying."
        }
    }

    private func choose(_ action: HotwireAction, item: String?) {
        guard !submittingAction,actionReview==nil,queuedReview==nil else { return }
        guard connection.permits(action.scope) else { actionError=HotwireAPIError.scope.localizedDescription; return }
        selectedItem=item
        actionFields=[:]
        let editable=actionWithFields(action,item:item)
        if editable.fields?.isEmpty == false { editingAction=editable }
        else { selected=editable }
    }

    private func pollHunter() async {
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        let previous=resource.flatMap { try? encoder.encode($0) }
        loading=true
        defer { loading=false }
        do {
            for _ in 0..<15 {
                try await Task.sleep(nanoseconds:2_000_000_000)
                let updated=try await connection.resource("hunter",id:route.id)
                resource=updated
                if let data=try? encoder.encode(updated), data != previous { return }
            }
            actionError="Refresh was submitted. Pull to refresh to check the latest findings."
        } catch {
            if !Task.isCancelled { actionError=error.localizedDescription }
        }
    }

    private func pollCloud(target:String,job:String) async {
        cloudChecking=target
        cloudNotice="Inventory request accepted. Job "+job
        defer { cloudChecking=nil }
        let signature=connection.capabilitySignature
        let epoch=loadEpoch
        do {
            for _ in 0..<15 {
                try await Task.sleep(nanoseconds:2_000_000_000)
                guard !Task.isCancelled,signature==connection.capabilitySignature,epoch==loadEpoch else { return }
                let report=try await connection.cloudJob(source:target,job:job)
                guard !Task.isCancelled,signature==connection.capabilitySignature,epoch==loadEpoch else { return }
                cloudNotice=report.summary
                if report.terminal {
                    if let updated=try? await connection.resource(page.resource,id:route.id),
                       !Task.isCancelled,signature==connection.capabilitySignature,epoch==loadEpoch {
                        resource=updated;resourceReceivedAt=Date()
                    }
                    return
                }
            }
            cloudNotice="Inventory job not finished within this observation window. Refresh to inspect its latest state."
        } catch {
            if !Task.isCancelled,signature==connection.capabilitySignature,epoch==loadEpoch {
                cloudNotice="Request accepted; exact job status unavailable. Refresh inventory to inspect the latest reported state."
            }
        }
    }

    private func actionWithFields(_ action:HotwireAction,item:String?) -> HotwireAction {
        if action.fields?.isEmpty == false { return action }
        let detail=selectedResourceDetail ?? resource
        let values=Dictionary((detail?.values ?? []).map { ($0.label.lowercased(),$0.value) },uniquingKeysWith:{ first,_ in first })
        let boundaries=detail?.boundaries ?? [:]
        func field(_ id:String,_ label:String,_ value:String? = nil,_ choices:[String]? = nil) -> HotwireField {
            HotwireField(id:id,label:label,value:value,required:true,choices:choices)
        }
        var fields:[HotwireField]=[]
        switch action.id {
        case "recipe-save":
            fields=[field("name","Name",values["name"]),field("goal","Goal",detail?.goal ?? values["goal"]),
                    field("cost","Paid cap",boundaries["cost"] ?? "0"),field("minutes","Minutes",boundaries["minutes"] ?? "3"),
                    field("workers","Workers",boundaries["workers"] ?? "1"),field("approval","Approval",boundaries["approval"] ?? "ask",["ask"]),
                    field("context","Workspace",boundaries["context"] ?? values["context"])]
            if item != nil { fields.append(field("revision","Revision",values["revision"])) }
        case "automation-save":
            fields=[field("name","Name",values["name"]),field("recipeId","Recipe ID",values["recipe id"]),
                    field("minutes","Interval in minutes",values["minutes"] ?? "60"),
                    field("enabled","Enabled",values["enabled"] ?? "false",["true","false"])]
            if item != nil { fields.append(field("revision","Revision",values["revision"])) }
        case "permission-set":
            fields=[field("decision","Decision",values["decision"] ?? "ask",["ask","deny"]),
                    field("revision","Revision",values["revision"])]
        case "recipe-delete","automation-enable","automation-disable":
            fields=[field("revision","Revision",values["revision"])]
        default: break
        }
        return HotwireAction(id:action.id,title:action.title,scope:action.scope,confirmation:action.confirmation,fields:fields)
    }

    private var inferenceDiagnosticsPanel: some View {
        AccentPanel {
            Text("Gateway runtime").font(.system(size:23,weight:.bold))
            if let report=connection.inferenceDiagnostics {
                Text(report.storageLabel).font(.subheadline)
                footnote("Active inference: "+String(report.activeInference)+" / "+String(report.inferenceLimit))
                footnote("Usage history retention: "+String(report.retention))
            } else {
                footnote(connection.diagnosticsError ?? "Diagnostics not refreshed.")
            }
            footnote("Runtime capacity is not provider quota or billing information.")
        }
    }

    private func load() async {
        guard page != .garage, page != .addConnection, page != .connection, page != .offline else { return }
        #if DEBUG
        if page == .runDetail && route.id == nil && !resolvedDebugRun && connection.supports("runs") {
            resolvedDebugRun=true
            if let list=try? await connection.resource("runs"), let first=list.sections.flatMap(\.items).first {
                open(PageRoute(.runDetail,id:first.id))
                return
            }
        }
        #endif
        if page == .changes && connection.supports("workspaces"),
           let list=try? await connection.resource("workspaces") {
            workspaces=list.sections.flatMap(\.items)
            var preferred=selectedWorkspace?.id ?? route.id ?? workspaceID
            #if DEBUG
            let args=ProcessInfo.processInfo.arguments
            if let index=args.firstIndex(of:"--hotwire-workspace"), args.indices.contains(index + 1) { preferred=args[index + 1] }
            #endif
            selectedWorkspace=workspaces.first { $0.id == preferred }
            if route.id != nil && selectedWorkspace == nil { resource=nil; error="This project is no longer available. Return to Work and choose a project."; return }
            if selectedWorkspace == nil { selectedWorkspace=workspaces.first }
        }
        let name = page == .context && (route.id == nil || !connection.supports("context")) && connection.supports("workspaces")
            ? "workspaces" : (page == .changes && segment != "Changes" ? "work-" + segment.lowercased() : page.resource)
        guard connection.supports(name) else { resource=nil; return }
        let epoch=UUID(); loadEpoch=epoch
        let signature=connection.capabilitySignature
        loading=true; resource=nil; selectedResourceDetail=nil
        defer { if loadEpoch == epoch { loading=false } }
        do {
            let result = try await connection.resource(name,id:page == .changes ? (selectedWorkspace?.id ?? route.id) : route.id)
            guard !Task.isCancelled, loadEpoch == epoch, connection.capabilitySignature == signature else { return }
            resource=result
            resourceReceivedAt=Date()
            if page == .changes, let current=resource {
                workspaceReport=WorkspaceInspection.payload(current).flatMap(WorkspaceInspection.decode)
                if segment != "Terminal" {
                    await inspectWorkspace(view:segment.lowercased(),path:workspacePath)
                }
            }
            error=nil
            if [.history,.recipes,.automations,.hunter].contains(page), route.id == nil,
               selectedResourceID == nil, let first=resource?.sections.first?.items.first {
                await selectResource(first.id)
            }
            if page == .runDetail, let id = route.id, connection.permits("runs:read") {
                startStream(id)
            }
        } catch { if loadEpoch == epoch && !Task.isCancelled { self.error=error.localizedDescription; resource=nil } }
    }

    private func stopStream(clear:Bool) {
        streamEpoch=UUID()
        streamTask?.cancel();streamTask=nil
        streamState = .paused
        if clear { runHistory=nil;streamIssue=nil }
    }

    private func startStream(_ id:String) {
        stopStream(clear:runHistory?.runID != id)
        if runHistory==nil { runHistory=RunEventHistory(runID:id) }
        let epoch=UUID();streamEpoch=epoch
        streamState = .connecting;streamIssue=nil
        streamTask=Task {
            var delay:UInt64=1
            while !Task.isCancelled && streamEpoch==epoch && connection.permits("runs:read") {
                do {
                    try await connection.events(run:id,after:runHistory?.lastEvent,connected:{
                        if streamEpoch==epoch { streamState = .receiving;streamIssue=nil }
                    }) { event in
                        guard streamEpoch==epoch,!Task.isCancelled else { throw CancellationError() }
                        try runHistory?.append(event)
                        delay=1
                    }
                    guard streamEpoch==epoch,!Task.isCancelled else { return }
                    if RunEventHistory.isTerminal(runHistory?.events.last?.status) || RunEventHistory.isTerminal(resource?.status) {
                        if let latest=try? await connection.resource("runs",id:id),streamEpoch==epoch,!Task.isCancelled {
                            resource=latest;resourceReceivedAt=Date()
                        }
                        guard streamEpoch==epoch,!Task.isCancelled else { return }
                        streamState = .ended;streamIssue=nil
                        return
                    }
                    streamIssue="Stream ended before a terminal state was confirmed."
                } catch {
                    guard streamEpoch==epoch,!Task.isCancelled else { return }
                    if error is RunEventHistory.Failure {
                        streamIssue="Event sequence could not be verified. Reconnect to retry from the last confirmed event."
                        streamState = .paused
                        return
                    }
                    streamIssue="Event stream interrupted. Retrying from last confirmed event."
                }
                streamState = .reconnecting
                try? await Task.sleep(nanoseconds:delay*1_000_000_000)
                delay=min(delay*2,30)
            }
            if streamEpoch==epoch { streamState = .paused }
        }
    }
}

struct ControlRow: View {
    let title: String
    let subtitle: String
    let icon: String
    var status: String? = nil
    var body: some View {
        HStack(spacing:10) {
            hotwireIcon(iconAsset(icon))
                .resizable().scaledToFit().frame(width:20,height:20)
                .frame(width:34,height:34).background(Color(hex:0x282526),in:RoundedRectangle(cornerRadius:10))
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.system(size:16,weight:.semibold)).foregroundStyle(Palette.text)
                Text(subtitle).font(.system(size:12)).foregroundStyle(Palette.muted)
            }.frame(maxWidth:.infinity,alignment:.leading)
            if let status { Text(status).font(.system(size:12)).foregroundStyle(Palette.muted) }
            hotwireIcon("f042f56eec19e9eb").resizable().scaledToFit().frame(width:13,height:13)
        }.padding(.horizontal,12).frame(minHeight:58)
            .overlay(alignment:.bottom) { Rectangle().fill(Color(hex:0x393536)).frame(height:0.5).padding(.leading,56) }
            .contentShape(Rectangle())
    }
}

private struct ContextPolicyEditor: View {
    let resource:HotwireResource
    let workspace:String
    @Bindable var connection:HotwireConnection
    let save:(HotwireAction,[String:String]) -> Void
    @State private var policy=""
    private var revision:String? { resource.values?.first { $0.label.lowercased() == "revision" }?.value }
    private var action:HotwireAction? { resource.availableActions(for:workspace).first { $0.id == "context-set" } }

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            AccentPanel {
                Text("Project context").font(.system(size:24,weight:.bold))
                footnote(workspace)
                ForEach(resource.values ?? []) { value in MetricLine(label:value.label,value:value.value) }
            }
            sectionTitle("Available context")
            Picker("Context policy",selection:$policy) {
                Text("Workspace").tag("workspace")
                Text("None").tag("none")
            }.pickerStyle(.segmented)
                .disabled(action == nil || action.map { !connection.permits($0.scope) } == true)
            if let action, let revision, ["workspace","none"].contains(policy) {
                primary(action.title) {
                    save(action,["revision":revision,"policy":policy])
                }
                .disabled(!connection.permits(action.scope))
            }
            footnote("Credential sources remain excluded.")
        }.onAppear {
            policy=resource.values?.first { $0.label.lowercased() == "policy" }?.value ?? ""
        }
    }
}

struct DiffExcerpt: View {
    let text: String
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            ForEach(Array(text.components(separatedBy:"\n").enumerated()),id:\.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                    .font(.system(size:14,design:.monospaced))
                    .foregroundStyle(line.hasPrefix("+") ? Palette.green : line.hasPrefix("-") ? Color(hex:0xFF746D) : Palette.muted)
                    .textSelection(.enabled)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(15)
            .hotwireDataSurface(radius:18)
    }
}

struct AccentPanel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment:.leading,spacing:8) { content }
            .frame(maxWidth:.infinity,alignment:.leading).padding(15)
            .background(LinearGradient(stops:[.init(color:Palette.cardTop,location:0),.init(color:Palette.cardMid,location:0.55),.init(color:Palette.surface,location:1)],startPoint:.top,endPoint:.bottom),in:RoundedRectangle(cornerRadius:22))
            .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(LinearGradient(colors:[Palette.orange.opacity(0.35),.white.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
    }
}

func iconAsset(_ icon: String) -> String {
    switch icon {
    case "shell": "fe2467b484a7b3f0"
    case "write": "c5c7f2ea64d4a727"
    case "network-orange": "e493abfc1bd4bd17"
    case "deny": "de0b359e3efca0f5"
    case "activity": "511bf47a825df0d5"
    case "bot-orange": "005180d22ee7838d"
    case "cpu-green": "f96fa121c807103f"
    case "plug-purple": "d774f551a49e35cd"
    case "folder-purple": "258e0b428f56096e"
    case "cpu": "f43b2efa66565530"
    case "powerplug", "plug": "d774f551a49e35cd"
    case "folder": "29d6225a6e6e553f"
    case "bolt", "zap": "cb61e5b0be1d4c55"
    case "server.rack", "server": "4abbaa1d2b3b90a3"
    case "waveform.path": "d1e3c0b3a6a36aed"
    case "lock": "827614b6b36f00bc"
    case "magnifyingglass", "search": "5e0ae861f096ea36"
    case "network": "abf0fe71bdeec0ae"
    case "cloud": "1927f98436462021"
    case "person.crop.circle", "bot": "640d5b6c7a85c11d"
    case "terminal": "a73cf42c7a312d7b"
    case "iphone": "56c61529d0942277"
    default: "29d6225a6e6e553f"
    }
}

@MainActor func sectionTitle(_ title: String) -> some View {
    Text(title).font(.system(size:21,weight:.bold)).frame(minHeight:25,alignment:.leading)
}

@MainActor func footnote(_ text: String) -> some View {
    Text(text).font(.system(size:12)).foregroundStyle(Palette.muted)
}

@MainActor func textBlock(_ text: String) -> some View {
    Text(text).font(.system(size:14,design:.monospaced)).textSelection(.enabled)
        .frame(maxWidth:.infinity,alignment:.leading).padding(15)
        .hotwireDataSurface(radius:18)
}

@MainActor func primary(_ title:String,action:@escaping ()->Void)->some View {
    HotwireActionButton(prominent:true,action:action) {
        Text(title).font(.headline).frame(maxWidth:.infinity).frame(minHeight:36)
    }
}

@MainActor func secondary(_ title:String,action:@escaping ()->Void)->some View {
    HotwireActionButton(prominent:false,action:action) {
        Text(title).font(.headline).frame(maxWidth:.infinity).frame(minHeight:36)
    }
}

private struct TextBlockEnrollment: View {
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Export the HOTWIRE public key from Files or trusted USB. Enroll it on the identified MIATA device, then transfer the encrypted receipt to HOTWIRE Documents.")
                .font(.system(size:14)).foregroundStyle(Palette.muted)
            footnote("The receipt is decrypted with this device's Keychain key.")
        }.frame(maxWidth:.infinity,alignment:.leading).padding(15)
            .hotwireDataSurface(radius:18)
    }
}

private struct ArtifactFile: Identifiable {
    let url: URL
    var id: URL { url }
}
