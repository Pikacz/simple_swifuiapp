import Combine
import SwiftUI
import UIKit


final class MainScreenViewController: UIHostingController<MainScreen> {
    init(
        model: AppModel
    ) {
        super.init(
            rootView: MainScreen(
                model: model
            )
        )
    }
    
    @MainActor @preconcurrency required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("I do not support Storyboards")
    }
    
    
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Strona główna"
    }
}


struct MainScreen: View {
    private let model: AppModel
    
    @State private var allChannels: [EpgRepository.TvChannel]
    @State private var isLoading: Bool
    

    fileprivate init(
        model: AppModel
    ) {
        self.model = model
        self.allChannels = model.epg.availableChannels.value
        self.isLoading = !model.epg.didDownloadCurrentEpg.value && model.epg.isDownloadingCurrentEpg.value && model.epg.availableChannels.value.isEmpty
    }
    
    
    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: AppColor.hexFFFFFF))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0.0) {
                        ForEach(allChannels, id: \.apiChannel.uuid) { channel in
                            Button {
                                print("TODO: navigate to channel \(channel.apiChannel.uuid)")
                            } label: {
                                TvChannelCell(channel: channel, timeFormatter: model.timeFormatter)
                            }
                            .padding(EdgeInsets(top: 8.0, leading: 16.0, bottom: 16.0, trailing: 8.0))
                        }
                    }
                }
            }
        }
        .background(AppColor.hex020215)
        .background(AppColor.hex020215)
        .onReceive(model.epg.availableChannels) {
            self.allChannels = $0
            self.isLoading = !model.epg.didDownloadCurrentEpg.value && model.epg.isDownloadingCurrentEpg.value && $0.isEmpty
        }
        .onReceive(model.epg.didDownloadCurrentEpg) {
            self.isLoading = !$0 && model.epg.isDownloadingCurrentEpg.value && model.epg.availableChannels.value.isEmpty
        }
        .onReceive(model.epg.isDownloadingCurrentEpg) {
            self.isLoading = !model.epg.didDownloadCurrentEpg.value && $0 && model.epg.availableChannels.value.isEmpty
        }
        
    }
}


private struct TvChannelCell: View {
    private let channel: EpgRepository.TvChannel
    @State private var currentProgramme: EpgRepository.TvProgramme?
    @State private var currentProgrammeProgress: EpgRepository.TvProgramme.Progress?
    private let timeFormatter: TimeFormatter
    
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverActive
    
    
    init(
        channel: EpgRepository.TvChannel,
        timeFormatter: TimeFormatter
    ) {
        self.channel = channel
        self.currentProgramme = channel.currentProgramme.value
        self.timeFormatter = timeFormatter
        self.currentProgrammeProgress = currentProgramme?.progress.value
        
    }
    
