import SwiftUI
import Combine

private final class InfoPopoverState: ObservableObject {
    @Published var isPresented = false
}

/// 轻量级信息提示气泡按钮，用于将长段说明收纳为按需查看的 Popover，降低界面认知负担。
struct InfoPopoverButton: View {
    let title: String
    let message: String
    var iconName: String = "info.circle"
    var tintColor: Color = .secondary

    @StateObject private var state = InfoPopoverState()

    var body: some View {
        Button {
            state.isPresented.toggle()
        } label: {
            Image(systemName: iconName)
                .font(.system(size: 13))
                .foregroundStyle(tintColor)
        }
        .buttonStyle(.plain)
        .help(title)
        .popover(isPresented: $state.isPresented, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.bold())
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(width: 280, alignment: .leading)
        }
    }
}
