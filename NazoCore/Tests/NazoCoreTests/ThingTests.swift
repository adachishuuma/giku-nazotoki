import Foundation
import Testing
@testable import NazoCore

/// M8 の部品を試す小さなコース。p1 は前（-Z に 2m）、p2 は後ろ（+Z に 2m）、v はそろう絵の視点
func thingCourse(things: [Thing] = [], gimmicks: [Gimmick] = [], camera: CameraSettings? = nil,
                 presets: [PresetPhoto]? = nil) -> Course {
    let q = Question(id: "q1", kind: .solve, title: "小問1", prompt: Prompt(text: "?"), answers: ["あ"], hints: ["h"])
    let turn = Turn(id: "t1", title: "ターン1", questions: [q], join: JoinRule([JoinPick(question: "q1", index: 1)]), answers: ["あ"])
    let places = [
        Place(id: "p1", label: "前", mode: .surface, transform: Place.translation(0, 1, -2)),
        Place(id: "p2", label: "後ろ", mode: .surface, transform: Place.translation(0, 1, 2)),
        Place(id: "p3", label: "右", mode: .surface, transform: Place.translation(2, 1, 0)),
        Place(id: "v", label: "視点", mode: .hand, transform: Place.translation(0, 1, 0), align: AlignArt(text: "あい")),
    ]
    let start = Gimmick(id: "g_cam", title: "カメラ", trigger: .start, actions: [.give(item: cameraItemID)])
    return Course(id: "m8", title: "M8", places: places,
                  items: [ItemDef(id: cameraItemID, name: "カメラ", icon: "📷"), ItemDef(id: "a", name: "a", icon: "a")],
                  turns: [turn], finale: Finale(id: "fin", title: "大謎", prompt: Prompt(text: "?"), answers: ["い"], hints: ["h"], onSolved: [.clear]),
                  gimmicks: [start] + gimmicks, things: things, camera: camera, presetPhotos: presets)
}

func thing(_ id: String, at place: String, _ v: ThingVisibility = .normal, route: ThingRoute? = nil) -> Thing {
    Thing(id: id, label: id, look: ThingLook(asset: "ghost"), place: place, behavior: ThingBehavior(visibility: v, route: route))
}

/// 内カメで撮った写真（スマホは yaw の向き。内カメはその反対を写す）
func selfie(at pos: [Double], yaw: Double) -> PhotoShot {
    var s = shot(at: pos, yaw: yaw)
    s.camera = .front
    return s
}

@Suite("物：写り方と内カメ")
struct ThingVisibilityTests {
    @Test("写り方ごとに、外カメ・内カメの写真に写るか", arguments: [
        (ThingVisibility.normal, true, true), (.screenOnly, false, false), (.photoOnly, true, true),
        (.backOnly, true, false), (.frontOnly, false, true), (.hidden, false, false),
    ])
    func modes(v: ThingVisibility, back: Bool, front: Bool) {
        var p = Player(thingCourse(things: [thing("t", at: "p1", v)]))
        p.send(.start)
        // 外カメ：p1 の方を向く。内カメ：p1 に背を向ける
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect((p.state.allPhotos.last?.things?.contains("t") == true) == back)
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 180)))
        #expect((p.state.allPhotos.last?.things?.contains("t") == true) == front)
        #expect(p.state.allPhotos.last?.camera == .front)
    }

    @Test("内カメは反対の向きを写す（後ろの置き場所が写り、前は写らない）")
    func frontIsOpposite() {
        var p = Player(thingCourse())
        p.send(.start)
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 0)))
        let r = p.state.allPhotos.last!
        #expect(r.places.contains("p2") && !r.places.contains("p1"))
    }

    @Test("写る距離はコースの設定で変えられる")
    func distance() {
        var near = Player(thingCourse(camera: CameraSettings(photoDistance: 1.5)))
        near.send(.start)
        near.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(!near.state.allPhotos.last!.places.contains("p1"))
        var far = Player(thingCourse())
        far.send(.start)
        far.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(far.state.allPhotos.last!.places.contains("p1"))
    }

    @Test("写真は持ち物に入り、何枚目かが付く。消すと持ち物からも消える")
    func photoIsItem() {
        var p = Player(thingCourse())
        p.send(.start)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.has("photo_1") && p.state.has("photo_2"))
        #expect(p.state.photo("photo_2")?.index == 2)
        // 写真を手に入れても itemGot は起きない
        #expect(!p.lastOutputs.contains { if case .action(.give, _, _) = $0 { true } else { false } })
        p.send(.deletePhoto(id: "photo_1"))
        #expect(!p.state.has("photo_1") && p.state.photo("photo_1") == nil)
    }

    @Test("フィルムが残っていないと撮れない。内カメが使えないコースでは内カメで撮れない")
    func filmAndFront() {
        var p = Player(thingCourse(camera: CameraSettings(film: 1, front: false)))
        p.send(.start)
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.allPhotos.isEmpty)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.allPhotos.count == 1 && p.state.filmLeft(in: p.engine.course) == 0)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.allPhotos.count == 1)
    }

    @Test("M7 の途中保存（写真が持ち物にない）も、写真を持っていることにする")
    func oldSave() {
        var p = Player(thingCourse(gimmicks: [Gimmick(id: "g", title: "g", trigger: .tap(target: "p3"),
                                                       conditions: [.hasPhoto(targets: ["p1"])], actions: [.give(item: "a")])]))
        p.send(.start)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        p.state.inventory.removeAll { $0.hasPrefix("photo_") }
        p.send(.tap(target: "p3"))
        #expect(p.state.has("a"))
    }
}

