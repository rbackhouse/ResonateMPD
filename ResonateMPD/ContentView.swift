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
