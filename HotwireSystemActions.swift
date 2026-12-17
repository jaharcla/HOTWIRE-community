import AppIntents
import SwiftUI
import UserNotifications
import UIKit

@MainActor
enum HotwireNavigation {
    static let changed=Notification.Name("HotwireNavigationChanged")
    private static let key="hotwire.pending.page"

    static func request(_ page: ControlPage, id: String? = nil) {
        UserDefaults.standard.set(page.rawValue,forKey:key)
        if let id { UserDefaults.standard.set(id,forKey:key + ".id") }
        else { UserDefaults.standard.removeObject(forKey:key + ".id") }
        NotificationCenter.default.post(name:changed,object:nil)
    }

    static func consume() -> PageRoute? {
        guard let value=UserDefaults.standard.string(forKey:key), let page=ControlPage(rawValue:value) else { return nil }
        let id=UserDefaults.standard.string(forKey:key + ".id")
        UserDefaults.standard.removeObject(forKey:key)
        UserDefaults.standard.removeObject(forKey:key + ".id")
        return PageRoute(page,id:id)
    }
}

struct OpenHotwireRunIntent: AppIntent {
    static let title: LocalizedStringResource = "Open HOTWIRE run"
    static let openAppWhenRun=true
    @Parameter(title:"Run ID") var runID: String

    func perform() async throws -> some IntentResult {
        let id=runID
        await MainActor.run { HotwireNavigation.request(.runDetail,id:id) }
        return .result()
    }
}

struct NewHotwireRunIntent: AppIntent {
    static let title: LocalizedStringResource = "New HOTWIRE run"
    static let openAppWhenRun=true

    func perform() async throws -> some IntentResult {
        await MainActor.run { HotwireNavigation.request(.newRun) }
        return .result()
    }
}

struct HotwireShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent:NewHotwireRunIntent(), phrases:["Start a run in \(.applicationName)"], shortTitle:"New run",systemImageName:"bolt.fill")
    }
}

struct SystemIntegrationContent: View {
    @State private var notificationStatus="Checking"
    @State private var detail: IntegrationDetail?

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            sectionTitle("Live activity")
            AccentPanel {
                Text("Run activity").font(.system(size:20,weight:.semibold))
                footnote("Live updates require an active run and backend push support.")
            }
            sectionTitle("System actions")
            VStack(spacing:0) {
                Button { openURL("shortcuts://") } label: {
                    ControlRow(title:"Shortcuts & Siri",subtitle:"App Intents · new run and open run",icon:"bolt")
                }.buttonStyle(.plain)
                Button { detail = .widgets } label: {
                    ControlRow(title:"Widgets",subtitle:"Widget extension unavailable",icon:"server.rack")
                }.buttonStyle(.plain)
                Button { detail = .share } label: {
                    ControlRow(title:"Share Sheet",subtitle:"Share extension unavailable",icon:"plug")
                }.buttonStyle(.plain)
                Button {
                    Task {
                        if notificationStatus == "Denied" { openURL(UIApplication.openSettingsURLString) }
                        else {
                            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.badge,.sound])
                            await refresh()
                        }
                    }
                } label: {
                    ControlRow(title:"Notifications",subtitle:notificationStatus,icon:"activity")
                }.buttonStyle(.plain)
            }.background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
        }
        .task { await refresh() }
        .sheet(item:$detail) { item in
            NavigationStack {
                VStack(alignment:.leading,spacing:12) {
                    Text(item.message).font(.body).foregroundStyle(Palette.muted)
                    Spacer()
                }.padding(20)
                .navigationTitle(item.rawValue)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { detail=nil } } }
            }.preferredColorScheme(.dark)
        }
    }

    private func refresh() async {
        let settings=await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: notificationStatus="Authorized"
        case .denied: notificationStatus="Denied"
        case .notDetermined: notificationStatus="Request permission"
        @unknown default: notificationStatus="Unknown"
        }
    }

    private func openURL(_ value:String) {
        if let url=URL(string:value) { UIApplication.shared.open(url) }
    }
}

private enum IntegrationDetail: String, Identifiable {
    case widgets = "Widgets"
    case share = "Share Sheet"
    var id: String { rawValue }
    var message: String {
        switch self {
        case .widgets: "This build does not contain a signed widget extension."
        case .share: "This build does not contain a signed share extension."
        }
    }
}

@MainActor
enum HotwireNotifications {
    static func deliverApprovals(_ approvals:[ApprovalRequest]) async {
        let center=UNUserNotificationCenter.current()
        let settings=await center.notificationSettings()
        guard [.authorized,.provisional,.ephemeral].contains(settings.authorizationStatus) else { return }
        let key="hotwire.notifiedApprovals"
        var delivered=Set(UserDefaults.standard.stringArray(forKey:key) ?? [])
        for approval in approvals where !delivered.contains(approval.id) {
            let content=UNMutableNotificationContent()
            content.title="HOTWIRE needs your approval"
            content.body="Open HOTWIRE to review the pending request."
            content.sound = .default
            content.userInfo=["runID":approval.id]
            let request=UNNotificationRequest(identifier:"hotwire-approval-" + approval.id,content:content,trigger:nil)
            do {
                try await center.add(request)
                delivered.insert(approval.id)
            } catch { continue }
        }
        UserDefaults.standard.set(Array(delivered.suffix(500)),forKey:key)
    }
}

@MainActor
final class HotwireAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application:UIApplication, didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate=self
        return true
    }

    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter, didReceive response:UNNotificationResponse) async {
        guard response.notification.request.identifier.hasPrefix("hotwire-approval-"),
              let id=response.notification.request.content.userInfo["runID"] as? String else { return }
        await MainActor.run { HotwireNavigation.request(.approval,id:id) }
    }

    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter, willPresent notification:UNNotification) async -> UNNotificationPresentationOptions {
        [.banner,.sound]
    }
}
