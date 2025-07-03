//
//  Connections.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/26/25.
//

import SwiftUI

struct Connections: View {
    @StateObject private var bonjourService = BonjourService()
    @Environment(\.dismiss) private var dismiss
    @Binding var server: MPDServer

    var body: some View {
        NavigationView {
            NavigationStack {
                VStack {
                    Text("MPD Connections")
                        .font(.largeTitle)
                        .padding(.vertical)
                    VStack(alignment: .leading) {
                        Section(header: Text("Discovered").font(.title2) ) {
                            List {
                                
                                VStack(alignment: .leading)  {
                                    Text("Test")
                                    Text("192.168.50.174")
                                    Text("6600")
                                }
                                .onTapGesture {
                                    server.host = "192.168.50.174"
                                    server.port = 6600
                                    server.name = "Test"
                                    server.id = UUID()
                                    dismiss()
                                }
                                
                                ForEach(bonjourService.servers, id: \.id) { s in
                                        VStack(alignment: .leading)  {
                                            Text(s.name)
                                            Text("\(s.host)")
                                            Text("\(s.port)")
                                        }
                                        .onTapGesture {
                                            server.host = s.host
                                            server.port = s.port
                                            server.name = s.name
                                            server.id = UUID()
                                            dismiss()
                                        }
                                }
                            }
                            .listStyle(.plain)
                        }
                        .padding(.leading)
                        Section(header: Text("Configured").font(.title2)) {
                            List {
                                Text("No devices found")
                            }
                            .listStyle(PlainListStyle())
                        }
                        .padding(.leading)
                    }
                    HStack {
                        NavigationLink(destination: NewConnection()) {
                            Label("Add Connection", systemImage: "app.connected.to.app.below.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        Button {
                            bonjourService.servers.removeAll()
                            bonjourService.startStop()
                            bonjourService.startStop()
                        } label: {
                            Label("Rescan", systemImage: "viewfinder.circle.fill")
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding()
                }
                .onAppear() {
                    bonjourService.startStop()
                    print(documentsUrl)
                    createAlbumArtDir()
                }
            }
        }
    }
}
