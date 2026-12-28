import AppKit
import GrubUI

NSApplication.shared.setActivationPolicy(.accessory)
let output = URL(fileURLWithPath: CommandLine.arguments[1])
if CommandLine.arguments.contains("--readme") {
    try await renderReadme(to: output)
} else if CommandLine.arguments.count > 2 {
    try await renderBig(CommandLine.arguments[2], to: output.appendingPathComponent("big.png"))
} else {
    try renderSnapshots(to: output)
    print(checkClicks())
}
