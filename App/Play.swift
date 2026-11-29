import SwiftUI
import UIKit
import AVFoundation
import Combine

struct SessionSnapshot: Codable {
    let chartID: String
    let elapsed: Double
    let judge: Judge
}

@MainActor struct SongPicker: View {
    private struct GameSelection: Identifiable {
        let song: Song
        let chart: Chart
        let snapshot: SessionSnapshot?

        var id: String { chart.id }
    }

    @State private var difficulty = Difficulty.ya
    @State private var expanded: String?
    @State private var selection: GameSelection?
    @State private var returnsHomeAfterGame = false
    @AppStorage("records") private var data = Data()
    @AppStorage("session") private var resumeData = Data()
    private let returnHome: @MainActor () -> Void

    private static let catalog: [String: Chart] = {
        Dictionary(uniqueKeysWithValues: Song.all.flatMap { song in
            Difficulty.allCases.compactMap { mode in Chart.load(song, mode).map { ($0.id, $0) } }
        })
    }()

    init(returnHome: @escaping @MainActor () -> Void) {
        self.returnHome = returnHome
    }

    var body: some View {
        let saved = (try? JSONDecoder().decode(SaveData.self, from: data)) ?? SaveData()
        Screen {
            difficultyPicker
            resumeButton
            ForEach(Song.all) { (song: Song) in
                songCard(for: song, records: saved.records)
            }
        }
        .navigationTitle("选择曲目")
        .fullScreenCover(item: $selection, onDismiss: { finishGameDismissal() }) { (item: GameSelection) in
            Game(song: item.song, chart: item.chart, snapshot: item.snapshot) {
                returnsHomeAfterGame = true
                selection = nil
            }
        }
    }

    private func finishGameDismissal() {
        guard returnsHomeAfterGame else { return }
        returnsHomeAfterGame = false
        returnHome()
    }

