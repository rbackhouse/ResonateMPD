//
//  Outputs.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 11/30/25.
//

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
