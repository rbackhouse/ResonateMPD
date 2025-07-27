//
//  ResonateMPDApp.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/20/25.
//

import SwiftUI

@main
struct ResonateMPDApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: MPDServer.self)
    }
}
