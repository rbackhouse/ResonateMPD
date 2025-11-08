//
//  ContentView.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/20/25.
//

import SwiftUI
import NIOPosix

struct ClearButton: ViewModifier
{
    @Binding var text: String
    
    public func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            content
            if !text.isEmpty {
                Button(action:{
                    self.text = ""
                }){
                    Image(systemName: "delete.left")
                        .padding(.trailing, 20)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
            }
        }
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var errorModel = ErrorModel.shared
    @State var isShowingSheet = false
    @State var server = MPDServer(
        name: "",
        host: "",
        port: 6600,
        password: nil
    )

    @State var connectionPool = MPDConnectionPool(server: MPDServer(
        name: "",
        host: "",
        port: 6600,
        password: nil
    ), eventLoopGroup: MultiThreadedEventLoopGroup(numberOfThreads: 4))

    var body: some View {
        TabView {
            Tab("Play", systemImage: "music.quarternote.3") {
                Playing(server: $server, connectionPool: $connectionPool, isShowingSheet: $isShowingSheet)
            }
            Tab("Browse", systemImage: "list.bullet") {
                Browse(server: self.$server, connectionPool: $connectionPool, isShowingSheet: $isShowingSheet)
            }
            Tab("Search", systemImage: "magnifyingglass") {
                Search(server: self.$server, connectionPool: $connectionPool, isShowingSheet: $isShowingSheet)
            }
            Tab("Files", systemImage: "folder") {
                Files(server: self.$server, connectionPool: $connectionPool, isShowingSheet: $isShowingSheet, uri: "")
            }
            Tab("Setting", systemImage: "gearshape") {
                Settings(server: self.$server, connectionPool: $connectionPool, isShowingSheet: $isShowingSheet)
            }
        }
        .alert(
            "MPD Error",
            isPresented: $errorModel.showingError
        ) {
            Button("Ok", action: dismiss)
        } message: {
            Text(errorModel.errorMessage)
        }
        .sheet(isPresented: $isShowingSheet) {
        } content: {
            Connections(server: self.$server, connectionPool: $connectionPool)
        }
        .onAppear {
            isShowingSheet = true
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .background {
                if server.host != "" {
                    connectionPool.close()
                }
            } else if newPhase == .active {
                if server.host != "" {
                    server = MPDServer(
                        name: server.name,
                        host: server.host,
                        port: server.port,
                        password: server.password
                    )
                    let group = MultiThreadedEventLoopGroup(numberOfThreads: 4)
                    connectionPool = MPDConnectionPool(server: server, eventLoopGroup: group)
                }
            }
        }
    }
    
    func dismiss() {
        errorModel.showingError.toggle()
    }
}

@MainActor class ErrorModel : ObservableObject {
    @Published var showingError = false
    @Published var errorMessage = ""

    static let shared = ErrorModel()
    
    func showError(_ errmsg: String) {
        self.showingError.toggle()
        self.errorMessage = errmsg
    }
}
