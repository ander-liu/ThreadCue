import AppKit
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let desktop = Desktop()
app.delegate = desktop
app.run()
