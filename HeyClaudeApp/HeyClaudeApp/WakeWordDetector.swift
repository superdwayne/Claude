//
//  WakeWordDetector.swift
//  HeyClaudeApp
//
//  Picovoice Porcupine integration for wake word detection
//

import Foundation
import Porcupine

class WakeWordDetector: ObservableObject {
    @Published var isDetected: Bool = false
    @Published var isReady: Bool = false

    private var porcupine: Porcupine?
    private var accessKey: String = ""
    
    // Picovoice access key from https://console.picovoice.ai/
    private let defaultAccessKey = "OZkBhRkur1aU4H0Q7Hn5Qz9WHPtk2Rftai5IHT7jLdDJL01PsZdQ8A=="

    init() {
        accessKey = defaultAccessKey
        print("🔑 Access key loaded (length: \(accessKey.count))")
        setupPorcupine()
    }
    
    private func setupPorcupine() {
        guard !accessKey.isEmpty else {
            print("❌ Cannot initialize Porcupine without access key")
            return
        }
        
        print("🔑 Using access key: \(accessKey.prefix(8))... (length: \(accessKey.count))")
        
        guard let modelPath = Bundle.main.path(forResource: "Hey-Claude_en_ios_v4_0_0", ofType: "ppn") else {
            print("❌ Could not find Hey-Claude_en_ios_v4_0_0.ppn in bundle")
            return
        }
        
        print("📁 Found model at: \(modelPath)")

        // First test with a built-in keyword to verify access key works
        do {
            let testPorcupine = try Porcupine(
                accessKey: accessKey,
                keyword: .heySiri
            )
            testPorcupine.delete()
            print("✅ Access key validated with built-in keyword")
        } catch {
            print("❌ Access key validation failed: \(error.localizedDescription)")
        }

        do {
            porcupine = try Porcupine(
                accessKey: accessKey,
                keywordPaths: [modelPath]
            )
            isReady = true
            print("✅ Porcupine initialized with Hey Claude wake word model")
        } catch let error as PorcupineError {
            isReady = false
            print("❌ Porcupine error: \(error.name)")
            print("   Full error: \(error.errorDescription ?? "unknown")")
            print("   Key first char: '\(accessKey.prefix(1))' (ascii: \(accessKey.unicodeScalars.first?.value ?? 0))")
            print("   Full key (first 20): \(accessKey.prefix(20))...")
            print("   Model exists: \(FileManager.default.fileExists(atPath: modelPath))")
            print("   Model size: \(try? FileManager.default.attributesOfItem(atPath: modelPath)[.size] as? Int ?? 0) bytes")
        } catch {
            print("❌ Failed to initialize Porcupine: \(error)")
        }
    }
    
    func setup(accessKey: String) throws {
        self.accessKey = accessKey
        
        guard let modelPath = Bundle.main.path(forResource: "Hey-Claude_en_ios_v4_0_0", ofType: "ppn") else {
            throw NSError(domain: "WakeWordDetector", code: 1, userInfo: [NSLocalizedDescriptionKey: "Wake word model file not found"])
        }
        
        porcupine = try Porcupine(
            accessKey: accessKey,
            keywordPaths: [modelPath]
        )
        print("✅ Porcupine initialized with access key")
    }
    
    func process(_ pcmData: [Int16]) -> Bool {
        guard let porcupine = porcupine else {
            return false
        }
        
        do {
            let keywordIndex = try porcupine.process(pcm: pcmData)
            if keywordIndex >= 0 {
                DispatchQueue.main.async {
                    self.isDetected = true
                }
                print("🎤 Wake word 'Hey Claude' detected!")
                return true
            }
        } catch {
            print("❌ Error processing audio: \(error)")
        }
        
        return false
    }
    
    func reset() {
        isDetected = false
    }
    
    deinit {
        porcupine?.delete()
    }
}
