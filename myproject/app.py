import sys
import os

# Python 캐시 비활성화 
sys.dont_write_bytecode = True
os.environ['PYTHONDONTWRITEBYTECODE'] = '1'

from flask import Flask, Response, jsonify, request
import cv2
import mediapipe as mp
import numpy as np
import time
import tensorflow as tf
from datetime import datetime
from flask_cors import CORS
from flask_jwt_extended import JWTManager
from config import Config
from auth.models import db
from auth.routes import auth_bp, bcrypt
from api.progress import progress_bp
from api.learning import learning_bp
import api.recognition as recognition
from api.recognition import recognition_bp, ksl_model, labels_ksl, hands, mp_hands
from api.live_recognizer import (
    LiveRecognizer, build_static_predictor, build_sequence_predictor, compile_for_inference,
    set_recognizer, get_recognizer, SIGN_COMPONENTS, MIN_WINDOW_FRAMES,
)
from api.device_frames import DeviceSessions, process_frames
from api.quiz import quiz_bp
from api.jamo_decompose import jamo_decompose_bp
from api.jamo_compose import jamo_compose_bp

app = Flask(__name__)
app.config.from_object(Config)

# 확장 초기화
db.init_app(app)
bcrypt.init_app(app)
jwt = JWTManager(app)
CORS(app)  # Flutter와 통신을 위한 CORS 설정


# JWT 블랙리스트 import
from auth.routes import blacklisted_tokens

# JWT 토큰 블랙리스트 체크 함수
@jwt.token_in_blocklist_loader
def check_if_token_revoked(jwt_header, jwt_payload):
    """토큰이 블랙리스트에 있는지 확인"""
    jti = jwt_payload['jti']
    return jti in blacklisted_tokens
    
# 블루프린트 등록
app.register_blueprint(auth_bp)
app.register_blueprint(progress_bp)
app.register_blueprint(learning_bp)
app.register_blueprint(recognition_bp)
app.register_blueprint(quiz_bp)
app.register_blueprint(jamo_decompose_bp)
app.register_blueprint(jamo_compose_bp)

# ==== 모델은 recognition.py에서 초기화됨 ====
# initialize_ai_models()가 자동으로 호출됨

# MediaPipe 그리기 유틸리티
mp_draw = mp.solutions.drawing_utils

# ==== 인식 결과 저장 ====
recognized_string = {"ksl": ""}
latest_char = {"ksl": ""}

# ==== 실시간 인식기 ====
# 쌍자음·복합모음은 시퀀스 모델로 판정한다. 예전 "같은 자음을 0.5–3초 간격으로 두 번" 규칙은 없앴다.
# 글자 확정(commit)과 경계 판정은 api/live_recognizer.py 참고.
def _build_predictors():
    """정적·시퀀스 예측 함수를 한 번만 만든다. 서버 스트림과 디바이스 세션이 같이 쓴다."""
    if ksl_model is None:
        return None
    static_predict = build_static_predictor(
        compile_for_inference(ksl_model, [1, ksl_model.input_shape[-1]]),
        labels_ksl, recognition.ksl_norm_mean, recognition.ksl_norm_std)
    seq_predict = None
    if recognition.ksl_seq_model is not None:
        steps = recognition.seq_max_timesteps
        seq_predict = build_sequence_predictor(
            compile_for_inference(recognition.ksl_seq_model, [1, steps, recognition.ksl_seq_model.input_shape[-1]]),
            steps, recognition.seq_norm_mean, recognition.seq_norm_std)
    return static_predict, seq_predict, recognition.labels_ksl_seq


_predictors = _build_predictors()


def _new_live_recognizer():
    return LiveRecognizer(*_predictors) if _predictors is not None else None


def _new_hands():
    # api/recognition.py와 같은 설정. 기기마다 따로 둔다(프레임 사이 손 추적 상태가 섞이지 않게).
    return mp.solutions.hands.Hands(static_image_mode=False, max_num_hands=2,
                                    min_detection_confidence=0.5, min_tracking_confidence=0.5)


