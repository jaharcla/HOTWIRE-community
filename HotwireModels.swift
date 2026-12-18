import Foundation

struct HotwireCapabilities: Decodable {
    let version: Int
    let scopes: [String]
    let resources: [String]
}

struct HotwireValue: Codable, Identifiable, Hashable {
    var id: String { label }
    let label: String
    let value: String
}

struct HotwireItem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let status: String?
    let symbol: String?
    let destination: String?
    let actions: [HotwireAction]?
    let text: String?
    let depth: Int?
}

struct HotwireAction: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let scope: String
    let confirmation: String
    let fields: [HotwireField]?
}

struct HotwireField: Codable, Identifiable, Hashable {
    let id: String
    let label: String
    let value: String?
    let required: Bool?
    let choices: [String]?
}

struct HotwireSection: Codable, Identifiable {
    let id: String
    let title: String
    let items: [HotwireItem]
}

struct HotwireResource: Codable {
    let title: String?
    let subtitle: String?
    let summary: String?
    let values: [HotwireValue]?
    let sections: [HotwireSection]
    let actions: [HotwireAction]?
    let text: String?
    let status: String?
    let progress: HotwireProgress?
    let quotas: [HotwireQuota]?
    let previewBase64: String?
    let goal: String?
    let boundaries: [String:String]?
}

extension HotwireResource {
    func availableActions(for id:String?) -> [HotwireAction] {
        var result=actions ?? []
        if let id {
            let items=sections.flatMap(\.items)
            let matched=items.filter { $0.id == id }
            result += matched.flatMap { $0.actions ?? [] }
        }
        var seen=Set<String>()
        return result.filter { seen.insert($0.id).inserted }
    }
}

struct HotwireProgress: Codable {
    let completed: Int
    let total: Int
}

struct HotwireQuota: Codable, Identifiable {
    var id: String { label }
    let label: String
    let remaining: Double?
    let detail: String
}

struct HotwirePlan: Codable, Hashable {
    let id: String
    let summary: String
    let steps: [HotwireItem]
    let expiresAt: String
    let goal: String?
    let boundaries: [String:String]?
}

struct HotwireRun: Codable {
    let id: String
    let status: String
    let resource: HotwireResource?
}

struct HotwireEvent: Codable {
    let id: String
    let runId: String
    let status: String
    let message: String
}


struct WorkspaceInspectionJob: Decodable { let jobId:String }
struct WorkspaceInspectionStatus: Decodable {
    let id:String
    let workspace:String
    let view:String
    let status:String
    let result:WorkspaceInspection?
}

struct WorkspaceInspection: Decodable {
    struct Entry: Decodable {
        let path:String
        let directory:Bool
    }
    let jobId:String?
    let revision:String?
    let paths:[String]?
    let diff:String?
    let truncated:Bool?
    let entries:[Entry]?
    let path:String?
    let text:String?

    static func payload(_ resource:HotwireResource) -> String? {
        ([resource.text] + resource.sections.flatMap(\.items).map(\.text)).compactMap { $0 }
            .first { decode($0) != nil }
    }
    static func decode(_ text:String) -> WorkspaceInspection? {
        guard let value=try? JSONDecoder().decode(Self.self,from:Data(text.utf8)),
              value.revision != nil || value.entries != nil || value.text != nil else { return nil }
        return value
    }
}


struct InferenceDiagnostics: Decodable {
    let storage: String
    let retention: Int
    let activeInference: Int
    let inferenceLimit: Int
    var storageLabel: String {
        switch storage {
        case "sqlite_wal": "SQLite storage healthy"
        case "sqlite_write_pending": "Storage write pending"
        case "memory_only": "Memory-only degraded storage"
        default: "Storage status unknown"
        }
    }
}

struct MCPReviewSnapshot: Decodable {
    let servers:[MCPReviewServer]
    let truncated:Bool
    let source:String
    var valid:Bool {
        source=="cached_discovery" && servers.count<=200 && Set(servers.map(\.name)).count==servers.count &&
        servers.allSatisfy { $0.pending.count<=100 && $0.pending.allSatisfy(\.valid) }
    }
}

struct MCPReviewServer: Decodable,Identifiable {
    var id:String { name }
    let name:String
    let enabled:Bool
    let quarantined:Bool
    let cacheCurrent:Bool
    let allowlisted:[String]
    let discovered:[String]
    let pending:[MCPReviewItem]

    func matches(_ query:String)->Bool {
        let words=query.split(whereSeparator:{$0.isWhitespace}).map{String($0).lowercased()}
        let haystack=([name]+allowlisted+discovered+pending.map(\.name)).joined(separator:" ").lowercased()
        return words.allSatisfy{haystack.contains($0)}
    }
}

