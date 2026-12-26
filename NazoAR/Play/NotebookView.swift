import NazoCore
import PencilKit
import SwiftUI

/// 暗号ノート：紙のように指で書いて考える。書いたものはコースごとに残り、「最初から」で消える。
struct NotebookView: View {
    var vm: PlayViewModel
    @State private var canvas = PKCanvasView()
    @State private var tool: Tool = .black
    @State private var confirmClear = false

    enum Tool: String, CaseIterable, Identifiable {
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

    var body: some View {
        VStack(spacing: 10) {
            if let id = vm.noteQuestion, !vm.state.isSolved(id), let q = vm.displayQuestion(id) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(q.title).font(.caption.bold()).foregroundStyle(.secondary)
                        if let e = q.prompt.emoji { Text(e) }
                        Text(q.prompt.text).font(.subheadline).lineLimit(4).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 8)
                    Button("答える") { vm.open(.question(id)) }
                        .buttonStyle(.borderedProminent)
                        .tint(PlayStyle.blue)
                        .controlSize(.large)
                }
                .padding(10)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                if let p = q.prompt.puzzle {
                    // 紙を見ながら書けるように、小さくしてノートの上に出す（大きい紙は中で動かせる）
                    ScrollView {
                        PuzzleView(puzzle: p, side: 26).padding(10).frame(maxWidth: .infinity)
                    }
                    .frame(maxHeight: 210)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(MapPaper.base, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            CanvasView(canvas: canvas, data: vm.noteData, tool: tool.pkTool) { vm.saveNote($0) }
                .background { NotePaper() }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(.systemGray3)))
                .accessibilityLabel("ノート。指で書けます")
            HStack(spacing: 2) {
                ForEach(Tool.allCases) { t in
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
                Button { canvas.undoManager?.undo() } label: {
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
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .confirmationDialog("ノートをぜんぶ消す？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("ぜんぶ消す", role: .destructive) { canvas.drawing = PKDrawing() }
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

private struct CanvasView: UIViewRepresentable {
    var canvas: PKCanvasView
    /// 最初に出す、前に書いたもの
    var data: Data?
    var tool: PKTool
    var onChange: (Data) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange) }

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput  // 指で書けるように
        canvas.overrideUserInterfaceStyle = .light  // 暗い画面でインクの色が反対にならないように
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.tool = tool
        if let data, let drawing = try? PKDrawing(data: data) { canvas.drawing = drawing }
        canvas.delegate = context.coordinator
        return canvas
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {
        view.tool = tool
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let onChange: (Data) -> Void
        init(_ onChange: @escaping (Data) -> Void) { self.onChange = onChange }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            onChange(canvasView.drawing.dataRepresentation())
        }
    }
}
