import SwiftUI
import UIKit

let gold = Color(red: 0.88, green: 0.74, blue: 0.48)
let ink = Color(red: 0.05, green: 0.11, blue: 0.10)
let panel = Color(red: 0.10, green: 0.19, blue: 0.16)
let lanes: [Color] = [gold, Color(red: 0.52, green: 0.80, blue: 0.66), Color(red: 0.93, green: 0.61, blue: 0.47)]

struct BronzeBell: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.43, y: 0))
        p.addLine(to: CGPoint(x: w * 0.57, y: 0))
        p.addLine(to: CGPoint(x: w * 0.59, y: h * 0.18))
        p.addQuadCurve(to: CGPoint(x: w * 0.97, y: h * 0.88), control: CGPoint(x: w * 0.77, y: h * 0.12))
        p.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.91), control: CGPoint(x: w * 0.75, y: h * 1.03))
        p.addQuadCurve(to: CGPoint(x: w * 0.03, y: h * 0.88), control: CGPoint(x: w * 0.25, y: h * 1.03))
        p.addQuadCurve(to: CGPoint(x: w * 0.41, y: h * 0.18), control: CGPoint(x: w * 0.23, y: h * 0.12))
        p.closeSubpath()
        return p
    }
}

struct BellArt: View {
    var color: Color
    var lit = false
    var body: some View {
        BronzeBell()
            .fill(LinearGradient(colors: [color.opacity(0.95), panel, color.opacity(0.75)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { BronzeBell().strokeBorderFallback(color) }
            .overlay {
                VStack(spacing: 4) {
                    Capsule().frame(width: 13, height: 2)
                    HStack(spacing: 4) {
                        ForEach(0..<3) { _ in Circle().frame(width: 3, height: 3) }
                    }
                }.foregroundStyle(color).padding(.top, 7)
            }
            .shadow(color: lit ? color.opacity(0.75) : .black.opacity(0.35), radius: lit ? 14 : 2)
            .accessibilityHidden(true)
    }
}

private extension BronzeBell {
    func strokeBorderFallback(_ color: Color) -> some View { stroke(color.opacity(0.78), lineWidth: 1) }
}

struct BellRack: View {
    var active: Int? = nil
    var action: (@MainActor (Int) -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Bell.all) { bell in
                if let action {
                    Button { action(bell.id) } label: {
                        row(bell).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityLabel("\(bell.name)，\(bell.register)")
                } else {
                    row(bell)
                }
            }
        }
    }

    func row(_ bell: Bell) -> some View {
        let color = lanes[bell.id]
        return HStack(spacing: 12) {
            Text(bell.register).font(.caption.weight(.semibold)).foregroundStyle(color)
            Spacer(minLength: 4)
            ForEach(0..<(bell.id == 1 ? 4 : 3), id: \.self) { _ in
                BellArt(color: color, lit: active == bell.id)
                    .frame(width: CGFloat(26 + bell.id * 5), height: CGFloat(27 + bell.id * 6))
                    .rotationEffect(.degrees(active == bell.id ? -7 : 0))
            }
            Spacer(minLength: 4)
            Text(bell.name).font(.caption).foregroundStyle(.white.opacity(0.8))
        }
        .padding(.horizontal, 12).frame(minHeight: 48)
        .background(active == bell.id ? color.opacity(0.19) : panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.24)) }
    }
}

struct Screen<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .background(ink.ignoresSafeArea())
    }
}

struct MenuButton: View {
    let title: String
    let icon: String
    var primary = false
    let action: @MainActor () -> Void

