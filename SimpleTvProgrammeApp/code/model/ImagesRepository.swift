// Here is all you need to know about images downloaded from server.
// We have 3 types of server side images:
// * static        - some random image, maybe we would present it later
//                   but probably not
// * channel logos - tv channel logo, for sure we would present it again
//                   it should be aggressively cached
// * slides        - screenshot from live tv channel. Server creates screenshot
//                   each few seconds and provides it via the same URL address.
//                   It should be re-downloaded and only cached in memory
//
// ServerImagesRepository implements logic (download, caching, slides)
// ServerImageView - view that displays image

import Combine
import SwiftUI


// TODO: For some reason iOS is not caching all static images
// looks like .returnCacheDataElseLoad is not working correctly
// or URLSessionTaskDelegate logs invalid data

/// This View assumes that you would provide it sensible size constraints
/// Beside this limit it should behave exactly as `Image.resizable()`
struct ServerImageView<ImageView: View>: View {
    private let serverImage: ServerImagesRepository.ServerImage?
    private let imagePublisher: AnyPublisher<WeakReference<UIImage>, Never>
    private let presentImage: @MainActor (UIImage) -> ImageView
    @State private var uiImage: UIImage? = nil
    
    init(
        serverImage: ServerImagesRepository.ServerImage?,
        presentImage: @escaping @MainActor (UIImage) -> ImageView
    ) {
        self.serverImage = serverImage
        self.presentImage = presentImage
        self.uiImage = serverImage?.image
        self.imagePublisher = serverImage?.imagePublisher ?? CurrentValueSubject(WeakReference(value: nil)).eraseToAnyPublisher()
    }
    
    var body: some View {
        ZStack {
            if let uiImage {
                presentImage(uiImage)
            } else {
                Color.clear
            }
        }.onReceive(imagePublisher) { weakUIImage in
            self.uiImage = weakUIImage.value ?? uiImage
        }.onAppear {
            self.serverImage?.onAppear()
        }.onDisappear {
            self.serverImage?.onDisappear()
        }
        .id(ObjectIdentifier(serverImage))
    }
}


