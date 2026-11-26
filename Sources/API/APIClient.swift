import Foundation

final class APIClient {
    let baseURL: URL
    var bearerToken: String?
    var onUnauthorized: (() -> Void)?

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(baseURL: URL = Config.apiBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
        self.decoder = APIClient.makeDecoder()
        self.encoder = JSONEncoder()
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)

            let withFractional = ISO8601DateFormatter()
            withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = withFractional.date(from: string) { return date }

            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: string) { return date }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Ungültiges Datum: \(string)"
            )
        }
        return decoder
    }

    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let data = try await perform(path: path, method: "GET", query: query, body: nil)
        return try decode(T.self, from: data)
    }

    func post<T: Decodable>(_ path: String, body: some Encodable) async throws -> T {
        let data = try await perform(path: path, method: "POST", query: [], body: try encoder.encode(body))
        return try decode(T.self, from: data)
    }

    func postNoContent(_ path: String, body: some Encodable) async throws {
        _ = try await perform(path: path, method: "POST", query: [], body: try encoder.encode(body))
    }

    func getData(_ path: String) async throws -> Data {
        try await perform(path: path, method: "GET", query: [], body: nil)
    }

    private func perform(path: String, method: String, query: [URLQueryItem], body: Data?) async throws -> Data {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.network("Ungültige API-Adresse")
        }
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else {
            throw APIError.network("Ungültige Anfrage")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let bearerToken {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.network("Keine Antwort vom Server")
        }

        guard (200..<300).contains(http.statusCode) else {
            let errorBody = try? decoder.decode(APIErrorBody.self, from: data)
            if http.statusCode == 401 {
                onUnauthorized?()
            }
            throw APIError.http(
                statusCode: http.statusCode,
                message: errorBody?.message ?? "Serverfehler (\(http.statusCode))",
                fields: errorBody?.errors ?? [:]
            )
        }

        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }
}
