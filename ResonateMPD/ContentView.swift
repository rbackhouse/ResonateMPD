//
//  ContentView.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/20/25.
//

import SwiftUI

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
    @StateObject private var errorModel = ErrorModel.shared
    @State var isShowingSheet = false
    @State var server = MPDServer(
        id: UUID(),
        name: "",
        host: "",
        port: 6600
    )

    var body: some View {
        TabView {
            Tab("Play", systemImage: "music.quarternote.3") {
                Playing(server: $server, isShowingSheet: $isShowingSheet)
            }
            Tab("Browse", systemImage: "list.bullet") {
                Browse(server: self.$server, isShowingSheet: $isShowingSheet)
            }
            Tab("Search", systemImage: "magnifyingglass") {
                Search(server: self.$server, isShowingSheet: $isShowingSheet)
            }
            Tab("Files", systemImage: "folder") {
                Files(server: self.$server, isShowingSheet: $isShowingSheet, uri: "")
            }
            Tab("Setting", systemImage: "gearshape") {
                Settings(server: self.$server, isShowingSheet: $isShowingSheet)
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
            Connections(server: self.$server)
        }
        .onAppear {
            isShowingSheet = true
        }
    }
    
    func dismiss() {
        errorModel.showingError.toggle()
    }
}

class ErrorModel : ObservableObject {
    @Published var showingError = false
    @Published var errorMessage = ""

    static let shared = ErrorModel()
    
    func showError(_ errmsg: String) {
        self.showingError.toggle()
        self.errorMessage = errmsg
    }
}
