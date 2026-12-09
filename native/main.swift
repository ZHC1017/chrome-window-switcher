import Foundation

private let allowedOrigin = "chrome-extension://mlmjnkiaeialmoiomglnnjolemphohme/"
private let maxRequestSize = 4096

private struct Request: Decodable {
    let action: String
    let windowId: Int32?
    let name: String?
}

private struct Reply: Encodable {
    let ok: Bool
    var windows: [BrowserWindow]?
    var error: String?
    var diagnostic: Int?
    var operation: String?
}

private func readExactly(_ count: Int) throws -> Data {
    var data = Data()
    while data.count < count {
        guard let chunk = try FileHandle.standardInput.read(upToCount: count - data.count),
              !chunk.isEmpty else { throw HostFailure.invalidRequest }
        data.append(chunk)
    }
    return data
}

private func receive() throws -> Request {
    let header = try readExactly(4)
    let size = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).littleEndian })
    guard (1...maxRequestSize).contains(size) else { throw HostFailure.invalidRequest }
    return try JSONDecoder().decode(Request.self, from: readExactly(size))
}

private func handle(_ request: Request) throws -> Reply {
    let chrome = try ChromeWindows()
    if request.action == "list" {
        return Reply(ok: true, windows: try chrome.list())
    }
    guard let id = request.windowId, id > 0 else { throw HostFailure.invalidRequest }

    switch request.action {
    case "focus":
        try chrome.focus(id)
    case "rename":
        guard let name = request.name, name.utf16.count <= 60,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw HostFailure.invalidRequest }
        try chrome.rename(id, to: name)
    default:
        throw HostFailure.invalidRequest
    }
    return Reply(ok: true)
}

private func reply(_ message: Reply) throws {
    let bytes = try JSONEncoder().encode(message)
    guard bytes.count < 1_048_576 else { throw HostFailure.automationFailed() }
    var size = UInt32(bytes.count).littleEndian
    try FileHandle.standardOutput.write(contentsOf: withUnsafeBytes(of: &size) { Data($0) })
    try FileHandle.standardOutput.write(contentsOf: bytes)
}

// Native messaging starts a fresh process for each request.
guard CommandLine.arguments.dropFirst().first == allowedOrigin else { exit(1) }
do {
    let request = try receive()
    try reply(handle(request))
} catch let failure as HostFailure {
    var message = Reply(ok: false, error: failure.code)
    if case .automationFailed(let code, let operation) = failure {
        message.diagnostic = code
        message.operation = operation
    }
    try? reply(message)
} catch {
    try? reply(Reply(ok: false, error: HostFailure.invalidRequest.code))
}
