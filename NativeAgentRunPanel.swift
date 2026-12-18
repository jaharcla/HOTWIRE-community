import SwiftUI

private struct NativeRunSummary:Decodable,Identifiable {
    struct Worker:Decodable,Identifiable {
        let id:UUID
        let objective:String
        let phase:String
        let steps:Int
        let result:String?
        let verification:String?
        let lastFailure:String?
    }
    struct Event:Decodable,Identifiable {
        let sequence:Int
        let kind:String
        let value:String
        var id:Int {sequence}
    }
    let id:UUID
    let journal:[Event]?
    let prompt:String
    let route:String
    let status:String
    let calls:Int
    let workers:[Worker]
    struct Workspace:Decodable {let context:String}
    let workspace:Workspace?
    let workspaceTests:[String:String]?
    let workspaceCommits:[String:String]?
    struct PriorTurn:Decodable,Identifiable {
        let run:UUID
        let goal:String
        let status:String
        let result:String
        var id:UUID {run}
    }
    let conversationHistory:[PriorTurn]?
    let conversationParent:UUID?
    var active:Bool {status=="running"}
}

private struct NativeChatLine:Codable,Identifiable {
    var id=UUID()
    let run:UUID
    let user:Bool
    let text:String
    var revision:Int?=nil
}
private struct NativeChatReply:Decodable {let id:UUID;let revision:Int;let answer:String}
struct NativeAgentRunPanel:View {
    let connection:HotwireConnection
    var attachedRun:UUID?=nil
    var fullScreen=false
    @AppStorage("nativeAgentChatV2") private var chatData=Data()
    @AppStorage("nativeAgentPendingPromptV1") private var pendingPrompt=""
    @State private var question=""
    @State private var showingSideChat=false
    @State private var sideChatRun:UUID?=nil
    @AppStorage("nativeAgentPendingParentV1") private var pendingParent=""
    @AppStorage("nativeAgentQueuedGoalV1") private var queuedGoal=""
    @AppStorage("nativeAgentQueuedAfterV1") private var queuedAfter=""
    @State private var asking=false
    @State private var chatError=""
    @State private var showActivity=false
    @AppStorage("nativeAgentLastRunV1") private var lastRun=""
    @State private var current:NativeRunSummary?
    @State private var objective=""
    @State private var busy=false
    @State private var message=""
    @State private var observationStale=false
    @State private var showWorkers=false
    @State private var confirmCancel=false
    @AppStorage("nativeAgentPendingLaunchV1") private var pendingLaunch=""
    private var launchUnconfirmed:Bool {!pendingLaunch.isEmpty}
    private var canAutoLaunch:Bool {canLaunch && connection.permits("work-changes:write")}
    private var canLaunch:Bool {connection.permits("runs:launch") && connection.permits("mcp:read") && connection.permits("runs:read")}
    private var target:UUID? {attachedRun ?? UUID(uuidString:lastRun)}
    private var recoveryObservation:NativeRunRecoveryObservation? {
        current.map{NativeRunRecoveryObservation(runID:$0.id,status:$0.status,isFresh:!observationStale)}
    }
    private var allMessages:[NativeChatLine] {(try? JSONDecoder().decode([NativeChatLine].self,from:chatData)) ?? []}
    private var messages:[NativeChatLine] {allMessages.filter{$0.run==(sideChatRun ?? target)}}
    private var canContinue:Bool {
        attachedRun==nil && canAutoLaunch && !observationStale && !busy && !launchUnconfirmed &&
        (target==nil || ["complete","blocked","cancelled"].contains(current?.status ?? ""))
    }
    private var canQueue:Bool {
        attachedRun==nil && canAutoLaunch && !observationStale && !busy && !launchUnconfirmed &&
        current?.active==true && queuedGoal.isEmpty
    }
    private var activity:[NativeRunSummary.Event] {
        Array((current?.journal ?? []).filter{["tool","tool_result","program_tool_intent","failure","icm_initialized","icm_bootstrap","icm_maintained","workspace_selected","review_accepted","review_rejected","speculative_review"].contains($0.kind)}.suffix(35))
    }
    private var statusText:String {
        if observationStale {return "Last known · disconnected"}
        switch current?.status {
        case "running":return "Working"
        case "complete":return "Completed"
        case "blocked":return "Needs attention"
        case "interrupted":return "Paused"
        case nil:return target==nil ? "Ready":"Connecting"
        default:return current?.status ?? "Ready"
        }
    }
    var body:some View {
        Group {
            if fullScreen {
                VStack(spacing:0) {
                    header.padding(.horizontal,16).padding(.vertical,10)
                    Divider()
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment:.leading,spacing:18) {
                                thread
                                Color.clear.frame(height:1).id("bottom")
                            }.padding(16).frame(maxWidth:760)
                        }.defaultScrollAnchor(.bottom)
                            .scrollDismissesKeyboard(.interactively)
                        .onChange(of:current?.id){_,_ in proxy.scrollTo("bottom",anchor:.bottom)}
                    }
                    .safeAreaInset(edge:.bottom,spacing:0) {
                        VStack(spacing:0) {
                            Divider()
                            composer.padding(12)
                        }.background(Color.black)
                    }
                }
            } else {
                VStack(alignment:.leading,spacing:12){header;thread;composer}.padding(14).hotwireDataSurface()
            }
        }
        .task(id:connection.capabilitySignature+"|"+(target?.uuidString ?? "")) {
            current=nil;observationStale=false
            while !Task.isCancelled {
                await refresh()
                do {try await Task.sleep(nanoseconds:3_000_000_000)}catch{return}
            }
        }
        .sheet(isPresented:$showingSideChat) {sideChatPanel}
        .confirmationDialog("Cancel this task?",isPresented:$confirmCancel,titleVisibility:.visible){
            Button("Cancel task",role:.destructive){if let id=current?.id {Task {await action("cancel",id:id)}}}
            Button("Keep working",role:.cancel){}
        }
    }
    private var header:some View {
        HStack(spacing:10) {
            Image(systemName:"cpu").foregroundStyle(Palette.orange).font(.title2)
            VStack(alignment:.leading,spacing:3) {
                Text("MIATA").font(.headline)
                HStack(spacing:5) {
                    if current?.active==true && !observationStale {ProgressView().controlSize(.mini)}
                    Text(statusText).font(.caption).foregroundStyle(Palette.muted)
                }
            }
            Spacer()
            if current?.active==true && connection.permits("runs:cancel") {
                Button {
                    guard let id=current?.id else {return}
                    queuedGoal="";queuedAfter=""
                    Task {await action("cancel",id:id)}
                } label: {
                    Label("Stop",systemImage:"stop.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(.red)
                        .padding(.horizontal,10).padding(.vertical,8)
                        .background(Color.red.opacity(0.12),in:Capsule())
                }
                .disabled(busy || observationStale)
                .accessibilityLabel("Stop agent")
            }
            if current != nil && connection.permits("runs:read") {
                Button {sideChatRun=target;showingSideChat=true} label:{
                    Image(systemName:"bubble.left.and.bubble.right").font(.title3).foregroundStyle(Palette.orange)
                }.accessibilityLabel("Open side chat")
            }
            Menu {
                if attachedRun==nil {
                    Button("New conversation",systemImage:"square.and.pencil"){
                        guard current?.active != true,!launchUnconfirmed,!busy else {return}
                        lastRun="";current=nil;objective="";question="";message="";chatError="";observationStale=false;queuedGoal="";queuedAfter=""
                    }.disabled(current?.active==true || launchUnconfirmed || busy)
                }
                Button("Refresh",systemImage:"arrow.clockwise"){Task {await refresh()}}
                if NativeRunRecoveryPolicy.canResume(recoveryObservation,for:target),canLaunch,let id=current?.id {
                    Button("Resume task",systemImage:"play.fill"){Task {await action("resume",id:id)}}
                }
                if current?.active==true && !observationStale && connection.permits("runs:cancel"){
                    Button("Cancel task",role:.destructive){confirmCancel=true}
                }
            } label:{Image(systemName:"ellipsis.circle").font(.title2).foregroundStyle(Palette.muted)}
        }
    }
    private func formatted(_ text:String)->AttributedString {
        (try? AttributedString(markdown:text,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
    private func bubble(_ text:String,user:Bool)->some View {
        HStack {
            if user {Spacer(minLength:36)}
            Text(user ? AttributedString(text) : formatted(text)).font(.body).textSelection(.enabled).padding(user ? 12:0)
                .background(user ? Palette.raised:Color.clear,in:RoundedRectangle(cornerRadius:18))
            if !user {Spacer(minLength:12)}
        }
    }
    @ViewBuilder private var thread:some View {
        if let run=current {
            ForEach(run.conversationHistory ?? []) {turn in
                bubble(turn.goal,user:true)
                bubble(turn.result,user:false)
                Text(turn.status.capitalized).font(.caption2).foregroundStyle(Palette.muted)
            }
            bubble(run.prompt,user:true)
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("MIATA").font(.subheadline.bold())
                    if let workspace=run.workspace {Text(workspace.context).font(.caption).foregroundStyle(Palette.muted)}
                }
                if !activity.isEmpty {
                    DisclosureGroup("Activity · \(activity.count) recent events",isExpanded:$showActivity){
                        ForEach(activity){event in eventRow(event)}
                    }.font(.subheadline).tint(Palette.muted)
                    if !showActivity,let latest=activity.last {eventRow(latest)}
                } else if run.active {Text("Getting started…").foregroundStyle(Palette.muted)}
                if run.status=="complete" {
                    Text(formatted(run.workers.first(where:{$0.phase=="complete"})?.result ?? "Task completed.")).textSelection(.enabled)
                    if let commits=run.workspaceCommits,!commits.isEmpty {
                        ForEach(commits.keys.sorted(),id:\.self){key in
                            Label(String((commits[key] ?? "").prefix(12)),systemImage:"checkmark.circle").font(.caption.monospaced()).foregroundStyle(.green)
                        }
                    }
                    if let tests=run.workspaceTests,!tests.isEmpty {Text("Recorded test evidence: \(tests.count) worker revisions").font(.caption)}
                } else if run.status=="blocked" {
                    Text("I couldn't finish this task. Your checkpoint is preserved.")
                    if attachedRun==nil && canAutoLaunch {
                        Button {
                            objective=run.prompt
                            Task {await launch()}
                        } label: {
                            Label("Try again",systemImage:"arrow.clockwise").font(.subheadline.weight(.semibold))
                        }.buttonStyle(.borderedProminent).tint(Palette.orange)
                            .disabled(busy || observationStale || launchUnconfirmed)
                        Text("Starts a fresh isolated run. The failed checkpoint is retained.").font(.caption2).foregroundStyle(Palette.muted)
                    }
                    if let f=run.workers.first(where:{$0.phase=="blocked"})?.lastFailure {Text(f).font(.caption.monospaced()).foregroundStyle(.orange).textSelection(.enabled)}
                }
                DisclosureGroup("Execution details",isExpanded:$showWorkers) {
                    Text("\(run.calls) model decisions · \(run.workers.count) workers")
                    ForEach(run.workers){w in
                        Text(w.phase+" · \(w.steps) steps")
                        if let failure=w.lastFailure {Text(failure).foregroundStyle(.orange)}
                    }
                }.font(.caption).foregroundStyle(Palette.muted).tint(Palette.muted)
            }
        } else if target != nil {
            if !pendingPrompt.isEmpty {bubble(pendingPrompt,user:true)}
            Text(observationStale ? "Cannot retrieve this task yet." : "Connecting to the task…").foregroundStyle(Palette.muted)
        } else {
            VStack(alignment:.leading,spacing:10) {
                Image(systemName:"sparkle").font(.largeTitle).foregroundStyle(Palette.orange)
                Text("What do you want done?").font(.largeTitle.bold())
                Text("Describe the goal. MIATA handles workspace selection, execution and verification.").foregroundStyle(Palette.muted)
            }.padding(.top,20)
        }
    }
    private func eventTitle(_ event:NativeRunSummary.Event)->String {
        switch event.kind {
        case "tool_result":
            if let obj=try? JSONSerialization.jsonObject(with:Data(event.value.utf8)) as? [String:Any] {
                if let passed=obj["passed"] as? Bool {
                    if let count=obj["testCount"] as? Int {return passed ? "Acceptance tests passed (\(count))":"Acceptance tests failed"}
                    return passed ? "Context check passed":"Context check needs repair"
                }
                if obj["text"] is String {return "Read workspace file"}
                if obj["paths"] is [String] {return "Listed workspace files"}
                if obj["replacements"] is Int {return "Source replacement recorded"}
            }
            return "Tool result received"
        case "icm_bootstrap":return "Workspace context initialization"
        case "icm_initialized":return "Context validated"
        case "icm_maintained":return "Final context validated"
        case "workspace_selected":return "Selected "+event.value
        case "program_tool_intent":return event.value.replacingOccurrences(of:"workspace_",with:"").replacingOccurrences(of:"_",with:" ")
        default:return event.value
        }
    }
    private func eventRow(_ event:NativeRunSummary.Event)->some View {
        DisclosureGroup {
            Text(String(event.value.prefix(3500))).font(.caption.monospaced()).textSelection(.enabled).foregroundStyle(Palette.muted)
        } label:{
            HStack(alignment:.top,spacing:8){
                Image(systemName:event.kind=="failure" ? "exclamationmark.circle":event.kind=="tool_result" ? "checkmark.circle":"circle.dotted").foregroundStyle(event.kind=="failure" ? Color.orange:Palette.muted)
                Text(eventTitle(event)).font(.subheadline).foregroundStyle(Palette.text).lineLimit(3)
            }
        }.tint(Palette.muted)
    }
    @ViewBuilder private var composer:some View {
        if launchUnconfirmed {
            Text("Launch confirmation unavailable. Check or retry the same request.").font(.caption).foregroundStyle(.orange)
            HStack {
                Button("Check"){Task {await refresh()}}
                Spacer()
                Button("Retry"){Task {await launch(retry:true)}}.disabled(busy || pendingPrompt.isEmpty)
            }
        } else if attachedRun==nil {
            if canAutoLaunch {
                if !queuedGoal.isEmpty {
                    HStack {
                        VStack(alignment:.leading,spacing:3){
                            Text("Next task queued").font(.caption.bold())
                            Text(queuedGoal).lineLimit(2).font(.caption)
                        }
                        Spacer()
                        Button("Remove"){queuedGoal="";queuedAfter=""}.font(.caption)
                    }.padding(8).background(Palette.raised,in:RoundedRectangle(cornerRadius:12))
                }
                HStack(alignment:.bottom,spacing:8){
                    TextField(current?.active==true ? "Queue next task..." : "Message MIATA...",text:$objective,axis:.vertical).lineLimit(1...7)
                    Button {Task {await submitMain()}} label:{Image(systemName:"arrow.up.circle.fill").font(.system(size:32)).foregroundStyle(Palette.orange)}
                        .disabled(!(canContinue || canQueue) || objective.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || objective.utf8.count>8192)
                }.padding(10).background(Palette.raised,in:RoundedRectangle(cornerRadius:24))
                Text(current?.active==true ? "New tasks are queued. Open side chat to talk without interrupting." : "Continue this conversation with a new task.").font(.caption2).foregroundStyle(Palette.muted)
            } else {Text("Connect MIATA with run and workspace access.").font(.caption)}
        } else if current != nil && connection.permits("runs:read") {
            Button("Open side chat",systemImage:"bubble.left.and.bubble.right"){sideChatRun=target;showingSideChat=true}
        }
        if !message.isEmpty {Text(message).font(.caption).foregroundStyle(Palette.muted)}
    }
    @MainActor private func append(_ line:NativeChatLine) {
        if let data=try? JSONEncoder().encode(Array((allMessages+[line]).suffix(100))) {chatData=data}
    }
    @ViewBuilder private var sideChatPanel:some View {
        NavigationStack {
            VStack(spacing:0) {
                ScrollViewReader {proxy in
                    ScrollView {
                        VStack(alignment:.leading,spacing:16) {
                            Text("A separate conversation alongside the task. It will not stop or steer the main agent.").font(.caption).foregroundStyle(Palette.muted)
                            ForEach(messages){line in
                                bubble(line.text,user:line.user)
                            }
                            if asking {HStack{ProgressView().controlSize(.small);Text("Thinking...").font(.caption)}}
                            if !chatError.isEmpty {Text(chatError).font(.caption).foregroundStyle(.orange)}
                            Color.clear.frame(height:1).id("side-bottom")
                        }.padding(16)
                    }.defaultScrollAnchor(.bottom)
                    .onChange(of:messages.count){_,_ in proxy.scrollTo("side-bottom",anchor:.bottom)}
                }
                HStack(alignment:.bottom,spacing:8){
                    TextField("Chat with MIATA...",text:$question,axis:.vertical).lineLimit(1...5)
                    Button {Task {await ask()}} label:{Image(systemName:"arrow.up.circle.fill").font(.system(size:32)).foregroundStyle(Palette.orange)}
                        .disabled(asking || question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || question.utf8.count>4096)
                }.padding(10).background(Palette.raised,in:RoundedRectangle(cornerRadius:24)).padding(12)
            }.navigationTitle("Side chat").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){showingSideChat=false}}}
        }
    }
    @MainActor private func submitMain() async {
        let value=objective.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,value.utf8.count<=8192 else {return}
        if canQueue,let id=current?.id {
            queuedGoal=value;queuedAfter=id.uuidString;objective=""
        } else if canContinue {
            await launch()
        }
    }
    @MainActor private func ask() async {
        guard !asking,let id=sideChatRun ?? target,connection.permits("runs:read") else {return}
        let value=question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,value.utf8.count<=4096 else {return}
        let history=messages.suffix(6).map{["role":$0.user ? "user":"assistant","text":String($0.text.prefix(600))]}
        asking=true;chatError="";question="";append(.init(run:id,user:true,text:value))
        defer {asking=false}
        do {
            let data=try await connection.request("v1/hotwire/miata-agent/"+id.uuidString+"/chat",body:["question":value,"history":history])
            let reply=try JSONDecoder().decode(NativeChatReply.self,from:data)
            guard reply.id==id else {throw HotwireAPIError.invalidIdentifier}
            append(.init(run:id,user:false,text:reply.answer,revision:reply.revision))
        } catch {chatError="Could not get an answer. The task was not interrupted."}
    }
    @MainActor private func refresh() async {
        guard !busy,connection.permits("runs:read"),let id=target else {return}
        let signature=connection.capabilitySignature
        do {
            let data=try await connection.request("v1/hotwire/miata-agent/"+id.uuidString)
            guard !Task.isCancelled,signature==connection.capabilitySignature,id==target,data.count<=4*1024*1024 else {return}
            let run=try JSONDecoder().decode(NativeRunSummary.self,from:data)
            guard run.id==id else {throw HotwireAPIError.invalidIdentifier}
            current=run;observationStale=false;message=""
            if pendingLaunch==id.uuidString {pendingLaunch="";pendingPrompt="";pendingParent="";objective=""}
            if queuedAfter==id.uuidString,!queuedGoal.isEmpty,canContinue {
                objective=queuedGoal;queuedGoal="";queuedAfter=""
                Task {await submitMain()}
            }
        } catch {if !Task.isCancelled && signature==connection.capabilitySignature {observationStale=true;message="Run observation unavailable. Do not assume completion."}}
    }
    @MainActor private func launch(retry:Bool=false) async {
        guard canAutoLaunch,!busy,attachedRun==nil,current?.active != true,
              (retry ? launchUnconfirmed : (!observationStale && !launchUnconfirmed)) else {return}
        let prompt=(retry ? pendingPrompt:objective).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !prompt.isEmpty,prompt.utf8.count<=8192 else {return}
        busy=true;defer {busy=false}
        let signature=connection.capabilitySignature
        let previous=retry ? pendingParent:lastRun
        let requestID=UUID(uuidString:pendingLaunch) ?? UUID()
        pendingParent=previous;pendingLaunch=requestID.uuidString;pendingPrompt=prompt;lastRun=requestID.uuidString
        do {
            var body:[String:Any]=["prompt":prompt,"autoWorkspace":true,"approval":"isolated-worktree","requestID":requestID.uuidString,"tools":["mmcp_sha256","mmcp_text_stats","mmcp_json_inspect"]]
            if let parent=UUID(uuidString:previous) {body["conversationParent"]=parent.uuidString}
            let data=try await connection.request("v1/hotwire/miata-agent",body:body)
            guard signature==connection.capabilitySignature,data.count<=4*1024*1024 else {throw HotwireAPIError.unavailable}
            let run=try JSONDecoder().decode(NativeRunSummary.self,from:data)
            guard run.id==requestID else {throw HotwireAPIError.invalidIdentifier}
            current=run;lastRun=run.id.uuidString;pendingLaunch="";pendingPrompt="";pendingParent="";observationStale=false;objective="";message=""
        } catch {
            // A timeout is not evidence that no run was created. Never auto-submit twice.
            let e=error as NSError
            if !retry && e.domain=="HOTWIRE HTTP" && [400,401,403].contains(e.code) {
                pendingLaunch="";pendingPrompt="";pendingParent="";lastRun=previous;observationStale=false;objective=prompt
                message="Task rejected. Check MIATA connection, active tasks and access."
            } else {
                message="Launch not confirmed. Check the run or retry the same request."
            }
        }
    }
    @MainActor private func action(_ name:String,id:UUID) async {
        guard !busy,["cancel","resume"].contains(name),current?.id==id else {return}
        guard name=="cancel" ? !observationStale && current?.active==true && connection.permits("runs:cancel"):
            canLaunch && NativeRunRecoveryPolicy.canResume(recoveryObservation,for:target) else {return}
        if name=="cancel" {queuedGoal="";queuedAfter=""}
        busy=true;defer{busy=false}
        let signature=connection.capabilitySignature
        do {
            let data=try await connection.request("v1/hotwire/miata-agent/"+id.uuidString+"/"+name,body:[:])
            guard signature==connection.capabilitySignature,data.count<=4*1024*1024 else {throw HotwireAPIError.unavailable}
            let run=try JSONDecoder().decode(NativeRunSummary.self,from:data)
            guard run.id==id else {throw HotwireAPIError.invalidIdentifier}
            current=run;observationStale=false;message=""
        } catch {
            observationStale=true
            message="Action outcome unavailable. Refresh run before retrying."
        }
    }
}
