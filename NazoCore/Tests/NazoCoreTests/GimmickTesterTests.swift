import Testing
@testable import NazoCore

@Suite("作る画面：試す")
struct GimmickTesterTests {
    @Test("見本の仕掛けは全部「試す」で動く")
    func sampleGimmicksFire() throws {
        let c = try CourseIO.loadSampleCourse()
        for g in c.gimmicks {
            let r = GimmickTester.run(g, in: c)
            #expect(r.fired, "\(g.id) が動かなかった：\(r.log)")
            #expect(r.outputs.contains(.action(g.actions[0], gimmick: g.id, progress: nil)) || g.memory != nil)
        }
    }

    @Test("記憶つき（8 回こする）も満たすまで動かす")
    func memory() throws {
        let c = try CourseIO.loadSampleCourse()
        let g = Gimmick(id: "g_rub", title: "壁をこする", trigger: .rub(target: "p_wall", count: 1), conditions: [.lookingAt(target: "p_wall")],
                        memory: .count(n: 8), actions: [.reveal(text: "315", place: "p_wall")])
        let r = GimmickTester.run(g, in: c)
        #expect(r.fired)
        #expect(r.outputs.contains(.progress(gimmick: "g_rub", current: 7, total: 8)))
    }

    @Test("満たせない条件なら動かない")
    func cannotFire() throws {
        let c = try CourseIO.loadSampleCourse()
        let g = Gimmick(id: "g_x", title: "x", trigger: .tap(target: "p_desk"), conditions: [.has(item: "i_key"), .notHas(item: "i_key")],
                        actions: [.message(text: "x")])
        #expect(!GimmickTester.run(g, in: c).fired)
    }
}