_live = _new_live_recognizer()
if _live is not None:
    set_recognizer("ksl", _live)

# 디바이스 카메라(휴대폰) 세션. api/device_frames.py 참고.
device_sessions = DeviceSessions(_new_live_recognizer, _new_hands)


# ==== 현재 프레임 저장용 (파일 기반) ====
import tempfile
FRAME_CACHE_DIR = tempfile.gettempdir()  # /tmp 또는 시스템 임시 폴더

# ==== 공통 영상 스트리밍 (H5 모델용) ====
def generate_frames(model, labels, lang_key, camera_device=0):
    global current_frame_cache
    # 카메라 열기 (macOS 호환성 개선)
    print(f"📷 카메라 {camera_device}번 열기 시도...")
    cap = cv2.VideoCapture(camera_device)
    
    if not cap.isOpened():
        print("❌ 카메라 열기 실패")
        print("   - 다른 앱이 카메라를 사용 중인지 확인하세요")
        print("   - 시스템 설정 > 개인정보 보호 > 카메라 권한을 확인하세요")
        return
    
    print(f"✅ 카메라 {camera_device}번 열기 성공")
    
    # 기본 설정만 적용 (macOS 호환성)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 480)
    cap.set(cv2.CAP_PROP_FPS, 30)
    cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
    
    actual_width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    actual_height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    actual_fps = cap.get(cv2.CAP_PROP_FPS)
    
    print(f"📷 카메라 설정 완료: {actual_width}x{actual_height} @ {actual_fps}fps")

    recognizer = get_recognizer(lang_key)
    if recognizer is not None:
        recognizer.reset()  # 새 스트림은 이전 손 상태를 이어받지 않는다

    # MediaPipe 항상 활성화 (성능 최적화)
    print("🚀 MediaPipe 항상 활성화 모드")

    try:
        while True:
            ret, frame = cap.read()
            if not ret:
                break

            if len(frame.shape) == 2 or frame.shape[2] == 1:
                frame = cv2.cvtColor(frame, cv2.COLOR_GRAY2BGR)

            # 이미지 전처리 최적화
            image = cv2.flip(frame, 1)  # 좌우 반전
            rgb_image = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
            current_time = time.time()
            
            # 현재 프레임을 파일로 저장 (API에서 사용)
            frame_path = os.path.join(FRAME_CACHE_DIR, f'ksl_frame_{lang_key}.jpg')
            cv2.imwrite(frame_path, image)

            # MediaPipe 항상 활성화
            result = hands.process(rgb_image)

            if result.multi_hand_landmarks:
                for hand_landmarks in result.multi_hand_landmarks:
                    # 손 랜드마크 그리기
                    mp_draw.draw_landmarks(image, hand_landmarks, mp_hands.HAND_CONNECTIONS)

            if recognizer is not None:
                # 첫 번째 손만 쓴다(학습 데이터와 같음). 20fps 표본 추출은 인식기가 한다.
                landmarks = None
                if result.multi_hand_landmarks:
                    landmarks = [(lm.x, lm.y) for lm in result.multi_hand_landmarks[0].landmark]
                last_id = recognizer.last_commit_id
                recognizer.process(current_time, landmarks)
                if recognizer.last_commit_id != last_id:
                    c = recognizer.commits[-1]
                    print(f"🎯 확정: {c['char']} ({c['source']}, 신뢰도 {c['confidence']:.3f})")
                latest_char[lang_key] = recognizer.snapshot(current_time)['display']

            # 디버깅 정보 표시
            hands_detected = "YES" if result.multi_hand_landmarks else "NO"
            current_char = latest_char[lang_key] if latest_char[lang_key] else "None"
            
            # 상단: 현재 인식 결과
            cv2.putText(image, f"Current: {current_char}", (10, 30),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 0), 2)
            
            # 중간: 손 감지 상태
            cv2.putText(image, f"Hands: {hands_detected}", (10, 60),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 0, 0), 2)
            
            # 하단: 누적 문자열
            accumulated = recognized_string[lang_key][:10]  # 처음 10글자만
            cv2.putText(image, f"Text: {accumulated}", (10, 90),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 255), 2)

            # JPEG 압축 최적화 (전송 속도 향상, 인식 정확도는 유지)
            encode_param = [int(cv2.IMWRITE_JPEG_QUALITY), 75]
            ret, buffer = cv2.imencode('.jpg', image, encode_param)
            frame = buffer.tobytes()

            yield (b'--frame\r\n'
                   b'Content-Type: image/jpeg\r\n\r\n' + frame + b'\r\n')

    except GeneratorExit:
        print("🛑 스트리밍 중단 감지: 클라이언트 연결 종료됨")
    finally:
        cap.release()
        print("✅ 카메라 자원 해제 완료")