struct MCPReviewItem: Decodable,Identifiable {
    var id:String { name+":"+fingerprint }
    let name:String
    let previous:String
    let fingerprint:String
    let descriptor:String
    var valid:Bool {
        func hash(_ value:String)->Bool {
            value.utf8.count==64 && value.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}
        }
        return !name.isEmpty && hash(previous) && hash(fingerprint) && previous != fingerprint &&
            descriptor.utf8.count<=131072
    }
}

/// Display policy only; a reported node status does not confer execution permission.
enum MeshPresentation {
    enum Status:Equatable {
        case online,busy,offline,uncertain,unknown,stale,draining
        init(_ value:String?) {
            switch value?.lowercased() {
            case "online": self = .online
            case "busy": self = .busy
            case "draining": self = .draining
            case "offline": self = .offline
            case "degraded","cancellation_requested": self = .uncertain
            default: self = .unknown
            }
        }
        init(_ value:String?,receivedAt:Date?,now:Date) {
            guard MeshPresentation.fresh(receivedAt:receivedAt,now:now) else { self = .stale; return }
            self.init(value)
        }
        var label:String {
            switch self {
            case .stale: "Stale"
            case .online: "Online"
            case .busy: "Busy"
            case .draining: "Draining"
            case .offline: "Offline"
            case .uncertain: "Needs attention"
            case .unknown: "Unknown"
            }
        }
        var reachable:Bool { self == .online || self == .busy }
    }
    static func fresh(receivedAt:Date?,now:Date)->Bool {
        guard let receivedAt else { return false }
        return (0..<120).contains(now.timeIntervalSince(receivedAt))
    }
    static func nodes(_ items:[HotwireItem])->[HotwireItem] {
        var seen=Set<String>()
        return items.filter{ !$0.id.hasPrefix("cloud.") && seen.insert($0.id).inserted }
    }
    static func capacity(total:String?,available:String?)->(fraction:Double,description:String)? {
        guard let total,let available,let t=UInt64(total),let a=UInt64(available),t>0,a<=t else { return nil }
        let formatter=ByteCountFormatter()
        formatter.countStyle = .memory
        guard t<=UInt64(Int64.max) else { return nil }
        return (Double(a)/Double(t),formatter.string(fromByteCount:Int64(a))+" free of "+formatter.string(fromByteCount:Int64(t)))
    }
    static func percentage(_ value:String?)->Double? {
        guard let value,value.hasSuffix("%"),let p=Double(value.dropLast()),p.isFinite,(0...100).contains(p) else { return nil }
        return p/100
    }
}

enum RunStreamState:String {
    case connecting="Connecting", receiving="Event stream open", reconnecting="Reconnecting", ended="Stream ended", paused="Not connected"
}

struct RunEventHistory {
    let runID:String
    private(set) var events:[HotwireEvent]=[]
    private(set) var cursor:Int=0
    private(set) var omitted=0
    var lastEvent:String? { cursor>0 ? String(cursor):nil }
    static let terminal:Set<String>=["succeeded","failed","cancelled","denied","expired","degraded","completed","canceled","stopped"]
    static func isTerminal(_ value:String?)->Bool { terminal.contains(value?.lowercased() ?? "") }

    enum Failure:Error { case invalidEvent, gap }
    mutating func append(_ event:HotwireEvent) throws {
        guard event.runId==runID,let index=Int(event.id),index>0,String(index)==event.id else { throw Failure.invalidEvent }
        if index<=cursor { return }
        guard index-cursor==1 else { throw Failure.gap }
        let message=String(event.message.prefix(4096))
        let safe=HotwireEvent(id:event.id,runId:event.runId,status:event.status,message:message == event.message ? message:message+"\n[Display truncated]")
        events.append(safe)
        cursor=index
        if events.count>200 { events.removeFirst(events.count-200);omitted=cursor-events.count }
    }
}

/// Immutable representation of exactly what the user reviewed.
struct ActionReview: Identifiable {
    let id=UUID()
    let action:HotwireAction
    let item:String?
    let fields:[String:String]
    let capabilitySignature:String
    var destructive:Bool {
        ["deny","cancel","recipe-delete","hunter-dismiss","workspace-remove","revoke","delete"].contains(action.id)
    }
    func canSubmit(signature:String,permitted:Bool,alreadySubmitted:Bool)->Bool {
        permitted && signature==capabilitySignature && !alreadySubmitted
    }
    static func redact(_ key:String,value:String)->String {
        let lower=key.lowercased()
        if ["token","secret","password","credential","apikey","api_key","authorization","bearer","privatekey","private_key"].contains(where:{lower.contains($0)}) {
            return "[Hidden credential]"
        }
        return value
    }
}

