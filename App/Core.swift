import Foundation

enum Difficulty: String, CaseIterable, Codable {
    case ya, song, daya
    var title: String { ["雅", "颂", "大雅"][Self.allCases.firstIndex(of: self)!] }
}

struct Note: Codable {
    let time: Int
    let track: Int
    let type: String
}

struct Chart: Codable, Identifiable {
    let id: String
    let songId: String
    let difficulty: Difficulty
    let trackCount: Int
    let timbres: [String]
    let bpm: Int
    let durationMs: Int
    let notes: [Note]

    func firstNoteIndex(atOrAfter time: Double) -> Int {
        var lower = 0
        var upper = notes.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if Double(notes[middle].time) < time {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    static func load(_ song: Song, _ difficulty: Difficulty) -> Chart? {
        let name = song.id + "_" + difficulty.rawValue
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else { return nil }
        do {
            let chart = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
            guard chart.id == name, chart.songId == song.id, chart.difficulty == difficulty,
                  chart.trackCount == Bell.all.count, chart.timbres == Bell.all.map(\.sample),
                  chart.bpm > 0, !chart.notes.isEmpty,
                  chart.notes.allSatisfy({ $0.time >= 0 && $0.time <= chart.durationMs &&
                      (0..<chart.trackCount).contains($0.track) && $0.type == "tap" }),
                  zip(chart.notes, chart.notes.dropFirst()).allSatisfy({ $0.0.time <= $0.1.time })
            else { throw CocoaError(.fileReadCorruptFile) }
            return chart
        } catch {
            NSLog("Chart %@: %@", name, String(describing: error))
            return nil
        }
    }
}

struct Song: Identifiable {
    let id: String
    let title: String
    let length: String
    let background: String

    static let all = [
        Song(id: "chu", title: "楚风初起", length: "1:32", background: "原创旋律。以疏朗的中音开篇，高低声部交替应答，借楚地礼乐主题呈现钟阵的层次。"),
        Song(id: "jade", title: "玉振回廊", length: "1:46", background: "原创旋律。以高音短句引出低音回应。金声玉振一语见于《孟子》，这里用作曲名意象。"),
        Song(id: "ritual", title: "礼乐长鸣", length: "3:05", background: "原创旋律。三音区轮换，低音标记段落，借钟声想象先秦礼乐场景。")
    ]
}

struct Bell: Identifiable {
    let id: Int
    let name: String
    let register: String
    let sample: String
    let detail: String

    static let all = [
        Bell(id: 0, name: "钮钟", register: "高音", sample: "high", detail: "顶部有钮，可悬挂。游戏用清亮的高音代表这一层。"),
        Bell(id: 1, name: "甬钟", register: "中音", sample: "mid", detail: "顶部有甬，悬挂时钟体可呈倾斜姿态。游戏选用中音代表这一层。"),
        Bell(id: 2, name: "镈钟", register: "低音", sample: "low", detail: "曾侯乙编钟中有楚王所赠的镈。游戏将其纳入低音层，便于体验高低音区差异。")
    ]
}

struct PentaNote: Identifiable {
    let id: Int
    let name: String
    let pinyin: String
    let sample: String
    let detail: String

    static let all = [
        PentaNote(id: 0, name: "宫", pinyin: "Gōng", sample: "gong",
                  detail: "五正声之首，音色沉厚庄重，古人以之象征君主与大地。"),
        PentaNote(id: 1, name: "商", pinyin: "Shāng", sample: "shang",
                  detail: "清越悠扬，常用于表达肃穆与沉思。"),
        PentaNote(id: 2, name: "角", pinyin: "Jué", sample: "jue",
                  detail: "明亮激越，象征春回大地、万物萌发。"),
        PentaNote(id: 3, name: "徵", pinyin: "Zhǐ", sample: "zhi",
                  detail: "嘹亮热烈，象征盛夏与欢庆。"),
        PentaNote(id: 4, name: "羽", pinyin: "Yǔ", sample: "yu",
                  detail: "清冷幽远，象征流水与静谧。")
    ]
}

struct MusicPiece: Identifiable {
    let id: String
    let title: String
    let source: String
    let appreciation: String
    let audioName: String

    static let all = [
        MusicPiece(id: "chushang", title: "《楚商》",
                   source: "编钟为主奏，曾侯乙编钟复原经典名曲，楚风厚重庄重。",
                   appreciation: "以编钟浑厚钟声为主奏，再现战国楚地乐风。钟声层层铺展，低音沉厚、高音清越，尽显楚风厚重庄重之气象，是曾侯乙编钟复原演奏中极具代表性的经典名曲。",
                   audioName: "piece_chushang"),
        MusicPiece(id: "dongfanghong", title: "《东方红》",
                   source: "1978 年出土原件奏响的第一首乐曲，全套编钟独奏。",
                   appreciation: "1978 年曾侯乙编钟出土后，用原件奏响的第一首乐曲正是《东方红》。全套编钟独奏，钟声庄严恢弘，见证千年青铜礼乐器重获新声的历史时刻。",
                   audioName: "piece_dongfanghong"),
        MusicPiece(id: "jiuge", title: "《九歌·东皇太一》",
                   source: "编钟核心主奏，取材楚辞，恢弘肃穆。",
                   appreciation: "取材屈原《九歌》首篇，以编钟为核心主奏。钟声肃穆庄严，铺展出楚地祭祀东皇太一的恢弘场面，再现先秦祭神礼乐的庄重氛围。",
                   audioName: "piece_jiuge")
    ]
}

enum Verdict: String {
    case perfect = "完美", great = "良好", miss = "失误"
}

struct Judge: Codable {
    private(set) var resolved: [Bool]
    private(set) var count = 0
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var longest = 0
    private(set) var weight = 0
    private var cursor = 0

    init(chart: Chart) { resolved = Array(repeating: false, count: chart.notes.count) }

    var accuracy: Double { Double(weight) / Double(max(1, resolved.count) * 100) }
    var grade: String {
        if accuracy >= 0.95 { return "甲" }
        if accuracy >= 0.85 { return "乙" }
        if accuracy >= 0.70 { return "丙" }
        return "丁"
    }

    func hasExpiredNotes(at time: Double, chart: Chart) -> Bool {
        cursor < chart.notes.count && Double(chart.notes[cursor].time) < time - 160
    }

    @discardableResult
    mutating func expire(_ time: Double, chart: Chart) -> Bool {
        var missed = false
        while hasExpiredNotes(at: time, chart: chart) {
            if !resolved[cursor] {
                resolved[cursor] = true
                count += 1
                combo = 0
                missed = true
            }
            cursor += 1
        }
        return missed
    }

    mutating func tap(_ track: Int, time: Double, chart: Chart) -> Verdict {
        expire(time, chart: chart)
        var closest: Int?
        var distance = 161.0
        for index in cursor..<chart.notes.count {
            let note = chart.notes[index]
            if Double(note.time) > time + 160 { break }
            let error = abs(Double(note.time) - time)
            if !resolved[index], note.track == track, error < distance {
                distance = error
                closest = index
            }
        }
        guard let index = closest else {
            combo = 0
            return .miss
        }
        resolved[index] = true
        count += 1
        combo += 1
        longest = max(longest, combo)
        let perfect = distance <= 80
        let base = perfect ? 100 : 60
        weight += base
        score += base + base * (combo / 10) * (perfect ? 10 : 5) / 100
        return perfect ? .perfect : .great
    }
}

struct Record: Codable {
    var score: Int
    var combo: Int
    var accuracy: Double
    var grade: String {
        if accuracy >= 0.95 { return "甲" }
        if accuracy >= 0.85 { return "乙" }
        if accuracy >= 0.70 { return "丙" }
        return "丁"
    }

    init(score: Int, combo: Int, accuracy: Double) {
        self.score = score
        self.combo = combo
        self.accuracy = accuracy
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        score = try values.decodeIfPresent(Int.self, forKey: .score) ?? 0
        combo = try values.decodeIfPresent(Int.self, forKey: .combo) ?? 0
        accuracy = try values.decodeIfPresent(Double.self, forKey: .accuracy) ?? 0
    }

    private enum CodingKeys: CodingKey { case score, combo, accuracy }
}

struct SaveData: Codable {
    var records: [String: Record]
    var unlocked: Set<String>

    init(records: [String: Record] = [:], unlocked: Set<String> = []) {
        self.records = records
        self.unlocked = unlocked
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        records = try values.decodeIfPresent([String: Record].self, forKey: .records) ?? [:]
        unlocked = try values.decodeIfPresent(Set<String>.self, forKey: .unlocked) ?? []
    }
}
