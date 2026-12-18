import SwiftUI

@main
struct P0HelloApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Hello World")
                .accessibilityIdentifier("hello-world")
                .padding()
                .onAppear { NSLog("P0_HELLO_WORLD") }
        }
    }
}