@Suite("写真の絞り込み")
struct PhotoFilterTests {
    @Test("撮った：何が写った・どのカメラ・どこから（視点・近く）・顔・見ていない・何枚目")
    func filters() {
        func fires(_ f: PhotoFilter, _ s: PhotoShot, before: [PhotoShot] = []) -> Bool {
            var p = Player(thingCourse(things: [thing("t", at: "p2")],
                                       gimmicks: [Gimmick(id: "g", title: "g", trigger: .photo(targets: [], filter: f), actions: [.give(item: "a")])]))
            p.send(.start)
            for b in before { p.send(.photo(b)) }
            p.send(.photo(s))
            return p.state.has("a")
        }
        let back = shot(at: [0, 1, 0], yaw: 0)
        #expect(fires(["p1"], back))
        #expect(!fires(["p2"], back))
        #expect(fires(PhotoFilter(shows: ["t"], camera: .front), selfie(at: [0, 1, 0], yaw: 0)))
        #expect(!fires(PhotoFilter(camera: .front), back))
        #expect(fires(PhotoFilter(from: "v"), back))
        #expect(!fires(PhotoFilter(from: "v"), shot(at: [0.5, 1, 0], yaw: 0)))
        #expect(fires(PhotoFilter(near: "p3", nearDistance: 1), shot(at: [1.5, 1, 0], yaw: 0)))
        #expect(!fires(PhotoFilter(near: "p3", nearDistance: 1), back))
        var face = selfie(at: [0, 1, 0], yaw: 0)
        face.face = true
        #expect(fires(PhotoFilter(face: true), face))
        #expect(!fires(PhotoFilter(face: true), selfie(at: [0, 1, 0], yaw: 0)))
        var away = back
        away.watching = false
        #expect(fires(PhotoFilter(notWatching: true), away))
        // 分からない（機種が対応していない）ときは「見ていない」にしない
        #expect(!fires(PhotoFilter(notWatching: true), back))
        #expect(fires(PhotoFilter(index: 2), back, before: [back]))
        #expect(!fires(PhotoFilter(index: 2), back))
    }

