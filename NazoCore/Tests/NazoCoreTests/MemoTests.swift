import Foundation
import Testing
@testable import NazoCore

@Suite("部屋に置くメモ")
struct MemoTests {
    private func course() throws -> Course {
        try CourseIO.loadSampleCourse()
    }

    @Test("メモは部屋に置かれ、タップで拾うと持ち物に入って読める")
    func pickUp() throws {
        var c = try course()
        let q = try #require(c.turns.first?.questions.first)
        c.places.append(Place(id: "p_memo", label: "メモの場所", mode: .hand))
        let id = c.addMemo(to: q.id, text: "小問A　黒き光を当てると…", place: "p_memo")
        #expect(c.memos(of: q.id).map(\.id) == [id])
        #expect(Validator.validate(c).isPlayable)
        var p = Player(c)
        p.send(.start)
        #expect(p.state.visible.contains { $0.action == .show(place: "p_memo", what: .item(id)) })
        #expect(!p.state.inventory.contains(id))
        p.send(.tap(target: "p_memo"))
        #expect(p.state.inventory.contains(id))
        #expect(!p.state.visible.contains { $0.action == .show(place: "p_memo", what: .item(id)) })
        #expect(c.item(id)?.text == "小問A　黒き光を当てると…")
    }

    @Test("文を変えると拾ったときの知らせも変わり、謎を消すとメモも消える")
    func editAndRemove() throws {
        var c = try course()
        let q = try #require(c.turns.first?.questions.first)
        c.places.append(Place(id: "p_memo", label: "メモの場所", mode: .hand))
        let id = c.addMemo(to: q.id, text: "まえ", place: "p_memo")
        c.setMemoText(id, "あと")
        #expect(c.gimmick("\(id):pick")?.actions.contains(.message(text: "メモを拾った：「あと」")) == true)
        c.removeQuestion(q.id)
        #expect(c.memos.isEmpty && c.gimmick("\(id):pick") == nil)
    }

    @Test("メモを消すと、置き場所も消える")
    func removeMemo() throws {
        var c = try course()
        let q = try #require(c.turns.first?.questions.first)
        c.places.append(Place(id: "p_memo", label: "メモの場所", mode: .hand))
        let id = c.addMemo(to: q.id, text: "x", place: "p_memo")
        c.removeMemo(id)
        #expect(c.memos.isEmpty && c.place("p_memo") == nil && c.gimmicks.allSatisfy { !Course.isMemoGimmick($0.id) })
    }
}