# ==== 라우팅 ====
@app.route('/')
def index():
    """서버 상태 확인 페이지"""
    return jsonify({
        'server': 'SignTalk API Server',
        'status': 'running',
        'version': '1.0.0',
        'endpoints': {
            'video_stream': '/video_feed_ksl',
            'recognition': '/api/recognition/current/<lang>',
            'health': '/api/auth/health',
            'progress': '/api/progress/<lang>'
        }
    })

@app.route('/video_feed_ksl')
def video_feed_ksl():
    if ksl_model is None:
        return jsonify({'error': 'KSL 모델이 로드되지 않았습니다.'}), 503
    
    # 클라이언트 정보 확인 (에뮬레이터 vs 실제 기기)
    client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', ''))
    user_agent = request.headers.get('User-Agent', '')
    remote_addr = request.environ.get('REMOTE_ADDR', '')
    
    print("="*60)
    print(f"🔍 비디오 스트림 요청 상세:")
    print(f"   - HTTP_X_FORWARDED_FOR: {request.environ.get('HTTP_X_FORWARDED_FOR', 'None')}")
    print(f"   - REMOTE_ADDR: {remote_addr}")
    print(f"   - Client IP (최종): {client_ip}")
    print(f"   - User-Agent: {user_agent}")
    print(f"   - Request URL: {request.url}")
    print("="*60)
    
    # 에뮬레이터 감지 (더 강력한 조건)
    is_emulator = (
        '10.0.2.2' in str(client_ip) or
        '10.0.2.2' in str(remote_addr) or
        '127.0.0.1' in str(client_ip) or
        'localhost' in str(client_ip) or
        '::1' in str(client_ip)  # IPv6 localhost
    )
    
    # 카메라 선택
    if is_emulator:
        # 에뮬레이터: 노트북 내장 카메라 찾기
        # macOS Continuity Camera 문제 회피: 1번 카메라 시도
        camera_device = 0  # 0번 카메라 사용 (유일한 카메라)
        print("✅ 에뮬레이터 감지 → 카메라 0번 사용")
        print("   (iPhone Continuity Camera든 노트북 카메라든 0번만 존재)")
    else:
        camera_device = 0  # 실제 기기 전면 카메라
        print("✅ 실제 기기 감지 → 기기 전면 카메라 (0번) 사용")
    
    print(f"📷 최종 선택된 카메라: {camera_device}번")
    print("="*60)
    
    return Response(generate_frames(ksl_model, labels_ksl, "ksl", camera_device),
                    mimetype='multipart/x-mixed-replace; boundary=frame')

