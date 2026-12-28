import CoreGraphics
import Testing
@testable import FerryKit

@Test func aHeadingLandsJustBelowTheTopInset() {
    let top: CGFloat = 140
    let offset = readingContentOffsetY(
        contentY: 480,
        contentHeight: 5_000,
        viewportHeight: 900,
        topInset: top,
        bottomInset: 50
    )
    #expect(offset == 340)
    #expect(offset + top == 480)
}

@Test func theTopOfTheDocumentSitsBelowTheTopInset() {
    let offset = readingContentOffsetY(
        contentY: nil,
        contentHeight: 5_000,
        viewportHeight: 900,
        topInset: 140,
        bottomInset: 50
    )
    #expect(offset == -140)
}

@Test func aHeadingNearTheStartClampsToTheTop() {
    let offset = readingContentOffsetY(
        contentY: 0,
        contentHeight: 5_000,
        viewportHeight: 900,
        topInset: 140,
        bottomInset: 50
    )
    #expect(offset == -140)
}

@Test func aHeadingNearTheEndClampsSoTheBottomInsetStaysClear() {
    let offset = readingContentOffsetY(
        contentY: 4_800,
        contentHeight: 5_000,
        viewportHeight: 900,
        topInset: 140,
        bottomInset: 50
    )
    #expect(offset == CGFloat(5_000) - 900 + 50)
}

@Test func aShortDocumentStaysAtTheTop() {
    let offset = readingContentOffsetY(
        contentY: 80,
        contentHeight: 200,
        viewportHeight: 900,
        topInset: 140,
        bottomInset: 34
    )
    #expect(offset == -140)
}
