import Foundation
import Testing
@testable import NazoCore

@Suite("合成台のヒント")
struct CombineHintTests {
    @Test("かけらを合わせる宝箱だけに出る。カギがそのまま手に入る宝箱には出ない")
    func onlyForPieces() {
        var c = TreasureHunt.small.course(id: "x")
        #expect(Engine(course: c).combineHint(for: "q_final") == "カギのかけらを 合成台に 置くと…？")
        #expect(Engine(course: c).combineHint(for: "q_1") == nil)
        #expect(Engine(course: c).combineHint(for: "q_2") == nil)
        c.setReveal(Reveal(.keyChest, keyFrom: ["q_1"]), for: "q_final")
        #expect(Engine(course: c).combineHint(for: "q_final") == nil)
    }

    @Test("見本コースの、手で作ったカギにも出る")
    func sample() throws {
        let c = try CourseIO.loadSampleCourse()
        #expect(c.allQuestions.contains { Engine(course: c).combineHint(for: $0.id) == "カギのかけらを 合成台に 置くと…？" })
    }

    @Test("アプリが用意した前の名前のヒントだけ、合成台に直す")
    func rename() throws {
        for (old, new) in Course.renamedHints {
            #expect(old != new && new.contains("合成台"))
            var c = miniCourse(gimmicks: [])
            c.turns[0].questions[0].hints = [old, "じぶんで書いた 合わせる台"]
            c.refreshRenamedHints()
            #expect(c.turns[0].questions[0].hints == [new, "じぶんで書いた 合わせる台"])
        }
        // 見本は、もう新しい名前になっている
        for var c in [try CourseIO.loadSampleCourse(), try CourseIO.loadCameraSample()] {
            let before = c
            c.refreshRenamedHints()
            #expect(c == before)
        }
    }
}
