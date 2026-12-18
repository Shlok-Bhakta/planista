import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct PickedBytes {
    var data: Data
    var filename: String
    var type: UTType?
}

@MainActor
final class SystemPicker: NSObject {
    static let shared = SystemPicker()

    private var fileDone: CheckedContinuation<URL?, Never>?
    private var photoDone: CheckedContinuation<PickedBytes?, Error>?

    func pickFile() async -> URL? {
        if fileDone != nil {
            fileDone?.resume(returning: nil)
            fileDone = nil
        }
        guard let host = Self.topViewController() else { return nil }
        return await withCheckedContinuation { continuation in
            fileDone = continuation
            let picker = UIDocumentPickerViewController(
                forOpeningContentTypes: Self.fileTypes,
                asCopy: true
            )
            picker.allowsMultipleSelection = false
            picker.shouldShowFileExtensions = true
            picker.delegate = self
            host.present(picker, animated: true)
        }
    }

    func pickPhoto() async throws -> PickedBytes? {
        if photoDone != nil {
            photoDone?.resume(returning: nil)
            photoDone = nil
        }
        guard let host = Self.topViewController() else { return nil }
        return try await withCheckedThrowingContinuation { continuation in
            photoDone = continuation
            var config = PHPickerConfiguration()
            config.filter = .any(of: [.images, .videos, .livePhotos])
            config.selectionLimit = 1
            config.preferredAssetRepresentationMode = .current
            let picker = PHPickerViewController(configuration: config)
            picker.delegate = self
            host.present(picker, animated: true)
        }
    }

    private static let fileTypes: [UTType] = [
        .data,
        .image,
        .movie,
        .audio,
        .text,
        .pdf,
        .archive,
        .spreadsheet,
        .presentation,
        .sourceCode,
        .json,
        .xml,
        .html,
        .epub,
        .rtf,
        .gif,
        .png,
        .jpeg,
        .heic,
        .mpeg4Movie,
        .quickTimeMovie,
        .mp3,
        .wav,
        .aiff,
        .commaSeparatedText,
        .package,
    ]

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private func finishFile(_ url: URL?) {
        fileDone?.resume(returning: url)
        fileDone = nil
    }

    private func finishPhoto(_ result: Result<PickedBytes?, Error>) {
        photoDone?.resume(with: result)
        photoDone = nil
    }

    private func loadPhoto(from provider: NSItemProvider) {
        if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
            copyFile(from: provider, type: .movie)
            return
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier) {
            loadData(from: provider, type: .gif)
            return
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            loadData(from: provider, type: .image)
            return
        }
        finishPhoto(.failure(PlanistaError.emptyFile))
    }

    private func loadData(from provider: NSItemProvider, type: UTType) {
        provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { [weak self] data, error in
            Task { @MainActor in
                if let error {
                    self?.finishPhoto(.failure(error))
                    return
                }
                guard let data, !data.isEmpty else {
                    self?.finishPhoto(.failure(PlanistaError.emptyFile))
                    return
                }
                let resolved = Self.resolvedType(data: data, hinted: type, name: provider.suggestedName)
                let filename = Self.filename(suggested: provider.suggestedName, type: resolved, fallback: "photo")
                self?.finishPhoto(.success(PickedBytes(data: data, filename: filename, type: resolved)))
            }
        }
    }

    private func copyFile(from provider: NSItemProvider, type: UTType) {
        provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { [weak self] url, error in
            if let error {
                Task { @MainActor in self?.finishPhoto(.failure(error)) }
                return
            }
            guard let url else {
                Task { @MainActor in self?.finishPhoto(.failure(PlanistaError.emptyFile)) }
                return
            }
            do {
                let data = try Self.copyContents(of: url)
                let resolved = UTType(filenameExtension: url.pathExtension) ?? type
                let filename = Self.filename(
                    suggested: provider.suggestedName ?? url.lastPathComponent,
                    type: resolved,
                    fallback: "video"
                )
                let picked = PickedBytes(data: data, filename: filename, type: resolved)
                Task { @MainActor in self?.finishPhoto(.success(picked)) }
            } catch {
                Task { @MainActor in self?.finishPhoto(.failure(error)) }
            }
        }
    }

    nonisolated static func readPickedFile(at url: URL) throws -> PickedBytes {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var data: Data?
        var coordinatorError: NSError?
        var readError: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatorError) { coordinated in
            do {
                data = try Data(contentsOf: coordinated)
            } catch {
                readError = error
            }
        }
        if let coordinatorError {
            throw coordinatorError
        }
        if let readError {
            throw readError
        }
        guard let data, !data.isEmpty else {
            throw PlanistaError.emptyFile
        }
        let type = UTType(filenameExtension: url.pathExtension)
        return PickedBytes(data: data, filename: url.lastPathComponent, type: type)
    }

    nonisolated private static func copyContents(of url: URL) throws -> Data {
        let dest = FileManager.default.temporaryDirectory
            .appending(component: UUID().uuidString, directoryHint: .notDirectory)
            .appendingPathExtension(url.pathExtension)
        try FileManager.default.copyItem(at: url, to: dest)
        let data = try Data(contentsOf: dest)
        try? FileManager.default.removeItem(at: dest)
        if data.isEmpty {
            throw PlanistaError.emptyFile
        }
        return data
    }

    nonisolated private static func filename(suggested: String?, type: UTType?, fallback: String) -> String {
        let ext = type?.preferredFilenameExtension
        if var name = suggested, !name.isEmpty {
            if let ext, (name as NSString).pathExtension.isEmpty {
                name += ".\(ext)"
            }
            return name
        }
        if let ext {
            return "\(fallback).\(ext)"
        }
        return fallback
    }

    nonisolated private static func resolvedType(data: Data, hinted: UTType, name: String?) -> UTType {
        if let ext = name.flatMap({ ($0 as NSString).pathExtension }).flatMap({ UTType(filenameExtension: $0) }) {
            return ext
        }
        if hinted == .image {
            if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return .png }
            if data.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
            if data.count > 12, Data(data[4..<12]) == Data("ftypheic".utf8) { return .heic }
            if data.starts(with: [0x47, 0x49, 0x46]) { return .gif }
        }
        return hinted
    }
}

extension SystemPicker: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finishFile(urls.first)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finishFile(nil)
    }
}

extension SystemPicker: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            finishPhoto(.success(nil))
            return
        }
        loadPhoto(from: provider)
    }
}