    private var difficultyPicker: some View {
        Picker("难度", selection: $difficulty) {
            ForEach(Difficulty.allCases, id: \.self) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
    }

    private var savedSelection: GameSelection? {
        guard let snapshot = try? JSONDecoder().decode(SessionSnapshot.self, from: resumeData),
              let chart = Self.catalog[snapshot.chartID],
              snapshot.judge.resolved.count == chart.notes.count,
              let song = Song.all.first(where: { $0.id == chart.songId }) else { return nil }
        return GameSelection(song: song, chart: chart, snapshot: snapshot)
    }

    @ViewBuilder private var resumeButton: some View {
        if let item = savedSelection {
            MenuButton(title: "恢复未完成的演奏", icon: "arrow.clockwise") {
                selection = item
            }
        }
    }

    private func songCard(for song: Song, records: [String: Record]) -> SongCard {
        let chartKey = song.id + "_" + difficulty.rawValue
        return SongCard(song: song, difficulty: difficulty, chartKey: chartKey, chart: Self.catalog[chartKey],
                        record: records[chartKey], isExpanded: expanded == song.id,
                        toggleDetails: { expanded = expanded == song.id ? nil : song.id },
                        play: { chart in selection = GameSelection(song: song, chart: chart, snapshot: nil) })
    }
}

private struct SongCard: View {
    let song: Song
    let difficulty: Difficulty
    let chartKey: String
    let chart: Chart?
    let record: Record?
    let isExpanded: Bool
    let toggleDetails: @MainActor () -> Void
    let play: @MainActor (Chart) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { toggleDetails() } label: { header }
                .buttonStyle(.plain)
            Text(scoreSummary).font(.subheadline).foregroundStyle(gold)
            if isExpanded {
                Text(song.background).font(.subheadline).foregroundStyle(.secondary)
            }
            if let chart = chart {
                Button("演奏 \(song.title)") { play(chart) }
                    .frame(minHeight: 44)
                    .buttonStyle(.bordered)
            } else {
                Text(unavailableMessage).foregroundStyle(.secondary)
            }
        }.exhibitCard()
    }

    private var header: some View {
        HStack(spacing: 12) {
            BellArt(color: gold).frame(width: 36, height: 42)
            VStack(alignment: .leading, spacing: 5) {
                Text(song.title).font(.title3).foregroundStyle(.white)
                Text("\(difficulty.title) · \(song.length)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
        }.frame(minHeight: 48).contentShape(Rectangle())
    }

    private var scoreSummary: String {
        guard let record = record else { return "暂无成绩" }
        return "最高分 \(record.score) · 最佳评级 \(record.grade)"
    }

    private var unavailableMessage: String {
        let resource = Bundle.main.url(forResource: chartKey, withExtension: "json")
        return resource == nil ? "谱面制作中" : "谱面不可用"
    }
}

@MainActor struct Game: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("records") private var data = Data()
    @AppStorage("session") private var resumeData = Data()
    @AppStorage("music") private var music = 0.7
    @AppStorage("effects") private var effects = 0.8
    @AppStorage("offset") private var offset = 0.0
    @AppStorage("haptics") private var haptics = true
    @AppStorage("reduced") private var reduced = false
    @State private var audio = BellAudio()
    @State private var clock = GameClock()
    @State private var judge: Judge
    @State private var paused = false
    @State private var confirmsExit = false
    @State private var exitAfterPause = false
    @State private var completed = false
    @State private var culture = false
    @State private var audioFailed = false
    @State private var active: Int?
    @State private var feedback = ""
    @State private var verdictColor = gold
    @State private var previousBest: Int?
    @State private var isRecord = false
    @State private var flash: Task<Void, Never>?
    let song: Song
    let chart: Chart
    let snapshot: SessionSnapshot?
    private let onExit: @MainActor () -> Void

    init(song: Song, chart: Chart, snapshot: SessionSnapshot?, onExit: @escaping @MainActor () -> Void) {
        self.song = song
        self.chart = chart
        self.snapshot = snapshot
        self.onExit = onExit
        _judge = State(initialValue: snapshot?.judge ?? Judge(chart: chart))
    }

    var body: some View {
        Group {
            if completed {
                results
            } else {
                performance
            }
        }
        .background(ink.ignoresSafeArea())
        .tint(gold)
        .onAppear {
            audio.prepare(song: song)
            audioFailed = !audio.available
            if let snapshot {
                clock.elapsed = snapshot.elapsed
                paused = true
            } else {
                start()
            }
        }
        .onDisappear { flash?.cancel(); audio.shutdown() }
        .onChange(of: phase, perform: { (value: ScenePhase) in
            if value != .active { pause() }
        })
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                pause()
            }
        }
        .sheet(isPresented: $paused, onDismiss: { finishPauseDismissal() }) {
            pauseMenu
        }
        .sheet(isPresented: $culture) {
            NavigationStack {
                Culture(saved: (try? JSONDecoder().decode(SaveData.self, from: data)) ?? SaveData())
                    .toolbar { Button("关闭") { culture = false } }
            }
        }
    }

    private var performance: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text(song.title).font(.headline)
                    Text("\(judge.score) 分 · \(judge.combo) 连击").font(.system(size: 14)).monospacedDigit().foregroundStyle(gold)
                }
                Spacer()
                Button("暂停") { pause() }.frame(minWidth: 54, minHeight: 44)
            }
            ProgressView(value: Double(judge.count), total: Double(chart.notes.count))
                .accessibilityLabel("演奏进度")
            if audioFailed {
                Text("音频不可用，已进入静音演奏").font(.footnote)
            }
            animatedHighway
            Text(feedback.isEmpty ? "音符到达横线时敲钟" : feedback)
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(verdictColor)
                .frame(height: 20)
            BellRack(active: active, action: strike)
        }.padding(16)
    }

    private var animatedHighway: some View {
        #if targetEnvironment(simulator)
        let frameInterval: TimeInterval = 1.0 / 30.0
        #else
        let frameInterval: TimeInterval = 1.0 / 60.0
        #endif
        let schedule = AnimationTimelineSchedule(minimumInterval: frameInterval, paused: paused || exitAfterPause)
        return ZStack {
            laneBackground
            TimelineView(schedule) { tick in
                fallingNotes.onChange(of: tick.date, perform: { (_: Date) in advance() })
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel("三音区下落谱面")
    }

    private var pauseMenu: some View {
        Screen {
            if confirmsExit {
                Text("退出本局？").font(.title2)
                Text("本局成绩不会保存，确认后将返回首页。").foregroundStyle(.secondary)
                Button("确认退出演奏", role: .destructive) {
                    resumeData = Data()
                    exitAfterPause = true
                    paused = false
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.66, green: 0.23, blue: 0.19))
                .frame(minHeight: 44)
                MenuButton(title: "取消", icon: "arrow.uturn.backward") { confirmsExit = false }
            } else {
                Text("演奏已暂停").font(.title2)
                MenuButton(title: "继续", icon: "play.fill", primary: true, action: start)
                MenuButton(title: "重开", icon: "arrow.clockwise", action: restart)
                MenuButton(title: "退出演奏", icon: "door.left.hand.open") { confirmsExit = true }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }

    private func finishPauseDismissal() {
        guard exitAfterPause else { return }
        onExit()
    }

    private var laneBackground: some View {
        Canvas { context, size in
            let strikeY = max(0, size.height - 18)
            let laneWidth = size.width / CGFloat(chart.trackCount)
            for lane in 0..<chart.trackCount {
                let x = laneWidth * CGFloat(lane)
                context.fill(Path(CGRect(x: x + 3, y: 0, width: laneWidth - 6, height: size.height)),
                             with: .color(lanes[lane].opacity(0.08)))
                context.draw(Text(Bell.all[lane].register).font(.caption).foregroundColor(lanes[lane]),
                             at: CGPoint(x: x + laneWidth / 2, y: 12))
            }
            context.fill(Path(CGRect(x: 0, y: strikeY - 7, width: size.width, height: 14)),
                         with: .color(gold.opacity(0.32)))
        }
    }

    private var fallingNotes: some View {
        let time = clock.time
        let firstVisibleIndex = chart.firstNoteIndex(atOrAfter: time - 160)
        let resolved = judge.resolved
        return Canvas { context, size in
            let strikeY = max(0, size.height - 18)
            let laneWidth = size.width / CGFloat(chart.trackCount)
            for index in firstVisibleIndex..<chart.notes.count {
                let note = chart.notes[index]
                let difference = Double(note.time) - time
                if difference > 1600 { break }
                if resolved[index] { continue }
                let y = strikeY - CGFloat(difference / 1550) * max(1, strikeY - 22)
                let x = laneWidth * (CGFloat(note.track) + 0.5)
                let rect = CGRect(x: x - 23, y: y - 5, width: 46, height: 10)
                context.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(lanes[note.track]))
            }
        }
    }

    private var results: some View {
        Screen {
            Text("\(judge.grade)  \(titleForGrade)").font(.largeTitle).foregroundStyle(gold)
            VStack(alignment: .leading, spacing: 10) {
                Text("\(judge.score) 分").font(.title)
                Text("最高连击  \(judge.longest)")
                Text("准确率  \(judge.accuracy.formatted(.percent.precision(.fractionLength(1))))")
                ProgressView(value: judge.accuracy)
                if isRecord {
                    Label("新纪录", systemImage: "sparkles").foregroundStyle(gold)
                } else if let previousBest {
                    Text("历史最高  \(previousBest) 分").foregroundStyle(.secondary)
                }
            }.exhibitCard()
            VStack(alignment: .leading, spacing: 8) {
                Text(song.title).font(.headline)
                Text(song.background)
                Text("音区  高音、中音、低音").foregroundStyle(.secondary)
            }.exhibitCard()
            MenuButton(title: "再来一次", icon: "arrow.clockwise", primary: true, action: restart)
            MenuButton(title: "换一首", icon: "music.note.list") { dismiss() }
            MenuButton(title: "查看图鉴", icon: "book") { culture = true }
        }
    }

    private var titleForGrade: String {
        ["甲": "金声玉振", "乙": "黄钟大吕", "丙": "钟鸣有余", "丁": "初闻钟声"][judge.grade] ?? ""
    }

    private func start() {
        audio.playMusic(from: clock.elapsed, volume: music)
        audioFailed = !audio.available
        clock.resume()
        paused = false
    }

    private func pause() {
        guard !completed, clock.running else { return }
        clock.pause()
        audio.pause()
        resumeData = (try? JSONEncoder().encode(SessionSnapshot(chartID: chart.id, elapsed: clock.elapsed, judge: judge))) ?? Data()
        paused = true
    }

    private func restart() {
        flash?.cancel()
        clock = GameClock()
        judge = Judge(chart: chart)
        active = nil
        feedback = ""
        verdictColor = gold
        completed = false
        resumeData = Data()
        start()
    }

    private func strike(_ lane: Int) {
        guard !paused, !completed, clock.running else { return }
        let time = clock.time
        let verdict = judge.tap(lane, time: time - offset, chart: chart)
        audio.strike(lane, volume: effects)
        audioFailed = !audio.available
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        let milestone = [10, 30, 50].contains(judge.combo)
        feedback = milestone ? "\(verdict.rawValue) · \(judge.combo) 连击！" : verdict.rawValue
        switch verdict {
        case .perfect: verdictColor = lanes[0]
        case .great: verdictColor = lanes[1]
        case .miss: verdictColor = lanes[2]
        }
        withAnimation(reduced || reduceMotion ? nil : .easeOut(duration: 0.08)) { active = lane }
        flash?.cancel()
        flash = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(130))
            if !Task.isCancelled { active = nil }
        }
        finishIfNeeded()
    }

    private func advance() {
        guard clock.running, !completed else { return }
        let time = clock.time - offset
        guard judge.hasExpiredNotes(at: time, chart: chart) else { return }
        if judge.expire(time, chart: chart) {
            feedback = Verdict.miss.rawValue
            verdictColor = lanes[2]
        }
        finishIfNeeded()
    }

    private func finishIfNeeded() {
        guard judge.count == chart.notes.count, !completed else { return }
        clock.pause()
        audio.pause()
        var saved = (try? JSONDecoder().decode(SaveData.self, from: data)) ?? SaveData()
        let prior = saved.records[chart.id]
        previousBest = prior?.score
        isRecord = prior == nil || judge.score > (prior?.score ?? 0)
        saved.records[chart.id] = Record(score: max(prior?.score ?? 0, judge.score),
                                         combo: max(prior?.combo ?? 0, judge.longest),
                                         accuracy: max(prior?.accuracy ?? 0, judge.accuracy))
        saved.unlocked.insert(song.id)
        data = (try? JSONEncoder().encode(saved)) ?? data
        resumeData = Data()
        if isRecord && haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        completed = true
    }
}

