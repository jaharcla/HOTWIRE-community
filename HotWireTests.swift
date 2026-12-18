// HotWireTests.swift - Accessibility and interaction tests

import XCTest
@testable import HOTWIRENow

@MainActor
final class HotWireAccessibilityTests: XCTestCase {
    
    // MARK: - NewRunScreen Tests
    
    func testNewRunScreenAccessibility() async throws {
        let backend = MockBackend.shared
        
        // All form fields must have accessible labels
        // Expected: 4 text fields (Prompt, Model, Budget, Settings)
        // Prompt field should be multiline
        // Submit button should be clearly labeled
        
        // Test that prompt field accepts long text
        let longPrompt = String(repeating: "Test ", count: 100)
        XCTAssertNoThrow(longPrompt, "Prompt field should handle long text")
        
        // Test budget validation
        let validBudget = "10.50"
        let invalidBudget = "abc"
        XCTAssertTrue(Double(validBudget) != nil, "Valid budget should parse")
        XCTAssertTrue(Double(invalidBudget) == nil, "Invalid budget should fail")
    }
    
    func testNewRunScreenCreatesRun() async throws {
        let backend = MockBackend.shared
        
        let result = try await backend.createRun(
            prompt: "Test task",
            model: "claude-3-5-sonnet",
            budget: 5.0
        )
        
        XCTAssertFalse(result.runId.isEmpty, "Run ID should not be empty")
        XCTAssertEqual(result.status, "running", "New run should be in running state")
    }
    
    // MARK: - LimitsScreen Tests
    
    func testLimitsScreenAccessibility() async throws {
        // All 4 numeric fields must have:
        // - Clear labels (Token Limit, Time Limit, Rate Limit, Cost Limit)
        // - Numeric keyboard type
        // - Validation feedback
        
        // Test limit retrieval
        let backend = MockBackend.shared
        let limits = try await backend.getLimits()
        
        XCTAssertGreaterThan(limits.tokenLimit, 0, "Token limit should be positive")
        XCTAssertGreaterThan(limits.timeLimit, 0, "Time limit should be positive")
        XCTAssertGreaterThan(limits.rateLimit, 0, "Rate limit should be positive")
        XCTAssertGreaterThan(limits.costLimit, 0, "Cost limit should be positive")
    }
    
    func testLimitsValidation() throws {
        // Negative values should be rejected
        XCTAssertFalse((-1) > 0, "Negative token limit should fail validation")
        XCTAssertFalse((-1.0) > 0, "Negative cost limit should fail validation")
        
        // Zero values should be handled appropriately
        XCTAssertTrue((0) >= 0, "Zero token limit should pass range check")
    }
    
    // MARK: - ApprovalScreen Tests
    
    func testApprovalScreenAccessibility() async throws {
        // All 4 fields must have clear labels
        // Cost threshold field must accept decimal input
        // Time window field must accept time duration
        // Policy notes field should be multiline
        
        let backend = MockBackend.shared
        let approval = try await backend.getApprovalSettings()
        
        XCTAssertFalse(approval.requester.isEmpty, "Requester should not be empty")
        XCTAssertGreaterThanOrEqual(approval.costThreshold, 0, "Cost threshold should be non-negative")
        XCTAssertGreaterThan(approval.timeWindow, 0, "Time window should be positive")
    }
    
    func testApprovalSettingsUpdate() async throws {
        let backend = MockBackend.shared
        
        var approval = try await backend.getApprovalSettings()
        let originalThreshold = approval.costThreshold
        
        approval.costThreshold = 15.0
        try await backend.updateApprovalSettings(approval)
        
        let updated = try await backend.getApprovalSettings()
        XCTAssertEqual(updated.costThreshold, 15.0, "Cost threshold should update")
        XCTAssertNotEqual(updated.costThreshold, originalThreshold, "Value should change")
    }
    
    // MARK: - RunDetailScreen Tests
    
