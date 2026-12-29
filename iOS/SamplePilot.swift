#if DEBUG && targetEnvironment(simulator)
import Foundation

enum SamplePilot {
    // Only a developer-launched simulator may send the generated example to the Mac pilot.
    static func send(_ review: Review, to address: String) async throws -> Proposal {
        guard let endpoint = URL(string: address), endpoint.scheme == "http", endpoint.host == "127.0.0.1",
              review.events.isEmpty, review.frames.count == 4 else { throw VisionError.invalidEvents }
        let payload = try VisionClient(apiKey: "fixture").makeRequest(review)
        var request = URLRequest(url: endpoint, timeoutInterval: 19)
        request.httpMethod = "POST"
        request.httpBody = payload.httpBody
        let session = URLSession(configuration: VisionClient.sessionConfiguration(), delegate: VisionRedirectBlocker(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw VisionError.network }
        return try VisionClient.parseProposal(data)
    }
}
#endif
