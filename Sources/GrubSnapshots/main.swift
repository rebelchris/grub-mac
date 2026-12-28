import AppKit
import GrubUI

NSApplication.shared.setActivationPolicy(.accessory)
try renderSnapshots(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print(checkClicks())
