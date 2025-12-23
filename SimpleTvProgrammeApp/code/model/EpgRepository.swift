//
//  ChannelsRepository.swift
//  SimpleTvProgrammeApp
//
//  Created by Paweł Czerwiński on 26/12/2025.
//

import Combine
import Foundation


@MainActor
final class EpgRepository: ModelRepository {
    private let osLayer: OsLayer
    private let apiService: ApiService
    private let onError: (ApiService.DefaultError) -> Void
    
    
    let isDownloadingChannels = CurrentValueSubject<Bool, Never>(false)
    let availableChannels = CurrentValueSubject<[TvChannel], Never>([])
    private var requestId: Int64 = 0
    private var channelsValidity = DataValidity(minimalCacheAge: .days(1.0))
    
    let didDownloadCurrentEpg = CurrentValueSubject<Bool, Never>(false)
    let isDownloadingCurrentEpg = CurrentValueSubject<Bool, Never>(false)
    private var currentEpg: [ApiService.TvChannel.Id: [TvProgramme]] = [:]
    private var currentEpgValidity = DataValidity(minimalCacheAge: 0.0)
    private var currentEpgSince: TimeInterval = 0.0
    private var currentEpgTill: TimeInterval = 0.0
    
    
    init(
        osLayer: OsLayer,
        apiService: ApiService,
        onError: @escaping @MainActor (ApiService.DefaultError) -> Void
    ) {
        self.osLayer = osLayer
        self.apiService = apiService
        self.onError = onError
    }
    
    private func invalidate() {
        requestId += 1
        channelsValidity.reset()
        isDownloadingChannels.value = false
        availableChannels.value = []
        
        didDownloadCurrentEpg.value = false
        isDownloadingCurrentEpg.value = false
        currentEpg.removeAll(keepingCapacity: true)
        currentEpgValidity.reset()
        currentEpgSince = 0.0
        currentEpgTill = 0.0
    }
    
    
    // MARK: Channel
    
    final class TvChannel {
        let apiChannel: ApiService.TvChannel
        let currentProgramme = CurrentValueSubject<TvProgramme?, Never>(nil)
        
        init(apiChannel: ApiService.TvChannel) {
            self.apiChannel = apiChannel
        }
    }
    
    // MARK: Programme
    
    final class TvProgramme {
        let apiProgramme: ApiService.TvProgramme
        let progress: CurrentValueSubject<Progress, Never>
        
        init(apiProgramme: ApiService.TvProgramme, currentTime: TimeInterval) {
            self.apiProgramme = apiProgramme
            self.progress = CurrentValueSubject(Progress.calculate(programme: apiProgramme, currentTime: currentTime))
        }
        
        func isInProgress(currentTime: TimeInterval) -> Bool {
            return apiProgramme.since <= currentTime && currentTime < apiProgramme.till
        }
        
        
        enum Progress {
            case past
            case progress(value: Double)
            case future
            
            static func calculate(programme: ApiService.TvProgramme, currentTime: TimeInterval) -> Progress {
                guard currentTime >= programme.since  else { return .past }
                guard currentTime < programme.till else { return .future }
                guard programme.since < programme.till else { return .progress(value: 1.0)}
                return .progress(value: (currentTime - programme.since) / (programme.till - programme.since))
            }
        }
    }
    
    // MARK: ModelRepository
    
    private func setChannels(channels: [ApiService.TvChannel]) {
        availableChannels.value = channels.map { TvChannel(apiChannel: $0) }
        updateCurrentEpg(currentTime: osLayer.currentDate().timeIntervalSince1970)
    }
    
    private func updateCurrentEpg(currentTime: TimeInterval) {
        for channel in availableChannels.value {
            if let currentProgramme = channel.currentProgramme.value {
                currentProgramme.progress.value = TvProgramme.Progress.calculate(programme: currentProgramme.apiProgramme, currentTime: currentTime)
            }
            if channel.currentProgramme.value?.isInProgress(currentTime: currentTime) == true {
                continue
            }
            channel.currentProgramme.value = currentEpg[channel.apiChannel.uuid]?.first(
                where: {
                    $0.isInProgress(currentTime: currentTime)
                }
            )
            if let currentProgramme = channel.currentProgramme.value {
                currentProgramme.progress.value = TvProgramme.Progress.calculate(programme: currentProgramme.apiProgramme, currentTime: currentTime)
            }
        }
    }
    
    private func downloadChannelsIfNeeded(currentTime requestStartTime: TimeInterval) {
        if isDownloadingChannels.value { return }
        if channelsValidity.validUntil > requestStartTime { return }
        isDownloadingChannels.value = true
        let requestId = self.requestId
        Task {
            let response = await self.apiService.products_channel()
            await MainActor.run {
                if requestId != self.requestId { return }
                switch response {
                case .success(let response, let cacheAge):
                    self.setChannels(channels: response)
                    self.channelsValidity.markSuccess(referenceTime: requestStartTime, cacheAge: cacheAge)
                case .connectionError:
                    self.channelsValidity.markConnectionError(referenceTime: requestStartTime)
                case .serverError(let error):
                    self.onError(error)
                    return
                case .unexpectedError:
                    self.channelsValidity.markServerError(referenceTime: requestStartTime)
                }
                self.isDownloadingChannels.value = false
            }
        }
    }
    
