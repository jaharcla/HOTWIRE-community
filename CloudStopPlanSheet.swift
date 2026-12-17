import SwiftUI

struct CloudStopPlanSheet:View {
    let sourceID:String
    let space:HotwireItem
    @Bindable var connection:HotwireConnection
    let openRun:(String)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var plan:HotwirePlan?
    @State private var issue:String?
    @State private var busy=false
    @State private var requestKey=UUID().uuidString
    private var allowed:Bool {
        connection.permits("cloud:stop") && connection.permits("runs:launch") && connection.permits("approvals:decide")
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    Image(systemName:"stop.circle").font(.largeTitle).foregroundStyle(.yellow)
                    Text("Stop Codespace").font(.largeTitle.bold())
                    AccentPanel {
                        Text(space.title).font(.headline).textSelection(.enabled)
                        footnote(space.subtitle)
                        footnote("Running processes may be interrupted. This will not create or start compute.")
                    }
                    if let plan {
                        Text(plan.summary).font(.body)
                        ForEach(plan.steps) {step in
                            ControlRow(title:step.title,subtitle:step.subtitle,icon:"cloud")
                        }
                    } else if busy {
                        ProgressView("Checking target and building plan")
                    }
                    if let issue {Text(issue).font(.footnote).foregroundStyle(.yellow)}
                }.padding(20)
            }.background(HotwireBackdrop())
            .safeAreaInset(edge:.bottom) {
                VStack(spacing:10) {
                    primary("Request approval") { Task {await submit()} }.disabled(!allowed || plan==nil || busy)
                    secondary("Back") {dismiss()}.disabled(busy)
                }.padding(16)
            }
            .navigationTitle("Review lifecycle action").navigationBarTitleDisplayMode(.inline)
        }.interactiveDismissDisabled(busy)
            .task {
                busy=true;defer{busy=false}
                do {
                    let result=try await connection.planCloudStop(source:sourceID,name:space.id)
                    guard result.steps.contains(where:{$0.id=="space" && $0.title==space.id && $0.subtitle==space.subtitle}),
                          result.boundaries==["cost":"0","minutes":"1","workers":"1","approval":"ask","context":"cloud-stop"] else {
                        throw HotwireAPIError.unavailable
                    }
                    plan=result
                } catch {issue="A stop plan could not be verified. Refresh inventory and check permissions."}
            }
    }
    private func submit() async {
        guard allowed,!busy,let plan,let goal=plan.goal,let limits=plan.boundaries,
              HotwireStatePolicy.planIsCurrent(plan,goal:goal,boundaries:limits) else {issue="Plan expired or permission changed.";return}
        busy=true;defer{busy=false}
        do {
            let run=try await connection.launch(plan:plan.id,boundaries:limits,idempotencyKey:requestKey)
            guard run.status=="pending_approval" else {throw HotwireAPIError.unavailable}
            dismiss();openRun(run.id)
        } catch {issue="Approval request outcome not confirmed. Inspect Runs before retrying."}
    }
}
