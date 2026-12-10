"""서버 카메라 스트림용 실시간 인식 파이프라인.

app.py의 영상 루프가 카메라 프레임마다 process()를 부르고, 앱은
/api/recognition/current 로 확정된 글자(commit)를 받아 간다.
평가 스크립트(ksl_model_train/evaluate_recognition.py)도 같은 클래스를 쓴다.
그래서 이 파일은 numpy만 쓰고 TensorFlow·MediaPipe·Flask를 import하지 않는다.

하는 일
1. 시퀀스 모델 입력을 녹화 스크립트(capture_sequence.py)와 같은 방식으로 만든다.
   - 프레임 간격: 20fps에 맞춰 표본을 뽑는다.
   - 창 길이: 16프레임. 첫 프레임의 dx·dy는 0(녹화 시작 때와 같다).
2. 쌍자음·복합모음은 시퀀스 모델로 판정한다.
   - 움직임이 거의 없으면 판정하지 않는다(시퀀스 모델에는 "정지" 분류가 없다).
   - 시퀀스 모델은 손목·검지 끝만 보므로, 같은 창 동안 정적 모델이 본 손 모양으로
     후보를 고른다(ㄲ이면 ㄱ 모양, ㅘ이면 ㅗ·ㅏ 모양). USE_SHAPE_HINT로 끌 수 있다.
3. 글자 경계: 같은 글자가 STATIC_STABLE_SEC 동안 유지되고 손이 멈춰 있으면 확정한다.
   확정한 글자는 손을 내리거나(RELEASE_SEC) 다른 글자를 확정하기 전에는 다시 받지 않는다.

아래 임계값은 학습 데이터 통계로 잡은 시작값이다. 평가 세트로 조정해야 한다.
"""
import threading
from collections import deque

import numpy as np

# ==== 녹화 스크립트와 맞춰야 하는 값 (capture_sequence.py) ====
SEQ_LANDMARKS = (0, 8)          # 손목, 검지 끝
SEQ_FPS = 20                    # FPS_TARGET
SEQ_FRAME_INTERVAL = 1.0 / SEQ_FPS
WINDOW_FRAMES = 16              # WINDOW_FRAMES

# ==== 판정 임계값 (평가 세트로 조정) ====
MIN_WINDOW_FRAMES = 12          # 학습 데이터도 손이 빠진 프레임이 있어 7–16프레임이다
STATIC_CONF = 0.6               # 정적 모델 신뢰도 하한 (기존 app.py와 같음)
STATIC_STABLE_SEC = 0.35        # 이 시간 동안 같은 글자가 나와야 확정
STATIC_MOTION_FRAMES = 6        # 손이 멈췄는지 볼 최근 프레임 수
STATIC_MAX_MOTION = 0.02        # 최근 프레임 평균 이동량(spd_sum)이 이보다 크면 "움직이는 중" → 정적 글자 안정 시간을 다시 센다
SEQ_MIN_MOTION = 0.015          # 창 평균 이동량이 이보다 작으면 시퀀스 판정 안 함 (학습 데이터 최솟값 ㅘ 0.019)
SEQ_GROUP_CONF = 0.7            # 쌍자음 묶음 / 복합모음 묶음 확률 합의 하한
SEQ_STRONG_CONF = 0.9           # 복합모음은 손 모양 근거가 약해도 이 이상이면 받아들임
DOUBLE_NEEDS_SHAPE = True       # 쌍자음끼리는 손 모양만 달라서 시퀀스 모델(2점)만으로는 고를 수 없다
SHAPE_MIN_SUPPORT = 0.25        # 창 안에서 구성 자모 모양이 보인 프레임 비율 하한
SEQ_CONFIRM = 2                 # 연속 몇 번 같은 결과가 나와야 확정
SEQ_PREDICT_EVERY = 2           # 표본 몇 개마다 시퀀스 모델을 돌릴지 (20fps → 10Hz)
PENDING_STILL_SEC = 0.5         # ㄱ·ㅗ처럼 쌍자음·복합모음의 첫 모양인 글자는 확정 뒤 이만큼 더 멈춰 있어야 받는다
PENDING_MAX_SEC = 2.0           # 보류 글자를 기다리는 최대 시간
PENDING_MAX_MOTION_SEC = 0.4    # 보류 중 이보다 오래 움직였는데 시퀀스로 판정되지 않으면 보류 글자를 버린다
RELEASE_SEC = 0.25              # 손이 이 시간 이상 안 보이면 "손을 내림"
NO_LETTER_RELEASE_SEC = 0.5     # 손은 보이지만 글자가 없는 상태가 이만큼 이어져도 "손을 바꿈"
DISPLAY_HOLD_SEC = 1.0          # 확정한 글자를 화면에 보여 주는 시간
USE_SHAPE_HINT = True
MAX_COMMITS = 50

