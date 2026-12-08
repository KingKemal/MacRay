import AVFoundation
import Foundation
import MacRayCore
import Observation
@preconcurrency import Speech

/// Native macOS voice capture service supporting Apple Speech live streaming dictation
/// with optional Groq Whisper refinement when a Groq key is available.
@MainActor
@Observable
public final class MacRayDesktopVoiceService {
    public private(set) var isRecording: Bool = false
    public private(set) var isTranscribing: Bool = false
    public private(set) var errorMessage: String?

    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recordedFileURL: URL?
    private var audioFile: AVAudioFile?
    private var liveTranscript: String = ""
    private var activeLanguageCode: String = "en"
    private var onUpdate: ((String) -> Void)?
    private var onComplete: ((String) -> Void)?

    public init() {}

    public func toggleRecording(
        languageCode: String,
        groqAPIKey: String?,
        onUpdate: @escaping (String) -> Void,
        onComplete: @escaping (String) -> Void
    ) {
        if isRecording {
            stopRecording(groqAPIKey: groqAPIKey, notifyCompletion: true)
            return
        }
        startRecording(
            languageCode: languageCode,
            onUpdate: onUpdate,
            onComplete: onComplete
        )
    }

    public func stopRecording(groqAPIKey: String? = nil, notifyCompletion: Bool = false) {
        guard isRecording else { return }
        isRecording = false
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        let captured = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let pendingURL = recordedFileURL
        audioFile = nil
        recordedFileURL = nil

        let completeHandler = onComplete
        let updateHandler = onUpdate
        let lang = activeLanguageCode
        if !notifyCompletion {
            if let pendingURL { try? FileManager.default.removeItem(at: pendingURL) }
            onUpdate = nil
            onComplete = nil
            isTranscribing = false
            return
        }

        let cleanKey = SynchronizableKeychainStore.sanitizeSecret(groqAPIKey ?? "")
        if let pendingURL, !cleanKey.isEmpty {
            isTranscribing = true
            Task { @MainActor [weak self] in
                defer {
                    try? FileManager.default.removeItem(at: pendingURL)
                    self?.isTranscribing = false
                }
                let whisperText = await Self.transcribeWithGroqWhisper(
                    fileURL: pendingURL,
                    apiKey: cleanKey,
                    languageCode: lang
                )
                let finalText = (whisperText?.isEmpty == false) ? (whisperText ?? captured) : captured
                if !finalText.isEmpty {
                    updateHandler?(finalText)
                    completeHandler?(finalText)
                }
            }
        } else {
            if let pendingURL { try? FileManager.default.removeItem(at: pendingURL) }
            if !captured.isEmpty {
                completeHandler?(captured)
            }
        }
    }

    private func startRecording(
        languageCode: String,
        onUpdate: @escaping (String) -> Void,
        onComplete: @escaping (String) -> Void
    ) {
        errorMessage = nil
        liveTranscript = ""
        activeLanguageCode = languageCode == "auto" ? "en" : languageCode
        self.onUpdate = onUpdate
        self.onComplete = onComplete

        let authStatus = SFSpeechRecognizer.authorizationStatus()
        if authStatus == .notDetermined {
            SFSpeechRecognizer.requestAuthorization { [weak self] status in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if status == .authorized {
                        self.startRecording(languageCode: languageCode, onUpdate: onUpdate, onComplete: onComplete)
                    } else {
                        self.errorMessage = "Speech recognition permission not granted."
                    }
                }
            }
            return
        }

        guard authStatus == .authorized else {
            errorMessage = "Speech recognition permission denied."
            return
        }

        let locale = Locale(identifier: activeLanguageCode)
        guard let recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(), recognizer.isAvailable else {
            errorMessage = "Speech recognizer unavailable for selected language."
            return
        }

        do {
            audioEngine = AVAudioEngine()
            let inputNode = audioEngine.inputNode
            inputNode.removeTap(onBus: 0)
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 && format.channelCount > 0 else {
                errorMessage = "No microphone input available."
                return
            }

            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("macray_desktop_voice_\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: max(16_000, format.sampleRate),
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
            ]
            let fileRecorder = try? AVAudioFile(
                forWriting: tempURL,
                settings: settings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
            self.recordedFileURL = fileRecorder != nil ? tempURL : nil
            self.audioFile = fileRecorder

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            self.recognitionRequest = request

            let audioWriter = AudioBufferRecorderBox(file: fileRecorder)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
                audioWriter.write(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let formatted = result?.bestTranscription.formattedString
                let isFinal = result?.isFinal ?? false
                let hadError = (error != nil)
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let formatted, !formatted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.liveTranscript = formatted
                        self.onUpdate?(formatted)
                    }
                    if (isFinal || hadError) && self.isRecording {
                        self.stopRecording(notifyCompletion: true)
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            isRecording = false
        }
    }

    private nonisolated static func transcribeWithGroqWhisper(
        fileURL: URL,
        apiKey: String,
        languageCode: String
    ) async -> String? {
        guard let url = URL(string: "https://api.groq.com/openai/v1/audio/transcriptions"),
              let audioData = try? Data(contentsOf: fileURL),
              audioData.count > 1024 else {
            return nil
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 18
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        appendField("model", "whisper-large-v3-turbo")
        let shortLang = String(languageCode.prefix(2))
        if !shortLang.isEmpty && shortLang != "au" {
            appendField("language", shortLang)
        }
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"speech.m4a\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        req.httpBody = body

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let text = obj["text"] as? String else {
                return nil
            }
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }
}

private final class AudioBufferRecorderBox: @unchecked Sendable {
    private let lock = NSLock()
    private let file: AVAudioFile?

    init(file: AVAudioFile?) {
        self.file = file
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        guard let file, buffer.frameLength > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        try? file.write(from: buffer)
    }
}
