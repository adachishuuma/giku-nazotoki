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
    /// 問題用紙に書いた文字（ターンの ID → 小問の ID → 文字）。前の版の保存にはないので、なしも可
    var sheetEntries: [String: [String: String]]?
    /// 問題用紙を 1 回でも開いたターン（はじめだけ吹き出しで場所を教えるため）
    var sheetsSeen: [String]?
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
        upgradeSample()
        if courses.isEmpty, !FileManager.default.fileExists(atPath: sampleDeletedMark.path), let sample = try? CourseIO.loadSampleCourse() {
            try? save(sample)
        }
        // 見本 2（カメラ）も、消していなければ足す
        if let camera = try? CourseIO.loadCameraSample(), course(camera.id) == nil,
           !FileManager.default.fileExists(atPath: cameraSampleDeletedMark.path) {
            try? save(camera)
            markSetupDone(camera.id)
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

    /// 宝箱や「地図のことば」が今と違う前の見本を、新しい見本にする。
    /// 作る人が直した見本はそのままにする（置いた位置のほかが、前の見本と同じときだけ）。
    private func upgradeSample() {
        guard var sample = try? CourseIO.loadSampleCourse(), let old = course(sample.id), old != sample else { return }
        for i in sample.places.indices {
            if let p = old.place(sample.places[i].id) { sample.places[i].transform = p.transform }
        }
        // 前の版で入っていたことば。これ以外のことばがあれば、作る人が直したもの
        let oldGuides = ["この壁を じーっと 見つめてみよう", "天井を見ながら 2本の指で 広げてみよう", "カギが かかっている。カギを作って 使おう"]
        func plain(_ c: Course) -> Course {
            var c = c
            c.gimmicks.removeAll { $0.id == "g_show_chest" }
            for i in c.gimmicks.indices { c.gimmicks[i].guide = nil; c.gimmicks[i].hint = nil }
            return c
        }
        guard plain(old) == plain(sample), old.gimmicks.allSatisfy({ $0.hint == nil && ($0.guide.map(oldGuides.contains) ?? true) }) else { return }
        // 宝箱は始めるときに出るので、前の途中保存から続けると出ない
        deleteSave(sample.id)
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
            // 前の版で作った「謎の出し方」も、今の形（ことば・置いてある形）にそろえる
            var course = try? CourseIO.decodeCourse(data)
            course?.refreshRenamedHints()
            course?.refreshReveals()
            return course
        }.sorted { $0.title < $1.title }
    }

    func save(_ course: Course) throws {
        try FileManager.default.createDirectory(at: folder(course.id), withIntermediateDirectories: true)
        try CourseIO.encode(course).write(to: file(course.id, "course.json"), options: .atomic)
        reload()
    }

    /// コースを消す。消せなかったら、そのわけを返す
    @discardableResult
    func delete(_ id: String) -> String? {
        var failure: String?
        do {
            if FileManager.default.fileExists(atPath: folder(id).path) {
                try FileManager.default.removeItem(at: folder(id))
            }
        } catch {
            // 中のファイルを 1 つずつ消してから、もう一度
            let files = (try? FileManager.default.contentsOfDirectory(at: folder(id), includingPropertiesForKeys: nil)) ?? []
            files.forEach { try? FileManager.default.removeItem(at: $0) }
            if (try? FileManager.default.removeItem(at: folder(id))) == nil,
               FileManager.default.fileExists(atPath: folder(id).appendingPathComponent("course.json").path) {
                failure = "iPhone の空き容量を確かめて、もう一度試してね"
            }
        }
        // 見本を消したら、次に開いたときに また作らない
        if let sample = try? CourseIO.loadSampleCourse(), sample.id == id {
            try? Data().write(to: sampleDeletedMark)
        }
        if id == "sample-camera" { try? Data().write(to: cameraSampleDeletedMark) }
        reload()
        return failure
    }

    /// 見本コースを消した印
    private var sampleDeletedMark: URL { root.appendingPathComponent(".sample-deleted") }
    private var cameraSampleDeletedMark: URL { root.appendingPathComponent(".sample-camera-deleted") }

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

    // MARK: 暗号ノート

    func note(_ id: String) -> Data? { try? Data(contentsOf: file(id, "note.drawing")) }

    @discardableResult
    func writeNote(_ data: Data, for id: String) -> Bool {
        (try? FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)) != nil
            && (try? data.write(to: file(id, "note.drawing"), options: .atomic)) != nil
    }

    /// 謎カードに書きこんだもの（謎の ID → 絵）
    func cardNotes(_ id: String) -> [String: Data] {
        (try? Data(contentsOf: file(id, "cards.json"))).flatMap { try? JSONDecoder().decode([String: Data].self, from: $0) } ?? [:]
    }

    @discardableResult
    func writeCardNotes(_ notes: [String: Data], for id: String) -> Bool {
        guard let data = try? JSONEncoder().encode(notes) else { return false }
        return (try? FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)) != nil
            && (try? data.write(to: file(id, "cards.json"), options: .atomic)) != nil
    }

    /// ノートと、謎カードへの書きこみを消す
    func deleteNote(_ id: String) {
        try? FileManager.default.removeItem(at: file(id, "note.drawing"))
        try? FileManager.default.removeItem(at: file(id, "cards.json"))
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

    // MARK: 写真（カメラ）とそろう絵の画像

    private func photoURL(_ id: String, _ photo: String) -> URL {
        folder(id).appendingPathComponent("photos", isDirectory: true).appendingPathComponent("\(photo).jpg")
    }

    func photo(_ id: String, _ photo: String) -> UIImage? {
        (try? Data(contentsOf: photoURL(id, photo))).flatMap(UIImage.init(data:))
    }

    @discardableResult
    func writePhoto(_ image: UIImage, _ photo: String, for id: String) -> Bool {
        guard let data = image.jpegData(compressionQuality: 0.8) else { return false }
        let url = photoURL(id, photo)
        return (try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)) != nil
            && (try? data.write(to: url, options: .atomic)) != nil
    }

    func deletePhoto(_ id: String, _ photo: String) {
        try? FileManager.default.removeItem(at: photoURL(id, photo))
    }

    /// 写真を全部消す（最初から遊ぶとき）
    func deletePhotos(_ id: String) {
        try? FileManager.default.removeItem(at: folder(id).appendingPathComponent("photos", isDirectory: true))
    }

    private func alignURL(_ id: String, _ name: String) -> URL {
        folder(id).appendingPathComponent("align", isDirectory: true).appendingPathComponent(name)
    }

    func alignImage(_ id: String, _ name: String) -> UIImage? {
        (try? Data(contentsOf: alignURL(id, name))).flatMap(UIImage.init(data:))
    }

    /// そろう絵の画像を保存して、その名前を返す
    func writeAlignImage(_ image: UIImage, for id: String) -> String? {
        // 大きすぎると破片を作るのが重いので、長い辺を 1024 にそろえる
        let scale = min(1, 1024 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = small.jpegData(compressionQuality: 0.85) else { return nil }
        let name = "align-\(UUID().uuidString.prefix(8).lowercased()).jpg"
        let url = alignURL(id, name)
        guard (try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)) != nil,
              (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return name
    }

    // MARK: 作っておいた仕掛け（コースとは別に保存し、コースを作るときに取り込む）

    /// 作っておいた仕掛けを入れておく、見えないコースの ID（コース一覧には出ない：course.json を作らないため）
    static let libraryID = "_gimmick-library"

    /// 作っておいた仕掛け（物・置き場所・持ち物もいっしょに入れておく）
    func library() -> Course {
        if let data = try? Data(contentsOf: file(Self.libraryID, "library.json")), let c = try? CourseIO.decodeCourse(data) {
            return c
        }
        var c = Self.newCourse(id: Self.libraryID)
        c.title = "作っておいた仕掛け"
        c.turns[0].questions[0].title = "この謎（取り込むときに決める）"
        c.finale.title = "大謎"
        return c
    }

    func saveLibrary(_ course: Course) {
        try? FileManager.default.createDirectory(at: folder(Self.libraryID), withIntermediateDirectories: true)
        try? CourseIO.encode(course).write(to: file(Self.libraryID, "library.json"), options: .atomic)
    }

    /// 画像を、あるコースから別のコースへ写す（作っておいた物を取り込むとき）
    func copyImage(_ name: String, from source: String, to target: String) {
        let src = imageURL(source, name), dst = imageURL(target, name)
        guard FileManager.default.fileExists(atPath: src.path), !FileManager.default.fileExists(atPath: dst.path) else { return }
        try? FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: src, to: dst)
    }

    // MARK: 作る人の画像（物の絵など。M8。M7 の align フォルダの画像も読む）

    private func imageURL(_ id: String, _ name: String) -> URL {
        folder(id).appendingPathComponent("images", isDirectory: true).appendingPathComponent(name)
    }

    func image(_ id: String, _ name: String) -> UIImage? {
        (try? Data(contentsOf: imageURL(id, name))).flatMap(UIImage.init(data:)) ?? alignImage(id, name)
    }

    /// 作る人の画像を保存して、その名前を返す（長い辺を 1024 に）
    func writeImage(_ image: UIImage, prefix: String, for id: String) -> String? {
        let scale = min(1, 1024 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = small.pngData() else { return nil }
        let name = "\(prefix)-\(UUID().uuidString.prefix(8).lowercased()).png"
        let url = imageURL(id, name)
        guard (try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)) != nil,
              (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return name
    }

    /// 新しいコースのひな形
    static func newCourse(id: String = "course-\(UUID().uuidString.prefix(8).lowercased())") -> Course {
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
