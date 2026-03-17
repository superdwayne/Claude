//
//  ContentView.swift
//  HeyClaudeApp
//
//  Simple UI - Start/Stop listening for "Hey Claude"
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var audioManager = AudioManager()

    var body: some View {
        VStack(spacing: 40) {
            Spacer()

            // Status
            Text(appState.status)
                .font(.title2)
                .foregroundColor(appState.isListening ? .green : .gray)

            // Mic indicator
            ZStack {
                Circle()
                    .fill(appState.isListening ? Color.purple : Color.gray.opacity(0.3))
                    .frame(width: 120, height: 120)

                Image(systemName: appState.wakeWordDetected ? "checkmark" : (appState.isListening ? "mic.fill" : "mic.slash"))
                    .font(.system(size: 50))
                    .foregroundColor(.white)
            }

            // Start/Stop button
            Button(action: toggleListening) {
                Text(appState.isListening ? "Stop" : "Start")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(width: 200, height: 50)
                    .background(appState.isListening ? Color.red : Color.purple)
                    .cornerRadius(25)
            }
            .disabled(!appState.hasPermissions)

            if !appState.hasPermissions {
                Text("Microphone permission required")
                    .font(.caption)
                    .foregroundColor(.red)
            }

            Text("Say \"Hey Claude\" to open Claude app")
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding()
        .onAppear {
            appState.requestPermissions { _ in }
        }
    }

    private func toggleListening() {
        if appState.isListening {
            audioManager.stopListening()
            appState.isListening = false
            appState.status = "Stopped"
            appState.wakeWordDetected = false
        } else {
            audioManager.startListening(appState: appState)
            appState.isListening = true
            appState.status = "Listening..."
        }
    }
}
