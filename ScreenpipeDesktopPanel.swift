import SwiftUI
import UIKit

private struct DesktopLiveReply:Decodable {
    let status:String
    let frameId:Int?
    let capturedAt:Double?
    let ageSeconds:Double?
    let captureToGatewayMs:Double?
    let mediaType:String?
    let image:String?
}

struct ScreenpipeDesktopPanel:View {
    @Bindable var connection:HotwireConnection
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewer=UUID().uuidString
    @State private var frame:UIImage?
    @State private var frameID=0
    @State private var capture:Date?
    @State private var latency:Double?
    @State private var status="Connecting"
    @State private var fullscreen=false
    @State private var generation=UUID()
    @State private var lastResponse:Date?
    private let endpoint="v1/hotwire/desktop/msi-raider/live"
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                TimelineView(.periodic(from:Date(),by:1)) {context in
                    let fresh=status=="Recent frames" && capture.map{context.date.timeIntervalSince($0)<=3} == true && lastResponse.map{context.date.timeIntervalSince($0)<5} == true
                    let label=status=="Recent frames" && !fresh ? "Last captured frame":status
                    Label(label,systemImage:fresh ? "circle.fill":"circle")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(fresh ? Palette.green:Palette.muted)
                }
                Spacer()
                if frame != nil {
                    Button {fullscreen=true} label: {
                        Image(systemName:"arrow.up.left.and.arrow.down.right").font(.body.weight(.medium))
                    }.accessibilityLabel("Fullscreen desktop")
                }
            }
            ZStack {
                RoundedRectangle(cornerRadius:14).fill(Color.black)
                if let frame {
                    DesktopZoomImage(frame:frame)
                } else {
                    VStack(spacing:10) {
                        Image(systemName:"display").font(.system(size:32))
                        Text(status).font(.subheadline)
                    }.foregroundStyle(Palette.muted)
                }
            }.aspectRatio(frame.map{max(0.5,min(3,$0.size.width/max(1,$0.size.height)))} ?? 16.0/9.0,contentMode:.fit)
                .clipShape(RoundedRectangle(cornerRadius:14))
            if let capture {
                TimelineView(.periodic(from:Date(),by:1)) {context in
                    let age=max(0,context.date.timeIntervalSince(capture))
                    HStack {
                        Text(String(format:"Captured %.1f s ago",age))
                        Spacer()
                        if let latency {Text(String(format:"Capture → MIATA %.0f ms",latency))}
                    }.font(.caption).foregroundStyle(age>3 ? .orange:Palette.muted)
                }
            }
            if !connection.permits("desktop:read") {
                Text("Desktop permission required on MIATA.").font(.footnote)
                Button("Check permission") {Task {await connection.refresh()}}
            } else {
                Text("Screenpipe · automatically refreshed snapshots. Remote input is not connected.").font(.caption).foregroundStyle(Palette.muted)
            }
        }.padding(14).hotwireDataSurface()
            .task(id:connection.capabilitySignature+"|"+String(describing:scenePhase)) {
                guard scenePhase == .active else {return}
                await runViewer()
            }
            .fullScreenCover(isPresented:$fullscreen) {
                ZStack(alignment:.topTrailing) {
                    Color.black.ignoresSafeArea()
                    if let frame {DesktopZoomImage(frame:frame)}
                    else {Text(status).foregroundStyle(.white)}
                    Button {fullscreen=false} label: {
                        Image(systemName:"xmark.circle.fill").font(.system(size:28))
                    }.padding(20).accessibilityLabel("Close fullscreen")
                }.overlay(alignment:.bottomLeading) {
                    TimelineView(.periodic(from:Date(),by:1)) {context in
                        VStack(alignment:.leading,spacing:3) {
                            Text(status=="Recent frames" && capture.map{context.date.timeIntervalSince($0)>3} == true ? "Last captured frame":status)
                            if let capture {Text(String(format:"Captured %.1f s ago",max(0,context.date.timeIntervalSince(capture))))}
                        }.font(.caption).padding(10).background(.ultraThinMaterial,in:Capsule()).padding()
                    }
                }.privacySensitive()
            }
            .onChange(of:scenePhase) {_,phase in
                if phase != .active {clearAndClose()}
            }
            .onDisappear { if !fullscreen {clearAndClose()} }
            .privacySensitive()
    }
    @MainActor private func runViewer() async {
        let epoch=UUID();generation=epoch
        let id=UUID().uuidString;viewer=id
        frame=nil;frameID=0;capture=nil;latency=nil
        guard connection.permits("desktop:read") else {status="Permission required";return}
        status="Connecting"
        let signature=connection.capabilitySignature
        var failures=0
        while !Task.isCancelled && scenePhase == .active && generation==epoch {
            guard signature==connection.capabilitySignature,connection.permits("desktop:read") else {status="Permission required";frame=nil;break}
            do {
                let data=try await connection.request(endpoint,body:["viewer":id,"after":frameID])
                try Task.checkCancellation()
                guard generation==epoch else {break}
                let reply=try JSONDecoder().decode(DesktopLiveReply.self,from:data)
                failures=0;lastResponse=Date()
                if let new=reply.frameId,let encoded=reply.image,let bytes=Data(base64Encoded:encoded),
                   bytes.count<=1_048_576,let decoded=UIImage(data:bytes),let stamp=reply.capturedAt {
                    frame=decoded;frameID=new;capture=Date(timeIntervalSince1970:stamp)
                    latency=reply.captureToGatewayMs
                }
                switch reply.status {
                case "recent":status=frame != nil ? "Recent frames":"Waiting for capture"
                case "delayed":status="Delayed capture"
                case "disconnected":status="MSI feed disconnected"
                default:status=frame == nil ? "Waiting for new capture":"Last captured frame · waiting for update"
                }
            } catch is CancellationError {break}
            catch {
                guard generation==epoch else {break}
                failures+=1
                let code=(error as NSError).code
                if code==401 || code==403 {
                    frame=nil;frameID=0;capture=nil;latency=nil
                    status="Permission required"
                    break
                }
                status=frame == nil ? "Reconnecting":"Reconnecting · last captured frame"
            }
            do {try await Task.sleep(for:.seconds(failures>0 ? 2:1))}catch {break}
        }
        if generation==epoch {
            let permissionLost=status=="Permission required"
            clearAndClose()
            if permissionLost {status="Permission required"}
        }
    }
    @MainActor private func clearAndClose() {
        generation=UUID()
        let id=viewer
        frame=nil;frameID=0;capture=nil;latency=nil;status="Disconnected"
        Task {
            if connection.permits("desktop:read") {
                _=try? await connection.request(endpoint,body:["viewer":id,"close":true])
            }
        }
    }
}

private struct DesktopZoomImage:View {
    let frame:UIImage
    @State private var zoom:CGFloat=1
    @GestureState private var magnification:CGFloat=1
    var body:some View {
        GeometryReader {proxy in
            ScrollView([.horizontal,.vertical],showsIndicators:false) {
                Image(uiImage:frame).resizable().scaledToFit()
                    .frame(width:proxy.size.width*max(1,min(4,zoom*magnification)),
                           height:proxy.size.height*max(1,min(4,zoom*magnification)))
                    .accessibilityLabel("MSI captured desktop")
            }.gesture(MagnifyGesture().updating($magnification){value,state,_ in state=value.magnification}
                .onEnded{value in zoom=max(1,min(4,zoom*value.magnification))})
                .onTapGesture(count:2){zoom=1}
        }
    }
}
