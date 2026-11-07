import PDFKit
import SwiftUI

struct ReportReader: View {
    let title: String
    let url: URL?
    @Environment(\.dismiss) private var dismiss
    @State private var document: PDFDocument?
    @State private var showsWeb = false

    var body: some View {
        NavigationStack {
            Group {
                if let document {
                    PDFSurface(document: document)
                } else if showsWeb {
                    WebContainer(url: url)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .background(Color(.canvas))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) {
                        dismiss()
                    }
                }
            }
        }
        .task {
            guard document == nil, !showsWeb, let url else { return }
            if let (data, _) = try? await URLSession.shared.data(from: url), let pdf = PDFDocument(data: data) {
                document = pdf
            } else {
                showsWeb = true
            }
        }
    }
}

private struct PDFSurface: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.pageShadowsEnabled = true
        view.backgroundColor = UIColor(resource: .canvas)
        view.document = document
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
        }
    }
}
