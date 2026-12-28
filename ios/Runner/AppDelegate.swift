import AVFoundation
import CoreVideo
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var reelEncoder: ReelVideoEncoder?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "dev.vishnupriyan.travel_timeline/reel_encoder",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let encoder = ReelVideoEncoder()
    self.reelEncoder = encoder

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "start":
        guard let args = call.arguments as? [String: Any],
              let path = args["path"] as? String,
              let width = args["width"] as? Int,
              let height = args["height"] as? Int,
              let fps = args["fps"] as? Int else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing encoder arguments", details: nil))
          return
        }
        encoder.start(path: path, width: width, height: height, fps: fps, completion: result)

      case "appendFrame":
        guard let args = call.arguments as? [String: Any],
              let bytes = args["rgba"] as? FlutterStandardTypedData else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing RGBA bytes", details: nil))
          return
        }
        encoder.appendFrame(rgbaData: bytes.data, completion: result)

      case "finish":
        encoder.finish(completion: result)

      case "cancel":
        encoder.cancel()
        result(nil)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Hardware-accelerated H.264 MP4 encoder using Apple's AVAssetWriter.
private final class ReelVideoEncoder {
  private let queue = DispatchQueue(label: "dev.vishnupriyan.roamline.reel_encoder")
  private var assetWriter: AVAssetWriter?
  private var videoInput: AVAssetWriterInput?
  private var pixelAdaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var outputURL: URL?
  private var width: Int = 0
  private var height: Int = 0
  private var fps: Int32 = 24
  private var frameIndex: Int64 = 0

  func start(
    path: String,
    width: Int,
    height: Int,
    fps: Int,
    completion: @escaping FlutterResult
  ) {
    queue.async {
      self.cleanup()

      // H.264 requires even dimensions
      let evenW = max(2, width - (width % 2))
      let evenH = max(2, height - (height % 2))
      self.width = evenW
      self.height = evenH
      self.fps = Int32(max(1, fps))
      self.frameIndex = 0

      let url = URL(fileURLWithPath: path)
      self.outputURL = url
      try? FileManager.default.removeItem(at: url)

      do {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
          AVVideoCodecKey: AVVideoCodecType.h264,
          AVVideoWidthKey: evenW,
          AVVideoHeightKey: evenH,
          AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 6_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
          ],
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false

        let attrs: [String: Any] = [
          kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
          kCVPixelBufferWidthKey as String: evenW,
          kCVPixelBufferHeightKey as String: evenH,
          kCVPixelBufferCGImageCompatibilityKey as String: true,
          kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
          assetWriterInput: input,
          sourcePixelBufferAttributes: attrs
        )

        guard writer.canAdd(input) else {
          DispatchQueue.main.async {
            completion(FlutterError(code: "ENCODER_INIT", message: "Cannot add video input", details: nil))
          }
          return
        }
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        self.assetWriter = writer
        self.videoInput = input
        self.pixelAdaptor = adaptor

        DispatchQueue.main.async { completion(true) }
      } catch {
        DispatchQueue.main.async {
          completion(FlutterError(code: "ENCODER_START", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  func appendFrame(rgbaData: Data, completion: @escaping FlutterResult) {
    queue.async {
      guard let writer = self.assetWriter,
            let input = self.videoInput,
            let adaptor = self.pixelAdaptor,
            let pool = adaptor.pixelBufferPool,
            writer.status == .writing else {
        DispatchQueue.main.async {
          completion(FlutterError(code: "NOT_WRITING", message: "Encoder is not active", details: nil))
        }
        return
      }

      // Wait briefly if encoder back-pressure is full
      var retries = 0
      while !input.isReadyForMoreMediaData && retries < 200 {
        Thread.sleep(forTimeInterval: 0.005)
        retries += 1
      }
      if !input.isReadyForMoreMediaData {
        DispatchQueue.main.async {
          completion(FlutterError(code: "BACKPRESSURE", message: "Video input stalled", details: nil))
        }
        return
      }

      var pixelBufferOpt: CVPixelBuffer?
      let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBufferOpt)
      guard status == kCVReturnSuccess, let pixelBuffer = pixelBufferOpt else {
        DispatchQueue.main.async {
          completion(FlutterError(code: "BUFFER_ALLOC", message: "Could not allocate CVPixelBuffer", details: nil))
        }
        return
      }

      CVPixelBufferLockBaseAddress(pixelBuffer, [])
      if let baseAddr = CVPixelBufferGetBaseAddress(pixelBuffer) {
        let dstBytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let srcBytesPerRow = self.width * 4
        let dstPtr = baseAddr.assumingMemoryBound(to: UInt8.self)

        rgbaData.withUnsafeBytes { rawBuf in
          guard let srcPtr = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
          let maxRows = min(self.height, rgbaData.count / max(1, srcBytesPerRow))
          for y in 0..<maxRows {
            let srcRow = srcPtr + y * srcBytesPerRow
            let dstRow = dstPtr + y * dstBytesPerRow
            for x in 0..<self.width {
              let o = x * 4
              // RGBA -> BGRA
              dstRow[o] = srcRow[o + 2]
              dstRow[o + 1] = srcRow[o + 1]
              dstRow[o + 2] = srcRow[o]
              dstRow[o + 3] = srcRow[o + 3]
            }
          }
        }
      }
      CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

      let pts = CMTime(value: self.frameIndex, timescale: self.fps)
      let ok = adaptor.append(pixelBuffer, withPresentationTime: pts)
      self.frameIndex += 1

      DispatchQueue.main.async {
        if ok {
          completion(true)
        } else {
          completion(FlutterError(
            code: "APPEND_FAILED",
            message: writer.error?.localizedDescription ?? "Failed to append frame",
            details: nil
          ))
        }
      }
    }
  }

  func finish(completion: @escaping FlutterResult) {
    queue.async {
      guard let writer = self.assetWriter, let input = self.videoInput else {
        DispatchQueue.main.async { completion(nil) }
        return
      }
      input.markAsFinished()
      let path = self.outputURL?.path
      writer.finishWriting {
        let err = writer.error
        self.cleanup()
        DispatchQueue.main.async {
          if let err = err {
            completion(FlutterError(code: "FINISH_FAILED", message: err.localizedDescription, details: nil))
          } else {
            completion(path)
          }
        }
      }
    }
  }

  func cancel() {
    queue.async {
      self.assetWriter?.cancelWriting()
      if let url = self.outputURL {
        try? FileManager.default.removeItem(at: url)
      }
      self.cleanup()
    }
  }

  private func cleanup() {
    self.pixelAdaptor = nil
    self.videoInput = nil
    self.assetWriter = nil
    self.outputURL = nil
    self.frameIndex = 0
  }
}