private nonisolated final class ChannelLogoUrlSession: Sendable {
    private let osLayer: OsLayer
    private let urlSession: URLSession
    private let cachesDirectory: URL?
    
    internal init(osLayer: OsLayer) {
        urlSession = {
            // Since URLSession cache is extremely unreiable we need to implement it manually
            let configuration = URLSessionConfiguration.default
            configuration.urlCache = nil
            configuration.requestCachePolicy = .returnCacheDataElseLoad
            return osLayer.createUrlSession(configuration)
        }()
        cachesDirectory = osLayer.fileManager()
            .urls(for: .cachesDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("channelLogos")
        if let cachesDirectory, !osLayer.fileManager().fileExists(atPath: cachesDirectory.absoluteString) {
            try! osLayer.fileManager().createDirectory(at: cachesDirectory, withIntermediateDirectories: true, attributes: nil)
        }
        
       
        
        self.osLayer = osLayer
    }
    
    private func fileUrl(for url: URL) -> URL? {
        guard let cachesDirectory else { return nil }
        let fileName = url.absoluteString
            .replacingOccurrences(of: "_", with: "_a_")
            .replacingOccurrences(of: ":", with: "_b_")
            .replacingOccurrences(of: "/", with: "_c_")
            .replacingOccurrences(of: ".", with: "_d_")
        
        return cachesDirectory
            .appendingPathComponent(fileName)
    }
    
    
    fileprivate func data(from url: URL) async -> ServerImagesRepository.ServerImage.DownloadResult {
        return await performOnBackground {
            
            
            if let fileUrl = self.fileUrl(for: url) {
                do {
                    let data = try Data(contentsOf: fileUrl)
                    if let image = UIImage(data: data) {
                        do {
                            try self.osLayer.fileManager().setAttributes(
                                [.modificationDate: self.osLayer.currentDate()], ofItemAtPath: fileUrl.path
                            )
                        } catch {
                            diagnosticsNonFatalError(
                                message: "Unable to update channel logo last use date",
                                parameters: ["error": "\(error)"],
                                crashOnDebug: true,
                            )
                        }
                        return .success(image: image)
                    } else {
                        diagnosticsNonFatalError(message: "Our channel logos cache did contain corrupted file!", crashOnDebug: true)
                        try? self.osLayer.fileManager().removeItem(at: fileUrl)
                    }
                } catch {}
            }
            do {
                let (data, _) = try await self.urlSession.data(from: url)
                if let image = UIImage(data: data) {
                    if let fileUrl = self.fileUrl(for: url) {
                        do {
                            try data.write(to: fileUrl, options: .atomic)
                        } catch {
                            diagnosticsNonFatalError(
                                message: "Unable to save channel logo on hard drive",
                                parameters: ["error": "\(error)"],
                                crashOnDebug: true,
                            )
                        }
                        
                    }
                    return .success(image: image)
                } else {
                    let response = String(data: data, encoding: .utf8) ?? data.base64EncodedString()
                    diagnosticsBreadcrumb(
                        message: "Server returned invalid image!",
                        parameters: [
                            "url": "\(url.absoluteString)",
                            "serverResponse": response
                        ]
                    )
                    return .notAnImage
                }
            } catch {
                return .downloadFailed
            }
        }
    }
}


nonisolated final class ServerImagesRepository: ModelRepository {
    private let osLayer: OsLayer
    private let staticImagesUrlSession: URLSession
    private let channelLogosUrlSession: ChannelLogoUrlSession
    private let slidesUrlSession: URLSession
    private nonisolated let allImagesLock = NSLock()
    private nonisolated var allImages: [URL: WeakReference<ServerImage>] = [:]
    
    // Cache for uiImages. Even if image is not presented on screen
    // we still cache it since it's likely to be reuesd
    private let uiImagesCache: NSCache<NSString, CachedImage> = {
        let imagesCache = NSCache<NSString, CachedImage>()
        imagesCache.countLimit = 30
        return imagesCache
    }()
    
    
    internal init(osLayer: OsLayer) {
        self.osLayer = osLayer
        slidesUrlSession = {
            let configuration = URLSessionConfiguration.default
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            return osLayer.createUrlSession(configuration)
        }()
        staticImagesUrlSession  = {
            let cache = URLCache(
                memoryCapacity: 50 * 1024 * 1024, //  ~50 MB
                diskCapacity: 200 * 1024 * 1024   // ~200 MB
            )
            let configuration = URLSessionConfiguration.default
            configuration.urlCache = cache
            configuration.requestCachePolicy = .returnCacheDataElseLoad
            return osLayer.createUrlSession(configuration)
        }()
        channelLogosUrlSession = ChannelLogoUrlSession(
            osLayer: osLayer
        )
    }
    
    struct Context {
        let getStaticImage: (_ url: URL) -> ServerImage
        let getChannelLogo: (_ url: URL) -> ServerImage
        let getSlides: (_ url: URL) -> ServerImage
    }
    
    func withContext<T>(
        _ function: (Context) -> T
    ) -> T {
        allImagesLock.lock()
        
        let context = Context(
            getStaticImage: { [weak uiImagesCache] imageUrl in
                return self.getImage(
                    url: imageUrl,
                    create: {
                        return ServerImage(
                            osLayer: self.osLayer,
                            variant: .staticImage,
                            url: imageUrl,
                            imagesCache: uiImagesCache,
                            downloadFunction: Self.getDownloadFunction(urlSession: self.staticImagesUrlSession, url: imageUrl)
                        )
                    }
                )
            },
            getChannelLogo: { [weak uiImagesCache, channelLogosUrlSession] channelLogoUrl in
                return self.getImage(
                    url: channelLogoUrl,
                    create: {
                        return ServerImage(
                            osLayer: self.osLayer,
                            variant: .staticImage,
                            url: channelLogoUrl,
                            imagesCache: uiImagesCache,
                            downloadFunction: { await channelLogosUrlSession.data(from: channelLogoUrl) }
                        )
                    }
                )
            },
            getSlides: { [weak uiImagesCache] slidesUrl in
                return self.getImage(
                    url: slidesUrl,
                    create: {
                        return ServerImage(
                            osLayer: self.osLayer,
                            variant: .slides,
                            url: slidesUrl,
                            imagesCache: uiImagesCache,
                            downloadFunction: Self.getDownloadFunction(urlSession: self.slidesUrlSession, url: slidesUrl)
                        )
                    }
                )
            }
        )
        let result = function(context)
        allImagesLock.unlock()
        return result
    }
    
    private static func getDownloadFunction(urlSession: URLSession, url: URL) -> (@Sendable () async -> ServerImage.DownloadResult) {
        return { [urlSession, url] in
            let rawData: Data
            do {
                (rawData, _) = try await urlSession.data(from: url)
            } catch {
                diagnosticsBreadcrumb(
                    message: "Download failed!",
                    parameters: [
                        "error": "\(error)",
                        "url": "\(url.absoluteString)"
                    ]
                )
                return .downloadFailed
            }
            return await performOnBackground {
                if let image = UIImage(data: rawData) {
                    return .success(image: image)
                } else {
                    
                    let response = String(data: rawData, encoding: .utf8) ?? rawData.base64EncodedString()
                    
                    diagnosticsBreadcrumb(
                        message: "Server returned invalid image!",
                        parameters: [
                            "url": "\(url.absoluteString)",
                            "serverResponse": response
                        ]
                    )
                    return .notAnImage
                }
            }
        }
    }
    
    private func getImage(url: URL, create: () -> ServerImage) -> ServerImage {
        let result: ServerImage
        if let existing = allImages[url]?.value {
            result = existing
        } else {
            result = create()
            allImages[url] = WeakReference(value: result)
        }
        return result
    }
    
    final class ServerImage: @unchecked Sendable {
    
        fileprivate private(set) var image: UIImage? {
            didSet {
                if (image !== imageSubject.value.value) {
                    imageSubject.value = WeakReference(value: image)
                }
            }
        }
        private var didSuccessfullyDownload: Bool = false
        fileprivate let imagePublisher: AnyPublisher<WeakReference<UIImage>, Never>
        
        private let osLayer: OsLayer
        private let imageSubject: CurrentValueSubject<WeakReference<UIImage>, Never> = CurrentValueSubject<WeakReference<UIImage>, Never>(WeakReference(value: nil))
        fileprivate var visibilityCount: Int = 0
        private var isDownloading: Bool = false
        private let variant: Variant
        private let downloadFunction: @Sendable () async -> DownloadResult
        private var validity = DataValidity()
        private let cacheKey: NSString
        private weak var imagesCache: NSCache<NSString, CachedImage>?
        
        fileprivate enum DownloadResult {
            case success(image: UIImage)
            case downloadFailed
            case notAnImage
        }
        
        fileprivate enum Variant {
            case slides
            case staticImage
            
            var validity: TimeInterval {
                switch self {
                case .slides: return TimeInterval(10.0)
                case .staticImage: return TimeInterval.infinity
                }
            }
        }
        
        
        nonisolated fileprivate init(
            osLayer: OsLayer,
            variant: Variant,
            url: URL,
            imagesCache: NSCache<NSString, CachedImage>?,
            downloadFunction: @escaping @Sendable () async -> DownloadResult,
        ) {
            self.osLayer = osLayer
            self.imagePublisher = imageSubject.eraseToAnyPublisher()
            self.variant = variant
            self.cacheKey = url.absoluteString as NSString
            self.imagesCache = imagesCache
            self.downloadFunction = downloadFunction
        }
        
        
        @MainActor
        fileprivate func onAppear() {
            visibilityCount += 1
            if let existing = imagesCache?.object(forKey: cacheKey) {
                imagesCache?.setObject(existing, forKey: cacheKey)
            }
            
            if (visibilityCount == 1) {
                onRefresh(currentTime: osLayer.currentDate().timeIntervalSince1970)
            }
        }
        
        @MainActor
        fileprivate func onDisappear() {
            visibilityCount -= 1
            if visibilityCount == 0 {
                image = nil
            }
        }
        
        @MainActor
        fileprivate func onRefresh(currentTime: TimeInterval) {
            guard visibilityCount > 0 else { return }
            
            if image == nil {
                let cached = imagesCache?.object(forKey: cacheKey)
                image = cached?.image
                
            }
            
            if ((image == nil && !didSuccessfullyDownload) || image != nil) && validity.validUntil > currentTime {
                return
            }
            
            guard !isDownloading else { return }
            isDownloading = true
            
            Task {
                let result = await self.downloadFunction()
                await MainActor.run {
                    switch result {
                    case .success(image: let image):
                        self.image = image
                        didSuccessfullyDownload = true
                        imagesCache?.setObject(CachedImage(downloadedAt: currentTime, image: image), forKey: cacheKey)
                        self.validity.markSuccess(referenceTime: currentTime, cacheAge: self.variant.validity)
                    case .downloadFailed:
                        didSuccessfullyDownload = false
                        self.validity.markConnectionError(referenceTime: currentTime)
                    case .notAnImage:
                        didSuccessfullyDownload = true
                        self.validity.markServerError(referenceTime: currentTime)
                    }
                    self.isDownloading = false
                }
            }
        }
    }
    
    // MARK: ModelRepository
    
    @MainActor
    func _onRefreshTick(currentTime: TimeInterval) {
        if allImagesLock.try() {
            var toClear: [URL] = []
            for (url, image) in allImages {
                if let image = image.value {
                    image.onRefresh(currentTime: currentTime)
                } else {
                    toClear.append(url)
                }
            }
            for url in toClear {
                allImages.removeValue(forKey: url)
            }
            allImagesLock.unlock()
        }
    }
    
    @MainActor
    func _onUserLoggedOut() {}
    
    @MainActor
    func _onUserLoggedIn() {}
}

fileprivate class CachedImage {
    let downloadedAt: TimeInterval
    let image: UIImage
    
    init(downloadedAt: TimeInterval, image: UIImage) {
        self.downloadedAt = downloadedAt
        self.image = image
    }
}

#if DEBUG
#Preview("Static image") {
    ServerImageView(
        serverImage: previewStaticImage(
            url: "https://tvo-8-5.e.blueonline.tv/scale/tvsmart/assets/backoffice/live/imported/34001/epg_images/1915847826_d3a4d394e8654aee87be5b53f03421f6?srcmode=4&srcw=720&srch=576&dstw=720&dsth=576&type=1&quality=80"
        )
    ) {
        Image(uiImage: $0)
            .resizable()
            .scaledToFit()
    }
        .aspectRatio(CGFloat(16.0) / CGFloat(9.0), contentMode: .fit)
        .frame(maxWidth: .infinity)
}

#Preview("Channel logo") {
    ServerImageView(
        serverImage: previewChannelLogo(
            url: "https://lh3.googleusercontent.com/dsd9yje_MBnEYHGYNnPLRNQFSvtwHQPSMuD_rUMVQtW16-Yxq2hML5_xQSjaKKHZEyp4rduWx7EPsj7jgB1oF5P3qdiMZqY-EZfuQXVPaTDC1lT5EMo"
        )
    ) {
        Image(uiImage: $0)
            .resizable()
            .scaledToFit()
    }
        .aspectRatio(CGFloat(16.0) / CGFloat(9.0), contentMode: .fit)
        .frame(maxWidth: .infinity)
}

#Preview("Slides") {
    ServerImageView(
        serverImage: previewSlides(
            url: "https://r.e.blueonline.tv/slide/tvsmart/assets/prod/live/thumbnails/10113?dstw=720&dsth=576&quality=80"
        )
    ) {
        Image(uiImage: $0)
            .resizable()
            .scaledToFit()
    }
        .aspectRatio(CGFloat(16.0) / CGFloat(9.0), contentMode: .fit)
        .frame(maxWidth: .infinity)
}
#endif
