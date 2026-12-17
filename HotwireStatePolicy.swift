import Foundation

enum HotwireSectionState: Equatable {
    case unavailable, loading, current, failed
    var canAct: Bool { self == .current }
    var label: String {
        switch self {
        case .unavailable: "Unavailable"
        case .loading: "Refreshing"
        case .current: "Current"
        case .failed: "Refresh failed"
        }
    }
}

enum HotwireStatePolicy {
    static func inferencePath(_ path:String) -> Bool {
        ["v1/models","v1/provider-usage/storage"].contains(path)
    }

    static func planIsCurrent(_ plan:HotwirePlan,goal:String,boundaries:[String:String],now:Date = Date()) -> Bool {
        guard plan.goal == goal, plan.boundaries == boundaries else { return false }
        let formatter=ISO8601DateFormatter()
        formatter.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        let expiry=formatter.date(from:plan.expiresAt) ?? ISO8601DateFormatter().date(from:plan.expiresAt)
        return expiry.map{$0 > now} ?? false
    }

    static func validPath(_ path: String) -> Bool {
        guard !path.isEmpty, path.utf8.count <= 2048 else { return false }
        let segments = path.split(separator:"/",omittingEmptySubsequences:false)
        return segments.allSatisfy { segment in
            !segment.isEmpty && segment != "." && segment != ".." &&
            segment.utf8.allSatisfy { b in
                (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) || [45,46,95].contains(b)
            }
        }
    }

    static func countLabel(_ state:HotwireSectionState,count:Int) -> String {
        state == .current ? String(count)+" requests" : state.label
    }
}
