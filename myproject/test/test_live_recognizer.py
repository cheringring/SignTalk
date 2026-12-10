"""api/live_recognizer.py 단위 테스트. 모델 없이 가짜 예측 함수로 돈다.

실행: cd myproject && python test/test_live_recognizer.py -v
"""
import glob
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

from api import live_recognizer as lr  # noqa: E402

SEQ_LABELS = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ']
DATA_SEQ = os.path.join(os.path.dirname(os.path.dirname(HERE)), 'ksl_model_train', 'data_seq')


def hand(x=0.5, y=0.5):
    """손목이 (x, y), 검지 끝이 그 위에 있는 21개 관절."""
    pts = [(x, y)] * 21
    pts[8] = (x, y - 0.1)
    return pts


class FakeStatic:
    """현재 보여 줄 글자를 바꿀 수 있는 정적 모델."""

    def __init__(self, label='ㄱ', conf=0.95):
        self.label, self.conf = label, conf

    def __call__(self, landmarks):
        return self.label, self.conf


def seq_probs(winner, p=0.95):
    probs = np.full(len(SEQ_LABELS), (1 - p) / (len(SEQ_LABELS) - 1))
    probs[SEQ_LABELS.index(winner)] = p
    return probs


def run(rec, t0, seconds, landmarks_fn, fps=30):
    """fps로 카메라 프레임을 넣는다. landmarks_fn(t)가 None이면 손 없음."""
    n = int(round(seconds * fps))
    for i in range(n):
        t = t0 + i / fps
        rec.process(t, landmarks_fn(t))
    return t0 + n / fps


class FeatureTest(unittest.TestCase):
    def test_dx_dy_not_zero_when_moving(self):
        a = {0: (0.1, 0.2), 8: (0.1, 0.1)}
        b = {0: (0.15, 0.2), 8: (0.1, 0.05)}
        f = lr.window_features([a, b])
        np.testing.assert_allclose(f[0], [0.1, 0.2, 0, 0, 0, 0.1, 0.1, 0, 0, 0], atol=1e-6)
        # 손목 dx=0.05, 검지 dy=-0.05 → spd_sum=0.1 (두 관절 합)
        np.testing.assert_allclose(f[1], [0.15, 0.2, 0.05, 0, 0.1, 0.1, 0.05, 0, -0.05, 0.1], atol=1e-6)

    @unittest.skipUnless(os.path.isdir(DATA_SEQ), '학습 데이터 없음')
    def test_matches_recorded_csv(self):
        """녹화 스크립트가 저장한 dx·dy·spd_sum을 좌표만으로 똑같이 다시 만든다."""
        import csv
        files = sorted(glob.glob(os.path.join(DATA_SEQ, '*', '*.csv')))[:30]
        self.assertTrue(files)
        for path in files:
            with open(path, encoding='utf-8') as f:
                rows = list(csv.DictReader(f))
            frames = {}
            for r in rows:
                frames.setdefault(int(r['frame']), {})[int(r['landmark_id'])] = r
            order = sorted(frames)
            points = [{lm: (float(frames[i][lm]['x']), float(frames[i][lm]['y'])) for lm in lr.SEQ_LANDMARKS}
                      for i in order]
            feats = lr.window_features(points)
            expected = [[float(frames[i][lm][k]) for lm in lr.SEQ_LANDMARKS for k in ('x', 'y', 'dx', 'dy', 'spd_sum')]
                        for i in order]
            np.testing.assert_allclose(feats, np.asarray(expected, dtype=np.float32), atol=1e-5, err_msg=path)

    def test_pad_and_normalize_keeps_last_frames(self):
        feats = np.arange(20 * 10, dtype=np.float32).reshape(20, 10)
        arr = lr.pad_and_normalize(feats, 19)
        self.assertEqual(arr.shape, (1, 19, 10))
        np.testing.assert_array_equal(arr[0, -1], feats[-1])


class SamplingTest(unittest.TestCase):
    def test_30fps_camera_sampled_at_20fps(self):
        rec = lr.LiveRecognizer(FakeStatic(conf=0.1))
        sampled = sum(rec.process(i / 30, hand()) for i in range(90))  # 3초
        self.assertAlmostEqual(sampled / 3.0, 20, delta=1.0)

    def test_slow_camera_keeps_every_frame(self):
        rec = lr.LiveRecognizer(FakeStatic(conf=0.1))
        sampled = sum(rec.process(i / 12, hand()) for i in range(36))
        self.assertEqual(sampled, 36)


