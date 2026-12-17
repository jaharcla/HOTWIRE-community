#if DEBUG
import Foundation
import UIKit
import CryptoKit

@MainActor
enum HotwireIntegrationCheck {
    private static func persist(_ report:[String:Any]) {
        let output=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("hotwire-verification.json")
        if let data=try? JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]) {
            try? data.write(to:output,options:.atomic)
        }
    }

    static func runIfRequested(_ connection:HotwireConnection) async {
        let args=ProcessInfo.processInfo.arguments
        guard args.contains("--hotwire-check") else { return }
        var report: [String:Any] = ["paired":connection.paired]
        report["completed"]=false
        persist(report)
        if let manifest=connection.capabilities {
            report["version"]=manifest.version
            report["scopes"]=manifest.scopes.sorted()
            report["resources"]=manifest.resources.sorted()
            var checks: [String:Any] = [:]
            for name in ["telemetry","models","agents","workspaces","runs","approvals","permissions","limits","mesh","node-paths","storage","recipes","automations","hunter"]
                where connection.supports(name) {
                do {
                    let result=try await connection.resource(name)
                    checks[name]=["ok":true,"sections":result.sections.count,
                                  "items":result.sections.reduce(0) { $0 + $1.items.count }] as [String:Any]
                } catch {
                    checks[name]=["ok":false,"error":error.localizedDescription] as [String:Any]
                }
            }
            report["checks"]=checks
        } else {
            report["error"]=connection.controlError ?? connection.lastError ?? "Control credential not enrolled"
        }
        if let index=args.firstIndex(of:"--hotwire-inspect"), args.indices.contains(index+1) {
            let id=args[index+1]
            var inspection:[String:Any]=[:]
            for name in ["approvals","runs"] {
                do {
                    let value=try await connection.resource(name,id:id)
                    func actions(_ list:[HotwireAction]?) -> [[String:String]] {
                        (list ?? []).map { ["id":$0.id,"scope":$0.scope] }
                    }
                    inspection[name]=["actions":actions(value.actions),"status":value.status ?? "",
                        "sections":value.sections.map { section in
                            ["id":section.id,"items":section.items.map { item in
                                ["id":item.id,"actions":actions(item.actions)] as [String:Any]
                            }] as [String:Any]
                        }] as [String:Any]
                } catch { inspection[name]=["error":error.localizedDescription] }
            }
            report["inspection"]=inspection
        }
        if args.contains("--hotwire-check-artifact") {
            report["artifactCheck"]=await verifyArtifact(connection)
        }
        if args.contains("--hotwire-check-cloud") {
            var result:[String:Any]=[:]
            do {
                let mesh=try await connection.resource("mesh")
                let items=mesh.sections.flatMap(\.items).filter { $0.id.hasPrefix("cloud.") }
                result["items"]=items.map { ["id":$0.id,"status":$0.status ?? "unknown"] }
                let provider=args.contains("--hotwire-check-cloud-colab") ? "colab" : "codespaces"
                if let item=items.first(where:{ $0.id.hasSuffix("." + provider) && $0.actions?.contains(where:{ $0.id == "cloud-refresh" && connection.permits($0.scope) }) == true }),
                   let action=item.actions?.first(where:{ $0.id == "cloud-refresh" }) {
                    let data=try await connection.perform(action,item:item.id)
                    let reply=try JSONSerialization.jsonObject(with:data) as? [String:Any]
                    result["accepted"]=reply?["jobId"] is String
                    for _ in 0..<15 {
                        try await Task.sleep(nanoseconds:2_000_000_000)
                        let updated=try await connection.resource("mesh").sections.flatMap(\.items).filter { $0.id.hasPrefix("cloud.") }
                        result["latest"]=updated.map { ["id":$0.id,"status":$0.status ?? "unknown"] }
                        if !updated.contains(where:{ ["queued","running"].contains($0.status ?? "") }) { break }
                    }
                }
            } catch { result["error"]=error.localizedDescription }
            report["cloudCheck"]=result
        }
        if args.contains("--hotwire-check-storage") {
            do {
                let file=try await connection.storageRead(source:"msi-raider.hotwire-sandbox",path:"miata-read-check-7321b946220e.txt")
                let bytes=try Data(contentsOf:file)
                let hash=SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
                report["storageCheck"]=["ok":bytes == Data("MIATA storage verification\n".utf8),"bytes":bytes.count,"sha256":hash] as [String:Any]
                try? FileManager.default.removeItem(at:file)
            } catch { report["storageCheck"]=["ok":false,"error":error.localizedDescription] }
        }
        if args.contains("--hotwire-check-wsl-storage") {
            do {
                let sources=try await connection.resource("storage").sections.flatMap(\.items)
                let id="msi-raider.wsl-miata"
                guard sources.contains(where:{ $0.id == id }) else { throw HotwireAPIError.unavailable }
                let action=HotwireAction(id:"storage-browse",title:"Browse",scope:"storage:read",confirmation:"",fields:nil)
                let response=try await connection.perform(action,item:id)
                let job=try JSONDecoder().decode(IntegrationStorageJob.self,from:response)
                var result:[String:Any]=["found":true,"completed":false]
                for _ in 0..<30 {
                    try await Task.sleep(nanoseconds:1_000_000_000)
                    let detail=try await connection.resource("storage",id:id)
                    if let text=detail.text, let listing=try? JSONDecoder().decode(IntegrationStorageListing.self,from:Data(text.utf8)),
                       listing.jobId == job.jobId {
                        result["completed"]=true; result["entries"]=listing.entries.count
                        break
                    }
                }
                report["wslStorageCheck"]=result
            } catch { report["wslStorageCheck"]=["completed":false,"error":error.localizedDescription] as [String:Any] }
        }
        if let index=args.firstIndex(of:"--hotwire-check-workspace"), args.indices.contains(index+1) {
            report["workspaceCheck"]=await checkWorkspace(connection,id:args[index+1])
            persist(report)
        }
        if args.contains("--hotwire-check-run") {
            report["runCheck"]=await verifyRun(connection)
        }
        report["completed"]=true
        persist(report)
    }

    private static func checkWorkspace(_ connection:HotwireConnection,id:String) async -> [String:Any] {
        var result:[String:Any]=[:]
        do {
            let list=try await connection.resource("workspaces")
            guard list.sections.flatMap(\.items).contains(where:{ $0.id == id }) else { throw HotwireAPIError.invalidIdentifier }
            for (view,scope) in [("files","work-files:read"),("changes","work-changes:read")] where connection.permits(scope) {
                do {
                    let action=HotwireAction(id:"workspace-inspect",title:"Inspect",scope:scope,confirmation:"",fields:nil)
                    let fields=view == "files" ? ["view":view,"path":""] : ["view":view]
                    let data=try await connection.perform(action,item:id,fields:fields)
                    let job=try JSONDecoder().decode(IntegrationWorkspaceJob.self,from:data)
                    guard UUID(uuidString:job.jobId) != nil else { throw HotwireAPIError.invalidIdentifier }
                    var outcome="timeout"
                    for _ in 0..<30 {
                        try await Task.sleep(nanoseconds:1_000_000_000)
                        let data=try await connection.request("v1/hotwire/workspace/jobs/" + job.jobId)
                        let response=try JSONDecoder().decode(IntegrationWorkspaceStatus.self,from:data)
                        guard response.id.caseInsensitiveCompare(job.jobId) == .orderedSame, response.workspace == id,
                              response.view == view else { throw URLError(.badServerResponse) }
                        if ["succeeded","failed","cancelled"].contains(response.status) { outcome=response.status; break }
                    }
                    result[view]=outcome
                } catch { result[view]=error.localizedDescription }
            }
            for (name,scope) in [("context","context:read"),("work-terminal","work-terminal:read"),("install-review","install-review:read")]
                where connection.permits(scope) {
                do { _ = try await connection.resource(name,id:id); result[name]="ok" }
                catch { result[name]=error.localizedDescription }
            }
            if connection.permits("runs:plan"), connection.permits("runs:select-route"), connection.permits("runs:select-policy") {
                let boundaries=["cost":"0","minutes":"1","workers":"1","approval":"ask","context":id,
                    "agent":"opencode","model":"codex/gpt-6-luna","tools":"read-only","contextPolicy":"none"]
                do {
                    let plan=try await connection.propose(goal:"Review the workspace without using tools or modifying files.",boundaries:boundaries)
                    result["plan"]=plan.boundaries == boundaries ? "verified" : "boundaries differ"
                } catch { result["plan"]=error.localizedDescription }
            }
        } catch { result["error"]=error.localizedDescription }
        return result
    }

    static func pendingApprovalIfRequested(_ connection:HotwireConnection) async -> String? {
        let args=ProcessInfo.processInfo.arguments
        guard args.contains("--hotwire-pending-check"), connection.permits("runs:plan"),
              connection.permits("runs:launch"), connection.permits("runs:cancel") else { return nil }
        do {
            let list=try await connection.resource("workspaces")
            guard list.sections.flatMap(\.items).contains(where:{ $0.id == "miata-sandbox" }) else { return nil }
            let limits=["cost":"0","minutes":"1","workers":"1","approval":"ask","context":"miata-sandbox"]
            let plan=try await connection.propose(goal:"Reply with READY only. Do not use tools, access the network, or modify files.",boundaries:limits)
            let run=try await connection.launch(plan:plan.id,boundaries:limits,idempotencyKey:UUID().uuidString)
            guard run.status == "pending_approval" else { return nil }
            UIApplication.shared.isIdleTimerDisabled=true
            Task {
                defer { UIApplication.shared.isIdleTimerDisabled=false }
                try? await Task.sleep(nanoseconds:60_000_000_000)
                let action=HotwireAction(id:"cancel",title:"Cancel",scope:"runs:cancel",confirmation:"Cancel verification",fields:nil)
                _ = try? await connection.perform(action,item:run.id)
            }
            return run.id
        } catch { return nil }
    }

    private static func verifyArtifact(_ connection:HotwireConnection) async -> [String:Any] {
        do {
            let runs=try await connection.resource("runs")
            for run in runs.sections.flatMap(\.items).prefix(20) {
                let detail=try await connection.resource("runs",id:run.id)
                for section in detail.sections where section.title.lowercased().contains("artifact") {
                    if let artifact=section.items.first(where:{ $0.id == "changes.zip" || $0.title == "changes.zip" }) {
                        let name=artifact.id == "changes.zip" ? artifact.id : artifact.title
                        let file=try await connection.artifact(run:run.id,name:name)
                        let size=(try FileManager.default.attributesOfItem(atPath:file.path)[.size] as? NSNumber)?.intValue ?? 0
                        return ["ok":true,"name":name,"bytes":size]
                    }
                }
            }
            return ["ok":false,"error":"No changes.zip artifact was listed"]
        } catch { return ["ok":false,"error":error.localizedDescription] }
    }

    private static func verifyRun(_ connection:HotwireConnection) async -> [String:Any] {
        var result:[String:Any]=[:]
        var runID:String?
        var stream:Task<Void,Never>?
        var terminal=false
        var eventCount=0
        var eventStatus=""
        do {
            let args=ProcessInfo.processInfo.arguments
            guard let index=args.firstIndex(of:"--hotwire-check-run"), args.indices.contains(index+1) else {
                throw HotwireAPIError.unavailable
            }
            let workspace=args[index+1]
            let list=try await connection.resource("workspaces")
            guard list.sections.flatMap(\.items).contains(where:{ $0.id == workspace }) else {
                throw HotwireAPIError.unavailable
            }
            let boundaries=["cost":"0","minutes":"1","workers":"1","approval":"ask","context":workspace]
            let plan=try await connection.propose(goal:"Reply with READY only. Do not use tools, access the network, or modify files.",
                boundaries:boundaries)
            result["planned"]=true
            let run=try await connection.launch(plan:plan.id,boundaries:boundaries,idempotencyKey:UUID().uuidString)
            runID=run.id
            result["runId"]=run.id
            result["launchStatus"]=run.status
            guard run.status == "pending_approval" else { throw HotwireAPIError.unavailable }
            let approval=try await connection.resource("approvals",id:run.id)
            let actions=approval.availableActions(for:run.id)
            result["approvalActions"]=actions.map { ["id":$0.id,"scope":$0.scope] }
            guard let action=actions.first(where:{ $0.id == "approve" }), connection.permits(action.scope) else {
                throw HotwireAPIError.scope
            }
            stream=Task {
                do {
                    try await connection.events(run:run.id,after:nil) { event in
                        eventCount += 1
                        eventStatus=event.status
                    }
                } catch { }
            }
            try await connection.perform(action,item:run.id)
            result["approved"]=true
            for _ in 0..<40 {
                if ["completed","succeeded","failed","cancelled","canceled","stopped"].contains(eventStatus.lowercased()) {
                    terminal=true; break
                }
                try await Task.sleep(nanoseconds:3_000_000_000)
            }
            result["terminalStatus"]=eventStatus
            result["events"]=eventCount
            if !terminal { result["timeout"]=true }
        } catch {
            result["error"]=error.localizedDescription
        }
        stream?.cancel()
        if let runID, !terminal {
            let cancel=HotwireAction(id:"cancel",title:"Cancel",scope:"runs:cancel",
                confirmation:"Cancel the verification run",fields:nil)
            do {
                try await connection.perform(cancel,item:runID)
                result["cancelRequested"]=true
            } catch { result["cancelError"]=error.localizedDescription }
        }
        return result
    }

}

private struct IntegrationStorageJob: Decodable { let jobId:String }
private struct IntegrationWorkspaceJob: Decodable { let jobId:String }
private struct IntegrationWorkspaceStatus: Decodable {
    let id:String
    let workspace:String
    let view:String
    let status:String
}
private struct IntegrationStorageListing: Decodable {
    let jobId:String?
    let entries:[StorageEntryMarker]
    struct StorageEntryMarker: Decodable {}
}
#endif