@app.route('/api/recognition/current/<lang>')
@app.route('/get_string/<lang>')  # 하위 호환성
def get_current_recognition(lang):
    """현재 인식 결과 반환 (통합 API)

    쿼리:
      since  - 이 id보다 뒤에 확정된 글자만 commits에 담는다. 없으면 commits는 비운다.
      target - 학습 목표 글자. 주면 analysis(정확도·피드백)를 함께 준다.

    앱은 commits로 정답을 판정한다. current_character는 화면 표시용이다.
    """
    current_char = latest_char.get(lang, '')
    accumulated_string = recognized_string.get(lang, '')

    body = {
        # 새 API 형식
        'current_character': current_char,
        'accumulated_string': accumulated_string,
        # 기존 API 형식 (하위 호환성)
        'current': current_char,
        'string': accumulated_string,
        # 추가 정보
        'timestamp': time.time(),
        'language': lang,
        'has_current': bool(current_char and current_char.strip())
    }

    recognizer = get_recognizer(lang)
    if recognizer is not None:
        body.update(recognizer_body(recognizer, time.time(),
                                    request.args.get('since', type=int), request.args.get('target')))

    return jsonify(body)


def recognizer_body(recognizer, now, since, target):
    """확정 글자(since 이후)·시퀀스 상태·학습 피드백. 서버 스트림과 디바이스 카메라가 같이 쓴다."""
    snap = recognizer.snapshot(now)
    if since is None:
        since = snap['last_commit_id']
    body = {
        'commits': [c for c in snap['commits'] if c['id'] > since],
        'last_commit_id': snap['last_commit_id'],
        'pending': snap['pending'],
        'sequence': snap['sequence'],
        'sample_fps': snap['sample_fps'],
    }
    if target:
        body['analysis'] = build_live_analysis(target, snap, now)
    return body


@app.route('/api/recognition/frames/<lang>', methods=['POST'])
def device_frames(lang):
    """디바이스 카메라 프레임 묶음을 받아 인식한다 (main.dart _flushDeviceFrames).

    요청: {"session": "기기 세션 id", "frames": [프레임...], "since": 마지막 확정 id, "target": 학습 목표}
          프레임 형식은 api/device_frames.py 참고.
    응답: /api/recognition/current와 같은 모양 (current_character, commits, last_commit_id, analysis …)
    """
    if lang != 'ksl':
        return jsonify({'error': '지원하지 않는 언어입니다.'}), 400
    if _predictors is None:
        return jsonify({'error': 'KSL 모델이 로드되지 않았습니다.'}), 503
    data = request.get_json(silent=True) or {}
    session_id = str(data.get('session') or '')[:64]
    frames = data.get('frames')
    if not session_id or not isinstance(frames, list):
        return jsonify({'error': 'session과 frames가 필요합니다.'}), 400

    session = device_sessions.get(session_id)
    with session['lock']:
        processed = process_frames(session, frames)
        recognizer = session['recognizer']
        # 확정 시각은 기기 시계 기준이므로 '지금'도 마지막 프레임 시각으로 본다
        now = session['last_t'] if session['last_t'] is not None else 0.0
        since = data.get('since')
        body = recognizer_body(recognizer, now, int(since) if isinstance(since, (int, float)) else None,
                               data.get('target') or None)
        display = recognizer.snapshot(now)['display']
    body.update({
        'current_character': display,
        'processed_frames': processed,
        'timestamp': time.time(),
        'language': lang,
        'has_current': bool(display),
    })
    return jsonify(body)


