import SwiftUI
import UniformTypeIdentifiers

struct ShareView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var phase: Phase = .idle
    @State private var lastLink: URL?
    @State private var lastName = ""
    @State private var copied = false

    private let client = PlanistaClient()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    actions
                    result
                    recents
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: sizeClass == .regular ? 560 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .background { Backdrop() }
            .navigationTitle("Planista")
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(model.rootURL == nil ? "Set your server" : "Anything on this phone")
                .font(.title2.weight(.semibold))
            Text(
                model.rootURL == nil
                    ? "Paste the Planista root URL in Settings, then come back here."
                    : "Photos, videos, or any file. You get a public permalink back."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    private var actions: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    Task { await importPhoto() }
                } label: {
                    pickerLabel("Photos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(.glass)
                .disabled(phase.isBusy || model.rootURL == nil)

                Button {
                    Task { await importFile() }
                } label: {
                    pickerLabel("Files", systemImage: "folder")
                }
                .buttonStyle(.glass)
                .disabled(phase.isBusy || model.rootURL == nil)

                if UIPasteboard.general.hasImages || UIPasteboard.general.hasStrings {
                    Button {
                        Task { await importPasteboard() }
                    } label: {
                        pickerLabel("Paste", systemImage: "doc.on.clipboard")
                    }
                    .buttonStyle(.glass)
                    .disabled(phase.isBusy || model.rootURL == nil)
                }
            }
        }
    }

    private func pickerLabel(_ title: String, systemImage: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.title3)
            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var result: some View {
        switch phase {
        case .idle:
            EmptyView()
        case .working(let title):
            HStack(spacing: 12) {
                ProgressView()
                Text(title)
                    .font(.headline)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text("Didn't go through")
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
        case .done:
            if let lastLink {
                VStack(alignment: .leading, spacing: 14) {
                    Text(lastName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(lastLink.absoluteString)
                        .font(.body.weight(.medium))
                        .textSelection(.enabled)

                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = lastLink.absoluteString
                            copied = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.4))
                                copied = false
                            }
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(.glass)

                        ShareLink(item: lastLink) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.glass)
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 28))
            }
        }
    }

    @ViewBuilder
    private var recents: some View {
        if !model.recents.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Recent")
                    .font(.headline)
                    .padding(.horizontal, 4)

                ForEach(model.recents) { item in
                    ShareLink(item: item.permalink) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.filename)
                                    .font(.body.weight(.medium))
                                Text(item.permalink.absoluteString)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.primary)
                        .padding(16)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func importPhoto() async {
        do {
            guard let picked = try await SystemPicker.shared.pickPhoto() else { return }
            try await upload(data: picked.data, filename: picked.filename, type: picked.type)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func importFile() async {
        guard let url = await SystemPicker.shared.pickFile() else { return }
        phase = .working("Reading file…")
        do {
            let picked = try SystemPicker.readPickedFile(at: url)
            try await upload(data: picked.data, filename: picked.filename, type: picked.type)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func importPasteboard() async {
        let board = UIPasteboard.general
        if let image = board.image, let data = image.jpegData(compressionQuality: 0.92) {
            do {
                try await upload(data: data, filename: "paste.jpg", type: .jpeg)
            } catch {
                phase = .failed(error.localizedDescription)
            }
            return
        }
        if let text = board.string, let data = text.data(using: .utf8) {
            do {
                try await upload(data: data, filename: "paste.txt", type: .plainText)
            } catch {
                phase = .failed(error.localizedDescription)
            }
            return
        }
        phase = .failed("Nothing useful on the clipboard.")
    }

    private func upload(data: Data, filename: String, type: UTType?) async throws {
        guard let root = model.rootURL else {
            throw PlanistaError.missingRoot
        }
        phase = .working("Uploading…")
        let mime = PlanistaClient.mimeType(for: type, filename: filename)
        let permalink = try await client.publish(to: root, data: data, contentType: mime)
        lastLink = permalink
        lastName = filename
        model.remember(
            UploadRecord(
                id: UUID(),
                permalink: permalink,
                filename: filename,
                contentType: mime,
                createdAt: .now
            )
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        phase = .done
    }

    private enum Phase {
        case idle
        case working(String)
        case done
        case failed(String)

        var isBusy: Bool {
            if case .working = self { return true }
            return false
        }
    }
}