DOUBLE_CONSONANTS = {'ㄲ': ('ㄱ',), 'ㄸ': ('ㄷ',), 'ㅃ': ('ㅂ',), 'ㅆ': ('ㅅ',), 'ㅉ': ('ㅈ',)}
COMPOUND_VOWELS = {'ㅘ': ('ㅗ', 'ㅏ'), 'ㅙ': ('ㅗ', 'ㅐ'), 'ㅝ': ('ㅜ', 'ㅓ'), 'ㅞ': ('ㅜ', 'ㅔ')}
SIGN_COMPONENTS = {**DOUBLE_CONSONANTS, **COMPOUND_VOWELS}
SEQUENCE_SIGNS = tuple(SIGN_COMPONENTS)
# 쌍자음·복합모음의 첫 모양. 이 글자는 바로 확정하지 않고 보류한다(ㄱ 다음에 움직이면 ㄲ).
PREFIX_LETTERS = frozenset(comps[0] for comps in SIGN_COMPONENTS.values())
# 보류한 ㅗ·ㅜ 다음에 이 모음이 멈춰 보이면 복합모음으로 합친다.
# 단어 퀴즈는 복합모음을 쪼개지 않으므로(jamo_decompose include_complex=False) ㅗ 바로 다음 ㅏ는 ㅘ뿐이다.
COMPOSE_VOWELS = {comps: sign for sign, comps in COMPOUND_VOWELS.items()}


# ==== 특징 계산 ====

def frame_features(points, prev_points):
    """한 프레임의 시퀀스 특징 (capture_sequence.py 173–194행과 같은 계산).

    points, prev_points: {랜드마크 번호: (x, y)}. prev_points가 없으면 dx·dy는 0.
    반환: 랜드마크마다 [x, y, dx, dy, spd_sum] (spd_sum은 이 프레임 전체 합)
    """
    per_lm = []
    spd_sum_total = 0.0
    for lm_id in SEQ_LANDMARKS:
        x, y = points[lm_id]
        dx = dy = 0.0
        if prev_points is not None and lm_id in prev_points:
            dx = x - prev_points[lm_id][0]
            dy = y - prev_points[lm_id][1]
        spd_sum_total += abs(dx) + abs(dy)
        per_lm.append((x, y, dx, dy))

    features = []
    for x, y, dx, dy in per_lm:
        features.extend([x, y, dx, dy, spd_sum_total])
    return features


def window_features(points_list):
    """프레임 목록 → (프레임 수, 10) 특징. 녹화처럼 첫 프레임은 dx·dy가 0이다."""
    rows = []
    prev = None
    for points in points_list:
        rows.append(frame_features(points, prev))
        prev = points
    return np.asarray(rows, dtype=np.float32)


def pad_and_normalize(features, max_timesteps, mean=None, std=None):
    """학습 때처럼 뒤를 0으로 채운 뒤 정규화한다(train_sequence_model.py 186–213행)."""
    n = min(len(features), max_timesteps)
    arr = np.zeros((1, max_timesteps, features.shape[1]), dtype=np.float32)
    arr[0, :n, :] = features[-n:]
    if mean is not None and std is not None:
        arr = (arr - mean) / std
    return arr.astype(np.float32)


def mean_motion(features):
    """창의 평균 이동량. 첫 프레임은 항상 0이라 뺀다."""
    if len(features) < 2:
        return 0.0
    return float(np.mean(features[1:, 4]))


# ==== 모델 감싸기 (TensorFlow는 compile_for_inference 안에서만 import한다) ====

