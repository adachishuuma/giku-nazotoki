import Foundation

/// コースと遊びの状態を JSON で読み書きする。
public enum CourseIO {
    public static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    public static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public static func decodeCourse(_ data: Data) throws -> Course {
        do {
            return try makeDecoder().decode(Course.self, from: data)
        } catch {
            guard let cleaned = droppingRemovedParts(data) else { throw error }
            return try makeDecoder().decode(Course.self, from: cleaned)
        }
    }

    /// 前にためした「息を吹く・声を伸ばす」の仕掛けを外す（なくした部品が 1 つでもあると、コース全体が読めなくなるため）。
    /// 外すものがなければ nil
    private static func droppingRemovedParts(_ data: Data) -> Data? {
        guard var course = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let gimmicks = course["gimmicks"] as? [[String: Any]] else { return nil }
        func usesRemoved(_ value: Any) -> Bool {
            if let list = value as? [Any] { return list.contains(where: usesRemoved) }
            guard let part = value as? [String: Any] else { return false }
            if let kind = part["kind"] as? String, ["blow", "sustain", "reading"].contains(kind) { return true }
            return part["effect"] as? String == "dim" || part.values.contains(where: usesRemoved)
        }
        let kept = gimmicks.filter { !usesRemoved($0) }
        guard kept.count < gimmicks.count else { return nil }
        course["gimmicks"] = kept
        if let flags = course["flags"] as? [String] { course["flags"] = flags.filter { !$0.hasPrefix("paper:") } }
        return try? JSONSerialization.data(withJSONObject: course)
    }

    public static func encode(_ course: Course) throws -> Data {
        try makeEncoder().encode(course)
    }

    public static func decodeState(_ data: Data) throws -> GameState {
        try makeDecoder().decode(GameState.self, from: data)
    }

    public static func encode(_ state: GameState) throws -> Data {
        try makeEncoder().encode(state)
    }

    /// 見本のコース「消えた宝箱の鍵」（sample-course.md）
    public static func loadSampleCourse() throws -> Course {
        guard let url = Bundle.module.url(forResource: "sample-course", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try decodeCourse(Data(contentsOf: url))
    }

    /// 見本のコース 2「写真に残された手がかり」（カメラ。sample-course.md）
    public static func loadCameraSample() throws -> Course {
        guard let url = Bundle.module.url(forResource: "sample-camera", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try decodeCourse(Data(contentsOf: url))
    }
}
