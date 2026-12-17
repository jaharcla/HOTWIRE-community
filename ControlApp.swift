import SwiftUI
import UIKit

@main
struct HOTWIRENowApp: App {
    @UIApplicationDelegateAdaptor(HotwireAppDelegate.self) private var appDelegate
    var body: some Scene {
        WindowGroup { ControlRootView() }
    }
}

enum ControlTab: String, CaseIterable, Identifiable {
    case now = "Home", work = "Work", lab = "Lab"
    var id: String { rawValue }
    func symbol(selected: Bool) -> String {
        switch self {
        case .now: selected ? "413dd360ba69469d" : "2c0dcea8d3f24952"
        case .work: selected ? "c5c7f2ea64d4a727" : "cb2cdc7769e2c049"
        case .lab: selected ? "c3b8c1de1e754684" : "0a45659001a1e355"
        }
    }
}

enum Palette {
    static let canvas = Color(hex: 0x050505)
    static let surface = Color(hex: 0x1B1A1E)
    static let raised = Color(hex: 0x2A282D)
    static let text = Color(hex: 0xFAF9F7)
    static let muted = Color(hex: 0xC0BABC)
    static let orange = Color(hex: 0xFF743A)
    static let green = Color(hex: 0x65D99B)
    static let line = Color(hex: 0x69402E)
    static let cardTop = Color(hex: 0x382018)
    static let cardMid = Color(hex: 0x211714)
}

extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255, opacity: 1)
    }
}

struct ServiceSnapshot: Codable, Sendable {
    let name: String
    let health: String
    let power: String
    let thermalState: String
    let runtime: String
    let allowanceRemaining: Int
    let route: String
}

struct ApprovalRequest: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let detail: String
}

struct ControlRun: Identifiable, Codable, Sendable {
    let id: String
    let title: String
    let detail: String
    let state: String
    let symbolAsset: String
}

protocol ControlDataProviding: Sendable {
    func serviceSnapshot() async throws -> ServiceSnapshot
    func approvals() async throws -> [ApprovalRequest]
    func runningJobs() async throws -> [ControlRun]
    func queuedJobs() async throws -> [ControlRun]
}

struct LiveControlData: ControlDataProviding {
    func serviceSnapshot() async throws -> ServiceSnapshot {
        let url = URL(string: HotwirePublicConfiguration.origin + "/health")!
        var request = URLRequest(url:url); request.timeoutInterval=6
        do {
            let (_,response) = try await HotwireTransport.session.data(for:request)
            let online = (response as? HTTPURLResponse)?.statusCode == 200
            return ServiceSnapshot(name:"MIATA",health:online ? "Reachable":"Unavailable",power:"Not reported",thermalState:"Not reported",runtime:online ? "HTTP online":"Not verified",allowanceRemaining:-1,route:"Tailscale · health check")
        } catch {
            return ServiceSnapshot(name:"MIATA",health:"Offline",power:"Not reported",thermalState:"Not reported",runtime:"Unreachable",allowanceRemaining:-1,route:"Tailscale · disconnected")
        }
    }
    func approvals() async throws -> [ApprovalRequest] { [] }
    func runningJobs() async throws -> [ControlRun] { [] }
    func queuedJobs() async throws -> [ControlRun] { [] }
}
@MainActor
@Observable final class ControlModel {
    var selectedTab: ControlTab = .now
    var service: ServiceSnapshot?
    var approvals: [ApprovalRequest] = []
    var running: [ControlRun] = []
    var queued: [ControlRun] = []
    var history: [ControlRun] = []
    var dataLoadingState: LoadingState<Void> = .idle
    var notice: String?
    var approvalsState: HotwireSectionState = .unavailable
    var runsState: HotwireSectionState = .unavailable
    var refreshing = false
    var showingApproval = false
    var showingHistory = false