def build_live_analysis(target, snap, now):
    """스트림 인식 상태로 학습 화면 피드백을 만든다(analyze-hand 응답과 같은 모양)."""
    from api.recognition import generate_detailed_feedback, SEQUENCE_SIGNS

    if target in SEQUENCE_SIGNS:
        seq = snap['sequence']
        last = seq['last'] or {}
        recent_hit = next((c for c in reversed(snap['commits'])
                           if c['char'] == target and now - c['t'] <= 2.0), None)
        base = {
            'target_sign': target, 'language': 'ksl', 'model_type': 'sequence',
            'hand_detected': bool(snap['current']) or seq['frames'] > 0,
            'buffer_size': seq['frames'], 'required_frames': seq['min_frames'],
        }
        if recent_hit is not None:
            acc = recent_hit['confidence'] * 100
            return {**base, 'predicted_sign': target, 'is_correct': True, 'accuracy': round(acc, 1),
                    'confidence': recent_hit['confidence'], 'collecting': False,
                    'feedback': generate_detailed_feedback(acc, target, 'ksl')}
        if seq['frames'] < MIN_WINDOW_FRAMES:
            return {**base, 'collecting': True, 'predicted_sign': None, 'is_correct': False,
                    'accuracy': None, 'confidence': 0.0,
                    'feedback': {'level': 'collecting', 'message': f'"{target}" 동작을 보고 있어요',
                                 'color': 'blue', 'score': '-'}}
        predicted = last.get('predicted')
        if predicted:
            conf = float(last.get('confidence', 0.0))
            ok = predicted == target
            acc = conf * 100 if ok else conf * 50
            feedback = generate_detailed_feedback(acc, target, 'ksl')
            if not ok:
                feedback['message'] = f'"{predicted}"이(가) 인식되었습니다. "{target}"을(를) 다시 시도하세요'
            return {**base, 'collecting': False, 'predicted_sign': predicted, 'is_correct': ok,
                    'accuracy': round(acc, 1), 'confidence': round(conf, 2), 'feedback': feedback}
        # 아직 움직임이 없거나 판정 보류: 구성 자모 모양이 맞는지만 알려 준다
        comps = SIGN_COMPONENTS.get(target, ())
        if snap['current'] and snap['current'] in comps:
            message = f'"{snap["current"]}" 모양이 맞아요! 이제 움직여서 "{target}"을(를) 만들어 보세요'
        else:
            message = f'"{target}" 동작을 해 보세요'
        return {**base, 'collecting': False, 'predicted_sign': None, 'is_correct': False,
                'accuracy': None, 'confidence': 0.0,
                'feedback': {'level': 'waiting', 'message': message, 'color': 'blue', 'score': '-'}}

    predicted = snap['current']
    if not predicted:
        return {'target_sign': target, 'language': 'ksl', 'model_type': 'static', 'hand_detected': False,
                'predicted_sign': None, 'is_correct': False, 'accuracy': 0.0, 'confidence': 0.0,
                'feedback': generate_detailed_feedback(0.0, target, 'ksl')}
    conf = snap['current_confidence']
    ok = predicted == target
    acc = conf * 100 if ok else conf * 50
    return {'target_sign': target, 'language': 'ksl', 'model_type': 'static', 'hand_detected': True,
            'predicted_sign': predicted, 'is_correct': ok, 'accuracy': round(acc, 1),
            'confidence': round(conf, 2), 'feedback': generate_detailed_feedback(acc, target, 'ksl')}

@app.route('/camera_info')
def camera_info():
    """현재 카메라 설정 정보 반환"""
    try:
        # 클라이언트 정보
        client_ip = request.environ.get('HTTP_X_FORWARDED_FOR', request.environ.get('REMOTE_ADDR', ''))
        user_agent = request.headers.get('User-Agent', '')
        
        # 에뮬레이터 감지
        is_emulator = (
            '10.0.2.2' in client_ip or
            '127.0.0.1' in client_ip or
            'localhost' in client_ip
        )
        
        return jsonify({
            'client_ip': client_ip,
            'user_agent': user_agent,
            'is_emulator': is_emulator,
            'camera_device': 0,  # 항상 0번 카메라 사용
            'camera_type': 'laptop_webcam' if is_emulator else 'device_front_camera',
            'platform': {
                'system': os.name,
                'platform': __import__('platform').system()
            }
        })
    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/api/auth/health')
def health_check():
    """서버 상태 확인 (Flutter 앱용)"""
    return jsonify({
        'status': 'healthy',
        'server': 'SignTalk API Server',
        'version': '1.0.0',
        'timestamp': datetime.utcnow().isoformat()
    }), 200

@app.route('/add_char/<lang>')
def add_char(lang):
    if latest_char[lang] and latest_char[lang] not in ["ERR:IDX", "ERR:DIM", ""]:
        recognized_string[lang] += latest_char[lang]
        print(f"✅ 문자 추가: {latest_char[lang]} → {recognized_string[lang]}")
    return jsonify({
        'success': True, 
        'current': latest_char[lang],
        'accumulated': recognized_string[lang]
    })



