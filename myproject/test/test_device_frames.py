"""api/device_frames.py 단위 테스트.

실행: cd myproject && python test/test_device_frames.py -v
"""
import base64
import os
import sys
import unittest

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from api import device_frames as df  # noqa: E402


def marked_image(w=8, h=4):
    """왼쪽 위만 흰색인 BGR 이미지."""
    img = np.zeros((h, w, 3), dtype=np.uint8)
    img[0:2, 0:2] = 255
    return img


def i420_frame(img, t=0, rotation=0, mirror=False):
    yuv = cv2.cvtColor(img, cv2.COLOR_BGR2YUV_I420)
    h, w = img.shape[:2]
    return {'t': t, 'w': w, 'h': h, 'format': 'i420', 'rotation': rotation, 'mirror': mirror,
            'data': base64.b64encode(yuv.tobytes()).decode()}


def bright_corner(img):
    g = img.mean(axis=2)
    ys, xs = np.nonzero(g > 128)
    h, w = g.shape
    return ('top' if ys.mean() < h / 2 else 'bottom') + '-' + ('left' if xs.mean() < w / 2 else 'right')


class OrientTest(unittest.TestCase):
    def setUp(self):
        os.environ.pop('DEVICE_CAMERA_ROTATION', None)

    def test_rotations(self):
        img = marked_image()
        self.assertEqual(bright_corner(df.orient_frame(img, 0, False)), 'top-left')
        r90 = df.orient_frame(img, 90, False)
        self.assertEqual(r90.shape[:2], (8, 4))
        self.assertEqual(bright_corner(r90), 'top-right')       # 시계 방향
        self.assertEqual(bright_corner(df.orient_frame(img, 180, False)), 'bottom-right')
        self.assertEqual(bright_corner(df.orient_frame(img, 270, False)), 'bottom-left')
        self.assertEqual(bright_corner(df.orient_frame(img, 0, True)), 'top-right')

    def test_decode_i420(self):
        out = df.decode_frame(i420_frame(marked_image(), rotation=90, mirror=True))
        self.assertEqual(out.shape, (8, 4, 3))
        self.assertEqual(bright_corner(out), 'top-left')         # 90도 회전 후 좌우 반전

    def test_decode_bgra(self):
        bgra = cv2.cvtColor(marked_image(), cv2.COLOR_BGR2BGRA)
        f = {'t': 0, 'w': 8, 'h': 4, 'format': 'bgra', 'data': base64.b64encode(bgra.tobytes()).decode()}
        self.assertEqual(bright_corner(df.decode_frame(f)), 'top-left')

    def test_rotation_override(self):
        os.environ['DEVICE_CAMERA_ROTATION'] = '180'
        try:
            out = df.decode_frame(i420_frame(marked_image(), rotation=90))
            self.assertEqual(bright_corner(out), 'bottom-right')
        finally:
            os.environ.pop('DEVICE_CAMERA_ROTATION')

    def test_bad_frames(self):
        good = i420_frame(marked_image())
        self.assertIsNone(df.decode_frame({**good, 'data': base64.b64encode(b'123').decode()}))
        self.assertIsNone(df.decode_frame({**good, 'w': 7}))
        self.assertIsNone(df.decode_frame({**good, 'w': 4000}))
        self.assertIsNone(df.decode_frame({**good, 'format': 'png'}))
        self.assertIsNone(df.decode_frame({'t': 0}))


class FakeHands:
    def __init__(self):
        self.calls = 0

    def process(self, rgb):
        self.calls += 1

        class R:
            multi_hand_landmarks = None
        return R()


class FakeRecognizer:
    def __init__(self):
        self.times = []

    def process(self, t, landmarks):
        self.times.append(t)


class SessionTest(unittest.TestCase):
    def test_frames_in_order_and_late_dropped(self):
        sessions = df.DeviceSessions(FakeRecognizer, FakeHands)
        s = sessions.get('phone-1')
        img = marked_image()
        n = df.process_frames(s, [i420_frame(img, t=1000), i420_frame(img, t=1050)])
        self.assertEqual(n, 2)
        n = df.process_frames(s, [i420_frame(img, t=1040), i420_frame(img, t=1100)])  # 1040은 늦게 옴
        self.assertEqual(n, 1)
        self.assertEqual(s['recognizer'].times, [1.0, 1.05, 1.1])

    def test_sessions_are_separate(self):
        sessions = df.DeviceSessions(FakeRecognizer, FakeHands)
        a, b = sessions.get('a'), sessions.get('b')
        self.assertIsNot(a['recognizer'], b['recognizer'])
        self.assertIsNot(a['hands'], b['hands'])
        self.assertIs(sessions.get('a'), a)

    def test_session_limit(self):
        sessions = df.DeviceSessions(FakeRecognizer, FakeHands)
        for i in range(df.MAX_SESSIONS + 5):
            sessions.get(f's{i}')
        self.assertEqual(len(sessions), df.MAX_SESSIONS)


if __name__ == '__main__':
    unittest.main()