    func fetchData(from data: any ControlDataProviding) async {
        dataLoadingState = .loading
        do {
            async let service = data.serviceSnapshot()
            async let approvals = data.approvals()
            async let running = data.runningJobs()
            async let queued = data.queuedJobs()
            let values = try await (service, approvals, running, queued)
            self.service = values.0
            self.approvals = values.1
            self.running = values.2
            self.queued = values.3
            dataLoadingState = .success(())
        } catch {
            dataLoadingState = .failure(error)
        }
    }


}

struct ControlRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = ControlModel()
    @State private var connection = HotwireConnection()
    @State private var paths:[ControlTab:[PageRoute]]=[:]
    private var path:[PageRoute] {
        get {paths[model.selectedTab] ?? []}
        nonmutating set {paths[model.selectedTab]=newValue}
    }
    private func tabPath(_ tab:ControlTab)->Binding<[PageRoute]> {
        Binding(get:{paths[tab] ?? []},set:{paths[tab]=$0})
    }
    @State private var keyboardVisible=false
    private let data: any ControlDataProviding

    init(data: any ControlDataProviding = LiveControlData()) {
        self.data = data
        let initialModel=ControlModel()
        #if DEBUG
        let args=ProcessInfo.processInfo.arguments
        let workspace=args.firstIndex(of:"--hotwire-workspace").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        if let index=args.firstIndex(of:"--hotwire-page"), args.indices.contains(index + 1) {
            let name=args[index + 1]
            switch name {
            case "now": break
            case "work": initialModel.selectedTab = .work
            case "lab": initialModel.selectedTab = .lab
            case "mesh": initialModel.selectedTab = .lab; _paths = State(initialValue:[.lab:[PageRoute(.mesh)]])
            case "garage": initialModel.selectedTab = .lab; _paths = State(initialValue:[.lab:[PageRoute(.garage)]])
            default:
                if let page=ControlPage(rawValue:name) {
                    switch page {
                    case .changes, .context, .workspaces: initialModel.selectedTab = .work
                    case .nodePaths, .addConnection, .remoteDevice: initialModel.selectedTab = .lab
                    case .models, .permissions, .recipes, .automations, .hunter, .installReview, .iosExtensions:
                        initialModel.selectedTab = .lab
                    default: break
                    }
                    _paths = State(initialValue:[initialModel.selectedTab:[PageRoute(page,id:page == .context ? workspace : nil)]])
                }
            }
        }
        #endif
        _model=State(initialValue:initialModel)
    }

    var body: some View {
        TabView(selection:$model.selectedTab) {
            tabStack(.now) {
                SimpleHome(model:model,connection:connection,open:open,refresh:{await refresh()},selectWork:{model.selectedTab = .work})
            }.tabItem {Label("Home",systemImage:"house")}.tag(ControlTab.now)
            tabStack(.work) {
                SimpleWork(model:model,connection:connection,open:open)
            }.tabItem {Label("Work",systemImage:"folder")}.tag(ControlTab.work)
            tabStack(.lab) {
                SimpleLab(connection:connection,open:open)
            }.tabItem {Label("Lab",systemImage:"point.3.connected.trianglepath.dotted")}.tag(ControlTab.lab)
        }
        .tint(Palette.orange)
        .safeAreaInset(edge:.bottom,spacing:0) {
            if keyboardVisible && !(path.last?.page == .newRun && path.last?.id == nil && path.last?.plan == nil) {
                HStack {
                    Spacer()
                    Button {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
                    } label: {Label("Done",systemImage:"keyboard.chevron.compact.down").font(.body.weight(.semibold))}
                }.padding(.horizontal,20).padding(.vertical,9).background(.ultraThinMaterial)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillShowNotification)) {_ in keyboardVisible=true}
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)) {_ in keyboardVisible=false}
        .preferredColorScheme(.dark)
        .task {
            await refresh()
            #if DEBUG
            await HotwireIntegrationCheck.runIfRequested(connection)
            if let id=await HotwireIntegrationCheck.pendingApprovalIfRequested(connection) {
                path=[PageRoute(.approval,id:id)]
            }
            #endif
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:60_000_000_000)
                if !Task.isCancelled && scenePhase == .active { await refresh() }
            }
        }
        .onChange(of: connection.paired) { _, _ in Task { await refresh() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { consumeNavigation(); Task { await refresh() } }
        }
        .onReceive(NotificationCenter.default.publisher(for:HotwireNavigation.changed)) { _ in consumeNavigation() }
        .onAppear { consumeNavigation() }
        .onChange(of: path.count) { _, count in if count == 0 { Task { await refresh() } } }
    }

    private func tabStack<Content:View>(_ tab:ControlTab,@ViewBuilder content:()->Content)->some View {
        NavigationStack(path:tabPath(tab)) {
            content()
                .navigationTitle(tab.rawValue)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.topBarTrailing) {
                        Button {paths[tab,default:[]].append(PageRoute(.newRun))} label: {
                            Image(systemName:"plus").font(.body.weight(.semibold))
                        }.accessibilityLabel("New task")
                    }
                }
                .navigationDestination(for:PageRoute.self) { route in
                    ControlPageView(route:route,connection:connection,open:open)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar(.visible,for:.navigationBar)
                }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func open(_ route: PageRoute) { path.append(route) }

    private func consumeNavigation() {
        if let route=HotwireNavigation.consume() { path.append(route) }
    }

    private func refresh() async {
        guard !model.refreshing else { return }
        model.refreshing=true
        defer { model.refreshing=false }
        model.approvalsState = .loading
        model.runsState = .loading
        model.notice=nil
        await connection.refresh()
        model.service = ServiceSnapshot(name:"MIATA",health:connection.gatewayReachable ? "Reachable":"Offline",
            power:"Not reported",thermalState:"Not reported",runtime:connection.gatewayReachable ? "HTTP online":"Unreachable",
            allowanceRemaining:-1,route:"Tailscale")
        model.approvals=[]
        model.running=[]
        model.queued=[]
        model.approvalsState = .unavailable
        model.runsState = .unavailable
        if let warning=connection.pairingWarning { model.notice=warning }
        if connection.supports("telemetry") {
            do {
                let telemetry=try await connection.resource("telemetry")
                let values=Dictionary((telemetry.values ?? []).map{($0.label.lowercased(),$0.value)},uniquingKeysWith:{ first,_ in first })
                model.service=ServiceSnapshot(name:telemetry.title ?? "MIATA",health:values["health"] ?? "Reachable",
                    power:values["power"] ?? "Not reported",thermalState:values["thermal state"] ?? "Not reported",
                    runtime:values["runtime"] ?? "Not reported",allowanceRemaining:Int(values["allowance remaining"] ?? "") ?? -1,
                    route:values["route"] ?? "Tailscale")
            } catch { model.notice="Telemetry could not be refreshed." }
        }
        if connection.supports("approvals") {
            do {
                let resource=try await connection.resource("approvals")
                guard connection.supports("approvals") else { throw HotwireAPIError.scope }
                model.approvals=resource.sections.flatMap(\.items).map { ApprovalRequest(id:$0.id,title:$0.title,detail:$0.subtitle) }
                model.approvalsState = .current
            } catch { model.approvalsState = .failed }
        }
        if model.approvalsState == .current && !model.approvals.isEmpty {
            await HotwireNotifications.deliverApprovals(model.approvals)
        }
        if connection.supports("runs") {
            do {
                let resource=try await connection.resource("runs")
                guard connection.supports("runs") else { throw HotwireAPIError.scope }
                let items=resource.sections.flatMap(\.items)
                model.running=items.filter{$0.status == "running"}.map {
                    ControlRun(id:$0.id,title:$0.title,detail:$0.subtitle,state:$0.status ?? "",symbolAsset:"511bf47a825df0d5")
                }
                model.queued=items.filter{$0.status == "queued"}.map {
                    ControlRun(id:$0.id,title:$0.title,detail:$0.subtitle,state:$0.status ?? "",symbolAsset:"a4cca145d8cd1273")
                }
                model.runsState = .current
            } catch { model.runsState = .failed }
        }
        if !connection.paired {
            model.approvals=[]; model.running=[]; model.queued=[]
            model.approvalsState = .unavailable; model.runsState = .unavailable
        }
    }
}





