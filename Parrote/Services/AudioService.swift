import AVFoundation
import CoreAudio
import AudioToolbox
import Foundation

/// A discovered audio input device.
struct AudioInputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String
}

/// Records audio from the microphone to a 16kHz mono WAV file,
/// publishing RMS levels for waveform visualization.
final class AudioService {

    // MARK: - Device Enumeration

    /// Lists all audio input devices on the system.
    static func listInputDevices() -> [AudioInputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize
        ) == noErr else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &deviceIDs
        ) == noErr else { return [] }

        var result: [AudioInputDevice] = []

        for deviceID in deviceIDs {
            // Skip devices with no input streams
            var streamAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            AudioObjectGetPropertyDataSize(deviceID, &streamAddress, 0, nil, &streamSize)
            if streamSize == 0 { continue }

            // Device name
            var nameAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceNameCFString,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var name: CFString = "" as CFString
            var nameSize = UInt32(MemoryLayout<CFString>.size)
            AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, &name)

            // Device UID
            var uidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceUID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var uid: CFString = "" as CFString
            var uidSize = UInt32(MemoryLayout<CFString>.size)
            AudioObjectGetPropertyData(deviceID, &uidAddr, 0, nil, &uidSize, &uid)

            result.append(AudioInputDevice(id: deviceID, uid: uid as String, name: name as String))
        }

        return result
    }

    /// Returns the name of the system default input device.
    static func defaultInputDeviceName() -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID
        ) == noErr else { return "System Default" }

        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var nameSize = UInt32(MemoryLayout<CFString>.size)
        AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, &name)
        return name as String
    }

    /// Resolves a device UID to its AudioDeviceID.
    private static func deviceID(forUID uid: String) -> AudioDeviceID? {
        listInputDevices().first(where: { $0.uid == uid })?.id
    }
    private var audioEngine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private var tempFileURL: URL?

    /// Rolling audio levels (RMS) for waveform display. Updated on main thread.
    private(set) var onLevelsUpdate: (([Float]) -> Void)?
    private var levels: [Float] = []
    private let maxLevelSamples = 60

    /// Target format: 16kHz mono Float32
    private let targetSampleRate: Double = 16000
    private let targetChannels: AVAudioChannelCount = 1

    func setLevelsHandler(_ handler: @escaping ([Float]) -> Void) {
        onLevelsUpdate = handler
    }

    func startRecording(deviceUID: String? = nil) throws {
        let engine = AVAudioEngine()

        // Set specific input device before reading format
        if let uid = deviceUID, !uid.isEmpty,
           let deviceID = Self.deviceID(forUID: uid),
           let audioUnit = engine.inputNode.audioUnit {
            var devID = deviceID
            AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global, 0,
                &devID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
        }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        // Create target format for 16kHz mono
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: targetSampleRate,
            channels: targetChannels,
            interleaved: false
        ) else {
            throw ParroteError.audioFormatError
        }

        // Create temp file
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("wav")

        let outputFile = try AVAudioFile(
            forWriting: tempURL,
            settings: targetFormat.settings
        )

        // Create converter from device format to target format
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw ParroteError.audioConverterError
        }

        levels = []

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            // Calculate RMS for waveform
            let rms = self.calculateRMS(buffer: buffer)
            self.appendLevel(rms)

            // Convert and write to file
            let frameCapacity = AVAudioFrameCount(
                Double(buffer.frameLength) * targetFormat.sampleRate / inputFormat.sampleRate
            )
            guard frameCapacity > 0,
                  let convertedBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity)
            else { return }

            var error: NSError?
            let status = converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }

            if status == .haveData {
                try? outputFile.write(from: convertedBuffer)
            }
        }

        engine.prepare()
        try engine.start()

        self.audioEngine = engine
        self.audioFile = outputFile
        self.tempFileURL = tempURL
    }

    /// Stop recording and return the URL of the recorded WAV file.
    func stopRecording() -> URL? {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        audioFile = nil

        let url = tempFileURL
        tempFileURL = nil
        levels = []
        return url
    }

    /// Duration of the current temp file (if exists), in seconds.
    func recordingDuration() -> TimeInterval? {
        guard let url = tempFileURL,
              let file = try? AVAudioFile(forReading: url)
        else { return nil }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    // MARK: - Private

    private func calculateRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let frames = Int(buffer.frameLength)
        let data = channelData[0]

        var sum: Float = 0
        for i in 0..<frames {
            sum += data[i] * data[i]
        }

        let rms = sqrt(sum / Float(max(frames, 1)))

        // Use logarithmic scaling for better sensitivity to quiet/slow speech.
        // dB range: -60 dB (silence) to 0 dB (max), mapped to 0–1.
        let noiseFloor: Float = -50
        let db = 20 * log10(max(rms, 1e-6))
        let normalized = max((db - noiseFloor) / -noiseFloor, 0)

        // Apply power curve to boost quiet levels
        return min(pow(normalized, 0.6), 1.0)
    }

    /// Smoothing decay factor — bars fall off gradually instead of dropping instantly.
    private let decayRate: Float = 0.4

    private func appendLevel(_ level: Float) {
        // Apply decay: new level is at least `decayRate * previous`, so bars fade out smoothly.
        let previous = levels.last ?? 0
        let smoothed = max(level, previous * decayRate)

        levels.append(smoothed)
        if levels.count > maxLevelSamples {
            levels.removeFirst(levels.count - maxLevelSamples)
        }

        let currentLevels = levels
        DispatchQueue.main.async { [weak self] in
            self?.onLevelsUpdate?(currentLevels)
        }
    }
}
