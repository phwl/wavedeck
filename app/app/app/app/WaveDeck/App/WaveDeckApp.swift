import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct WaveDeckApp: App {
    /// One store for the whole app, shared by the main window and (on the Mac) the Packet window.
    @StateObject private var store = RadioStore()
    #if os(macOS)
    @NSApplicationDelegateAdaptor(WaveDeckAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .preferredColorScheme(.dark)
        }
        #if os(macOS)
        // On the Mac, Packet is its own window, so it can be moved beside the main one.
        // (On the iPad it opens as a panel at the side of the main window.)
        Window("Packet", id: PacketView.windowID) {
            PacketView(store: store, packet: store.packet, recorder: store.recorder,
                       messages: store.packet.messages)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 820, height: 640)
        #endif
    }
}

#if os(macOS)
/// Quits the Mac app once its last window has closed, as single-window Mac apps do, rather
/// than leaving it running with no window.
final class WaveDeckAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
