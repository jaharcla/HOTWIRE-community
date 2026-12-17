import SwiftUI

struct UnavailablePageContent: View {
    let page: ControlPage
    let open: (PageRoute) -> Void
    let retry: () -> Void

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            switch page {
            case .changes:
                panel("Review summary","Workspace changes are unavailable.")
                sectionTitle("Review changes")
                empty("Select a verified workspace to inspect changes.")
                textBlock("Diff not reported")
                actions("Approve patch","Request edits")
                link("Project context","Choose what agents can see","folder",.context)
            case .context:
                AccentPanel {
                    Text("Project context").font(.system(size:23,weight:.bold))
                    footnote("Selected context requires a verified workspace.")
                    MetricLine(label:"Personal memory",value:"Not reported")
                    MetricLine(label:"Project memory",value:"Not reported")
                    MetricLine(label:"Agent checkpoints",value:"Not reported")
                }
                sectionTitle("Available context")
                rows([("Project decisions","Architecture and constraints","folder"),
                      ("Last checkpoint","State and artifacts","activity"),
                      ("Other projects","Excluded unless selected","folder"),
                      ("Credentials","Never injected into prompts","deny")])
                disabledPrimary("Apply context")
                footnote("Secrets remain in credential storage.")
            case .mesh:
                panel("The mesh","Device inventory not reported")
                sectionTitle("Devices")
                empty("No registered nodes confirmed.")
                sectionTitle("Capabilities")
                links([("Models & quotas","Routing and quota","cpu",.models),
                       ("MCPs & skills","Tools across devices","plug",.installReview),
                       ("Storage & compute","Connected services","cloud",.nodePaths)])
                secondary("Add connection") { open(PageRoute(.addConnection)) }
            case .nodePaths:
                AccentPanel {
                    Text("Tailscale").font(.system(size:23,weight:.bold))
                    footnote("Private endpoint · transport health unreported")
                    MetricLine(label:"Latency",value:"Not reported")
                    MetricLine(label:"Last checked",value:"Not reported")
                }
                sectionTitle("Connection priority")
                empty("No verified fallback paths available.")
                sectionTitle("Capabilities")
                links([("Remote desktop","Screenshot / authorized control","terminal",.remoteDevice),
                       ("Permissions & audit","Tool-specific access","plug",.permissions)])
                footnote("Fallback requires a supported transport.")
            case .approval:
                AccentPanel {
                    footnote("Needs attention")
                    Text("No request selected").font(.system(size:23,weight:.bold))
                    MetricLine(label:"Node",value:"Not reported")
                    MetricLine(label:"Scope",value:"Not reported")
                    MetricLine(label:"Network",value:"Not reported")
                }
                sectionTitle("Authorization")
                rows([("Allow once","This exact action only","plug-purple"),
                      ("Allow for this run","Matching scoped actions","activity")])
                link("Review access","Inspect requested permissions","folder",.permissions)
                actions("Allow once","Deny")
                footnote("Expanded scope requires a new decision.")
            case .runDetail:
                AccentPanel {
                    Text("Run status").font(.system(size:23,weight:.bold))
                    footnote("Execution state has not been reported.")
                    MetricLine(label:"Paid spend",value:"Not reported")
                    MetricLine(label:"Runtime",value:"Not reported")
                }
                sectionTitle("Worker tree")
                empty("No workers confirmed.")
                sectionTitle("Recovery")
                rows([("Checkpoint / resume","Restore compatible state","activity"),
                      ("Move run","Check target compatibility","server.rack")])
                footnote("Recovery requires a verified checkpoint.")
            case .history:
                sectionTitle("Recent runs")
                empty("No records confirmed by MIATA.")
                sectionTitle("Selected result")
                AccentPanel {
                    Text("Select a run").font(.system(size:23,weight:.bold))
                    MetricLine(label:"Last checkpoint",value:"Not reported")
                    MetricLine(label:"Cost",value:"Not reported")
                    disabledPrimary("Resume from checkpoint")
                    secondary("View logs") {}.disabled(true)
                }
            case .workspaces:
                sectionTitle("Workspaces")
                empty("No records confirmed by MIATA.")
            case .models:
                panel("Models & quotas","Spend and allowances have not been reported.")
                sectionTitle("Combos & fallback")
                empty("No routing policy confirmed.")
                sectionTitle("Provider health")
                empty("Provider health unavailable.")
            case .permissions:
                panel("Agent access","Tool scope · per agent and workspace")
                sectionTitle("Permission matrix")
                empty("No access rules reported.")
                sectionTitle("Audit log")
                empty("No audit events confirmed.")
                secondary("Edit access rules",action:retry)
                footnote("Refresh access rules from MIATA.")
            case .recipes:
                sectionTitle("Saved recipes")
                empty("No saved recipes confirmed.")
                panel("Recipe details","Select a saved recipe to review its goal and limits.")
                secondary("New run") { open(PageRoute(.newRun)) }
                footnote("Recipes open a resolved plan before execution.")
            case .automations:
                sectionTitle("Enabled")
                empty("No enabled triggers confirmed.")
                sectionTitle("Trigger setup")
                AccentPanel {
                    Text("When an event arrives").font(.system(size:23,weight:.bold))
                    Text("Verify source, deduplicate, evaluate limits, then run a saved recipe.")
                        .font(.system(size:15)).foregroundStyle(Palette.muted)
                    MetricLine(label:"Recipe",value:"Not selected")
                    MetricLine(label:"Approval",value:"Not reported")
                    MetricLine(label:"On offline",value:"Not reported")
                    disabledPrimary("Configure trigger")
                }
                footnote("Unattended scheduling requires a reachable backend.")
            case .hunter:
                sectionTitle("New findings")
                AccentPanel {
                    Text("No findings confirmed").font(.system(size:23,weight:.bold))
                    footnote("Listings appear after MIATA verifies their source.")
                    actions("Pursue","Dismiss")
                }
                sectionTitle("Incoming")
                empty("No incoming listings confirmed.")
                footnote("No speculative purchases.")
            case .installReview:
                panel("Capability review","Select a verified MCP or GitHub repository.")
                sectionTitle("Install checks")
                rows([("Dependencies","Review runtime and packages","folder"),
                      ("Requested tools","Review read, write and network access","plug"),
                      ("Execution placement","Choose a verified node","server.rack"),
                      ("Cost & resource limits","Review included quota","activity")])
                sectionTitle("Trust")
                rows([("Default permissions","Deny until explicitly enabled","deny"),
                      ("Rollback","Pin version and remove cleanly","folder")])
                actions("Approve install","Cancel")
            case .remoteDevice:
                VStack(alignment:.leading,spacing:8) {
                    VStack(alignment:.leading,spacing:8) {
                        Text("Waiting for live screenshot").font(.system(size:19,weight:.semibold))
                        footnote("No video connected")
                        Spacer()
                    }.frame(maxWidth:.infinity,alignment:.leading).frame(height:145)
                        .padding(14).background(Color(hex:0x101112),in:RoundedRectangle(cornerRadius:12))
                    footnote("Authorized control · unavailable")
                }.padding(15).background(Palette.surface,in:RoundedRectangle(cornerRadius:22))
                sectionTitle("Control lease")
                rows([("Keyboard & trackpad","Local input takes precedence","terminal"),
                      ("Pending browser action","Inspect target before approval","plug-purple")])
                HStack {
                    secondary("Refresh view",action:retry)
                    secondary("Release control") {}.disabled(true)
                }
                footnote("Live streaming requires a supported transport.")
            default:
                empty("MIATA has not advertised this capability.")
            }
            Button("Refresh from MIATA",action:retry)
                .font(.system(size:13,weight:.medium)).foregroundStyle(Palette.orange)
        }
    }

    private func panel(_ title:String,_ subtitle:String) -> some View {
        AccentPanel {
            Text(title).font(.system(size:23,weight:.bold))
            Text(subtitle).font(.system(size:15)).foregroundStyle(Palette.muted)
        }
    }

    private func empty(_ message:String) -> some View {
        Text(message).font(.system(size:14)).foregroundStyle(Palette.muted)
            .frame(maxWidth:.infinity,alignment:.leading).padding(15)
            .background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
    }

    private func rows(_ rows:[(String,String,String)]) -> some View {
        VStack(spacing:0) {
            ForEach(rows,id:\.0) { row in
                ControlRow(title:row.0,subtitle:row.1,icon:row.2)
            }
        }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
    }

    private func links(_ rows:[(String,String,String,ControlPage)]) -> some View {
        VStack(spacing:0) {
            ForEach(rows,id:\.0) { row in
                link(row.0,row.1,row.2,row.3)
            }
        }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
    }

    private func link(_ title:String,_ subtitle:String,_ icon:String,_ target:ControlPage) -> some View {
        Button { open(PageRoute(target)) } label: {
            ControlRow(title:title,subtitle:subtitle,icon:icon)
        }.buttonStyle(.plain)
    }

    private func disabledPrimary(_ title:String) -> some View {
        primary(title) {}.disabled(true).opacity(0.55)
    }

    private func actions(_ first:String,_ second:String) -> some View {
        HStack(spacing:10) {
            disabledPrimary(first)
            secondary(second) {}.disabled(true).opacity(0.65)
        }
    }
}

struct ActionFieldsSheet: View {
    let action: HotwireAction
    let onReview: ([String:String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String:String] = [:]

    private var valid: Bool {
        (action.fields ?? []).allSatisfy { field in
            let value=values[field.id] ?? ""
            return (field.required != true || !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) &&
                (field.choices == nil || field.choices!.contains(value))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(action.fields ?? []) { field in
                    let binding=Binding(get:{ values[field.id] ?? "" },set:{ values[field.id]=$0 })
                    if let choices=field.choices {
                        Picker(field.label,selection:binding) {
                            ForEach(choices,id:\.self) { Text($0).tag($0) }
                        }
                    } else {
                        TextField(field.label,text:binding)
                    }
                }
            }
            .navigationTitle(action.title)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Review") { onReview(values); dismiss() }.disabled(!valid)
                }
            }
            .onAppear {
                values=Dictionary((action.fields ?? []).map { ($0.id,$0.value ?? $0.choices?.first ?? "") },uniquingKeysWith:{ first,_ in first })
            }
        }.preferredColorScheme(.dark)
    }
}