enum QuizMode: String, CaseIterable {
    case easy, advanced
    var title: String {
        switch self {
        case .easy: return "初识钟鸣"
        case .advanced: return "精辨五音"
        }
    }
    var count: Int { self == .easy ? Bell.all.count : PentaNote.all.count }
}

@MainActor struct Quiz: View {
    @AppStorage("effects") private var effects = 0.8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var audio = BellAudio()
    @State private var mode: QuizMode = .easy
    @State private var questions: [Int] = []
    @State private var index = 0
    @State private var score = 0
    @State private var combo = 0
    @State private var longest = 0
    @State private var correctCount = 0
    @State private var answer: Int?
    @State private var heard = false
    @State private var ready = false
    @State private var striking = false
    @State private var strikeTask: Task<Void, Never>?

    private let questionCount = 10
    private let pentaColors: [Color] = [
        gold,
        Color(red: 0.52, green: 0.80, blue: 0.66),
        Color(red: 0.93, green: 0.61, blue: 0.47),
        Color(red: 0.55, green: 0.68, blue: 0.90),
        Color(red: 0.78, green: 0.55, blue: 0.82)
    ]

    var body: some View {
        Screen {
            modePicker
            if index == questions.count {
                results
            } else {
                questionHeader
                audition
                if !ready { Text("音频不可用，暂时无法辨音。").foregroundStyle(.secondary) }
                answerOptions
                if let answer { answerFeedback(answer) }
            }
        }
        .navigationTitle("听钟辨音")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            audio.prepare()
            ready = audio.available
            if questions.isEmpty { newRound() }
        }
        .onDisappear { strikeTask?.cancel(); audio.shutdown() }
        .onChange(of: mode) { _ in newRound() }
    }

    private var modePicker: some View {
        Picker("模式", selection: $mode) {
            ForEach(QuizMode.allCases, id: \.self) { m in
                Text(m.title).tag(m)
            }
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
    }

    private var questionHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("第 \(index + 1) / \(questions.count) 题").font(.headline).monospacedDigit()
                Spacer()
                Text("得分 \(score)").font(.headline).monospacedDigit().foregroundStyle(gold)
            }
            ProgressView(value: Double(index), total: Double(questions.count))
                .accessibilityLabel("辨音进度")
        }
    }

    private var audition: some View {
        VStack(spacing: 8) {
            Button { playQuestion() } label: {
                StrikingBell(striking: striking, reduced: reduceMotion)
                    .frame(width: 142, height: 162)
                    .contentShape(Rectangle())
            }
            .buttonStyle(QuizBellPressStyle())
            .accessibilityLabel("敲击编钟")
            .accessibilityHint("播放本题的钟声")
            .padding(.top, 14)

            Button { playQuestion() } label: {
                Label(heard ? "再听一次" : "敲钟试听", systemImage: "waveform")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(gold.opacity(0.12), in: Capsule())
                    .overlay { Capsule().strokeBorder(gold.opacity(0.32)) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(gold)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 14)
        .background {
            RoundedRectangle(cornerRadius: 18).fill(RadialGradient(
                colors: [gold.opacity(0.16), panel, ink],
                center: .top, startRadius: 4, endRadius: 235
            ))
        }
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(gold.opacity(0.22)).allowsHitTesting(false) }
    }

    private var answerOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(heard ? "这是什么音？" : "试听后选择")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.78))
            VStack(spacing: 8) {
                if mode == .easy {
                    ForEach(Bell.all) { bell in
                        answerButton(id: bell.id, label: bell.register, tint: lanes[bell.id])
                    }
                } else {
                    ForEach(PentaNote.all) { note in
                        answerButton(id: note.id, label: "\(note.name) · \(note.pinyin)", tint: pentaColors[note.id])
                    }
                }
            }
            .disabled(!heard || answer != nil)
        }
    }

    private func answerButton(id: Int, label: String, tint: Color) -> some View {
        let chosen = answer == id
        return Button { select(id) } label: {
            Text(label)
                .font(.headline)
                .foregroundStyle(heard ? tint : .white.opacity(0.58))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(chosen ? tint.opacity(0.20) : panel, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(tint.opacity(chosen ? 0.75 : 0.23)) }
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func answerFeedback(_ answer: Int) -> some View {
        let correctIndex = questions[index]
        let (label, detail): (String, String) = mode == .easy
            ? (Bell.all[correctIndex].register, Bell.all[correctIndex].detail)
            : ("\(PentaNote.all[correctIndex].name)（\(PentaNote.all[correctIndex].pinyin)）", PentaNote.all[correctIndex].detail)
        let correct = answer == correctIndex
        return VStack(alignment: .leading, spacing: 9) {
            Text(correct ? "答对了 · \(label)" : "正确答案 · \(label)")
                .font(.headline).foregroundStyle(correct ? lanes[1] : lanes[2])
            Text(detail).font(.subheadline)
            if combo > 1 {
                Text("连对 \(combo) · 额外 +5").font(.caption).foregroundStyle(gold)
            }
            MenuButton(title: index == questions.count - 1 ? "查看结果" : "下一题",
                       icon: "arrow.right", primary: true) {
                index += 1
                self.answer = nil
                heard = false
                striking = false
            }
        }
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("辨音完成").font(.title)
            Text(verdict).font(.title3).foregroundStyle(gold)
            VStack(alignment: .leading, spacing: 10) {
                Text("总分  \(score)").font(.title).monospacedDigit()
                Text("最高连对  \(longest)").monospacedDigit()
                Text("答对  \(correctCount) / \(questions.count)").monospacedDigit()
                ProgressView(value: Double(correctCount), total: Double(questions.count))
            }.exhibitCard()
            MenuButton(title: "再来一轮", icon: "arrow.clockwise", primary: true) { newRound() }
            MenuButton(title: "返回首页", icon: "house") { dismiss() }
        }
    }

    private var verdict: String {
        switch score {
        case 130...: return "金声玉振，闻者忘倦"
        case 100...: return "黄钟大吕，余音绕梁"
        case 70...: return "钟鸣鼎食，渐入佳境"
        case 40...: return "初闻钟声，意犹未尽"
        default: return "青铜初鸣，尚待精进"
        }
    }

    private func newRound() {
        strikeTask?.cancel()
        questions = (0..<questionCount).map { _ in Int.random(in: 0..<mode.count) }
        index = 0
        score = 0
        combo = 0
        longest = 0
        correctCount = 0
        answer = nil
        heard = false
        striking = false
    }

    private func playQuestion() {
        guard index < questions.count else { return }
        audio.prepare()
        if mode == .easy {
            audio.strike(questions[index], volume: effects)
        } else {
            audio.strikeNote(questions[index], volume: effects)
        }
        let ok = mode == .easy ? audio.available : audio.pentatonicAvailable
        ready = ok
        if ok {
            heard = true
            striking = true
            strikeTask?.cancel()
            strikeTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1300))
                if !Task.isCancelled { striking = false }
            }
        }
    }

    private func select(_ id: Int) {
        guard heard, answer == nil, index < questions.count else { return }
        answer = id
        if id == questions[index] {
            combo += 1
            longest = max(longest, combo)
            score += 10
            if combo > 1 { score += 5 }
            correctCount += 1
        } else {
            combo = 0
        }
    }
}

