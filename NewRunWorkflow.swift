import SwiftUI
import UIKit

struct NewRunWorkflow: View {
    @Bindable var connection: HotwireConnection
    let open: (PageRoute) -> Void
    var initialEditor: BoundaryEditor? = nil
    var initialPlan: HotwirePlan? = nil
    var initialWorkspace: String? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hotwire.selectedWorkspace") private var workspaceID = ""
    @State private var goal = ""
    @State private var showAdvanced = false
    @FocusState private var goalFocused: Bool
    @State private var boundaries = ["cost":"0", "minutes":"3", "workers":"1", "approval":"ask", "context":""]
    @State private var plan: HotwirePlan?
    @State private var busy = false
    @State private var error: String?
    @State private var editing: BoundaryEditor?
    @State private var routeEditor: RouteEditor?
    @State private var confirmLaunch = false
    @State private var launchKey = UUID().uuidString

    private var canPlan: Bool {
        connection.permits("runs:plan") && !goal.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !busy
    }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:11) {
                Button { dismiss() } label: {
                    Text("‹  Now").font(.system(size:15,weight:.medium)).foregroundStyle(Palette.orange)
                }.buttonStyle(.plain).padding(.bottom,9)
                VStack(alignment:.leading,spacing:3) {
                    Text("New task").font(.system(size:35,weight:.bold))
                    Text("Tell MIATA what you want done.").font(.system(size:14)).foregroundStyle(Palette.muted)
                }
                VStack(alignment:.leading,spacing:8) {
                    TextField("What do you want done?",text:$goal,axis:.vertical)
                        .focused($goalFocused)
                        .font(.system(size:21,weight:.semibold)).lineLimit(1...5)
                        .onChange(of:goal) { _, value in if plan?.goal != value { plan=nil } }
                    if goalFocused {
                        Button("Hide keyboard") { goalFocused=false }.font(.footnote).foregroundStyle(Palette.orange)
                    }
                    Button { goalFocused=false; editing = .context } label: {
                        Text(boundaries["context"]?.isEmpty == false ? "Project: " + (boundaries["context"] ?? "") : "Project: not selected")
                            .font(.system(size:13)).foregroundStyle(Palette.muted)
                    }.buttonStyle(.plain)
                }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Palette.surface,in:RoundedRectangle(cornerRadius:22))
                if plan != nil {
                HStack {
                    sectionTitle("Review plan")
                    Spacer()
                    Button("Recompute") { Task { await propose() } }
                        .font(.system(size:14,weight:.semibold)).foregroundStyle(Palette.orange).disabled(!canPlan)
                }
                AccentPanel {
                    VStack(spacing:0) {
                        if let plan, !plan.steps.isEmpty {
                            ForEach(plan.steps) { step in
                                ControlRow(title:step.title,subtitle:step.subtitle,icon:step.symbol ?? "bolt")
                            }
                        } else {
                            routeRow("Agent","Agent selection","bot-orange",.agent)
                            routeRow("Execution node",RunRoutePresentation.selectedLabel(boundaries["node"]),"server.rack",.node)
                            routeRow("Model route","Model selection","cpu-green",.model)
                        }
                    }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                    footnote(plan?.summary ?? "Plan resolves after a goal is submitted.")
                    if plan != nil {
                        footnote("The reviewed node is fixed after approval. MIATA will not silently reroute this run.")
                    } else {
                        footnote("MIATA ranks eligible workspace nodes using workload and reported resources. Explicit node selection requires permission.")
                    }
                }
                }
                if plan == nil {
                    primary(busy ? "Preparing..." : "Prepare task") { goalFocused=false; Task { await propose() } }.disabled(!canPlan)
                }
                DisclosureGroup("Advanced options",isExpanded:$showAdvanced) {
                    if plan == nil {
                        routeRow("Agent","Automatic","bot-orange",.agent)
                        routeRow("Execution node",RunRoutePresentation.selectedLabel(boundaries["node"]),"server.rack",.node)
                        routeRow("Model route","Automatic","cpu-green",.model)
                    }
                sectionTitle("Boundaries")
                VStack(spacing:0) {
                    boundary("Limits","Paid cap: CAD " + (boundaries["cost"] ?? "0"),"activity",.limits)
                    boundary("Approval mode",(boundaries["approval"] ?? "ask").capitalized,"plug-purple",.approval)
                    boundary("Context",boundaries["context"]?.isEmpty == false ? boundaries["context"]! : "No project selected","folder-purple",.context)
                }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                }
                footnote("Paid cap: CAD " + (boundaries["cost"] ?? "0") + " | Approval: " + (boundaries["approval"] ?? "ask"))
                if plan != nil {
                primary(busy ? "Working…" : "Start task") { confirmLaunch=true }
                    .disabled(plan == nil || !connection.permits("runs:launch") || busy)
                }
                footnote("MIATA enforces the reviewed plan and limits.")
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                if !connection.paired {
                    secondary("Pair with MIATA") { open(PageRoute(.connection)) }
                }
            }.padding(.horizontal,20).padding(.top,4).padding(.bottom,18)
        }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item:$editing) { editor in
            BoundarySheet(editor:editor,values:$boundaries,connection:connection,open:open) {
                let replan=plan != nil
                plan=nil
                if boundaries["context"]?.isEmpty == false && (replan || !goal.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) { Task { await propose() } }
            }
        }
        .sheet(item:$routeEditor) { editor in
            RouteSelectionSheet(editor:editor,connection:connection,selection:boundaries[editor.rawValue] ?? "") { value in
                if value.isEmpty { boundaries.removeValue(forKey:editor.rawValue) }
                else { boundaries[editor.rawValue]=value }
                plan=nil
            }
        }
        .onAppear {
            if let initialEditor { editing=initialEditor }
            if goal.isEmpty, let initialPlan, let seed=initialPlan.goal, let limits=initialPlan.boundaries,
               Set(limits.keys) == Set(["cost","minutes","workers","approval","context"]),
               Double(limits["cost"] ?? "") == 0, (1...5).contains(Int(limits["minutes"] ?? "") ?? 0),
               limits["workers"] == "1", limits["approval"] == "ask", limits["context"]?.isEmpty == false {
                goal=seed; boundaries=limits; plan=initialPlan
            }
        }
        .task {
            await restoreWorkspace()
        }
        .onChange(of:connection.capabilitySignature) { _, _ in Task { await restoreWorkspace() } }
        .confirmationDialog("Launch this plan?",isPresented:$confirmLaunch,titleVisibility:.visible) {
            Button("Launch run") { Task { await launch() } }
            Button("Cancel",role:.cancel) {}
        } message: {
            Text("Paid cap: CAD " + (boundaries["cost"] ?? "0") + ". MIATA will enforce the approved boundaries.")
        }
    }

    private func restoreWorkspace() async {
        let preferred = initialWorkspace ?? workspaceID
        if boundaries["context"]?.isEmpty != false, !preferred.isEmpty,
           connection.supports("workspaces"), let list=try? await connection.resource("workspaces"),
           list.sections.flatMap(\.items).contains(where:{ $0.id == preferred }) {
            boundaries["context"]=preferred
        }
    }

    private func boundary(_ title:String,_ subtitle:String,_ icon:String,_ editor:BoundaryEditor) -> some View {
        Button { editing=editor } label: {
            ControlRow(title:title,subtitle:subtitle,icon:icon,status:"Edit")
        }.buttonStyle(.plain)
    }

    private func routeRow(_ title:String,_ subtitle:String,_ icon:String,_ editor:RouteEditor) -> some View {
        Button { routeEditor=editor } label: {
            ControlRow(title:boundaries[editor.rawValue].flatMap { $0.isEmpty ? nil : $0 } ?? title,
                       subtitle:subtitle,icon:icon,status:"Auto")
        }.buttonStyle(.plain)
    }

    private func propose() async {
        guard canPlan else { return }
        guard boundaries["contextPolicy"] != "none" || boundaries["tools"] != "workspace-edit" else {
            error="Workspace editing requires workspace context."; return
        }
        guard boundaries["context"]?.isEmpty == false else { editing = .context; return }
        busy=true; error=nil; plan=nil
        defer { busy=false }
        if Double(boundaries["cost"] ?? "")==0 { boundaries["cost"]="0" }
        let proposedGoal=goal
        let proposedBoundaries=boundaries
        do {
            let result=try await connection.propose(goal:proposedGoal,boundaries:proposedBoundaries)
            guard goal == proposedGoal, boundaries == proposedBoundaries else { return }
            if let resolved=result.boundaries { boundaries=resolved }
            plan=result
            launchKey=UUID().uuidString
        }
        catch { self.error=error.localizedDescription }
    }

    private func launch() async {
        guard let plan, !busy, connection.permits("runs:launch") else { return }
        guard HotwireStatePolicy.planIsCurrent(plan,goal:goal,boundaries:boundaries) else {
            self.plan=nil; error="The plan expired or its boundaries changed. Recompute before launching."; return
        }
        busy=true; error=nil
        defer { busy=false }
        do {
            let run=try await connection.launch(plan:plan.id,boundaries:boundaries,idempotencyKey:launchKey)
            open(PageRoute(.runDetail,id:run.id))
            if run.status == "pending_approval" { open(PageRoute(.approval,id:run.id)) }
        } catch {
            self.error=error.localizedDescription
            let response=error as NSError
            if response.domain == "HOTWIRE HTTP" && [409,410].contains(response.code) { self.plan=nil }
        }
    }
}

