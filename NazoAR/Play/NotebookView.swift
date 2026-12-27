import NazoCore
import PencilKit
import SwiftUI

/// 暗号ノート：紙のように指で書いて考える。書いたものはコースごとに残り、「最初から」で消える。
/// 謎カードから開くと、問題の紙も上に出て、同じペンで問題にもノートにも書ける。
struct NotebookView: View {
    var vm: PlayViewModel
    @State private var canvas = PKCanvasView()
    @State private var problemCanvas = PKCanvasView()
    @State private var tool: PenTool = .black
    @State private var shown: Shown = .both
    /// 問題の紙の、倍率 1 のときの高さ
    @State private var paperHeight: CGFloat = 0

    enum Shown: String, CaseIterable, Identifiable {
        case problem = "問題"
        case both = "りょうほう"
        case note = "ノート"
        var id: String { rawValue }
    }

    var body: some View {
        let id = vm.noteQuestion.flatMap { vm.state.isSolved($0) ? nil : $0 }
        let question = id.flatMap { vm.displayQuestion($0) }
        let shown = question == nil ? .note : shown
        VStack(spacing: 10) {
            if let id, let question {
                HStack(spacing: 10) {
                    Picker("書くところ", selection: $shown) {
                        ForEach(Shown.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button("答える") { vm.open(.question(id)) }
                        .buttonStyle(.borderedProminent)
                        .tint(PlayStyle.blue)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(question.title)
            }
            GeometryReader { geo in
                VStack(spacing: 10) {
                    if let id, let question, shown != .note {
                        problem(id, question, in: CGSize(width: geo.size.width, height: shown == .both ? geo.size.height * 0.6 : geo.size.height))
                    }
                    if shown != .problem {
                        CanvasView(canvas: canvas, data: vm.noteData, tool: tool.pkTool) { vm.saveNote($0) }
                            .background { NotePaper() }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(.systemGray3)))
                            .accessibilityLabel("ノート。指で書けます")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            PenBar(tool: $tool, papers: (shown == .note ? [] : [("問題に書いたものを消す", problemCanvas)])
                   + (shown == .problem ? [] : [("ノートをぜんぶ消す", canvas)]))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .onChange(of: shown) { old, _ in
            // しまった紙のほうを「ひとつ戻す」で変えてしまわないようにする
            (old == .problem ? problemCanvas : canvas).undoManager?.removeAllActions()
        }
    }

    /// 問題の紙。全部が見えるように縮めて出す（書いている間に画面が動かないように、スクロールはさせない）
    @ViewBuilder
    private func problem(_ id: String, _ q: Question, in size: CGSize) -> some View {
        let uv = vm.course.reveal(of: id)?.style == .blacklight
        let scale = max(0.1, min(size.width / ProblemPaper.width, size.height / max(paperHeight, 1)))
        ZStack {
            if paperHeight > 0 {
                ProblemPaper(prompt: q.prompt, scale: scale, uv: uv)
                    .overlay {
                        CanvasView(canvas: problemCanvas, data: vm.cardNote(id), tool: tool.pkTool, scale: scale) { vm.saveCardNote($0, for: id) }
                            .accessibilityLabel("問題の紙。指で書けます")
                    }
                    .background(MapPaper.base, in: RoundedRectangle(cornerRadius: 8))
                    .id(id)
            }
        }
        .frame(width: size.width, height: paperHeight > 0 ? paperHeight * scale : 0)
        .background {
            // 高さをはかるだけの、見えない紙
            ProblemPaper(prompt: q.prompt, scale: 1, uv: uv)
                .fixedSize()
                .background { GeometryReader { g in Color.clear.onChange(of: g.size.height, initial: true) { _, h in paperHeight = h } } }
                .hidden()
                .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .light)
    }
}

/// 問題の紙（文・絵・暗号の紙）。いつも同じ大きさで組んでから、紙ごと縮める。
/// 折り返しの場所も変わらないので、謎カードとノートで大きさがちがっても、書きこみが同じ所に重なる。
struct ProblemPaper: View {
    /// 倍率 1 のときの幅。いちばん大きい iPhone のカードより広くして、いつも縮めて使う（広げると文字がぼやける）
    static let width: CGFloat = 400
    /// 幅 350 のときを基準にした、文字とすき間の大きさ
    private static let unit = width / 350
    var prompt: Prompt
    var scale: CGFloat
    var marks: Binding<[Int: Int]>?
    /// 紙のいちばん下に出す、小さな文
    var note: String?
    /// ブラックライトで浮かんだ謎：見えないインクが紫に光っているように見せる
    var uv = false

    var body: some View {
        ShrunkPaper(scale: scale) {
            paper.scaleEffect(scale, anchor: .topLeading)
        }
    }

    private var paper: some View {
        let u = Self.unit
        return VStack(spacing: 14 * u) {
            if let e = prompt.emoji { Text(e).font(.system(size: 36 * u)) }
            if let img = prompt.image, let ui = UIImage(named: img) {
                Image(uiImage: ui).resizable().scaledToFit().frame(maxHeight: 160 * u)
            }
            if uv {
                Label("ブラックライトで浮かんだ文字", systemImage: "flashlight.on.fill")
                    .font(.system(size: 12 * u, weight: .bold))
                    .foregroundStyle(UVInk.ink.opacity(0.8))
            }
            Text(prompt.text)
                .font(.custom("HiraMaruProN-W4", size: 20 * u, relativeTo: .title3).bold())
                .lineSpacing(8 * u)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(UVInk(on: uv))
            if let p = prompt.puzzle { PuzzleView(puzzle: p, marks: marks, side: 52 * u) }
            if let note { Text(note).font(.callout) }
        }
        .padding(.horizontal, 22 * u)
        .padding(.vertical, 28 * u)
        .frame(width: Self.width)
        .foregroundStyle(MapPaper.ink)
        .background { MapFrame() }
        .overlay {
            // 紙を暗くして、紫の光を当てているように見せる
            if uv {
                RoundedRectangle(cornerRadius: 12)
                    .fill(RadialGradient(colors: [Color(red: 0.35, green: 0.1, blue: 0.6).opacity(0.25), Color(red: 0.08, green: 0.02, blue: 0.2).opacity(0.55)],
                                         center: .center, startRadius: 20, endRadius: 260))
                    .blendMode(.multiply)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// 中身を元の大きさで組み、縮めたあとの大きさだけ場所をとる
private struct ShrunkPaper: Layout {
    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = subviews[0].sizeThatFits(ProposedViewSize(width: ProblemPaper.width, height: nil))
        return CGSize(width: s.width * scale, height: s.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: ProblemPaper.width, height: nil))
    }
}

/// 書く道具。問題にもノートにも同じものを使う
enum PenTool: String, CaseIterable, Identifiable {
    case black, red, blue, eraser
    var id: String { rawValue }

    var label: String {
        switch self {
        case .black: "黒いペン"
        case .red: "赤いペン"
        case .blue: "青いペン"
        case .eraser: "消しゴム"
        }
    }

    var color: UIColor {
        switch self {
        case .black, .eraser: UIColor(hex: 0x222222)
        case .red: UIColor(hex: 0xD64545)
        case .blue: UIColor(hex: 0x1D4FB8)
        }
    }

    var pkTool: PKTool {
        self == .eraser ? PKEraserTool(.bitmap, width: 28) : PKInkingTool(.pen, color: color, width: 4)
    }
}

/// ペン・消しゴム・ひとつ戻す・ぜんぶ消す
struct PenBar: View {
    @Binding var tool: PenTool
    /// 今出ている紙と、消すときのことば
    var papers: [(clear: String, canvas: PKCanvasView)]
    @State private var confirmClear = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PenTool.allCases) { t in
                Button { tool = t } label: {
                    Image(systemName: t == .eraser ? "eraser.fill" : "pencil.tip")
                        .font(.title3)
                        .foregroundStyle(t == .eraser ? Color.primary : t == .black ? Color.primary : Color(uiColor: t.color))
                        .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                        .background(tool == t ? PlayStyle.gold.opacity(0.35) : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.label)
                .accessibilityAddTraits(tool == t ? .isSelected : [])
            }
            Button { papers.first?.canvas.undoManager?.undo() } label: {
                Image(systemName: "arrow.uturn.backward").font(.title3)
                    .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ひとつ戻す")
            Button { confirmClear = true } label: {
                Image(systemName: "trash").font(.title3).foregroundStyle(PlayStyle.redText)
                    .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ぜんぶ消す")
        }
        .confirmationDialog("書いたものを消す？", isPresented: $confirmClear, titleVisibility: .visible) {
            ForEach(papers, id: \.clear) { p in
                Button(p.clear, role: .destructive) { p.canvas.drawing = PKDrawing() }
            }
            Button("やめる", role: .cancel) {}
        }
    }
}

/// 方眼紙（暗い画面でも紙は白いまま）
private struct NotePaper: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xFFFDF5)))
            var grid = Path()
            for x in stride(from: 28, to: size.width, by: 28) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
            for y in stride(from: 28, to: size.height, by: 28) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
            ctx.stroke(grid, with: .color(Color(hex: 0xBFD6E6).opacity(0.7)), lineWidth: 0.7)
        }
    }
}

/// 指で書く、すきとおった紙
struct CanvasView: UIViewRepresentable {
    var canvas: PKCanvasView
    /// 最初に出す、前に書いたもの
    var data: Data?
    var tool: PKTool
    /// 紙の倍率。データは倍率 1 の大きさで渡し、受け取る
    var scale: CGFloat = 1
    var onChange: (Data) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(scale, onChange) }

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput  // 指で書けるように
        canvas.overrideUserInterfaceStyle = .light  // 暗い画面でインクの色が反対にならないように
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.tool = tool
        if let data, let drawing = try? PKDrawing(data: data) { canvas.drawing = drawing.transformed(using: CGAffineTransform(scaleX: scale, y: scale)) }
        canvas.delegate = context.coordinator
        return canvas
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        view.tool = tool
        let c = context.coordinator
        guard c.scale != scale else { return }
        // 紙の大きさが変わったら、書いたものも同じ割合で変える
        let k = scale / c.scale
        c.scale = scale
        view.drawing = view.drawing.transformed(using: CGAffineTransform(scaleX: k, y: k))
        view.undoManager?.removeAllActions()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var scale: CGFloat
        let onChange: (Data) -> Void
        init(_ scale: CGFloat, _ onChange: @escaping (Data) -> Void) {
            self.scale = scale
            self.onChange = onChange
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            onChange(canvasView.drawing.transformed(using: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale)).dataRepresentation())
        }
    }
}