    var body: some View {
        return VStack(spacing: 0.0) {
            ProgrammeImageView(
                image: currentProgramme?.apiProgramme.cover ?? currentProgramme?.apiProgramme.slides,
                withProgressOverlay: currentProgrammeProgress
            )
            
            Color.clear.frame(height: 8.0)
            HStack(spacing: 0.0) {
                let accessibilityLogoScalling = min(dynamicTypeSize.scaleFactor, 1.2)
                ServerImageView(serverImage: channel.apiChannel.logo) {
                    Image(uiImage: $0)
                        .resizable()
                        .scaledToFit()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(width: 32.0 * accessibilityLogoScalling, height: 32.0 * accessibilityLogoScalling)
                
                Color.clear.frame(width: 8.0)
                
                VStack(alignment: .leading, spacing: 0.0) {
                    let (titleText, subtitleComponents) = { () -> (String, [String]) in
                        if let currentProgramme = currentProgramme {
                            let titleText = currentProgramme.apiProgramme.title ?? ""
                            let timeText = "\(timeFormatter.formatHourMinute(time: currentProgramme.apiProgramme.since)) - \(timeFormatter.formatHourMinute(time: currentProgramme.apiProgramme.till))"
                            let subtitleComponents: [String]
                            
                            if let category = currentProgramme.apiProgramme.category {
                                subtitleComponents = [timeText, "∙", category]
                            } else {
                                subtitleComponents = [timeText]
                            }
                            return (
                                titleText,
                                subtitleComponents
                            )
                        } else {
                            return ("", [])
                        }
                    }()
                    
                    let titleFont = Font.system(size: 16 * dynamicTypeSize.scaleFactor, weight: .semibold)
                    Text(titleText)
                        .forceLinesNumber(1, iOS15fontFallback: titleFont)
                        .font(titleFont)
                        .foregroundColor(AppColor.hexFFFFFF)
                    
                    
                    let subtitleFont = Font.system(size: 10 * dynamicTypeSize.scaleFactor, weight: .semibold)
                    
                    if subtitleComponents.count > 0 {
                        HStack(spacing: 4.0) {
                            AppImage.ic_clok
                                .resizable()
                                .scaledToFit()
                                .frame(width: 12.0 * dynamicTypeSize.scaleFactor,)
                                
                            ForEach(subtitleComponents, id: \.self) {
                                Text($0)
                                    .forceLinesNumber(1, iOS15fontFallback: subtitleFont)
                                    .font(subtitleFont)
                                    .foregroundColor(AppColor.hexD8D8DF)
                            }
                        }
                    } else {
                        HStack {
                            Text("")
                                .forceLinesNumber(1, iOS15fontFallback: subtitleFont)
                                .font(subtitleFont)
                                .foregroundColor(AppColor.hexD8D8DF)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            
        }
        .accessibilityElement(children: .combine) // Combines the entire cell into one selectable element
        .environment(\.locale, Locale(identifier: "pl-PL"))
        .accessibilityLabel(
            Text(accessibilityText)
                
        )
        
        .onReceive(channel.currentProgramme) { currentProgramme in
            self.currentProgramme = currentProgramme
        }
        .onReceive(channel.currentProgramme.value?.progress.eraseToAnyPublisher() ?? Empty().eraseToAnyPublisher()) { currentProgrammeProgress in
            self.currentProgrammeProgress = currentProgrammeProgress
        }
    }
    
    private var accessibilityText: AttributedString {
        if isVoiceOverActive {
            var text = channel.apiChannel.title
            if let currentProgramme = channel.currentProgramme.value {
                if let title = currentProgramme.apiProgramme.title {
                    text += ", \(title)"
                } else {
                    text += ", Brak informacji o programie"
                }
                let sinceDate = timeFormatter.formatHourMinuteAccessibility(time: currentProgramme.apiProgramme.since, locale: "pl-PL")
                text += ", Od \(sinceDate)"
                let tillDate = timeFormatter.formatHourMinuteAccessibility(time: currentProgramme.apiProgramme.till, locale: "pl-PL")
                text += "do \(tillDate)"
                
                if let category = currentProgramme.apiProgramme.category {
                    text += ", \(category)"
                }
            } else {
                text += ", Brak informacji o programie"
            }
            return AttributedString(text, attributes: AttributeContainer([
                .accessibilitySpeechLanguage: "pl-PL"
            ]))
            
        } else {
            return AttributedString()
        }
    }
    
}


// This view defines aspect ratio. Providing width or height is on you
struct ProgrammeImageView: View {
    private let image: ServerImagesRepository.ServerImage?
    private let progress: EpgRepository.TvProgramme.Progress?
    
    
    init(
        image: ServerImagesRepository.ServerImage?,
        withProgressOverlay: EpgRepository.TvProgramme.Progress? = nil
    ) {
        self.image = image
        self.progress = withProgressOverlay
    }
    
    var body: some View {
        // Slides are        16 x 9
        // covers are around  3 x 2 (but can be different)
        // displaying as 26 x 16 seems to work well
        Color.clear
            .aspectRatio(26.0 / 16.0, contentMode: .fit)
            .overlay {
                
                GeometryReader { geo in
                    ZStack {
                        ServerImageView(serverImage: image) {
                            Image(uiImage: $0)
                                .resizable()
                                .scaledToFill()
                        }
                        
                        let topGradientHeightProportion = 30.0 / 160.0
                        let topGradientHeight = geo.size.height * topGradientHeightProportion
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        Gradient.Stop.init(color: AppColor.hex020215.opacity(0.0), location: 0.13),
                                        Gradient.Stop.init(color: AppColor.hex020215.opacity(0.7), location: 0.59),
                                        Gradient.Stop.init(color: AppColor.hex020215, location: 1.0),
                                    ],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )
                            )
                            .frame(width: geo.size.width, height: topGradientHeight)
                            .position(x: geo.size.width / 2.0, y: topGradientHeight / 2.0)
                        
                        let bottomGradientHeightProportion = 56.0 / 160.0
                        let bottomGradientHeight = geo.size.height * bottomGradientHeightProportion
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        Gradient.Stop.init(color: AppColor.hex020215.opacity(0.0), location: 0.13),
                                        Gradient.Stop.init(color: AppColor.hex020215.opacity(0.7), location: 0.59),
                                        Gradient.Stop.init(color: AppColor.hex020215, location: 1.0),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: geo.size.width, height: bottomGradientHeight)
                            .position(x: geo.size.width / 2.0, y: geo.size.height - bottomGradientHeight / 2)
                        
                        switch progress {
                        case .past:
                            RoundedRectangle(cornerRadius: 2.0)
                                .fill(AppColor.hexFFFFFF)
                                .frame(width: max(geo.size.width - 6.0, 0.0), height: 4.0)
                                .position(x: geo.size.width / 2.0, y: max(geo.size.height - 3.0 - 2.0, 0.0))
                        case .progress(let progress):
                            RoundedRectangle(cornerRadius: 2.0)
                                .fill(AppColor.hex363649)
                                .frame(width: max(geo.size.width - 6.0, 0.0), height: 4.0)
                                .position(x: geo.size.width / 2.0, y: max(geo.size.height - 3.0 - 2.0, 0.0))
                            let filledWidth = max((geo.size.width - 6.0), 0.0) * progress
                            RoundedRectangle(cornerRadius: 2.0)
                                .fill(AppColor.hexFFFFFF)
                                .frame(width: filledWidth, height: 4.0)
                                .position(x: 3.0 + filledWidth / 2, y: max(geo.size.height - 3.0 - 2.0, 0.0))
                        case .future:
                            RoundedRectangle(cornerRadius: 2.0)
                                .fill(AppColor.hex363649)
                                .frame(width: max(geo.size.width - 6.0, 0.0), height: 4.0)
                                .position(x: geo.size.width / 2.0, y: max(geo.size.height - 3.0 - 2.0, 0.0))
                        case nil:
                            EmptyView()
                        }
                        
                    }
                    
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4.0))
    }
}

