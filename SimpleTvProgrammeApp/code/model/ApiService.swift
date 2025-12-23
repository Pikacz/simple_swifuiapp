// Here is almost all communication with backend happens
// (expect images that you find in ImagesRepository)

import Foundation


nonisolated fileprivate let jsonDecoder = JSONDecoder()


nonisolated final class ApiService: @unchecked Sendable {
    nonisolated private let osLayer: OsLayer
    private let imagesRepository: ServerImagesRepository
    
    private let urlSession: URLSession
    private let platformName: String = "IOS"
        
    let baseUrl: String = "https://api.tvsmart.pl"
    @MainActor
    var system: String = "pureott"
    @MainActor
    var token: String?
    
    init(
        osLayer: OsLayer,
        imagesRepository: ServerImagesRepository
    ) {
        self.osLayer = osLayer
        self.imagesRepository = imagesRepository
        self.urlSession = {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            return osLayer.createUrlSession(configuration)
        }()
    }
    
    // MARK: - epg/ -
    
    nonisolated struct TvProgramme {
        typealias Id = String
        
        var uuid: Id
        var title: String?
        var category: String?
        var since: TimeInterval
        var till: TimeInterval
        
        var cover: ServerImagesRepository.ServerImage?
        // Note that it would make more sense if `slides` was property of TvChannel
        // not TvProgramme but backend have different priorities
        var slides: ServerImagesRepository.ServerImage?
        
        init(
            uuid: Id,
            title: String?,
            category: String?,
            since: TimeInterval,
            till: TimeInterval,
            cover: ServerImagesRepository.ServerImage?,
            slides: ServerImagesRepository.ServerImage?
        ) {
            self.uuid = uuid
            self.title = title
            self.category = category
            self.since = since
            self.till = till
            self.cover = cover
            self.slides = slides
        }
        
        fileprivate init(
            raw: EpgResponseElement.Programme,
            imagesContext: ServerImagesRepository.Context
        ) {
            self.uuid = raw.uuid
            self.title = raw.title
            self.category = raw.category
            self.since = raw.since_timestamp
            self.till = raw.till_timestamp
            self.cover = raw.images?.cover?.first.map { coverImage in
                imagesContext.getStaticImage(coverImage.url)
            }
            self.slides = raw.images?.slides.first.map { coverImage in
                imagesContext.getSlides(coverImage.url)
            }
        }
    }
    
    fileprivate nonisolated struct EpgResponseElement: Codable, Sendable {
        var channel_uuid: TvChannel.Id
        var programs: [Programme]
        
        init(from decoder: any Decoder) throws {
            let container: KeyedDecodingContainer<ApiService.EpgResponseElement.CodingKeys> = try decoder.container(keyedBy: ApiService.EpgResponseElement.CodingKeys.self)
            self.channel_uuid = try container.decode(ApiService.TvChannel.Id.self, forKey: ApiService.EpgResponseElement.CodingKeys.channel_uuid)
            self.programs = try container.decode([ApiService.EpgResponseElement.Programme].self, forKey: ApiService.EpgResponseElement.CodingKeys.programs)
        }
        
        fileprivate nonisolated struct Programme: Codable, Sendable {
            var uuid: TvProgramme.Id
            var title: String?
            var category: String?
            var since_timestamp: TimeInterval
            var till_timestamp: TimeInterval
            var images: Images?
            
            nonisolated struct Images: Codable, Sendable {
                var cover: [Image]?
                var slides: [Image]
                
                nonisolated struct Image: Codable, Sendable {
                    var url: URL
                }
            }
        }
    }
    
    @MainActor
    func epg(
        start: TimeInterval,
        end: TimeInterval,
        channelId: TvChannel.Id?
    ) async -> ApiResult<[(channelId: TvChannel.Id, programmes: [TvProgramme])], DefaultError> {
        var urlComponents = URLComponents(string: baseUrl + "/epg")!
        urlComponents.queryItems = [
            URLQueryItem(name: "platform", value: platformName),
            URLQueryItem(name: "system", value: system),
            URLQueryItem(name: "startTimestamp", value: "\(Int(start))"),
            URLQueryItem(name: "endTimestamp", value: "\(Int(end))"),
        ]
        if let channelId {
            urlComponents.queryItems!.append(URLQueryItem(name: "channelUuid", value: channelId))
        }
        var request = URLRequest(url: urlComponents.url!)
        if let token = token {
            request.setValue(token, forHTTPHeaderField: "Authorization")
        }
        return await performRequest(request: request) { (rawResponse: [EpgResponseElement]) in
            return self.imagesRepository.withContext { imagesContext in
                return rawResponse.map {
                    (
                        channelId: $0.channel_uuid,
                        programmes: $0.programs.map { TvProgramme(raw: $0, imagesContext: imagesContext) }
                    )
                }
            }
        }
    }
    
    
    // MARK: - products/ -
    
    // MARK: products/channel
    
    nonisolated struct TvChannel {
        typealias Id = String
        
        var uuid: Id
        var title: String
        var available_in: Set<String>
        var logo: ServerImagesRepository.ServerImage?
        
        init(
            uuid: Id,
            title: String,
            available_in: Set<String>,
            logo: ServerImagesRepository.ServerImage?
        ) {
            self.uuid = uuid
            self.title = title
            self.available_in = available_in
            self.logo = logo
        }
        
        fileprivate init(
            raw: ProductsChannelResponse.RawTvChannel,
            imagesContext: ServerImagesRepository.Context
        ) {
            self.uuid = raw.uuid
            self.title = raw.title
            self.available_in = raw.available_in ?? []
            if let logo = raw.images.logo.first {
                self.logo = imagesContext.getChannelLogo(logo.url)
            } else {
                diagnosticsNonFatalError(
                    message: "Server did not return logo for channel \(raw.title) (\(raw.uuid))",
                    crashOnDebug: false
                )
                self.logo = nil
            }
        }
    }
    
    fileprivate nonisolated struct ProductsChannelResponse: Codable, Sendable {
        var data: [RawTvChannel]
        var total: Int
        
        nonisolated struct RawTvChannel: Codable, Sendable {
            var uuid: TvChannel.Id
            var title: String
            var available_in: Set<String>?
            var images: Images
            
            nonisolated struct Images: Codable, Sendable {
                var logo: [Image]
                
                nonisolated struct Image: Codable, Sendable {
                    var url: URL
                }
            }
        }
    }
    
    @MainActor
    func products_channel() async -> ApiResult<[TvChannel], DefaultError> {
        var urlComponents = URLComponents(string: baseUrl + "/products/channel")!
        urlComponents.queryItems = [
            URLQueryItem(name: "platform", value: platformName),
            URLQueryItem(name: "system", value: system),
            URLQueryItem(name: "offset", value: "0"),
            URLQueryItem(name: "limit", value: "500"),
        ]
        var request = URLRequest(url: urlComponents.url!)
        if let token = token {
            request.setValue(token, forHTTPHeaderField: "Authorization")
        }
        
        return await performRequest(request: request) { (rawResponse: ProductsChannelResponse) -> [TvChannel] in
            if (rawResponse.data.count < rawResponse.total) {
                diagnosticsNonFatalError(
                    message: "/products/channel should return \(rawResponse.total) yet returned \(rawResponse.data.count)",
                    crashOnDebug: true
                )
            }
            return self.imagesRepository.withContext { imagesContext in
                return rawResponse.data.map { rawTvChannel in
                    TvChannel(raw: rawTvChannel, imagesContext: imagesContext)
                }
            }
        }
    }
    
    // MARK: - Raw request -
    
    fileprivate func performRequest<SuccessT, TemporaryType: Decodable & Sendable>(
        request: URLRequest,
        mapResponse: @escaping @Sendable (TemporaryType) -> SuccessT,
    ) async -> ApiResult<SuccessT, DefaultError> {
        return await performRequestRaw(
            request: request,
            parser: { data in
                return mapResponse(try jsonDecoder.decode(TemporaryType.self, from: data))
            },
            errorParser: { data in
                return DefaultError.from(rawData: data)
            }
        )
    }
    
    fileprivate func performRequest<SuccessT, TemporaryType: Decodable & Sendable, ErrorT>(
        request: URLRequest,
        mapResponse: @escaping @Sendable (TemporaryType) -> SuccessT,
        errorParser: @escaping @Sendable (Data) -> ErrorT?
    ) async -> ApiResult<SuccessT, ErrorT> {
        return await performRequestRaw(
            request: request,
            parser: { data in
                return mapResponse(try jsonDecoder.decode(TemporaryType.self, from: data))
            },
            errorParser: errorParser
        )
    }
    
    fileprivate func performRequest<SuccessT: Decodable & Sendable>(
        request: URLRequest,
    ) async -> ApiResult<SuccessT, DefaultError> {
        return await performRequestRaw(
            request: request,
            parser: { data in
                return try jsonDecoder.decode(SuccessT.self, from: data)
            },
            errorParser: { data in
                return DefaultError.from(rawData: data)
            }
        )
    }
    
    
    fileprivate func performRequest<SuccessT: Decodable & Sendable, ErrorT>(
        request: URLRequest,
        errorParser: @escaping @Sendable (Data) -> ErrorT?
    ) async -> ApiResult<SuccessT, ErrorT> {
        return await performRequestRaw(
            request: request,
            parser: { data in
                return try jsonDecoder.decode(SuccessT.self, from: data)
            },
            errorParser: errorParser
        )
    }
    
    fileprivate func performRequestRaw<SuccessT, ErrorT>(
        request: URLRequest,
        parser: @escaping @Sendable (Data) throws -> SuccessT,
        errorParser: @escaping @Sendable (Data) -> ErrorT?
    ) async -> ApiResult<SuccessT, ErrorT> {
        let url = request.url?.absoluteString ?? "---"
        
        let rawData: Data
        let urlResponse: URLResponse
        let downloadStart = osLayer.machAbsoluteTime()
        do {
            (rawData, urlResponse) = try await urlSession.data(for: request)
        } catch {
            // TODO: Better representation of connection errors?
            diagnosticsBreadcrumb(
                message: "Download failed",
                parameters: [
                    "url": url,
                    "error": "\(error)"
                ]
            )
            return .connectionError
        }
        let downloadEnded = osLayer.machAbsoluteTime()
        let downloadNanoseconds = osLayer.machAbsoluteTimeToNanoseconds(diff: downloadEnded - downloadStart)
        diagnosticsBreadcrumb(
            message: "Download succeeded",
            parameters: [
                "url": url,
                "duration_nanoseconds": "\(downloadNanoseconds)"
            ]
        )
        if (downloadNanoseconds > 800_000_000) {
            diagnosticsNonFatalError(
                message: "Download took more than 0.8s!",
                parameters: [
                    "url": url,
                    "duration_nanoseconds": "\(downloadNanoseconds)"
                ],
                crashOnDebug: false
            )
        }
        return await performOnBackground {
            
            
            if let error = errorParser(rawData) {
                return .serverError(error: error)
            }
            do {
                let parsingStarted = self.osLayer.machAbsoluteTime()
                let response = try parser(rawData)
                let parsingEnded = self.osLayer.machAbsoluteTime()
                
                let cacheMaxAge: TimeInterval = {
                    guard let httpResponse = urlResponse as? HTTPURLResponse,
                          let maxAgeString = httpResponse.value(forHTTPHeaderField: "max-age"),
                          let maxAgeInt = Int(maxAgeString)
                    else { return 0.0 }
                    return TimeInterval(maxAgeInt)
                }()
                
                let parsingNanoseconds = self.osLayer.machAbsoluteTimeToNanoseconds(diff: parsingEnded - parsingStarted)
                
                diagnosticsBreadcrumb(
                    message: "Parsing succeeded",
                    parameters: [
                        "url": url,
                        "duration_nanoseconds": "\(parsingNanoseconds)"
                    ]
                )
                if (parsingNanoseconds > 5_000_000) {
                    diagnosticsNonFatalError(
                        message: "Parsing took more than 5ms",
                        parameters: [
                            "url": url,
                            "duration_nanoseconds": "\(parsingNanoseconds)"
                        ],
                        crashOnDebug: false
                    )
                }
                
                
                return .success(response: response, cacheAge: cacheMaxAge)
            } catch {
                // TODO: Better representation of parsing errors?
                print("Response:\n \(String(data: rawData, encoding: .utf8) ?? rawData.base64EncodedString())")
                
                
                diagnosticsNonFatalError(
                    message: "JSON parsing failed!",
                    parameters: [
                        "url": request.url?.absoluteString ?? "---",
                        "error": "\(error)",
                    ],
                    crashOnDebug: true
                )
                return .unexpectedError
            }
        }
    }
    
    // MARK: - Result -
    
    nonisolated fileprivate struct SeverErrorResponse: Codable, Sendable {
        var message: String
        var status: Int?
        var errorCode: String?
        
        nonisolated func isUnauthenticated() -> Bool {
            if errorCode == "SUBSCRIBER_UNAUTHORIZED" {
                return true
            }
            
            if errorCode == "" && status == 401 {
                return true
            }
            
            #if !DEBUG
            if errorCode == null && status == 401 {
                // In this case server returns "Bearer token required"
                return true
            }
            #endif
            return true
        }
    }
    
    enum DefaultError {
        case unauthenticated
        
        nonisolated fileprivate static func from(rawData: Data) -> Self? {
            do {
                let error = try jsonDecoder.decode(
                    SeverErrorResponse.self, from: rawData
                )
                if error.isUnauthenticated() {
                    return .unauthenticated
                }
                return nil
            } catch {
                return nil
            }
        }
    }
    
    enum ApiResult<SuccessT: Sendable, ErrorT: Sendable>: Sendable {
        case success(response: SuccessT, cacheAge: TimeInterval)
        case connectionError
        case serverError(error: ErrorT)
        case unexpectedError
        
        func mapSuccess<SuccessT2>(_ transform: (SuccessT) -> SuccessT2) -> ApiResult<SuccessT2, ErrorT> {
            switch self {
            case .success(response: let response, cacheAge: let cacheAge):
                return .success(response: transform(response), cacheAge: cacheAge)
            case .connectionError:
                return .connectionError
            case .serverError(error: let error):
                return .serverError(error: error)
            case .unexpectedError:
                return .unexpectedError
            }
        }
    }
}
