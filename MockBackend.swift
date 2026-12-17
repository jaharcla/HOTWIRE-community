// MockBackend.swift - Testable backend contract fixtures

import Foundation

// MARK: - Backend Protocol (Demo boundary)

@MainActor
protocol HotWireBackend {
    func createRun(prompt: String, model: String, budget: Double) async throws -> RunResult
    func getLimits() async throws -> LimitsConfig
    func getApprovalSettings() async throws -> ApprovalConfig
    func updateApprovalSettings(_ config: ApprovalConfig) async throws
    func getRunDetail(id: String) async throws -> RunDetail
    func stopRun(id: String) async throws
    func getRunHistory() async throws -> [RunHistoryItem]
}

// MARK: - Data Models

struct RunResult: Codable, Sendable {
    let runId: String
    let status: String
    let createdAt: Date
}

struct LimitsConfig: Codable, Sendable {
    var tokenLimit: Int
    var timeLimit: Int
    var rateLimit: Int
    var costLimit: Double
}

struct ApprovalConfig: Codable, Sendable {
    var requester: String
    var costThreshold: Double
    var timeWindow: Int
    var policyNotes: String
}

struct RunDetail: Codable, Sendable {
    let runId: String
    let model: String
    let startTime: Date
    let duration: TimeInterval
    let output: String
    let status: RunStatus
    
    enum RunStatus: String, Codable {
        case running, completed, failed, stopped
    }
}

struct RunHistoryItem: Codable, Sendable, Identifiable {
    let id: String
    let runName: String
    let model: String
    let timestamp: String
    let status: String
}

// MARK: - Mock Implementation

@MainActor
class MockBackend: HotWireBackend {
    static let shared = MockBackend()
    
    private var runCounter = 0
    private var limits = LimitsConfig(
        tokenLimit: 100000,
        timeLimit: 3600,
        rateLimit: 60,
        costLimit: 10.0
    )
    private var approval = ApprovalConfig(
        requester: "user@example.com",
        costThreshold: 5.0,
        timeWindow: 86400,
        policyNotes: "Auto-approve under threshold"
    )
    private var runs: [String: RunDetail] = [:]
    private var history: [RunHistoryItem] = []
    
    init() {
        // Seed with demo history
        history = [
            RunHistoryItem(id: "run-1", runName: "Analysis Task", model: "claude-3-5-sonnet", timestamp: "2h ago", status: "Completed"),
            RunHistoryItem(id: "run-2", runName: "Code Review", model: "claude-3-5-sonnet", timestamp: "5h ago", status: "Completed"),
            RunHistoryItem(id: "run-3", runName: "Debug Session", model: "claude-3-opus", timestamp: "1d ago", status: "Failed")
        ]
    }
    
    func createRun(prompt: String, model: String, budget: Double) async throws -> RunResult {
        runCounter += 1
        let runId = "run-\(runCounter)"
        
        let detail = RunDetail(
            runId: runId,
            model: model,
            startTime: Date(),
            duration: 0,
            output: "",
            status: .running
        )
        runs[runId] = detail
        
        return RunResult(runId: runId, status: "running", createdAt: Date())
    }
    
    func getLimits() async throws -> LimitsConfig {
        return limits
    }
    
    func getApprovalSettings() async throws -> ApprovalConfig {
        return approval
    }
    
    func updateApprovalSettings(_ config: ApprovalConfig) async throws {
        approval = config
    }
    
    func getRunDetail(id: String) async throws -> RunDetail {
        guard let detail = runs[id] else {
            throw BackendError.notFound
        }
        return detail
    }
    
    func stopRun(id: String) async throws {
        guard var detail = runs[id] else {
            throw BackendError.notFound
        }
        detail = RunDetail(
            runId: detail.runId,
            model: detail.model,
            startTime: detail.startTime,
            duration: Date().timeIntervalSince(detail.startTime),
            output: detail.output,
            status: .stopped
        )
        runs[id] = detail
    }
    
    func getRunHistory() async throws -> [RunHistoryItem] {
        return history
    }
}

enum BackendError: Error {
    case notFound
    case unauthorized
    case networkError
}
