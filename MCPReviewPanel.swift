import SwiftUI

@MainActor
struct MCPReviewPanel: View {
    @Bindable var connection:HotwireConnection
    @State private var snapshot:MCPReviewSnapshot?
    @State private var query=""
    @State private var error:String?
    @State private var notice:String?
    @State private var loading=false
    @State private var epoch=UUID()
    @State private var selected:Selection?
    @State private var confirming=false
    @State private var approving=false

    private struct Selection:Identifiable {
        let server:MCPReviewServer
        let item:MCPReviewItem
        var id:String { server.name+":"+item.id }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("MCPs & skills").font(.title2.weight(.semibold))
            if !connection.permits("mcp:read") {
                Text("Review access is not granted. Enable read-only review or exact-schema approval on the MIATA device.").font(.footnote).foregroundStyle(Palette.muted)
                Button("Refresh permissions") { Task { await connection.refresh() } }.tint(Palette.orange)
            } else {
                Text("Connected tools and permissions. Discovery does not execute tools.").font(.footnote).foregroundStyle(Palette.muted)
                HStack {
                    TextField("Find server or tool",text:$query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(10).background(Palette.surface,in:RoundedRectangle(cornerRadius:10))
                    Button { Task { await reload() } } label: {
                        Image(systemName:"arrow.clockwise").frame(width:40,height:40)
                    }.disabled(loading || approving).tint(Palette.orange).accessibilityLabel("Refresh MCP inventory")
                }
                if loading { ProgressView().frame(maxWidth:.infinity) }
                if let snapshot,!loading {
                    if snapshot.truncated { Text("Inventory limited by response size. Some records are omitted.").font(.footnote).foregroundStyle(.orange) }
                    let filtered=snapshot.servers.filter{$0.matches(query)}
                    if filtered.isEmpty { Text("No matching cached servers.").font(.footnote).foregroundStyle(Palette.muted) }
                    ForEach(filtered) { server in
                        VStack(alignment:.leading,spacing:8) {
                            Text(server.name).font(.headline)
                            Text(server.quarantined ? "Quarantined" : (!server.enabled ? "Disabled" : (server.cacheCurrent ? "Discovery verified" : "Discovery not verified")))
                                .font(.caption).foregroundStyle(Palette.muted)
                            DisclosureGroup("Approved tools ("+String(server.allowlisted.count)+")") {
                                ForEach(Array(server.allowlisted.enumerated()),id:\.offset) { entry in Text(entry.element).font(.caption).frame(maxWidth:.infinity,alignment:.leading) }
                            }
                            if server.cacheCurrent {
                                DisclosureGroup("Discovered approved tools ("+String(server.discovered.count)+")") {
                                    ForEach(Array(server.discovered.enumerated()),id:\.offset) { entry in Text(entry.element).font(.caption).frame(maxWidth:.infinity,alignment:.leading) }
                                }
                            }
                            ForEach(server.pending) { item in
                                Button {
                                    selected=Selection(server:server,item:item)
                                } label: {
                                    HStack {
                                        VStack(alignment:.leading,spacing:3) {
                                            Text(item.name).font(.subheadline.weight(.semibold))
                                            Text("Changed schema ? review required").font(.caption).foregroundStyle(Palette.orange)
                                        }
                                        Spacer()
                                        Image(systemName:"chevron.right").font(.caption)
                                    }.frame(maxWidth:.infinity,alignment:.leading)
                                }.buttonStyle(.plain).disabled(approving)
                            }
                        }.padding(14).hotwireDataSurface(radius:16)
                    }
                }
            }
            if let notice { Text(notice).font(.footnote).foregroundStyle(Palette.muted) }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .task(id:connection.capabilitySignature) { await reload() }
        .sheet(item:$selected) { selection in
            NavigationStack {
                ScrollView {
                    VStack(alignment:.leading,spacing:14) {
                        Text(selection.item.name).font(.title2.bold())
                        Text(selection.server.name).foregroundStyle(Palette.muted)
                        Text("Previously approved fingerprint").font(.caption.bold())
                        Text(selection.item.previous).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                        Text("New fingerprint").font(.caption.bold())
                        Text(selection.item.fingerprint).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                        Text("Current descriptor (untrusted server content)").font(.headline)
                        Text(selection.item.descriptor).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                        Text("Only approve a descriptor you have independently reviewed. MIATA revalidates the exact fingerprint before changing the pin.").font(.footnote).foregroundStyle(Palette.muted)
                        Button("Approve this exact schema") { confirming=true }
                            .buttonStyle(.borderedProminent).tint(Palette.orange)
                            .disabled(approving || !connection.permits("mcp:read") || !connection.permits("mcp:approve-schema") || !selection.server.enabled || selection.server.quarantined)
                        if !connection.permits("mcp:approve-schema") { Text("Read-only access. Approval must be enabled locally on MIATA.").font(.caption).foregroundStyle(Palette.muted) }
                        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                    }.padding()
                }
                .navigationTitle("Schema review").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Close") { selected=nil }.disabled(approving) } }
                .confirmationDialog("Approve this exact fingerprint?",isPresented:$confirming,titleVisibility:.visible) {
                    Button("Approve schema") { Task { await approve(selection) } }
                    Button("Cancel",role:.cancel) {}
                } message: { Text("This authorizes the changed descriptor, not a new server or tool allowlist.") }
            }.preferredColorScheme(.dark).interactiveDismissDisabled(approving)
        }
    }

    private func reload() async {
        let token=UUID();epoch=token
        snapshot=nil;selected=nil;error=nil
        guard connection.permits("mcp:read") else { loading=false;notice=nil;return }
        loading=true
        defer { if epoch==token { loading=false } }
        do {
            let result=try await connection.mcpReview()
            guard epoch==token,!Task.isCancelled else { return }
            snapshot=result
        } catch {
            if epoch==token && !Task.isCancelled { self.error=error.localizedDescription }
        }
    }

    private func approve(_ selection:Selection) async {
        guard !approving,connection.permits("mcp:read"),connection.permits("mcp:approve-schema"),
              selected?.id==selection.id else { return }
        approving=true;error=nil;notice=nil
        defer { approving=false }
        do {
            try await connection.approveMCPReview(server:selection.server,item:selection.item)
            selected=nil
            await reload()
            notice="Exact fingerprint approved. Discovery will refresh on the next gateway lookup."
        } catch {
            self.error="Approval not confirmed: "+error.localizedDescription+" Refresh and review again before retrying."
        }
    }
}