    @Test("こんな写真を持っている：持ち物から外した写真は数えない")
    func hasPhoto() {
        let g = Gimmick(id: "g", title: "g", trigger: .tap(target: "p3"),
                        conditions: [.hasPhoto(targets: [], filter: PhotoFilter(shows: ["p2"], camera: .front))], actions: [.give(item: "a")])
        let take = Gimmick(id: "tk", title: "取る", trigger: .tap(target: "p1"), actions: [.take(item: "photo_2")])
        var p = Player(thingCourse(gimmicks: [g, take]))
        p.send(.start)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 180)))  // 外カメで後ろ：カメラが違う
        p.send(.tap(target: "p3"))
        #expect(!p.state.has("a"))
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 0)))
        p.send(.tap(target: "p1"))  // photo_2 を取る
        p.send(.tap(target: "p3"))
        #expect(!p.state.has("a"))
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 0)))
        p.send(.tap(target: "p3"))
        #expect(p.state.has("a"))
    }

    @Test("写真を部屋の物に使う・合わせる台で写真の中身で合わせる")
    func useAndCombine() {
        let use = Gimmick(id: "u", title: "使う", trigger: .use(item: "", target: "p3", photo: PhotoFilter(camera: .front)), actions: [.give(item: "a")])
        let comb = Gimmick(id: "c", title: "合わせる",
                           trigger: .combine(items: [], ordered: true, photos: [PhotoFilter(shows: ["p1"]), PhotoFilter(camera: .front)]),
                           actions: [.setFlag(flag: "f", value: true)])
        var c = thingCourse(gimmicks: [use, comb])
        c.flags = ["f"]
        var p = Player(c)
        p.send(.start)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))   // photo_1 外カメ・前
        p.send(.photo(selfie(at: [0, 1, 0], yaw: 0)))  // photo_2 内カメ
        p.send(.use(item: "photo_1", target: "p3"))
        #expect(!p.state.has("a"))
        p.send(.use(item: "photo_2", target: "p3"))
        #expect(p.state.has("a"))
        p.send(.combine(items: [], photos: ["photo_2", "photo_1"]))
        #expect(!p.state.flag("f"))
        p.send(.combine(items: [], photos: ["photo_1", "photo_2"]))
        #expect(p.state.flag("f"))
    }

    @Test("写真を開いた・拡大した")
    func opened() {
        let g = Gimmick(id: "g", title: "g", trigger: .photoOpened(filter: ["p1"], zoomed: true), actions: [.give(item: "a")])
        var p = Player(thingCourse(gimmicks: [g]))
        p.send(.start)
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        p.send(.openPhoto(id: "photo_1", zoomed: false))
        #expect(!p.state.has("a"))
        p.send(.openPhoto(id: "photo_1", zoomed: true))
        #expect(p.state.has("a"))
    }

    @Test("あらかじめ撮った写真を渡す")
    func preset() {
        let g = Gimmick(id: "g", title: "g", trigger: .tap(target: "p3"), actions: [.givePhoto(preset: "pp")])
        let h = Gimmick(id: "h", title: "h", trigger: .tap(target: "p1"), conditions: [.hasPhoto(targets: [], filter: PhotoFilter(preset: "pp"))],
                        actions: [.give(item: "a")])
        var p = Player(thingCourse(things: [thing("t", at: "p1")], gimmicks: [g, h],
                                   presets: [PresetPhoto(id: "pp", image: "x", label: "古い写真", shows: ["t", "p2"])]))
        p.send(.start)
        p.send(.tap(target: "p3"))
        let r = p.state.photo("preset_pp")
        #expect(r?.things == ["t"] && r?.places == ["p2"] && p.state.has("preset_pp"))
        #expect(p.state.photoSerial == nil)  // フィルムは減らない
        p.send(.tap(target: "p1"))
        #expect(p.state.has("a"))
    }
}

@Suite("視線")
struct GazeTests {
    let front = PoseSample(position: [0, 1, 0], orientation: Quat.yaw(0).array)
    let back = PoseSample(position: [0, 1, 0], orientation: Quat.yaw(180).array)

