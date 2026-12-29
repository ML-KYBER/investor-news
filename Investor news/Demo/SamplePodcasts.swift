import Foundation

nonisolated enum SamplePodcasts {
    static let all = [
        Podcast(id: "abningsklokken", name: "Åbningsklokken", publisher: "Børsloggen", blurb: "Ten minutes before the market opens: what moved overnight and what to watch today", feed: URL(string: "https://boersloggen.example/abningsklokken")!),
        Podcast(id: "kvartalssnak", name: "Kvartalssnak", publisher: "Erhvervskompasset", blurb: "A weekly talk about the latest quarterly reports, one company at a time", feed: URL(string: "https://erhvervskompasset.example/kvartalssnak")!),
        Podcast(id: "slow-ticker", name: "The Slow Ticker", publisher: "The Foreland Ledger", blurb: "Long conversations about long-term investing", feed: URL(string: "https://the-foreland-ledger.example/slow-ticker")!),
    ]

    private struct Show {
        let id: String
        let image: String
        let audio: String
        let minutes: Double
        let days: Int
        let titles: [SampleText]
    }

    private static let shows = [
        Show(id: "abningsklokken", image: "podcast-1", audio: "silence-11", minutes: 11, days: 1, titles: [
            SampleText("Before the bell: rates, reports and a quiet calendar", "Før klokken: renter, regnskaber og en stille kalender"),
            SampleText("What an early report says about the day", "Det siger et tidligt regnskab om dagen"),
            SampleText("Three questions for the opening", "Tre spørgsmål til åbningen"),
            SampleText("Why small shares move most in the morning", "Derfor svinger små aktier mest om morgenen"),
            SampleText("The dollar before breakfast", "Dollaren før morgenmaden"),
            SampleText("How to read a futures price", "Sådan læser du en futurespris"),
            SampleText("The week ahead in ten minutes", "Ugen, der kommer, på ti minutter"),
        ]),
        Show(id: "kvartalssnak", image: "podcast-2", audio: "silence-24", minutes: 24, days: 7, titles: [
            SampleText("Tindvik Energi: orders for more than a year", "Tindvik Energi: ordrer til mere end et år"),
            SampleText("Sølvkær Lines: full ships on short routes", "Sølvkær Lines: fyldte skibe på korte ruter"),
            SampleText("Brantholm Biosciences: the reagents pay the bills", "Brantholm Biosciences: reagenserne betaler regningerne"),
            SampleText("Margins, and why they rarely move alone", "Marginer, og hvorfor de sjældent flytter sig alene"),
            SampleText("The outlook: what a range really says", "Forventningerne: hvad et interval egentlig siger"),
            SampleText("Cash flow for people who skip it", "Pengestrømmen for dem, der springer den over"),
        ]),
        Show(id: "slow-ticker", image: "podcast-3", audio: "silence-38", minutes: 38, days: 14, titles: [
            SampleText("Doing nothing, and why it is hard", "At lade være, og hvorfor det er svært"),
            SampleText("Forty years of dividends", "Fyrre års udbytter"),
            SampleText("What a good company looks like from outside", "Sådan ser et godt selskab ud udefra"),
            SampleText("Mistakes worth keeping a list of", "Fejl, der er værd at skrive ned"),
            SampleText("When to change your mind", "Hvornår man skal skifte mening"),
        ]),
    ]

    static func results(isDanish: Bool, now: Date = .now) -> [PodcastFeed.Result] {
        let calendar = Calendar.current
        return shows.compactMap { show in
            guard let audio = Bundle.main.url(forResource: show.audio, withExtension: "m4a") else { return nil }
            let cover = SampleImage.url(show.image)
            var day = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: now) ?? now
            if day > now || show.days > 1 {
                day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            }
            let episodes = show.titles.enumerated().map { place, title in
                while calendar.isDateInWeekend(day) {
                    day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
                }
                defer { day = calendar.date(byAdding: .day, value: -show.days, to: day) ?? day }
                return LiveEpisode(id: String(place), title: title(isDanish), published: day, duration: show.minutes * 60, stream: audio, poster: cover, show: show.id, isAudio: true)
            }
            return PodcastFeed.Result(id: show.id, artwork: cover, episodes: episodes)
        }
    }
}