struct NowScreen: View {
    @Bindable var model: ControlModel
    @Bindable var connection: HotwireConnection
    let open: (PageRoute) -> Void
    let refresh: () -> Void
    @State private var pauseAction: HotwireAction?
    @State private var denyAction: HotwireAction?
    @State private var denyItem: String?
    @State private var actionError: String?
    var body: some View {
        if model.service?.health == "Offline" {
            OfflineNowScreen(refresh:refresh, pair:{ open(PageRoute(.connection)) },
                             lastSeen:connection.lastConnectedAt,detail:connection.lastError)
        } else {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Now").font(.system(size: 35, weight: .bold))
                    Text("MIATA · " + (model.service?.health ?? "Checking")).font(.system(size: 14)).foregroundStyle(Palette.muted)
                }.padding(.bottom, 1)
                if let service = model.service {
                    ServiceCard(snapshot: service, onRoute:{ open(PageRoute(.connection)) })
                }
                if let notice=model.notice {
                    Text(notice).font(.footnote).foregroundStyle(Palette.muted)
                }
                HStack {
                    Text("Needs you").font(.system(size: 21, weight: .bold))
                    Spacer()
                    Text(HotwireStatePolicy.countLabel(model.approvalsState,count:model.approvals.count))
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.orange)
                }
                if model.approvalsState.canAct, connection.supports("approvals"), let approval = model.approvals.first {
                    ApprovalCard(request: approval, onReview: { open(PageRoute(.approval, id:approval.id)) }, onDeny: { Task { await requestDeny(approval.id) } })
                }
                HStack {
                    Text("Running").font(.system(size: 21, weight: .bold))
                    Spacer()
                    Button("Pause all") { Task { await requestPause() } }
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.orange)
                        .disabled(!model.runsState.canAct || !connection.supports("runs") || model.running.isEmpty)
                }
                if model.runsState.canAct && connection.supports("runs") {
                    RunList(runs: model.running, open: { open(PageRoute(.runDetail, id:$0.id)) })
                } else { Text(model.runsState.label).font(.footnote).foregroundStyle(Palette.muted) }
                HStack {
                    Text("Up next").font(.system(size: 21, weight: .bold))
                    Spacer()
                    Button("History") { open(PageRoute(.history)) }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.orange)
                }
                if model.runsState.canAct && connection.supports("runs") {
                    RunList(runs: model.queued, open: { open(PageRoute(.runDetail, id:$0.id)) })
                } else { Text(model.runsState.label).font(.footnote).foregroundStyle(Palette.muted) }
                if !connection.supports("runs") {
                    Text("Agent activity requires MIATA control capabilities.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 1)
                }
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 18)
        }
        .refreshable { refresh() }
        .confirmationDialog("Pause running jobs?",isPresented:Binding(get:{ pauseAction != nil },set:{ if !$0 { pauseAction=nil } }),titleVisibility:.visible) {
            if let action=pauseAction {
                Button(action.title) {
                    Task {
                        do { try await connection.perform(action); refresh() }
                        catch { actionError=error.localizedDescription }
                    }
                }
            }
            Button("Cancel",role:.cancel) { pauseAction=nil }
        } message: { Text(pauseAction?.confirmation ?? "") }
        .confirmationDialog("Deny this request?",isPresented:Binding(get:{ denyAction != nil },set:{ if !$0 { denyAction=nil } }),titleVisibility:.visible) {
            if let action=denyAction {
                Button(action.title,role:.destructive) {
                    let item=denyItem
                    Task {
                        do { try await connection.perform(action,item:item); refresh() }
                        catch { actionError=error.localizedDescription }
                    }
                    denyAction=nil
                }
            }
            Button("Cancel",role:.cancel) { denyAction=nil }
        } message: { Text(denyAction?.confirmation ?? "") }
        .alert("MIATA",isPresented:Binding(get:{ actionError != nil },set:{ if !$0 { actionError=nil } })) {
            Button("OK",role:.cancel) { actionError=nil }
        } message: { Text(actionError ?? "") }
        }
    }

    private func requestDeny(_ id:String) async {
        do {
            let resource=try await connection.resource("approvals",id:id)
            guard let action=resource.availableActions(for:id).first(where:{ $0.id == "deny" }),
                  connection.permits(action.scope) else { throw HotwireAPIError.scope }
            denyItem=id; denyAction=action
        } catch { actionError=error.localizedDescription }
    }

    private func requestPause() async {
        do {
            let resource=try await connection.resource("runs")
            guard let action=resource.actions?.first(where:{ $0.id == "pause-all" }), connection.permits(action.scope) else {
                throw HotwireAPIError.scope
            }
            pauseAction=action
        } catch { actionError=error.localizedDescription }
    }
}

