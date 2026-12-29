import Foundation
import Testing
@testable import NazoCore

/// pos から target の方を向いて撮った写真
func shot(from pos: [Double], to target: [Double], phoneHeight: Double? = nil) -> PhotoShot {
    let d = Vec3(target)! - Vec3(pos)!
    return PhotoShot(position: pos, orientation: Quat.looking(d).array, phoneHeight: phoneHeight)
}

/// y 軸のまわりに deg 回した向きで、pos から撮った写真（0° は -Z を向く）
func shot(at pos: [Double], yaw deg: Double) -> PhotoShot {
    PhotoShot(position: pos, orientation: Quat.yaw(deg).array)
}

@Suite("カメラ：写っていたかの判定")
struct PhotoVisibilityTests {
    let place = Place(id: "p", label: "p", mode: .surface, transform: Place.translation(0, 1, -2))

    @Test("正面にあれば写る・後ろや遠すぎは写らない")
    func frontBehindFar() {
        #expect(PhotoMath.isVisible(place, in: shot(at: [0, 1, 0], yaw: 0)))
        #expect(!PhotoMath.isVisible(place, in: shot(at: [0, 1, 0], yaw: 180)))
        // 3m ちょうどは写る・3.1m は写らない
        #expect(PhotoMath.isVisible(place, in: shot(at: [0, 1, 1], yaw: 0)))
        #expect(!PhotoMath.isVisible(place, in: shot(at: [0, 1, 1.1], yaw: 0)))
    }

    @Test("画面の端すぎ（中央 90% の外）は写らない")
    func edge() {
        // 縦の画角 60°・横縦 0.75 → 横の半分の tan は 0.433。90% は 0.39
        let inside = Place(id: "a", label: "a", mode: .surface, transform: Place.translation(0.38, 1, -1))
        let outside = Place(id: "b", label: "b", mode: .surface, transform: Place.translation(0.41, 1, -1))
        let s = shot(at: [0, 1, 0], yaw: 0)
        #expect(PhotoMath.isVisible(inside, in: s))
        #expect(!PhotoMath.isVisible(outside, in: s))
    }

    @Test("アップ（画角を狭く）すると、端の物は写らなくなる")
    func zoom() {
        let side = Place(id: "s", label: "s", mode: .surface, transform: Place.translation(0.3, 1, -1))
        var s = shot(at: [0, 1, 0], yaw: 0)
        #expect(PhotoMath.isVisible(side, in: s))
        // 2 倍のアップ：縦の画角 60° → 約 32°
        s.fovDeg = 2 * atan(tan(30.0 * .pi / 180) / 2) * 180 / .pi
        #expect(!PhotoMath.isVisible(side, in: s))
        #expect(PhotoMath.isVisible(place, in: s))
    }

    @Test("見え方の条件も満たさないと写らない")
    func viewRule() {
        let low = Place(id: "u", label: "u", mode: .hand, transform: Place.translation(0, 0.5, -1),
                        view: ViewRule(maxDistance: 0.8, maxHeight: 0.9))
        #expect(!PhotoMath.isVisible(low, in: shot(from: [0, 0.6, -0.4], to: [0, 0.5, -1], phoneHeight: 1.2)))
        #expect(PhotoMath.isVisible(low, in: shot(from: [0, 0.6, -0.4], to: [0, 0.5, -1], phoneHeight: 0.6)))
        #expect(!PhotoMath.isVisible(low, in: shot(from: [0, 0.6, 0.5], to: [0, 0.5, -1], phoneHeight: 0.6)))
    }
}

@Suite("カメラ：視点とそろう絵")
struct AlignTests {
    let view = Place(id: "v", label: "v", mode: .hand, transform: Place.translation(1, 1.3, -1),
                     align: AlignArt(text: "ひだり", seed: 7))

    @Test("境目ちょうどはそろう・少しでも越えるとそろわない")
    func boundaries() {
        #expect(PhotoMath.isFromViewpoint(view, shot: shot(at: [1, 1.3, -1], yaw: 0)))
        #expect(PhotoMath.isFromViewpoint(view, shot: shot(at: [1.3, 1.3, -1], yaw: 0)))
        #expect(!PhotoMath.isFromViewpoint(view, shot: shot(at: [1.31, 1.3, -1], yaw: 0)))
        #expect(PhotoMath.isFromViewpoint(view, shot: shot(at: [1, 1.3, -1], yaw: 10)))
        #expect(!PhotoMath.isFromViewpoint(view, shot: shot(at: [1, 1.3, -1], yaw: 11)))
        // 条件 fromViewpoint の値で、ゆるくもできる
        #expect(PhotoMath.isFromViewpoint(view, shot: shot(at: [1, 1.3, -1], yaw: 11), angle: 12))
    }

