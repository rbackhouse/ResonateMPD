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

struct Outputs: View {
    @StateObject private var model = OutputsModel()
    @Environment(\.dismiss) private var dismiss
    
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    var body: some View {
        NavigationView {
            Form {
                Group {
                    Section(header: Text("Outputs"), content: {
                        List {
                            ForEach(model.outputs.indices, id: \.self) { index in
                                Toggle(isOn: Binding(
                                    get: { model.outputs[index].enabled },
                                    set: { newValue in withAnimation {
                                        model.outputs[index].enabled = newValue
                                        let client = OutputsHandler(connectionPool: connectionPool)
                                        if newValue {
                                            client.enableOutput(id: model.outputs[index].outputId)
                                        } else {
                                            client.disableOutput(id: model.outputs[index].outputId)
                                        }
                                    }}
                                )) {
                                    Text(model.outputs[index].name)
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Text("Plugin: \(model.outputs[index].plugin)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    })
                    .headerProminence(.increased)
                }
            }
        }
        .onAppear {
            model.setServer(server: server)
            model.setConnectionPool(connectionPool: connectionPool)
            Task {
                await model.fetch()
            }
        }
    }
}

class OutputsModel: ObservableObject, OutputsListener {
    @Published var isLoading = false
    @Published var outputs:[Output] = []
    var server: MPDServer? = nil
    var connectionPool: MPDConnectionPool? = nil

    func setServer(server: MPDServer) {
        self.server = server
    }

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    @MainActor
    func fetch() async {
        guard let connectionPool = connectionPool else {
            ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }
        
        isLoading = true
        
        let client = OutputsHandler(connectionPool: connectionPool)
        client.get(listener: self)
    }
    
    func onOutputs(outputs: [Output]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.3)) {
                self.outputs = outputs
                self.isLoading = false
            }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}
