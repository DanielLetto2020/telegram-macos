import XCTest
@testable import InputDataUI
import LoomCore
import LoomUI
import LoomTelegram
import LoomCompiler
import TelegramTheme
import ColorPalette

final class LoomSkinBoxContentHeightTests: XCTestCase {
    private let environment = LoomUIEnvironment { LoomUIContext(theme: .light, localize: { $0 }) }
    override class func setUp() { UITestBootstrap.install() }

    private func desktopPresentations() throws -> [String: Value] {
        let file = LoomTestFixtures.packages.deletingLastPathComponent().appendingPathComponent("skins/tdesktop/style.json")
        let data = try Data(contentsOf: file)
        guard case let .record(style)? = LoomJSON.decodeUTF8(data, maxBytes: data.count, maxNodes: data.count),
              case let .record(presentations)? = style["presentations"] else { throw CocoaError(.coderReadCorrupt) }
        return presentations.dictionary
    }

    private func desktopTokens() throws -> [String: Int] {
        let file = LoomTestFixtures.packages.deletingLastPathComponent().appendingPathComponent("skins/tdesktop/style.json")
        let data = try Data(contentsOf: file)
        guard case let .record(style)? = LoomJSON.decodeUTF8(data, maxBytes: data.count, maxNodes: data.count),
              case let .record(tokens)? = style["tokens"] else { throw CocoaError(.coderReadCorrupt) }
        var result: [String: Int] = [:]
        for (key, value) in tokens.dictionary {
            if let int = value.asInt { result[key] = int }
        }
        return result
    }

    private func setupDesktopChrome() throws -> (Document, LoomCompiler.PreparedPrelude) {
        let original = theme
        let saved = (LoomSkinHost.presentations, LoomSkinHost.motionDuration, LoomSkinHost.modalCornerRadius, LoomSkinHost.tokens, LoomModals.skinned, LoomCompilation.compile, LoomSkinHost.split, LoomSkinHost.official)
        addTeardownBlock {
            (LoomSkinHost.presentations, LoomSkinHost.motionDuration, LoomSkinHost.modalCornerRadius, LoomSkinHost.tokens, LoomModals.skinned, LoomCompilation.compile, LoomSkinHost.split, LoomSkinHost.official) = saved
            telegramUpdateTheme(original, animated: false)
        }
        let tokens = try desktopTokens()
        LoomCompilation.compile = { (try LoomCompiler.compile($0, prelude: $1, libraries: $2, trust: $3), [:]) }
        LoomSkinHost.official = true
        LoomSkinHost.tokens = tokens
        LoomSkinHost.motionDuration = 200
        LoomSkinHost.modalCornerRadius = tokens["modalCornerRadius"]
        LoomSkinHost.presentations = try desktopPresentations()
        LoomSkinHost.split = LoomRecord(["navigationTabHeight": .int(0)])
        let components = LoomTestFixtures.packages.deletingLastPathComponent().appendingPathComponent("skins/tdesktop/components")
        let header = try String(contentsOf: components.appendingPathComponent("ModalChromeHeader.loom"), encoding: .utf8)
        let box = try String(contentsOf: components.appendingPathComponent("ModalChromeBox.loom"), encoding: .utf8)
        let basePrelude = try LoomCompiler.PreparedPrelude(LoomPrelude.styled(tokens: tokens))
        let chromePrelude = try basePrelude.appending(header).appending(box)
        let document = try String(contentsOf: LoomTestFixtures.packages.appendingPathComponent("InputDataUI/Sources/InputDataUI/Loom/modal.chrome.loom"), encoding: .utf8)
        let chrome = try LoomCompiler.compile(document, prelude: chromePrelude, libraries: LoomTelegramLibraries.registry())
        LoomModals.skinned = { _, _ in chrome }
        return (chrome, basePrelude)
    }

    private func compiledPage(_ id: String, _ source: String, prelude: LoomCompiler.PreparedPrelude) throws -> LoomScreenController {
        let page = try LoomScreenController(.screen(id: id, bundled: source), environment: environment)
        page.replaceDocument(try LoomCompiler.compile(source, prelude: prelude, libraries: LoomTelegramLibraries.registry()))
        page.readyOnce()
        return page
    }

