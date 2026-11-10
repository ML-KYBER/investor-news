import SwiftUI

struct ReportDetailView: View {
    @Environment(\.locale) private var locale
    let report: Report
    var showsImage = true
    @State private var isReading = false
    @State private var list = ReadingList.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if showsImage && report.imgUrl != nil {
                    ContentImage(url: report.imgUrl)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(.rect(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(report.createdAt.formatted(.dateTime.day().month(.wide).year().locale(locale)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(report.title)
                        .font(.title2.weight(.semibold))
                    if let authors = report.authors, !authors.isEmpty {
                        AuthorLinks(authors: authors)
                            .padding(.top, 4)
                    }
                }

                CompanyChips(companies: report.companies ?? [])

                if let html = report.htmlBody, !html.isEmpty {
                    SummaryCard(id: "report-" + report.id, title: report.title, text: html.htmlPlainText)
                    HTMLBody(html: html) { text in
                        let id = SavedItem.id(for: report)
                        if !list.contains(id) {
                            list.save(report)
                        }
                        list.addHighlight(text, to: id)
                    }
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            RadarInbox.shared.markRead([RadarEvent.contentKey(report.id)])
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                SaveButton(id: SavedItem.id(for: report)) {
                    list.save(report)
                }
                HighlightsButton(id: SavedItem.id(for: report))
                if let url = report.shareURL {
                    ShareLink(item: url, subject: Text(verbatim: report.title)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share")
                }
            }
            if report.reportUrl != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isReading = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text")
                            Text("Read report")
                        }
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
        .sheet(isPresented: $isReading) {
            ReportReader(title: report.title, url: report.reportUrl)
        }
    }
}