class StaticCommitTest(unittest.TestCase):
    def test_hold_commits_once(self):
        rec = lr.LiveRecognizer(FakeStatic('ㄱ'))
        run(rec, 0, 2.0, lambda t: hand())
        self.assertEqual([c['char'] for c in rec.commits], ['ㄱ'])

    def test_commit_needs_stable_time(self):
        rec = lr.LiveRecognizer(FakeStatic('ㄱ'))
        run(rec, 0, lr.STATIC_STABLE_SEC - 0.1, lambda t: hand())
        self.assertEqual(len(rec.commits), 0)

    def test_same_letter_again_after_lowering_hand(self):
        """강아지의 ㅇ·ㅇ: 손을 내렸다 다시 들면 두 번 센다."""
        rec = lr.LiveRecognizer(FakeStatic('ㅇ'))
        t = run(rec, 0, 1.0, lambda t: hand())
        t = run(rec, t, 0.5, lambda t: None)
        run(rec, t, 1.0, lambda t: hand())
        self.assertEqual([c['char'] for c in rec.commits], ['ㅇ', 'ㅇ'])

    def test_brief_dropout_does_not_release(self):
        rec = lr.LiveRecognizer(FakeStatic('ㅇ'))
        t = run(rec, 0, 1.0, lambda t: hand())
        t = run(rec, t, 0.1, lambda t: None)
        run(rec, t, 1.0, lambda t: hand())
        self.assertEqual(len(rec.commits), 1)

    def test_letter_change_commits_each(self):
        static = FakeStatic('ㄱ')
        rec = lr.LiveRecognizer(static)
        t = run(rec, 0, 1.0, lambda t: hand())
        static.label = 'ㅏ'
        t = run(rec, t, 1.0, lambda t: hand())
        static.label = 'ㄱ'
        run(rec, t, 1.0, lambda t: hand())
        self.assertEqual([c['char'] for c in rec.commits], ['ㄱ', 'ㅏ', 'ㄱ'])

    def test_moving_hand_does_not_commit_static(self):
        rec = lr.LiveRecognizer(FakeStatic('ㄱ'))
        run(rec, 0, 2.0, lambda t: hand(0.3 + 0.4 * ((t * 2) % 1.0)))
        self.assertEqual(len(rec.commits), 0)

    def test_low_confidence_never_commits(self):
        rec = lr.LiveRecognizer(FakeStatic('ㄱ', conf=0.5))
        run(rec, 0, 2.0, lambda t: hand())
        self.assertEqual(len(rec.commits), 0)


class SequenceCommitTest(unittest.TestCase):
    def make(self, static_label='ㄱ', winner='ㄲ', p=0.95):
        static = FakeStatic(static_label)
        calls = []

        def seq_predict(feats):
            calls.append(feats.copy())
            return seq_probs(winner, p)

        return lr.LiveRecognizer(static, seq_predict, SEQ_LABELS), static, calls

    def test_double_consonant_after_base(self):
        rec, static, calls = self.make()
        t = run(rec, 0, 1.0, lambda t: hand())                     # ㄱ 모양으로 멈춤 → ㄱ
        t = run(rec, t, 1.0, lambda t: hand(0.3 + 0.3 * (t % 1.0)))  # 옆으로 움직임 → ㄲ
        run(rec, t, 1.0, lambda t: hand(0.6))                      # 다시 멈춰도 ㄱ을 또 받지 않는다
        self.assertEqual([c['char'] for c in rec.commits], ['ㄱ', 'ㄲ'])
        self.assertEqual(rec.commits[-1]['source'], 'sequence')
        # 모델에 들어간 창: 첫 프레임 dx·dy는 0, 나머지는 움직임이 들어 있다
        moving = [f for f in calls if np.abs(f[1:, 2]).sum() > 0]
        self.assertTrue(moving)
        np.testing.assert_array_equal(moving[0][0, [2, 3, 7, 8]], 0)
        self.assertLessEqual(max(len(f) for f in calls), lr.WINDOW_FRAMES)

    def test_still_hand_never_sequence(self):
        rec, _, calls = self.make()
        run(rec, 0, 3.0, lambda t: hand())
        self.assertEqual([c['char'] for c in rec.commits], ['ㄱ'])
        self.assertEqual(calls, [])

    def test_shape_hint_picks_matching_double(self):
        """시퀀스 모델이 ㄲ과 ㄸ을 헷갈려도 손 모양이 ㄷ이면 ㄸ을 고른다."""
        probs = np.zeros(len(SEQ_LABELS))
        probs[SEQ_LABELS.index('ㄲ')] = 0.5
        probs[SEQ_LABELS.index('ㄸ')] = 0.45
        probs[SEQ_LABELS.index('ㅘ')] = 0.05
        letter, detail = lr.resolve_sequence(probs, SEQ_LABELS, ['ㄷ'] * 12 + [None] * 4)
        self.assertEqual(letter, 'ㄸ')

    def test_no_shape_support_and_weak_model_rejects(self):
        probs = seq_probs('ㄲ', 0.8)
        letter, _ = lr.resolve_sequence(probs, SEQ_LABELS, ['ㅏ'] * 16)
        self.assertIsNone(letter)

    def test_double_needs_shape_even_if_model_sure(self):
        letter, _ = lr.resolve_sequence(seq_probs('ㄲ', 0.99), SEQ_LABELS, ['ㅏ'] * 16)
        self.assertIsNone(letter)

    def test_compound_strong_model_without_shape(self):
        letter, _ = lr.resolve_sequence(seq_probs('ㅘ', 0.95), SEQ_LABELS, [None] * 16)
        self.assertEqual(letter, 'ㅘ')

    def test_no_static_commit_while_moving_after_sequence(self):
        """움직이는 동안 보인 손 모양은 정적 글자로 확정하지 않는다."""
        rec, static, _ = self.make(static_label='ㅇ', winner='ㅘ')
        run(rec, 0, 1.5, lambda t: hand(0.3 + 0.3 * (t % 1.0)))
        self.assertNotIn('ㅇ', [c['char'] for c in rec.commits])

    def test_compound_vowel(self):
        rec, static, _ = self.make(static_label='ㅗ', winner='ㅘ')
        t = run(rec, 0, 0.3, lambda t: hand())
        def moving(t):
            static.label = 'ㅗ' if (t - 0.3) < 0.4 else 'ㅏ'
            return hand(0.3 + 0.3 * (t % 1.0))
        run(rec, t, 1.0, moving)
        self.assertIn('ㅘ', [c['char'] for c in rec.commits])


