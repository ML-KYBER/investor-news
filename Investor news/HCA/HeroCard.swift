import SwiftUI

struct HeroCard: View {
    @Environment(\.locale) private var locale
    let presentation: Presentation
    @State private var isPlaying = false

    private enum Phase {
        case live
        case upcoming
        case recorded
    }

    private var phase: Phase {
        if presentation.isLive == true { return .live }
        return presentation.liveTime > .now ? .upcoming : .recorded
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            NavigationLink {
                PresentationDetailView(presentation: presentation)
            } label: {
                ContentImage(url: presentation.imgUrl)
                    .aspectRatio(phase == .live ? 4 / 5 : 3 / 2, contentMode: .fit)
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: phase == .live ? .center : .top, endPoint: .bottom)
                    }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 8) {
                            status
                            Text(presentation.title)
                                .font(phase == .live ? .title2.weight(.bold) : .title3.weight(.bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                                .lineLimit(phase == .live ? nil : 2)
                        }
                        .padding(20)
                        .padding(.bottom, phase == .upcoming ? 0 : 64)
                    }
                    .clipShape(.rect(cornerRadius: 24))
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                if phase == .upcoming && SignUps.shared.isUpcoming(presentation) {
                    SignedUpBadge()
                        .padding(16)
                }
            }
            .overlay(alignment: .topLeading) {
                if let company = presentation.company {
                    CompanyLogoLink(company: company, size: 36)
                        .padding(16)
                }
            }

            if phase != .upcoming {
                Button {
                    isPlaying = true
                } label: {
                    Label(phase == .live ? LocalizedStringKey("Watch live") : LocalizedStringKey("Play"), systemImage: "play.fill")
                        .font(.headline)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .environment(\.colorScheme, .dark)
                .padding(20)
            }
        }
        .fullScreenCover(isPresented: $isPlaying) {
            PresentationPlayerView(presentation: presentation)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .live:
            HStack(spacing: 6) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(.red)
                    .symbolEffect(.pulse)
                Text("LIVE")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
            }
        case .upcoming:
            Label {
                Text("Starts in \(Text(presentation.liveTime, style: .relative))")
            } icon: {
                Image(systemName: "clock")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
        case .recorded:
            Label {
                Text("\(presentation.liveTime.formatted(.dateTime.hour().minute().locale(locale))) · Recording")
            } icon: {
                Image(systemName: "play.rectangle")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
    }
}