    @Test("破片は視点から見ると、元の絵の格子にぴったり重なる")
    func piecesOverlapFromViewpoint() throws {
        let pieces = PhotoMath.pieces(for: view)
        // 文字 3 つ → 横縦 3。6 個 → 横 6 × 縦 1
        #expect(pieces.count == 6)
        let halfW = tan(30.0 * .pi / 360), halfH = halfW / 3
        for p in pieces {
            let w = Vec3(p.world)!
            let local = w - Vec3(1, 1.3, -1)
            let z = -local.z
            // 視点から見た破片の左右・上下の端（画面の上の位置）が、格子のマスと同じ
            let x0 = (local.x - p.width / 2) / z, x1 = (local.x + p.width / 2) / z
            let y0 = (local.y + p.height / 2) / z, y1 = (local.y - p.height / 2) / z
            let uv = p.uv
            #expect(abs(x0 - (-halfW + 2 * halfW * uv.u0)) < 1e-9)
            #expect(abs(x1 - (-halfW + 2 * halfW * uv.u1)) < 1e-9)
            #expect(abs(y0 - (halfH - 2 * halfH * uv.v0)) < 1e-9)
            #expect(abs(y1 - (halfH - 2 * halfH * uv.v1)) < 1e-9)
            #expect(z >= 0.5 - 1e-9 && z <= 2.5 + 1e-9)
        }
        // となり合う破片は奥行きがちがう（ほかの場所からはばらばらに見える）
        #expect(Set(pieces.map(\.depth)).count == pieces.count)
        // 同じ seed なら同じ置き方
        #expect(PhotoMath.pieces(for: view) == pieces)
        var other = view
        other.align?.seed = 8
        #expect(PhotoMath.pieces(for: other).map(\.depth) != pieces.map(\.depth))
    }

    @Test("格子は絵の縦横の比に近くなる")
    func grid() {
        var square = view
        square.align = AlignArt(image: "x", pieces: 6, aspect: 1.5)
        let ps = PhotoMath.pieces(for: square)
        #expect(ps.first?.cols == 3 && ps.first?.rows == 2)
    }
}

@Suite("カメラ：エンジン")
struct CameraEngineTests {
    func course(_ gimmicks: [Gimmick], places: [Place]? = nil) -> Course {
        var c = miniCourse(gimmicks: [Gimmick(id: "g_cam", title: "カメラ", trigger: .start, actions: [.give(item: cameraItemID)])] + gimmicks,
                           items: ["a", "b", "c", cameraItemID])
        c.places = places ?? [
            Place(id: "p1", label: "p1", mode: .surface, transform: Place.translation(-1, 1, -2)),
            Place(id: "p2", label: "p2", mode: .surface, transform: Place.translation(1, 1, -2)),
            Place(id: "p3", label: "p3", mode: .surface, transform: Place.translation(0, 1, 2)),
            Place(id: "v", label: "v", mode: .hand, transform: Place.translation(0, 1.3, 0), align: AlignArt(text: "あ")),
        ]
        return c
    }

    let atP1 = shot(from: [-1, 1, -1], to: [-1, 1, -2])
    let atP2 = shot(from: [1, 1, -1], to: [1, 1, -2])

    @Test("カメラがなければ撮れない。撮ると写っていた物が記録される")
    func record() {
        var p = Player(course([Gimmick(id: "g_show", title: "出す", trigger: .start, actions: [.show(place: "p1", what: .item("a"))])]))
        p.send(.photo(atP1))
        #expect(p.state.allPhotos.isEmpty)
        p.send(.start)
        p.send(.photo(atP1), Sensors(elapsed: 12))
        let photo = try! #require(p.state.allPhotos.first)
        #expect(photo.id == "photo_1")
        #expect(photo.places == ["p1"])
        #expect(photo.items == ["a"])
        #expect(photo.takenAt == 12)
        #expect(photo.turn == "t1")
        // 消しても番号は戻らない
        p.send(.deletePhoto(id: "photo_1"))
        #expect(p.state.allPhotos.isEmpty)
        p.send(.photo(atP2))
        #expect(p.state.allPhotos.map(\.id) == ["photo_2"])
        // 撮影はまちがいに数えない
        #expect(p.state.wrongUses == nil)
    }

