import Foundation

/// Trimmed copies of real `ani.pm/api/partner/v1` responses, captured while
/// writing the client. Tests never reach the network.
enum Fixtures {
    static let title = """
    {"data":{"anilistId":154587,"malId":52991,"title":"Frieren: Beyond Journey’s End","nativeTitle":"葬送のフリーレン","format":"TV","status":"Finished","year":2023,"season":"fall","score":9.24,"rating":"PG-13","durationMinutes":24,"episodes":{"total":28,"sub":28,"dub":28},"genres":["Adventure","Drama","Fantasy"],"studios":["MADHOUSE"],"adult":false,"synopsis":"The adventure is over but life goes on.","poster":"https://ani.pm/api/anime/cover?anilistId=154587&malId=52991","banner":null,"url":"https://ani.pm/anime/frieren-beyond-journeys-end-6351-pwyzzn","embed":"https://ani.pm/embed/ani/154587/1/sub"}}
    """

    static let series = """
    {"data":{"anilistId":154587,"malId":52991,"title":"Frieren: Beyond Journey’s End","nativeTitle":"葬送のフリーレン","format":"TV","status":"Finished","year":2023,"season":"fall","score":9.24,"rating":"PG-13","durationMinutes":24,"episodes":{"total":28,"sub":28,"dub":28},"genres":["Adventure","Drama","Fantasy"],"studios":["MADHOUSE"],"adult":false,"synopsis":"The adventure is over.","poster":"https://ani.pm/api/anime/cover?anilistId=154587&malId=52991","banner":null,"url":"https://ani.pm/anime/frieren","embed":"https://ani.pm/embed/ani/154587/1/sub","episodeList":[{"number":1,"title":null,"runtimeSeconds":1560,"aired":null,"thumbnail":null,"available":{"sub":true,"dub":true,"subHard":true,"dubHard":false},"embed":{"sub":"https://ani.pm/embed/ani/154587/1/sub","dub":"https://ani.pm/embed/ani/154587/1/dub"}},{"number":2,"title":"The Hero's Party","runtimeSeconds":1560,"aired":null,"thumbnail":null,"available":{"sub":true,"dub":false,"subHard":false,"dubHard":false},"embed":{"sub":"https://ani.pm/embed/ani/154587/2/sub"}}]}}
    """

    static let search = """
    {"data":[{"anilistId":154587,"malId":52991,"title":"Frieren: Beyond Journey’s End","nativeTitle":null,"format":"TV","status":"Finished","year":2023,"season":"fall","score":9.24,"rating":"PG-13","durationMinutes":24,"episodes":{"total":28,"sub":28,"dub":28},"genres":["Adventure"],"studios":["MADHOUSE"],"adult":false,"synopsis":"…","poster":"https://ani.pm/api/anime/cover?anilistId=154587","banner":null,"url":"https://ani.pm/anime/frieren","embed":"https://ani.pm/embed/ani/154587/1/sub"}],"page":1,"limit":24,"total":40,"hasMore":true}
    """

    static let recent = """
    {"data":[{"anilistId":172192,"title":"A Returner's Magic Should be Special Season 2","poster":"https://ani.pm/api/anime/cover?anilistId=172192","episode":8,"episodeTitle":"Words of Destruction","sub":true,"dub":true,"addedAt":"2026-11-25T17:18:07.027Z","runtimeSeconds":1420,"adult":false,"embed":"https://ani.pm/embed/ani/172192/8/sub"}],"page":1,"limit":24,"total":103,"hasMore":true}
    """

    static let schedule = """
    {"data":[{"anilistId":185646,"title":"Koupen-chan","episode":70,"kind":"sub","airingAt":"2026-09-28T06:25:00.000Z","final":false,"delayed":false,"onAniPm":true,"adult":false,"embed":"https://ani.pm/embed/ani/185646/70/sub"}]}
    """

    static let errorBody = """
    {"error":{"code":"title-not-found","message":"No available title has that id."}}
    """

    static let top = """
    {"data":[{"anilistId":21,"malId":21,"title":"One Piece","nativeTitle":"One Piece","format":"TV","status":"Currently Airing","year":1999,"season":"fall","score":8.72,"rating":"PG-13","durationMinutes":24,"episodes":{"total":1180,"sub":1180,"dub":1158},"genres":["Action","Adventure"],"studios":["Toei Animation"],"adult":false,"synopsis":"…","poster":"https://ani.pm/api/anime/cover?anilistId=21&malId=21","banner":null,"url":"https://ani.pm/anime/one-piece","embed":"https://ani.pm/embed/ani/21/1/sub","views":1101950}]}
    """
}
