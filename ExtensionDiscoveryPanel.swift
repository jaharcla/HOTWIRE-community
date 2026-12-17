import SwiftUI

/// MIATA performs federated discovery. HOTWIRE never connects to third-party MCPs itself.
struct ExtensionDiscoveryResponse:Decodable {
    let items:[ExtensionDiscoveryItem]
    let unavailable:[String]
}
struct ExtensionDiscoveryItem:Decodable,Identifiable {
    let id:String
    let name:String
    let kind:String
    let source:String
    let description:String
    let version:String?
    let endpoint:String?
    let transport:String?
    let auth:String?
    let url:String?
}
@MainActor
struct ExtensionDiscoveryPanel:View {
    @Bindable var connection:HotwireConnection
    @State private var query=""
    @State private var result:ExtensionDiscoveryResponse?
    @State private var busy=false
    @State private var message:String?
    @State private var searchEpoch=UUID()
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Extension catalogue").font(.title2.weight(.semibold))
            Text("Search MCPs and skills through MIATA. Install and authorize them on the MIATA device.").font(.footnote).foregroundStyle(Palette.muted)
            HStack {
                TextField("Search extensions",text:$query).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(10).background(Palette.surface,in:RoundedRectangle(cornerRadius:10))
                    .onSubmit { Task {await search()} }
                Button { Task {await search()} } label: { Image(systemName:"magnifyingglass").frame(width:40,height:40) }
                    .tint(Palette.orange).disabled(busy || !connection.permits("mcp:read") || query.trimmingCharacters(in:.whitespacesAndNewlines).count<2)
            }
            if !connection.permits("mcp:read") {Text("Enable MCP read access on MIATA.").font(.caption).foregroundStyle(Palette.muted)}
            if busy {ProgressView().frame(maxWidth:.infinity)}
            if let message {Text(message).font(.caption).foregroundStyle(Palette.muted)}
            if let result {
                if !result.unavailable.isEmpty {Text("Unavailable: "+result.unavailable.joined(separator:", ")).font(.caption).foregroundStyle(.orange)}
                if result.items.isEmpty {Text("No results.").font(.caption).foregroundStyle(Palette.muted)}
                ForEach(result.items) {item in
                    VStack(alignment:.leading,spacing:5) {
                        Text(item.name).font(.headline)
                        Text(item.kind+" · "+item.source+(item.version.map{" · "+$0} ?? "")).font(.caption).foregroundStyle(Palette.muted)
                        if !item.description.isEmpty {Text(item.description).font(.caption).lineLimit(3)}
                        if let endpoint=item.endpoint {Text(endpoint).font(.caption2).textSelection(.enabled)}
                        Text(item.kind=="Skill" ? "Review and install on MIATA" : (item.endpoint == nil ? "Requires node or other configuration" : "Available for remote enrollment")).font(.caption).foregroundStyle(Palette.muted)
                        if let raw=item.url,let url=URL(string:raw),url.scheme=="https" {Link("View publisher",destination:url).font(.caption).tint(Palette.orange)}
                    }.padding(10).frame(maxWidth:.infinity,alignment:.leading).background(Palette.surface,in:RoundedRectangle(cornerRadius:10))
                }
            }
        }
        .onChange(of:connection.permits("mcp:read")){_,allowed in
            if !allowed {searchEpoch=UUID();result=nil;busy=false;message=nil}
        }
    }
    private func search() async {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy,connection.permits("mcp:read"),q.count>=2 else{return}
        let epoch=UUID();searchEpoch=epoch;busy=true;message=nil;result=nil
        defer{if searchEpoch==epoch {busy=false}}
        do {
            let value=try await connection.extensionSearch(q)
            guard searchEpoch==epoch,connection.permits("mcp:read"),!Task.isCancelled else{return}
            result=value
        } catch {
            guard searchEpoch==epoch,!Task.isCancelled else{return}
            message="Catalogue unavailable: "+error.localizedDescription
        }
    }
}
extension HotwireConnection {
    func extensionSearch(_ query:String) async throws -> ExtensionDiscoveryResponse {
        guard permits("mcp:read"),query.count>=2,query.utf8.count<=480 else{throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/extensions/search",body:["query":query])
        guard signature==capabilitySignature,permits("mcp:read") else{throw HotwireAPIError.scope}
        return try JSONDecoder().decode(ExtensionDiscoveryResponse.self,from:data)
    }
}
