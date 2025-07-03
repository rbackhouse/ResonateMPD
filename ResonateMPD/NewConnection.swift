//
//  NewConnection.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/3/25.
//

import SwiftUI

struct NewConnection: View {
    @State private var name: String = ""
    @State private var host: String = ""
    @State private var port: String = ""
    @State private var password: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                TextField("Host", text: $host)
                TextField("Port", text: $port)
                SecureField("Password (if required by MPD Server", text: $password)
                Button("Add") {
                    
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .navigationTitle("Add Connection")

    }
}
