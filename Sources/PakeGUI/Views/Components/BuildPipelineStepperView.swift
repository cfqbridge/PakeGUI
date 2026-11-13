import SwiftUI

/// 构建流水线阶段进度条，在打包执行期间直观展示当前所处阶段，无需展开终端即可感知进度。
struct BuildPipelineStepperView: View {
    let currentStage: BuildStage
    let stageDetail: String
    let needsPostProcessing: Bool

    private var visibleStages: [BuildStage] {
        if needsPostProcessing {
            return BuildStage.allCases
        }
        return [.preparing, .compiling, .completed]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Array(visibleStages.enumerated()), id: \.element.rawValue) { idx, stage in
                    stepNode(for: stage)

                    if idx < visibleStages.count - 1 {
                        let isLineActive = currentStage.rawValue > stage.rawValue
                        Rectangle()
                            .fill(isLineActive ? Color.accentColor : Color.secondary.opacity(0.22))
                            .frame(height: 2)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 6)
                    }
                }
            }

            if !stageDetail.isEmpty {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(stageDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.accentColor.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.accentColor.opacity(0.2), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func stepNode(for stage: BuildStage) -> some View {
        let isCompleted = currentStage.rawValue > stage.rawValue
        let isActive = currentStage == stage

        HStack(spacing: 5) {
            ZStack {
                if isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.green)
                } else if isActive {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 13, height: 13)
                        .overlay(
                            Circle()
                                .fill(Color.white)
                                .frame(width: 5, height: 5)
                        )
                } else {
                    Circle()
                        .stroke(Color.secondary.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 13, height: 13)
                }
            }

            Text(stage.title)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? Color.primary : (isCompleted ? Color.secondary : Color.secondary.opacity(0.6)))
                .fixedSize()
        }
    }
}
