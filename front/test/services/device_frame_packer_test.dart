import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:front/services/device_frame_packer.dart';

void main() {
  group('outputSize', () {
    test('가로를 목표 크기로 맞추고 짝수로 만든다', () {
      expect(DeviceFramePacker.outputSize(352, 288, 240), (240, 196));
      expect(DeviceFramePacker.outputSize(320, 240, 240), (240, 180));
    });

    test('원본이 더 작으면 원본 크기', () {
      expect(DeviceFramePacker.outputSize(161, 121, 240), (160, 120));
    });

    test('너무 작으면 null', () {
      expect(DeviceFramePacker.outputSize(1, 1, 240), isNull);
    });
  });

  test('NV12(iOS) U·V를 나눠 I420으로 줄인다', () {
    // 4x2 원본 → 2x2 출력. Y는 열 번호, U=100, V=200
    const w = 4, h = 2;
    final y = Uint8List.fromList([0, 1, 2, 3, 0, 1, 2, 3]);
    final uv = Uint8List.fromList([100, 200, 100, 200]); // 2x1 색 화소, U·V 번갈아
    final out = DeviceFramePacker.packI420(
      srcWidth: w,
      srcHeight: h,
      outWidth: 2,
      outHeight: 2,
      y: PlaneView(y, w, 1, 0),
      u: PlaneView(uv, 4, 2, 0),
      v: PlaneView(uv, 4, 2, 1),
    );
    expect(out.length, 2 * 2 * 3 ~/ 2);
    expect(out.sublist(0, 4), [0, 2, 0, 2]); // 한 칸 건너 Y
    expect(out[4], 100); // U
    expect(out[5], 200); // V
  });

  test('BGRA를 줄인다', () {
    final src = Uint8List.fromList([
      1, 2, 3, 4, 5, 6, 7, 8, //
      9, 10, 11, 12, 13, 14, 15, 16,
    ]);
    final out = DeviceFramePacker.packBgra(
      srcWidth: 2,
      srcHeight: 2,
      outWidth: 2,
      outHeight: 2,
      bytes: src,
      bytesPerRow: 8,
    );
    expect(out, src);
  });
}
