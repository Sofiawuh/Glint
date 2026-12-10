import AppKit
import Foundation

// 翻译工作台固定浅色外观黑盒契约。
// 只使用虚构正文与离屏 AppKit 窗口，不读取真实配置、Keychain、剪贴板或截图正文。
//
// 仓库 harness 不可用时的等价超时运行命令：
//   perl -e 'alarm 120; exec @ARGV' swiftc -parse-as-library \
//     -o /tmp/glint_translation_workspace_appearance_contract_test \
//     TranslationFormatting.swift TranslationDocument.swift TranslationWorkbench.swift \
//     RecentResults.swift TranslationClipboard.swift Markdown.swift TranslationWorkspaceView.swift \
//     TranslationAIService.swift TranslationBlockRenderer.swift \
//     Config.swift ScreenshotHotKey.swift TextCommandHotKey.swift HotKey.swift \
//     translation_workspace_appearance_contract_tests.swift \
//     -framework AppKit -framework Carbon \
//     && perl -e 'alarm 30; exec @ARGV' \
//       /tmp/glint_translation_workspace_appearance_contract_test

enum TranslationWorkspaceAppearanceContractTestSupport {
    static var failures = 0

    struct MountedWorkspace {
        let window: NSWindow
        let view: TranslationWorkspaceView
    }

    struct CardSurface {
        let view: NSView
        let editor: NSTextView
    }

    static func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
        if condition() {
            print("  ok  \(name)")
        } else {
            failures += 1
            print("FAIL  \(name)")
        }
    }

    static func descendants<T: NSView>(of view: NSView, as type: T.Type) -> [T] {
        var matches = view.subviews.compactMap { $0 as? T }
        for child in view.subviews {
            matches.append(contentsOf: descendants(of: child, as: type))
        }
        return matches
    }

    static func allViews(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(allViews)
    }

    static func contains(_ candidate: NSView, descendant: NSView) -> Bool {
        candidate === descendant || candidate.subviews.contains {
            contains($0, descendant: descendant)
        }
    }

    static func nearestAncestor(
        of view: NSView,
        satisfying predicate: (NSView) -> Bool
    ) -> NSView? {
        var candidate = view.superview
        while let current = candidate {
            if predicate(current) { return current }
            candidate = current.superview
        }
        return nil
    }

    static func editor(in view: NSView, accessibilityLabel: String) -> NSTextView? {
        descendants(of: view, as: NSTextView.self).first {
            $0.accessibilityLabel() == accessibilityLabel
        }
    }

    static func card(
        containing editor: NSTextView,
        excluding otherEditor: NSTextView
    ) -> CardSurface? {
        let requiredTitles = Set(["排版", "润色", "朗读", "复制"])
        guard let card = nearestAncestor(of: editor, satisfying: { candidate in
            let titles = Set(descendants(of: candidate, as: NSButton.self).map(\.title))
            return !contains(candidate, descendant: otherEditor)
                && requiredTitles.isSubset(of: titles)
                && candidate.layer?.backgroundColor != nil
        }) else {
            return nil
        }
        return CardSurface(view: card, editor: editor)
    }

    static func footer(in view: NSView) -> NSView? {
        guard let retranslate = descendants(of: view, as: NSButton.self).first(where: {
            $0.title == "重新翻译"
        }) else {
            return nil
        }
        return nearestAncestor(of: retranslate, satisfying: { candidate in
            let popupLabels = Set(descendants(of: candidate, as: NSPopUpButton.self).compactMap {
                $0.accessibilityLabel()
            })
            let buttonTitles = Set(descendants(of: candidate, as: NSButton.self).map(\.title))
            return popupLabels == Set(["目标语言", "排版模式"])
                || (popupLabels.contains("排版模式")
                    && buttonTitles.contains("一键智能排版"))
        })
    }

    static func mountedWorkspace() -> MountedWorkspace {
        let darkAppearance = NSAppearance(named: .darkAqua)!
        var view: TranslationWorkspaceView!
        darkAppearance.performAsCurrentDrawingAppearance {
            view = TranslationWorkspaceView(
                frame: NSRect(x: 0, y: 0, width: 900, height: 600)
            )
        }
        view.configure(
            sourceText: "Fictional source meadow for appearance contract 731.",
            translatedText: "虚构译文草地，用于外观契约 731。",
            sourceLanguage: "en",
            targetLanguage: "zh-Hans",
            formattingMode: .smart,
            readOnly: false
        )

        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        return MountedWorkspace(window: window, view: view)
    }

    static func sRGBComponents(_ color: NSColor) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat)? {
        guard let converted = color.usingColorSpace(.sRGB) else { return nil }
        return (
            converted.redComponent,
            converted.greenComponent,
            converted.blueComponent,
            converted.alphaComponent
        )
    }

    static func layerColor(_ cgColor: CGColor?) -> NSColor? {
        cgColor.flatMap(NSColor.init(cgColor:))
    }

    static func relativeLuminance(_ color: NSColor?) -> CGFloat? {
        guard let color, let components = sRGBComponents(color) else { return nil }
        func linearize(_ component: CGFloat) -> CGFloat {
            component <= 0.04045
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(components.red)
            + 0.7152 * linearize(components.green)
            + 0.0722 * linearize(components.blue)
    }

    static func contrastRatio(_ first: NSColor?, _ second: NSColor?) -> CGFloat? {
        guard let first = relativeLuminance(first), let second = relativeLuminance(second) else {
            return nil
        }
        let lighter = max(first, second)
        let darker = min(first, second)
        return (lighter + 0.05) / (darker + 0.05)
    }

    static func isLightSurface(_ color: NSColor?) -> Bool {
        guard let color,
              let components = sRGBComponents(color),
              let luminance = relativeLuminance(color)
        else {
            return false
        }
        return components.alpha >= 0.99 && luminance >= 0.75
    }

    static func foregroundColor(of editor: NSTextView) -> NSColor? {
        if editor.string.isEmpty { return editor.textColor }
        return editor.textStorage?.attribute(
            .foregroundColor,
            at: 0,
            effectiveRange: nil
        ) as? NSColor ?? editor.textColor
    }

    static func cardSurfaceIsLightAndReadable(_ card: CardSurface) -> Bool {
        let cardBackground = layerColor(card.view.layer?.backgroundColor)
        let border = layerColor(card.view.layer?.borderColor)
        let editorBackground = card.editor.backgroundColor
        let foreground = foregroundColor(of: card.editor)
        let borderContrast = contrastRatio(cardBackground, border) ?? 0
        let textContrast = contrastRatio(editorBackground, foreground) ?? 0
        return isLightSurface(cardBackground)
            && isLightSurface(editorBackground)
            && borderContrast >= 1.10
            && textContrast >= 4.5
    }

    static func controlsAreVisibleAndAccessible(in view: NSView) -> Bool {
        let actionTitles = ["排版", "润色", "朗读", "复制"]
        let buttons = descendants(of: view, as: NSButton.self)
        let sideActionsAreComplete = actionTitles.allSatisfy { title in
            let matches = buttons.filter { $0.title == title }
            return matches.count == 2 && matches.allSatisfy { button in
                !button.isHidden
                    && button.isEnabled
                    && button.accessibilityLabel() == title
                    && (button.image != nil || !button.title.isEmpty)
            }
        }
        let footerButtonsAreComplete = ["重新翻译", "一键智能排版"].allSatisfy { title in
            buttons.contains { button in
                button.title == title
                    && !button.isHidden
                    && button.isEnabled
                    && !(button.accessibilityLabel() ?? "").isEmpty
            }
        }
        let popupLabels = Set(descendants(of: view, as: NSPopUpButton.self).compactMap {
            $0.accessibilityLabel()
        })
        return sideActionsAreComplete
            && footerButtonsAreComplete
            && popupLabels == Set(["目标语言", "排版模式"])
    }
}