enum CloudInventoryPolicy {
    enum State:Equatable {
        case pending,reported(String),unavailable,unknown,stale
        init(_ status:String?,fresh:Bool) {
            guard fresh else {self = .stale;return}
            switch status?.lowercased() {
            case "queued","running":self = .pending
            case "offline","degraded","unavailable","failed":self = .unavailable
            case nil,"","unknown":self = .unknown
            default:self = .reported(status ?? "")
            }
        }
        var label:String {
            switch self {
            case .pending:"Checking inventory"
            case .unavailable:"Unavailable"
            case .unknown:"Not verified"
            case .stale:"Snapshot stale"
            case .reported(let value):value.replacingOccurrences(of:"_",with:" ").capitalized
            }
        }
    }
    static func sources(_ items:[HotwireItem])->[HotwireItem] {
        var seen=Set<String>()
        return items.filter{$0.id.hasPrefix("cloud.") && seen.insert($0.id).inserted}.sorted{$0.id<$1.id}
    }
    static func target(_ items:[HotwireItem],id:String)->HotwireItem? {
        sources(items).first{$0.id==id}
    }
    static func name(_ item:HotwireItem)->String {
        switch item.title.lowercased() {
        case "codespaces":"GitHub Codespaces"
        case "colab":"Google Colab"
        case "kaggle":"Kaggle"
        default:item.title
        }
    }
}

enum RunRoutePresentation {
    static func nodeOptions(_ items:[HotwireItem])->[String:String] {
        Dictionary(MeshPresentation.nodes(items).filter{
            MeshPresentation.Status($0.status).reachable
        }.map{($0.id,$0.title+" · "+MeshPresentation.Status($0.status).label)},uniquingKeysWith:{first,_ in first})
    }
    static func selectedLabel(_ id:String?)->String {
        guard let id,!id.isEmpty else {return "Automatic · eligible node ranking"}
        return "Fixed node · "+id
    }
}

struct CloudInventoryJob:Decodable {
    let jobId:String
    let sourceId:String
    let status:String
    let inventoryState:String?
    func matches(source:String,job:String)->Bool {sourceId==source && jobId==job}
    var terminal:Bool {["succeeded","failed","cancelled","degraded"].contains(status)}
    var summary:String {
        if status=="succeeded" {
            return inventoryState.map{"Inventory check completed. Reported state: "+$0} ?? "Inventory check completed without a provider state."
        }
        if terminal {return "Inventory job ended: "+status}
        return "Inventory job: "+status.replacingOccurrences(of:"_",with:" ")
    }
}

enum CloudLifecyclePresentation {
    static func metric(_ values:[HotwireValue]?,_ label:String)->String? {
        values?.first{$0.label==label}?.value
    }
    static func headline(status:String?,values:[HotwireValue]?)->String {
        if metric(values,"Lifecycle action")=="Stop Codespace",status=="succeeded" {
            return "Worker completed"
        }
        return status?.replacingOccurrences(of:"_",with:" ").capitalized ?? "Run status"
    }
    static func source(_ values:[HotwireValue]?)->String? {
        guard let source=metric(values,"Cloud source"),source.hasPrefix("cloud."),source.hasSuffix(".codespaces"),
              source.count<=180,source.utf8.allSatisfy({
                  (48...57).contains($0)||(65...90).contains($0)||(97...122).contains($0)||[45,46,95].contains($0)
              }) else {return nil}
        return source
    }
}

struct DirectCodespace:Decodable,Identifiable {
    let name:String
    let repository:String
    let state:String
    var id:String {name}
}
struct DirectCodespacesInventory:Decodable {
    let state:String
    let spaces:[DirectCodespace]
    let total:Int
    let truncated:Bool
    var valid:Bool {
        guard ["authenticated","unavailable"].contains(state),spaces.count<=100,total>=spaces.count,
              Set(spaces.map(\.name)).count==spaces.count,
              truncated == (total>spaces.count) else {return false}
        if state=="unavailable" {return spaces.isEmpty && total==0}
        return spaces.allSatisfy { !$0.name.isEmpty && $0.name.utf8.count<=160 &&
            !$0.repository.isEmpty && $0.repository.utf8.count<=201 &&
            !$0.state.isEmpty && $0.state.utf8.count<=64 }
    }
}

struct DirectCodespaceLease:Decodable,Identifiable {
    let id:String
    let name:String
    let repository:String
    let expiresAt:Date
    let state:String
    let observedState:String?
    let observedAt:Date?
    let startAccepted:Bool
    let stopAttempted:Bool
    let workMinutes:Int?
    let executionStartedAt:Date?
    let executionExpiresAt:Date?
    var terminal:Bool {state=="shutdown-observed"}
    var valid:Bool {UUID(uuidString:id) != nil && !name.isEmpty && name.utf8.count<=160 &&
        !repository.isEmpty && repository.utf8.count<=201 &&
        ["start-requested","start-unconfirmed","starting","workspace-available","stop-requested","stop-unconfirmed","observation-unavailable","shutdown-observed"].contains(state)}
}
struct DirectLeaseEnvelope:Decodable {
    let lease:DirectCodespaceLease?
}