enum BoundaryEditor: String, Identifiable {
    case limits = "Limits", approval = "Approval mode", context = "Context"
    var id: String { rawValue }
}

enum RouteEditor: String, Identifiable {
    case agent, node, model
    var id: String { rawValue }
}

struct RouteSelectionSheet: View {
    let editor: RouteEditor
    @Bindable var connection: HotwireConnection
    let selection: String
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var options: [String:String] = [:]
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Button { onSelect("");dismiss() } label: {
                    HStack(spacing:12) {
                        Image(systemName:"point.3.connected.trianglepath.dotted").foregroundStyle(Palette.orange)
                        VStack(alignment:.leading,spacing:3) {
                            Text("Automatic").font(.headline)
                            if editor == .node {
                                Text("Rank eligible nodes on MIATA").font(.caption).foregroundStyle(Palette.muted)
                            }
                        }
                        Spacer()
                        if selection.isEmpty { Image(systemName:"checkmark").foregroundStyle(Palette.orange) }
                    }
                }
                if editor == .node {
                    Text("Reported online and busy nodes. Workspace eligibility and current availability are checked by the planner before approval.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(options.keys.sorted(),id:\.self) { id in
                    if connection.permits("runs:select-route") {
                        Button {
                            onSelect(id); dismiss()
                        } label: {
                            HStack {
                                Text(options[id] ?? id)
                                Spacer()
                                if selection == id { Image(systemName:"checkmark") }
                            }
                        }
                    } else {
                        Text(options[id] ?? id)
                    }
                }
                if !connection.permits("runs:select-route") {
                    Text("MIATA resolves the supported route automatically.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .navigationTitle(editor.rawValue.capitalized)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                if editor == .model {
                    let route="codex/gpt-6-luna"
                    let found=connection.modelOptions.contains { $0.key == route || $0.value == route || $0.key == "codex_gpt-6-luna" }
                    options=found ? [route:route] : [:]
                    if options.isEmpty { error="No authenticated model catalog available." }
                } else {
                    do {
                        let resource=try await connection.resource(editor == .agent ? "agents" : "mesh")
                        let items=resource.sections.flatMap(\.items).filter { !$0.id.hasPrefix("cloud.") }
                        if editor == .agent {
                            if items.contains(where:{ ($0.id + " " + $0.title).lowercased().contains("opencode") }) {
                                options=["opencode":"OpenCode"]
                            }
                        } else {
                            options=RunRoutePresentation.nodeOptions(items)
                        }
                    } catch { self.error=error.localizedDescription }
                }
            }
        }.preferredColorScheme(.dark)
    }
}

