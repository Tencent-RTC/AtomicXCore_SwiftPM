# AtomicXCore API Examples · iOS

[English](README.md) | 简体中文

使用 Xcode 16 或更高版本和 iOS 15 或更高版本。Swift Package Manager 按锁文件解析 AtomicXCore 5.4.0 和 SnapKit。

## 运行示例

1. 在 [TRTC 控制台](https://console.trtc.io/app) 创建应用并开通直播服务。
2. 在 [GenerateTestUserSig.swift](AtomicAPIExample/Debug/GenerateTestUserSig.swift) 中填写应用 ID 和密钥 (`SDKAPPID` / `SECRETKEY`).
3. 打开 [AtomicAPIExample.xcodeproj](AtomicAPIExample.xcodeproj)，等待依赖解析完成。真机运行时选择自己的开发团队并设置唯一的 Bundle ID，然后运行 **AtomicAPIExample**。

> 不要提交填入的凭证。示例仅为测试在本地生成 [UserSig](https://trtc.io/document/35166)，正式业务请由服务端签发。

## 体验直播

在两台设备上使用同一应用下的不同用户 ID 登录。第一台打开「主播开播」，允许摄像头和麦克风权限后开播。第二台打开「观看直播」，输入相同的房间 ID。体验连麦时，两端分别进入「主播连麦管理」和「观众连麦」。

## 基础示例

- [主播开播](AtomicAPIExample/Basic/StartLive/StartLiveViewController.swift)
- [获取直播列表](AtomicAPIExample/Basic/LiveList/LiveListViewController.swift)
- [观看直播](AtomicAPIExample/Basic/WatchLive/WatchLiveViewController.swift)
- [主播连麦管理](AtomicAPIExample/Basic/CoGuest-Host/HostCoGuestManagementViewController.swift)
- [观众连麦](AtomicAPIExample/Basic/CoGuest-Audience/AudienceCoGuestViewController.swift)
## 进阶示例

- [主播连线](AtomicAPIExample/Advanced/CoHost/CoHostViewController.swift)
- [主播 PK](AtomicAPIExample/Advanced/PK/BattleViewController.swift)
- [音视频设备控制](AtomicAPIExample/Advanced/DeviceControl/DeviceControlViewController.swift)
- [基础美颜](AtomicAPIExample/Advanced/BasicBeauty/BasicBeautyViewController.swift)
- [音效与耳返](AtomicAPIExample/Advanced/AudioEffect/AudioEffectViewController.swift)
- [背景音乐](AtomicAPIExample/Advanced/BackgroundMusic/BackgroundMusicViewController.swift)
- [评论收发](AtomicAPIExample/Advanced/Barrage/BarrageViewController.swift)
- [点赞](AtomicAPIExample/Advanced/Like/LikeViewController.swift)
- [礼物收发](AtomicAPIExample/Advanced/Gift/GiftViewController.swift)
- [观众管理](AtomicAPIExample/Advanced/AudienceManagement/AudienceManagementViewController.swift)
- [直播状态与统计](AtomicAPIExample/Advanced/LiveStatistics/LiveStatisticsViewController.swift)

[AtomicAPIExample/App](AtomicAPIExample/App/) 负责登录与导航。 [AtomicAPIExample/Common](AtomicAPIExample/Common/) 包含公共视图、设备控制和生命周期辅助代码。
