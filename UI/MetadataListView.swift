//
//  MetadataListView.swift
//  sunSketcher-iOS
//

import SwiftUI
import UniformTypeIdentifiers

struct MetadataListView: View {
    @State private var rows: [CaptureRow] = []
    @State private var shareURL: URL?       // created on export
    @State private var showShare = false

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Captured Metadata")
                    .font(.title3).bold()
                Spacer()
                Button("Refresh") { reload() }
                Menu("Export") {
                    Button("Export JSON", action: exportJSON)
                    Button("Export CSV",  action: exportCSV)   // 👈 NEW
                }
            }
            .padding(.bottom, 8)

            if rows.isEmpty {
                Text("No captures yet. Take a photo, then tap Refresh.")
                    .foregroundColor(.secondary)
            } else {
                List(rows) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dateString(r.timestamp))
                            .font(.headline)
                        Text("Phase: \(r.phase)   lat:\(format(r.latitude))  lon:\(format(r.longitude))  saved:\(r.saveToPhotos ? "✔︎" : "✖︎")")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Text(r.json.prefix(160) + (r.json.count > 160 ? " …" : ""))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .textSelection(.enabled)
                }
            }
        }
        .padding()
        .navigationTitle("Metadata")
        .onAppear(perform: reload)
        .sheet(isPresented: $showShare) {
            if let shareURL {
                ResearchShareSheet(activityItems: [shareURL])
            }
        }
    }

    private func reload() {
        rows = CaptureStore.shared.fetch(limit: 1000)
    }

    private func exportJSON() {
        reload()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(rows) else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sunSketcher_captures_\(Int(Date().timeIntervalSince1970)).json")
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
            showShare = true
        } catch {
            print("Export write error: \(error)")
        }
    }

    // 👇 NEW: CSV writer
    private func exportCSV() {
        reload()
        let header = "timestamp,latitude,longitude,phase,savedToPhotos,fileURL\n"
        let lines = rows.map { r in
            let ts = iso8601(r.timestamp)
            let lat = format(r.latitude)
            let lon = format(r.longitude)
            let phase = csvEscape(r.phase)
            let saved = r.saveToPhotos ? "true" : "false"
            let url = csvEscape(r.fileURL.absoluteString)
            return "\(ts),\(lat),\(lon),\(phase),\(saved),\(url)"
        }
        let csv = header + lines.joined(separator: "\n")
        guard let data = csv.data(using: .utf8) else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("sunSketcher_captures_\(Int(Date().timeIntervalSince1970)).csv")
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
            showShare = true
        } catch {
            print("CSV write error: \(error)")
        }
    }

    // Helpers
    private func dateString(_ d: Date) -> String {
        iso8601(d).replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: " UTC")
    }
    private func iso8601(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }
    private func format(_ x: Double) -> String { x.isFinite ? String(format: "%.6f", x) : "" }
    private func csvEscape(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") {
            return "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return s
    }
}

struct ResearchShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
