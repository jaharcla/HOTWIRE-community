import SwiftUI
import QuickLook

private struct StorageJob: Decodable {
    let jobId: String
}

private struct StorageListing: Decodable {
    let jobId: String?
    let entries: [StorageEntry]
    let nextCursor: String?
}

private struct StorageEntry: Decodable {
    let name: String?
    let path: String?
    let type: String?
    let kind: String?
    let isDirectory: Bool?

    var directory: Bool {
        isDirectory == true || ["directory","dir","folder"].contains((type ?? kind ?? "").lowercased())
    }
}

struct StorageBrowserView: View {
    @Bindable var connection: HotwireConnection
    let open: (PageRoute) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var sources: [HotwireItem] = []
    @State private var source: HotwireItem?
    @State private var path = ""
    @State private var entries: [StorageEntry] = []
    @State private var cursor: String?
    @State private var busy = false
    @State private var error: String?
    @State private var task: Task<Void,Never>?
    @State private var preview: URL?
    @State private var canRead = false
    @State private var transfer: StorageTransferDraft?

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:11) {
                Button {
                    if source != nil {
                        task?.cancel()
                        source=nil; entries=[]; cursor=nil; path=""; error=nil; busy=false; canRead=false
                    } else { dismiss() }
                } label: {
                    Text(source == nil ? "Back" : "Sources").font(.system(size:15,weight:.medium)).foregroundStyle(Palette.orange)
                }.buttonStyle(.plain)
                Text(source?.title ?? "Storage").font(.system(size:35,weight:.bold))
                Text(source == nil ? "Registered read-only sources" : (path.isEmpty ? "Root" : path))
                    .font(.system(size:14)).foregroundStyle(Palette.muted)
                if source == nil {
                    sectionTitle("Sources")
                    ForEach(sources) { item in
                        Button {
                            source=item
                            browse(item,path:"",cursor:nil)
                        } label: {
                            ControlRow(title:item.title,subtitle:item.subtitle,icon:"cloud",status:item.status)
                                .background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                        }.buttonStyle(.plain)
                    }
                    if sources.isEmpty && !busy { footnote("No registered storage sources confirmed.") }
                } else if let source {
                    if !path.isEmpty {
                        secondary("Parent folder") {
                            let parent=path.split(separator:"/").dropLast().joined(separator:"/")
                            browse(source,path:parent,cursor:nil)
                        }
                    }
                    VStack(spacing:0) {
                        ForEach(Array(entries.enumerated()),id:\.offset) { _, entry in
                            let name=entry.name ?? entry.path ?? "Unnamed entry"
                            if entry.directory, let target=entry.path, validPath(target) {
                                Button { browse(source,path:target,cursor:nil) } label: {
                                    ControlRow(title:name,subtitle:"Directory",icon:"folder")
                                }.buttonStyle(.plain)
                            } else if let target=entry.path, validPath(target), !entry.directory {
                                HStack {
                                    if canRead {
                                        Button { read(source,path:target) } label: {
                                            ControlRow(title:name,subtitle:"Read file",icon:"folder")
                                        }.buttonStyle(.plain).disabled(busy)
                                    } else {
                                        ControlRow(title:name,subtitle:entry.type ?? entry.kind ?? "Entry",icon:"folder")
                                    }
                                    if connection.permits("storage:write"), connection.permits("runs:plan"), connection.permits("runs:launch") {
                                        Menu {
                                            Button("Copy") { transfer=StorageTransferDraft(source:source,path:target,mode:"copy") }
                                            Button("Move") { transfer=StorageTransferDraft(source:source,path:target,mode:"move") }
                                        } label: { Image(systemName:"ellipsis.circle").padding(10) }
                                    }
                                }
                            } else {
                                ControlRow(title:name,subtitle:entry.type ?? entry.kind ?? "Entry",icon:"folder")
                            }
                        }
                    }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
                    if let cursor {
                        secondary("Next page") { browse(source,path:path,cursor:cursor) }.disabled(busy)
                    }
                }
                if busy { ProgressView().padding(12) }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            }.padding(.horizontal,20).padding(.top,4).padding(.bottom,18)
        }
        .quickLookPreview($preview)
        .sheet(item:$transfer) { draft in
            StorageTransferView(connection:connection,draft:draft,sources:sources) { run in
                transfer=nil
                open(PageRoute(.runDetail,id:run))
                open(PageRoute(.approval,id:run))
            }
        }
        .task {
            do {
                let resource=try await connection.resource("storage")
                sources=resource.sections.flatMap(\.items)
            } catch { self.error=error.localizedDescription }
        }
        .onDisappear { task?.cancel() }
    }

    private func read(_ item:HotwireItem,path:String) {
        guard validPath(path) else { return }
        task?.cancel()
        task=Task {
            busy=true; error=nil
            defer { if !Task.isCancelled { busy=false } }
            do { preview=try await connection.storageRead(source:item.id,path:path) }
            catch { if !Task.isCancelled { self.error=error.localizedDescription } }
        }
    }

    private func validPath(_ value:String) -> Bool {
        !value.hasPrefix("/") && !value.contains("\\") &&
            !value.split(separator:"/").contains(where:{ $0 == "." || $0 == ".." })
    }

    private func browse(_ item:HotwireItem,path:String,cursor:String?) {
        guard validPath(path) else { return }
        task?.cancel()
        task=Task {
            busy=true; error=nil
            defer { if !Task.isCancelled { busy=false } }
            do {
                let detail=try await connection.resource("storage",id:item.id)
                canRead=detail.availableActions(for:item.id).contains { $0.id == "storage-read" && connection.permits($0.scope) }
                let previous=detail.text
                let action=HotwireAction(id:"storage-browse",title:"Browse",scope:"storage:read",
                    confirmation:"Browse registered storage",fields:nil)
                var fields: [String:String] = [:]
                if !path.isEmpty { fields["path"]=path }
                if let cursor { fields["cursor"]=cursor }
                let response=try await connection.perform(action,item:item.id,fields:fields)
                let job=try JSONDecoder().decode(StorageJob.self,from:response)
                for _ in 0..<60 {
                    try Task.checkCancellation()
                    let result=try await connection.resource("storage",id:item.id)
                    if let text=result.text, let listing=try? JSONDecoder().decode(StorageListing.self,from:Data(text.utf8)),
                       listing.jobId == job.jobId || (listing.jobId == nil && text != previous) {
                        self.path=path; entries=listing.entries; self.cursor=listing.nextCursor
                        return
                    }
                    try await Task.sleep(nanoseconds:1_000_000_000)
                }
                throw URLError(.timedOut)
            } catch {
                if !Task.isCancelled { self.error=error.localizedDescription }
            }
        }
    }
}

