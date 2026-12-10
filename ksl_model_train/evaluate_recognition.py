"""인식 평가 세트: 학습에 쓰지 않은 사람의 영상으로 글자별 정확도와 혼동 행렬을 만든다.

수정 전(예전 서버 규칙 + 1.5초 폴링)과 수정 후(api/live_recognizer.py)를 같은 영상으로 비교한다.

1) 영상 놓기 (git에 올리지 않는다. .gitignore에 있음)
   eval_videos/<글자>/<사람ID>_<번호>.mp4     예) eval_videos/ㄲ/p03_01.mp4
   - 한 영상에 글자 하나. 손을 들고 → 글자를 하고 → 손을 내린다.
   - 사람ID는 가명(p01, p02 …)으로. 학습 데이터를 녹화한 사람은 넣지 않는다.
   - 영상은 앱 카메라처럼 정면에서 찍는다. 셀카 미러 영상이면 --no-flip.

2) 손 관절 좌표 뽑기 (영상은 여기서만 읽고, 이후에는 좌표만 쓴다)
   python evaluate_recognition.py extract
   → eval_landmarks/<글자>/<사람ID>_<번호>.npz

3) 평가
   python evaluate_recognition.py run
   → eval_results/<시각>/summary.md, per_clip.csv, confusion_new.csv, confusion_legacy.csv

지표
- 정답 인정률: 앱이 그 글자를 정답으로 받아들였는가.
  수정 후 = 서버가 확정한 글자(commits)에 목표 글자가 있는가.
  수정 전 = 1.5초마다 받아 간 글자 중에 목표 글자가 있는가(폴링 시점 4가지 평균).
- 최종 판정 정확도(혼동 행렬 기준): 수정 후 = 마지막 시퀀스 확정 글자, 없으면 마지막 확정 글자.
  수정 전 = 마지막으로 받아 간 글자.
- 잡음 글자 수: 수정 후 확정 글자 중 목표가 아닌 글자 수(퀴즈에서는 무시되지만 많으면 문제).
수정 전 학습 화면의 시퀀스 분석(5fps, dx·dy 0 버그)은 따로 흉내 내지 않았다.
"""
import argparse
import csv
import glob
import os
import sys
from collections import Counter, defaultdict
from datetime import datetime

import numpy as np

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_DIR = os.path.dirname(BASE_DIR)
SERVER_DIR = os.path.join(REPO_DIR, 'myproject')
MODEL_DIR = os.path.join(SERVER_DIR, 'model')
sys.path.insert(0, SERVER_DIR)

from api import live_recognizer as lr  # noqa: E402

VIDEO_EXTS = ('.mp4', '.mov', '.avi', '.mkv', '.webm')
NONE = '∅'

# 예전 app.py generate_frames 규칙 (2026-12-10 수정 전)
LEGACY_PREDICTION_INTERVAL = 0.15
LEGACY_CONF = 0.6
LEGACY_POLL_INTERVAL = 1.5
LEGACY_POLL_PHASES = (0.0, 0.375, 0.75, 1.125)
LEGACY_DOUBLE = {'ㄱ': 'ㄲ', 'ㄷ': 'ㄸ', 'ㅂ': 'ㅃ', 'ㅅ': 'ㅆ', 'ㅈ': 'ㅉ'}


# ==== 1. 좌표 뽑기 ====

