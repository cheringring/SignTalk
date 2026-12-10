"""디바이스 카메라(휴대폰) 프레임 처리.

앱은 카메라 이미지 스트림을 20fps로 솎고 160px 정도로 줄여 묶음으로 보낸다
(main.dart _onCameraImage). 서버는 기기마다 MediaPipe와 LiveRecognizer를 따로 두고
서버 카메라 스트림과 같은 방식으로 글자를 확정한다.

프레임 형식 (JSON 한 장)
  t        촬영 시각(ms). 기기 시계 기준이면 된다. 같은 세션 안에서만 비교한다.
  w, h     보낸 이미지 크기
  format   'i420' (Y 평면, U 평면, V 평면) 또는 'bgra'
  data     base64
  rotation 이미지를 시계 방향으로 돌려야 바로 서는 각도 (0/90/180/270, 카메라 sensorOrientation)
  mirror   전면 카메라면 true. 학습 데이터(웹캠 좌우 반전)와 맞추려고 좌우를 뒤집는다.

회전·반전 방향은 기기·플랫폼마다 다를 수 있다(실기기에서 아직 확인하지 않았다).
서버 로그의 "손목이 아래: False"가 손을 세웠는데도 나오면 회전이 틀린 것이다.
환경 변수 DEVICE_CAMERA_ROTATION(0/90/180/270), DEVICE_CAMERA_MIRROR(true/false)로 강제할 수 있다.
반전이 맞는지는 ㅏ(오른쪽)·ㅓ(왼쪽)처럼 방향만 다른 글자가 바뀌어 나오는지로 확인한다.
"""
import base64
import os
import threading
import time

import cv2
import numpy as np

MAX_SIDE = 640
MAX_FRAMES_PER_REQUEST = 30
SESSION_IDLE_SEC = 60
MAX_SESSIONS = 20

_ROTATE = {90: cv2.ROTATE_90_CLOCKWISE, 180: cv2.ROTATE_180, 270: cv2.ROTATE_90_COUNTERCLOCKWISE}


def rotation_override():
    value = os.environ.get('DEVICE_CAMERA_ROTATION')
    if value is None or value.strip() == '':
        return None
    return int(value) % 360


def mirror_override():
    value = os.environ.get('DEVICE_CAMERA_MIRROR')
    if value is None or value.strip() == '':
        return None
    return value.strip().lower() in ('1', 'true', 'yes')


def orient_frame(img, rotation, mirror):
    """시계 방향으로 rotation만큼 돌린 뒤, mirror면 좌우를 뒤집는다."""
    rotation = int(rotation) % 360
    if rotation in _ROTATE:
        img = cv2.rotate(img, _ROTATE[rotation])
    if mirror:
        img = cv2.flip(img, 1)
    return img


def decode_frame(frame):
    """프레임 dict → 바로 선(필요하면 좌우 반전한) BGR 이미지. 잘못된 프레임이면 None."""
    try:
        w, h = int(frame['w']), int(frame['h'])
        if not (0 < w <= MAX_SIDE and 0 < h <= MAX_SIDE) or w % 2 or h % 2:
            return None
        raw = base64.b64decode(frame['data'])
        fmt = frame.get('format', 'i420')
        if fmt == 'i420':
            if len(raw) != w * h * 3 // 2:
                return None
            yuv = np.frombuffer(raw, dtype=np.uint8).reshape(h * 3 // 2, w)
            img = cv2.cvtColor(yuv, cv2.COLOR_YUV2BGR_I420)
        elif fmt == 'bgra':
            if len(raw) != w * h * 4:
                return None
            img = cv2.cvtColor(np.frombuffer(raw, dtype=np.uint8).reshape(h, w, 4), cv2.COLOR_BGRA2BGR)
        else:
            return None
        override = rotation_override()
        rotation = override if override is not None else int(frame.get('rotation', 0))
        m_override = mirror_override()
        mirror = m_override if m_override is not None else bool(frame.get('mirror', False))
        return orient_frame(img, rotation, mirror)
    except (KeyError, ValueError, TypeError):
        return None


class DeviceSessions:
    """기기(세션 id)마다 MediaPipe Hands와 LiveRecognizer를 둔다.
    MediaPipe는 프레임 사이 손을 추적하므로 여러 기기가 하나를 같이 쓰면 안 된다."""

    def __init__(self, make_recognizer, make_hands):
        self._make_recognizer = make_recognizer
        self._make_hands = make_hands
        self._sessions = {}
        self._lock = threading.Lock()

    def get(self, session_id):
        now = time.time()
        with self._lock:
            for sid in [s for s, v in self._sessions.items() if now - v['seen'] > SESSION_IDLE_SEC]:
                self._close(sid)
            session = self._sessions.get(session_id)
            if session is None:
                if len(self._sessions) >= MAX_SESSIONS:
                    oldest = min(self._sessions, key=lambda s: self._sessions[s]['seen'])
                    self._close(oldest)
                session = {
                    'recognizer': self._make_recognizer(),
                    'hands': self._make_hands(),
                    'lock': threading.Lock(),
                    'last_t': None,
                    'seen': now,
                    'logged_shape': False,
                }
                self._sessions[session_id] = session
            session['seen'] = now
            return session

    def _close(self, session_id):
        session = self._sessions.pop(session_id, None)
        if session is not None and hasattr(session['hands'], 'close'):
            try:
                session['hands'].close()
            except Exception:
                pass

    def __len__(self):
        return len(self._sessions)


def process_frames(session, frames):
    """세션에 프레임 묶음을 넣는다. 반환: 처리한 프레임 수."""
    recognizer, hands = session['recognizer'], session['hands']
    done = 0
    for frame in frames[-MAX_FRAMES_PER_REQUEST:]:
        try:
            t = float(frame['t']) / 1000.0
        except (KeyError, ValueError, TypeError):
            continue
        if session['last_t'] is not None and t <= session['last_t']:
            continue   # 늦게 도착한 프레임은 버린다
        img = decode_frame(frame)
        if img is None:
            continue
        session['last_t'] = t
        result = hands.process(cv2.cvtColor(img, cv2.COLOR_BGR2RGB))
        landmarks = None
        if result.multi_hand_landmarks:
            lms = result.multi_hand_landmarks[0].landmark
            landmarks = [(p.x, p.y) for p in lms]
            if not session['logged_shape']:
                # 회전 확인용: 손을 세웠을 때 손목(0)이 가운데 손가락 뿌리(9)보다 아래(y가 큼)여야 한다
                up = lms[0].y > lms[9].y
                print(f"📱 디바이스 프레임 {img.shape[1]}x{img.shape[0]}, "
                      f"회전 {frame.get('rotation')} 반전 {frame.get('mirror')} "
                      f"(환경 변수 회전 {rotation_override()}, 반전 {mirror_override()}), 손목이 아래: {up}")
                session['logged_shape'] = True
        recognizer.process(t, landmarks)
        done += 1
    return done
