import AVFoundation
import ScreenCaptureKit

/// Records a display (or part of it) to an MP4 file with ScreenCaptureKit + AVAssetWriter.
final class ScreenRecorder: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let outputURL: URL

    private var stream: SCStream?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var sessionStarted = false
    private let queue = DispatchQueue(label: "kadraj.recorder")

    init(outputURL: URL) {
        self.outputURL = outputURL
    }

    /// - Parameters:
    ///   - sourceRect: Area in display points (top-left origin), or nil for the whole display.
    ///   - pointSize: Size of the recorded area in points.
    func start(filter: SCContentFilter, sourceRect: CGRect?, pointSize: CGSize, scale: CGFloat, fps: Int, showsCursor: Bool, captureAudio: Bool) async throws {
        var width = Int((pointSize.width * scale).rounded())
        var height = Int((pointSize.height * scale).rounded())
        width -= width % 2
        height -= height % 2
        width = max(width, 2)
        height = max(height, 2)

        let config = SCStreamConfiguration()
        if let sourceRect { config.sourceRect = sourceRect }
        config.width = width
        config.height = height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        config.showsCursor = showsCursor
        config.queueDepth = 6
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        if captureAudio {
            config.capturesAudio = true
            config.sampleRate = 48_000
            config.channelCount = 2
            config.excludesCurrentProcessAudio = true
        }

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let codec: AVVideoCodecType = (width > 4096 || height > 4096) ? .hevc : .h264
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: Int(Double(width * height) * Double(fps) * 0.12),
            AVVideoExpectedSourceFrameRateKey: fps,
            AVVideoMaxKeyFrameIntervalKey: fps * 2,
        ]
        if codec == .h264 {
            compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
        }
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: compression,
        ])
        video.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { throw CaptureError.noFrames }
        writer.add(video)

        if captureAudio {
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 160_000,
            ])
            audio.expectsMediaDataInRealTime = true
            if writer.canAdd(audio) {
                writer.add(audio)
                audioInput = audio
            }
        }

        guard writer.startWriting() else { throw writer.error ?? CaptureError.noFrames }
        self.writer = writer
        self.videoInput = video

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if captureAudio {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        }
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async throws -> URL {
        if let stream {
            try? await stream.stopCapture()
        }
        stream = nil

        guard let writer else { throw CaptureError.noFrames }
        let started: Bool = queue.sync {
            videoInput?.markAsFinished()
            audioInput?.markAsFinished()
            return sessionStarted
        }
        guard started else {
            writer.cancelWriting()
            throw CaptureError.noFrames
        }
        // Extend the last frame up to "now" so static screens keep their full duration.
        writer.endSession(atSourceTime: CMClockGetTime(CMClockGetHostTimeClock()))
        await writer.finishWriting()
        if writer.status == .failed { throw writer.error ?? CaptureError.noFrames }
        return outputURL
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid, let writer, writer.status == .writing else { return }
        switch type {
        case .screen:
            guard
                let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                let statusRaw = attachments.first?[.status] as? Int,
                let status = SCFrameStatus(rawValue: statusRaw),
                status == .complete,
                let videoInput
            else { return }
            if !sessionStarted {
                writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
                sessionStarted = true
            }
            if videoInput.isReadyForMoreMediaData {
                videoInput.append(sampleBuffer)
            }
        case .audio:
            guard sessionStarted, let audioInput, audioInput.isReadyForMoreMediaData else { return }
            audioInput.append(sampleBuffer)
        default:
            break
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("Kadraj recording stopped with error: \(error)")
    }
}
