import CoreGraphics
import Foundation
import Vision

enum TextRecognizer {
    /// Recognizes text in an image, preferring the user's languages plus Turkish and English.
    static func recognize(_ image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            let supported = Set((try? request.supportedRecognitionLanguages()) ?? [])
            var preferred: [String] = []
            for lang in Locale.preferredLanguages + ["tr-TR", "en-US"] {
                if supported.contains(lang), !preferred.contains(lang) {
                    preferred.append(lang)
                } else if let base = lang.split(separator: "-").first.map(String.init),
                          let match = supported.first(where: { $0.hasPrefix(base) }),
                          !preferred.contains(match) {
                    preferred.append(match)
                }
            }
            if !preferred.isEmpty { request.recognitionLanguages = preferred }

            try VNImageRequestHandler(cgImage: image).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n")
        }.value
    }
}