    @Test("見た瞬間は 0.3 秒入ってから。目をそらすと「目をそらした瞬間」")
    func startEnd() {
        let gs = Gimmick(id: "s", title: "s", trigger: .gazeStart(target: "p1"), actions: [.addCounter(counter: "c", value: 1)], repeat: .always)
        let ge = Gimmick(id: "e", title: "e", trigger: .gazeEnd(target: "p1"), actions: [.addCounter(counter: "c", value: 10)], repeat: .always)
        var c = thingCourse(gimmicks: [gs, ge])
        c.counters = ["c"]
        var p = Player(c)
        p.send(.start)
        p.send(.pose(front), Sensors(elapsed: 1))
        p.send(.pose(front), Sensors(elapsed: 1.2))
        #expect(p.state.counters["c"] == 0)
        p.send(.pose(front), Sensors(elapsed: 1.3))
        #expect(p.state.counters["c"] == 1)
        p.send(.pose(front), Sensors(elapsed: 1.5))
        #expect(p.state.counters["c"] == 1)
        p.send(.pose(back), Sensors(elapsed: 1.7))
        #expect(p.state.counters["c"] == 11)
    }

    @Test("〇秒見ていない：その秒ごとに起き、見ると数え直す。動く物でも今の位置で見る")
    func unwatched() {
        let g = Gimmick(id: "u", title: "u", trigger: .unwatched(target: "t", seconds: 2), actions: [.addCounter(counter: "c", value: 1)], repeat: .always)
        var c = thingCourse(things: [thing("t", at: "p1")], gimmicks: [g])
        c.counters = ["c"]
        var p = Player(c)
        p.send(.start)
        p.send(.pose(back), Sensors(elapsed: 0))
        p.send(.pose(back), Sensors(elapsed: 1.9))
        #expect(p.state.counters["c"] == 0)
        p.send(.pose(back), Sensors(elapsed: 2.1))
        #expect(p.state.counters["c"] == 1)
        p.send(.pose(back), Sensors(elapsed: 4.0))
        #expect(p.state.counters["c"] == 2)
        p.send(.pose(front), Sensors(elapsed: 4.1))
        p.send(.pose(front), Sensors(elapsed: 4.5))
        p.send(.pose(back), Sensors(elapsed: 5.0))
        p.send(.pose(back), Sensors(elapsed: 6.4))
        #expect(p.state.counters["c"] == 2)
        p.send(.pose(back), Sensors(elapsed: 6.6))
        #expect(p.state.counters["c"] == 3)
    }

    @Test("見ている・視界の外・この方向を向いている・画面を見ている")
    func conditions() {
        func ok(_ cond: Condition, _ pose: PoseSample?) -> Bool {
            var p = Player(thingCourse(gimmicks: [Gimmick(id: "g", title: "g", trigger: .tap(target: "p3"), conditions: [cond], actions: [.give(item: "a")])]))
            p.send(.start)
            if let pose { p.send(.pose(pose), Sensors(elapsed: 1)) }
            p.send(.tap(target: "p3"), Sensors(elapsed: 1))
            return p.state.has("a")
        }
        #expect(ok(.looking(target: "p1"), front))
        #expect(!ok(.looking(target: "p1"), back))
        #expect(ok(.outOfView(target: "p1"), back))
        #expect(!ok(.outOfView(target: "p1"), front))
        #expect(!ok(.outOfView(target: "p1"), nil))  // まだ向きが分からない
        let side = PoseSample(position: [0, 1, 0], orientation: Quat.yaw(25).array)
        #expect(ok(.facing(target: "p1", angle: nil), side))
        #expect(!ok(.facing(target: "p1", angle: 20), side))
        var watching = front
        watching.watching = true
        #expect(ok(.watchingScreen(value: true), watching))
        #expect(!ok(.watchingScreen(value: true), front))  // 機種が対応していない
        #expect(!ok(.watchingScreen(value: false), front))
    }
}

@Suite("物のふるまいと、閉じ込める・放す")
struct ThingBehaviorTests {
    @Test("動きの計算：途中・最後・繰り返し・速さ 0")
    func route() {
        let pts: [[Double]] = [[0, 0, 0], [2, 0, 0]]
        #expect(ThingMath.position(along: pts, route: ThingRoute(speed: 1), at: 1) == [1, 0, 0])
        #expect(ThingMath.position(along: pts, route: ThingRoute(speed: 1), at: 5) == [2, 0, 0])
        #expect(ThingMath.position(along: pts, route: ThingRoute(speed: 1, loop: true), at: 3) == [1, 0, 0])
        #expect(ThingMath.position(along: pts, route: ThingRoute(speed: 0), at: 0) == [2, 0, 0])
        #expect(ThingMath.position(along: pts, route: ThingRoute(speed: 1, startedAt: 10), at: 11) == [1, 0, 0])
    }

