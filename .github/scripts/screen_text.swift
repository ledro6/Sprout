// OCR is a review aid, not a pass/fail test for clipping.
import Foundation
import Vision

var lines: [String] = []
for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["ru-RU", "en-US"]
    request.minimumTextHeight = 0.008
    try VNImageRequestHandler(url: url, options: [:]).perform([request])
    let words = (request.results ?? []).compactMap {
        $0.topCandidates(1).first?.string
    }.joined(separator: " ")
    let line = "\(url.lastPathComponent) \(words.isEmpty ? "No OCR text" : words)"
    lines.append(line)
    print(line)
}
for first in stride(from: 0, to: lines.count, by: 6) {
    print("::notice::" + lines.dropFirst(first).prefix(6).joined(separator: " / "))
}
