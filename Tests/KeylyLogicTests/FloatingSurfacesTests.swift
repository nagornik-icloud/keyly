import Testing
import Foundation
import AppKit
import SwiftUI
@testable import KeylyLogic

/// Floating surfaces: where hotkey panels open, and how tall a wrapped toast text is.
@Suite struct FloatingSurfacesTests {

    // MARK: - FloatingPlacement (palette and cheatsheet open in one spot)

    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)

    /// Centered horizontally, the top edge 18% of the visible height below the top.
    @Test func панельПоЦентруНа18ПроцентовОтВерха() {
        let size = CGSize(width: 420, height: 181)
        let origin = FloatingPlacement.nearTop(size: size, in: screen)
        #expect(abs(origin.x - 510) < 0.001, "x = \(origin.x)")
        let topGap = screen.maxY - (origin.y + size.height)
        #expect(abs(topGap - 875 * 0.18) < 0.001, "сверху \(topGap)pt вместо 18% высоты")
    }

    /// The rule is about the visible frame of THAT screen, not about (0,0): a second monitor
    /// to the right and above the main one.
    @Test func второйМониторСчитаетсяОтСвоейРамки() {
        let second = CGRect(x: 1440, y: 200, width: 1920, height: 1055)
        let size = CGSize(width: 760, height: 258)
        let origin = FloatingPlacement.nearTop(size: size, in: second)
        #expect(abs(origin.x - 2020) < 0.001, "x = \(origin.x)")
        #expect(abs((second.maxY - origin.y - size.height) - 1055 * 0.18) < 0.001)
    }

    /// A panel taller than what is left under the 18% inset stays on screen.
    @Test func высокаяПанельНеУезжаетЗаНижнийКрай() {
        let short = CGRect(x: 0, y: 40, width: 1024, height: 500)
        let origin = FloatingPlacement.nearTop(size: CGSize(width: 1100, height: 480), in: short)
        #expect(origin.y >= short.minY)
        #expect(origin.x >= short.minX)
    }

    // MARK: - CappedWidthLayout (toast text measured at its real width)

    private static let shortText = "Нет подключения к интернету."
    /// ~130 characters: as long as the longest reasons that go into a toast (llm.error.tierCap
    /// is 122, plus a custom module's name in front), i.e. three lines at 380pt.
    private static let longText = String(repeating: "Сервер отклонил запрос из-за ключа доступа. ", count: 3)

    @MainActor
    private func fitted(_ text: String, maxWidth: CGFloat = 380) -> CGSize {
        let view = CappedWidthLayout(maxWidth: maxWidth) {
            Text(text).font(.system(size: 13))
        }
        .fixedSize()
        return NSHostingView(rootView: view).fittingSize
    }

    @MainActor
    private var oneLineHeight: CGFloat { fitted(Self.shortText).height }

    /// A short text keeps its own width: no dead space to the right of the words.
    @Test @MainActor func короткийТекстУжеПотолкаИВОднуСтроку() {
        let size = fitted(Self.shortText)
        #expect(size.width < 380, "короткая строка растянута до \(size.width)pt")
        #expect(size.height > 10 && size.height < 22, "одна строка, а высота \(size.height)pt")
    }

    /// THE BUG: under `.fixedSize()` a long text used to be measured on one line, so
    /// the plate kept a one-line height while the text wrapped and spilled out. Now the height
    /// is the height of ALL lines at the capped width.
    @Test @MainActor func длинныйТекстМеряетсяПоВсемСтрокам() {
        let size = fitted(Self.longText)
        #expect(size.width == 380, "ширина не упёрлась в потолок: \(size.width)pt")
        #expect(size.height >= 2.5 * oneLineHeight,
                "три строки текста, а высота \(size.height)pt при строке \(oneLineHeight)pt")
    }

    /// The toast's status dot sits on the FIRST line of a wrapped text, as in a one-line toast:
    /// a custom layout passes the text's baseline on only if it is told to.
    /// Checked on pixels: a red dot on black, rows where it is drawn.
    @Test @MainActor func точкаСтатусаНаПервойСтроке() throws {
        let view = HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle().fill(Color(red: 1, green: 0, blue: 0)).frame(width: 8, height: 8)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            CappedWidthLayout(maxWidth: 380) {
                Text(Self.longText).font(.system(size: 13)).foregroundStyle(.white)
            }
        }
        .fixedSize()
        .background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let dotRows = (0..<image.pixelsHigh).filter { y in
            (0..<12).contains { x in
                guard let c = image.colorAt(x: x, y: y) else { return false }
                return c.redComponent > 0.8 && c.greenComponent < 0.3
            }
        }
        #expect(image.pixelsHigh >= 40, "текст не в три строки: высота \(image.pixelsHigh)")
        #expect(!dotRows.isEmpty && dotRows.last! < Int(oneLineHeight) + 2,
                "точка на строках \(dotRows.first ?? -1)…\(dotRows.last ?? -1), первая строка — до \(oneLineHeight)")
    }

    /// Height grows with the text: one more line — one more line of height, never a cut.
    @Test @MainActor func высотаРастётВместеСТекстом() {
        let two = fitted(String(Self.longText.prefix(80)))
        let three = fitted(Self.longText)
        #expect(three.height > two.height, "\(two.height) → \(three.height)")
    }
}
