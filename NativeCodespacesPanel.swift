import SwiftUI

struct NativeCodespacesPanel:View {
    let connection:HotwireConnection
    @State private var result:DirectCodespacesInventory?
    @State private var loading=false
    @State private var failed=false
    @State private var receivedAt:Date?
    @State private var requestID=UUID()
    @State private var lease:DirectCodespaceLease?
    @State private var leaseKnown=false
    @State private var leaseBusy=false
    @State private var leaseNotice=""
    @State private var selected:DirectCodespace?
    @State private var stopReview=false
    @State private var minutes=5
    @State private var agentOverview:DirectAgentOverview?
    @State private var goal=""
    @State private var showDetails=false
    @State private var poolGoal=""
    @FocusState private var objectiveFocused:Bool
    @State private var poolMinutes=20
    @State private var workMinutes=5



    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:"cloud").foregroundStyle(.orange)
                Text("Cloud").font(.title3.bold())
                Spacer()
                if loading || leaseBusy {ProgressView().controlSize(.small)}
            }
            if agentOverview?.pendingCreation != nil {
                Label("Preparing your cloud workspace",systemImage:"hourglass").font(.headline)
                Text("Waiting for GitHub confirmation. Do not launch again.").font(.footnote).foregroundStyle(Palette.muted)
                if let expires=agentOverview?.pendingExpires {Text("Ends "+Date(timeIntervalSince1970:expires).formatted(date:.omitted,time:.shortened)).font(.caption)}
            } else if let lease,!lease.terminal {
                Text(lease.repository).font(.headline)
                Text(lease.state.replacingOccurrences(of:"-",with:" ")).font(.caption).foregroundStyle(Palette.muted)
                Text("Hard limit: "+lease.expiresAt.formatted(date:.omitted,time:.shortened)).font(.caption)
                if let deadline=lease.executionExpiresAt {
                    Text("Agent deadline: "+deadline.formatted(date:.omitted,time:.shortened)).font(.caption)
                } else if let work=lease.workMinutes {
                    Text("Reserved work budget: "+String(work)+" min, starts on worker claim").font(.caption).foregroundStyle(Palette.muted)
                }
                if let observed=lease.observedState {Text("GitHub: "+observed).font(.caption)}
                if let agent=agentOverview?.agent {
                    let phase=NativeAgentPhase(agent.phase)
                    Label("Agent: "+phase.label,systemImage:phase.symbol).font(.subheadline.bold())
                        .foregroundStyle(phase.needsAttention ? Color.orange:Palette.text)
                    if let guidance=phase.guidance {
                        Text(guidance).font(.caption).foregroundStyle(phase.needsAttention ? Color.orange:Palette.muted)
                    }
                    Text(String(agent.events)+" events · "+String(agent.requests)+" model requests").font(.caption)
                    let contacts=NativeAgentContactObservation.resolve(heartbeat:agent.heartbeat,waitingWorkerPoll:agent.waitingWorkerPoll)
                    if contacts.isEmpty {Text("No authenticated worker heartbeat yet").font(.caption).foregroundStyle(Palette.muted)}
                    else {
                        ForEach(contacts) { contact in
                            HStack(spacing:4) {
                                Text(contact.kind.label+":")
                                if let timestamp=contact.timestamp {Text(timestamp,style:.relative)}
                                else {Text("time unavailable")}
                            }.font(.caption)
                        }
                    }
                    if let exit=agent.exitCode {Text("Process exit "+String(exit)+" · result not verified").font(.caption)}
                } else {
                    Label("Workspace only — no agent attached",systemImage:"exclamationmark.circle").font(.subheadline)
                    Link("Open in GitHub Codespaces",destination:URL(string:"https://github.com/codespaces")!)
                }
                if connection.permits("cloud:native-manage") {
                    Button("Stop session",role:.destructive) {stopReview=true}.disabled(leaseBusy)
                }
            } else {
                Text("New coding session").font(.headline)
                TextField("What should the agent do?",text:$poolGoal,axis:.vertical)
                    .focused($objectiveFocused)
                    .lineLimit(3...6).padding(12)
                    .background(Palette.raised,in:RoundedRectangle(cornerRadius:12))
                HStack {
                    Text("Hard session limit").font(.subheadline)
                    Spacer()
                    Menu(String(poolMinutes)+" min") {
                        ForEach([5,10,20,30],id:\.self) {value in Button(String(value)+" min") {poolMinutes=value;workMinutes=min(workMinutes,value)}}
                    }
                }
                HStack {
                    Text("Agent work budget").font(.subheadline)
                    Spacer()
                    Menu(String(workMinutes)+" min") {
                        ForEach([1,3,5,10,15,20,30].filter{$0<=poolMinutes},id:\.self) {value in Button(String(value)+" min") {workMinutes=value}}
                    }
                }
                Text("Provisioning counts toward the hard limit. Work starts when the authenticated executor is ready.").font(.caption).foregroundStyle(Palette.muted)
                Button("Load acceptance test") {
                    poolGoal="Inspect retry_delay.py and tests/test_retry_delay.py. Implement exponential backoff with capped additive jitter and input validation. Run acceptance tests, publish the verified revision, and review the result. Do not modify tests."
                    poolMinutes=20;workMinutes=5
                }.font(.subheadline)
                Button {
                    objectiveFocused=false
                    let objective=poolGoal.trimmingCharacters(in:.whitespacesAndNewlines)
                    Task {await launchPool(id:UUID().uuidString,goal:objective,minutes:poolMinutes,workMinutes:workMinutes)}
                } label: {
                    Label(leaseBusy ? "Connecting…" : "Launch agent",systemImage:"bolt.fill")
                        .font(.headline).frame(maxWidth:.infinity).padding(.vertical,8)
                }.buttonStyle(.borderedProminent).tint(Palette.orange)
                    .disabled(!leaseKnown || leaseBusy || !connection.permits("cloud:native-manage") || agentOverview?.automaticRepository==nil || poolGoal.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || poolGoal.utf8.count>2048)
                Text("Time-limited sandbox; existing project repositories are not connected to the agent yet.").font(.caption).foregroundStyle(Palette.muted)
                if agentOverview?.automaticRepository==nil {Text("Cloud runtime setup unavailable.").font(.caption)}
            }
            if let agent=agentOverview?.agent,let id=agent.nativeRunID {
                NativeAgentRunPanel(connection:connection,attachedRun:id)
            }
            if let stage=agentOverview?.launchStage,stage != "No launch recorded by this build" {
                Text("Last launch: "+stage).font(.caption).foregroundStyle(Palette.muted)
            }
            if !leaseNotice.isEmpty {Text(leaseNotice).font(.caption).foregroundStyle(Palette.muted)}
            if !connection.permits("cloud:native-manage") {
                Text("To enable lifecycle operations, review native cloud access on MIATA after verifying your GitHub spending block.").font(.caption).foregroundStyle(Palette.muted)
            }
            Button("Refresh status") {Task {await refreshLease();await refresh()}}.disabled(leaseBusy || loading)
            Divider()
            DisclosureGroup("Existing workspaces & details",isExpanded:$showDetails) {
                VStack(alignment:.leading,spacing:10) {
                    Text("Existing Codespaces can be opened without an agent.").font(.caption)
            Text("Direct from MIATA · independent of the MSI").font(.caption).foregroundStyle(Palette.muted)
            if loading {ProgressView()}
            if failed {
                Text("Direct inventory unavailable. Check GitHub on MIATA and retry.").font(.footnote).foregroundStyle(Palette.muted)
            } else if let result {
                if result.state=="authenticated" {
                    Text("Authenticated · "+String(result.spaces.count)+" of "+String(result.total)).font(.footnote)
                    if let receivedAt {Text(receivedAt,style:.relative).font(.caption).foregroundStyle(Palette.muted)}
                    if result.truncated {Text("Partial inventory").font(.caption)}
                    if result.spaces.isEmpty {Text("No Codespaces returned.").font(.footnote)}
                    ForEach(result.spaces) {space in
                        VStack(alignment:.leading,spacing:4) {
                            Text(space.repository).font(.subheadline.bold())
                            Text(space.name).font(.caption).textSelection(.enabled)
                            Text(space.state).font(.caption).foregroundStyle(Palette.muted)
                            if space.state=="Shutdown" && connection.permits("cloud:native-manage") {
                                Button("Open workspace options") {goal="";selected=space}
                                    .disabled(!leaseKnown || leaseBusy || (lease != nil && lease?.terminal != true))
                            }

                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Divider()
                    }
                } else {
                    Text("GitHub is not available through MIATA.").font(.footnote)
                }
            } else {
                Text("Refresh to request live inventory from your iPhone gateway.").font(.footnote).foregroundStyle(Palette.muted)
            }

                    Link("GitHub Codespaces",destination:URL(string:"https://github.com/codespaces")!)
                }.padding(.top,8)
            }

        }.padding(14)
        .hotwireDataSurface()
        .task(id:connection.capabilitySignature) {
            await refresh()
            while !Task.isCancelled {
                await refreshLease()
                try? await Task.sleep(nanoseconds:10_000_000_000)
            }
        }
        .sheet(item:$selected) {target in
            NavigationStack {
                Form {
                    Section("Exact Codespace") {
                        Text(target.repository)
                        Text(target.name)
                        Stepper("Session: "+String(minutes)+" min",value:$minutes,in:1...30)
                        Text("Starts only an existing shutdown workspace. MIATA requests shutdown at expiry. GitHub's spending block must be enabled; shutdown is not guaranteed during network failure.")
                        if agentOverview?.enrolled(target)==true {
                            Section("Coding objective") {
                                TextField("Leave empty for workspace only",text:$goal,axis:.vertical).lineLimit(3...6)
                                Text("An enrolled worker must have the startup hook and private MIATA connection. Native executor requires the versioned sandbox and an active MIATA lease.").font(.caption)
                            }
                        } else {
                            Text("Worker not enrolled. Enroll this exact Codespace on MIATA before requesting an agent.").font(.caption)
                        }
                    }
                    Button(goal.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "Launch managed workspace":"Launch workspace and agent") {
                        selected=nil
                        let id=UUID().uuidString
                        let duration=minutes
                        let objective=goal.trimmingCharacters(in:.whitespacesAndNewlines)
                        var body:[String:Any]=["id":id,"name":target.name,"repository":target.repository,"minutes":duration]
                        if agentOverview?.enrolled(target)==true && !objective.isEmpty {body["goal"]=objective}
                        goal=""
                        Task {await mutate("start",body:body)}
                    }.disabled(leaseBusy || !connection.permits("cloud:native-manage") || goal.utf8.count>2048)
                    Button("Cancel",role:.cancel) {selected=nil}
                }.navigationTitle("Review launch")
            }
        }
        .confirmationDialog("Stop managed Codespace?",isPresented:$stopReview,titleVisibility:.visible) {
            Button("Request stop",role:.destructive) {
                guard let id=lease?.id else {return}
                Task {await mutate("stop",body:["id":id])}
            }
            Button("Cancel",role:.cancel) {}
        } message: {Text(lease?.name ?? "No session")}
        .onChange(of:connection.capabilitySignature) {_,_ in
            requestID=UUID(); result=nil; loading=false; failed=false; receivedAt=nil; lease=nil;leaseKnown=false;selected=nil;leaseNotice=""; agentOverview=nil;goal="";poolGoal=""
        }
    }
    @MainActor private func launchPool(id:String,goal:String,minutes:Int,workMinutes:Int) async {
        guard !leaseBusy,connection.permits("cloud:native-manage"),agentOverview?.automaticRepository != nil,agentOverview?.pendingCreation==nil,leaseKnown,lease?.terminal != false else {
            leaseNotice="Cloud is busy or not ready. No launch sent.";return
        }
        leaseBusy=true
        leaseNotice="Submitting launch…"
        defer {leaseBusy=false}
        do {
            let response=try await connection.launchNativePool(id:id,goal:goal,minutes:minutes,workMinutes:workMinutes)
            if let response {lease=response;leaseKnown=true;leaseNotice="Runtime assigned. Awaiting worker heartbeat."}
            else {leaseKnown=false;leaseNotice="Creation request recorded. Waiting for GitHub inventory confirmation."}
            agentOverview=try? await connection.nativeAgentOverview()
        } catch {
            leaseKnown=false
            agentOverview=try? await connection.nativeAgentOverview()
            leaseNotice="Launch not confirmed. "+(agentOverview?.launchStage ?? error.localizedDescription)
        }
    }
    @MainActor private func refreshLease() async {
        guard !leaseBusy,connection.permits("mesh:read"),!Task.isCancelled else {return}
        leaseBusy=true
        defer {leaseBusy=false}
        do {
            lease=try await connection.nativeLease()
            leaseKnown=true
            agentOverview=try? await connection.nativeAgentOverview()
        }
        catch {leaseKnown=false;leaseNotice="Session observation unavailable; previous state is not current."}
    }
    @MainActor private func mutate(_ action:String,body:[String:Any]) async {
        guard !leaseBusy,connection.permits("cloud:native-manage") else {return}
        leaseBusy=true
        defer {leaseBusy=false}
        do {lease=try await connection.nativeLease(action:action,body:body);leaseKnown=true;leaseNotice="Request recorded; monitor observed state."}
        catch {leaseKnown=false;leaseNotice="Request outcome unknown. Refresh session before any retry."}
    }
    @MainActor private func refresh() async {
        guard !loading else {return}
        let id=UUID()
        requestID=id; loading=true; failed=false;result=nil;receivedAt=nil
        do {
            let value=try await connection.directCodespaces()
            guard requestID==id else {return}
            result=value;receivedAt=Date()
        } catch {
            guard requestID==id else {return}
            failed=true
        }
        loading=false
    }
}
