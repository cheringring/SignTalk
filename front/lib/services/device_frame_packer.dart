import 'dart:convert';
import 'dart:typed_data';

import 'package:camera/camera.dart';

/// 디바이스 카메라 프레임을 서버(/api/recognition/frames)로 보낼 모양으로 줄인다.
///
/// 서버 형식은 myproject/api/device_frames.py 참고.
/// YUV420(Android 3평면, iOS NV12 2평면)은 I420으로, BGRA는 BGRA로 줄인다.
/// 가로를 [targetWidth]로 맞추고(가장 가까운 화소), 크기는 짝수로 맞춘다.
class DeviceFramePacker {
  DeviceFramePacker._();

  /// 서버 MediaPipe가 손을 찾기에 충분한 크기. 20fps면 약 1.7MB/s(base64)다.
  static const int targetWidth = 240;

  /// [CameraImage] 한 장 → 서버 프레임 JSON. 지원하지 않는 형식이면 null.
  static Map<String, dynamic>? pack(
    CameraImage image, {
    required int timestampMs,
    required int rotation,
    required bool mirror,
    int width = targetWidth,
  }) {
    final size = outputSize(image.width, image.height, width);
    if (size == null) return null;
    final (outW, outH) = size;

    final Uint8List data;
    final String format;
    if (image.format.group == ImageFormatGroup.yuv420 && image.planes.isNotEmpty) {
      format = 'i420';
      final y = image.planes[0];
      final PlaneView u;
      final PlaneView v;
      if (image.planes.length == 2) {
        // iOS NV12: 두 번째 평면에 U·V가 번갈아 들어 있다
        final uv = image.planes[1];
        final stride = uv.bytesPerPixel ?? 2;
        u = PlaneView(uv.bytes, uv.bytesPerRow, stride, 0);
        v = PlaneView(uv.bytes, uv.bytesPerRow, stride, 1);
      } else if (image.planes.length >= 3) {
        final up = image.planes[1];
        final vp = image.planes[2];
        u = PlaneView(up.bytes, up.bytesPerRow, up.bytesPerPixel ?? 1, 0);
        v = PlaneView(vp.bytes, vp.bytesPerRow, vp.bytesPerPixel ?? 1, 0);
      } else {
        return null;
      }
      data = packI420(
        srcWidth: image.width,
        srcHeight: image.height,
        outWidth: outW,
        outHeight: outH,
        y: PlaneView(y.bytes, y.bytesPerRow, y.bytesPerPixel ?? 1, 0),
        u: u,
        v: v,
      );
    } else if (image.format.group == ImageFormatGroup.bgra8888 &&
        image.planes.isNotEmpty) {
      format = 'bgra';
      final p = image.planes[0];
      data = packBgra(
        srcWidth: image.width,
        srcHeight: image.height,
        outWidth: outW,
        outHeight: outH,
        bytes: p.bytes,
        bytesPerRow: p.bytesPerRow,
      );
    } else {
      return null;
    }

    return {
      't': timestampMs,
      'w': outW,
      'h': outH,
      'format': format,
      'rotation': rotation,
      'mirror': mirror,
      'data': base64Encode(data),
    };
  }

  /// 원본 크기 → 보낼 크기(짝수). 원본이 더 작으면 원본 크기(짝수로 내림).
  static (int, int)? outputSize(int srcWidth, int srcHeight, int width) {
    if (srcWidth < 2 || srcHeight < 2) return null;
    final w = (srcWidth < width ? srcWidth : width) & ~1;
    final h = ((srcHeight * w / srcWidth).round()) & ~1;
    if (w < 2 || h < 2) return null;
    return (w, h);
  }

  /// YUV420 평면 → I420 (Y 전체, U 1/4, V 1/4) 가장 가까운 화소로 줄인다.
  static Uint8List packI420({
    required int srcWidth,
    required int srcHeight,
    required int outWidth,
    required int outHeight,
    required PlaneView y,
    required PlaneView u,
    required PlaneView v,
  }) {
    final out = Uint8List(outWidth * outHeight * 3 ~/ 2);
    var o = 0;
    for (var r = 0; r < outHeight; r++) {
      final sr = r * srcHeight ~/ outHeight;
      for (var c = 0; c < outWidth; c++) {
        out[o++] = y.at(sr, c * srcWidth ~/ outWidth);
      }
    }
    final cw = outWidth ~/ 2;
    final ch = outHeight ~/ 2;
    for (final plane in [u, v]) {
      for (var r = 0; r < ch; r++) {
        // 출력 (2r, 2c) 화소의 원본 위치를 반으로 나눈 것이 색 평면 위치다
        final sr = (2 * r * srcHeight ~/ outHeight) ~/ 2;
        for (var c = 0; c < cw; c++) {
          out[o++] = plane.at(sr, (2 * c * srcWidth ~/ outWidth) ~/ 2);
        }
      }
    }
    return out;
  }

  /// BGRA 한 평면 → BGRA, 가장 가까운 화소로 줄인다.
  static Uint8List packBgra({
    required int srcWidth,
    required int srcHeight,
    required int outWidth,
    required int outHeight,
    required Uint8List bytes,
    required int bytesPerRow,
  }) {
    final out = Uint8List(outWidth * outHeight * 4);
    var o = 0;
    for (var r = 0; r < outHeight; r++) {
      final row = (r * srcHeight ~/ outHeight) * bytesPerRow;
      for (var c = 0; c < outWidth; c++) {
        final i = row + (c * srcWidth ~/ outWidth) * 4;
        out[o++] = bytes[i];
        out[o++] = bytes[i + 1];
        out[o++] = bytes[i + 2];
        out[o++] = bytes[i + 3];
      }
    }
    return out;
  }
}

/// 평면 하나를 (행, 열)로 읽는다. pixelStride·offset으로 NV12의 U·V도 읽는다.
class PlaneView {
  PlaneView(this.bytes, this.bytesPerRow, this.pixelStride, this.offset);

  final Uint8List bytes;
  final int bytesPerRow;
  final int pixelStride;
  final int offset;

  int at(int row, int col) {
    final i = row * bytesPerRow + col * pixelStride + offset;
    return i < bytes.length ? bytes[i] : 128;
  }
}
