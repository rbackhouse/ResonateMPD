//
//  NewConnection.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/3/25.
//

import SwiftUI
import SwiftData

struct NewConnection: View {
    @State private var name: String = ""
    @State private var host: String = ""
    @State private var port: String = ""
    @State private var password: String = ""
    @FocusState private var focusedField: Field?
    @Environment(\.modelContext) var modelContext
    @Environment(\.dismiss) private var dismiss

    enum Field {
        case name, host, port, password
    }
    
    private var isFormValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        !host.trimmingCharacters(in: .whitespaces).isEmpty &&
        !port.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header section
                    VStack(spacing: 8) {
                        Image(systemName: "network")
                            .font(.system(size: 48))
                            .foregroundStyle(.blue.gradient)
                        
                        Text("New MPD Connection")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        
                        Text("Connect to your Music Player Daemon server")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)
                    
                    // Form section
                    VStack(spacing: 16) {
                        CustomTextField(
                            title: "Connection Name",
                            placeholder: "My MPD Server",
                            text: $name,
                            icon: "tag"
                        )
                        .focused($focusedField, equals: .name)
                        .onSubmit { focusedField = .host }
                        
                        CustomTextField(
                            title: "Host",
                            placeholder: "192.168.1.100 or localhost",
                            text: $host,
                            icon: "server.rack"
                        )
                        .focused($focusedField, equals: .host)
                        .onSubmit { focusedField = .port }
                        
                        CustomTextField(
                            title: "Port",
                            placeholder: "6600",
                            text: $port,
                            icon: "network.badge.shield.half.filled"
                        )
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .port)
                        .onSubmit { focusedField = .password }
                        
                        CustomSecureField(
                            title: "Password",
                            placeholder: "Optional",
                            text: $password,
                            icon: "lock"
                        )
                        .focused($focusedField, equals: .password)
                        .onSubmit { if isFormValid { addConnection() } }
                    }
                    .padding(.horizontal, 20)
                    
                    // Action button
                    Button(action: addConnection) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                            Text("Add Connection")
                                .font(.headline)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(.blue.gradient)
                        )
                        .scaleEffect(isFormValid ? 1.0 : 0.98)
                        .animation(.easeInOut(duration: 0.2), value: isFormValid)
                    }
                    .disabled(!isFormValid)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    
                    Spacer(minLength: 20)
                }
            }
            .navigationTitle("Add Connection")
            .navigationBarTitleDisplayMode(.inline)
            .background(Color(.systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .keyboard) {
                    Button("Done") {
                        focusedField = nil
                    }
                }
            }
        }
    }
    
    private func addConnection() {
        print("Adding connection: \(name), \(host):\(port)")
        let server = MPDServer(name: name, host: host, port: Int(port)!, password: password)
        modelContext.insert(server)
        dismiss()
    }
}

struct CustomTextField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let icon: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
            
            TextField(placeholder, text: $text)
                .textFieldStyle(CustomTextFieldStyle())
        }
    }
}

struct CustomSecureField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let icon: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
            
            SecureField(placeholder, text: $text)
                .textFieldStyle(CustomTextFieldStyle())
        }
    }
}

struct CustomTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.systemBackground))
                    .stroke(Color(.systemGray4), lineWidth: 1)
            )
            .font(.body)
    }
}