struct BoundarySheet: View {
    let editor: BoundaryEditor
    @Binding var values: [String:String]
    @Bindable var connection: HotwireConnection
    let open: (PageRoute) -> Void
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [String:String] = [:]
    @State private var tab: ControlTab = .now
    @State private var workspaces: [HotwireItem] = []
    @State private var workspaceError: String?

    private var valid: Bool {
        if draft["contextPolicy"] == "none" && draft["tools"] == "workspace-edit" { return false }
        guard editor == .limits else { return true }
        let cost=Double(draft["cost"] ?? "") ?? -1
        return cost.isFinite && cost == 0 && (1...5).contains(Int(draft["minutes"] ?? "") ?? 0) &&
            (Int(draft["workers"] ?? "") ?? 0) == 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:11) {
                Button { dismiss() } label: {
                    Text("‹  New run").font(.system(size:15,weight:.medium)).foregroundStyle(Palette.orange)
                }.buttonStyle(.plain).padding(.bottom,9)
                Text(editor == .limits ? "Run limits" : editor.rawValue).font(.system(size:35,weight:.bold))
                Text(editor == .limits ? "Enforced policies, not labels." : "Set boundaries for this run.")
                    .font(.system(size:14)).foregroundStyle(Palette.muted)
                switch editor {
                case .limits:
                    AccentPanel {
                        Text("Paid spend cap").font(.system(size:14)).foregroundStyle(Palette.muted)
                        HStack(spacing:2) {
                            Text("$")
                            TextField("0.00",text:binding("cost")).keyboardType(.decimalPad).fixedSize()
                            Text("CAD").font(.system(size:22,weight:.bold))
                        }.font(.system(size:35,weight:.bold))
                        Text((Double(draft["cost"] ?? "") ?? 0) == 0 ? "Block paid fallback" : "Paid cap requested")
                            .font(.system(size:15,weight:.semibold)).foregroundStyle(Palette.green)
                        MetricLine(label:"Allowance",value:"Included quota only")
                        HStack {
                            Text("Max runtime").foregroundStyle(Palette.muted)
                            Spacer()
                            TextField("Minutes",text:binding("minutes")).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width:60)
                            Text("minutes")
                        }.font(.system(size:14))
                        HStack {
                            Text("Max workers").foregroundStyle(Palette.muted)
                            Spacer()
                            TextField("Workers",text:binding("workers")).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width:90)
                        }.font(.system(size:14))
                    }
                    footnote("MIATA v1 supports zero paid spend, 1 worker and 1-5 minutes.")
                    sectionTitle("Approvals")
                    VStack(spacing:0) {
                        if connection.permits("runs:select-policy") {
                            policy("Workspace tools","Select permitted file tools","write","tools")
                        }
                        ControlRow(title:"Shell commands",subtitle:"Denied by MIATA",icon:"shell",status:"Deny")
                        ControlRow(title:"File writes",subtitle:"Bound to workspace policy",icon:"write",status:draft["tools"] ?? "Default")
                        ControlRow(title:"Network requests",subtitle:"Denied by MIATA",icon:"network-orange",status:"Deny")
                        ControlRow(title:"Destructive actions",subtitle:"Not permitted",icon:"deny",status:"Deny")
                    }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                    sectionTitle("On limit reached")
                    ControlRow(title:"Pause and checkpoint",subtitle:"Never silently exceed budget",icon:"activity",status:"Set")
                        .background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                case .approval:
                    sectionTitle("Authorization")
                    policy("Run policy","Approval required for mutations","lock","approval")
                case .context:
                    AccentPanel {
                        Text("Project context").font(.system(size:23,weight:.bold))
                        Text("Select a verified workspace.").font(.system(size:14)).foregroundStyle(Palette.muted)
                    }
                    sectionTitle("Workspaces")
                    VStack(spacing:0) {
                        Button { draft["context"]="" } label: {
                            ControlRow(title:"No project",subtitle:"Exclude project context",icon:"folder",status:draft["context"] == "" ? "Selected" : nil)
                        }.buttonStyle(.plain)
                        ForEach(workspaces) { workspace in
                            Button { draft["context"]=workspace.id } label: {
                                ControlRow(title:workspace.title,subtitle:workspace.subtitle,icon:"folder",status:draft["context"] == workspace.id ? "Selected" : nil)
                            }.buttonStyle(.plain)
                        }
                    }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                    if connection.permits("runs:select-policy") {
                        sectionTitle("Context policy")
                        policy("Workspace context","Limit agent access","folder","contextPolicy")
                    }
                    if let workspaceError { footnote(workspaceError) }
                    footnote("Credentials are excluded from context.")
                }
                primary("Save " + (editor == .limits ? "limits" : "boundaries")) {
                    values=draft; onSave(); dismiss()
                }.disabled(!valid)
            }.padding(.horizontal,20).padding(.top,12).padding(.bottom,24)
        }
        .background(HotwireBackdrop())
        .scrollDismissesKeyboard(.interactively)
        .onChange(of:tab) { _, value in
            guard value != .now else { return }
            dismiss()
            switch value {
            case .work: open(PageRoute(.changes))
            case .lab: open(PageRoute(.mesh))
            case .now: break
            }
        }
        .onAppear { draft=values }
        .task {
            guard editor == .context else { return }
            do {
                let resource=try await connection.resource("workspaces")
                workspaces=resource.sections.flatMap(\.items)
            } catch { workspaceError=error.localizedDescription }
        }
    }

    private func binding(_ key:String) -> Binding<String> {
        Binding(get:{ draft[key] ?? "" },set:{ draft[key]=$0 })
    }

    private func policy(_ title:String,_ subtitle:String,_ icon:String,_ key:String) -> some View {
        Menu {
            ForEach(key == "tools" ? ["read-only","workspace-edit"] : ["workspace","none"],id:\.self) { value in
                Button(value) {
                    if connection.permits("runs:select-policy") { draft[key]=value }
                }
            }
        } label: {
            ControlRow(title:title,subtitle:subtitle,icon:icon,status:draft[key] ?? "Default")
        }
    }
}
