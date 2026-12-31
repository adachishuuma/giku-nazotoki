import NazoCore
import SwiftUI

/// 作る画面 E：検証結果。エラー・注意の一覧。タップで該当カードへ。
struct ValidationView: View {
    var model: EditorModel
    /// 呼ぶ側ですでに検証していれば渡す（重いので何度もしない）
    var report: ValidationReport? = nil

    var body: some View {
        let r = report ?? Validator.validate(model.course)
        List {
            Section {
                Label(r.isPlayable ? "遊べます（クリアまで届きます）" : "このままでは遊べません",
                      systemImage: r.isPlayable ? "checkmark.seal.fill" : "xmark.octagon.fill")
                    .foregroundStyle(r.isPlayable ? PlayStyle.greenText : PlayStyle.redText)
            }
            if !r.errors.isEmpty {
                Section("直す所（このままでは遊べない）") {
                    ForEach(r.errors) { row($0) }
                }
            }
            if !r.warnings.isEmpty {
                Section("気をつける所（このままでも遊べる）") {
                    ForEach(r.warnings) { row($0) }
                }
            }
        }
        .navigationTitle("チェック")
    }

    @ViewBuilder
    private func row(_ issue: ValidationIssue) -> some View {
        let icon = issue.severity == .error ? "xmark.circle.fill" : "exclamationmark.triangle.fill"
        let color = issue.severity == .error ? PlayStyle.redText : PlayStyle.goldText
        if let route = model.title(of: issue.location) {
            NavigationLink(value: route) {
                Label(issue.message, systemImage: icon).foregroundStyle(color)
            }
        } else {
            Label(issue.message, systemImage: icon).foregroundStyle(color)
        }
    }
}