    func testProxyListModalDoesNotRecurseOnContentHeight() throws {
        let strings: [String: String] = [
            "ProxySettings.Description": "Proxy servers may be helpful in accessing Telegram if there is no connection in a specific region.",
            "ProxySettings.Item.ConnectionFailed": "Can't connect to %@. The server may be off, or the address is wrong.",
            "ProxySettings.DisableProxy": "Disable proxy",
            "ProxySettings.SystemProxy": "Use system proxy settings",
            "ProxySettings.CustomProxy": "Use custom proxy",
            "ProxySettings.UseForCalls": "Use for Calls",
            "ProxySettings.Title": "Proxy Settings"
        ]
        let localizedEnv = LoomUIEnvironment {
            LoomUIContext(theme: .light, localize: { strings[$0] ?? $0 })
        }
        let (_, prelude) = try setupDesktopChrome()
        let proxySource = try String(contentsOf: LoomTestFixtures.packages.appendingPathComponent("SettingsUI/Sources/SettingsUI/Loom/proxy.list.loom"), encoding: .utf8)
        let socks: Value = .record([
            "id": .string("p1"), "kind": .string("socks"), "host": .string("127.0.0.1"), "port": .string("9"),
            "address": .string(""), "selected": .bool(true), "active": .bool(true), "network": .string("connecting"),
            "availability": .string("unavailable"), "seconds": .double(0), "failure": .string("ProxySettings.Item.ConnectionFailed")
        ])
        let window = UITestBootstrap.window(1100, 740)
        defer { LoomModals.closeAll(in: window); window.close() }
        let page = try LoomScreenController(.screen(id: "proxy.list", bundled: proxySource), environment: localizedEnv)
        page.replaceDocument(try LoomCompiler.compile(proxySource, prelude: prelude, libraries: LoomTelegramLibraries.registry()))
        page.readyOnce()
        XCTAssertTrue(LoomSkinHost.routePush(page, in: window))
        let hook = try XCTUnwrap(page.onContentHeight)
        var calls = 0
        var depth = 0
        var maxDepth = 0
        page.onContentHeight = { height in
            calls += 1
            depth += 1
            maxDepth = max(maxDepth, depth)
            if calls < 16 {
                hook(height)
            }
            depth -= 1
        }
        page.loomView?.runtime.set("known", .record(["saved": .list([socks]), "active": .null]))
        page.loomView?.runtime.set("settings", .record(["enabled": .bool(true), "selectedKind": .string("socks"), "serverCount": .int(1), "calls": .bool(false)]))
        page.loomView?.runtime.set("system", .bool(false))
        page.loomView?.updateNow()
        XCTAssertLessThanOrEqual(maxDepth, 2)
        XCTAssertLessThanOrEqual(calls, 2)
        let box = try XCTUnwrap(LoomModals.controllers(in: window).last as? LoomNavigationHost)
        XCTAssertEqual(box.modal?.rootView.containerFrame.height ?? 0, 473, accuracy: 0.5)
    }

    func testOscillatingContentHeightDoesNotRecurseSynchronously() throws {
        let (_, prelude) = try setupDesktopChrome()
        let window = UITestBootstrap.window(1100, 740)
        defer { LoomModals.closeAll(in: window); window.close() }
        let source = """
        title "Proxy Settings"
        meta boxHeaderHeight = 48
        meta heightState = "viewportHeight"
        meta fitLayer = ["maxListHeight": 492, "fixedBottom": 54]
        meta measureOutsideScrollState = "measureButtons"
        state measureButtons = true
        state viewportHeight = 420
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: viewportHeight > 440 ? 320 : 360)
                }.fillWidth()
            }.fillHeight()
            Spacer().frame(height: 54).fillWidth()
        }.fillHeight().fillWidth()
        """
        let page = try compiledPage("proxy.list", source, prelude: prelude)
        XCTAssertTrue(LoomSkinHost.routePush(page, in: window))
        let hook = try XCTUnwrap(page.onContentHeight)
        var calls = 0
        var depth = 0
        var maxDepth = 0
        page.onContentHeight = { height in
            calls += 1
            depth += 1
            maxDepth = max(maxDepth, depth)
            if calls < 12 {
                hook(height)
            }
            depth -= 1
        }
        page.loomView?.runtime.set("viewportHeight", .int(420))
        page.loomView?.updateNow()
        XCTAssertLessThanOrEqual(maxDepth, 2)
        XCTAssertLessThanOrEqual(calls, 4)
        let box = try XCTUnwrap(LoomModals.controllers(in: window).last as? LoomNavigationHost)
        let modalHeight = box.modal?.rootView.containerFrame.height ?? 0
        XCTAssertTrue(modalHeight.isFinite)
        XCTAssertGreaterThan(modalHeight, 0)
    }

    func testTwoStepContentHeightConvergesToFinalHeight() throws {
        let (_, prelude) = try setupDesktopChrome()
        let window = UITestBootstrap.window(1100, 740)
        defer { LoomModals.closeAll(in: window); window.close() }
        let source = """
        title "Proxy Settings"
        meta boxHeaderHeight = 48
        meta heightState = "viewportHeight"
        meta fitLayer = ["maxListHeight": 492, "fixedBottom": 54]
        meta measureOutsideScrollState = "measureButtons"
        state measureButtons = true
        state expanded = false
        state viewportHeight = 402
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: expanded ? (viewportHeight > 420 ? 380 : 340) : 300)
                }.fillWidth()
            }.fillHeight()
            Spacer().frame(height: 54).fillWidth()
        }.fillHeight().fillWidth()
        """
        let page = try compiledPage("proxy.list", source, prelude: prelude)
        XCTAssertTrue(LoomSkinHost.routePush(page, in: window))
        let hook = try XCTUnwrap(page.onContentHeight)
        var calls = 0
        var depth = 0
        var maxDepth = 0
        page.onContentHeight = { height in
            calls += 1
            depth += 1
            maxDepth = max(maxDepth, depth)
            if calls < 12 {
                hook(height)
            }
            depth -= 1
        }
        page.loomView?.runtime.set("expanded", .bool(true))
        page.loomView?.updateNow()
        XCTAssertLessThanOrEqual(maxDepth, 2)
        XCTAssertLessThanOrEqual(calls, 4)
        let box = try XCTUnwrap(LoomModals.controllers(in: window).last as? LoomNavigationHost)
        XCTAssertEqual(box.modal?.rootView.containerFrame.height ?? 0, 482, accuracy: 0.5)
    }
}
