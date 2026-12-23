import Testing
@testable import NazoCore

@Suite("部品のメニュー")
struct PartCatalogTests {
    @Test("メニューのどの部品も、最初の値から部品が作れる")
    func draftsBuild() throws {
        let c = try CourseIO.loadSampleCourse()
        for s in PartCatalog.triggers { #expect(throws: Never.self) { try JSONValue.build(Trigger.self, from: s.draft(course: c)) } }
        for s in PartCatalog.conditions { #expect(throws: Never.self) { try JSONValue.build(Condition.self, from: s.draft(course: c)) } }
        for s in PartCatalog.memories { #expect(throws: Never.self) { try JSONValue.build(Memory.self, from: s.draft(course: c)) } }
        for s in PartCatalog.actions { #expect(throws: Never.self) { try JSONValue.build(Action.self, from: s.draft(course: c)) } }
    }

    @Test("部品 → JSON の値 → 部品で元に戻る")
    func roundTrip() throws {
        let c = try CourseIO.loadSampleCourse()
        for g in c.gimmicks {
            #expect(try JSONValue.build(Trigger.self, from: JSONValue.from(g.trigger)) == g.trigger)
            for a in g.actions { #expect(try JSONValue.build(Action.self, from: JSONValue.from(a)) == a) }
        }
    }

    @Test("rule-engine.md の部品は全部メニューにある（★未決の timer・random、入れ子の anyOf・not を除く）")
    func coversTable() {
        #expect(Set(PartCatalog.triggers.map(\.kind)).count == 16)
        #expect(Set(PartCatalog.conditions.map(\.kind)).count == 10)
        #expect(Set(PartCatalog.memories.map(\.kind)).count == 6)
        #expect(Set(PartCatalog.actions.map(\.kind)).count == 18)
    }

    @Test("短い日本語の文になる")
    func summary() throws {
        let c = try CourseIO.loadSampleCourse()
        let s = PartCatalog.summary(JSONValue.from(c.gimmicks[3].trigger), family: .trigger, course: c)
        #expect(s == "持ち物を物に使った（星月太陽の鍵・宝箱）")
    }
}
