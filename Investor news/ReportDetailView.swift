import SwiftUI

struct ReportDetailView: View {
    @Environment(\.locale) private var locale
    let report: Report
    var showsImage = true
    @State private var isReading = false
    @State private var showsActions = false

    private var authors: String {
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: (report.authors ?? []).map(\.name)) ?? ""
    }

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
                    if !authors.isEmpty {
                        Text(authors)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                CompanyChips(companies: report.companies ?? [])

                if let text = report.htmlBody?.htmlPlainText, !text.isEmpty {
                    Text(text)
                }
            }
            .padding()
        }
        .background(Color(.canvas))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsActions, report.reportUrl != nil {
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
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.smooth) {
                showsActions = true
            }
        }
        .sheet(isPresented: $isReading) {
            WebSheet(title: report.title, url: report.reportUrl)
        }
    }
}