private struct QuizBellPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
    }
}

private struct QuizBell: View {
    private let bronze = Color(red: 0.76, green: 0.53, blue: 0.28)
    private let patina = Color(red: 0.17, green: 0.28, blue: 0.23)

    var body: some View {
        let silhouette = QuizBellSilhouette()
        silhouette
            .fill(LinearGradient(stops: [
                .init(color: patina, location: 0),
                .init(color: bronze, location: 0.22),
                .init(color: Color(red: 0.42, green: 0.34, blue: 0.22), location: 0.48),
                .init(color: patina, location: 0.76),
                .init(color: bronze, location: 1)
            ], startPoint: .leading, endPoint: .trailing))
            .overlay { engraving.clipShape(silhouette) }
            .overlay { silhouette.stroke(gold.opacity(0.82), lineWidth: 1.25) }
            .shadow(color: .black.opacity(0.4), radius: 5, y: 4)
    }

    private var engraving: some View {
        Canvas { context, size in
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * size.width, y: y * size.height)
            }

            let bands: [CGFloat] = [0.11, 0.15, 0.23, 0.28, 0.36, 0.60, 0.65, 0.74, 0.77]
            for height in bands {
                var band = Path()
                band.move(to: point(0.04, height + 0.035))
                band.addQuadCurve(to: point(0.96, height + 0.035), control: point(0.5, height - 0.035))
                context.stroke(band, with: .color(gold.opacity(0.53)), lineWidth: 1)
            }

