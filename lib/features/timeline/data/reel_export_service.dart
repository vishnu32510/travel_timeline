import 'dart:io';
import 'dart:ui' as ui;

import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_share/code_store_share.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

/// Handles capturing the live 9:16 Editorial Atlas stage into either:
/// 1. A crisp high-res Shareable Summary Card PNG, or
/// 2. A hardware-encoded H.264 MP4 Reel video (AVAssetWriter on iOS, MediaCodec on Android).
class ReelExportService {
  static const MethodChannel _channel = MethodChannel(
    'dev.vishnupriyan.travel_timeline/reel_encoder',
  );

  bool _cancelled = false;

  bool get supportsNativeMp4 =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  void cancelExport() {
    _cancelled = true;
    if (supportsNativeMp4) {
      _channel.invokeMethod<void>('cancel').catchError((_) {});
    }
  }

  /// Captures the [boundaryKey] widget as a crisp PNG, optionally saves to Photos,
  /// and returns the saved temp file path.
  Future<String> captureSummaryPng({
    required GlobalKey boundaryKey,
    bool saveToGallery = true,
    double pixelRatio = 2.5,
  }) async {
    await _waitForFrame();
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Map stage is not ready to capture.');
    }

    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    final ByteData? byteData = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    image.dispose();
    if (byteData == null) {
      throw StateError('Could not encode PNG image.');
    }

    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final filePath = '${dir.path}/roamline_summary_$ts.png';
    final file = File(filePath);
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

    if (saveToGallery && !kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      await Gal.putImage(filePath);
    }
    return filePath;
  }

  /// Deterministically steps through the timeline replay via [stepFrame] and
  /// encodes every captured frame into an H.264 MP4 Reel video.
  Future<String?> exportReelMp4({
    required GlobalKey boundaryKey,
    required bool Function(double dtSeconds) stepFrame,
    required ValueChanged<double> onProgress,
    int fps = 24,
    int maxDurationSeconds = 18,
    bool saveToGallery = true,
  }) async {
    if (!supportsNativeMp4) {
      throw UnsupportedError(
        'Native MP4 export is available on iOS and Android devices.',
      );
    }

    _cancelled = false;
    await _waitForFrame();

    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      throw StateError('Map stage is not ready to record.');
    }

    // Target crisp ~720p-width 9:16 portrait video for fast, sharp Reels
    final logicalSize = boundary.size;
    final pixelRatio = (720.0 / logicalSize.width).clamp(1.2, 2.0);

    // Probe first frame dimensions so native encoder matches exact RGBA byte layout
    final firstImg = await boundary.toImage(pixelRatio: pixelRatio);
    final rawW = firstImg.width;
    final rawH = firstImg.height;
    final evenW = rawW - (rawW % 2);
    final evenH = rawH - (rawH % 2);
    firstImg.dispose();

    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outPath = '${dir.path}/roamline_reel_$ts.mp4';

    await _channel.invokeMethod<bool>('start', {
      'path': outPath,
      'width': evenW,
      'height': evenH,
      'fps': fps,
    });

    final dt = 1.0 / fps;
    final maxFrames = fps * maxDurationSeconds;
    int captured = 0;

    try {
      while (captured < maxFrames && !_cancelled) {
        await _waitForFrame();
        if (_cancelled) break;

        final curBoundary =
            boundaryKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (curBoundary == null) break;

        final img = await curBoundary.toImage(pixelRatio: pixelRatio);
        final rgbaData = await img.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final imgW = img.width;
        final imgH = img.height;
        img.dispose();

        if (rgbaData != null) {
          final bytes = _cropEvenRgba(
            rgbaData.buffer.asUint8List(),
            imgW,
            imgH,
            evenW,
            evenH,
          );
          await _channel.invokeMethod<bool>('appendFrame', {'rgba': bytes});
        }

        captured++;
        final hasMore = stepFrame(dt);
        onProgress((captured / maxFrames).clamp(0.02, 0.96));

        if (!hasMore) {
          // Hold final conquered summary frame cleanly for ~1.25s
          final holdFrames = (fps * 1.25).round();
          for (int h = 0; h < holdFrames && !_cancelled; h++) {
            await _waitForFrame();
            final finBoundary =
                boundaryKey.currentContext?.findRenderObject()
                    as RenderRepaintBoundary?;
            if (finBoundary == null) break;
            final finImg = await finBoundary.toImage(pixelRatio: pixelRatio);
            final finRgba = await finImg.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            final fw = finImg.width;
            final fh = finImg.height;
            finImg.dispose();
            if (finRgba != null) {
              final bytes = _cropEvenRgba(
                finRgba.buffer.asUint8List(),
                fw,
                fh,
                evenW,
                evenH,
              );
              await _channel.invokeMethod<bool>('appendFrame', {'rgba': bytes});
            }
          }
          break;
        }
      }

      if (_cancelled) {
        await _channel.invokeMethod<void>('cancel');
        return null;
      }

      onProgress(0.98);
      final encodedPath = await _channel.invokeMethod<String>('finish');
      if (encodedPath == null || !File(encodedPath).existsSync()) {
        throw StateError('Failed to finalize MP4 file.');
      }

      if (saveToGallery) {
        await Gal.putVideo(encodedPath);
      }
      onProgress(1.0);
      return encodedPath;
    } catch (e) {
      await _channel.invokeMethod<void>('cancel').catchError((_) {});
      rethrow;
    }
  }

  /// Opens the native system share sheet for an exported MP4 or PNG.
  Future<void> shareExportedFile(String filePath, {required bool isVideo}) async {
    final share = getIt<IShareService>();
    await share.shareFiles(
      filePaths: [filePath],
      text: isVideo
          ? 'My travel replay on RoamLine: Timeline Visualizer'
          : 'My unlocked states & countries on RoamLine',
    );
  }

  static Future<void> _waitForFrame() async {
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 12));
  }

  static Uint8List _cropEvenRgba(
    Uint8List src,
    int srcW,
    int srcH,
    int targetW,
    int targetH,
  ) {
    if (srcW == targetW && srcH == targetH) return src;
    final out = Uint8List(targetW * targetH * 4);
    final copyW = srcW < targetW ? srcW : targetW;
    final copyH = srcH < targetH ? srcH : targetH;
    for (int y = 0; y < copyH; y++) {
      final srcOff = y * srcW * 4;
      final dstOff = y * targetW * 4;
      out.setRange(dstOff, dstOff + copyW * 4, src, srcOff);
    }
    return out;
  }
}