    var body: some View {
        Button { action() } label: {
            HStack {
                Label(title, systemImage: icon).font(.body.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .foregroundStyle(primary ? ink : gold)
            .background(primary ? gold : panel, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
}

extension View {
    func exhibitCard() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 14))
    }
}

@main
struct ChimeApp: App {
    var body: some Scene { WindowGroup { Home().preferredColorScheme(.dark) } }
}

enum Route: Hashable { case songs, culture, settings, quiz, appreciation }

@MainActor struct Home: View {
    @State private var path: [Route] = []
    @AppStorage("records") private var data = Data()
    @AppStorage("session") private var resumeData = Data()
    private var saved: SaveData { (try? JSONDecoder().decode(SaveData.self, from: data)) ?? SaveData() }

    var body: some View {
        NavigationStack(path: $path) {
            Screen {
                masthead
                HomeExhibit()
                performanceLink
                experiences
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .songs: SongPicker { path.removeAll() }
                case .culture: Culture(saved: saved)
                case .settings: Settings { data = Data(); resumeData = Data() }
                case .quiz: Quiz()
                case .appreciation: Appreciation()
                }
            }
        }.tint(gold)
    }

    private var masthead: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Rectangle().fill(gold.opacity(0.7)).frame(width: 19, height: 1)
                    .accessibilityHidden(true)
                Text("曾侯乙编钟").font(.caption.weight(.semibold)).tracking(3).foregroundStyle(gold)
                Spacer(minLength: 6)
                Button { path.append(.settings) } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(gold.opacity(0.08), in: Circle())
                        .overlay { Circle().strokeBorder(gold.opacity(0.28)) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(gold)
                .accessibilityLabel("设置")
            }
            Text("编钟音律")
                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                .tracking(3)
                .foregroundStyle(Color(red: 0.98, green: 0.92, blue: 0.81))
                .accessibilityAddTraits(.isHeader)
            Text("邂逅曾侯乙编钟，聆听青铜回响")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var performanceLink: some View {
        Button { path.append(.songs) } label: {
            HStack(spacing: 13) {
                Image(systemName: "play.fill")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(ink.opacity(0.10), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("开始演奏").font(.headline)
                    Text("三首曲目 · 三档难度").font(.caption).foregroundStyle(ink.opacity(0.78))
                }
                Spacer(minLength: 6)
                Image(systemName: "arrow.right").font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .foregroundStyle(ink)
            .background {
                RoundedRectangle(cornerRadius: 15).fill(LinearGradient(
                    colors: [Color(red: 0.96, green: 0.85, blue: 0.65), gold],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
            .contentShape(RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("开始演奏")
        .accessibilityHint("选择曲目和难度")
    }

    private var experiences: some View {
        VStack(spacing: 10) {
            HomeExperience(title: "听钟辨音", subtitle: "辨高低三音与五正声", icon: "ear") { path.append(.quiz) }
            HomeExperience(title: "编钟图鉴", subtitle: "认识钟体与曲目", icon: "book.closed") { path.append(.culture) }
            HomeExperience(title: "音乐鉴赏", subtitle: "聆听经典编钟古乐", icon: "music.note.list") { path.append(.appreciation) }
        }
    }
}

private struct HomeExhibit: View {
    private static let photograph: UIImage? = {
        guard let url = Bundle.main.url(forResource: "home-hero", withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }()

    var body: some View {
        VStack(spacing: 0) {
            if let photograph = Self.photograph {
                Image(uiImage: photograph).resizable().scaledToFit()
                    .accessibilityHidden(true)
            } else {
                BellRack().padding(16).accessibilityHidden(true)
            }
            HStack {
                Text("三层钟架")
                Spacer(minLength: 8)
                Text("展陈示意")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(gold.opacity(0.90))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(ink)
        }
        .background(panel)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(gold.opacity(0.3)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("曾侯乙编钟三层钟架，展陈示意")
    }
}

private struct HomeExperience: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: @MainActor () -> Void

    var body: some View {
        Button { action() } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Image(systemName: icon).font(.title3)
                    Spacer(minLength: 5)
                    Image(systemName: "arrow.up.right").font(.caption.weight(.medium))
                }
                .foregroundStyle(gold)
                .accessibilityHidden(true)
                Text(title).font(.headline).foregroundStyle(.white)
                Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.68))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(gold.opacity(0.2)) }
            .contentShape(RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}

@MainActor struct Culture: View {
    var saved: SaveData
    @State private var audio = BellAudio()
    @State private var selectedBell: Int? = nil
    @AppStorage("effects") private var effects = 0.8

    private static let bellPhotos = ["bell-niu", "bell-yong", "bell-bo"]

    var body: some View {
        Screen {
            historyIntro
            realPhoto
            VStack(alignment: .leading, spacing: 16) {
                Text("钟体形制").font(.title2)
                Text("曾侯乙编钟于 1978 年在湖北随州出土。整套共 65 件，分三层八组。")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                bellCards
                twoToneSection
                Text("资料来源  湖北省博物馆《曾侯乙编钟》").font(.footnote).foregroundStyle(.secondary)
                fiveNotes
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("曲目档案").font(.title2)
            ForEach(Song.all) { song in
                VStack(alignment: .leading, spacing: 8) {
                    Label(song.title, systemImage: saved.unlocked.contains(song.id) ? "music.note" : "lock")
                    Text(saved.unlocked.contains(song.id) ? song.background : "完成一次演奏后解锁")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }.exhibitCard()
            }
        }
        .navigationTitle("编钟图鉴")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { audio.prepare() }
        .onDisappear { audio.shutdown() }
    }

    private var bellCards: some View {
        VStack(spacing: 10) {
            ForEach(Bell.all) { bell in
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        selectedBell = (selectedBell == bell.id ? nil : bell.id)
                    }
                } label: {
                    bellCard(bell)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(bell.name)，\(bell.register)")
                .accessibilityHint("展开查看钟型")
            }
        }
    }

    private func bellCard(_ bell: Bell) -> some View {
        let isOpen = selectedBell == bell.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(bell.name) · \(bell.register)").foregroundStyle(lanes[bell.id])
                Spacer(minLength: 6)
                if !isOpen { PulseDot(color: lanes[bell.id]) }
            }
            if isOpen, let image = bellPhoto(bell.id) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 300)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            Text(bell.detail)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(lanes[bell.id].opacity(isOpen ? 0.6 : 0.22)) }
    }

    private func bellPhoto(_ id: Int) -> UIImage? {
        guard let path = Bundle.main.path(forResource: Self.bellPhotos[id], ofType: "jpg") else { return nil }
        return UIImage(contentsOfFile: path)
    }

    private var twoToneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("一钟双音").font(.headline).foregroundStyle(gold)
            Text("每件钟的鼓部正中（正鼓部）与侧面（侧鼓部）可各发一音，常相隔三度，即为「一钟双音」。")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TwoToneBell(onStrike: { index in
                audio.prepare()
                audio.strikeNote(index == 0 ? 0 : 2, volume: effects)
            })
        }
    }

    private var historyIntro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("编钟历史").font(.title2)
            Text("曾侯乙编钟出土于湖北随州战国早期曾侯乙墓，距今两千四百余年，是我国现存规模最大、保存最完整的青铜礼乐器，见证先秦礼乐文明。")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var realPhoto: some View {
        VStack(spacing: 8) {
            if let photo = UIImage(contentsOfFile: Bundle.main.path(forResource: "zenghouyi-photo", ofType: "jpg") ?? "") {
                Image(uiImage: photo).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(gold.opacity(0.28)) }
                    .accessibilityLabel("曾侯乙编钟")
            }
            Text("出土于湖北随州擂鼓墩曾侯乙墓")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var fiveNotes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("五正声").font(.headline).foregroundStyle(gold)
            Text("宫、商、角、徵、羽是中国传统五声音阶，也是编钟乐律的基础。")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(PentaNote.all) { note in
                Button {
                    audio.prepare()
                    audio.strikeNote(note.id, volume: effects)
                } label: {
                    noteCard(note)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("试听\(note.name)音")
            }
        }
    }

    private func noteCard(_ note: PentaNote) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(note.name)
                .font(.title3.weight(.bold))
                .foregroundStyle(gold)
                .frame(width: 40, height: 40)
                .background(gold.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("\(note.name) · \(note.pinyin)").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(note.detail)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PulseSpeaker()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(gold.opacity(0.18)) }
        .contentShape(Rectangle())
    }
}

private struct PulseDot: View {
    var color: Color
    @State private var on = false
    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 1.5)
                .frame(width: 15, height: 15)
                .scaleEffect(on ? 2.0 : 0.6)
                .opacity(on ? 0 : 0.85)
                .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: on)
            Circle().fill(color.opacity(0.9)).frame(width: 7, height: 7)
        }
        .frame(width: 24, height: 24)
        .onAppear { on = true }
    }
}