    @Test("きっかけ photo は、決めた物が写っていたときだけ")
    func photoTrigger() {
        var p = Player(course([Gimmick(id: "g", title: "撮る", trigger: .photo(targets: ["p2"]), actions: [.give(item: "a")])]))
        p.send(.start)
        p.send(.photo(atP1))
        #expect(!p.state.has("a"))
        p.send(.photo(atP2))
        #expect(p.state.has("a"))
    }

    @Test("条件 hasPhoto は、写った写真を持っているとき")
    func hasPhoto() {
        var p = Player(course([Gimmick(id: "g", title: "見る", trigger: .tap(target: "p3"), conditions: [.hasPhoto(targets: ["p1"])],
                                       actions: [.give(item: "a")])]))
        p.send(.start)
        p.send(.tap(target: "p3"))
        #expect(!p.state.has("a"))
        p.send(.photo(atP1))
        p.send(.tap(target: "p3"))
        #expect(p.state.has("a"))
    }

    @Test("写真を合わせる：順番を問うなら順番どおりだけ。写真は残る")
    func combinePhotos() {
        let g = Gimmick(id: "g", title: "合わせる", trigger: .combine(items: [], ordered: true, photos: [["p1"], ["p2"]]),
                        actions: [.give(item: "b")])
        var p = Player(course([g]))
        p.send(.start)
        p.send(.photo(atP1))
        p.send(.photo(atP2))
        p.send(.combine(items: [], photos: ["photo_2", "photo_1"]))
        #expect(!p.state.has("b"))
        p.send(.combine(items: [], photos: ["photo_1"]))
        #expect(!p.state.has("b"))
        p.send(.combine(items: [], photos: ["photo_1", "photo_2"]))
        #expect(p.state.has("b"))
        #expect(p.state.allPhotos.count == 2)

        // 順番を問わなければ逆でも合う。アイテムも一緒に比べる
        let g2 = Gimmick(id: "g", title: "合わせる", trigger: .combine(items: ["a"], ordered: false, photos: [["p1"], ["p2"]]),
                         actions: [.give(item: "b")])
        var q = Player(course([g2, Gimmick(id: "ga", title: "a", trigger: .start, actions: [.give(item: "a")])]))
        q.send(.start)
        q.send(.photo(atP1))
        q.send(.photo(atP2))
        q.send(.combine(items: [], photos: ["photo_2", "photo_1"]))
        #expect(!q.state.has("b"))
        q.send(.combine(items: ["a"], photos: ["photo_2", "photo_1"]))
        #expect(q.state.has("b"))
    }

    @Test("視点から撮るとそろって、aligned が起きる。写真に意味が付く")
    func aligned() {
        let g = Gimmick(id: "g", title: "そろう", trigger: .aligned(art: "v"), actions: [.tagPhoto(tag: "答えの印"), .give(item: "c")])
        let f = Gimmick(id: "f", title: "視点", trigger: .photo(targets: []), conditions: [.fromViewpoint(art: "v", distance: nil, angle: nil)],
                        actions: [.give(item: "a")])
        var p = Player(course([g, f]))
        p.send(.start)
        p.send(.photo(shot(at: [0, 1.3, 0.31], yaw: 0)))
        #expect(!p.state.has("c") && !p.state.has("a"))
        p.send(.photo(shot(at: [0, 1.3, 0], yaw: 11)))
        #expect(!p.state.has("c"))
        p.send(.photo(shot(at: [0.1, 1.3, 0], yaw: 9)))
        #expect(p.state.has("c") && p.state.has("a"))
        #expect(p.state.allPhotos.last?.tags == ["align:v", "答えの印"])
        #expect(p.state.allPhotos.first?.tags == [])
    }

    @Test("showText の秒が過ぎたら、表示中の物から消える")
    func textSeconds() {
        let g = Gimmick(id: "g", title: "一瞬", trigger: .tap(target: "p1"),
                        actions: [.showText(text: "7", place: "p2", style: .glow, seconds: 3)], repeat: .always)
        var p = Player(course([g]))
        p.send(.tap(target: "p1"), Sensors(elapsed: 10))
        #expect(p.state.visible.first?.until == 13)
        p.send(.tap(target: "p3"), Sensors(elapsed: 12.9))
        #expect(p.state.visible.count == 1)
        p.send(.tap(target: "p3"), Sensors(elapsed: 13))
        #expect(p.state.visible.isEmpty)
    }

