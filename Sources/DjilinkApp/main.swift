import Foundation

// Otherwise AppKit treats stray launch arguments as files to open and suppresses the window.
UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
DjilinkApplication.main()