final class TestTranslationWorkspaceFixedLightAppearance {
    static func test_darkHostCreation_thenAquaWindowMount_keepsRootCardsEditorsAndFooterLight() {
        let mounted = TranslationWorkspaceAppearanceContractTestSupport.mountedWorkspace()
        let view = mounted.view
        guard
            let sourceEditor = TranslationWorkspaceAppearanceContractTestSupport.editor(
                in: view,
                accessibilityLabel: "翻译原文"
            ),
            let translationEditor = TranslationWorkspaceAppearanceContractTestSupport.editor(
                in: view,
                accessibilityLabel: "翻译译文"
            ),
            let sourceCard = TranslationWorkspaceAppearanceContractTestSupport.card(
                containing: sourceEditor,
                excluding: translationEditor
            ),
            let translationCard = TranslationWorkspaceAppearanceContractTestSupport.card(
                containing: translationEditor,
                excluding: sourceEditor
            ),
            let footer = TranslationWorkspaceAppearanceContractTestSupport.footer(in: view)
        else {
            TranslationWorkspaceAppearanceContractTestSupport.expect(
                false,
                "TestTranslationWorkspaceFixedLightAppearance.test_darkHostCreation_thenAquaWindowMount_keepsRootCardsEditorsAndFooterLight"
            )
            return
        }

        let rootIsLight = TranslationWorkspaceAppearanceContractTestSupport.isLightSurface(
            TranslationWorkspaceAppearanceContractTestSupport.layerColor(view.layer?.backgroundColor)
        )
        let sourceCardIsLight = TranslationWorkspaceAppearanceContractTestSupport
            .cardSurfaceIsLightAndReadable(sourceCard)
        let translationCardIsLight = TranslationWorkspaceAppearanceContractTestSupport
            .cardSurfaceIsLightAndReadable(translationCard)
        let footerIsLight = TranslationWorkspaceAppearanceContractTestSupport.isLightSurface(
            TranslationWorkspaceAppearanceContractTestSupport.layerColor(footer.layer?.backgroundColor)
        )
        let surfacesAreLight = rootIsLight
            && sourceCardIsLight
            && translationCardIsLight
            && footerIsLight
        let mountedAsAqua = view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua

        if !surfacesAreLight {
            print(
                "      surfaces root=\(rootIsLight) sourceCard=\(sourceCardIsLight) "
                    + "translationCard=\(translationCardIsLight) footer=\(footerIsLight)"
            )
        }

        TranslationWorkspaceAppearanceContractTestSupport.expect(
            surfacesAreLight && mountedAsAqua,
            "TestTranslationWorkspaceFixedLightAppearance.test_darkHostCreation_thenAquaWindowMount_keepsRootCardsEditorsAndFooterLight"
        )
    }

