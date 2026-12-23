import Foundation
import NazoCore
import Observation
import UIKit

/// 遊びの途中保存（save.json）。エンジンの状態に、画面が持つ記録を足したもの。
struct SaveFile: Codable, Equatable {
    var state: GameState
    /// 遊んだ秒（一時停止を除く）
    var elapsed: Double = 0
    var timeUp = false
    /// ゲーム開始のできごとを送ったか
    var started = false
    /// 小問ごとに開いたヒントの数
    var hintsShown: [String: Int] = [:]
    /// 答えを見た数
    var answersShown = 0
}

/// アプリの書類フォルダの中に、コースごとのフォルダを作って保存する（data-model.md）。
@MainActor
@Observable
final class CourseStore {
    private(set) var courses: [Course] = []
    var lastError: String?
    /// 部屋の地図を保存するたびに増える（画面が「地図があるか」を読み直すため）
    private(set) var mapsVersion = 0

    @ObservationIgnored private let root: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Courses", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
        replaceOutdatedSample()
        if courses.isEmpty, let sample = try? CourseIO.loadSampleCourse() {
            try? save(sample)
        }
        // 見本コースは手順を終えたものとして、最初から作る画面を出す
        if let sample = try? CourseIO.loadSampleCourse(), course(sample.id) != nil, !isSetupDone(sample.id) {
            markSetupDone(sample.id)
        }
    }

    // MARK: 作る手順を最後まで終えたか

    func isSetupDone(_ id: String) -> Bool {
        _ = mapsVersion
        return FileManager.default.fileExists(atPath: file(id, "setup.done").path)
    }

    func markSetupDone(_ id: String) {
        try? FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
        try? Data().write(to: file(id, "setup.done"))
        mapsVersion += 1
    }

    /// 前の版の見本コース（今はない部品を使っていて読めない）を、新しい見本に置き換える。
    /// 置いた位置だけは引き継ぐ。
    private func replaceOutdatedSample() {
        guard var sample = try? CourseIO.loadSampleCourse(), !courses.contains(where: { $0.id == sample.id }),
              let data = try? Data(contentsOf: file(sample.id, "course.json")) else { return }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let places = json["places"] as? [[String: Any]] {
            for p in places {
                guard let id = p["id"] as? String, let t = p["transform"] as? [Double], t.count == 16,
                      let i = sample.places.firstIndex(where: { $0.id == id }) else { continue }
                sample.places[i].transform = t
            }
        }
        try? FileManager.default.removeItem(at: file(sample.id, "save.json"))
        try? save(sample)
    }

    func folder(_ id: String) -> URL {
        root.appendingPathComponent(id, isDirectory: true)
    }

    private func file(_ id: String, _ name: String) -> URL {
        folder(id).appendingPathComponent(name)
    }

    func reload() {
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        courses = dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("course.json")) else { return nil }
            return try? CourseIO.decodeCourse(data)
        }.sorted { $0.title < $1.title }
    }

    func save(_ course: Course) throws {
        try FileManager.default.createDirectory(at: folder(course.id), withIntermediateDirectories: true)
        try CourseIO.encode(course).write(to: file(course.id, "course.json"), options: .atomic)
        reload()
    }

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: folder(id))
        reload()
    }

    func course(_ id: String) -> Course? { courses.first { $0.id == id } }

    // MARK: 途中保存

    func loadSave(_ id: String) -> SaveFile? {
        guard let data = try? Data(contentsOf: file(id, "save.json")) else { return nil }
        return try? CourseIO.makeDecoder().decode(SaveFile.self, from: data)
    }

    func hasSave(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: file(id, "save.json").path)
    }

    @discardableResult
    func writeSave(_ save: SaveFile, for id: String) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
            try CourseIO.makeEncoder().encode(save).write(to: file(id, "save.json"), options: .atomic)
            return true
        } catch {
            lastError = "保存できませんでした。もう一度試してね"
            return false
        }
    }

    func deleteSave(_ id: String) {
        try? FileManager.default.removeItem(at: file(id, "save.json"))
    }

    // MARK: 部屋の地図と写真

    func worldMap(_ id: String) -> Data? { try? Data(contentsOf: file(id, "room.worldmap")) }

    func hasWorldMap(_ id: String) -> Bool {
        _ = mapsVersion
        return FileManager.default.fileExists(atPath: file(id, "room.worldmap").path)
    }

    func snapshot(_ id: String) -> UIImage? {
        (try? Data(contentsOf: file(id, "snapshot.jpg"))).flatMap(UIImage.init(data:))
    }

    func saveRoom(map: Data, snapshot: Data?, for id: String) throws {
        try FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
        try map.write(to: file(id, "room.worldmap"), options: .atomic)
        if let snapshot { try snapshot.write(to: file(id, "snapshot.jpg"), options: .atomic) }
        mapsVersion += 1
    }

    /// 新しいコースのひな形
    static func newCourse() -> Course {
        let id = "course-\(UUID().uuidString.prefix(8).lowercased())"
        let q = Question(id: "q_1", title: "小問1", prompt: Prompt(text: "問題を書いてね"), answers: ["こたえ"], hints: ["ヒント1"])
        return Course(
            id: id, title: "新しいコース", story: "", timeLimitSec: 1200,
            turns: [Turn(id: "t_1", title: "ターン1", questions: [q], join: JoinRule([JoinPick(question: "q_1", index: 1)]),
                         answers: ["こ"], onSolved: [.nextTurn])],
            finale: Finale(id: "q_final", title: "大謎", prompt: Prompt(text: "最後の謎"), answers: ["こたえ"], hints: ["ヒント"],
                           place: nil, uses: [], onSolved: [.clear])
        )
    }
}