private struct StorageTransferDraft: Identifiable {
    let source:HotwireItem
    let path:String
    let mode:String
    var id:String { source.id + "/" + path + "/" + mode }
}

private struct StorageTransferView: View {
    @Bindable var connection:HotwireConnection
    let draft:StorageTransferDraft
    let sources:[HotwireItem]
    let onLaunch:(String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var destination=""
    @State private var path=""
    @State private var mode="copy"
    @State private var plan:HotwirePlan?
    @State private var busy=false
    @State private var error:String?
    @State private var key=UUID().uuidString

    private var destinations:[HotwireItem] {
        let node=draft.source.id.split(separator:".").first
        return sources.filter { $0.id.split(separator:".").first == node }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    AccentPanel {
                        Text(draft.path).font(.system(size:20,weight:.semibold))
                        footnote(draft.source.title)
                    }
                    Picker("Mode",selection:$mode) {
                        Text("Copy").tag("copy"); Text("Move").tag("move")
                    }.pickerStyle(.segmented).disabled(busy)
                    Picker("Destination",selection:$destination) {
                        ForEach(destinations) { Text($0.title).tag($0.id) }
                    }.disabled(busy)
                    TextField("Destination relative path",text:$path)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(15).background(Palette.surface,in:RoundedRectangle(cornerRadius:14))
                        .disabled(busy)
                    footnote("Existing files cannot be overwritten. Move requires source deletion permission.")
                    if let plan {
                        sectionTitle("Transfer plan")
                        AccentPanel {
                            Text(plan.summary).font(.system(size:18,weight:.semibold))
                            ForEach(plan.steps) { step in ControlRow(title:step.title,subtitle:step.subtitle,icon:"folder") }
                        }
                        primary("Request approval") { Task { await launch(plan) } }
                            .disabled(busy || plan.boundaries == nil)
                    } else {
                        primary("Review transfer") { Task { await propose() } }
                            .disabled(busy || destination.isEmpty || path.isEmpty)
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                }.padding(20)
            }
            .navigationTitle("Storage transfer")
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear { destination=draft.source.id; mode=draft.mode }
            .onChange(of:mode) { _, _ in plan=nil }
            .onChange(of:destination) { _, _ in plan=nil }
            .onChange(of:path) { _, _ in plan=nil }
        }.preferredColorScheme(.dark)
    }

    private func propose() async {
        busy=true; error=nil
        defer { busy=false }
        do {
            plan=try await connection.planTransfer(source:draft.source.id,sourcePath:draft.path,
                destination:destination,destinationPath:path,mode:mode)
            key=UUID().uuidString
        } catch { self.error=error.localizedDescription }
    }

    private func launch(_ plan:HotwirePlan) async {
        guard let boundaries=plan.boundaries else { return }
        busy=true; error=nil
        defer { busy=false }
        do {
            let run=try await connection.launch(plan:plan.id,boundaries:boundaries,idempotencyKey:key)
            onLaunch(run.id)
        } catch { self.error=error.localizedDescription }
    }
}
