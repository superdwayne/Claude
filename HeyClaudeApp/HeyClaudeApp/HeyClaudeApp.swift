//
//  HeyClaudeApp.swift
//  HeyClaudeApp
//
//  Simple voice assistant - say "Hey Claude" to open Claude app
//

import SwiftUI
import AVFoundation
import UserNotifications
import UIKit

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self

        // Register notification action
        let openAction = UNNotificationAction(identifier: "OPEN_CLAUDE", title: "Open Claude", options: [.foreground])
        let category = UNNotificationCategory(identifier: "WAKE_WORD", actions: [openAction], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])

        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.content.categoryIdentifier == "WAKE_WORD" {
            if let url = URL(string: "claude://") {
                UIApplication.shared.open(url) { success in
                    if !success, let webURL = URL(string: "https://claude.ai") {
                        UIApplication.shared.open(webURL)
                    }
                }
            }
        }
        completionHandler()
    }
}

@main
struct HeyClaudeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    init() {
        configureAudioSession()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
        }
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
        } catch {
            print("Audio session error: \(error)")
        }
    }
}

class AppState: ObservableObject {
    @Published var isListening = false
    @Published var status = "Tap Start"
    @Published var wakeWordDetected = false
    @Published var hasPermissions = false

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                self.hasPermissions = granted
                completion(granted)
            }
        }
    }
}
