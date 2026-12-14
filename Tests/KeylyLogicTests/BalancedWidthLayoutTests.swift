import Testing
import Foundation
import AppKit
import SwiftUI
@testable import KeylyLogic

/// The toast hugs its text: a wrapped text takes the narrowest width that keeps its line count,
/// not the whole 380 pt ceiling (that left 50–70 pt of empty plate on the right).
@Suite struct BalancedWidthLayoutTests {

    /// Two lines whose second line is much shorter than the first — the case of toast-01/05.
    private static let twoLines = "Модель «gpt-4o-mini-transcribe» недоступна этому ключу — нужна другая на экране модуля."
    private static let oneLine = "Нет подключения к интернету."
    private static let fourLines = String(repeating: "Сервер отклонил запрос из-за ключа доступа. ", count: 4)

    @MainActor
    private func balanced(_ text: String, maxWidth: CGFloat = 380) -> CGSize {
        NSHostingView(rootView: BalancedWidthLayout(maxWidth: maxWidth) {
            Text(text).font(.system(size: 13))
        }.fixedSize()).fittingSize
    }

    @MainActor
    private func capped(_ text: String, maxWidth: CGFloat = 380) -> CGSize {
        NSHostingView(rootView: CappedWidthLayout(maxWidth: maxWidth) {
            Text(text).font(.system(size: 13))
        }.fixedSize()).fittingSize
    }

    @MainActor
    private func height(_ text: String, atWidth width: CGFloat) -> CGFloat {
        NSHostingView(rootView: Text(text).font(.system(size: 13))
            .frame(width: width).fixedSize(horizontal: false, vertical: true)).fittingSize.height
    }

    /// A line that fits is left alone: same size as the capped layout.
    @Test @MainActor func однаСтрокаНеМеняется() {
        #expect(balanced(Self.oneLine) == capped(Self.oneLine))
    }

    /// A wrapped text gets narrower than the ceiling and keeps exactly the same height.
    @Test @MainActor func двеСтрокиУжеПотолкаТойЖеВысоты() {
        let wide = capped(Self.twoLines)
        let tight = balanced(Self.twoLines)
        #expect(wide.width == 380, "текст должен переноситься на потолке: \(wide)")
        #expect(tight.height == wide.height, "высота изменилась: \(wide.height) → \(tight.height)")
        #expect(tight.width < wide.width - 20, "капсула не обняла текст: \(tight.width) из \(wide.width)")
    }

    /// The narrowest: two points less and the text takes one more line.
    @Test @MainActor func ширинаНаименьшая() {
        let tight = balanced(Self.twoLines)
        #expect(height(Self.twoLines, atWidth: tight.width - 2) > tight.height,
                "при \(tight.width - 2) pt строк столько же — ширина не наименьшая")
    }

    /// A long text keeps all its lines: balancing never cuts height.
    @Test @MainActor func длинныйТекстНеТеряетСтрок() {
        let wide = capped(Self.fourLines)
        let tight = balanced(Self.fourLines)
        #expect(tight.height == wide.height)
        #expect(tight.width <= wide.width)
    }
}
