enum ExampleCatalog {
    enum ID: String, CaseIterable {
        case startLive = "pusher"
        case liveList = "list"
        case watchLive = "player"
        case hostCoGuestManagement = "seats"
        case audienceCoGuest = "apply"
        case coHost = "coHost"
        case battle = "battle"
        case deviceControl = "devices"
        case basicBeauty = "beauty"
        case audioEffect = "effects"
        case backgroundMusic = "music"
        case barrage = "comments"
        case like = "likes"
        case gift = "gifts"
        case audienceManagement = "audience"
        case liveStatistics = "statistics"
    }

    struct Item {
        let id: ID
        let title: String
        let description: String
        let iconName: String
    }

    struct Section {
        let title: String
        let items: [Item]
    }

    static let sections: [Section] = [
        Section(title: localize("LiveAPI.Home.Basic"), items: [
            Item(id: .startLive, title: localize("LiveAPI.Home.StartLive.Title"), description: localize("LiveAPI.Home.StartLive.Description"), iconName: "example_broadcast"),
            Item(id: .liveList, title: localize("LiveAPI.Home.LiveList.Title"), description: localize("LiveAPI.Home.LiveList.Description"), iconName: "example_list"),
            Item(id: .watchLive, title: localize("LiveAPI.Home.WatchLive.Title"), description: localize("LiveAPI.Home.WatchLive.Description"), iconName: "example_play"),
            Item(id: .hostCoGuestManagement, title: localize("LiveAPI.Home.HostCoGuestManagement.Title"), description: localize("LiveAPI.Home.HostCoGuestManagement.Description"), iconName: "example_grid"),
            Item(id: .audienceCoGuest, title: localize("LiveAPI.Home.AudienceCoGuest.Title"), description: localize("LiveAPI.Home.AudienceCoGuest.Description"), iconName: "example_mic")
        ]),
        Section(title: localize("LiveAPI.Home.Advanced"), items: [
            Item(id: .coHost, title: localize("LiveAPI.Home.CoHost.Title"), description: localize("LiveAPI.Home.CoHost.Description"), iconName: "link"),
            Item(id: .battle, title: localize("LiveAPI.Home.Battle.Title"), description: localize("LiveAPI.Home.Battle.Description"), iconName: "flag.2.crossed"),
            Item(id: .deviceControl, title: localize("LiveAPI.Home.DeviceControl.Title"), description: localize("LiveAPI.Home.DeviceControl.Description"), iconName: "example_devices"),
            Item(id: .basicBeauty, title: localize("LiveAPI.Home.BasicBeauty.Title"), description: localize("LiveAPI.Home.BasicBeauty.Description"), iconName: "example_sparkle"),
            Item(id: .audioEffect, title: localize("LiveAPI.Home.AudioEffect.Title"), description: localize("LiveAPI.Home.AudioEffect.Description"), iconName: "example_audio"),
            Item(id: .backgroundMusic, title: localize("LiveAPI.Home.BackgroundMusic.Title"), description: localize("LiveAPI.Home.BackgroundMusic.Description"), iconName: "example_music"),
            Item(id: .barrage, title: localize("LiveAPI.Home.Barrage.Title"), description: localize("LiveAPI.Home.Barrage.Description"), iconName: "example_chat"),
            Item(id: .like, title: localize("LiveAPI.Home.Like.Title"), description: localize("LiveAPI.Home.Like.Description"), iconName: "example_heart"),
            Item(id: .gift, title: localize("LiveAPI.Home.Gift.Title"), description: localize("LiveAPI.Home.Gift.Description"), iconName: "example_gift"),
            Item(id: .audienceManagement, title: localize("LiveAPI.Home.AudienceManagement.Title"), description: localize("LiveAPI.Home.AudienceManagement.Description"), iconName: "example_users"),
            Item(id: .liveStatistics, title: localize("LiveAPI.Home.LiveStatistics.Title"), description: localize("LiveAPI.Home.LiveStatistics.Description"), iconName: "example_chart")
        ])
    ]
}