    private func setCurrentEpgResponse(
        epg: [(channelId: ApiService.TvChannel.Id, programmes: [ApiService.TvProgramme])],
        blockStart: TimeInterval,
        blockEnd: TimeInterval
    ) {
        
        func merge(_ programmes1: [TvProgramme], _ programmes2: [TvProgramme]) -> [TvProgramme] {
            var result = [TvProgramme]()
            var i = 0, j = 0
            while i < programmes1.count && j < programmes2.count {
                guard blockEnd >= programmes1[i].apiProgramme.since && programmes1[i].apiProgramme.till >= blockStart else {
                    i += 1
                    continue
                }
                guard blockEnd >= programmes2[j].apiProgramme.since && programmes2[j].apiProgramme.till >= blockStart else {
                    j += 1
                    continue
                }
                if (programmes1[i].apiProgramme.since < programmes2[j].apiProgramme.since) {
                    result.append(programmes1[i])
                    i += 1
                } else {
                    result.append(programmes2[j])
                    j += 1
                }
            }
            while i < programmes1.count {
                guard blockEnd >= programmes1[i].apiProgramme.since && programmes1[i].apiProgramme.till >= blockStart else {
                    i += 1
                    continue
                }
                result.append(programmes1[i])
                i += 1
            }
            while j < programmes2.count {
                guard blockEnd >= programmes2[j].apiProgramme.since && programmes2[j].apiProgramme.till >= blockStart else {
                    j += 1
                    continue
                }
                result.append(programmes2[j])
                j += 1
            }
            return result
        }
        let currentTime = osLayer.currentDate().timeIntervalSince1970
        for (channelId, programmes) in epg {
            let programmes = programmes.map { TvProgramme(apiProgramme: $0, currentTime: currentTime)}
            currentEpg[channelId] = merge(currentEpg[channelId] ?? [], programmes)
        }
    }
    
    
    private func downloadCurrentEpgIfNeeded(currentTime requestStartTime: TimeInterval) {
        // We download 2h of EPG for each channel.
        // In order to utilize server cache we adjust blocks to time 0
        
        if isDownloadingCurrentEpg.value { return }
        if currentEpgValidity.validUntil > requestStartTime { return }
        
        
        
        let blockDuration: TimeInterval = .hours(2.0)
        let currentTimeBlockStart = requestStartTime.roundDownToMultiplicationOf(blockDuration)
        let sinceToDownload: TimeInterval
        let downloadedSince: TimeInterval
        if (currentEpgSince <= requestStartTime && requestStartTime < currentEpgTill) {
            if requestStartTime >= currentEpgTill - .minutes(1.0) {
                // prefetch next block
                downloadedSince = currentTimeBlockStart
                sinceToDownload = currentTimeBlockStart + blockDuration
            } else {
                return
            }
        } else {
            downloadedSince = currentTimeBlockStart
            sinceToDownload = currentTimeBlockStart
        }
        
        self.isDownloadingCurrentEpg.value = true
        let requestId = self.requestId
        Task {
            let response = await self.apiService.epg(start: sinceToDownload, end: sinceToDownload + blockDuration, channelId: nil)
            await MainActor.run {
                if requestId != self.requestId { return }
                switch response {
                case .success(let response, _):
                    self.setCurrentEpgResponse(epg: response, blockStart: downloadedSince, blockEnd: sinceToDownload + blockDuration)
                    // We use `channelsValidity` only for error delay
                    self.currentEpgValidity.reset()
                    currentEpgSince = downloadedSince
                    currentEpgTill = sinceToDownload + blockDuration
                    self.didDownloadCurrentEpg.value = true
                case .connectionError:
                    self.currentEpgValidity.markConnectionError(referenceTime: requestStartTime)
                case .serverError(let error):
                    self.onError(error)
                    return
                case .unexpectedError:
                    self.currentEpgValidity.markServerError(referenceTime: requestStartTime)
                }
                self.isDownloadingCurrentEpg.value = false
            }
        }
    }
    
    
    func _onRefreshTick(currentTime: TimeInterval) {
        downloadChannelsIfNeeded(currentTime: currentTime)
        downloadCurrentEpgIfNeeded(currentTime: currentTime)
        updateCurrentEpg(currentTime: currentTime)
    }
    
    func _onUserLoggedOut() {
        invalidate()
    }
    
    func _onUserLoggedIn() {
        invalidate()
    }
}

fileprivate extension TimeInterval {
    func roundDownToMultiplicationOf(_ base: TimeInterval) -> TimeInterval {
        return floor(self / base) * base
    }
}
