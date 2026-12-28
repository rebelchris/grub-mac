import Foundation

/// The Trash is off limits to sandboxed apps, so Finder does the work.
/// Only the two fixed scripts below are ever sent; nothing is inserted into them.
enum Bin {
    enum Problem: Error, Equatable { case notAllowed, cancelled, failed(Int) }

    private static let queue = DispatchQueue(label: "grub.finder")

    static func names() async throws -> [String] {
        let list = try await run("tell application id \"com.apple.finder\" to get name of every item of trash")
        guard list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { list.atIndex($0)?.stringValue }.sorted()
    }

    static func empty() async throws {
        _ = try await run("""
            with timeout of 3600 seconds
                tell application id "com.apple.finder" to empty trash
            end timeout
            """)
    }

    private static func run(_ source: StaticString) async throws -> sending NSAppleEventDescriptor {
        let text = "\(source)"
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: text)?.executeAndReturnError(&error)
                if let result, error == nil { continuation.resume(returning: result); return }
                switch error?[NSAppleScript.errorNumber] as? Int ?? 0 {
                case -1743: continuation.resume(throwing: Problem.notAllowed)
                case -128: continuation.resume(throwing: Problem.cancelled)
                case let code: continuation.resume(throwing: Problem.failed(code))
                }
            }
        }
    }
}
