import SwiftUI

@main
struct CabinCareCrewApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = RequestStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            BoardView()
                .environment(store)
                .tint(.navy)
                .onAppear {
                    store.start()
                    Alerts.requestPermission()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { store.resume() }
                }
        }
    }
}

extension Color {
    static let navy = Color(red: 0.078, green: 0.184, blue: 0.306)     // #142f4e
    static let cabinBlue = Color(red: 0.161, green: 0.365, blue: 0.533) // #295d88
    static let gold = Color(red: 0.788, green: 0.667, blue: 0.451)     // #c9aa73
}
