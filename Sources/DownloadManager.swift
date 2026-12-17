import AppKit
import Foundation
import WebKit

@MainActor
protocol DownloadManagerDelegate: AnyObject {
    func downloadManagerDidStart(filename: String)
    func downloadManagerDidFinish(fileURL: URL)
    func downloadManagerDidFail(filename: String, error: Error)
}

@MainActor
final class DownloadManager: NSObject, WKDownloadDelegate {
    weak var delegate: DownloadManagerDelegate?

    private var activeDestinations: [ObjectIdentifier: URL] = [:]

    func attach(to download: WKDownload) {
        download.delegate = self
    }

    nonisolated func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping @MainActor @Sendable (URL?) -> Void
    ) {
        MainActor.assumeIsolated {
            let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

            let cleanName = suggestedFilename.isEmpty
                ? (response.suggestedFilename ?? "Moodle-Download")
                : suggestedFilename

            let destination = uniqueDestinationURL(in: downloadsDir, filename: cleanName)
            activeDestinations[ObjectIdentifier(download)] = destination
            delegate?.downloadManagerDidStart(filename: destination.lastPathComponent)
            completionHandler(destination)
        }
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        Task { @MainActor in
            let key = ObjectIdentifier(download)
            if let destination = activeDestinations.removeValue(forKey: key) {
                delegate?.downloadManagerDidFinish(fileURL: destination)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        Task { @MainActor in
            let key = ObjectIdentifier(download)
            let name = activeDestinations.removeValue(forKey: key)?.lastPathComponent ?? "Download"
            delegate?.downloadManagerDidFail(filename: name, error: error)
        }
    }

    private func uniqueDestinationURL(in directory: URL, filename: String) -> URL {
        let fm = FileManager.default
        let safeFilename = filename.replacingOccurrences(of: "/", with: "-")
        let candidate = directory.appendingPathComponent(safeFilename)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }

        let base = (safeFilename as NSString).deletingPathExtension
        let ext = (safeFilename as NSString).pathExtension

        var index = 1
        while true {
            let numbered = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            let url = directory.appendingPathComponent(numbered)
            if !fm.fileExists(atPath: url.path) {
                return url
            }
            index += 1
        }
    }
}
