import SwiftUI

@main
struct MacInspectProApp: App {
    @StateObject private var store = InspectionStore()

    var body: some Scene {
        WindowGroup("MacInspect Pro") {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 1100, minHeight: 720)
        }
        .commands {
            SidebarCommands()
            InspectionCommands(store: store)
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .frame(width: 620, height: 680)
        }
    }
}
