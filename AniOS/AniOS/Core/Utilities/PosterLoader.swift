import SwiftUI

/// Loads poster artwork once and keeps decoded images in memory.
///
/// Covers are publicly cacheable (`Cache-Control: public, max-age=604800`), so a
/// second-level `URLCache` backs the in-memory copy. Artwork URLs are re-pointed
/// at the selected Ani.pm domain here, so every screen that shows a poster
/// follows a domain change without knowing about domains.
actor PosterLoader {
    static let shared = PosterLoader()

    private let cache = NSCache<NSURL, AniImage>()
    private var session: URLSession
    private var host = DomainConfiguration.primaryHost
    private var countLimit = 300
    private var memoryMegabytes = 24
    private var diskMegabytes = 128
    private var cachesOnDisk = true
    private var requestTimeout: TimeInterval = 20
    private var retries = 1
    private var rewritesArtwork = true

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            self.session = Self.makeSession(memoryMB: 24, diskMB: 128)
        }
        cache.countLimit = countLimit
    }

    private static func makeSession(memoryMB: Int, diskMB: Int) -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.urlCache = diskMB > 0
            ? URLCache(memoryCapacity: memoryMB * 1024 * 1024,
                       diskCapacity: diskMB * 1024 * 1024,
                       directory: nil)
            : nil
        configuration.requestCachePolicy = diskMB > 0 ? .returnCacheDataElseLoad : .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    /// Applies the viewer's cache limits. A change to memory/disk limits rebuilds
    /// the session (and drops the memory cache); a domain change re-points
    /// artwork and also drops the cache so the old host is never shown.
    func configure(host newHost: String,
                   countLimit newCount: Int,
                   memoryMB: Int,
                   diskMB: Int,
                   cacheOnDisk: Bool,
                   timeout: TimeInterval = 20,
                   retries: Int = 1,
                   rewriteArtwork: Bool = true) {
        let storageChanged = memoryMB != memoryMegabytes
            || diskMB != diskMegabytes
            || cacheOnDisk != cachesOnDisk
        let hostChanged = newHost != host
        host = newHost
        memoryMegabytes = max(1, memoryMB)
        diskMegabytes = max(0, diskMB)
        cachesOnDisk = cacheOnDisk
        countLimit = max(10, newCount)
        cache.countLimit = countLimit
        requestTimeout = max(5, timeout)
        self.retries = max(0, min(retries, 3))
        rewritesArtwork = rewriteArtwork

        if storageChanged {
            session.configuration.urlCache?.removeAllCachedResponses()
            session = Self.makeSession(memoryMB: memoryMegabytes,
                                       diskMB: cacheOnDisk ? diskMegabytes : 0)
        }
        if hostChanged { cache.removeAllObjects() }
    }

    func clear() {
        cache.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    func clearMemoryOnly() {
        cache.removeAllObjects()
    }

    func cachedImageCount() -> Int {
        // NSCache does not expose a count; the limit is the meaningful number.
        cache.countLimit
    }

    func image(for rawURL: URL) async -> AniImage? {
        let url = rewritesArtwork
            ? (DomainConfiguration.artwork(rawURL.absoluteString, host: host) ?? rawURL)
            : rawURL
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        guard let image = await download(url) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }

    private func download(_ url: URL) async -> AniImage? {
        var attempt = 0
        while true {
            var request = URLRequest(url: url)
            request.setValue(AniPlatform.userAgent, forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = requestTimeout
            if let (data, response) = try? await session.data(for: request),
               let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let image = AniImage(data: data) {
                return image
            }
            guard attempt < retries else { return nil }
            attempt += 1
        }
    }

    /// Warms the next screenful of artwork. Bounded, best-effort, and skipped
    /// when the viewer turned prefetching off.
    func prefetch(_ urls: [URL], limit: Int) {
        let targets = urls.prefix(max(0, limit))
        for url in targets {
            let resolved = rewritesArtwork
                ? (DomainConfiguration.artwork(url.absoluteString, host: host) ?? url)
                : url
            if cache.object(forKey: resolved as NSURL) != nil { continue }
            Task { _ = await image(for: url) }
        }
    }
}

/// Poster image with a neutral placeholder, so grids never jump when artwork loads.
struct PosterImage: View {
    let url: URL?
    var aspectRatio: CGFloat = 2.0 / 3.0
    var cornerRadius: CGFloat = 12
    var showsBorder = true
    var showsShadow = false

    @State private var image: AniImage?

    var body: some View {
        // `Color.clear` owns the layout. A resizable image reports its intrinsic
        // size as its ideal size, so using one as the sizer lets artwork escape
        // fixed-width frames in rows and overlays.
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                if let image {
                    Image(aniImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    LinearGradient(colors: [Color.aniSurfaceRaised, Color.aniSurface],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)
                        .overlay {
                            Image(systemName: "sparkles.tv")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                if showsBorder {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.aniHairline.opacity(0.7), lineWidth: 0.5)
                }
            }
            .shadow(color: showsShadow ? .black.opacity(0.35) : .clear, radius: 12, y: 6)
            .task(id: url) {
                guard let url else { image = nil; return }
                if let cached = await PosterLoader.shared.image(for: url) {
                    image = cached
                }
            }
            .accessibilityHidden(true)
    }
}