def extract(videos_dir, out_dir, flip=True):
    import cv2
    import mediapipe as mp

    files = sorted(p for p in glob.glob(os.path.join(videos_dir, '*', '*'))
                   if p.lower().endswith(VIDEO_EXTS))
    if not files:
        print(f'영상이 없습니다: {videos_dir}/<글자>/<사람ID>_<번호>.mp4')
        return 1

    for path in files:
        label = os.path.basename(os.path.dirname(path))
        name = os.path.splitext(os.path.basename(path))[0]
        # 서버와 같은 설정 (api/recognition.py initialize_ai_models)
        hands = mp.solutions.hands.Hands(static_image_mode=False, max_num_hands=2,
                                         min_detection_confidence=0.5, min_tracking_confidence=0.5)
        cap = cv2.VideoCapture(path)
        fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
        times, lms = [], []
        i = 0
        while True:
            ok, frame = cap.read()
            if not ok:
                break
            if flip:
                frame = cv2.flip(frame, 1)  # app.py, capture_sequence.py와 같이 좌우 반전
            result = hands.process(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
            arr = np.full((21, 2), np.nan, dtype=np.float32)
            if result.multi_hand_landmarks:
                arr[:] = [(p.x, p.y) for p in result.multi_hand_landmarks[0].landmark]
            times.append(i / fps)
            lms.append(arr)
            i += 1
        cap.release()
        hands.close()

        os.makedirs(os.path.join(out_dir, label), exist_ok=True)
        out = os.path.join(out_dir, label, name + '.npz')
        np.savez_compressed(out, t=np.asarray(times, dtype=np.float64), landmarks=np.asarray(lms),
                            fps=fps, flipped=flip)
        detected = int(np.sum(~np.isnan(np.asarray(lms)[:, 0, 0]))) if lms else 0
        print(f'{label}/{name}: {len(times)}프레임 ({fps:.1f}fps), 손 감지 {detected}프레임')
    return 0


# ==== 2. 평가 ====

def load_models():
    import tensorflow as tf
    static_model = tf.keras.models.load_model(os.path.join(MODEL_DIR, 'ksl_model.h5'))
    static_labels = np.load(os.path.join(MODEL_DIR, 'ksl_labels.npy'), allow_pickle=True)
    s_mean = np.load(os.path.join(MODEL_DIR, 'ksl_norm_mean.npy'))
    s_std = np.load(os.path.join(MODEL_DIR, 'ksl_norm_std.npy'))
    static_predict = lr.build_static_predictor(
        lr.compile_for_inference(static_model, [1, static_model.input_shape[-1]]), static_labels, s_mean, s_std)

    seq_model = tf.keras.models.load_model(os.path.join(MODEL_DIR, 'ksl_model_sequence.h5'))
    seq_labels = np.load(os.path.join(MODEL_DIR, 'ksl_labels_sequence.npy'), allow_pickle=True)
    steps = int(np.load(os.path.join(MODEL_DIR, 'ksl_sequence_config.npy')))
    q_mean = np.load(os.path.join(MODEL_DIR, 'ksl_seq_norm_mean.npy'))
    q_std = np.load(os.path.join(MODEL_DIR, 'ksl_seq_norm_std.npy'))
    seq_predict = lr.build_sequence_predictor(
        lr.compile_for_inference(seq_model, [1, steps, seq_model.input_shape[-1]]), steps, q_mean, q_std)
    return static_predict, seq_predict, [str(l) for l in seq_labels]


def frames_of(npz):
    times = npz['t']
    lms = npz['landmarks']
    for t, arr in zip(times, lms):
        yield float(t), (None if np.isnan(arr[0, 0]) else [tuple(p) for p in arr])


def run_new(npz, static_predict, seq_predict, seq_labels):
    rec = lr.LiveRecognizer(static_predict, seq_predict, seq_labels)
    t = 0.0
    for t, landmarks in frames_of(npz):
        rec.process(t, landmarks)
    # 영상 끝 = 손을 내림. 보류 중인 글자(ㄱ·ㅗ 등)를 정리한다.
    for k in range(1, int(lr.RELEASE_SEC * lr.SEQ_FPS) + 3):
        rec.process(t + k * lr.SEQ_FRAME_INTERVAL, None)
    commits = [(c['char'], c['source']) for c in rec.commits]
    seq_commits = [c for c, s in commits if s in ('sequence', 'compose')]
    decisive = seq_commits[-1] if seq_commits else (commits[-1][0] if commits else NONE)
    return [c for c, _ in commits], decisive, rec.sample_fps()


def run_legacy(npz, static_predict):
    """예전 app.py(0.15초 정적 예측 + 같은 자음 두 번 → 쌍자음)와 1.5초 폴링을 흉내 낸다."""
    timeline = []   # (t, latest_char)
    latest, last_char, last_time, last_pred = '', '', 0.0, -1e9
    for t, landmarks in frames_of(npz):
        if landmarks is None:
            latest = ''
        elif t - last_pred >= LEGACY_PREDICTION_INTERVAL:
            label, conf = static_predict(landmarks)
            if conf > LEGACY_CONF:
                latest = label
                if label in LEGACY_DOUBLE and label == last_char and 0.5 < t - last_time < 3.0:
                    latest = LEGACY_DOUBLE[label]
                    last_char, last_time = '', 0.0
                else:
                    last_char, last_time = label, t
            else:
                latest = ''
            last_pred = t
        timeline.append((t, latest))

    runs = []
    if not timeline:
        return runs
    end = timeline[-1][0]
    for phase in LEGACY_POLL_PHASES:
        polled = []
        j = 0
        p = timeline[0][0] + phase
        while p <= end:
            while j + 1 < len(timeline) and timeline[j + 1][0] <= p:
                j += 1
            if timeline[j][1]:
                polled.append(timeline[j][1])
            p += LEGACY_POLL_INTERVAL
        runs.append(polled)
    return runs


def evaluate(landmarks_dir, out_root):
    files = sorted(glob.glob(os.path.join(landmarks_dir, '*', '*.npz')))
    if not files:
        print(f'좌표 파일이 없습니다: {landmarks_dir}. 먼저 extract를 실행하세요.')
        return 1

    static_predict, seq_predict, seq_labels = load_models()
    rows = []
    for path in files:
        target = os.path.basename(os.path.dirname(path))
        name = os.path.splitext(os.path.basename(path))[0]
        person = name.split('_')[0]
        npz = np.load(path)
        commits, decisive, fps = run_new(npz, static_predict, seq_predict, seq_labels)
        legacy_runs = run_legacy(npz, static_predict)
        legacy_accept = np.mean([target in r for r in legacy_runs]) if legacy_runs else 0.0
        legacy_last = Counter(r[-1] if r else NONE for r in legacy_runs).most_common(1)[0][0] if legacy_runs else NONE
        rows.append({
            'target': target, 'clip': name, 'person': person,
            'new_accept': int(target in commits), 'new_decisive': decisive,
            'new_commits': ' '.join(commits), 'new_noise': sum(1 for c in commits if c != target),
            'legacy_accept': round(float(legacy_accept), 3), 'legacy_decisive': legacy_last,
            'legacy_polled': ' | '.join(' '.join(r) for r in legacy_runs),
            'sample_fps': round(fps, 1),
        })
        print(f"{target}/{name}: 수정후 {'O' if target in commits else 'X'} [{' '.join(commits)}]  "
              f"수정전 {legacy_accept:.2f}")

    out_dir = os.path.join(out_root, datetime.now().strftime('%Y%m%d_%H%M%S'))
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, 'per_clip.csv'), 'w', newline='', encoding='utf-8-sig') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    labels = sorted({r['target'] for r in rows})
    for key, fname in (('new_decisive', 'confusion_new.csv'), ('legacy_decisive', 'confusion_legacy.csv')):
        preds = sorted({r[key] for r in rows} | set(labels))
        counts = defaultdict(Counter)
        for r in rows:
            counts[r['target']][r[key]] += 1
        with open(os.path.join(out_dir, fname), 'w', newline='', encoding='utf-8-sig') as f:
            w = csv.writer(f)
            w.writerow(['정답\\판정'] + preds)
            for t in labels:
                w.writerow([t] + [counts[t][p] for p in preds])

    write_summary(out_dir, rows, labels)
    print(f'\n결과: {out_dir}')
    return 0


