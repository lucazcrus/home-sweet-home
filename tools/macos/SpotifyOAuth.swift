import Foundation

struct SpotifyFailure: LocalizedError {
    let errorDescription: String?
    let reauthorizationRequired: Bool

    init(_ message: String, reauthorizationRequired: Bool = false) {
        errorDescription = message
        self.reauthorizationRequired = reauthorizationRequired
    }
}

enum SpotifyOAuth {
    static let redirect = URL(string: "homesweethomespotify://callback")!

    static func authorizationCode(from callback: URL, state: String) throws -> String {
        guard let response = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              response.scheme?.lowercased() == redirect.scheme,
              response.host?.lowercased() == redirect.host,
              response.percentEncodedPath.isEmpty || response.percentEncodedPath == "/",
              response.port == nil, response.user == nil, response.password == nil else {
            throw SpotifyFailure("O navegador retornou um endereço diferente do esperado para o Home Sweet Home.")
        }
        let items = response.queryItems ?? []
        let states = items.filter { $0.name == "state" }
        guard states.count == 1, states[0].value == state else {
            throw SpotifyFailure("O retorno não corresponde a esta tentativa de login. Feche a página de login anterior e use Vincular Spotify de novo.")
        }
        if let error = items.first(where: { $0.name == "error" }) {
            switch error.value {
            case "access_denied":
                throw SpotifyFailure("O Spotify retornou acesso negado. Na página de autorização, confira a conta Premium usada no painel e aprove o acesso para continuar.")
            case "invalid_scope":
                throw SpotifyFailure("O Spotify recusou as permissões de reprodução pedidas pelo app. Confira se o cadastro tem acesso à Web API.")
            case "server_error", "temporarily_unavailable":
                throw SpotifyFailure("O Spotify informou uma falha temporária na autorização. Tente novamente em alguns instantes.")
            default:
                throw SpotifyFailure("O Spotify recusou a autorização. Confira se o navegador usa a mesma conta Premium do painel de desenvolvedores.")
            }
        }
        let codes = items.filter { $0.name == "code" }
        guard codes.count == 1, let code = codes[0].value, !code.isEmpty else {
            throw SpotifyFailure("A página voltou ao app sem o código de autorização. Abra Vincular Spotify e conclua a aprovação no navegador.")
        }
        return code
    }

    static func tokenFailure(from data: Data, refreshing: Bool) -> SpotifyFailure {
        struct OAuthError: Decodable { let error: String }
        switch (try? JSONDecoder().decode(OAuthError.self, from: data))?.error {
        case "invalid_client":
            return SpotifyFailure("O Spotify recusou o Client ID. Confira se ele pertence ao app Home Sweet Home no painel de desenvolvedores.")
        case "invalid_grant":
            if refreshing {
                return SpotifyFailure("A autorização do Spotify expirou ou foi revogada. Vincule sua conta novamente.",
                                      reauthorizationRequired: true)
            }
            return SpotifyFailure("O Spotify recusou o código de autorização. Inicie uma nova vinculação pelo Home Sweet Home.")
        default:
            if refreshing {
                return SpotifyFailure("O Spotify não conseguiu renovar a sessão agora. Tente novamente em instantes.")
            }
            return SpotifyFailure("O Spotify recebeu o retorno do navegador, mas não abriu a sessão. Tente vincular novamente.")
        }
    }
}
