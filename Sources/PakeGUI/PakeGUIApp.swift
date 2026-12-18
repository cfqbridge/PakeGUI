import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

@main
struct PakeGUIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 960, height: 680)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 PakeGUI") {
                    Self.showAboutPanel()
                }
            }
        }
    }

    @MainActor
    private static func showAboutPanel() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 4

        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph
        ]

        let credits = NSMutableAttributedString(
            string: "基于 tw93/Pake CLI 的非官方原生 macOS 图形化打包工作台\n\nGitHub 仓库：",
            attributes: baseAttrs
        )
        credits.append(NSAttributedString(
            string: "github.com/cfqbridge/PakeGUI",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .link: URL(string: "https://github.com/cfqbridge/PakeGUI")!,
                .paragraphStyle: paragraph
            ]
        ))
        credits.append(NSAttributedString(
            string: "\n官方正式 GUI：",
            attributes: baseAttrs
        ))
        credits.append(NSAttributedString(
            string: "pake.run",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .link: URL(string: "https://pake.run/")!,
                .paragraphStyle: paragraph
            ]
        ))

        NSApplication.shared.orderFrontStandardAboutPanel(options: [
            .applicationVersion: PakeTaskSuite.currentAppVersion,
            .credits: credits
        ])
    }
}
