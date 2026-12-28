# AtomicXCore API Examples · iOS

English | [简体中文](README-ZH.md)

Use Xcode 16 or later and iOS 15 or later. Swift Package Manager resolves AtomicXCore 5.4.0 and SnapKit from the pinned versions.

## Run the app

1. Create an application with live streaming enabled in the [TRTC console](https://console.trtc.io/app).
2. Set [GenerateTestUserSig.swift](AtomicAPIExample/Debug/GenerateTestUserSig.swift) to use your application ID and secret key (`SDKAPPID` / `SECRETKEY`).
3. Open [AtomicAPIExample.xcodeproj](AtomicAPIExample.xcodeproj) and wait for the packages to resolve. Select your team and a unique bundle identifier for a physical device. Run the **AtomicAPIExample** scheme.

> Keep credentials out of version control. This sample generates a [UserSig](https://trtc.io/document/35166) locally for testing. In production, generate it on your server.

## Try a live stream

Sign in on two devices with different user IDs in the same app. On the first device, open **Start a live stream**, allow camera and microphone access and start streaming. On the second, open **Watch a live stream** and enter the same room ID. For guest requests, pair **Manage guest requests** with **Join as a guest**.

## Basics

- [Start a live stream](AtomicAPIExample/Basic/StartLive/StartLiveViewController.swift)
- [List live streams](AtomicAPIExample/Basic/LiveList/LiveListViewController.swift)
- [Watch a live stream](AtomicAPIExample/Basic/WatchLive/WatchLiveViewController.swift)
- [Manage guest requests](AtomicAPIExample/Basic/CoGuest-Host/HostCoGuestManagementViewController.swift)
- [Join as a guest](AtomicAPIExample/Basic/CoGuest-Audience/AudienceCoGuestViewController.swift)
## Advanced

- [Connect two hosts](AtomicAPIExample/Advanced/CoHost/CoHostViewController.swift)
- [Start a PK battle](AtomicAPIExample/Advanced/PK/BattleViewController.swift)
- [Control camera and microphone](AtomicAPIExample/Advanced/DeviceControl/DeviceControlViewController.swift)
- [Adjust beauty effects](AtomicAPIExample/Advanced/BasicBeauty/BasicBeautyViewController.swift)
- [Set audio effects and ear monitoring](AtomicAPIExample/Advanced/AudioEffect/AudioEffectViewController.swift)
- [Play background music](AtomicAPIExample/Advanced/BackgroundMusic/BackgroundMusicViewController.swift)
- [Send and receive comments](AtomicAPIExample/Advanced/Barrage/BarrageViewController.swift)
- [Send likes](AtomicAPIExample/Advanced/Like/LikeViewController.swift)
- [Send and receive gifts](AtomicAPIExample/Advanced/Gift/GiftViewController.swift)
- [Manage viewers](AtomicAPIExample/Advanced/AudienceManagement/AudienceManagementViewController.swift)
- [Monitor stream statistics](AtomicAPIExample/Advanced/LiveStatistics/LiveStatisticsViewController.swift)

[AtomicAPIExample/App](AtomicAPIExample/App/) handles sign-in and navigation. [AtomicAPIExample/Common](AtomicAPIExample/Common/) contains shared views, device controls and lifecycle helpers.
