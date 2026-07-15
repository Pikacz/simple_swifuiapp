Simple SwiftUI app just to showcase my coding style.


Entry point can be found inside `SimpleTvProgrammeApp/EntryPoint.swift`

More concretly
```Swift
window.rootViewController = MainNavigationController(
    rootViewController:  AppScreen.main.makeViewController(appModel: AppModel(osLayer: .default))
)
```
Creates and starts AppModel that would be updated each second.
AppModel is suposed to konow everything about the application. That is all downloaded data, all caches, etc.

Then each screen is suposed to have reference to `AppModel` and subscribe to relevant data.

Currently App is quite simple. It just presents list of TV Channels with current programme.
The interesting part could be handling of images while I have 3 variants:
1. Channel logo - this image would never change and should be intensively cached
2. Porgramme cover - this image can reapear for repeating programmes
3. Slides - this is screenshot from live television. It should not be cached and refreshed each 5 seconds.

I think I created nice programmer API for them. All You need to do is 
`ServerImageView(serverImage: apiObject.image)` and everything is handled 
(Look at `SimpleTvProgrammeApp/code/model/ImagesRepository.swift` previews)

During parsing i set type of each image url (`SimpleTvProgrammeApp/code/model/ApiService.swift`)
Then `ServerImagesRepository` combined with `ServerImageView` are handling logic.

Slides have dedicated URLSession with all caching disabled, For programme covers i enable caching in urlSession,
finally for channel logos I manually cache them in `caches` directory since URLSession caching is not reiable enough.

Beside images you can see that from accessibility standpoint im supporting addaptive sizing as well as VoiceOver 
(but let's be honest, for real apps its way more time consuming )