    @Test("新しい部品は JSON で書いて読める")
    func coding() throws {
        let parts: [Trigger] = [.photo(targets: ["p1"]), .photo(targets: []), .aligned(art: "v"),
                                .combine(items: ["a"], ordered: true, photos: [["p1"], ["p2", "a"]])]
        for t in parts { #expect(try JSONDecoder().decode(Trigger.self, from: JSONEncoder().encode(t)) == t) }
        let conds: [Condition] = [.hasPhoto(targets: ["p1"]), .fromViewpoint(art: "v", distance: 0.5, angle: nil)]
        for c in conds { #expect(try JSONDecoder().decode(Condition.self, from: JSONEncoder().encode(c)) == c) }
        let acts: [Action] = [.tagPhoto(tag: "x"), .showText(text: "7", place: "p", style: .glow, seconds: 3)]
        for a in acts { #expect(try JSONDecoder().decode(Action.self, from: JSONEncoder().encode(a)) == a) }
        // 前の版の途中保存（photos なし）も読める
        var state = GameState(currentTurn: "t1")
        state.photos = nil
        let back = try CourseIO.decodeState(CourseIO.encode(state))
        #expect(back.allPhotos.isEmpty)
    }
}

@Suite("見本 2「写真に残された手がかり」")
struct CameraSampleTests {
    @Test("通しで遊んでクリアできる（M8：猫・地図・そろう絵・人見知りの文字・蝶・人形）")
    func playThrough() throws {
        let c = try CourseIO.loadCameraSample()
        var p = Player(c)
        p.send(.start, Sensors(elapsed: 0))
        #expect(p.state.has(cameraItemID))

        // 1. 猫は動いている：5 秒後は真ん中（x=0）にいる。はじめの所を撮っても写らない
        p.send(.photo(shot(from: [-1.5, 1.0, 0], to: [-1.5, 0.15, -1.5])), Sensors(elapsed: 5))
        #expect(p.state.allPhotos.last?.things?.contains("t_cat") != true)
        p.send(.photo(shot(from: [0, 1.0, 0], to: [0, 0.15, -1.5])), Sensors(elapsed: 5))
        let cat = try #require(p.state.allPhotos.last)
        #expect(cat.things?.contains("t_cat") == true)
        #expect(p.state.has(cat.id))
        p.send(.openPhoto(id: cat.id, zoomed: true), Sensors(elapsed: 6))
        #expect(p.lastActions.contains { if case .message = $0 { true } else { false } })
        p.send(.answer(id: "q_1", text: "なな"))
        #expect(p.state.isSolved("q_1"))

        // 2. 地図の左 → 右
        p.send(.photo(shot(from: [-0.3, 1.2, -0.3], to: [-0.3, 0.75, -1])), Sensors(elapsed: 7))
        let left = try #require(p.state.allPhotos.last)
        p.send(.photo(shot(from: [2.6, 1.6, -1.8], to: [2.6, 1.9, -2.8])), Sensors(elapsed: 8))
        let right = try #require(p.state.allPhotos.last)
        p.send(.combine(items: [], photos: [right.id, left.id]))
        #expect(!p.state.has("i_map"))
        p.send(.combine(items: [], photos: [left.id, right.id]))
        #expect(p.state.has("i_map") && p.state.isSolved("q_2"))

        // 3. そろう絵
        p.send(.photo(shot(at: [1.81, 1.3, -1], yaw: 0)), Sensors(elapsed: 9))
        p.send(.photo(shot(at: [1.5, 1.3, -1], yaw: -11)), Sensors(elapsed: 9))
        #expect(!p.state.isSolved("q_3"))
        p.send(.photo(shot(at: [1.5, 1.3, -1], yaw: 0)), Sensors(elapsed: 9))
        #expect(p.state.isSolved("q_3"))
        p.send(.answer(id: "t1", text: "ひなた"))
        #expect(p.state.currentTurn == "t2")

        // 4. 人見知りの文字：外カメでは写らない。窓に背を向けて内カメで撮ると写る
        p.send(.photo(shot(from: [-1.8, 1.3, -1.5], to: [-1.8, 1.3, -2.8])), Sensors(elapsed: 10))
        #expect(p.state.allPhotos.last?.things?.contains("t_shy") != true)
        #expect(!p.state.isSolved("q_4"))
        var selfie = shot(at: [-1.8, 1.3, -1.5], yaw: 180)
        selfie.camera = .front
        p.send(.photo(selfie), Sensors(elapsed: 10))
        #expect(p.state.allPhotos.last?.things?.contains("t_shy") == true)
        #expect(p.state.isSolved("q_4"))

        // 5. 蝶を撮ると写真に閉じ込められ、同じ所を撮っても写らない。花びんに使うと出てくる
        let fly = try #require(p.state.thingPosition("t_butterfly", in: c, at: 30))
        p.send(.photo(shot(from: [fly[0], fly[1], fly[2] + 1.2], to: fly)), Sensors(elapsed: 30))
        let trap = try #require(p.state.allPhotos.last)
        #expect(trap.things?.contains("t_butterfly") == true)
        #expect(p.state.thing("t_butterfly", in: c)?.capturedIn == trap.id)
        #expect(p.state.captured?[trap.id] == ["t_butterfly"])
        p.send(.photo(shot(from: [fly[0], fly[1], fly[2] + 1.2], to: fly)), Sensors(elapsed: 30))
        #expect(p.state.allPhotos.last?.things?.contains("t_butterfly") != true)
        p.send(.use(item: trap.id, target: "p_flower"), Sensors(elapsed: 31))
        let butterfly = try #require(p.state.thing("t_butterfly", in: c))
        #expect(butterfly.capturedIn == nil && butterfly.place == "p_flower" && butterfly.behavior.speech == "みつを ありがとう")
        #expect(p.state.isSolved("q_5"))

        // 6. 人形：見ていない 3 秒ごとに近づく。見ると数え直す。4 回目でドアに着いて「かべ」
        func away(_ t: Double) { p.send(.pose(PoseSample(position: [0, 1.3, 0], orientation: Quat.yaw(0).array)), Sensors(elapsed: t)) }
        func lookDoll(_ t: Double) {
            let d = p.state.thingPosition("t_doll", in: c, at: t)!
            let from = [d[0], d[1] + 0.5, d[2] - 1.5]
            p.send(.pose(PoseSample(position: from, orientation: Quat.looking(Vec3(d)! - Vec3(from)!).array)), Sensors(elapsed: t))
        }
        away(40)
        away(43)
        #expect(p.state.counters["c_doll"] == 1)
        lookDoll(43.5)
        lookDoll(43.9)
        #expect(p.state.gaze?["t_doll"]?.looking == true)
        away(44)
        away(46)
        #expect(p.state.counters["c_doll"] == 1)
        away(47)
        #expect(p.state.counters["c_doll"] == 2)
        away(50)
        #expect(p.state.counters["c_doll"] == 3)
        #expect(p.state.thing("t_doll", in: c)?.behavior.speech == nil)
        away(53)
        #expect(p.state.thing("t_doll", in: c)?.behavior.speech == "かべ")
        #expect(p.state.thing("t_doll", in: c)?.place == "p_door")
        p.send(.answer(id: "q_6", text: "かべ"))
        p.send(.answer(id: "t2", text: "うみべ"))
        #expect(p.state.currentTurn == nil)
        p.send(.answer(id: "q_final", text: "すな"))
        #expect(p.state.cleared)
    }

    @Test("検証でエラーがなく、詰みもない")
    func validates() throws {
        let r = Validator.validate(try CourseIO.loadCameraSample())
        #expect(r.errors.isEmpty, "\(r.errors.map(\.message))")
        #expect(!r.issues.contains { $0.message.contains("クリアに届きません") || $0.message.contains("確かめきれません") })
    }

    @Test("カメラがないと、写真を使う仕掛けはエラー")
    func noCamera() throws {
        var c = try CourseIO.loadCameraSample()
        c.gimmicks.removeAll { $0.id == "g_camera" }
        #expect(Validator.validate(c).errors.contains { $0.message.contains("カメラ") })
    }

    @Test("そろう絵の値が範囲の外ならエラー")
    func alignRanges() throws {
        var c = try CourseIO.loadCameraSample()
        let i = try #require(c.places.firstIndex { $0.id == "p_align" })
        c.places[i].align?.distance = 1.5
        c.places[i].align?.depthMin = 3
        c.places[i].align?.image = "x"
        let msgs = Validator.validate(c).errors.map(\.message)
        #expect(msgs.contains { $0.contains("そろったとみなす距離") })
        #expect(msgs.contains { $0.contains("近い方を遠い方より") })
        #expect(msgs.contains { $0.contains("どちらか 1 つだけ") })
    }

    @Test("どこから撮っても写せない置き場所はエラー")
    func unphotographable() throws {
        var c = try CourseIO.loadCameraSample()
        let i = try #require(c.places.firstIndex { $0.id == "p_map_r" })
        c.places[i].view = ViewRule(minHeight: 2, maxHeight: 1)
        #expect(Validator.validate(c).errors.contains { $0.message.contains("どこから撮っても写せません") })
    }
}