private struct PulseSpeaker: View {
    @State private var on = false
    var body: some View {
        Image(systemName: "speaker.wave.2.fill")
            .font(.caption).foregroundStyle(gold)
            .scaleEffect(on ? 1.15 : 0.85)
            .opacity(on ? 1 : 0.4)
            .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: on)
            .frame(width: 30, height: 40)
            .onAppear { on = true }
    }
}

struct Settings: View {
    @AppStorage("music") private var music = 0.7
    @AppStorage("effects") private var effects = 0.8
    @AppStorage("haptics") private var haptics = true
    @AppStorage("offset") private var offset = 0.0
    @AppStorage("reduced") private var reduced = false
    @State private var confirm = false
    let reset: () -> Void
    var body: some View {
        Screen {
            VStack(alignment: .leading, spacing: 14) {
                Text("音乐音量  \(Int(music * 100))%")
                Slider(value: $music).accessibilityLabel("音乐音量")
                Text("音效音量  \(Int(effects * 100))%")
                Slider(value: $effects).accessibilityLabel("音效音量")
                Toggle("震动反馈", isOn: $haptics).frame(minHeight: 44)
                Toggle("降低特效", isOn: $reduced).frame(minHeight: 44)
            }.exhibitCard()
            VStack(alignment: .leading, spacing: 10) {
                Text("判定偏移  \(Int(offset)) 毫秒")
                Slider(value: $offset, in: -100...100, step: 1).accessibilityLabel("判定偏移")
                Text("总是跟着音乐敲却偏晚时，可增大偏移。").font(.footnote).foregroundStyle(.secondary)
            }.exhibitCard()
            Button("清空成绩与图鉴进度", role: .destructive) { confirm = true }.frame(minHeight: 44)
        }
        .navigationTitle("设置")
        .alert("清空成绩与图鉴进度？", isPresented: $confirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive, action: reset)
        }
    }
}

