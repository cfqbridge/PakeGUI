import XCTest
@testable import PakeGUI

final class PakeGUICoreTests: XCTestCase {

    // MARK: - PakeConfig 参数生成与校验

    func testBuildArgumentsDefaultsAndFlags() {
        var config = PakeConfig(
            url: "https://example.com",
            name: "Example",
            appVersion: "",
            width: 1280,
            height: 800,
            hideTitleBar: true,
            darkMode: true,
            outputApp: true,
            outputDmg: false,
            outputZip: false,
            showSystemTray: true,
            newWindow: true,
            exitOnClose: true,
            noRestoreLastUrl: true,
            enableFind: true,
            alwaysOnTop: true,
            multiInstance: true,
            multiWindow: true,
            forceInternalNavigation: true,
            navigationButtons: true,
            zoom: 125
        )
        config.userAgent = UserAgentPreset.chromeString

        let args = config.buildArguments(defaultVersion: "3.22.0")

        XCTAssertEqual(args.first, "https://example.com")
        XCTAssertTrue(args.contains("--name"))
        XCTAssertTrue(args.contains("Example"))
        XCTAssertTrue(args.contains("--app-version"))
        XCTAssertTrue(args.contains("3.22.0"))
        XCTAssertTrue(args.contains("--hide-title-bar"))
        XCTAssertTrue(args.contains("--dark-mode"))
        XCTAssertTrue(args.contains("--show-system-tray"))
        XCTAssertTrue(args.contains("--new-window"))
        XCTAssertTrue(args.contains("--hide-on-close"))
        XCTAssertTrue(args.contains("false"))
        XCTAssertTrue(args.contains("--no-restore-last-url"))
        XCTAssertTrue(args.contains("--enable-find"))
        XCTAssertTrue(args.contains("--always-on-top"))
        XCTAssertTrue(args.contains("--multi-instance"))
        XCTAssertTrue(args.contains("--multi-window"))
        XCTAssertTrue(args.contains("--force-internal-navigation"))
        XCTAssertTrue(args.contains("--navigation-buttons"))
        XCTAssertTrue(args.contains("--zoom"))
        XCTAssertTrue(args.contains("125"))
        XCTAssertTrue(args.contains("--targets"))
        XCTAssertTrue(args.contains("app"))
        XCTAssertEqual(args.last, "--json")
    }

    func testPakeCliTargetAndStagingRules() {
        // 仅原生默认 DMG -> 直出 dmg，不使用暂存目录
        let nativeDmg = PakeConfig(outputApp: false, outputDmg: true, outputZip: false, dmgStyle: .pakeDefault)
        XCTAssertEqual(nativeDmg.pakeCliTarget, .dmg)
        XCTAssertFalse(nativeDmg.usesStagingWorkingDirectory)
        XCTAssertFalse(nativeDmg.needsPostProcessing)

        // 定制 DMG -> 先出 app 再封定制 dmg，使用暂存目录
        let customDmg = PakeConfig(outputApp: false, outputDmg: true, outputZip: false, dmgStyle: .darkMinimal)
        XCTAssertTrue(customDmg.needsCustomDmg)
        XCTAssertEqual(customDmg.pakeCliTarget, .app)
        XCTAssertTrue(customDmg.usesStagingWorkingDirectory)
        XCTAssertTrue(customDmg.needsPostProcessing)

        // 仅 APP -> 出 app，使用暂存目录
        let onlyApp = PakeConfig(outputApp: true, outputDmg: false, outputZip: false)
        XCTAssertEqual(onlyApp.pakeCliTarget, .app)
        XCTAssertTrue(onlyApp.usesStagingWorkingDirectory)
        XCTAssertTrue(onlyApp.needsPostProcessing)

        // 空白卷标回退测试
        let blankVol = PakeConfig(outputApp: false, outputDmg: true, dmgVolumeName: "   ")
        XCTAssertEqual(blankVol.effectiveDmgVolumeName(fallback: "MyApp"), "MyApp")
        XCTAssertFalse(blankVol.needsCustomDmg)
    }

    func testLegacyJsonMigration() throws {
        // 场景 1：旧版 DMG + autoInstall + generateZipArchive -> APP + DMG + ZIP
        let legacyJson1 = """
        {
            "url": "https://github.com",
            "name": "GitHub",
            "targetFormat": "dmg",
            "autoInstall": true,
            "installDirectory": "/Applications/Pake",
            "generateZipArchive": true
        }
        """
        let cfg1 = try JSONDecoder().decode(PakeConfig.self, from: Data(legacyJson1.utf8))
        XCTAssertTrue(cfg1.outputApp)
        XCTAssertTrue(cfg1.outputDmg)
        XCTAssertTrue(cfg1.outputZip)
        XCTAssertEqual(cfg1.installDirectory, "/Applications/Pake")

        // 场景 2：旧版仅选 .app 且未开自动安装 -> 沿用旧 outputDir 作为 installDirectory
        let legacyJson2 = """
        {
            "url": "https://apple.com",
            "name": "Apple",
            "targetFormat": "app",
            "autoInstall": false,
            "outputDir": "file:///tmp/CustomOut/"
        }
        """
        let cfg2 = try JSONDecoder().decode(PakeConfig.self, from: Data(legacyJson2.utf8))
        XCTAssertTrue(cfg2.outputApp)
        XCTAssertFalse(cfg2.outputDmg)
        XCTAssertFalse(cfg2.outputZip)
        XCTAssertEqual(cfg2.installDirectory, "/tmp/CustomOut")

        // 场景 3：新版 JSON 三项全 false -> 兜底保留 outputApp = true
        let emptyOutputsJson = """
        {
            "url": "https://example.com",
            "outputApp": false,
            "outputDmg": false,
            "outputZip": false
        }
        """
        let cfg3 = try JSONDecoder().decode(PakeConfig.self, from: Data(emptyOutputsJson.utf8))
        XCTAssertTrue(cfg3.outputApp)
    }

