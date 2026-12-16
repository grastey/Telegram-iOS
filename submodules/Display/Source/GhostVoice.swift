import AVFoundation
import Foundation

public struct GhostVoice: Codable {
    public static let presets = ["Мужской", "Женский", "Глубокий бас", "Низкий", "Высокий", "Робот", "Демон"]
    public static let limits = [-12 ... 12, -6 ... 6, -12 ... 12, 0 ... 100]
    public var enabled = false
    public private(set) var index = 0
    public var values = [-3, -2, 2, 100]

    public init() {}

    public mutating func select(_ index: Int) {
        guard Self.presets.indices.contains(index) else { return }
        self.index = index
        self.values = [[-3,-2,2,100], [3,2,-2,100], [-5,-3,8,100], [-4,-1,1,100], [5,1,0,100], [0,0,0,100], [-7,-4,5,100]][index]
    }

    private static let key = "GhostGram.voice.v1"
    public static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: key),
              let result = try? JSONDecoder().decode(Self.self, from: data),
              presets.indices.contains(result.index), result.values.count == 4,
              limits.indices.allSatisfy({ limits[$0].contains(result.values[$0]) }) else { return Self() }
        return result
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// Streaming mono PCM, 48 kHz. The owner serializes all access off the main thread.
/// Varispeed moves the vocal tract spectrum. The following stretcher restores duration
/// and supplies the remaining pitch interval. No file conversion or network access.
public final class GhostVoiceProcessor {
    private let engine = AVAudioEngine()
    private let source = AVAudioPlayerNode()
    private let voice: GhostVoice
    private let format: AVAudioFormat
    private let output: AVAudioPCMBuffer
    private var phase = 0.0
    private var pending = 0
    private var skip = 0
    private var lead = 0
    public static let frames = 960

    public init?(_ voice: GhostVoice) {
        guard voice.values.count == 4, let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1),
              let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 960) else { return nil }
        self.format = format
        self.output = output
        self.voice = voice
        let amount = Float(voice.values[3]) / 100
        let speed = AVAudioUnitVarispeed()
        let pitch = AVAudioUnitTimePitch()
        let bass = AVAudioUnitEQ(numberOfBands: 1)
        let ratio = powf(2, Float(voice.values[1]) * amount / 12)
        speed.rate = ratio
        pitch.rate = 1 / ratio
        pitch.pitch = Float(voice.values[0] - voice.values[1]) * 100 * amount
        pitch.overlap = 8
        bass.bands[0].filterType = .lowShelf
        bass.bands[0].frequency = 190
        bass.bands[0].gain = Float(voice.values[2]) * amount
        bass.bands[0].bypass = false
        bass.globalGain = -max(0, bass.bands[0].gain * 0.45)
        let nodes: [AVAudioNode] = [self.source, speed, pitch, bass]
        for node in nodes { self.engine.attach(node) }
        do {
            let chain = nodes + [self.engine.mainMixerNode]
            for (sourceNode, targetNode) in zip(chain, chain.dropFirst()) {
                if #available(iOS 27.0, macOS 27.0, *) {
                    try self.engine.connectNode(sourceNode, to: targetNode, format: format)
                } else {
                    self.engine.connect(sourceNode, to: targetNode, format: format)
                }
            }
            try self.engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 960)
            self.engine.prepare()
            try self.engine.start()
            if #available(iOS 27.0, macOS 27.0, *) {
                try self.source.playAudio()
            } else {
                self.source.play()
            }
            self.skip = min(12, Int(ceil((pitch.latency + speed.latency) * 50)))
        } catch { return nil }
    }

    deinit { self.engine.stop() }

    public func push(_ input: UnsafePointer<Int16>, emit: (UnsafePointer<Int16>) -> Void) throws {
        try self.schedule(input)
        self.pending += 1
        if self.lead < 4 { self.lead += 1 } else { try self.render(emit) }
    }

    public func finish(_ emit: (UnsafePointer<Int16>) -> Void) throws {
        guard self.pending > 0 else { return }
        for _ in 0 ..< (self.skip + 5) { try self.schedule(nil) }
        while self.pending > 0 { try self.render(emit) }
    }

    private enum Failure: Error { case audio }
    private func schedule(_ input: UnsafePointer<Int16>?) throws {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: self.format, frameCapacity: 960),
              let samples = buffer.floatChannelData?[0] else { throw Failure.audio }
        buffer.frameLength = 960
        for i in 0 ..< 960 { samples[i] = Float(input?[i] ?? 0) / 32768 }
        self.source.scheduleBuffer(buffer, completionHandler: nil)
    }

    private func render(_ emit: (UnsafePointer<Int16>) -> Void) throws {
        var attempts = 0
        while true {
            let status = try self.engine.renderOffline(960, to: self.output)
            if status == .success { break }
            attempts += 1
            guard status == .cannotDoInCurrentContext, attempts < 4 else { throw Failure.audio }
        }
        guard self.output.frameLength == 960, let data = self.output.floatChannelData?[0] else { throw Failure.audio }
        if self.skip > 0 { self.skip -= 1; return }
        let robot = self.voice.index == 5
        let modulated = robot || self.voice.index == 6
        let step = 2 * Double.pi * (robot ? 78 : 31) / 48000
        let mix = Float(self.voice.values[3]) * (robot ? 0.008 : 0.0035)
        var pcm = [Int16](repeating: 0, count: 960)
        for i in pcm.indices {
            var sample = data[i]
            if modulated {
                sample *= 1 - mix + mix * Float(sin(self.phase))
                self.phase += step
                if self.phase >= 2 * Double.pi { self.phase -= 2 * Double.pi }
            }
            pcm[i] = sample.isFinite ? Int16(max(-32767, min(32767, sample * 32767))) : 0
        }
        self.pending -= 1
        pcm.withUnsafeBufferPointer { if let ptr = $0.baseAddress { emit(ptr) } }
    }
}
