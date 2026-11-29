import XCTest
@testable import CINEMAX

/// The rows the source sheet offers. A row is playable only when it is a file
/// this app can hand to a player: a page opens in the browser, and a torrent
/// waits for an engine CINEMAX does not carry, so neither may reach the player.
final class StreamChoiceTests: XCTestCase {
    private func choice(
        url: String = "https://cdn.example/film.mp4",
        externalUrl: String? = nil,
        note: String? = nil,
        infoHash: String? = nil
    ) -> StreamChoice {
        StreamChoice(
            url: url,
            addon: "Test",
            title: "1080p",
            quality: "1080p",
            externalUrl: externalUrl,
            note: note,
            infoHash: infoHash
        )
    }

    func testAFreeLinkIsPlayable() {
        XCTAssertTrue(choice().isPlayable)
    }

    func testAPageIsNotPlayed() {
        let page = choice(url: "https://example.com/watch/1", externalUrl: "https://example.com/watch/1")
        XCTAssertFalse(page.isPlayable)
    }

    func testATorrentIsNotPlayed() {
        let torrent = choice(
            url: "magnet:?xt=urn:btih:c3da9a3dc2ce14d0d4fc0e87d1b2023502f8dcd6",
            note: "P2P",
            infoHash: "c3da9a3dc2ce14d0d4fc0e87d1b2023502f8dcd6"
        )
        XCTAssertFalse(torrent.isPlayable)
    }

    func testAnEmptyRowIsNotPlayed() {
        XCTAssertFalse(choice(url: "").isPlayable)
    }

    func testTorrentRowsKeepDistinctIdentities() {
        let first = choice(url: "", infoHash: "aaa")
        let second = choice(url: "", infoHash: "bbb")
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.id, choice(url: "", infoHash: "aaa").id)
    }
}