    @Test("動かす：置き場所へ・少しずつ・遊ぶ人に近づく（0.5m 手前）・離れる")
    func move() throws {
        let gimmicks = [
            Gimmick(id: "a", title: "a", trigger: .tap(target: "p1"), actions: [.moveThing(thing: "t", to: .place, places: ["p3"], speed: 0)], repeat: .always),
            Gimmick(id: "b", title: "b", trigger: .tap(target: "p2"), actions: [.moveThing(thing: "t", to: .place, places: ["p1"], distance: 1, speed: 0)], repeat: .always),
            Gimmick(id: "c", title: "c", trigger: .tap(target: "v"), actions: [.moveThing(thing: "t", to: .towardPlayer, speed: 0)], repeat: .always),
            Gimmick(id: "d", title: "d", trigger: .shake, actions: [.moveThing(thing: "t", to: .awayFromPlayer, speed: 0)], repeat: .always),
        ]
        let c = thingCourse(things: [thing("t", at: "p3")], gimmicks: gimmicks)
        var p = Player(c)
        p.send(.start)
        p.send(.tap(target: "p2"), Sensors(elapsed: 1))  // p3 (2,1,0) から p1 (0,1,-2) へ 1m
        let pos = try #require(p.state.thingPosition("t", in: c, at: 1))
        #expect(abs((Vec3(pos)! - Vec3(2, 1, 0)).length - 1) < 1e-9)
        #expect(p.state.thing("t", in: c)?.place == "p3")
        p.send(.tap(target: "p1"), Sensors(elapsed: 2))
        #expect(p.state.thing("t", in: c)?.place == "p3" && p.state.thingPosition("t", in: c, at: 2) == [2, 1, 0])
        p.send(.pose(PoseSample(position: [-2, 1.4, 0], orientation: Quat.yaw(0).array)), Sensors(elapsed: 3))
        p.send(.tap(target: "v"), Sensors(elapsed: 3))
        let near = try #require(p.state.thingPosition("t", in: c, at: 3))
        #expect(abs(near[0] - -1.5) < 1e-9 && near[1] == 1)  // 高さはそのまま、0.5m 手前
        p.send(.shake, Sensors(elapsed: 4))
        let far = try #require(p.state.thingPosition("t", in: c, at: 4))
        #expect(abs(far[0] - -0.5) < 1e-9)
    }

    @Test("写り方・動き方・向き・しゃべる・持たせる")
    func behaviors() {
        let g = Gimmick(id: "g", title: "g", trigger: .tap(target: "p1"), actions: [
            .setVisibility(thing: "t", visibility: .photoOnly), .setMotion(thing: "t", motion: .spin),
            .faceThing(thing: "t", facing: .place, place: "p2"), .speak(thing: "t", text: "こんにちは"),
            .holdThing(thing: "t", item: "a", text: "札"),
        ])
        let c = thingCourse(things: [thing("t", at: "p1")], gimmicks: [g])
        var p = Player(c)
        p.send(.start)
        p.send(.tap(target: "p1"))
        let b = p.state.thing("t", in: c)!.behavior
        #expect(b.visibility == .photoOnly && b.motion == .spin && b.facing == .place && b.facingPlace == "p2")
        #expect(b.speech == "こんにちは" && b.holdItem == "a" && b.holdText == "札")
    }