    // MARK: - PakeEnvironment 版本对比与安装来源识别

    func testSemanticVersionComparison() {
        XCTAssertTrue(PakeEnvironment.isVersion("3.20.0", olderThan: "3.21.0"))
        XCTAssertTrue(PakeEnvironment.isVersion("v22.11.9", olderThan: "22.12.0"))
        XCTAssertFalse(PakeEnvironment.isVersion("v22.12.0", olderThan: "22.12.0"))
        XCTAssertFalse(PakeEnvironment.isVersion("v26.13.1", olderThan: "22.12.0"))
        XCTAssertFalse(PakeEnvironment.isVersion("3.22.0-beta.1", olderThan: "3.22.0"))
    }

    func testInstallSourceClassification() {
        // Homebrew 安装的 Node 下执行 npm i -g pake-cli，必须识别为 .npm 而非 .homebrew
        XCTAssertEqual(
            PakeEnvironment.classifyInstallSource(resolvedPath: "/opt/homebrew/lib/node_modules/pake-cli/dist/cli.js"),
            .npm
        )
        XCTAssertEqual(
            PakeEnvironment.classifyInstallSource(resolvedPath: "/Users/test/.nvm/versions/node/v22.12.0/lib/node_modules/pake-cli/dist/cli.js"),
            .npm
        )
        XCTAssertEqual(
            PakeEnvironment.classifyInstallSource(resolvedPath: "/opt/homebrew/Cellar/pake/3.22.0/bin/pake"),
            .homebrew
        )
        XCTAssertEqual(
            PakeEnvironment.classifyInstallSource(resolvedPath: "/usr/local/bin/pake-custom"),
            .manual
        )
    }

    // MARK: - PakeBatchExecutor 导入解析与防脏数据

    @MainActor
    func testImportInvalidJsonDoesNotFallbackToGarbageUrls() {
        let executor = PakeBatchExecutor(persistence: nil)
        XCTAssertEqual(executor.tasks.count, 1)

        // 传入损坏的 JSON，不应生成 https://{ 之类的垃圾任务
        executor.importTasks(fromText: "{\n  \"url\": \"https://example.com\",\n  BROKEN_JSON\n}")
        XCTAssertEqual(executor.tasks.count, 1)
        XCTAssertEqual(executor.tasks[0].config.url, "")
    }

    @MainActor
    func testImportUrlListFiltersInvalidLines() {
        let executor = PakeBatchExecutor(persistence: nil)
        let input = """
        github.com
        https://news.ycombinator.com
        not a valid url line
        localhost:3000
        """
        executor.importTasks(fromText: input)

        XCTAssertEqual(executor.tasks.count, 3)
        XCTAssertEqual(executor.tasks[0].config.url, "https://github.com")
        XCTAssertEqual(executor.tasks[0].config.name, "Github")
        XCTAssertEqual(executor.tasks[1].config.url, "https://news.ycombinator.com")
        XCTAssertEqual(executor.tasks[2].config.url, "https://localhost:3000")
    }

    // MARK: - PakeTaskPersistence 持久化与状态重置

    func testTaskPersistenceRoundTripAndStatusReset() {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("PakeGUITests_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("tasks.json")
        let store = PakeTaskPersistence(fileURL: fileURL)

        var cfg = PakeConfig(url: "https://example.com", name: "Example", outputApp: true, outputDmg: true)
        cfg.navigationButtons = true

        let runningTask = BatchTask(config: cfg, status: .running(startedAt: Date()))
        let queuedTask = BatchTask(config: PakeConfig(url: "https://swift.org", name: "Swift"), status: .queued)
        let doneTask = BatchTask(
            config: PakeConfig(url: "https://github.com", name: "GitHub"),
            status: .success(outputs: [], duration: 12.5),
            warnings: ["测试告警"]
        )

        XCTAssertTrue(store.saveTasks([runningTask, queuedTask, doneTask]))

        let loaded = store.loadTasks()
        XCTAssertEqual(loaded?.count, 3)
        XCTAssertEqual(loaded?[0].status, .idle)
        XCTAssertEqual(loaded?[0].config.navigationButtons, true)
        XCTAssertEqual(loaded?[0].config.outputDmg, true)
        XCTAssertEqual(loaded?[1].status, .idle)
        if case .success = loaded?[2].status {
            // 保持完成状态
        } else {
            XCTFail("Expected completed task to retain .success status")
        }
        XCTAssertEqual(loaded?[2].warnings, ["测试告警"])
    }
}