            for row in 0..<3 {
                for column in 0..<6 {
                    let x = 0.23 + CGFloat(column) * 0.108
                    let y = 0.415 + CGFloat(row) * 0.069 + abs(x - 0.5) * 0.10
                    let nodule = point(x, y)
                    let body = Path(ellipseIn: CGRect(x: nodule.x - 3.1, y: nodule.y - 3, width: 6.2, height: 6))
                    context.fill(body, with: .color(.black.opacity(0.57)))
                    let highlight = Path(ellipseIn: CGRect(x: nodule.x - 2.8, y: nodule.y - 3, width: 4.6, height: 4.5))
                    context.fill(highlight, with: .color(gold.opacity(0.82)))
                }
            }

            for column in 0..<7 {
                let x = 0.16 + CGFloat(column) * 0.095
                let y = 0.70 + abs(x + 0.041 - 0.5) * 0.08
                var motif = Path()
                motif.addLines([point(x, y + 0.016), point(x, y - 0.011),
                                point(x + 0.071, y - 0.011),
                                point(x + 0.071, y + 0.021), point(x + 0.023, y + 0.021),
                                point(x + 0.023, y + 0.003), point(x + 0.054, y + 0.003)])
                context.stroke(motif, with: .color(gold.opacity(0.73)), lineWidth: 1)
            }
        }
    }
}