    @Test("閉じ込める：写った物が部屋から消えて写真に入る。放す：使った場所に出る")
    func captureRelease() {
        let cap = Gimmick(id: "cap", title: "cap", trigger: .photo(targets: ["t"]), actions: [.capture(thing: nil)])
        let rel = Gimmick(id: "rel", title: "rel", trigger: .use(item: "", target: "p3", photo: ["t"]), actions: [.release(place: nil)])
        let c = thingCourse(things: [thing("t", at: "p1"), thing("u", at: "p2")], gimmicks: [cap, rel])
        var p = Player(c)
        p.send(.start)
        // 写っていない物は閉じ込めない
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.thing("t", in: c)?.capturedIn == "photo_1")
        #expect(p.state.thing("u", in: c)?.capturedIn == nil)
        #expect(p.state.captured?["photo_1"] == ["t"])
        // 閉じ込めた物は写らない・見えない
        p.send(.photo(shot(at: [0, 1, 0], yaw: 0)))
        #expect(p.state.photo("photo_2")?.things == nil)
        p.send(.use(item: "photo_1", target: "p3"))
        let t = p.state.thing("t", in: c)!
        #expect(t.capturedIn == nil && t.place == "p3" && p.state.captured?["photo_1"] == nil)
        // 途中保存から続けても残る
        let back = try? CourseIO.decodeState(CourseIO.encode(p.state))
        #expect(back?.thing("t", in: c)?.place == "p3")
    }

    @Test("物・部品・写真の絞り込みは JSON で行き来できる")
    func coding() throws {
        let t = Thing(id: "t", label: "猫", look: ThingLook(asset: "cat", text: "なな"), place: "p1", size: 0.4,
                      behavior: ThingBehavior(visibility: .frontOnly, mirror: .mirrored, motion: .float, facing: .place, facingPlace: "p2",
                                              speech: "にゃ", holdItem: "a", holdText: "札", route: ThingRoute(places: ["p1", "p2"], speed: 0.5, loop: true)))
        #expect(try JSONDecoder().decode(Thing.self, from: JSONEncoder().encode(t)) == t)
        let f = PhotoFilter(shows: ["t"], from: "v", near: "p1", nearDistance: 2, camera: .front, face: true, notWatching: true, index: 3, tag: "x", preset: "pp")
        #expect(try JSONDecoder().decode(PhotoFilter.self, from: JSONEncoder().encode(f)) == f)
        // 写っている物だけの絞り込みは、M7 と同じ文字の配列
        #expect(String(data: try JSONEncoder().encode(PhotoFilter(shows: ["p1"])), encoding: .utf8) == "[\"p1\"]")
        let triggers: [Trigger] = [.photo(targets: ["t"], filter: PhotoFilter(camera: .front)), .photoOpened(filter: ["t"], zoomed: true),
                                   .gazeStart(target: "t"), .gazeEnd(target: "p1"), .unwatched(target: "t", seconds: 3),
                                   .use(item: "", target: "p1", photo: ["t"]), .combine(items: [], ordered: true, photos: [["p1"], PhotoFilter(camera: .front)])]
        for x in triggers { #expect(try JSONDecoder().decode(Trigger.self, from: JSONEncoder().encode(x)) == x) }
        let conds: [Condition] = [.hasPhoto(targets: ["t"], filter: PhotoFilter(face: true)), .looking(target: "t"), .outOfView(target: "p1"),
                                  .facing(target: "t", angle: 20), .watchingScreen(value: false)]
        for x in conds { #expect(try JSONDecoder().decode(Condition.self, from: JSONEncoder().encode(x)) == x) }
        let acts: [Action] = [.setVisibility(thing: "t", visibility: .hidden), .moveThing(thing: "t", to: .path, places: ["p1", "p2"], distance: 1, speed: 0.2, loop: true),
                              .faceThing(thing: "t", facing: .player, place: nil), .setMotion(thing: "t", motion: .blink), .speak(thing: "t", text: "やあ"),
                              .holdThing(thing: "t", item: nil, text: "札"), .capture(thing: nil), .capture(thing: "t"), .release(place: "p1"),
                              .givePhoto(preset: "pp")]
        for x in acts { #expect(try JSONDecoder().decode(Action.self, from: JSONEncoder().encode(x)) == x) }
    }
}

@Suite("検証（M8）")
struct ThingValidatorTests {
    func errors(_ c: Course) -> [String] { Validator.validate(c).errors.map(\.message) }

    @Test("内カメだけの物があるのに内カメが使えない・写り方のせいで撮れない物はエラー")
    func frontAndUnphotographable() {
        let g = Gimmick(id: "g", title: "撮る", trigger: .photo(targets: ["t"]), actions: [.solve(question: "q1")])
        let ok = thingCourse(things: [thing("t", at: "p1", .frontOnly)], gimmicks: [g])
        #expect(!errors(ok).contains { $0.contains("内カメ") || $0.contains("写りません") })
        var noFront = ok
        noFront.camera = CameraSettings(front: false)
        #expect(errors(noFront).contains { $0.contains("内カメが使えません") })
        let screen = thingCourse(things: [thing("t", at: "p1", .screenOnly)], gimmicks: [g])
        #expect(errors(screen).contains { $0.contains("写りません") })
        let wrong = thingCourse(things: [thing("t", at: "p1", .backOnly)],
                                gimmicks: [Gimmick(id: "g", title: "撮る", trigger: .photo(targets: ["t"], filter: PhotoFilter(camera: .front)), actions: [.solve(question: "q1")])])
        #expect(errors(wrong).contains { $0.contains("写りません") })
    }

    @Test("閉じ込めたのに放す所がない・フィルムが足りない・カメラも写真も手に入らない")
    func captureFilmCamera() {
        let cap = Gimmick(id: "cap", title: "閉じ込める", trigger: .photo(targets: ["t"]), actions: [.capture(thing: "t")])
        let c = thingCourse(things: [thing("t", at: "p1")], gimmicks: [cap])
        #expect(errors(c).contains { $0.contains("放す") })
        let rel = Gimmick(id: "rel", title: "放す", trigger: .use(item: "", target: "p3", photo: ["t"]), actions: [.release(place: nil)])
        var both = thingCourse(things: [thing("t", at: "p1")], gimmicks: [cap, rel])
        #expect(!errors(both).contains { $0.contains("放す") })
        #expect(Validator.validate(both).warnings.contains { $0.message.contains("消すと、放せなくなります") })
        both.camera = CameraSettings(film: 1)
        #expect(errors(both).contains { $0.contains("フィルム") })
        var noCam = both
        noCam.camera = nil
        noCam.gimmicks.removeAll { $0.id == "g_cam" }
        #expect(errors(noCam).contains { $0.contains("カメラ") })
    }

    @Test("物の値の範囲と参照（素材・大きさ・速さ・フィルム・写る距離・知らない物）")
    func ranges() {
        var t = thing("t", at: "p1", route: ThingRoute(places: ["p1", "zz"], speed: 5))
        t.look = ThingLook(asset: "dragon")
        t.size = 3
        var c = thingCourse(things: [t, Thing(id: "e", label: "空", look: ThingLook(), place: "p1")],
                            gimmicks: [Gimmick(id: "g", title: "g", trigger: .tap(target: "p1"), actions: [.speak(thing: "nobody", text: "x")])],
                            camera: CameraSettings(film: 0, photoDistance: 20))
        c.camera = CameraSettings(film: 0, photoDistance: 20)
        let e = errors(c)
        for word in ["素材「dragon」", "大きさ", "動く速さ", "「zz」", "見た目", "フィルムの枚数", "写る距離", "物「nobody」"] {
            #expect(e.contains { $0.contains(word) }, "\(word) のエラーがない：\(e)")
        }
    }

    @Test("見本の物・視線の部品は詰みのチェックで通れる（内カメの撮影・閉じ込め・見ていない）")
    func reachability() {
        let shy = Gimmick(id: "s", title: "内カメ", trigger: .photo(targets: ["t"], filter: PhotoFilter(camera: .front)), actions: [.give(item: "a")])
        let watch = Gimmick(id: "w", title: "見ない", trigger: .unwatched(target: "t", seconds: 3), conditions: [.has(item: "a"), .outOfView(target: "t")],
                            actions: [.solve(question: "q1")])
        var c = thingCourse(things: [thing("t", at: "p2", .frontOnly)], gimmicks: [shy, watch])
        c.turns[0].onSolved = [.nextTurn]
        c.finale.place = "p1"
        let r = Validator.validate(c)
        #expect(!r.issues.contains { $0.message.contains("クリアに届きません") }, "\(r.issues.map(\.message))")
    }
}
