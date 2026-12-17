import Foundation
import SwiftUI
import Security

final class HotwireSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum HotwireTransport {
    static let session: URLSession = {
        let config=URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies=false
        config.httpCookieAcceptPolicy = .never
        config.httpCookieStorage=nil
        config.urlCredentialStorage=nil
        config.httpMaximumConnectionsPerHost=4
        config.timeoutIntervalForResource=90
        config.urlCache=nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration:config,delegate:HotwireSessionDelegate(),delegateQueue:nil)
    }()
}

@MainActor
@Observable final class HotwireConnection {
    var answer = ""
    var status = "Checking MIATA"
    var busy = false
    var paired = false
    var capabilities: HotwireCapabilities?
    var models: [String] = []
    var modelOptions: [String:String] = [:]
    var inferenceModels: [String] = []
    var inferenceDiagnostics: InferenceDiagnostics?
    var diagnosticsError: String?
    var lastError: String?
    var lastConnectedAt: Date?
    var gatewayReachable = false
    var pairingWarning: String?
    var controlError: String?
    var capabilitySignature: String {
        guard paired, let capabilities else { return "unpaired" }
        return String(capabilities.version) + "|" + capabilities.scopes.sorted().joined(separator:",") + "|" + capabilities.resources.sorted().joined(separator:",")
    }
    private let endpoint = URL(string: HotwirePublicConfiguration.origin + "")!
    private static let tag = Data("hotwire.miata.pair.rsa.v1".utf8)
    private static let service = "personal.hotwire.miata.inference"
    private static let controlService = "personal.hotwire.miata.control.v1"
    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    func privateKey() throws -> SecKey {
        let query: [String: Any] = [kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: Self.tag,
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecReturnRef as String: true]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let item {
            return (item as! SecKey)
        }
        let attrs: [String: Any] = [kSecAttrKeyType as String:kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String:2048,
            kSecPrivateKeyAttrs as String:[kSecAttrIsPermanent as String:true,kSecAttrApplicationTag as String:Self.tag,
                kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]]
        guard let key = SecKeyCreateRandomKey(attrs as CFDictionary,nil) else { throw URLError(.userAuthenticationRequired) }
        return key
    }
    private func keyQuery(_ service:String) -> [String: Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"inference"]
    }

    private func readKey(_ service:String) -> String? {
        var query=keyQuery(service); query[kSecReturnData as String]=true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary,&item) == errSecSuccess, let bytes=item as? Data else { return nil }
        return String(data:bytes,encoding:.utf8)
    }

    func controlKey() -> String? { readKey(Self.controlService) }

    func saveControlKey(_ key: String) throws {
        guard !key.isEmpty,key.utf8.count <= 4096,!key.contains(where: { $0.isWhitespace }) else { throw URLError(.userAuthenticationRequired) }
        let query=keyQuery(Self.controlService)
        let update=[kSecValueData as String:Data(key.utf8)]
        var rc=SecItemUpdate(query as CFDictionary,update as CFDictionary)
        if rc == errSecItemNotFound {
            var add=query; add[kSecValueData as String]=Data(key.utf8)
            add[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            rc=SecItemAdd(add as CFDictionary,nil)
        }
        guard rc == errSecSuccess else { throw URLError(.userAuthenticationRequired) }
    }

    func verifyControlKey(_ key:String) async throws {
        guard !key.isEmpty,key.utf8.count <= 4096,!key.contains(where: { $0.isWhitespace }) else { throw URLError(.userAuthenticationRequired) }
        var req=URLRequest(url:endpoint.appendingPathComponent("v1/hotwire/capabilities"))
        req.timeoutInterval=15
        req.setValue("Bearer "+key,forHTTPHeaderField:"Authorization")
        let (data,response)=try await HotwireTransport.session.data(for:req)
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),
              let manifest=try? JSONDecoder().decode(HotwireCapabilities.self,from:data),manifest.version == 1 else {
            throw URLError(.userAuthenticationRequired)
        }
        try saveControlKey(key)
    }

    private func preparePair() async throws {
        let key = try privateKey()
        guard let publicKey = SecKeyCopyPublicKey(key), let bytes = SecKeyCopyExternalRepresentation(publicKey,nil) as Data? else { throw URLError(.userAuthenticationRequired) }
        try bytes.write(to:documents.appendingPathComponent("hotwire-pair-public.der"),options:.atomic)
        let receipt = documents.appendingPathComponent("miata-hotwire-pair.enc")
        if FileManager.default.fileExists(atPath:receipt.path) {
            let attributes = try FileManager.default.attributesOfItem(atPath:receipt.path)
            guard (attributes[.size] as? NSNumber)?.intValue == 256 else { throw URLError(.cannotParseResponse) }
            let encrypted = try Data(contentsOf:receipt)
            guard encrypted.count == 256,let plain = SecKeyCreateDecryptedData(key,.rsaEncryptionOAEPSHA256,encrypted as CFData,nil) as Data?,
                  let token = String(data:plain,encoding:.utf8) else { throw URLError(.userAuthenticationRequired) }
            // Verify the replacement before modifying a working Keychain entry.
            try await verifyControlKey(token)
            try FileManager.default.removeItem(at:receipt)
        }
    }
    func request(_ path:String, body:[String:Any]? = nil, authenticated:Bool = true) async throws -> Data {
        guard HotwireStatePolicy.validPath(path) else { throw URLError(.badURL) }
        var req = URLRequest(url:endpoint.appendingPathComponent(path))
        req.timeoutInterval = (path == "health" || path == "v1/hotwire/desktop/msi-raider/live") ? 8 : 45
        if authenticated {
            guard let token = (HotwireStatePolicy.inferencePath(path) ? readKey(Self.service) : controlKey()) else { throw URLError(.userAuthenticationRequired) }
            req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        }
        if let body { req.httpMethod="POST"; req.setValue("application/json",forHTTPHeaderField:"Content-Type"); req.httpBody=try JSONSerialization.data(withJSONObject:body) }
        let (data,response)=try await HotwireTransport.session.data(for:req)
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode) else {
            let code=(response as? HTTPURLResponse)?.statusCode ?? 0
            if authenticated, !HotwireStatePolicy.inferencePath(path), code == 401 {
                paired=false; capabilities=nil; models=[]; modelOptions=[:]
                controlError="Control credential rejected"; status="MIATA control pairing required"
            }
            throw NSError(domain:"HOTWIRE HTTP",code:code,userInfo:[NSLocalizedDescriptionKey:"MIATA returned HTTP "+String(code)])
        }
        guard data.count <= 8*1024*1024 else { throw URLError(.dataLengthExceedsMaximum) }
        return data
    }
    private var refreshing = false

    func refresh() async {
        guard !refreshing else { return }
        refreshing=true
        defer { refreshing=false }
        do {
            _ = try await request("health",authenticated:false)
            gatewayReachable=true
            lastConnectedAt=Date()
            pairingWarning=nil
            do { try await preparePair() }
            catch { pairingWarning="Pairing receipt could not be verified. Existing credential retained." }
            var manifest: HotwireCapabilities?
            controlError=nil
            if controlKey() != nil {
                do {
                    let data=try await request("v1/hotwire/capabilities")
                    let decoded=try JSONDecoder().decode(HotwireCapabilities.self,from:data)
                    guard decoded.version == 1 else { throw URLError(.unsupportedURL) }
                    manifest=decoded
                } catch { controlError=error.localizedDescription }
            }
            capabilities=manifest
            paired=manifest != nil
            inferenceModels=[]
            inferenceDiagnostics=nil; diagnosticsError=nil
            if readKey(Self.service) != nil,
               let data=try? await request("v1/models"),
               let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
               let entries=obj["data"] as? [[String:Any]] {
                inferenceModels=entries.compactMap { $0["id"] as? String }
            }
            if readKey(Self.service) != nil {
                do {
                    inferenceDiagnostics=try JSONDecoder().decode(InferenceDiagnostics.self,from:await request("v1/provider-usage/storage"))
                } catch { diagnosticsError="Inference diagnostics unavailable." }
            } else { diagnosticsError="Inference credential not enrolled." }
            models=[]; modelOptions=[:]
            if supports("models"), let catalog=try? await resource("models") {
                let entries=catalog.sections.flatMap(\.items)
                modelOptions=Dictionary(entries.map { ($0.id,$0.title) },uniquingKeysWith:{ first,_ in first })
                models=modelOptions.keys.sorted()
            }
            status=paired ? "MIATA connected" : (controlError == nil ? "MIATA reachable - control pairing required" : "MIATA control verification failed")
            lastError=nil
        } catch {
            inferenceDiagnostics=nil; diagnosticsError="Gateway unavailable."
            gatewayReachable=false
            paired=false; capabilities=nil; models=[]; modelOptions=[:]; inferenceModels=[]
            status="Connection: "+error.localizedDescription
            lastError=error.localizedDescription
        }
    }

}
