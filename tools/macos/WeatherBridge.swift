import Foundation
import WebKit

final class WeatherBridge: NSObject, WKScriptMessageHandlerWithReply {
    // Use the same city-level coordinates and fields as the browser client in src/local-weather.ts.
    private let endpoint = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=-23.09&longitude=-47.21"
        + "&current=temperature_2m,weather_code,cloud_cover,precipitation,rain,showers,wind_speed_10m,wind_gusts_10m,wind_direction_10m,is_day"
        + "&timeformat=unixtime")!
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, isBundledURL(message.frameInfo.request.url),
              let payload = message.body as? [String: String], payload["action"] == "current" else {
            reply(nil, "Invalid current weather request.")
            return
        }
        session.dataTask(with: endpoint) { data, response, error in
            DispatchQueue.main.async {
                guard error == nil, let response = response as? HTTPURLResponse,
                      response.statusCode == 200, let data, let json = String(data: data, encoding: .utf8) else {
                    reply(nil, "Open-Meteo is unavailable.")
                    return
                }
                reply(json, nil)
            }
        }.resume()
    }
}
