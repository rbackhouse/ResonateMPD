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

struct StreamSheet: View {
    @State private var name: String = ""
    @State private var url: String = ""
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    enum Field {
        case name, url
    }
    
    private var isFormValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        !url.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header section
                    VStack(spacing: 8) {
                        Image(systemName: "badge.plus.radiowaves.forward")
                            .font(.system(size: 48))
                            .foregroundStyle(.blue.gradient)
                        
                        Text("Add Stream URL")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                    }
                    .padding(.top, 20)
                    
                    // Form section
                    VStack(spacing: 16) {
                        CustomTextField(
                            title: "Stream Name",
                            placeholder: "My Radio Station",
                            text: $name,
                            icon: "tag"
                        )
                        .focused($focusedField, equals: .name)
                        .onSubmit { focusedField = .url }
                        
                        CustomTextField(
                            title: "URL",
                            placeholder: "http://myradio.stream",
                            text: $url,
                            icon: "server.rack"
                        )
                    }
                    .padding(.horizontal, 20)
                    
                    Button(action: addStream) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                            Text("Add Stream URL")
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
    
    private func addStream() {
        let trimmedName = "Stream_"+name.trimmingCharacters(in: .whitespacesAndNewlines)
        let client = AddSongsToPlaylistHandler(connectionPool: connectionPool)
        let song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: toBase64(url), album:"", qid: 0, position: 0, name: "")
        Task {
            client.addSongs(songs: [song], playlist: trimmedName)
        }
        dismiss()
    }
}
