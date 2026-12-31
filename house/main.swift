import AppKit
LoginItem.handleCommand()
let app=NSApplication.shared
let companion=Companion()
app.setActivationPolicy(.accessory)
app.delegate=companion
app.run()