struct DirectAgentStatus:Decodable {
    let phase:String
    let events:Int
    let requests:Int
    let heartbeat:Double?
    let exitCode:Int?
    let waitingWorkerPoll:Double?
    let nativeRunID:UUID?
    let executorProtocol:Int?
}

enum NativeAgentPhase: Equatable {
    case running, waiting, blocked, stalled, recovering, interrupted, completed, failed
    case reported(String)

    init(_ value:String) {
        switch value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased().replacingOccurrences(of:"_",with:"-") {
        case "running": self = .running
        case "waiting", "queued": self = .waiting
        case "blocked": self = .blocked
        case "stalled": self = .stalled
        case "recovering": self = .recovering
        case "interrupted": self = .interrupted
        case "complete", "completed": self = .completed
        case "failed": self = .failed
        default: self = .reported(value)
        }
    }

    var label:String {
        switch self {
        case .running: return "Running"
        case .waiting: return "Waiting"
        case .blocked: return "Needs attention"
        case .stalled: return "Stalled"
        case .recovering: return "Recovering"
        case .interrupted: return "Paused"
        case .completed: return "Completed"
        case .failed: return "Failed"
        case .reported(let value):
            let trimmed=value.trimmingCharacters(in:.whitespacesAndNewlines)
            return trimmed.isEmpty ? "Unknown" : trimmed.replacingOccurrences(of:"-",with:" ").replacingOccurrences(of:"_",with:" ").capitalized
        }
    }

    var symbol:String {
        switch self {
        case .running: "terminal"
        case .waiting: "hourglass"
        case .blocked, .stalled, .failed: "exclamationmark.triangle"
        case .recovering: "arrow.triangle.2.circlepath"
        case .interrupted: "pause.circle"
        case .completed: "checkmark.circle"
        case .reported: "terminal"
        }
    }

    var needsAttention:Bool {
        switch self {
        case .blocked, .stalled, .failed: true
        default: false
        }
    }

    var guidance:String? {
        switch self {
        case .blocked: "Checkpoint preserved. Review the run before starting another attempt."
        case .stalled: "MIATA reports this task as stalled. Refresh its run details before retrying or redirecting."
        case .recovering: "MIATA reports recovery in progress. Wait for the run state to update before taking another action."
        case .interrupted: "Task paused. Use the run's explicit resume action after reviewing its state."
        case .failed: "Process exited; a result is not verified. Review the run before retrying."
        default: nil
        }
    }
}

enum NativeRunRecoveryPolicy {
    static func canResume(_ observation:NativeRunRecoveryObservation?,for runID:UUID?)->Bool {
        guard let observation,let runID,observation.runID==runID else {return false}
        return observation.isFresh && observation.status.lowercased()=="interrupted"
    }
}

struct NativeRunRecoveryObservation:Equatable {
    let runID:UUID
    let status:String
    let isFresh:Bool
}

struct NativeAgentContactObservation: Equatable,Identifiable {
    enum Kind:String,Equatable {
        case heartbeat, waitingWorkerPoll
        var label:String {
            switch self {
            case .heartbeat: "Last authenticated heartbeat"
            case .waitingWorkerPoll: "Last waiting-worker poll"
            }
        }
    }
    var id:String {kind.rawValue}
    let kind:Kind
    let timestamp:Date?

    static func resolve(heartbeat:Double?,waitingWorkerPoll:Double?) -> [NativeAgentContactObservation] {
        var result:[NativeAgentContactObservation]=[]
        if let heartbeat {
            result.append(NativeAgentContactObservation(kind:.heartbeat,
                timestamp:heartbeat.isFinite ? Date(timeIntervalSince1970:heartbeat):nil))
        }
        if let waitingWorkerPoll {
            result.append(NativeAgentContactObservation(kind:.waitingWorkerPoll,
                timestamp:waitingWorkerPoll.isFinite ? Date(timeIntervalSince1970:waitingWorkerPoll):nil))
        }
        return result.sorted {
            guard let left=$0.timestamp else {return false}
            guard let right=$1.timestamp else {return true}
            return left>right
        }
    }
}

struct DirectAgentOverview: Decodable {
    let enrolledName:String?
    let enrolledRepository:String?
    let automaticRepository:String?
    let pendingCreation:String?
    let pendingExpires:Double?
    let launchStage:String?
    let agent:DirectAgentStatus?
    func enrolled(_ target:DirectCodespace)->Bool {
        automaticRepository==target.repository || (enrolledName==target.name && enrolledRepository==target.repository)
    }
}