struct OfflineNowScreen: View {
    let refresh: () -> Void
    let pair: () -> Void
    let lastSeen: Date?
    let detail: String?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:11) {
                VStack(alignment:.leading,spacing:3) {
                    Text("Now").font(.system(size:35,weight:.bold))
                    Text("MIATA cannot be reached").font(.system(size:14)).foregroundStyle(Palette.muted)
                }
                AccentPanel {
                    Text("Offline").font(.system(size:12,weight:.semibold)).foregroundStyle(.red)
                    Text("You're disconnected.").font(.system(size:27,weight:.bold))
                    if let lastSeen {
                        footnote("Last seen " + lastSeen.formatted(date:.omitted,time:.shortened))
                    }
                    Text("Pending jobs are not confirmed running.").font(.system(size:15)).foregroundStyle(Palette.muted)
                    primary("Reconnect",action:refresh)
                }
                sectionTitle("Recovery")
                secondary("Pair again",action:pair)
                if let detail { footnote(detail) }
                footnote("Revalidate plans after reconnecting. Completed actions are never replayed.")
            }.padding(.horizontal,20).padding(.top,4)
        }
    }
}

struct ServiceCard: View {
    let snapshot: ServiceSnapshot
    let onRoute: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(snapshot.name).font(.system(size: 30, weight: .heavy)).italic()
                Spacer()
                Text(snapshot.health).font(.system(size: 12, weight: .semibold)).foregroundStyle(snapshot.health == "Reachable" ? Palette.green : Palette.muted)
                    .padding(.horizontal, 9).frame(height: 27).background(Palette.raised, in: Capsule())
            }
            MetricLine(label: "Power", value: snapshot.power)
            MetricLine(label: "Thermal state", value: snapshot.thermalState)
            MetricLine(label: "Runtime", value: snapshot.runtime)
            HStack {
                Text("Model allowance").font(.system(size: 14, weight: .medium))
                Spacer()
                Text(snapshot.allowanceRemaining < 0 ? "Not reported" : "\(snapshot.allowanceRemaining)% remaining").font(.system(size: 13)).foregroundStyle(Palette.muted)
            }
            if snapshot.allowanceRemaining >= 0 {
                GeometryReader { geometry in
                    ZStack(alignment:.leading) {
                        Capsule().fill(Palette.raised)
                        Capsule().fill(Palette.green).frame(width:geometry.size.width*CGFloat(min(snapshot.allowanceRemaining,100))/100)
                    }
                }.frame(height:6)
            }
            Button(action:onRoute) {
            HStack(spacing: 7) {
                hotwireIcon("abf0fe71bdeec0ae").resizable().scaledToFit().frame(width: 15, height: 15)
                Text(snapshot.route).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.orange).lineLimit(1)
                hotwireIcon("a9bd2a6f28a161dc").resizable().scaledToFit().frame(width: 12, height: 12)
            }.padding(.horizontal, 11).frame(maxWidth:.infinity,alignment:.leading).frame(height: 34).background(Palette.raised, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(15).background(LinearGradient(stops: [.init(color: Palette.cardTop, location: 0), .init(color: Palette.cardMid, location: 0.55), .init(color: Palette.surface, location: 1)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(LinearGradient(colors:[Palette.orange.opacity(0.42),.white.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
    }
}

struct MetricLine: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(Palette.muted)
            Spacer()
            Text(value).fontWeight(.semibold).lineLimit(1)
        }.font(.system(size: 14)).frame(height: 24)
    }
}

struct ApprovalCard: View {
    let request: ApprovalRequest
    let onReview: () -> Void
    let onDeny: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(request.title).font(.system(size: 18, weight: .semibold))
            Text(request.detail).font(.system(size: 13)).foregroundStyle(Palette.muted)
            HStack(spacing: 10) {
                Button("Review", action: onReview).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: 0x1B0A03))
                    .frame(maxWidth: .infinity).frame(height: 48).background(LinearGradient(colors: [Color(hex: 0xFFAA6C), Color(hex: 0xFF5829)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                Button("Deny", action: onDeny).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity).frame(height: 48).background(Palette.raised, in: Capsule())
            }
        }.padding(15).hotwireDataSurface()
    }
}