struct Appreciation: View {
    @StateObject private var player = PiecePlayer()

    var body: some View {
        Screen {
            Text("音乐鉴赏").font(.title2)
            Text("选取经典编钟古乐片段，聆听青铜钟声跨越千年的回响。").foregroundStyle(.secondary)
            ForEach(MusicPiece.all) { piece in
                pieceCard(piece)
            }
        }
        .navigationTitle("音乐鉴赏").navigationBarTitleDisplayMode(.inline)
        .onDisappear { player.stop() }
    }

    private func pieceCard(_ piece: MusicPiece) -> some View {
        let isCurrent = player.currentID == piece.id
        let playing = isCurrent && player.isPlaying
        let hasAudio = player.hasAudio(for: piece)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "music.note")
                    .font(.title3).foregroundStyle(gold)
                    .frame(width: 40, height: 40)
                    .background(gold.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(piece.title).font(.headline).foregroundStyle(.white)
                    Text(piece.source).font(.caption).foregroundStyle(gold.opacity(0.9))
                }
                Spacer(minLength: 0)
                Button {
                    if hasAudio { player.toggle(piece) }
                } label: {
                    Image(systemName: playing ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(hasAudio ? gold : .white.opacity(0.3))
                }
                .buttonStyle(.plain)
                .disabled(!hasAudio)
                .accessibilityLabel(playing ? "暂停" : "播放\(piece.title)")
            }
            Text(piece.appreciation)
                .font(.subheadline).foregroundStyle(.white.opacity(0.82)).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if isCurrent && hasAudio {
                ProgressView(value: player.progress)
                    .tint(gold)
                    .accessibilityLabel("播放进度")
            }
            if !hasAudio {
                Text("音频未内置，可在 Media 目录加入 \(piece.audioName) 音频文件。")
                    .font(.footnote).foregroundStyle(lanes[2])
            }
        }.exhibitCard()
    }
}

@MainActor private struct TwoToneBell: View {
    var onStrike: @MainActor (Int) -> Void
    @State private var flash: Int? = nil
    @State private var flashTask: Task<Void, Never>? = nil
    @State private var ringOn = false

    private var photo: UIImage? {
        guard let path = Bundle.main.path(forResource: "bell-duet", ofType: "jpg") else { return nil }
        return UIImage(contentsOfFile: path)
    }

    var body: some View {
        ZStack {
            if let image = photo {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                BellArt(color: gold, lit: flash != nil)
            }
        }
        .frame(width: 200, height: 330)
        .overlay {
            ZStack {
                dot(tag: 0).offset(x: 0, y: -22)
                dot(tag: 1).offset(x: 50, y: -22)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { ringOn = true }
    }

    private func dot(tag: Int) -> some View {
        Button { strike(tag) } label: {
            ZStack {
                Circle().stroke(gold, lineWidth: 1.5)
                    .frame(width: 30, height: 30)
                    .scaleEffect(ringOn ? 1.8 : 0.9)
                    .opacity(ringOn ? 0 : 0.8)
                    .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: ringOn)
                Circle().fill(gold.opacity(flash == tag ? 0.95 : 0.4))
                Circle().strokeBorder(gold, lineWidth: 1.5)
                Image(systemName: "waveform")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(flash == tag ? ink : gold)
            }
            .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tag == 0 ? "敲击正鼓部" : "敲击侧鼓部")
        .accessibilityHint("播放该部位的钟声")
    }

    private func strike(_ tag: Int) {
        onStrike(tag)
        flash = tag
        flashTask?.cancel()
        flashTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            if !Task.isCancelled { flash = nil }
        }
    }
}
