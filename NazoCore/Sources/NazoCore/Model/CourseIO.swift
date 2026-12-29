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
        try makeDecoder().decode(Course.self, from: data)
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