def compile_for_inference(model, input_shape):
    """Keras 모델을 tf.function으로 감싼다. BiLSTM 시퀀스 모델은 즉시 실행이면
    한 번에 약 250ms, 감싸면 약 4ms다(2026-12-10 측정). 결과는 같다."""
    import tensorflow as tf
    fn = tf.function(lambda x: model(x, training=False),
                     input_signature=[tf.TensorSpec(input_shape, tf.float32)])
    return lambda x, training=False: fn(x).numpy()


def build_static_predictor(model, labels, mean=None, std=None):
    """21개 관절 (x, y) → (글자, 신뢰도). recognition.py의 정적 모델 입력과 같다."""
    labels = list(labels)

    def predict(landmarks):
        x = np.asarray([v for p in landmarks for v in p], dtype=np.float32).reshape(1, -1)
        if mean is not None and std is not None:
            x = (x - mean) / std
        probs = np.asarray(model(x, training=False))[0]
        idx = int(np.argmax(probs))
        return str(labels[idx]), float(probs[idx])

    return predict


def build_sequence_predictor(model, max_timesteps, mean=None, std=None):
    """(프레임 수, 10) 특징 → 라벨별 확률."""

    def predict(features):
        x = pad_and_normalize(features, max_timesteps, mean, std)
        return np.asarray(model(x, training=False))[0]

    return predict


def resolve_sequence(probs, labels, static_labels, use_shape_hint=USE_SHAPE_HINT):
    """시퀀스 모델 확률과 창 안의 정적 모델 결과로 쌍자음·복합모음 하나를 고른다.

    반환: (글자 또는 None, 근거 dict)
    """
    p = {str(l): float(v) for l, v in zip(labels, probs)}
    groups = {
        'double': [l for l in p if l in DOUBLE_CONSONANTS],
        'compound': [l for l in p if l in COMPOUND_VOWELS],
    }
    group_p = {g: sum(p[l] for l in ls) for g, ls in groups.items()}
    group = max(group_p, key=group_p.get)
    detail = {'group': group, 'group_confidence': group_p[group], 'probs': p}
    if group_p[group] < SEQ_GROUP_CONF or not groups[group]:
        return None, detail

    candidates = groups[group]
    if not use_shape_hint:
        best = max(candidates, key=p.get)
        return best, {**detail, 'confidence': p[best]}

    n = max(1, len(static_labels))

    def support(sign):
        comps = SIGN_COMPONENTS[sign]
        return sum(1 for s in static_labels if s in comps) / n

    def score(sign):
        return 0.5 * (p[sign] / group_p[group]) + 0.5 * support(sign)

    best = max(candidates, key=score)
    detail.update({'confidence': p[best], 'shape_support': support(best)})
    if support(best) < SHAPE_MIN_SUPPORT:
        strong_ok = p[best] >= SEQ_STRONG_CONF and not (group == 'double' and DOUBLE_NEEDS_SHAPE)
        if not strong_ok:
            return None, detail
    return best, detail


# ==== 실시간 인식기 ====

