import AVFoundation
import QuartzCore
import Combine

@MainActor final class BellAudio {
    private let engine = AVAudioEngine()
    private let music = AVAudioPlayerNode()
    private var voices: [AVAudioPlayerNode] = []
    private var samples: [AVAudioPCMBuffer] = []
    private var pentatonicSamples: [AVAudioPCMBuffer] = []
    private var musicFile: AVAudioFile?
    private var nextVoice = 0
    private(set) var available = false
    private(set) var pentatonicAvailable = false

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

            do {
                pentatonicSamples = try PentaNote.all.map { note -> AVAudioPCMBuffer in
                    let file = try audioFile(named: note.sample)
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                        frameCapacity: AVAudioFrameCount(file.length)) else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    try file.read(into: buffer)
                    return buffer
                }
                pentatonicAvailable = available && !pentatonicSamples.isEmpty
            } catch {
                pentatonicSamples = []
                pentatonicAvailable = false
                NSLog("BellAudio: pentatonic setup failed: %@", String(describing: error))
            }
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

    func strikeNote(_ index: Int, volume: Double) {
        guard available, pentatonicSamples.indices.contains(index), startEngineIfNeeded() else { return }
        let node = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        node.volume = Float(volume * 0.38)
        node.scheduleBuffer(pentatonicSamples[index], at: nil, options: .interrupts, completionHandler: nil)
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

    func shutdown() {
        music.stop()
        voices.forEach { $0.stop() }
        engine.stop()
        available = false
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

@MainActor final class PiecePlayer: ObservableObject {
    @Published private(set) var currentID: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var progress = 0.0
    @Published private(set) var missing = false
    private var player: AVAudioPlayer?
    private var ticker: Task<Void, Never>?

    func hasAudio(for piece: MusicPiece) -> Bool { audioFile(for: piece) != nil }

    func toggle(_ piece: MusicPiece) {
        if currentID == piece.id, let player = player {
            if player.isPlaying {
                player.pause()
                isPlaying = false
                stopTimer()
            } else {
                if player.duration > 0, player.currentTime >= player.duration - 0.05 {
                    player.currentTime = 0
                    progress = 0
                }
                player.play()
                isPlaying = true
                startTimer()
            }
            return
        }
        stop()
        guard let url = audioFile(for: piece) else {
            missing = true
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: .mixWithOthers)
            #if targetEnvironment(simulator)
            // Larger IO buffer smooths out simulated-device playback of long MP3s.
            try? session.setPreferredIOBufferDuration(0.1)
            #endif
            try session.setActive(true)
            let audio = try AVAudioPlayer(contentsOf: url)
            audio.prepareToPlay()
            player = audio
            audio.play()
            currentID = piece.id
            isPlaying = true
            missing = false
            startTimer()
        } catch {
            NSLog("PiecePlayer: failed for %@: %@", piece.id, String(describing: error))
            missing = true
        }
    }

    func stop() {
        player?.stop()
        player = nil
        currentID = nil
        isPlaying = false
        progress = 0
        stopTimer()
    }

    private func audioFile(for piece: MusicPiece) -> URL? {
        for ext in ["mp3", "m4a", "wav", "aiff", "caf"] {
            if let url = Bundle.main.url(forResource: piece.audioName, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    private func startTimer() {
        stopTimer()
        ticker = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1000))
                self.refresh()
            }
        }
    }

    private func stopTimer() {
        ticker?.cancel()
        ticker = nil
    }

    private func refresh() {
        guard let player = player, player.duration > 0 else { return }
        progress = player.currentTime / player.duration
        if !player.isPlaying, isPlaying { isPlaying = false }
    }
}
