// Runs inside the same sandbox as the app to check what macOS lets it do.
// Only ever eats files named "grub-probe-*", which scripts/check-sandbox.sh creates.
import Darwin
import Foundation
import GrubCore

let home = String(cString: getpwuid(getuid()).pointee.pw_dir)
func canList(_ p: String) -> Bool { (try? FileManager.default.contentsOfDirectory(atPath: "\(home)/\(p)")) != nil }
let cleaner = Cleaner(isRunning: { _ in false })

for place in Place.all { print("place \(place.id): \(cleaner.scan(place).count) items") }
for p in ["", "Documents", "Desktop", ".ssh", "www", "Library/Application Support", "Library/Caches"] {
    print("blocked ~/\(p): \(!canList(p))")
}
var address = sockaddr_in()
address.sin_family = sa_family_t(AF_INET); address.sin_port = UInt16(9).bigEndian; address.sin_addr.s_addr = inet_addr("127.0.0.1")
let socketFD = socket(AF_INET, SOCK_STREAM, 0)
let result = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
print("blocked network: \(result != 0 && errno == EPERM)")

for (suffix, way) in [("trash", Disposal.trash), ("permanent", .permanent)] {
    let mine = cleaner.scan(Place.all.first { $0.id == "node-gyp" }!).filter { $0.name == "grub-probe-\(suffix)" }
    let meal = cleaner.eat(mine, disposal: way)
    print("eat \(suffix): \(meal.eaten.count) eaten, refused \(meal.refused.map(\.reason))")
}
