//
//  Settings.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Settings: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @State var shuffleOn: Bool = true
    @State var repeatOn: Bool = true
    @State var randomByTypeOn: Bool = true

    var body: some View {
        headerView
        NavigationView {
            Form {
                Group {
                    Section(header: Text("MPD Configuration"), content: {
                        Toggle(isOn: $shuffleOn) {
                            Text("Shuffle")
                        }
                        Toggle(isOn: $repeatOn) {
                            Text("Repeat")
                        }
                    })
                    Section(header: Text("General Options"), content: {
                        Toggle(isOn: $randomByTypeOn) {
                            Text("Random Playlist by Type")
                        }
                    })
                }
            }
        }
    }
    
    private var headerView: some View {
        ZStack {
            // Gradient background
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.blue.opacity(0.8),
                    Color.purple.opacity(0.6),
                    Color.clear
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 100)
            
            // Header content
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    if !server.host.isEmpty {
                        Text("Connected to \(server.host):\(server.port)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                connectionButton
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
    }
    
    // MARK: - Connection Button
    private var connectionButton: some View {
        Button(action: showConnectionsSheet) {
            Image(systemName: "app.connected.to.app.below.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .blue.opacity(0.3), radius: 8, x: 0, y: 4)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(1.0)
        .animation(.easeInOut(duration: 0.1), value: false)
    }

    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}
