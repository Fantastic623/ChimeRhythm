import AVFoundation
import QuartzCore

@MainActor final class BellAudio {
    private let engine = AVAudioEngine()
    private let music = AVAudioPlayerNode()
    private var voices: [AVAudioPlayerNode] = []
    private var samples: [AVAudioPCMBuffer] = []
    private var musicFile: AVAudioFile?
    private var nextVoice = 0
    private(set) var available = false

    func prepare(song: Song? = nil) {
        if !voices.isEmpty {
            startEngineIfNeeded()
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            #if targetEnvironment(simulator)
            // Give the simulated audio device more time to fill each buffer.
            try? session.setPreferredIOBufferDuration(0.025)
            #endif
            let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
            let loadedSamples = try Bell.all.map { bell -> AVAudioPCMBuffer in
                let file = try audioFile(named: bell.sample)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                    frameCapacity: AVAudioFrameCount(file.length)) else {
                    throw CocoaError(.fileReadUnknown)
                }
                try file.read(into: buffer)
                return buffer
            }
            let loadedMusic = try song.map { try audioFile(named: $0.id) }

            for _ in 0..<8 {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
                voices.append(node)
            }
            engine.attach(music)
            engine.connect(music, to: engine.mainMixerNode, format: format)
            samples = loadedSamples
            musicFile = loadedMusic
            startEngineIfNeeded()
        } catch {
            NSLog("BellAudio: setup failed: %@", String(describing: error))
        }
    }

    private func audioFile(named name: String) throws -> AVAudioFile {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).wav"])
        }
        return try AVAudioFile(forReading: url)
    }

    @discardableResult
    private func startEngineIfNeeded() -> Bool {
        if engine.isRunning { return true }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
            available = true
        } catch {
            available = false
            NSLog("BellAudio: engine start failed: %@", String(describing: error))
        }
        return available
    }

    func strike(_ track: Int, volume: Double) {
        guard available, samples.indices.contains(track), startEngineIfNeeded() else { return }
        let node = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        node.volume = Float(volume * 0.38)
        node.scheduleBuffer(samples[track], at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying { node.play() }
    }

    func playMusic(from milliseconds: Double, volume: Double) {
        guard let file = musicFile, startEngineIfNeeded() else { return }
        music.stop()
        let frame = AVAudioFramePosition(max(0, milliseconds) * file.processingFormat.sampleRate / 1000)
        guard frame < file.length else { return }
        music.volume = Float(volume * 0.65)
        music.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(file.length - frame),
                              at: nil, completionHandler: nil)
        music.play()
    }

    func pause() {
        music.stop()
        voices.forEach { $0.stop() }
        engine.pause()
    }
}

struct GameClock {
    var elapsed = 0.0
    private var started: CFTimeInterval?
    var time: Double { elapsed + (started.map { (CACurrentMediaTime() - $0) * 1000 } ?? 0) }
    var running: Bool { started != nil }

    mutating func resume() {
        guard started == nil else { return }
        started = CACurrentMediaTime()
    }

    mutating func pause() {
        elapsed = time
        started = nil
    }
}