class PendingPrefixTest(unittest.TestCase):
    """ㄱ을 확정하기 전에 ㄲ 동작이 이어지는지 기다린다."""

    def make(self, static_label='ㄱ', probs=None):
        static = FakeStatic(static_label)
        probs = seq_probs('ㄲ', 0.95) if probs is None else probs
        return lr.LiveRecognizer(static, lambda f: probs, SEQ_LABELS), static

    def chars(self, rec):
        return [c['char'] for c in rec.commits]

    def test_prefix_hold_still_commits_once(self):
        rec, _ = self.make()
        t = run(rec, 0, lr.STATIC_STABLE_SEC + lr.PENDING_STILL_SEC - 0.15, lambda t: hand())
        self.assertEqual(self.chars(rec), [])          # 아직 보류
        self.assertEqual(rec.snapshot(t)['pending'], 'ㄱ')
        run(rec, t, 1.5, lambda t: hand())
        self.assertEqual(self.chars(rec), ['ㄱ'])

    def test_prefix_then_motion_is_only_double(self):
        """목표가 ㄱ이어도 ㄲ을 하려던 사람은 ㄱ으로 받지 않는다."""
        rec, _ = self.make()
        t = run(rec, 0, 0.5, lambda t: hand())                          # ㄱ 모양 0.5초
        t = run(rec, t, 1.0, lambda t: hand(0.3 + 0.3 * (t % 1.0)))   # 옆으로 움직임
        run(rec, t, 1.5, lambda t: hand(0.6))                          # 멈춤
        self.assertEqual(self.chars(rec), ['ㄲ'])

    def test_prefix_then_lower_hand_commits_base(self):
        rec, _ = self.make()
        t = run(rec, 0, 0.5, lambda t: hand())
        t = run(rec, t, 0.15, lambda t: hand(0.5, 0.5 + 2 * (t - 0.5)))   # 손을 내림
        run(rec, t, 0.5, lambda t: None)
        self.assertEqual(self.chars(rec), ['ㄱ'])

    def test_failed_double_attempt_is_not_base(self):
        """오래 움직였는데 ㄲ으로 판정되지 않으면 ㄱ도 받지 않는다(손을 내렸다 들기 전까지)."""
        flat = np.full(len(SEQ_LABELS), 1 / len(SEQ_LABELS))
        rec, _ = self.make(probs=flat)
        t = run(rec, 0, 0.5, lambda t: hand())
        t = run(rec, t, 1.0, lambda t: hand(0.3 + 0.3 * (t % 1.0)))
        t = run(rec, t, 1.5, lambda t: hand(0.6))
        self.assertEqual(self.chars(rec), [])
        t = run(rec, t, 0.5, lambda t: None)       # 손을 내렸다가
        run(rec, t, 1.5, lambda t: hand())          # 다시 ㄱ
        self.assertEqual(self.chars(rec), ['ㄱ'])

    def test_prefix_then_other_letter(self):
        rec, static = self.make()
        t = run(rec, 0, 0.5, lambda t: hand())
        static.label = 'ㅏ'
        run(rec, t, 1.0, lambda t: hand())
        self.assertEqual(self.chars(rec), ['ㄱ', 'ㅏ'])

    def test_compose_compound_vowel_from_shapes(self):
        rec, static = self.make(static_label='ㅗ', probs=np.full(len(SEQ_LABELS), 1 / len(SEQ_LABELS)))
        t = run(rec, 0, 0.5, lambda t: hand())
        static.label = 'ㅏ'
        run(rec, t, 1.5, lambda t: hand())
        self.assertEqual(self.chars(rec), ['ㅘ'])
        self.assertEqual(rec.commits[-1]['source'], 'compose')


class SnapshotTest(unittest.TestCase):
    def test_since_and_display(self):
        rec = lr.LiveRecognizer(FakeStatic('ㄱ'))
        t = run(rec, 0, 1.0, lambda t: hand())
        snap = rec.snapshot(t)
        self.assertEqual(snap['last_commit_id'], 1)
        self.assertEqual(snap['display'], 'ㄱ')
        self.assertEqual(rec.snapshot(t, since=1)['commits'], [])
        self.assertEqual(len(rec.snapshot(t, since=0)['commits']), 1)


if __name__ == '__main__':
    unittest.main()
