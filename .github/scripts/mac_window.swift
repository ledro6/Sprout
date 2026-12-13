import CoreGraphics
import Foundation

// Only check the launched process and visible window bounds. No screen capture permission needed.
let pid = Int(CommandLine.arguments[1])!
for _ in 0..<60 {
    let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
    let visible = list.contains { item in
        guard item[kCGWindowOwnerPID as String] as? Int == pid,
              item[kCGWindowLayer as String] as? Int == 0,
              let bounds = item[kCGWindowBounds as String] as? [String: NSNumber]
        else { return false }
        return (bounds["Width"]?.doubleValue ?? 0) >= 800 && (bounds["Height"]?.doubleValue ?? 0) >= 500
    }
    if visible { exit(0) }
    Thread.sleep(forTimeInterval: 0.5)
}
exit(1)
