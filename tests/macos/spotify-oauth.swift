import Foundation

@main
enum SpotifyOAuthTests {
    static func main() throws {
        let base = "homesweethomespotify://callback"
        for url in ["\(base)?code=test%2Bcode&state=expected", "\(base)/?state=expected&code=test%2Bcode"] {
            let code = try SpotifyOAuth.authorizationCode(from: URL(string: url)!, state: "expected")
            precondition(code == "test+code")
        }
        assertRejected("\(base)?code=test&state=other", contains: "não corresponde")
        assertRejected("\(base)?code=test", contains: "não corresponde")
        assertRejected("\(base)?code=test&state=expected&state=other", contains: "não corresponde")
        assertRejected("\(base)?code=test&code=other&state=expected", contains: "sem o código")
        assertRejected("\(base)/unexpected?code=test&state=expected", contains: "endereço diferente")
        assertRejected("\(base):9123?code=test&state=expected", contains: "endereço diferente")
        assertRejected("otherapp://callback?code=test&state=expected", contains: "endereço diferente")
        assertRejected("\(base)?error=access_denied&state=expected", contains: "acesso negado")
        assertRejected("\(base)?error=server_error&state=expected", contains: "falha temporária")

        let failure = SpotifyOAuth.tokenFailure(from: Data(#"{"error":"invalid_client"}"#.utf8), refreshing: false)
        precondition(failure.localizedDescription.contains("Client ID"))
        let invalidGrant = Data(#"{"error":"invalid_grant"}"#.utf8)
        precondition(SpotifyOAuth.tokenFailure(from: invalidGrant, refreshing: true).reauthorizationRequired)
        precondition(!SpotifyOAuth.tokenFailure(from: invalidGrant, refreshing: false).reauthorizationRequired)
        for response in ["", #"{"error":"server_error"}"#, #"{"error":"temporarily_unavailable"}"#] {
            let transient = SpotifyOAuth.tokenFailure(from: Data(response.utf8), refreshing: true)
            precondition(!transient.reauthorizationRequired)
            precondition(transient.localizedDescription.contains("Tente novamente"))
        }
        let refreshConfiguration = SpotifyOAuth.tokenFailure(from: Data(#"{"error":"invalid_client"}"#.utf8), refreshing: true)
        precondition(!refreshConfiguration.reauthorizationRequired)
        print("Spotify callback and token errors verified.")
    }

    static func assertRejected(_ url: String, contains message: String) {
        do {
            _ = try SpotifyOAuth.authorizationCode(from: URL(string: url)!, state: "expected")
            preconditionFailure("Accepted an invalid return URL")
        } catch {
            precondition(error.localizedDescription.contains(message), error.localizedDescription)
        }
    }
}
