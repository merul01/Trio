# Run Trio on a Mac

If you already have a built copy, open `Trio.app` in Finder. Building from source requires Xcode. You can edit the project in VS Code and run the build commands below in its terminal.

## Mac and toolchain

| What to check | Requirement or test result |
| --- | --- |
| macOS | The app requires **macOS 26.1 or later**. macOS 26.0, Sequoia 15 and earlier are below the minimum. The remaining Tahoe 26.x releases meet the deployment target. Check your version in **Apple menu → About This Mac**. [Mac models compatible with macOS Tahoe 26](https://support.apple.com/en-us/122867) |
| Verified host | The app built and launched on a **MacBook Air with Apple M2**, running **macOS 27.0** (26A428), using **Xcode 26.1.1** (17B100) and the **macOS 26.1 SDK**. |
| Processor | The universal Release build contains both `arm64` and `x86_64`. Runtime testing on an Intel Mac running macOS 26.1 or later is still pending. |
| Xcode | Choose a full Xcode installation supported on your build Mac, with a macOS 26.1 or newer SDK. Apple lists macOS 15.6 through 26.x as the supported hosts for Xcode 26.1.1. The macOS 27.0 entry above records this project’s observed result. [Apple’s Xcode compatibility table](https://developer.apple.com/xcode/system-requirements/) |

## Build and launch

The commands below use the shopping prototype source tree containing `Trio/ShopViews.swift` and `Matcher.xcconfig`.

In Xcode, open `Trio.xcodeproj`, select the **Trio** scheme and **My Mac**, then press **⌘R**. The default Run action uses Debug.

For Terminal or VS Code, run the following from the folder containing `Trio.xcodeproj`. If `xcodebuild -version` reports that the active developer directory is CommandLineTools, select your Xcode installation under **Xcode → Settings → Locations → Command Line Tools**. [Apple’s command-line tools settings](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings)

```sh
xcodebuild -project Trio.xcodeproj -scheme Trio -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath ./build/debug build
open ./build/debug/Build/Products/Debug/Trio.app
```

Quit the running copy of Trio before opening another build. Choose the configuration for the behavior you want to test.

| Build | Click diagnostics | Code for sign-in and checkout trials |
| --- | --- | --- |
| Debug | Turn on **Developer Mode** in the shop | `123456` |
| Local-trial Release | Turn on **Developer Mode** in the shop | `123456` |
| Standard Release | Click inspector unavailable | Open **Development → Open Test Mailbox** (⇧⌘M) for the current request’s generated code |

**Build a local-trial Release**

```sh
xcodebuild -project Trio.xcodeproj -scheme Trio -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath ./build/trial \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) TRIO_LOCAL_TRIAL' build
open ./build/trial/Build/Products/Release/Trio.app
```

**Build a standard Release**

```sh
xcodebuild -project Trio.xcodeproj -scheme Trio -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath ./build/release build
open ./build/release/Build/Products/Release/Trio.app
```

In a checkout of this shopping prototype, all three configurations build without the private SDK. In that configuration, every sign-in and checkout uses a local code challenge. To test matching against an enrolled click, install the owner-supplied SDK in the Git-ignored `PrivateBuild/` folder before building. Xcode loads its `Matcher.xcconfig` automatically. The SDK is linked into that build of the app.

## Check the trackpad

1. Use a Mac with a built-in Force Touch trackpad or connect a rechargeable Apple Magic Trackpad with Force Touch. Open **System Settings → Trackpad → Point & Click** and look for **Force Click and haptic feedback**. Enable it for the trial and keep the click firmness setting consistent between enrollment and sign-in. Apple documents the setting as an indicator that the trackpad supports Force Touch. [Apple’s Force Touch guide](https://support.apple.com/en-us/102309)
2. Open a Debug or local-trial build and turn on **Developer Mode**. With one finger, physically click and release **Try a click**. Use the same ordinary click you would use on a button. A deep second click is unnecessary. **See Details** shows the reported pressure, elapsed time, and positions on the trackpad and button. Practice clicks leave your account profile unchanged.
3. For an end-to-end matching trial, use a build with the private SDK, create a test account with a physical click, sign out, then click **Sign In** in a similar way. A mouse click, a keyboard submission, or a light tap that provides no usable pressure takes the code path at sign-in and checkout. Apple’s **Tap to click** setting allows a tap to activate a button without a physical click. [Trackpad settings on Mac](https://support.apple.com/guide/mac-help/change-trackpad-settings-mchlp1226/mac)

For the shop and code fallback, a mouse or keyboard is sufficient. For the full pressure trial, the Mac needs Force Touch input and a build with the private SDK. No online service or real email address is required.

Physical pressure capture depends on events delivered by the particular trackpad. Comparing a short physical click and a light tap in **Try a click** lets you check your device directly. External Magic Trackpad behavior and matching accuracy across Mac models still need hands-on testing.