class LiveRecognizer:
    """카메라 프레임을 받아 글자를 확정한다. 스레드 하나가 process()를 부르고
    다른 스레드가 snapshot()을 읽어도 되도록 잠금을 쓴다."""

    def __init__(self, static_predict, seq_predict=None, seq_labels=None):
        self._static_predict = static_predict
        self._seq_predict = seq_predict
        self._seq_labels = [str(l) for l in seq_labels] if seq_labels is not None else []
        self._lock = threading.Lock()
        self._next_commit_id = 1
        self.commits = deque(maxlen=MAX_COMMITS)
        self.reset()

    # -- 상태 --
    def reset(self):
        self._next_sample_t = None
        self._sample_times = deque(maxlen=SEQ_FPS * 2)
        self._window = deque(maxlen=WINDOW_FRAMES)   # (points, 정적 라벨)
        self._samples_since_seq = 0
        self._hand_lost_since = None
        self._no_letter_since = None
        self._cand_label = None
        self._cand_since = None
        self._blocked = set()
        self._pending = None     # 보류 중인 첫 모양 글자
        self._seq_streak = (None, 0)
        self.current_label = ''
        self.current_confidence = 0.0
        self.last_sequence = None

    # -- 입력 --
    def process(self, t, landmarks):
        """카메라 프레임 하나. landmarks는 21개 (x, y) 또는 손이 없으면 None.
        20fps 표본 시점이 아니면 버리고 False를 돌려준다."""
        if self._next_sample_t is not None and t < self._next_sample_t - 1e-6:
            return False
        if self._next_sample_t is None or t - self._next_sample_t > SEQ_FRAME_INTERVAL:
            self._next_sample_t = t + SEQ_FRAME_INTERVAL   # 처음이거나 많이 밀렸으면 다시 맞춘다
        else:
            self._next_sample_t += SEQ_FRAME_INTERVAL
        with self._lock:
            self._sample_times.append(t)
            self._tick(t, landmarks)
        return True

    def _tick(self, t, landmarks):
        if landmarks is None:
            if self._hand_lost_since is None:
                self._hand_lost_since = t
            if t - self._hand_lost_since >= RELEASE_SEC:
                self._resolve_pending(t)   # 손을 내렸으니 ㄲ은 아니다
                self._blocked.clear()
                self._window.clear()
                self._seq_streak = (None, 0)
            self._cand_label = None
            self.current_label = ''
            self.current_confidence = 0.0
            return
        self._hand_lost_since = None

        label, conf = self._static_predict(landmarks)
        if conf < STATIC_CONF:
            label = None
        self.current_label = label or ''
        self.current_confidence = conf if label else 0.0

        points = {i: tuple(landmarks[i]) for i in SEQ_LANDMARKS}
        self._window.append((points, label))

        # 손은 보이지만 글자가 아닌 상태가 이어지면 손을 바꾼 것으로 본다
        if label is None:
            if self._no_letter_since is None:
                self._no_letter_since = t
            if t - self._no_letter_since >= NO_LETTER_RELEASE_SEC:
                self._blocked.clear()
        else:
            self._no_letter_since = None

        # 정적 글자: 손을 멈춘 채 같은 글자가 STATIC_STABLE_SEC 동안 이어지면 확정
        recent = window_features([p for p, _ in list(self._window)[-STATIC_MOTION_FRAMES:]])
        moving = mean_motion(recent) > STATIC_MAX_MOTION
        self._update_pending(t, label, moving)
        if label != self._cand_label or moving:
            self._cand_label = label
            self._cand_since = t
        if label and t - self._cand_since >= STATIC_STABLE_SEC - 1e-9:
            self._static_ready(label, t, conf)

        # 시퀀스 글자
        self._samples_since_seq += 1
        if (self._seq_predict is not None and len(self._window) >= MIN_WINDOW_FRAMES
                and self._samples_since_seq >= SEQ_PREDICT_EVERY):
            self._samples_since_seq = 0
            self._predict_sequence(t)

    def _predict_sequence(self, t):
        frames = list(self._window)
        feats = window_features([p for p, _ in frames])
        motion = mean_motion(feats)
        info = {'t': t, 'frames': len(frames), 'motion': round(motion, 4), 'moving': motion >= SEQ_MIN_MOTION,
                'predicted': None, 'confidence': 0.0}
        if motion < SEQ_MIN_MOTION:
            self._seq_streak = (None, 0)
            self.last_sequence = info
            return

        probs = self._seq_predict(feats)
        letter, detail = resolve_sequence(probs, self._seq_labels, [s for _, s in frames])
        info.update({'predicted': letter, 'confidence': round(float(detail.get('confidence', 0.0)), 3),
                     'group_confidence': round(float(detail['group_confidence']), 3)})
        if 'shape_support' in detail:
            info['shape_support'] = round(float(detail['shape_support']), 3)
        self.last_sequence = info

        if letter is None:
            self._seq_streak = (None, 0)
            return
        prev, count = self._seq_streak
        count = count + 1 if prev == letter else 1
        self._seq_streak = (letter, count)
        if count >= SEQ_CONFIRM:
            p = self._pending
            if p is not None:
                if p['char'] in SIGN_COMPONENTS[letter]:
                    self._pending = None          # ㄱ 보류 중 ㄲ 동작 → ㄱ은 버린다
                else:
                    self._commit_pending(t)       # 상관없는 글자였으면 먼저 확정
            if self._commit(letter, t, 'sequence', info['confidence']):
                self._window.clear()   # 같은 동작을 다시 세지 않는다
                self._cand_since = t   # 움직임 끝의 손 모양은 다시 멈춘 뒤에야 정적 글자로 센다
            self._seq_streak = (None, 0)

    # -- 보류 글자 (ㄱ을 ㄲ의 시작으로 볼지) --
    def _static_ready(self, label, t, conf):
        """손을 멈춘 채 label이 STATIC_STABLE_SEC 동안 이어졌다."""
        p = self._pending
        if p is not None:
            if label == p['char']:
                if t - p['still_since'] >= PENDING_STILL_SEC - 1e-9:
                    # 움직이지 않고 그대로 있으니 ㄲ이 아니라 ㄱ.
                    # 단, 그 전에 오래 움직였다면 ㄲ 시도가 실패한 것이라 받지 않는다.
                    self._resolve_pending(t)
                return
            composed = COMPOSE_VOWELS.get((p['char'], label))
            if composed is not None:
                self._pending = None
                self._commit(composed, t, 'compose', conf)   # ㅗ → ㅏ = ㅘ
                return
            self._commit_pending(t)   # 다른 글자로 넘어갔으니 앞 글자는 그대로 확정
        if label in self._blocked:
            return
        if label in PREFIX_LETTERS:
            self._pending = {'char': label, 'conf': conf, 'since': t, 'still_since': t,
                             'last_t': t, 'moving_time': 0.0}
            return
        self._commit(label, t, 'static', conf)

    def _update_pending(self, t, label, moving):
        p = self._pending
        if p is None:
            return
        if moving:
            p['moving_time'] += t - p['last_t']
        if moving or label != p['char']:
            p['still_since'] = t
        p['last_t'] = t
        if t - p['since'] >= PENDING_MAX_SEC:
            self._resolve_pending(t)

    def _resolve_pending(self, t):
        """시퀀스로 판정되지 않은 채 보류가 끝남(손을 내림·시간 초과)."""
        p = self._pending
        if p is None:
            return
        if p['moving_time'] <= PENDING_MAX_MOTION_SEC:
            self._commit_pending(t)   # 잠깐 움직였다면 손을 내리는 동작이다
        else:
            # 오래 움직였는데 ㄲ으로 판정되지 않음: ㄲ 시도를 ㄱ으로 받지 않는다
            self._pending = None
            self._blocked = {p['char']}

    def _commit_pending(self, t):
        p, self._pending = self._pending, None
        if p is not None:
            self._commit(p['char'], t, 'static', p['conf'])

    def _commit(self, letter, t, source, confidence):
        if letter in self._blocked:
            return False
        self.commits.append({
            'id': self._next_commit_id,
            'char': letter,
            'source': source,
            'confidence': round(float(confidence), 3),
            't': t,
        })
        self._next_commit_id += 1
        # 확정한 글자와 그 구성 자모는 손을 내리거나 다른 글자를 확정할 때까지 다시 받지 않는다
        self._blocked = {letter, *SIGN_COMPONENTS.get(letter, ())}
        return True

    # -- 출력 --
    @property
    def last_commit_id(self):
        return self._next_commit_id - 1

    def sample_fps(self):
        times = list(self._sample_times)
        if len(times) < 2 or times[-1] <= times[0]:
            return 0.0
        return (len(times) - 1) / (times[-1] - times[0])

    def snapshot(self, now, since=None):
        """API 응답용 상태. since보다 큰 id의 확정 글자만 돌려준다."""
        with self._lock:
            commits = [dict(c) for c in self.commits if since is None or c['id'] > since]
            display = self.current_label
            if self.commits and now - self.commits[-1]['t'] <= DISPLAY_HOLD_SEC:
                display = self.commits[-1]['char']
            return {
                'display': display,
                'current': self.current_label,
                'current_confidence': round(self.current_confidence, 3),
                'pending': self._pending['char'] if self._pending else None,
                'commits': commits,
                'last_commit_id': self.last_commit_id,
                'sequence': {
                    'frames': len(self._window),
                    'window': WINDOW_FRAMES,
                    'min_frames': MIN_WINDOW_FRAMES,
                    'last': dict(self.last_sequence) if self.last_sequence else None,
                },
                'sample_fps': round(self.sample_fps(), 1),
            }


# ==== 언어별 인스턴스 (app.py가 만들고 recognition.py 등이 읽는다) ====
_recognizers = {}


def set_recognizer(lang, recognizer):
    _recognizers[lang] = recognizer


def get_recognizer(lang):
    return _recognizers.get(lang)