@app.route('/remove_char/<lang>')
def remove_char(lang):
    if recognized_string[lang]:
        recognized_string[lang] = recognized_string[lang][:-1]
    return jsonify({'success': True})

@app.route('/clear_string/<lang>')
def clear_string(lang):
    recognized_string[lang] = ""
    return jsonify({'success': True})

@app.route('/upload_image/<lang>', methods=['POST'])
def upload_image(lang):
    """디바이스 카메라에서 촬영한 이미지를 받아서 수어 인식 처리"""
    try:
        if 'image' not in request.files:
            return jsonify({'error': 'No image file provided'}), 400
        
        file = request.files['image']
        if file.filename == '':
            return jsonify({'error': 'No image file selected'}), 400
        
        # 이미지 파일을 numpy 배열로 변환
        import numpy as np
        from PIL import Image
        import io
        
        # 파일을 메모리에서 읽기
        image_bytes = file.read()
        image = Image.open(io.BytesIO(image_bytes))
        
        # OpenCV 형식으로 변환
        image_array = np.array(image)
        if len(image_array.shape) == 3 and image_array.shape[2] == 3:
            # RGB to BGR 변환 (OpenCV는 BGR 사용)
            image_array = cv2.cvtColor(image_array, cv2.COLOR_RGB2BGR)
        
        # 수어 인식 처리
        result = process_uploaded_image(image_array, lang)
        
        return jsonify({
            'success': True,
            'recognized_character': result.get('character', ''),
            'confidence': result.get('confidence', 0.0)
        })
        
    except Exception as e:
        print(f"❌ 이미지 업로드 처리 실패: {e}")
        return jsonify({'error': str(e)}), 500

def process_uploaded_image(image, lang):
    """업로드된 이미지에서 수어 인식 처리"""
    try:
        # 언어별 모델 선택
        if lang == 'ksl':
            model = ksl_model
            labels = labels_ksl
        else:
            # ASL 모델이 있다면 여기서 처리
            return {'character': '', 'confidence': 0.0}
        
        if model is None:
            return {'character': '', 'confidence': 0.0}
        
        # 이미지 크기 조정
        image = cv2.resize(image, (320, 240))
        rgb_image = cv2.cvtColor(image, cv2.COLOR_BGR2RGB)
        
        # MediaPipe로 손 랜드마크 추출
        result = hands.process(rgb_image)
        
        if result.multi_hand_landmarks:
            for hand_landmarks in result.multi_hand_landmarks:
                # 좌표 추출
                coords = [v for lm in hand_landmarks.landmark for v in (lm.x, lm.y)]
                input_data = np.array(coords, dtype=np.float32).reshape(1, -1)
                
                # 정규화 적용
                from api.recognition import ksl_norm_mean, ksl_norm_std
                if ksl_norm_mean is not None and ksl_norm_std is not None:
                    input_data = (input_data - ksl_norm_mean) / ksl_norm_std
                
                # 모델 추론 (H5 모델)
                prediction = model.predict(input_data, verbose=0)
                
                idx = np.argmax(prediction)
                confidence = float(np.max(prediction))
                
                if 0 <= idx < len(labels):
                    character = labels[idx]
                    # 전역 변수 업데이트
                    latest_char[lang] = character
                    return {'character': character, 'confidence': confidence}
        
        return {'character': '', 'confidence': 0.0}
        
    except Exception as e:
        print(f"❌ 이미지 처리 실패: {e}")
        return {'character': '', 'confidence': 0.0}



if __name__ == '__main__':
    # 실제 기기에서 접근 가능하도록 0.0.0.0으로 바인딩
    # debug=False: 프로세스 1개만 실행 (캐시 공유 문제 해결)
    app.run(debug=False, host='0.0.0.0', port=5002)