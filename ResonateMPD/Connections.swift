/*
* The MIT License (MIT)
*
* Copyright (c) 2026 Richard Backhouse
*
* Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
* to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
* and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
* DEALINGS IN THE SOFTWARE.
*/

import SwiftUI
import SwiftData
import NIOPosix

struct Connections: View {
    @StateObject private var bonjourService = BonjourService()
    @Environment(\.dismiss) private var dismiss
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @State private var isScanning = false
    @Query var servers: [MPDServer]
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header
                VStack(spacing: 8) {
                    Text("MPD Connections")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                    
                    Text("Discover and connect to MPD servers")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 20)
                .padding(.horizontal)
                
                // Content
                ScrollView {
                    LazyVStack(spacing: 24) {
                        // Discovered Servers Section
                        serverSection(
                            title: "Discovered Servers",
                            servers: getAllServers(),
                            emptyMessage: isScanning ? "Scanning for servers..." : "No servers found"
                        )
                        
                        // Configured Servers Section
                        serverSection(
                            title: "Configured Servers",
                            servers: servers,
                            emptyMessage: "No configured servers"
                        )
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                }
                
                Spacer()
                
                // Action Buttons
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        NavigationLink(destination: NewConnection()) {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                Text("Add Connection")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.accentColor)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                        }
                        
                        Button(action: rescanServers) {
                            HStack {
                                Image(systemName: isScanning ? "arrow.clockwise" : "arrow.clockwise.circle.fill")
                                    .rotationEffect(.degrees(isScanning ? 360 : 0))
                                    .animation(isScanning ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: isScanning)
                                Text("Rescan")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.secondary.opacity(0.1))
                            .foregroundColor(.primary)
                            .cornerRadius(10)
                        }
                        .disabled(isScanning)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .navigationBarHidden(true)
            .background(Color(UIColor.systemGroupedBackground))
        }
        .onAppear {
            startInitialScan()
        }
        .interactiveDismissDisabled(true)
    }
    
    // MARK: - Helper Views
    
    @ViewBuilder
    private func serverSection(title: String, servers: [MPDServer], emptyMessage: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Spacer()
                
                if title.contains("Discovered") && !servers.isEmpty {
                    Text("\(servers.count) found")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(6)
                }
            }
            
            if servers.isEmpty {
                emptyStateView(message: emptyMessage)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(servers, id: \.id) { server in
                        ServerRow(server: server, discovered: title.contains("Discovered")) {
                            selectServer(server)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private func emptyStateView(message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.circle")
                .font(.system(size: 32))
                .foregroundColor(.secondary)
            
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
    
    // MARK: - Helper Methods
    
    private func getAllServers() -> [MPDServer] {
        let servers = bonjourService.servers
        return servers
    }
    
    private func selectServer(_ selectedServer: MPDServer) {
        if server.host != "" {
            connectionPool.close()
        }
        server = selectedServer
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 4)
        connectionPool = MPDConnectionPool(server: server, eventLoopGroup: group)
        dismiss()
    }
    
    private func rescanServers() {
        withAnimation {
            isScanning = true
        }
        
        bonjourService.servers.removeAll()
        bonjourService.startStop()
        bonjourService.startStop()
        
        // Simulate scanning duration
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation {
                isScanning = false
            }
        }
    }
    
    private func startInitialScan() {
        bonjourService.startStop()
        createAlbumArtDir()
    }
}

// MARK: - Supporting Views

struct ServerRow: View {
    let server: MPDServer
    let discovered: Bool
    let onTap: () -> Void
    @State private var showingAlert = false
    //@State private var testResult: String = ""

    @Environment(\.modelContext) var modelContext

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Server Icon
                Image(systemName: "server.rack")
                    .font(.system(size: 20))
                    .foregroundColor(.accentColor)
                    .frame(width: 32, height: 32)
                    .background(Color.accentColor.opacity(0.1))
                    .cornerRadius(8)
                
                // Server Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(server.name)
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                        Text(server.host)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                    Text(verbatim: "\(server.port)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                }
                .contextMenu {
                    if !discovered {
                        /*
                        Button {
                            let msg = testConnection()
                            testResult = msg
                        } label: {
                            Label("Test Connection", systemImage: "network")
                        }
                        */
                        Button {
                            //modelContext.delete(server)
                            showAlert()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                Spacer()
                
                // Connection Indicator
                Image(systemName: discovered == true ? "chevron.right" : "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(Color(UIColor.systemBackground))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
        .alert(
            "Delete Connection",
            isPresented: $showingAlert
        ) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Are you sure you want to delete '\(server.name)'?")
        }

        /*
        .alert("Test Connection", isPresented: $showingAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(testResult)
        }
        */
    }
    
    private func delete() {
        modelContext.delete(server)
    }
    
    private func showAlert() {
        showingAlert.toggle()
    }

    private func testConnection() -> String {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let connection = MPDConnection(host: server.host, port: server.port, eventLoopGroup: group, password: server.password)
        var msg: String = ""
        var success = false
        connection.connect().whenCompleteBlocking(onto: DispatchQueue.global()) { result in
            showingAlert = true
            switch result {
            case .success(_):
                success = true
                msg = "Connection to \(server.host):\(server.port) succeeded"
            case .failure(let error):
                msg = "Connection to \(server.host):\(server.port) failed : \(error)"
            }
            
        }
        if success {
            let _ = connection.disconnect()
            print("test connection disconnected")
        }
        return msg
    }
}
