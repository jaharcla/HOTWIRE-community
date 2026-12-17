import Foundation
import Security
import CryptoKit

enum HotwireAPIError: LocalizedError {
    case unavailable, scope, invalidIdentifier
    var errorDescription: String? {
        switch self {
        case .unavailable: "This capability is unavailable on MIATA."
        case .scope: "The paired credential lacks the required permission."
        case .invalidIdentifier: "MIATA returned an invalid identifier."
        }
    }
}

extension HotwireConnection {
    func nativeLease(action:String?=nil,body:[String:Any]?=nil) async throws -> DirectCodespaceLease? {
        guard permits("mesh:read"),action==nil || (permits("cloud:native-manage") && ["start","stop"].contains(action ?? "")) else {throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/native-lease"+(action.map{"/"+$0} ?? ""),body:body)
        guard signature==capabilitySignature,permits("mesh:read"),data.count<=16384 else {throw HotwireAPIError.unavailable}
        let envelope=try JSONDecoder().decode(DirectLeaseEnvelope.self,from:data)
        guard envelope.lease?.valid ?? (action==nil) else {throw HotwireAPIError.unavailable}
        return envelope.lease
    }

    func launchNativePool(id:String,goal:String,minutes:Int,workMinutes:Int) async throws -> DirectCodespaceLease? {
        guard permits("mesh:read"),permits("cloud:native-manage"),
              UUID(uuidString:id) != nil,(1...30).contains(minutes),(1...minutes).contains(workMinutes),
              !goal.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,goal.utf8.count<=2048 else {throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/native-pool/launch",body:["id":id,"goal":goal,"minutes":minutes,"workMinutes":workMinutes])
        guard signature==capabilitySignature,permits("mesh:read"),data.count<=16384 else {throw HotwireAPIError.unavailable}
        let envelope=try JSONDecoder().decode(DirectLeaseEnvelope.self,from:data)
        if let lease=envelope.lease {guard lease.valid,lease.id==id else {throw HotwireAPIError.unavailable}}
        return envelope.lease
    }
    func nativeAgentOverview() async throws -> DirectAgentOverview {
        guard permits("mesh:read") else {throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/native-agent")
        guard signature==capabilitySignature,permits("mesh:read"),data.count<=16384 else {throw HotwireAPIError.unavailable}
        return try JSONDecoder().decode(DirectAgentOverview.self,from:data)
    }
    func directCodespaces() async throws -> DirectCodespacesInventory {
        guard permits("mesh:read") else {throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/native-codespaces")
        guard signature==capabilitySignature,permits("mesh:read"),data.count<=262144 else {throw HotwireAPIError.unavailable}
        let result=try JSONDecoder().decode(DirectCodespacesInventory.self,from:data)
        guard result.valid else {throw HotwireAPIError.unavailable}
        return result
    }

    func supports(_ resource: String) -> Bool {
        paired && capabilities?.resources.contains(resource) == true
    }

    func permits(_ scope: String) -> Bool {
        paired && capabilities?.scopes.contains(scope) == true
    }

    private func identifier(_ value: String) throws -> String {
        guard !value.isEmpty, value.count <= 160,
              value.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_." )).contains($0) }),
              value != ".", value != ".." else { throw HotwireAPIError.invalidIdentifier }
        return value
    }

    func planCloudStop(source:String,name:String) async throws -> HotwirePlan {
        guard permits("cloud:stop"),permits("runs:plan"),permits("mesh:read") else {throw HotwireAPIError.scope}
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/cloud/"+(try identifier(source))+"/stop-plan",body:["name":name])
        guard signature==capabilitySignature,permits("cloud:stop") else {throw HotwireAPIError.scope}
        return try JSONDecoder().decode(HotwirePlan.self,from:data)
    }

    func cloudJob(source:String,job:String) async throws -> CloudInventoryJob {
        guard permits("mesh:read") else {throw HotwireAPIError.scope}
        let path="v1/hotwire/cloud/"+(try identifier(source))+"/jobs/"+(try identifier(job))
        let signature=capabilitySignature
        let result=try JSONDecoder().decode(CloudInventoryJob.self,from:await request(path))
        guard signature==capabilitySignature,permits("mesh:read"),result.matches(source:source,job:job) else {
            throw HotwireAPIError.scope
        }
        return result
    }

    func resource(_ name: String, id: String? = nil) async throws -> HotwireResource {
        guard supports(name) else { throw HotwireAPIError.unavailable }
        var path = "v1/hotwire/resources/" + (try identifier(name))
        if let id { path += "/" + (try identifier(id)) }
        let signature=capabilitySignature
        let data=try await request(path)
        try Task.checkCancellation()
        guard signature == capabilitySignature, supports(name) else { throw HotwireAPIError.scope }
        return try JSONDecoder().decode(HotwireResource.self,from:data)
    }

    @discardableResult
    func perform(_ action: HotwireAction, item: String? = nil, fields: [String:String] = [:]) async throws -> Data {
        guard permits(action.scope) else { throw HotwireAPIError.scope }
        var body: [String:Any] = ["fields":fields]
        if let item { body["itemId"] = item }
        return try await request("v1/hotwire/actions/" + (try identifier(action.id)), body:body)
    }

    func propose(goal: String, boundaries: [String:String]) async throws -> HotwirePlan {
        guard permits("runs:plan") else { throw HotwireAPIError.scope }
        let data = try await request("v1/hotwire/plans", body:["goal":goal,"boundaries":boundaries])
        return try JSONDecoder().decode(HotwirePlan.self, from:data)
    }

    func launch(plan: String, boundaries: [String:String], idempotencyKey: String) async throws -> HotwireRun {
        guard permits("runs:launch") else { throw HotwireAPIError.scope }
        let data = try await request("v1/hotwire/runs", body:["planId":plan,"boundaries":boundaries,"idempotencyKey":idempotencyKey])
        return try JSONDecoder().decode(HotwireRun.self, from:data)
    }

    func planTransfer(source:String,sourcePath:String,destination:String,destinationPath:String,mode:String) async throws -> HotwirePlan {
        guard permits("storage:write"), permits("runs:plan"), ["copy","move"].contains(mode) else { throw HotwireAPIError.scope }
        func valid(_ path:String) -> Bool {
            !path.isEmpty && !path.hasPrefix("/") && !path.contains("\\") &&
            !path.split(separator:"/").contains(where:{ $0 == "." || $0 == ".." })
        }
        guard valid(sourcePath), valid(destinationPath) else { throw HotwireAPIError.invalidIdentifier }
        let boundaries=["cost":"0","minutes":"1","workers":"1","approval":"ask","context":"storage-transfer"]
        let transfer=["source":source,"sourcePath":sourcePath,"destination":destination,"destinationPath":destinationPath,"mode":mode]
        let data=try await request("v1/hotwire/storage/transfers/plan",body:["transfer":transfer,"boundaries":boundaries])
        return try JSONDecoder().decode(HotwirePlan.self,from:data)
    }

    func artifact(run:String,name:String) async throws -> URL {
        guard permits("runs:read"), let token=controlKey() else { throw HotwireAPIError.scope }
        let runID=try identifier(run)
        let filename=try identifier(name)
        let url=URL(string: HotwirePublicConfiguration.origin + "/v1/hotwire/runs/")!
            .appendingPathComponent(runID).appendingPathComponent("artifacts").appendingPathComponent(filename)
        var request=URLRequest(url:url)
        request.timeoutInterval=60
        request.setValue("Bearer " + token,forHTTPHeaderField:"Authorization")
        let (bytes,response)=try await HotwireTransport.session.bytes(for:request)
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),
              response.expectedContentLength <= 16_777_216 else { throw URLError(.badServerResponse) }
        var data=Data()
        for try await byte in bytes {
            guard data.count < 16_777_216 else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let file=folder.appendingPathComponent(filename)
        try data.write(to:file,options:[.atomic,.completeFileProtection])
        return file
    }

    func storageRead(source:String,path:String) async throws -> URL {
        guard permits("storage:read"), !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"),
              !path.split(separator:"/").contains(where:{ $0 == "." || $0 == ".." }) else { throw HotwireAPIError.scope }
        let action=HotwireAction(id:"storage-read",title:"Read file",scope:"storage:read",confirmation:"",fields:nil)
        let data=try await perform(action,item:source,fields:["path":path])
        let job=try JSONDecoder().decode(StorageReadJob.self,from:data)
        let id=try identifier(job.jobId)
        for _ in 0..<60 {
            try Task.checkCancellation()
            let status=try JSONDecoder().decode(StorageReadStatus.self,from:await request("v1/hotwire/storage/jobs/" + id))
            if status.status == "failed" || status.status == "cancelled" { throw HotwireAPIError.unavailable }
            if status.status == "succeeded" {
                guard let metadata=status.artifacts?.first(where:{ $0.name == "download.bin" }) ?? status.artifact ?? status.metadata ?? status.rootMetadata,
                      metadata.bytes <= 1_048_576, metadata.bytes >= 0 else {
                    throw NSError(domain:"HOTWIRE storage",code:1,userInfo:[NSLocalizedDescriptionKey:"Storage artifact metadata missing or outside the size limit."])
                }
                var req=URLRequest(url:URL(string: HotwirePublicConfiguration.origin + "/v1/hotwire/storage/jobs/\(id)/artifacts/download.bin")!)
                guard let token=controlKey() else { throw URLError(.userAuthenticationRequired) }
                req.setValue("Bearer " + token,forHTTPHeaderField:"Authorization")
                req.timeoutInterval=60
                let (stream,response)=try await HotwireTransport.session.bytes(for:req)
                guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),
                      response.expectedContentLength <= 1_048_576 else {
                    throw NSError(domain:"HOTWIRE storage",code:2,userInfo:[NSLocalizedDescriptionKey:"Storage download HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0), length \(response.expectedContentLength)."])
                }
                var bytes=Data()
                for try await byte in stream {
                    guard bytes.count < 1_048_576 else { throw URLError(.dataLengthExceedsMaximum) }
                    bytes.append(byte)
                }
                let hash=SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
                guard bytes.count == metadata.bytes, hash == metadata.sha256.lowercased() else { throw URLError(.cannotDecodeContentData) }
                let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
                let name=(path as NSString).lastPathComponent
                let file=folder.appendingPathComponent(name.isEmpty ? "download.bin" : name)
                try bytes.write(to:file,options:[.atomic,.completeFileProtection])
                return file
            }
            try await Task.sleep(nanoseconds:1_000_000_000)
        }
        throw URLError(.timedOut)
    }

    func events(run: String, after: String?, connected: @MainActor () -> Void = {}, receive: @MainActor (HotwireEvent) throws -> Void) async throws {
        guard permits("runs:read") else { throw HotwireAPIError.scope }
        let id = try identifier(run)
        let url = URL(string: HotwirePublicConfiguration.origin + "/v1/hotwire/runs/\(id)/events")!
        guard let token = controlKey() else { throw URLError(.userAuthenticationRequired) }
        var req = URLRequest(url:url)
        req.setValue("Bearer " + token, forHTTPHeaderField:"Authorization")
        req.setValue("application/x-ndjson", forHTTPHeaderField:"Accept")
        if let after { req.setValue(try identifier(after), forHTTPHeaderField:"Last-Event-ID") }
        req.timeoutInterval=120
        let signature=capabilitySignature
        let (bytes, response) = try await HotwireTransport.session.bytes(for:req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        guard signature==capabilitySignature,permits("runs:read") else { throw HotwireAPIError.scope }
        connected()
        var line=Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            if byte==10 {
                guard signature==capabilitySignature,permits("runs:read") else { throw HotwireAPIError.scope }
                if line.last==13 { line.removeLast() }
                if !line.isEmpty {
                    let event=try JSONDecoder().decode(HotwireEvent.self,from:line)
                    guard event.runId==run else { throw URLError(.cannotParseResponse) }
                    try receive(event)
                }
                line.removeAll(keepingCapacity:true)
            } else {
                guard line.count<262144 else { throw URLError(.dataLengthExceedsMaximum) }
                line.append(byte)
            }
        }
        guard line.isEmpty else { throw URLError(.cannotParseResponse) }

    }
}

private struct StorageReadJob: Decodable { let jobId:String }
private struct StorageReadMetadata: Decodable {
    let name:String?
    let bytes:Int
    let sha256:String
}
private struct StorageReadStatus: Decodable {
    let status:String
    let artifacts:[StorageReadMetadata]?
    let artifact:StorageReadMetadata?
    let metadata:StorageReadMetadata?
    let name:String?
    let bytes:Int?
    let sha256:String?
    var rootMetadata:StorageReadMetadata? {
        guard let bytes, let sha256 else { return nil }
        return StorageReadMetadata(name:name,bytes:bytes,sha256:sha256)
    }
}

extension HotwireConnection {
    func mcpReview() async throws -> MCPReviewSnapshot {
        guard permits("mcp:read") else { throw HotwireAPIError.scope }
        let signature=capabilitySignature
        let data=try await request("v1/hotwire/mcp/review")
        try Task.checkCancellation()
        guard signature==capabilitySignature,permits("mcp:read") else { throw HotwireAPIError.scope }
        let result=try JSONDecoder().decode(MCPReviewSnapshot.self,from:data)
        guard result.valid else { throw URLError(.badServerResponse) }
        return result
    }

    func approveMCPReview(server:MCPReviewServer,item:MCPReviewItem) async throws {
        guard permits("mcp:read"),permits("mcp:approve-schema"),
              server.enabled,!server.quarantined,item.valid,
              server.pending.contains(where:{$0.id==item.id}) else { throw HotwireAPIError.scope }
        let data=try await request("v1/hotwire/mcp/approve",body:["server":server.name,"tool":item.name,"fingerprint":item.fingerprint])
        let result=try JSONDecoder().decode([String:String].self,from:data)
        guard result["status"]=="approved" else { throw URLError(.badServerResponse) }
    }
}