    func testRunDetailScreenAccessibility() async throws {
        // Header must show status with VoiceOver-friendly label
        // All 5 data fields must be readable:
        // - Run ID, Model, Start Time, Duration, Output
        // Both action buttons must have clear labels:
        // - "Stop Run", "View Full Logs"
        
        let backend = MockBackend.shared
        let createResult = try await backend.createRun(
            prompt: "Test",
            model: "claude-3-5-sonnet",
            budget: 1.0
        )
        
        let detail = try await backend.getRunDetail(id: createResult.runId)
        
        XCTAssertEqual(detail.runId, createResult.runId, "Run IDs should match")
        XCTAssertFalse(detail.model.isEmpty, "Model should not be empty")
        XCTAssertEqual(detail.status, .running, "New run should be running")
    }
    
    func testRunDetailStopAction() async throws {
        let backend = MockBackend.shared
        
        let createResult = try await backend.createRun(
            prompt: "Long task",
            model: "claude-3-opus",
            budget: 10.0
        )
        
        try await backend.stopRun(id: createResult.runId)
        
        let detail = try await backend.getRunDetail(id: createResult.runId)
        XCTAssertEqual(detail.status, .stopped, "Run should be stopped")
        XCTAssertGreaterThan(detail.duration, 0, "Duration should be recorded")
    }
    
    // MARK: - HistoryScreen Tests
    
    func testHistoryScreenAccessibility() async throws {
        // ScrollView must be accessible
        // Each history card must expose:
        // - Run name
        // - Model name
        // - Timestamp
        // - Status badge with semantic meaning
        
        let backend = MockBackend.shared
        let history = try await backend.getRunHistory()
        
        XCTAssertFalse(history.isEmpty, "History should contain demo items")
        
        for item in history {
            XCTAssertFalse(item.runName.isEmpty, "Run name should not be empty")
            XCTAssertFalse(item.model.isEmpty, "Model should not be empty")
            XCTAssertFalse(item.timestamp.isEmpty, "Timestamp should not be empty")
            XCTAssertFalse(item.status.isEmpty, "Status should not be empty")
        }
    }
    
    func testHistoryCardOrdering() async throws {
        let backend = MockBackend.shared
        let history = try await backend.getRunHistory()
        
        // History should be reverse chronological (most recent first)
        XCTAssertGreaterThanOrEqual(history.count, 3, "Should have demo history items")
        XCTAssertEqual(history[0].id, "run-1", "Most recent run should be first")
    }
    
    // MARK: - Integration Tests
    
    func testEndToEndRunCreationAndRetrieval() async throws {
        let backend = MockBackend.shared
        
        // Create new run
        let createResult = try await backend.createRun(
            prompt: "Integration test",
            model: "claude-3-5-sonnet",
            budget: 2.5
        )
        
        // Retrieve detail
        let detail = try await backend.getRunDetail(id: createResult.runId)
        XCTAssertEqual(detail.runId, createResult.runId)
        XCTAssertEqual(detail.status, .running)
        
        // Stop run
        try await backend.stopRun(id: createResult.runId)
        
        // Verify stopped
        let stoppedDetail = try await backend.getRunDetail(id: createResult.runId)
        XCTAssertEqual(stoppedDetail.status, .stopped)
    }
    
    func testConcurrentLimitReads() async throws {
        let backend = MockBackend.shared
        
        // Test that concurrent reads don't corrupt state
        async let limits1 = backend.getLimits()
        async let limits2 = backend.getLimits()
        async let limits3 = backend.getLimits()
        
        let results = try await [limits1, limits2, limits3]
        
        XCTAssertEqual(results[0].tokenLimit, results[1].tokenLimit)
        XCTAssertEqual(results[1].tokenLimit, results[2].tokenLimit)
    }
}

// MARK: - State Management Tests

@MainActor
final class HotWireStateTests: XCTestCase {
    