private struct QuizBellSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var outline = Path()
        outline.move(to: point(0.44, 0.02))
        outline.addQuadCurve(to: point(0.56, 0.02), control: point(0.50, 0.001))
        outline.addLine(to: point(0.59, 0.19))
        outline.addQuadCurve(to: point(0.74, 0.23), control: point(0.69, 0.20))
        outline.addQuadCurve(to: point(0.97, 0.96), control: point(0.81, 0.44))
        outline.addQuadCurve(to: point(0.03, 0.96), control: point(0.50, 0.69))
        outline.addQuadCurve(to: point(0.26, 0.23), control: point(0.19, 0.44))
        outline.addQuadCurve(to: point(0.41, 0.19), control: point(0.31, 0.20))
        outline.closeSubpath()
        return outline
    }
}

private struct StrikingBell: View {
    let striking: Bool
    let reduced: Bool

    var body: some View {
        ZStack {
            if striking && !reduced {
                BellRipple()
            }
            QuizBell()
                .shadow(color: striking ? gold.opacity(0.9) : .clear, radius: striking ? 26 : 0)
        }
    }
}

private struct BellRipple: View {
    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let base = min(size.width, size.height) * 0.42
                for i in 0..<3 {
                    let raw = (time.truncatingRemainder(dividingBy: 1.2) / 1.2) + Double(i) / 3.0
                    let progress = raw.truncatingRemainder(dividingBy: 1.0)
                    let radius = base * (0.5 + progress * 1.1)
                    let opacity = (1.0 - progress) * 0.75
                    let rect = CGRect(x: center.x - radius, y: center.y - radius,
                                      width: radius * 2, height: radius * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(gold.opacity(opacity)), lineWidth: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
