import Foundation

struct StompFrame: Equatable {
    let command: String
    let headers: [String: String]
    let body: String
}

struct StompFrameParser {
    private var buffer = Data()

    mutating func append(_ data: Data) {
        buffer.append(data)
    }

    mutating func next() -> StompFrame? {
        while let first = buffer.first, first == 0x0A {
            buffer.removeFirst()
        }
        guard let nullIndex = buffer.firstIndex(of: 0x00) else { return nil }

        let frameData = buffer[buffer.startIndex..<nullIndex]
        buffer.removeSubrange(buffer.startIndex...nullIndex)

        let frameString = String(decoding: frameData, as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n")

        var lines = frameString.components(separatedBy: "\n")
        guard let command = lines.first, !command.isEmpty else { return nil }
        lines.removeFirst()

        var headers: [String: String] = [:]
        var body = ""
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.isEmpty {
                body = lines.dropFirst(index + 1).joined(separator: "\n")
                break
            }
            if let colon = line.firstIndex(of: ":") {
                let key = String(line[..<colon])
                let value = String(line[line.index(after: colon)...])
                headers[key] = value
            }
            index += 1
        }

        return StompFrame(command: command, headers: headers, body: body)
    }
}
