//
//  AudioManager.swift
//  HeyClaudeApp
//
//  Listens for "Hey Claude" wake word and opens Claude app
//

import AVFoundation
import UIKit
import UserNotifications

class AudioManager: ObservableObject {
    private var audioEngine: AVAudioEngine?
    private var wakeWordDetector: WakeWordDetector?
    private weak var appState: AppState?
    private var audioConverter: AVAudioConverter?
    private var inputSampleRate: Double = 44100.0
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    @Published var isRunning = false

    private let porcupineFrameLength = 512
    private let porcupineSampleRate: Double = 16000.0
    private var audioBuffer: [Int16] = []

    init() {
        audioEngine = AVAudioEngine()
        wakeWordDetector = WakeWordDetector()

        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleInterruption), name: AVAudioSession.interruptionNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func appDidEnterBackground() {
        guard isRunning else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackgroundTask()
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setActive(true)
            if !(audioEngine?.isRunning ?? false) {
                try audioEngine?.start()
            }
        } catch {
            print("Failed to keep audio active in background: \(error)")
        }
    }

    @objc private func appDidBecomeActive() {
        endBackgroundTask()

        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Failed to reactivate audio session: \(error)")
        }

        if isRunning && !(audioEngine?.isRunning ?? false) {
            try? audioEngine?.start()
        }
    }

    private func endBackgroundTask() {
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }

    @objc private func handleInterruption(notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }

        if type == .ended, isRunning {
            do {
                try AVAudioSession.sharedInstance().setActive(true)
                try audioEngine?.start()
            } catch {
                print("Audio restart after interruption failed: \(error)")
            }
        }
    }

    func startListening(appState: AppState) {
        self.appState = appState

        guard let audioEngine = audioEngine else {
            appState.status = "Audio engine error"
            return
        }

        guard wakeWordDetector?.isReady == true else {
            appState.status = "Porcupine not ready"
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers, .allowBluetooth])
            try session.setActive(true)
        } catch {
            appState.status = "Audio session error"
            print("Audio session error: \(error)")
            return
        }

        do {
            let inputNode = audioEngine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)
            inputSampleRate = inputFormat.sampleRate

            guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: porcupineSampleRate, channels: 1, interleaved: false) else {
                return
            }

            audioConverter = AVAudioConverter(from: inputFormat, to: outputFormat)

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
                self?.processAudioBuffer(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRunning = true
            appState.status = "Listening..."
            print("Listening for 'Hey Claude'...")
        } catch {
            appState.status = "Failed to start"
            print("Error: \(error)")
        }
    }

    func stopListening() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        isRunning = false
        audioBuffer.removeAll()

        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        let pcmData = convertBufferToPCM(buffer)

        audioBuffer.append(contentsOf: pcmData)

        while audioBuffer.count >= porcupineFrameLength {
            let frame = Array(audioBuffer.prefix(porcupineFrameLength))
            audioBuffer.removeFirst(porcupineFrameLength)

            if wakeWordDetector?.process(frame) == true {
                DispatchQueue.main.async { [weak self] in
                    self?.appState?.wakeWordDetected = true
                    self?.appState?.status = "Hey Claude detected!"
                    self?.openClaudeApp()

                    // Reset after 2 seconds
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        self?.appState?.wakeWordDetected = false
                        self?.appState?.status = "Listening..."
                        self?.wakeWordDetector?.reset()
                    }
                }
                audioBuffer.removeAll()
                break
            }
        }
    }

    private func convertBufferToPCM(_ buffer: AVAudioPCMBuffer) -> [Int16] {
        guard let converter = audioConverter else { return [] }

        let ratio = porcupineSampleRate / inputSampleRate
        let outputFrameCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1

        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: porcupineSampleRate, channels: 1, interleaved: false),
              let outputBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputFrameCapacity) else {
            return []
        }

        var error: NSError?
        converter.convert(to: outputBuffer, error: &error) { _, outStatus in
            outStatus.pointee = .haveData
            return buffer
        }

        guard let channelData = outputBuffer.floatChannelData else { return [] }
        let channelDataValue = channelData.pointee
        let frameLength = Int(outputBuffer.frameLength)

        return (0..<frameLength).map { i in
            Int16(max(-32768, min(32767, channelDataValue[i] * 32768)))
        }
    }

    private func openClaudeApp() {
        // Haptic feedback
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        if UIApplication.shared.applicationState == .active {
            // Foreground - open Claude directly
            if let url = URL(string: "claude://") {
                UIApplication.shared.open(url) { success in
                    if !success, let webURL = URL(string: "https://claude.ai") {
                        UIApplication.shared.open(webURL)
                    }
                }
            }
        } else {
            // Background - show notification
            let content = UNMutableNotificationContent()
            content.title = "Hey Claude!"
            content.body = "Tap to open Claude"
            content.sound = .default
            content.categoryIdentifier = "WAKE_WORD"

            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}