    static func test_aquaMountedWorkspace_keepsActionButtonsAndAccessibilityLabelsVisible() {
        let mounted = TranslationWorkspaceAppearanceContractTestSupport.mountedWorkspace()

        TranslationWorkspaceAppearanceContractTestSupport.expect(
            TranslationWorkspaceAppearanceContractTestSupport.controlsAreVisibleAndAccessible(
                in: mounted.view
            ),
            "TestTranslationWorkspaceFixedLightAppearance.test_aquaMountedWorkspace_keepsActionButtonsAndAccessibilityLabelsVisible"
        )
    }

    static func test_repeatedAppearanceSynchronization_isIdempotentAndPreservesFictionalBodyText() {
        let mounted = TranslationWorkspaceAppearanceContractTestSupport.mountedWorkspace()
        let view = mounted.view
        let sourceBefore = view.sourceText
        let translationBefore = view.translatedText
        let descendantsBefore = TranslationWorkspaceAppearanceContractTestSupport.allViews(in: view)
            .map(ObjectIdentifier.init)

        for _ in 0..<3 {
            view.viewDidChangeEffectiveAppearance()
            view.layoutSubtreeIfNeeded()
        }

        let descendantsAfter = TranslationWorkspaceAppearanceContractTestSupport.allViews(in: view)
            .map(ObjectIdentifier.init)
        guard
            let sourceEditor = TranslationWorkspaceAppearanceContractTestSupport.editor(
                in: view,
                accessibilityLabel: "翻译原文"
            ),
            let translationEditor = TranslationWorkspaceAppearanceContractTestSupport.editor(
                in: view,
                accessibilityLabel: "翻译译文"
            ),
            let sourceCard = TranslationWorkspaceAppearanceContractTestSupport.card(
                containing: sourceEditor,
                excluding: translationEditor
            ),
            let translationCard = TranslationWorkspaceAppearanceContractTestSupport.card(
                containing: translationEditor,
                excluding: sourceEditor
            ),
            let footer = TranslationWorkspaceAppearanceContractTestSupport.footer(in: view)
        else {
            TranslationWorkspaceAppearanceContractTestSupport.expect(
                false,
                "TestTranslationWorkspaceFixedLightAppearance.test_repeatedAppearanceSynchronization_isIdempotentAndPreservesFictionalBodyText"
            )
            return
        }

        let surfacesRemainLight = TranslationWorkspaceAppearanceContractTestSupport.isLightSurface(
            TranslationWorkspaceAppearanceContractTestSupport.layerColor(view.layer?.backgroundColor)
        )
            && TranslationWorkspaceAppearanceContractTestSupport.cardSurfaceIsLightAndReadable(sourceCard)
            && TranslationWorkspaceAppearanceContractTestSupport.cardSurfaceIsLightAndReadable(translationCard)
            && TranslationWorkspaceAppearanceContractTestSupport.isLightSurface(
                TranslationWorkspaceAppearanceContractTestSupport.layerColor(footer.layer?.backgroundColor)
            )

        TranslationWorkspaceAppearanceContractTestSupport.expect(
            sourceBefore == "Fictional source meadow for appearance contract 731."
                && translationBefore == "虚构译文草地，用于外观契约 731。"
                && view.sourceText == sourceBefore
                && view.translatedText == translationBefore
                && descendantsAfter == descendantsBefore
                && surfacesRemainLight
                && TranslationWorkspaceAppearanceContractTestSupport.controlsAreVisibleAndAccessible(in: view),
            "TestTranslationWorkspaceFixedLightAppearance.test_repeatedAppearanceSynchronization_isIdempotentAndPreservesFictionalBodyText"
        )
    }
}

@main
enum TranslationWorkspaceAppearanceContractTests {
    static func main() {
        _ = NSApplication.shared
        TestTranslationWorkspaceFixedLightAppearance
            .test_darkHostCreation_thenAquaWindowMount_keepsRootCardsEditorsAndFooterLight()
        TestTranslationWorkspaceFixedLightAppearance
            .test_aquaMountedWorkspace_keepsActionButtonsAndAccessibilityLabelsVisible()
        TestTranslationWorkspaceFixedLightAppearance
            .test_repeatedAppearanceSynchronization_isIdempotentAndPreservesFictionalBodyText()

        print(
            TranslationWorkspaceAppearanceContractTestSupport.failures == 0
                ? "ALL PASS"
                : "\(TranslationWorkspaceAppearanceContractTestSupport.failures) FAILURES"
        )
        exit(TranslationWorkspaceAppearanceContractTestSupport.failures == 0 ? 0 : 1)
    }
}
