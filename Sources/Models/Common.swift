import Foundation

struct PagedResponse<Item: Decodable>: Decodable {
    let pageSize: Int
    let totalCount: Int
    let pageNumber: Int
    let totalPages: Int
    let data: [Item]
}

struct APIErrorBody: Decodable {
    let status: String?
    let statusCode: Int?
    let timestamp: String?
    let message: String?
    let errors: [String: String]?
}

enum APIError: Error, LocalizedError, Equatable {
    case http(statusCode: Int, message: String, fields: [String: String])
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case let .http(_, message, fields):
            if !fields.isEmpty {
                return fields
                    .sorted { $0.key < $1.key }
                    .map { "\($0.key): \($0.value)" }
                    .joined(separator: "\n")
            }
            return message
        case let .network(message), let .decoding(message):
            return message
        }
    }
}