def write_summary(out_dir, rows, labels):
    by = defaultdict(list)
    for r in rows:
        by[r['target']].append(r)

    def pct(x):
        return f'{100 * x:.0f}%'

    lines = [
        f'# 인식 평가 ({datetime.now():%Y-%m-%d %H:%M})',
        '',
        f'- 영상 {len(rows)}개, 사람 {len({r["person"] for r in rows})}명 '
        f'({", ".join(sorted({r["person"] for r in rows}))})',
        f'- 수정 후 표본 추출: 평균 {np.mean([r["sample_fps"] for r in rows]):.1f}fps (목표 {lr.SEQ_FPS}fps)',
        '- 정답 인정률: 앱이 그 글자를 정답으로 받아들인 비율. 최종 판정: 혼동 행렬 기준.',
        '',
        '| 글자 | 영상 | 정답 인정 (수정 전 → 후) | 최종 판정 (수정 전 → 후) | 잡음 글자 평균 (후) | 가장 많이 헷갈린 글자 (후) |',
        '|---|---:|---|---|---:|---|',
    ]
    for t in labels:
        rs = by[t]
        la = np.mean([r['legacy_accept'] for r in rs])
        na = np.mean([r['new_accept'] for r in rs])
        ld = np.mean([r['legacy_decisive'] == t for r in rs])
        nd = np.mean([r['new_decisive'] == t for r in rs])
        noise = np.mean([r['new_noise'] for r in rs])
        wrong = Counter(r['new_decisive'] for r in rs if r['new_decisive'] != t).most_common(1)
        wrong_s = f'{wrong[0][0]} ({wrong[0][1]})' if wrong else '-'
        lines.append(f'| {t} | {len(rs)} | {pct(la)} → {pct(na)} | {pct(ld)} → {pct(nd)} | {noise:.1f} | {wrong_s} |')

    total = [
        ('전체', rows),
        ('쌍자음·복합모음', [r for r in rows if r['target'] in lr.SEQUENCE_SIGNS]),
        ('나머지', [r for r in rows if r['target'] not in lr.SEQUENCE_SIGNS]),
    ]
    lines += ['', '| 묶음 | 영상 | 정답 인정 (수정 전 → 후) | 최종 판정 (수정 전 → 후) |', '|---|---:|---|---|']
    for name, rs in total:
        if not rs:
            continue
        lines.append(
            f'| {name} | {len(rs)} | {pct(np.mean([r["legacy_accept"] for r in rs]))} → '
            f'{pct(np.mean([r["new_accept"] for r in rs]))} | '
            f'{pct(np.mean([r["legacy_decisive"] == r["target"] for r in rs]))} → '
            f'{pct(np.mean([r["new_decisive"] == r["target"] for r in rs]))} |')

    with open(os.path.join(out_dir, 'summary.md'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')
    print('\n'.join(lines))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    e = sub.add_parser('extract', help='영상 → 손 관절 좌표(npz)')
    e.add_argument('--videos', default=os.path.join(BASE_DIR, 'eval_videos'))
    e.add_argument('--out', default=os.path.join(BASE_DIR, 'eval_landmarks'))
    e.add_argument('--no-flip', action='store_true', help='이미 좌우 반전된(셀카 미러) 영상')
    r = sub.add_parser('run', help='좌표로 수정 전·후 평가')
    r.add_argument('--landmarks', default=os.path.join(BASE_DIR, 'eval_landmarks'))
    r.add_argument('--out', default=os.path.join(BASE_DIR, 'eval_results'))
    args = ap.parse_args()

    if args.cmd == 'extract':
        return extract(args.videos, args.out, flip=not args.no_flip)
    return evaluate(args.landmarks, args.out)


if __name__ == '__main__':
    sys.exit(main())
