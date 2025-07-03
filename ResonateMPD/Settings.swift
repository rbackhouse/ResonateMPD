//
//  Settings.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Settings: View {
    @Binding var server: MPDServer
    @Binding var isShowingSheet: Bool
    @State var shuffleOn: Bool = true
    @State var repeatOn: Bool = true
    @State var randomByTypeOn: Bool = true

    var body: some View {
        HStack(alignment: .top) {
            Text("Settings")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.leading)
            Spacer()
            Button(action: showConnectionsSheet) {
                HStack {
                    Image(systemName: "app.connected.to.app.below.fill")
                        .padding(.bottom, 2)
                        .padding(.top, 2)
                }
                .frame(maxWidth: 35)
            }
            .buttonStyle(.borderedProminent)
            .padding(.trailing)
        }
        .padding(.leading)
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
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}
