import AppKit
import AuthenticationServices
import CryptoKit
import Security
import WebKit

private let accountKey = "spotify.client-id"
private let draftKey = "spotify.client-id-draft"
private let roomsKey = "spotify.room-speakers"
private let reauthorizationKey = "spotify.reauthorization-required"
private let keychainItem = [kSecClass as String: kSecClassGenericPassword,
                            kSecAttrService as String: "com.lucazcrus.homesweethome.spotify",
                            kSecAttrAccount as String: "personal"] as [String: Any]

struct SpotifySpeaker: Codable {
    let id: String?
    let name: String
    let is_restricted: Bool
    var available: Bool { id?.isEmpty == false && !is_restricted }
}

struct EchoBinding: Codable {
    let id: String
    let name: String

    // A renamed or replaced device must be associated again. Never route by name alone.
    func resolve(in devices: [SpotifySpeaker]) -> SpotifySpeaker? {
        devices.first { $0.id == id && $0.name == name && $0.available }
    }
}

private struct SpotifyToken: Codable {
    let clientID: String
    let access: String
    let refresh: String
    let expires: Date

    static func read() throws -> SpotifyToken {
        var query = keychainItem
        query[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess, let data = value as? Data else {
            throw SpotifyFailure("Vincule sua conta do Spotify para continuar.")
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    func save() throws {
        let data = try JSONEncoder().encode(self)
        let attributes = [kSecValueData as String: data]
        var status = SecItemUpdate(keychainItem as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(keychainItem.merging(attributes, uniquingKeysWith: { _, new in new }) as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SpotifyFailure("O macOS não permitiu salvar a sessão no Chaves.") }
    }

    static func remove() throws {
        let status = SecItemDelete(keychainItem as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SpotifyFailure("O macOS não permitiu remover a sessão do Chaves.")
        }
    }
}

private struct SpotifyTokenReply: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Double
}

enum SpotifyRoom: String, CaseIterable { case living, office, kitchen }

@MainActor
final class SpotifyConnect: NSObject, WKScriptMessageHandlerWithReply, ASWebAuthenticationPresentationContextProviding {
    private let defaults = UserDefaults.standard
    private let network = URLSession(configuration: .ephemeral)
    private weak var window: NSWindow?
    private var auth: ASWebAuthenticationSession?
    private var authCompletion: CheckedContinuation<URL, Error>?
    private var token: SpotifyToken?
    private var busy = false

    private var bindings: [String: EchoBinding] {
        get {
            guard let data = defaults.data(forKey: roomsKey) else { return [:] }
            return (try? JSONDecoder().decode([String: EchoBinding].self, from: data)) ?? [:]
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: roomsKey) }
    }

    private var status: [String: Any] {
        ["clientID": defaults.bool(forKey: reauthorizationKey) ? "" : defaults.string(forKey: accountKey) ?? "",
         "draftID": defaults.string(forKey: draftKey) ?? "",
         "speakers": bindings.mapValues { ["id": $0.id, "name": $0.name] }]
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, isBundledURL(message.frameInfo.request.url),
              let payload = message.body as? [String: Any], let action = payload["action"] as? String else {
            reply(nil, "Comando do Spotify inválido.")
            return
        }
        if action == "status" { reply(status, nil); return }
        guard !busy else { reply(nil, "Aguarde o comando anterior terminar."); return }
        busy = true
        window = message.webView?.window
        Task {
            defer { busy = false }
            do { reply(try await handle(action, payload: payload), nil) }
            catch { reply(nil, error.localizedDescription) }
        }
    }

    private func handle(_ action: String, payload: [String: Any]) async throws -> Any {
        switch action {
        case "dashboard":
            NSWorkspace.shared.open(URL(string: "https://developer.spotify.com/dashboard")!)
            return NSNull()
        case "dictate":
            let fallback = SpotifyFailure("Com o campo de busca em foco, use o atalho de Ditado do macOS.")
            guard NSApp.isActive, window?.isKeyWindow == true,
                  let editMenu = NSApp.mainMenu?.item(withTitle: "Edit")?.submenu else { throw fallback }
            editMenu.update()
            let command = NSSelectorFromString("startDictation:")
            guard let item = editMenu.items.first(where: { $0.action == command && $0.isEnabled }),
                  NSApp.sendAction(command, to: item.target, from: item) else { throw fallback }
            return NSNull()
        case "openSpotify":
            let track = payload["track"] as? String ?? ""
            if isTrackID(track) {
                NSWorkspace.shared.open(URL(string: "https://open.spotify.com/track/\(track)")!)
            } else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
                _ = try await NSWorkspace.shared.openApplication(at: app, configuration: .init())
            } else {
                NSWorkspace.shared.open(URL(string: "https://open.spotify.com/")!)
            }
            return NSNull()
        case "connect":
            let clientID = (payload["clientID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard clientID.range(of: "^[a-fA-F0-9]{32}$", options: .regularExpression) != nil else {
                throw SpotifyFailure("Cole o Client ID que aparece no painel do Spotify for Developers.")
            }
            defaults.set(clientID, forKey: draftKey)
            try await connect(clientID: clientID)
            return status
        case "disconnect":
            try SpotifyToken.remove()
            token = nil
            defaults.removeObject(forKey: accountKey)
            defaults.removeObject(forKey: draftKey)
            defaults.removeObject(forKey: roomsKey)
            defaults.removeObject(forKey: reauthorizationKey)
            return status
        case "devices":
            return try await devices().compactMap { device -> [String: Any]? in
                guard let id = device.id, !id.isEmpty else { return nil }
                return ["id": id, "name": device.name, "available": device.available]
            }
        case "bind":
            let room = try readRoom(payload)
            let id = payload["id"] as? String ?? ""
            if id.isEmpty {
                bindings.removeValue(forKey: room.rawValue)
                return status
            }
            guard let device = try await devices().first(where: { $0.id == id && $0.available }) else {
                throw SpotifyFailure("Esse aparelho não está disponível no Spotify Connect.")
            }
            guard !bindings.contains(where: { $0.key != room.rawValue && $0.value.id == id }) else {
                throw SpotifyFailure("Esse Echo já está associado a outro cômodo.")
            }
            bindings[room.rawValue] = EchoBinding(id: id, name: device.name)
            return status
        case "search":
            let query = (payload["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty, query.count <= 200 else { throw SpotifyFailure("Digite o nome de uma música ou artista.") }
            return try await search(query)
        case "play", "pause":
            let room = try readRoom(payload)
            guard let speaker = bindings[room.rawValue] else { throw SpotifyFailure("Selecione o Echo deste cômodo primeiro.") }
            guard let target = speaker.resolve(in: try await devices()), let id = target.id else {
                throw SpotifyFailure("O Echo deste cômodo não está disponível. Inicie o Spotify nele e atualize a lista de aparelhos.")
            }
            var body: [String: Any]?
            if action == "play" {
                let track = payload["track"] as? String ?? ""
                guard isTrackID(track) else { throw SpotifyFailure("Escolha uma faixa do Spotify.") }
                body = ["uris": ["spotify:track:\(track)"]]
            }
            _ = try await request("/me/player/\(action)", ["device_id": id], method: "PUT", body: body)
            return ["name": target.name]
        default:
            throw SpotifyFailure("Comando do Spotify inválido.")
        }
    }

    private func readRoom(_ payload: [String: Any]) throws -> SpotifyRoom {
        guard let room = SpotifyRoom(rawValue: payload["room"] as? String ?? "") else {
            throw SpotifyFailure("Selecione um cômodo com Echo.")
        }
        return room
    }

    private func isTrackID(_ id: String) -> Bool {
        id.range(of: #"\A[A-Za-z0-9]{22}\z"#, options: .regularExpression) != nil
    }

    private func devices() async throws -> [SpotifySpeaker] {
        struct DeviceList: Decodable { let devices: [SpotifySpeaker] }
        return try await JSONDecoder().decode(DeviceList.self, from: request("/me/player/devices")).devices
    }

    private func search(_ query: String) async throws -> [[String: String]] {
        struct Artist: Decodable { let name: String }
        struct Track: Decodable { let id: String; let name: String; let artists: [Artist] }
        struct Page: Decodable { let items: [Track] }
        struct Results: Decodable { let tracks: Page }
        let data = try await request("/search", ["q": query, "type": "track", "limit": "6"])
        return try JSONDecoder().decode(Results.self, from: data).tracks.items.filter { isTrackID($0.id) }.map {
            ["id": $0.id, "name": $0.name, "artist": $0.artists.map(\.name).joined(separator: ", ")]
        }
    }

    private func authorizationText() throws -> String {
        var data = Data(count: 32)
        let result = data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        guard result == errSecSuccess else { throw SpotifyFailure("Não foi possível iniciar uma sessão segura.") }
        return base64URL(data)
    }

    private func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private func connect(clientID: String) async throws {
        let state = try authorizationText()
        let verifier = try authorizationText()
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        let redirect = SpotifyOAuth.redirect.absoluteString
        let url = endpoint("https://accounts.spotify.com/authorize", [
            "response_type": "code", "client_id": clientID, "redirect_uri": redirect,
            "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
            "scope": "user-read-playback-state user-modify-playback-state"
        ])
        guard window != nil else { throw SpotifyFailure("Abra a janela do app para vincular o Spotify.") }
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            authCompletion = continuation
            let completion: ASWebAuthenticationSession.CompletionHandler = { [weak self] url, error in
                Task { @MainActor in
                    if let url {
                        self?.finishAuthorization(.success(url))
                    } else if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                        self?.finishAuthorization(.failure(SpotifyFailure("A janela de autorização foi fechada. Clique em Vincular Spotify para recomeçar.")))
                    } else {
                        self?.finishAuthorization(.failure(SpotifyFailure("O macOS não conseguiu concluir o login no navegador.")))
                    }
                }
            }
            let scheme = SpotifyOAuth.redirect.scheme!
            let session: ASWebAuthenticationSession
            if #available(macOS 14.4, *) {
                session = ASWebAuthenticationSession(url: url, callback: .customScheme(scheme), completionHandler: completion)
            } else {
                session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme, completionHandler: completion)
            }
            session.presentationContextProvider = self
            auth = session
            if !session.start() {
                finishAuthorization(.failure(SpotifyFailure("Não foi possível abrir o login do Spotify.")))
            }
        }
        let code = try SpotifyOAuth.authorizationCode(from: callback, state: state)
        token = try await exchange(clientID: clientID, fields: ["grant_type": "authorization_code", "code": code,
                                                               "redirect_uri": redirect, "code_verifier": verifier])
        let restoring = defaults.bool(forKey: reauthorizationKey) && defaults.string(forKey: accountKey) == clientID
        defaults.set(clientID, forKey: accountKey)
        defaults.removeObject(forKey: reauthorizationKey)
        if !restoring { defaults.removeObject(forKey: roomsKey) }
    }

    private func finishAuthorization(_ result: Result<URL, Error>) {
        let completion = authCompletion
        authCompletion = nil
        auth = nil
        completion?.resume(with: result)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? NSApp.keyWindow ?? NSWindow()
    }

    private func endpoint(_ base: String, _ query: [String: String]) -> URL {
        var components = URLComponents(string: base)!
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        return components.url!
    }

    private func exchange(clientID: String, fields: [String: String], oldRefresh: String? = nil) async throws -> SpotifyToken {
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let form = fields.merging(["client_id": clientID], uniquingKeysWith: { _, new in new }).map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: unreserved)!)"
        }.joined(separator: "&")
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.utf8)
        let (data, response) = try await network.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw SpotifyOAuth.tokenFailure(from: data, refreshing: oldRefresh != nil)
        }
        let result = try JSONDecoder().decode(SpotifyTokenReply.self, from: data)
        guard let refresh = result.refresh_token ?? oldRefresh else {
            throw SpotifyFailure("O Spotify não retornou uma credencial de renovação.")
        }
        let grant = SpotifyToken(clientID: clientID, access: result.access_token, refresh: refresh,
                                 expires: Date().addingTimeInterval(result.expires_in))
        try grant.save()
        return grant
    }

    private func refresh(_ grant: SpotifyToken) async throws -> SpotifyToken {
        do {
            let renewed = try await exchange(clientID: grant.clientID,
                                             fields: ["grant_type": "refresh_token", "refresh_token": grant.refresh],
                                             oldRefresh: grant.refresh)
            token = renewed
            return renewed
        } catch let error as SpotifyFailure where error.reauthorizationRequired {
            token = nil
            defaults.set(true, forKey: reauthorizationKey)
            try SpotifyToken.remove()
            throw error
        }
    }

    private func request(_ path: String, _ query: [String: String] = [:], method: String = "GET",
                         body: [String: Any]? = nil) async throws -> Data {
        guard !defaults.bool(forKey: reauthorizationKey) else {
            throw SpotifyFailure("Vincule sua conta do Spotify para continuar.")
        }
        let saved = try token ?? SpotifyToken.read()
        let expiresSoon = saved.expires.timeIntervalSinceNow < 45
        let grant = expiresSoon ? try await refresh(saved) : saved
        token = grant
        var request = URLRequest(url: endpoint("https://api.spotify.com/v1\(path)", query), timeoutInterval: 15)
        request.httpMethod = method
        request.setValue("Bearer \(grant.access)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        var (data, response) = try await network.data(for: request)
        if !expiresSoon, (response as? HTTPURLResponse)?.statusCode == 401 {
            let renewed = try await refresh(grant)
            request.setValue("Bearer \(renewed.access)", forHTTPHeaderField: "Authorization")
            (data, response) = try await network.data(for: request)
        }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 204: return data
        case 401: throw SpotifyFailure("O Spotify recusou o acesso a este comando. Tente novamente.")
        case 403: throw SpotifyFailure("O Spotify recusou o comando. Confira o Premium e a disponibilidade do aparelho.")
        case 404: throw SpotifyFailure("O Spotify não encontrou o aparelho ou a faixa selecionada.")
        case 429: throw SpotifyFailure("O Spotify recebeu muitas solicitações. Aguarde um pouco e tente novamente.")
        default: throw SpotifyFailure("O Spotify não respondeu como esperado. Tente novamente.")
        }
    }
}
