import SwiftUI

enum SampleChannels {
    static let all = [
        channel("Kursen Direkte", clip: "clip-markets", poster: "channel-1", color: Color(red: 14 / 255, green: 32 / 255, blue: 64 / 255), group: .finance, tagline: "The trading day in Copenhagen"),
        channel("Børstimen", clip: "clip-studio", poster: "channel-2", color: Color(red: 138 / 255, green: 43 / 255, blue: 60 / 255), group: .finance, tagline: "Company news from the studio"),
        channel("Kvällskursen", clip: "clip-studio", poster: "channel-3", color: Color(red: 58 / 255, green: 47 / 255, blue: 107 / 255), group: .news, tagline: "The evening round-up from Stockholm"),
        channel("Finansrommet", clip: "clip-markets", poster: "channel-4", color: Color(red: 15 / 255, green: 95 / 255, blue: 107 / 255), group: .finance, tagline: "Energy, shipping and Oslo"),
        channel("Northquay Markets", clip: "clip-markets", poster: "channel-5", color: Color(red: 31 / 255, green: 74 / 255, blue: 58 / 255), group: .finance, tagline: "European markets from London"),
        channel("Kestrow Business Network", clip: "clip-studio", poster: "channel-6", color: Color(red: 122 / 255, green: 75 / 255, blue: 18 / 255), group: .news, tagline: "Business news from New York"),
    ]
    .compactMap { $0 }

    private static func channel(_ name: String, clip: String, poster: String, color: Color, group: LiveGroup, tagline: LocalizedStringKey) -> LiveChannel? {
        Demo.clip(clip).map { LiveChannel(name: name, stream: $0, color: color, group: group, poster: SampleImage.url(poster), tagline: tagline) }
    }
}