struct RunList: View {
    let runs: [ControlRun]
    let open: (ControlRun) -> Void
    var body: some View {
        if runs.isEmpty {
            Text("No confirmed runs available").font(.system(size: 13)).foregroundStyle(Palette.muted)
                .frame(maxWidth:.infinity, alignment:.leading).padding(15)
                .hotwireDataSurface(radius:18)
        } else {
        VStack(spacing: 0) {
            ForEach(runs) { run in
                Button { open(run) } label: {
                HStack(spacing: 10) {
                    hotwireIcon(run.symbolAsset).resizable().scaledToFit().frame(width: 20, height: 20)
                        .frame(width: 34, height: 34).background(Palette.raised, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(run.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        Text(run.detail).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer(minLength: 3)
                    Text(run.state).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                    hotwireIcon("f042f56eec19e9eb").resizable().scaledToFit().frame(width: 13, height: 13)
                }.padding(.horizontal, 12).frame(height: 58)
                }.buttonStyle(.plain)
            }
        }.hotwireDataSurface(radius:18)
        }
    }
}

struct ControlTabBar: View {
    @Binding var selection: ControlTab
    let onStart: () -> Void
    var onSelect: ((ControlTab) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionMotion

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing:12) { dock }
            } else { dock }
        }
        .padding(.horizontal,16).padding(.vertical,7)
        .frame(maxWidth:.infinity)
    }

    private var dock: some View {
        HStack(spacing:10) {
            HStack(spacing:2) {
                ForEach(ControlTab.allCases) { tab in
                    Button {
                        if reduceMotion { select(tab) }
                        else { withAnimation(.spring(response:0.32,dampingFraction:0.82)) { select(tab) } }
                    } label: {
                        VStack(spacing:4) {
                            Image(systemName:tabSystemSymbol(tab))
                                .font(.system(size:21,weight:selection == tab ? .semibold : .regular))
                            Text(tab.rawValue).font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(selection == tab ? Palette.orange : Palette.text)
                        .frame(maxWidth:.infinity).frame(minHeight:50)
                        .background {
                            if selection == tab {
                                Capsule().fill(.white.opacity(0.12))
                                    .matchedGeometryEffect(id:"active-tab",in:selectionMotion)
                            }
                        }
                        .contentShape(Capsule())
                    }.buttonStyle(.plain)
                    .accessibilityLabel(tab.rawValue)
                    .accessibilityAddTraits(selection == tab ? .isSelected : [])
                }
            }.padding(5).hotwireGlassCapsule()
            HotwireActionButton(prominent:true,circular:true,action:onStart) {
                Image(systemName:"plus").font(.system(size:24,weight:.semibold))
                    .frame(width:34,height:38)
            }.accessibilityLabel("New task")
        }
    }

    private func select(_ tab:ControlTab) {
        if let onSelect { onSelect(tab) } else { selection=tab }
    }

    private func tabSystemSymbol(_ tab:ControlTab)->String {
        switch tab {
        case .now: "house"
        case .work: "folder"
        case .lab: "point.3.connected.trianglepath.dotted"
        }
    }
}
