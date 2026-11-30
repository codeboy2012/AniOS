import XCTest
@testable import AniOS

final class APIDecodingTests: XCTestCase {
    private let decoder = JSONDecoder()

    func testTitleDecodesEveryField() throws {
        let envelope = try decoder.decode(DataEnvelope<AnimeTitle>.self, from: Data(Fixtures.title.utf8))
        let title = envelope.data
        XCTAssertEqual(title.anilistId, 154587)
        XCTAssertEqual(title.malId, 52991)
        XCTAssertEqual(title.title, "Frieren: Beyond Journey’s End")
        XCTAssertEqual(title.episodes?.total, 28)
        XCTAssertEqual(title.episodes?.dub, 28)
        XCTAssertEqual(title.genres, ["Adventure", "Drama", "Fantasy"])
        XCTAssertEqual(title.adult, false)
        XCTAssertEqual(try XCTUnwrap(title.score), 9.24, accuracy: 0.0001)
        XCTAssertEqual(title.posterURL?.host, "ani.pm")
        XCTAssertEqual(title.metadataLine, "TV · 2023")
    }

    func testSeriesDecodesEpisodeListAndAvailability() throws {
        let envelope = try decoder.decode(DataEnvelope<AnimeSeries>.self, from: Data(Fixtures.series.utf8))
        let series = envelope.data
        XCTAssertEqual(series.title.anilistId, 154587)
        XCTAssertEqual(series.episodes.count, 2)

        let first = try XCTUnwrap(series.episodes.first)
        XCTAssertEqual(first.number, 1)
        XCTAssertEqual(first.available.sub, true)
        XCTAssertEqual(first.available.dub, true)
        XCTAssertEqual(first.available.subHard, true)
        XCTAssertEqual(first.available.dubHard, false)
        XCTAssertEqual(first.embed?.url(for: .dub, hardsub: false)?.absoluteString,
                       "https://ani.pm/embed/ani/154587/1/dub")

        let second = try XCTUnwrap(series.episodes.last)
        XCTAssertEqual(second.available.dub, false)
        XCTAssertEqual(second.displayTitle, "The Hero's Party")
    }

    func testMissingAvailabilityDefaultsToFalse() throws {
        let json = """
        {"data":{"anilistId":1,"title":"T","genres":[],"studios":[],"adult":false,"episodeList":[{"number":3,"available":{},"embed":{}}]}}
        """
        let envelope = try decoder.decode(DataEnvelope<AnimeSeries>.self, from: Data(json.utf8))
        let episode = try XCTUnwrap(envelope.data.episodes.first)
        XCTAssertFalse(episode.available.sub)
        XCTAssertFalse(episode.available.dub)
        XCTAssertNil(episode.embed?.url(for: .sub, hardsub: false))
    }

    func testSearchPageDecodesPagination() throws {
        let page = try decoder.decode(SearchPage.self, from: Data(Fixtures.search.utf8))
        XCTAssertEqual(page.page, 1)
        XCTAssertEqual(page.limit, 24)
        XCTAssertEqual(page.total, 40)
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.data.count, 1)
    }

    func testRecentDecodesFractionalSecondsDate() throws {
        let page = try decoder.decode(RecentPage.self, from: Data(Fixtures.recent.utf8))
        let row = try XCTUnwrap(page.data.first)
        XCTAssertEqual(row.episode, 8)
        XCTAssertEqual(row.availabilityLabel, "Sub · Dub")
        XCTAssertNotNil(row.addedDate)
    }

    func testScheduleDecodesOptionalFlags() throws {
        let envelope = try decoder.decode(DataEnvelope<[ScheduleEntry]>.self, from: Data(Fixtures.schedule.utf8))
        let row = try XCTUnwrap(envelope.data.first)
        XCTAssertTrue(row.onAniPm)
        XCTAssertEqual(row.kind, "sub")
        XCTAssertNotNil(row.airDate)
    }

    func testTopDecodesViews() throws {
        let envelope = try decoder.decode(DataEnvelope<[AnimeTitle]>.self, from: Data(Fixtures.top.utf8))
        XCTAssertEqual(envelope.data.first?.views, 1_101_950)
    }

    func testErrorPayloadDecodes() throws {
        let payload = try decoder.decode(APIErrorPayload.self, from: Data(Fixtures.errorBody.utf8))
        XCTAssertEqual(payload.error.code, "title-not-found")
        XCTAssertEqual(payload.error.message, "No available title has that id.")
    }
}