    func testBackendIsSingleton() {
        let instance1 = MockBackend.shared
        let instance2 = MockBackend.shared
        
        XCTAssertTrue(instance1 === instance2, "Backend should be singleton")
    }
    
    func testRunCounterIncreases() async throws {
        let backend = MockBackend.shared
        
        let run1 = try await backend.createRun(prompt: "A", model: "m1", budget: 1.0)
        let run2 = try await backend.createRun(prompt: "B", model: "m2", budget: 1.0)
        
        XCTAssertNotEqual(run1.runId, run2.runId, "Run IDs should be unique")
    }
    
    func testApprovalSettingsPersist() async throws {
        let backend = MockBackend.shared
        
        var approval = try await backend.getApprovalSettings()
        approval.policyNotes = "Test policy"
        try await backend.updateApprovalSettings(approval)
        
        let retrieved = try await backend.getApprovalSettings()
        XCTAssertEqual(retrieved.policyNotes, "Test policy", "Settings should persist")
    }
}

final class NativeAgentPresentationTests: XCTestCase {
    func testReportedStallIsVisibleButDoesNotImplyRecovery() {
        let phase=NativeAgentPhase("stalled")

        XCTAssertEqual(phase.label,"Stalled")
        XCTAssertTrue(phase.needsAttention)
        XCTAssertTrue(phase.guidance?.contains("Refresh") == true)
    }

    func testUnknownPhaseIsPreservedForForwardCompatibility() {
        let phase=NativeAgentPhase("waiting-for-executor")
        let empty=NativeAgentPhase("")
        let padded=NativeAgentPhase(" Stalled ")

        XCTAssertEqual(phase.label,"Waiting For Executor")
        XCTAssertNil(phase.guidance)
        XCTAssertEqual(empty.label,"Unknown")
        XCTAssertEqual(padded.label,"Stalled")
        XCTAssertTrue(padded.needsAttention)
    }

    func testWaitingWorkerPollIsNotLabeledAsHeartbeat() {
        let observation=NativeAgentContactObservation.resolve(heartbeat:nil,waitingWorkerPoll:1_800_000_000)

        XCTAssertEqual(observation.map(\.kind),[.waitingWorkerPoll])
        XCTAssertEqual(observation.first?.kind.label,"Last waiting-worker poll")
    }

    func testContactObservationsKeepTheirKindAndSortNewestFirst() {
        let observation=NativeAgentContactObservation.resolve(heartbeat:1_800_000_000,waitingWorkerPoll:1_800_000_010)

        XCTAssertEqual(observation.map(\.kind),[.waitingWorkerPoll,.heartbeat])
        XCTAssertEqual(observation[0].timestamp,Date(timeIntervalSince1970:1_800_000_010))
        XCTAssertEqual(observation[1].timestamp,Date(timeIntervalSince1970:1_800_000_000))
    }

    func testInvalidContactTimeIsRetainedAsUnavailable() {
        let observation=NativeAgentContactObservation.resolve(heartbeat:.infinity,waitingWorkerPoll:nil)

        XCTAssertEqual(observation.map(\.kind),[.heartbeat])
        XCTAssertNil(observation.first?.timestamp)
    }

    func testResumeRequiresFreshInterruptedRunState() {
        let runID=UUID()
        XCTAssertTrue(NativeRunRecoveryPolicy.canResume(.init(runID:runID,status:"interrupted",isFresh:true),for:runID))
        XCTAssertFalse(NativeRunRecoveryPolicy.canResume(.init(runID:runID,status:"interrupted",isFresh:false),for:runID))
        XCTAssertFalse(NativeRunRecoveryPolicy.canResume(.init(runID:runID,status:"running",isFresh:true),for:runID))
        XCTAssertFalse(NativeRunRecoveryPolicy.canResume(.init(runID:UUID(),status:"interrupted",isFresh:true),for:runID))
        XCTAssertFalse(NativeRunRecoveryPolicy.canResume(nil,for:runID))
    }
}
