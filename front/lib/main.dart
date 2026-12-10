import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:mjpeg_view/mjpeg_view.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'providers/auth_provider.dart';
import 'services/progress_service.dart';
import 'services/quiz_result_service.dart';
import 'services/quiz_service.dart';
import 'services/jamo_service.dart';
import 'screens/auth_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/my_page_screen.dart';
import 'services/recognition_service.dart';
import 'services/device_frame_packer.dart';
import 'theme/app_theme.dart';
import 'widgets/widgets.dart';
import 'config/server_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ServerConfig.load(); // 실기기용 서버 주소 (로그인 화면에서 설정)
  runApp(const SignTalkApp());
}

class SignTalkApp extends StatelessWidget {
  const SignTalkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => AuthProvider()..initialize(),
      child: MaterialApp(
        title: 'SignTalk',
        theme: AppTheme.light(),
        home: const SplashScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}

class SignTalkHomePage extends StatefulWidget {
  const SignTalkHomePage({super.key});

  @override
  State<SignTalkHomePage> createState() => _SignTalkHomePageState();

  // 스킵된 항목 접근을 위한 정적 메서드
  static Set<String> getSkippedItems() {
    return _SignTalkHomePageState._skippedItems;
  }
}

class _SignTalkHomePageState extends State<SignTalkHomePage> {
  bool isLearningMode = true;
  bool isQuizStarted = false;
  bool showQuizResult = false;
  String selectedQuizType = '';
  int currentQuestionIndex = 0;
  int get totalQuestions => _getCurrentQuizData().length;
  int timeRemaining = 25;
  Timer? _timer;
  int correctAnswers = 0;
  int totalTimeSpent = 0;
  DateTime? quizStartTime;

  // 순차 인식 퀴즈 관련 상태
  bool isSequentialQuiz = false;
  String currentQuizWord = '';
  List<String> expectedSequence = [];
  int currentSequenceStep = 0;
  bool isSequenceCompleted = false;
  List<String> _currentQuizProblems = [];

  // 낱말퀴즈용 섞인 문제 데이터
  List<Map<String, String>> _shuffledQuizData = [];

  // 백엔드 API 연동을 위한 변수들
  String? _currentSessionId;
  String? _currentQuizMode;
  int _questionStartTime = 0;

  // 자모 분해 백그라운드 처리용 변수들
  List<String>? _currentJamoSequence; // 현재 문제의 자모 순서
  int _currentJamoIndex = 0; // 현재 기대하는 자모 인덱스

  // 현재 레벨 가져오기 (백엔드 API용)
  int _getCurrentLevel() {
    final levelProgress = _calculateLevelProgress();
    return levelProgress['level'] ?? 1;
  }

  // 현재 퀴즈 데이터 가져오기 (백엔드에서 받은 _shuffledQuizData 사용)
  List<Map<String, String>> _getCurrentQuizData() {
    if (_shuffledQuizData.isNotEmpty) {
      return _shuffledQuizData;
    }

    // 백엔드 데이터가 없으면 폴백 데이터 사용
    return _generateFallbackQuestions(selectedQuizType);
  }

  // 안전한 현재 문제 데이터 가져오기
  Map<String, String>? _getCurrentQuestion() {
    final data = _getCurrentQuizData();
    if (currentQuestionIndex >= 0 && currentQuestionIndex < data.length) {
      return data[currentQuestionIndex];
    }
    return null;
  }

  // 카메라 스트림 관련 상태
  bool isCameraOn = false;
  String currentLanguage = 'ksl'; // 'ksl' 또는 'asl'
  String workingStreamUrl = ''; // 작동하는 스트림 URL

  // 디바이스 카메라 관련 상태
  bool useDeviceCamera = false; // 디바이스 카메라 사용 여부
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;

  // 카메라 화면(CameraFrame) 상태 판단용
  bool _cameraPermissionDenied = false; // 디바이스 카메라 권한 거부
  bool _deviceCameraFailed = false; // 카메라 없음·초기화 실패
  bool _streamUnreachable = false; // 서버 스트림 URL을 하나도 찾지 못함

  // 인식 결과 관련 상태
  String currentRecognition = '';
  String recognitionString = '';
  Timer? _recognitionTimer;
  Timer? _sequenceAnalysisTimer; // 시퀀스 분석용 타이머 (예전 서버용)
  // 서버가 확정한 글자(commit) 중 마지막으로 처리한 id. null이면 아직 기준점이 없다.
  int? _lastCommitId;
  bool _isFetchingRecognition = false; // 폴링 요청이 겹치지 않게 한다
  // 디바이스 카메라: 기기 세션 id, 보낼 프레임, 마지막으로 쌓은 시각, 응답한 서버 주소
  String? _deviceSessionId;
  final List<Map<String, dynamic>> _pendingDeviceFrames = [];
  int _lastDeviceFrameMs = 0;
  String? _deviceServerUrl;
  String? _lastAnalyzedTarget; // 마지막 분석 목표

  // 진도 관련 상태
  Map<String, dynamic>? userProgress;
  bool isLoadingProgress = false;
  // 진도 자동 불러오기를 이미 시도한 사용자 id. 실패해도 매 프레임 다시 요청하지 않게 한다.
  int? _progressAutoLoadedFor;

  // 손모양 분석 관련 상태
  Map<String, dynamic>? handAnalysis;
  bool isAnalyzing = false;
  String? currentSessionId;
  int? currentLearningSessionId; // 학습 세션 ID
  DateTime? sessionStartTime; // 세션 시작 시간
  int sessionAttempts = 0; // 세션 시도 횟수
  int sessionCorrectAttempts = 0; // 세션 정답 횟수

  // 퀴즈 정답 관련 상태
  bool showCorrectAnswer = false;
  bool isAnswerCorrect = false;
  Timer? _correctAnswerTimer;

  // 시간 초과 배너("시간 초과 · 정답은 ㅁ")에 보일 정답. null이면 배너 없음.
  String? _quizTimeoutAnswer;
  Timer? _quizTimeoutTimer;

  // 학습 진도 관련 상태
  int currentLearningStep = 0; // 현재 학습 단계 (0부터 시작)
  bool isLearningComplete = false; // 학습 완료 여부
  DateTime? lastProgressUpdate; // 마지막 진도 업데이트 시간
  bool isReviewMode = false; // 복습 모드 여부
  int? reviewLevelStep; // 복습 모드에서의 현재 단계

  // 학습 탭 화면: false면 학습 홈(레벨 맵), true면 레슨 진행(카메라)
  bool _inLesson = false;
  String? _lessonBanner; // 한 글자 완료 배너 문구("다음 글자: ㅂ")
  Timer? _lessonBannerTimer;
  bool _levelSheetOpen = false; // 레벨 완료 시트가 떠 있는 동안 진도 체크를 멈춘다

  Map<int, List<dynamic>>? curriculumData; // 백엔드에서 가져온 커리큘럼 데이터
  bool isLoadingCurriculum = false; // 커리큘럼 로딩 상태

  // 레벨별 학습 구조 정의
  final Map<int, List<String>> levelStructure = {
    1: [
      'ㄱ',
      'ㄲ',
      'ㄴ',
      'ㄷ',
      'ㄸ',
      'ㄹ',
      'ㅁ',
      'ㅂ',
      'ㅃ',
      'ㅅ',
      'ㅆ',
    ], // 기초 자음 + 된소리 (11개)
    2: ['ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'], // 고급 자음 + 된소리 (8개)
    3: ['ㅏ', 'ㅑ', 'ㅓ', 'ㅕ', 'ㅗ', 'ㅛ', 'ㅜ', 'ㅠ', 'ㅡ', 'ㅣ'], // 기본 모음 (10개)
    4: ['ㅐ', 'ㅒ', 'ㅔ', 'ㅖ'], // 이중 모음 (4개)
    5: ['ㅘ', 'ㅙ', 'ㅚ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅢ'], // 복합 모음 (7개)
  };
  // 전체 학습 순서 (레벨 순서대로 합친 것)
  final List<String> learningSequence = [
    // 레벨 1: 기초 자음 + 된소리 (11개)
    'ㄱ', 'ㄲ', 'ㄴ', 'ㄷ', 'ㄸ', 'ㄹ', 'ㅁ', 'ㅂ', 'ㅃ', 'ㅅ', 'ㅆ',
    // 레벨 2: 고급 자음 + 된소리 (8개)
    'ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
    // 레벨 3: 기본 모음 (10개)
    'ㅏ', 'ㅑ', 'ㅓ', 'ㅕ', 'ㅗ', 'ㅛ', 'ㅜ', 'ㅠ', 'ㅡ', 'ㅣ',
    // 레벨 4: 이중 모음 (6개)
    'ㅐ', 'ㅒ', 'ㅔ', 'ㅖ', 'ㅘ', 'ㅙ',
    // 레벨 5: 복합 모음 (5개)
    'ㅚ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅢ',
  ];

  // 한글 분해 함수 (유니코드 기반)
  List<String> decomposeHangul(String word) {
    List<String> result = [];

    // 한글 자음 테이블
    const List<String> chosung = [
      'ㄱ',
      'ㄲ',
      'ㄴ',
      'ㄷ',
      'ㄸ',
      'ㄹ',
      'ㅁ',
      'ㅂ',
      'ㅃ',
      'ㅅ',
      'ㅆ',
      'ㅇ',
      'ㅈ',
      'ㅉ',
      'ㅊ',
      'ㅋ',
      'ㅌ',
      'ㅍ',
      'ㅎ',
    ];

    // 한글 모음 테이블
    const List<String> jungsung = [
      'ㅏ',
      'ㅐ',
      'ㅑ',
      'ㅒ',
      'ㅓ',
      'ㅔ',
      'ㅕ',
      'ㅖ',
      'ㅗ',
      'ㅘ',
      'ㅙ',
      'ㅚ',
      'ㅛ',
      'ㅜ',
      'ㅝ',
      'ㅞ',
      'ㅟ',
      'ㅠ',
      'ㅡ',
      'ㅢ',
      'ㅣ',
    ];

    // 한글 받침 테이블
    const List<String> jongsung = [
      '',
      'ㄱ',
      'ㄲ',
      'ㄳ',
      'ㄴ',
      'ㄵ',
      'ㄶ',
      'ㄷ',
      'ㄹ',
      'ㄺ',
      'ㄻ',
      'ㄼ',
      'ㄽ',
      'ㄾ',
      'ㄿ',
      'ㅀ',
      'ㅁ',
      'ㅂ',
      'ㅄ',
      'ㅅ',
      'ㅆ',
      'ㅇ',
      'ㅈ',
      'ㅊ',
      'ㅋ',
      'ㅌ',
      'ㅍ',
      'ㅎ',
    ];

    for (int i = 0; i < word.length; i++) {
      int code = word.codeUnitAt(i);

      // 한글 완성형 범위 체크 (가-힣)
      if (code >= 0xAC00 && code <= 0xD7A3) {
        int base = code - 0xAC00;
        int cho = base ~/ (21 * 28);
        int jung = (base % (21 * 28)) ~/ 28;
        int jong = base % 28;

        result.add(chosung[cho]);
        result.add(jungsung[jung]);
        if (jong > 0) {
          result.add(jongsung[jong]);
        }
      } else {
        // 한글이 아닌 경우 그대로 추가
        result.add(word[i]);
      }
    }

    return result;
  }

  // 동적 문제 생성을 위한 자음/모음 풀
  final List<String> availableChosung = [
    'ㄱ',
    'ㄴ',
    'ㄷ',
    'ㄹ',
    'ㅁ',
    'ㅂ',
    'ㅅ',
    'ㅇ',
    'ㅈ',
    'ㅊ',
    'ㅋ',
    'ㅌ',
    'ㅍ',
    'ㅎ',
  ];

  final List<String> availableJungsung = [
    'ㅏ',
    'ㅑ',
    'ㅓ',
    'ㅕ',
    'ㅗ',
    'ㅛ',
    'ㅜ',
    'ㅠ',
    'ㅡ',
    'ㅣ',
    'ㅐ',
    'ㅔ',
  ];

  final List<String> availableJongsung = [
    'ㄱ',
    'ㄴ',
    'ㄷ',
    'ㄹ',
    'ㅁ',
    'ㅂ',
    'ㅅ',
    'ㅇ',
    'ㅈ',
    'ㅊ',
    'ㅋ',
    'ㅌ',
    'ㅍ',
    'ㅎ',
  ];

  // 동적 문제 생성 함수
  List<String> generateUniqueProblems(String level, int count) {
    List<String> problems = [];

    // 랜덤 셔플링으로 매번 다른 조합
    List<String> chosungPool = List.from(availableChosung)..shuffle();
    List<String> jungsungPool = List.from(availableJungsung)..shuffle();
    List<String> jongsungPool = List.from(availableJongsung)..shuffle();

    for (int i = 0; i < count; i++) {
      if (level == '초급') {
        // 받침 없는 글자 생성
        if (chosungPool.isEmpty || jungsungPool.isEmpty) break;

        String cho = chosungPool.removeAt(0);
        String jung = jungsungPool.removeAt(0);

        String word = _combineHangul(cho, jung, '');
        problems.add(word);
      } else if (level == '중급') {
        // 받침 있는 글자 생성 (자음, 모음, 받침 모두 중복 없이)
        if (chosungPool.isEmpty || jungsungPool.isEmpty || jongsungPool.isEmpty)
          break;

        String cho = chosungPool.removeAt(0);
        String jung = jungsungPool.removeAt(0);

        // 받침은 이미 사용된 자음과 다른 것으로 선택
        List<String> availableJong = jongsungPool
            .where((jong) => jong != cho)
            .toList();
        if (availableJong.isEmpty) {
          // 사용 가능한 받침이 없으면 받침 없는 글자로 생성
          String word = _combineHangul(cho, jung, '');
          problems.add(word);
        } else {
          String jong = availableJong.first;
          jongsungPool.remove(jong); // 사용된 받침 제거

          String word = _combineHangul(cho, jung, jong);
          problems.add(word);
        }
      } else if (level == '고급') {
        // 2글자 단어 생성
        if (chosungPool.length < 2 || jungsungPool.length < 2) break;

        String cho1 = chosungPool.removeAt(0);
        String jung1 = jungsungPool.removeAt(0);
        String cho2 = chosungPool.removeAt(0);
        String jung2 = jungsungPool.removeAt(0);

        String word1 = _combineHangul(cho1, jung1, '');
        String word2 = _combineHangul(cho2, jung2, '');

        problems.add(word1 + word2);
      }
    }

    return problems;
  }

  // 한글 조합 함수 (자음 + 모음 + 받침 → 완성형 한글)
  String _combineHangul(String cho, String jung, String jong) {
    const List<String> chosungList = [
      'ㄱ',
      'ㄲ',
      'ㄴ',
      'ㄷ',
      'ㄸ',
      'ㄹ',
      'ㅁ',
      'ㅂ',
      'ㅃ',
      'ㅅ',
      'ㅆ',
      'ㅇ',
      'ㅈ',
      'ㅉ',
      'ㅊ',
      'ㅋ',
      'ㅌ',
      'ㅍ',
      'ㅎ',
    ];

    const List<String> jungsungList = [
      'ㅏ',
      'ㅐ',
      'ㅑ',
      'ㅒ',
      'ㅓ',
      'ㅔ',
      'ㅕ',
      'ㅖ',
      'ㅗ',
      'ㅘ',
      'ㅙ',
      'ㅚ',
      'ㅛ',
      'ㅜ',
      'ㅝ',
      'ㅞ',
      'ㅟ',
      'ㅠ',
      'ㅡ',
      'ㅢ',
      'ㅣ',
    ];

    const List<String> jongsungList = [
      '',
      'ㄱ',
      'ㄲ',
      'ㄳ',
      'ㄴ',
      'ㄵ',
      'ㄶ',
      'ㄷ',
      'ㄹ',
      'ㄺ',
      'ㄻ',
      'ㄼ',
      'ㄽ',
      'ㄾ',
      'ㄿ',
      'ㅀ',
      'ㅁ',
      'ㅂ',
      'ㅄ',
      'ㅅ',
      'ㅆ',
      'ㅇ',
      'ㅈ',
      'ㅊ',
      'ㅋ',
      'ㅌ',
      'ㅍ',
      'ㅎ',
    ];

    int choIndex = chosungList.indexOf(cho);
    int jungIndex = jungsungList.indexOf(jung);
    int jongIndex = jong.isEmpty ? 0 : jongsungList.indexOf(jong);

    if (choIndex == -1 || jungIndex == -1 || jongIndex == -1) return '';

    int code = 0xAC00 + (choIndex * 21 * 28) + (jungIndex * 28) + jongIndex;
    return String.fromCharCode(code);
  }

  // 고급 문제 풀 (실제 단어들)
  final List<String> advancedProblemsPool = [
    '가족',
    '학교',
    '친구',
    '선생님',
    '사랑',
    '행복',
    '건강',
    '평화',
    '자유',
    '희망',
    '꿈',
    '미래',
    '과거',
    '현재',
    '시간',
    '공간',
    '음식',
    '물건',
    '사람',
    '동물',
    '식물',
    '바다',
    '하늘',
    '땅',
  ];

  // 낱말퀴즈용 로컬 데이터 (백엔드 연결 실패 시에만 사용)
  final Map<String, List<Map<String, String>>> quizData = {
    '낱말퀴즈': [
      // 자음 14개
      {'type': '자음', 'question': 'ㄱ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㄴ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㄷ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㄹ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅁ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅂ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅅ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅇ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅈ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅊ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅋ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅌ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅍ', 'description': '위 자음을 수어로 표현해주세요'},
      {'type': '자음', 'question': 'ㅎ', 'description': '위 자음을 수어로 표현해주세요'},
      // 모음 10개
      {'type': '모음', 'question': 'ㅏ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅑ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅓ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅕ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅗ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅛ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅜ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅠ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅡ', 'description': '위 모음을 수어로 표현해주세요'},
      {'type': '모음', 'question': 'ㅣ', 'description': '위 모음을 수어로 표현해주세요'},
    ],
    // 초급, 중급, 고급은 백엔드 전용 - 로컬 데이터 제거됨
  };

  @override
  void initState() {
    super.initState();
    // 초기화 후 AuthProvider가 준비될 때까지 대기
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // AuthProvider 초기화를 위해 약간 대기
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _loadUserProgress();
        }
      });
    });
    _initializeCamera();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recognitionTimer?.cancel();
    _correctAnswerTimer?.cancel();
    _sequenceAnalysisTimer?.cancel();
    _lessonBannerTimer?.cancel();
    _quizTimeoutTimer?.cancel();
    // 카메라는 앱 종료 시에만 dispose (재사용을 위해)
    _cameraController?.dispose();
    super.dispose();
  }

  // 카메라 초기화 및 플랫폼 감지 (지연 로딩)
  Future<void> _initializeCamera() async {
    // 이미 초기화되어 있으면 스킵 (캐싱)
    if (_isCameraInitialized && _cameraController != null) {
      print('✅ 카메라 이미 초기화됨 (캐시 사용)');
      return;
    }

    try {
      print('🔄 카메라 초기화 시작...');

      // 플랫폼 감지: 실제 기기인지 에뮬레이터인지 확인
      useDeviceCamera = await _isRealDevice();

      if (useDeviceCamera) {
        // 실제 기기: 디바이스 카메라 사용
        await _initializeDeviceCamera();
      }

      print('📱 카메라 모드: ${useDeviceCamera ? "디바이스 카메라" : "서버 스트림"}');
    } catch (e) {
      print('❌ 카메라 초기화 실패: $e');
      useDeviceCamera = false; // 실패 시 서버 스트림 사용
    }
  }

  // 실제 기기인지 확인
  Future<bool> _isRealDevice() async {
    try {
      // Android: 에뮬레이터에서는 서버 스트림 사용 (노트북 웹캠)
      if (Platform.isAndroid) {
        // 에뮬레이터에서는 서버 스트림으로 노트북 웹캠 사용
        print(' Android 에뮬레이터 감지 - 서버 스트림 모드 사용 (노트북 웹캠)');
        return false; // 서버 스트림으로 수어 인식
      }
      // iOS: 실제 기기에서는 디바이스 카메라 사용
      else if (Platform.isIOS) {
        return true; // 실제 기기에서는 디바이스 카메라 사용
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // 디바이스 카메라 초기화 (최적화)
  Future<void> _initializeDeviceCamera() async {
    if (mounted) {
      setState(() {
        _cameraPermissionDenied = false;
        _deviceCameraFailed = false;
      });
    }

    try {
      // 카메라 권한 요청
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        print('❌ 카메라 권한이 거부되었습니다');
        if (mounted) setState(() => _cameraPermissionDenied = true);
        return;
      }

      // 사용 가능한 카메라 목록 가져오기 (캐싱)
      if (_cameras == null || _cameras!.isEmpty) {
        _cameras = await availableCameras();
        if (_cameras == null || _cameras!.isEmpty) {
          print('❌ 사용 가능한 카메라가 없습니다');
          if (mounted) setState(() => _deviceCameraFailed = true);
          return;
        }
      }

      // 전면 카메라 우선 선택 (수어 인식용)
      CameraDescription selectedCamera = _cameras!.first;
      for (var camera in _cameras!) {
        if (camera.lensDirection == CameraLensDirection.front) {
          selectedCamera = camera;
          break;
        }
      }

      // 카메라 컨트롤러 초기화 (저해상도 + 빠른 포맷)
      _cameraController = CameraController(
        selectedCamera,
        ResolutionPreset.low, // 성능 향상: 저해상도 (수어 인식에 충분)
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420, // 빠른 처리
      );

      // 초기화 시작
      final initStartTime = DateTime.now();
      await _cameraController!.initialize();
      final initDuration = DateTime.now().difference(initStartTime);

      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
        });
      }

      print('✅ 디바이스 카메라 초기화 완료 (${initDuration.inMilliseconds}ms, 저해상도 모드)');
    } catch (e) {
      print('❌ 디바이스 카메라 초기화 실패: $e');
      if (mounted) {
        setState(() {
          _isCameraInitialized = false;
          _deviceCameraFailed = true;
        });
      }
    }
  }

  // 사용자 진도 불러오기 (KSL 고정)
  Future<void> _loadUserProgress() async {
    // 로그인하지 않은 경우 진도를 불러오지 않음
    if (!mounted) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    if (!authProvider.isLoggedIn) {
      setState(() {
        userProgress = null;
        isLoadingProgress = false;
      });
      return;
    }

    setState(() {
      isLoadingProgress = true;
    });

    try {
      final result = await ProgressService.getProgress('ksl');
      if (result['success']) {
        setState(() {
          userProgress = result['progress'];
        });
      } else {
        setState(() {
          userProgress = null;
        });
      }
    } catch (e) {
      print('진도 불러오기 실패: $e');
      setState(() {
        userProgress = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          isLoadingProgress = false;
        });
      }
    }
  }

  // 손모양 분석 수행 (학습 모드에서)
  Future<void> _analyzeHandShape() async {
    if (!isLearningMode) return;

    setState(() {
      isAnalyzing = true;
    });

    try {
      // 학습 목표 문자 가져오기
      final targetCharacter = getCurrentLearningCharacter();
      
      // 복합모음/쌍자음 리스트
      const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];
      
      // 목표가 변경되었는지 확인
      if (_lastAnalyzedTarget != targetCharacter) {
        print('🔄 목표 변경 감지: $_lastAnalyzedTarget → $targetCharacter');
        _lastAnalyzedTarget = targetCharacter;
        
        // 시퀀스 사인이면 버퍼 초기화
        if (sequenceSigns.contains(targetCharacter)) {
          await RecognitionService.clearSequenceBuffer();
          // 주기적 분석 시작
          _startSequenceAnalysis(targetCharacter);
        } else {
          // 일반 사인이면 타이머 중지
          _stopSequenceAnalysis();
        }
      }
      
      // 복합모음/쌍자음인 경우 목표 문자를 그대로 사용
      final targetSign = sequenceSigns.contains(targetCharacter) 
          ? targetCharacter 
          : currentRecognition;
      
      print('🔍 손모양 분석 시작: $targetSign (목표: $targetCharacter, 인식: $currentRecognition)');
      
      // 현재 카메라 프레임 캡처 (서버 스트림 모드에서는 불가능하므로 null)
      String? imageData;
      // TODO: 카메라 컨트롤러에서 이미지 캡처 구현 필요
      // 현재는 서버 스트림 모드라 직접 캡처 불가
      
      final result = await RecognitionService.analyzeHandShape(
        targetSign: targetSign,
        language: 'ksl',
        sessionId: currentSessionId,
        imageData: imageData, // 이미지 데이터 전달
      );

      if (result['success']) {
        setState(() {
          handAnalysis = result['analysis'];
        });
        
        // 시퀀스 사인인 경우 수집 진행률 표시
        if (sequenceSigns.contains(targetCharacter)) {
          final analysis = result['analysis'];
          final isCollecting = analysis['collecting'] == true;
          final bufferSize = analysis['buffer_size'] ?? 0;
          
          if (isCollecting) {
            print('📊 시퀀스 수집 중: $bufferSize/5 프레임');
          } else if (analysis['predicted_sign'] != null) {
            print('✅ 시퀀스 예측 완료: ${analysis['predicted_sign']} (정확도: ${analysis['accuracy']}%)');
          }
        }
      }
    } catch (e) {
      print('손모양 분석 실패: $e');
    } finally {
      setState(() {
        isAnalyzing = false;
      });
    }
  }

  // 시퀀스 분석 시작 (주기적 호출)
  void _startSequenceAnalysis(String targetSign) {
    // 예전 서버(commits 없음)용. 새 서버는 서버 스트림·디바이스 카메라 모두
    // 인식 결과 응답(?target= / target)의 analysis를 쓰므로 이 타이머를 켜지 않는다.
    print('🎬 시퀀스 분석 타이머 시작: $targetSign');
    
    // 기존 타이머 중지
    _sequenceAnalysisTimer?.cancel();
    
    // 200ms마다 분석 요청 (초당 5프레임)
    _sequenceAnalysisTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (timer) async {
        if (!isLearningMode || getCurrentLearningCharacter() != targetSign) {
          // 학습 모드가 아니거나 목표가 변경되면 중지
          _stopSequenceAnalysis();
          return;
        }
        
        try {
          final result = await RecognitionService.analyzeSequenceContinuous(
            targetSign: targetSign,
            language: 'ksl',
            sessionId: currentSessionId,
          );
          
          if (result['success'] && mounted) {
            setState(() {
              handAnalysis = result['analysis'];
            });
          }
        } catch (e) {
          print('시퀀스 분석 오류: $e');
        }
      },
    );
  }

  // 시퀀스 분석 중지
  void _stopSequenceAnalysis() {
    print('⏹️ 시퀀스 분석 타이머 중지');
    _sequenceAnalysisTimer?.cancel();
    _sequenceAnalysisTimer = null;
  }


  // 학습 세션 시작
  Future<void> _startLearningSession() async {
    if (!isLearningMode) return;

    try {
      final result = await RecognitionService.startRecognitionSession(
        language: 'ksl',
        mode: 'learning',
      );

      if (result['success']) {
        setState(() {
          currentSessionId = result['session_id'];
        });
      }
    } catch (e) {
      print('학습 세션 시작 실패: $e');
    }
  }

  // 현재 레벨과 진도 계산
  Map<String, dynamic> _calculateLevelProgress() {
    if (userProgress == null) {
      // 백엔드 연결 실패 시 로컬 저장소에서 진도 복원 시도
      print('⚠️ userProgress가 null입니다. 로컬 상태 확인 중...');
      return {'level': 1, 'progress': 0, 'currentStep': 0};
    }

    final completedLessons = List<String>.from(
      userProgress!['completed_lessons'] ?? [],
    );
    Set<String> uniqueCompleted = completedLessons.toSet();

    // 학습 순서대로 몇 개까지 완료했는지 확인
    int completedCount = 0;
    for (int i = 0; i < learningSequence.length; i++) {
      if (uniqueCompleted.contains(learningSequence[i])) {
        completedCount = i + 1;
      } else {
        break; // 순서대로 완료하지 않았으면 중단
      }
    }

    // 레벨별로 진도 계산
    int currentLevel = 1;
    int levelProgress = 0;
    int totalCompleted = completedCount;

    for (int level = 1; level <= 5; level++) {
      int levelSize = levelStructure[level]!.length;

      if (totalCompleted >= levelSize) {
        // 이 레벨 완료
        totalCompleted -= levelSize;
        currentLevel = level + 1;
        levelProgress = 0;
      } else {
        // 이 레벨에서 진행 중
        currentLevel = level;
        levelProgress = ((totalCompleted / levelSize) * 100).round();
        break;
      }
    }

    // 모든 레벨 완료 시
    if (currentLevel > 5) {
      currentLevel = 5;
      levelProgress = 100;
    }

    return {
      'level': currentLevel,
      'progress': levelProgress,
      'currentStep': completedCount.clamp(0, learningSequence.length),
    };
  }

  // 완료된 문자 수에 따른 올바른 레벨 계산
  int _calculateCorrectLevel(int completedCount) {
    // 레벨별 문자 수: 레벨1(11개), 레벨2(8개), 레벨3(10개), 레벨4(4개), 레벨5(7개) = 40개
    // 각 레벨을 완전히 마스터해야 다음 레벨로 진급
    if (completedCount < 11) return 1; // 0-10개: 레벨 1 (진행중)
    if (completedCount < 19) return 2; // 11-18개: 레벨 2 (레벨1 완료, 레벨2 진행중)
    if (completedCount < 29) return 3; // 19-28개: 레벨 3 (레벨2 완료, 레벨3 진행중)
    if (completedCount < 33) return 4; // 29-32개: 레벨 4 (레벨3 완료, 레벨4 진행중)
    if (completedCount < 40) return 5; // 33-39개: 레벨 5 (레벨4 완료, 레벨5 진행중)
    return 6; // 40개 이상: 전체 완료! 축하 다이얼로그 표시
  }

  // 백엔드 진도 데이터에서 현재 학습 단계 계산 (기존 함수 유지)
  int _calculateCurrentStepFromProgress() {
    return _calculateLevelProgress()['currentStep'];
  }

  // 현재 학습 단계의 수어 문자 가져오기
  String getCurrentLearningCharacter() {
    int step = isReviewMode && reviewLevelStep != null
        ? reviewLevelStep!
        : _calculateCurrentStepFromProgress();
    if (step >= learningSequence.length) {
      return '완료';
    }
    return learningSequence[step];
  }

  // 현재 학습 단계의 이미지 경로 가져오기
  String getCurrentLearningImagePath() {
    int step = isReviewMode && reviewLevelStep != null
        ? reviewLevelStep!
        : _calculateCurrentStepFromProgress();
    if (step >= learningSequence.length) {
      return '';
    }
    return 'assets/images/${learningSequence[step]}.jpg';
  }

  // 학습 진도 체크 및 업데이트.
  // committed: 서버가 확정한 글자. 주면 쌍자음·복합모음도 이 글자로만 판정한다.
  void _checkLearningProgress({String? committed}) {
    if (!isLearningMode || !_inLesson || _levelSheetOpen) return;

    // 쿨다운 체크 (3초 이내 중복 처리 방지).
    // 확정 글자는 한 번만 오므로 쿨다운을 두면 빨리 친 다음 글자를 버리게 된다.
    if (committed == null &&
        lastProgressUpdate != null &&
        DateTime.now().difference(lastProgressUpdate!).inSeconds < 3) {
      return;
    }

    String currentTarget = getCurrentLearningCharacter();

    // 복합모음/쌍자음 리스트
    const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];

    // 복합모음/쌍자음인 경우 손모양 분석 결과로 판단
    bool isCorrect = false;

    if (committed != null) {
      isCorrect = committed == currentTarget;
    } else if (sequenceSigns.contains(currentTarget)) {
      // 복합모음/쌍자음: 백엔드 분석 결과로 판단
      if (handAnalysis != null) {
        String? predictedSign = handAnalysis!['predicted_sign'];
        bool? isCorrectPrediction = handAnalysis!['is_correct'];
        double? accuracy = handAnalysis!['accuracy'] != null 
            ? (handAnalysis!['accuracy'] as num).toDouble() 
            : null;
        bool? isCollecting = handAnalysis!['collecting'];
        
        // 수집 중이면 아직 판단하지 않음
        if (isCollecting == true) {
          print('📊 시퀀스 수집 중... (${handAnalysis!['buffer_size']}/5 프레임)');
          return;
        }
        
        // 조건: 백엔드가 정답으로 예측 + 정확도 80% 이상
        if (isCorrectPrediction == true && accuracy != null && accuracy >= 80.0) {
          isCorrect = true;
          print('✅ 복합모음/쌍자음 통과: $currentTarget (예측: $predictedSign, 정확도: ${accuracy.toStringAsFixed(1)}%)');
        } else {
          print('❌ 복합모음/쌍자음 미통과: $currentTarget (예측: $predictedSign, 정확도: ${accuracy?.toStringAsFixed(1) ?? "N/A"}%)');
        }
      }
    } else {
      // 일반 자음/모음: 정확한 인식 필요
      if (currentRecognition.isEmpty) return;
      isCorrect = currentRecognition == currentTarget && currentRecognition.trim().isNotEmpty;
    }

    // 정답 체크
    if (isCorrect) {
      // 마지막 업데이트 시간 기록
      lastProgressUpdate = DateTime.now();

      if (isReviewMode) {
        // 복습 모드: 다음 문자로 이동
        _handleReviewProgress(currentTarget);
      } else {
        // 일반 학습 모드: 백엔드 진도 업데이트
        _updateBackendProgress(currentTarget);
      }

      // 인식 결과 초기화 (중복 처리 방지)
      setState(() {
        currentRecognition = '';
        handAnalysis = null; // 분석 결과도 초기화
      });
    }
  }

  // 복습 모드 진도 처리
  void _handleReviewProgress(String completedCharacter) {
    setState(() {
      reviewLevelStep = reviewLevelStep! + 1;
    });

    // 현재 복습 중인 레벨의 마지막 문자인지 확인
    int currentReviewLevel = _getCurrentReviewLevel();
    int levelEndIndex = _getLevelEndIndex(currentReviewLevel);

    if (reviewLevelStep! > levelEndIndex) {
      // 레벨 복습 완료: 레벨 맵으로 돌아가 축하 시트를 띄운다
      _exitLesson();
      _showLevelCompleteSheet(
        currentReviewLevel,
        review: true,
        allDone: currentReviewLevel == 5,
      );
    } else {
      // 다음 문자로 진행
      String nextCharacter = learningSequence[reviewLevelStep!];
      _showLessonBanner('다음 글자: $nextCharacter');
    }
  }

  // 현재 복습 중인 레벨 계산
  int _getCurrentReviewLevel() {
    int step = reviewLevelStep!;
    int currentLevel = 1;
    int totalSteps = 0;

    for (int level = 1; level <= 5; level++) {
      int levelSize = levelStructure[level]!.length;
      if (step < totalSteps + levelSize) {
        return level;
      }
      totalSteps += levelSize;
      currentLevel = level + 1;
    }
    return currentLevel;
  }

  // 레벨의 마지막 인덱스 계산
  int _getLevelEndIndex(int level) {
    int endIndex = -1;
    for (int i = 1; i <= level; i++) {
      endIndex += levelStructure[i]!.length;
    }
    return endIndex;
  }

  // 스킵 시 로컬 진도 업데이트 (백엔드 API 없이 로컬에서만 처리)
  void _updateLocalProgressForSkip(String skippedCharacter) {
    try {
      print('🔄 스킵 로컬 진도 업데이트: $skippedCharacter');

      // 현재 진도에서 완료된 레슨 가져오기
      final completedLessons = List<String>.from(
        userProgress?['completed_lessons'] ?? [],
      );

      // 스킵된 항목을 완료된 레슨에 추가 (진도 계산을 위해)
      Set<String> uniqueLessons = completedLessons.toSet();
      if (!uniqueLessons.contains(skippedCharacter)) {
        uniqueLessons.add(skippedCharacter);
      }

      // 학습 순서대로 정렬
      List<String> sortedLessons = learningSequence
          .where((char) => uniqueLessons.contains(char))
          .toList();

      // 레벨 계산 (완료 + 스킵 포함)
      int currentLevel = _calculateCorrectLevel(sortedLessons.length);

      // 로컬 진도 업데이트 (점수는 추가하지 않음 - 스킵이므로)
      setState(() {
        userProgress = {
          ...userProgress ?? {},
          'completed_lessons': sortedLessons,
          'level': currentLevel,
          'total_score': userProgress?['total_score'] ?? 0, // 점수는 그대로 유지
        };
      });

      print('스킵 후 업데이트된 진도: ${userProgress?['completed_lessons']}');

      // 다음 학습 문자 확인
      final nextCharacter = getCurrentLearningCharacter();
      print('다음 학습 문자: $nextCharacter');

      // 쌍자음/복합모음 리스트
      const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];
      
      // 다음 문자가 쌍자음/복합모음이면 버퍼 초기화
      if (sequenceSigns.contains(nextCharacter)) {
        print('🔄 스킵 후 다음 문자가 시퀀스 사인 → 버퍼 초기화: $nextCharacter');
        RecognitionService.clearSequenceBuffer();
      }

      if (nextCharacter == '완료') {
        // 모든 학습 완료 시 축하 다이얼로그 표시
        _showAllLevelsCompletedDialog();
      }
    } catch (e) {
      print('❌ 스킵 로컬 진도 업데이트 실패: $e');
    }
  }

  // 백엔드 진도 업데이트
  Future<void> _updateBackendProgress(String completedCharacter) async {
    try {
      print('🎯 진도 업데이트 시작: $completedCharacter');

      // 로컬 진도 먼저 업데이트
      final completedLessons = List<String>.from(
        userProgress?['completed_lessons'] ?? [],
      );
      Set<String> uniqueLessons = completedLessons.toSet();
      if (!uniqueLessons.contains(completedCharacter)) {
        uniqueLessons.add(completedCharacter);
      }

      List<String> sortedLessons = learningSequence
          .where((char) => uniqueLessons.contains(char))
          .toList();

      int currentLevel = _calculateCorrectLevel(sortedLessons.length);

      // 로컬 상태 즉시 업데이트
      setState(() {
        userProgress = {
          'completed_lessons': sortedLessons,
          'level': currentLevel,
          'total_score': (userProgress?['total_score'] ?? 0) + 10,
        };
      });

      // 다음 학습 문자 계산
      final nextCharacter = getCurrentLearningCharacter();
      print('🎯 다음 학습 문자: $nextCharacter');

      // 쌍자음/복합모음 리스트
      const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];
      
      // 다음 문자가 쌍자음/복합모음이면 버퍼 초기화
      if (sequenceSigns.contains(nextCharacter)) {
        print('🔄 다음 문자가 시퀀스 사인 → 버퍼 초기화: $nextCharacter');
        await RecognitionService.clearSequenceBuffer();
      }

      // 성공 표시: 레벨 경계를 넘으면 완료 시트, 아니면 화면 안 배너
      if (nextCharacter == '완료') {
        _showAllLevelsCompletedDialog();
      } else {
        final completedLevel =
            _levelOfStep(learningSequence.indexOf(completedCharacter));
        final nextLevel = _levelOfStep(learningSequence.indexOf(nextCharacter));
        if (nextLevel > completedLevel) {
          _showLevelCompleteSheet(completedLevel);
        } else {
          _showLessonBanner('다음 글자: $nextCharacter');
        }
      }

      // 백엔드 업데이트 시도
      await ProgressService.saveRecognition(
        language: 'ksl',
        recognizedText: completedCharacter,
        confidenceScore: 1.0,
        sessionDuration: 0,
      );

      final result = await ProgressService.updateProgress('ksl', {
        'completed_lessons': sortedLessons,
        'level': currentLevel,
        'total_score': userProgress?['total_score'] ?? 0,
      });

      print('📡 백엔드 업데이트: ${result['success']}');
    } catch (e) {
      print('❌ 진도 업데이트 실패: $e');
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (timeRemaining > 0) {
        setState(() {
          timeRemaining--;
        });
      } else {
        _timer?.cancel();
        _showQuizTimeout();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _quizTimeoutTimer?.cancel();
    _quizTimeoutAnswer = null;
  }

  // 시간 초과: "시간 초과 · 정답은 ㅁ" 배너를 1.5초 보여 준 뒤 다음 문제로 간다.
  void _showQuizTimeout() {
    final answer = _getCurrentQuestion()?['question'] ?? currentQuizWord;
    AppHaptics.forStatus(AppStatus.warning);
    setState(() => _quizTimeoutAnswer = answer);
    _quizTimeoutTimer?.cancel();
    _quizTimeoutTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      setState(() => _quizTimeoutAnswer = null);
      // 배너가 떠 있는 동안 퀴즈를 그만뒀으면 넘어가지 않는다
      if (isQuizStarted) _nextQuestion();
    });
  }

  void _nextQuestion() {
    _correctAnswerTimer?.cancel();

    final quizData = _getCurrentQuizData();
    if (currentQuestionIndex < quizData.length - 1) {
      setState(() {
        currentQuestionIndex++;

        // 새 문제 시작 시간 업데이트
        _questionStartTime = DateTime.now().millisecondsSinceEpoch;

        if (isSequentialQuiz) {
          // 순차 퀴즈: 다음 단어로 이동
          if (currentQuestionIndex < _currentQuizProblems.length) {
            currentQuizWord = _currentQuizProblems[currentQuestionIndex];
            expectedSequence = decomposeHangul(currentQuizWord);
            currentSequenceStep = 0;
            isSequenceCompleted = false;
            timeRemaining = 30;
          }
        } else {
          // 기존 퀴즈
          timeRemaining = 25;
        }

        showCorrectAnswer = false;
        isAnswerCorrect = false;
      });

      // 다음 문제의 자모 분해 준비
      _resetJamoSequence();
      _prepareJamoSequence();
      _startTimer();
    } else {
      // 퀴즈 완료
      _stopTimer();
      setState(() {
        isQuizStarted = false;
        showQuizResult = true;
        showCorrectAnswer = false;
        isAnswerCorrect = false;
        isSequentialQuiz = false; // 순차 퀴즈 모드 해제
        // 실제 소요시간 계산 (퀴즈 시작부터 현재까지)
        if (quizStartTime != null) {
          totalTimeSpent = DateTime.now().difference(quizStartTime!).inSeconds;
        }
      });

      // 퀴즈 결과 자동 저장
      _saveQuizResult();
    }
  }

  // 퀴즈 결과 저장
  Future<void> _saveQuizResult() async {
    try {
      // 모드명 매핑
      String mode = selectedQuizType;
      if (selectedQuizType == '날말퀴즈') {
        mode = '낱말퀴즈';
      }

      // 넘긴 문제 수 계산 (총 문제 - 정답 = 오답 + 넘긴 문제)
      int skippedProblems = totalQuestions - correctAnswers;

      // 정확도 계산
      double accuracy = totalQuestions > 0
          ? (correctAnswers / totalQuestions * 100)
          : 0;

      print('🎯 퀴즈 결과 저장 중...');
      print('📝 모드: $mode');
      print('📊 총 문제: $totalQuestions개');
      print('✅ 정답: $correctAnswers개');
      print('❌ 오답/넘긴: $skippedProblems개');
      print('📈 정확도: ${accuracy.toStringAsFixed(1)}%');
      print('⏱️ 소요시간: ${totalTimeSpent}초');

      bool success = await QuizResultService.saveQuizResult(
        mode: mode,
        totalProblems: totalQuestions,
        solvedProblems: correctAnswers,
        skippedProblems: skippedProblems,
        accuracy: accuracy,
        responseTime: totalTimeSpent,
      );

      if (success) {
        print('✅ 퀴즈 결과 저장 완료!');
      } else {
        print('❌ 퀴즈 결과 저장 실패');
      }
    } catch (e) {
      print('💥 퀴즈 결과 저장 오류: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final windowSize = AppBreakpoints.of(context);
    final expanded = windowSize == WindowSize.expanded;
    // 본문 최대 폭: 넓은 화면은 2단이 들어갈 만큼, 중간 폭은 1단 카드가
    // 너무 늘어나지 않을 만큼. 좁은 화면은 화면 폭 그대로다.
    final double maxContentWidth = switch (windowSize) {
      WindowSize.expanded => 1200,
      WindowSize.medium => 720,
      WindowSize.compact => double.infinity,
    };

    // Main content area
    final content = Padding(
              padding: const EdgeInsets.all(16.0),
              child: SingleChildScrollView(
                child: Center(
                child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxContentWidth),
                child: Column(
                  children: [
                    // Content based on mode
                    if (showQuizResult) ...[
                      // Quiz result screen
                      _buildQuizResultScreen(),
                    ] else if (isQuizStarted) ...[
                      // 퀴즈 진행: 문제·카메라·버튼(그만하기 / 건너뛰기)
                      _buildQuizSession(),
                    ] else if (isLearningMode) ...[
                      // Learning mode content (학습모드): 레벨 맵 또는 레슨 진행
                      if (_inLesson) _buildLessonView() else _buildLearningHome(),
                    ] else ...[
                      // Quiz mode content
                      _buildQuizModeContent(),
                    ],
                    const SizedBox(height: 24),
                    // Bottom description
                    _buildBottomDescription(),

                    const SizedBox(height: 40),
                  ],
                ),
                ),
                ),
              ),
            );

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          // Header
          _buildHeader(),
          Expanded(
            child: expanded
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildNavigationRail(),
                      const VerticalDivider(width: 1),
                      Expanded(child: content),
                    ],
                  )
                : content,
          ),
        ],
      ),
      bottomNavigationBar: expanded ? null : _buildNavigationBar(),
    );
  }

  // ---- 내비게이션(학습 / 퀴즈 / 내 정보) ----

  int get _navIndex => isLearningMode ? 0 : 1;

  void _onNavSelected(int index) {
    switch (index) {
      case 0:
        _selectLearningTab();
      case 1:
        _selectQuizTab();
      case 2:
        _openMyInfo();
    }
  }

  Widget _buildNavigationBar() {
    return NavigationBar(
      selectedIndex: _navIndex,
      onDestinationSelected: _onNavSelected,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.school_outlined),
          selectedIcon: Icon(Icons.school_rounded),
          label: '학습',
        ),
        NavigationDestination(
          icon: Icon(Icons.quiz_outlined),
          selectedIcon: Icon(Icons.quiz_rounded),
          label: '퀴즈',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          label: '내 정보',
        ),
      ],
    );
  }

  Widget _buildNavigationRail() {
    return NavigationRail(
      selectedIndex: _navIndex,
      onDestinationSelected: _onNavSelected,
      labelType: NavigationRailLabelType.all,
      destinations: const [
        NavigationRailDestination(
          icon: Icon(Icons.school_outlined),
          selectedIcon: Icon(Icons.school_rounded),
          label: Text('학습'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.quiz_outlined),
          selectedIcon: Icon(Icons.quiz_rounded),
          label: Text('퀴즈'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.person_outline_rounded),
          label: Text('내 정보'),
        ),
      ],
    );
  }

  // 학습 탭: 퀴즈 상태를 정리한다. 레슨 중이었으면 레슨으로 돌아간다.
  void _selectLearningTab() {
    setState(() {
      isLearningMode = true;
      // 퀴즈 모드 상태 초기화
      isQuizStarted = false;
      showQuizResult = false;
      selectedQuizType = '';
      currentQuestionIndex = 0;
      correctAnswers = 0;
      isSequentialQuiz = false;
      showCorrectAnswer = false;
      isAnswerCorrect = false;
      _shuffledQuizData.clear();
      _lastAnalyzedTarget = null; // 목표 초기화
    });
    _stopTimer(); // 타이머 정지
  }

  void _selectQuizTab() {
    setState(() {
      isLearningMode = false;
    });
  }

  // 내 정보: 로그인했으면 마이페이지, 아니면 로그인 화면
  void _openMyInfo() {
    final loggedIn =
        Provider.of<AuthProvider>(context, listen: false).isLoggedIn;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            loggedIn ? const MyPageScreen() : const AuthScreen(),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: AppShadows.card,
      ),
      // 휴대폰 상태 표시줄·노치 아래로 내용을 내린다(흰 배경은 그 뒤까지 깐다).
      child: SafeArea(
        bottom: false,
        child: Row(
        children: [
          // Logo (누르면 홈으로)
          Semantics(
            button: true,
            label: 'SignTalk 홈',
            child: InkWell(
              borderRadius: AppRadius.buttonAll,
              onTap: () {
                // 홈으로 리디렉션 (모든 상태 초기화)
                if (_inLesson) _exitLesson();
                setState(() {
                  isLearningMode = true;
                  isQuizStarted = false;
                  showQuizResult = false;
                  selectedQuizType = '';
                  currentQuestionIndex = 0;
                  correctAnswers = 0;
                  totalTimeSpent = 0;
                  isReviewMode = false;
                  reviewLevelStep = null;
                });
              },
              // 마크 36 + 위아래 6 = 터치 영역 48px.
              child: const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.x1,
                  vertical: 6,
                ),
                child: BrandLogo(markSize: 36),
              ),
            ),
          ),

          const Spacer(),

          // Login button
          _buildLoginButton(),
        ],
      ),
      ),
    );
  }

  Widget _buildLoginButton() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        if (authProvider.isLoggedIn && authProvider.user != null) {
          // 로그인된 상태
          return PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'logout') {
                authProvider.logout();
                AppFeedback.info(context, '로그아웃했어요');
              } else if (value == 'mypage') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const MyPageScreen()),
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'profile',
                enabled: false,
                child: Row(
                  children: [
                    const Icon(
                      Icons.person,
                      size: 18,
                      color: AppColors.primary600,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      authProvider.user!.nickname ??
                          authProvider.user!.username,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.ink900,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'mypage',
                child: Row(
                  children: [
                    Icon(
                      Icons.account_circle,
                      size: 18,
                      color: AppColors.primary600,
                    ),
                    SizedBox(width: 8),
                    Text('마이페이지'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18, color: AppColors.errorFg),
                    SizedBox(width: 8),
                    Text('로그아웃'),
                  ],
                ),
              ),
            ],
            tooltip: '내 정보 메뉴',
            // 그라데이션 대신 단색 외곽선 칩. 터치 영역 48px.
            child: Container(
              constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3),
              decoration: BoxDecoration(
                color: AppColors.primary50,
                border: Border.all(color: AppColors.primary600),
                borderRadius: AppRadius.pillAll,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person, size: 20, color: AppColors.primary700),
                  const SizedBox(width: AppSpacing.x1),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(
                      authProvider.user?.nickname ??
                          authProvider.user?.username ??
                          'Unknown',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppTextSize.bodySm,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary700,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 20,
                    color: AppColors.primary700,
                  ),
                ],
              ),
            ),
          );
        } else {
          // 로그인되지 않은 상태
          // 헤더 안이라 주 버튼(56)보다 낮은 48px 단색 버튼을 쓴다.
          return FilledButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AuthScreen()),
              );
            },
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, AppSizes.minTouch),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x4),
            ),
            icon: const Icon(Icons.login, size: 20),
            label: const Text('로그인'),
          );
        }
      },
    );
  }

  // 카메라 화면 상태. CameraFrame은 상태 판단을 하지 않으므로 여기서 정한다.
  CameraFrameState get _cameraFrameState {
    if (!isCameraOn) return CameraFrameState.off;
    if (useDeviceCamera) {
      if (_cameraPermissionDenied) return CameraFrameState.permissionDenied;
      if (_deviceCameraFailed) return CameraFrameState.unavailable;
      if (!_isCameraInitialized || _cameraController == null) {
        return CameraFrameState.loading;
      }
      return CameraFrameState.live;
    }
    if (workingStreamUrl.isNotEmpty) return CameraFrameState.live;
    if (_streamUnreachable) return CameraFrameState.serverUnreachable;
    return CameraFrameState.loading;
  }

  // 카메라 영역(히어로). 세로 화면은 3:4, 넓은 화면은 4:3이고
  // 화면 높이의 55%를 넘지 않는다. 영상은 비율을 유지한다(contain + 레터박스).
  Widget _buildCameraArea() {
    final state = _cameraFrameState;
    final compact = AppBreakpoints.of(context) == WindowSize.compact;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.55;

    Widget? video;
    if (state == CameraFrameState.live) {
      video = useDeviceCamera
          ? CameraPreview(_cameraController!)
          : MjpegView(
              uri: workingStreamUrl,
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
            );
    }

    // 손 감지 칩은 학습 중 분석 결과가 있을 때만 보인다.
    final handDetected = isLearningMode && !isQuizStarted
        ? (handAnalysis?['hand_detected'] as bool?)
        : null;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Align(
        heightFactor: 1,
        child: CameraFrame(
          state: state,
          aspectRatio: compact ? 3 / 4 : 4 / 3,
          loadingMessage: useDeviceCamera
              ? '카메라를 준비하고 있어요'
              : '인식 서버에 연결하고 있어요',
          onTurnOn: _toggleCamera,
          onRetry: _retryCamera,
          onOpenSettings: openAppSettings,
          overlay: CameraLiveOverlay(
            handDetected: handDetected,
            onTurnOff: _toggleCamera,
          ),
          child: video,
        ),
      ),
    );
  }

  // 오류 상태의 "다시 시도". 기존 초기화 함수를 다시 부른다.
  Future<void> _retryCamera() async {
    if (useDeviceCamera) {
      // 초기화에 실패한 컨트롤러는 버리고 새로 만든다.
      if (!_isCameraInitialized && _cameraController != null) {
        await _cameraController!.dispose();
        _cameraController = null;
      }
      await _initializeDeviceCamera();
      if (_isCameraInitialized && isCameraOn) {
        _startDeviceCameraRecognition();
      }
    } else {
      await _findWorkingStreamUrl();
    }
  }

  // 학습 화면: 목표 카드 → 카메라 → 액션바 → 인식 결과.
  // 넓은 화면(≥840)에서는 왼쪽 60%에 카메라, 오른쪽에 목표·결과를 둔다.
  Widget _buildLearningSession() {
    final target = getCurrentLearningCharacter();
    final hasTarget = target != '완료';

    final targetCard = hasTarget
        ? TargetCard(
            glyph: target,
            imagePath: getCurrentLearningImagePath(),
            isSequence: RecognitionService.isSequenceSign(target),
          )
        : null;

    final camera = _buildBoundCamera(
      hasTarget ? _buildLearningActionBar() : null,
    );

    if (AppBreakpoints.of(context) == WindowSize.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 화면에서는 카메라가 왼쪽이지만, 스크린 리더는 목표 글자를 먼저 읽는다.
          Expanded(flex: 3, child: _readingOrder(2, camera)),
          const SizedBox(width: AppSpacing.x6),
          Expanded(
            flex: 2,
            child: _readingOrder(
              1,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (targetCard != null) ...[
                    targetCard,
                    const SizedBox(height: AppSpacing.x4),
                  ],
                  _buildRecognitionArea(),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (targetCard != null) ...[
          targetCard,
          const SizedBox(height: AppSpacing.x4),
        ],
        camera,
        const SizedBox(height: AppSpacing.x4),
        _buildRecognitionArea(),
      ],
    );
  }

  // 카메라는 높이 제한(화면 55%) 때문에 열보다 좁아질 수 있다.
  // 아래 액션바가 카메라 양 끝에 맞도록 둘을 카메라 폭으로 묶는다.
  // 학습 레슨과 퀴즈 진행이 같이 쓴다.
  Widget _buildBoundCamera(Widget? actionBar) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = AppBreakpoints.of(context) == WindowSize.compact;
        final aspect = compact ? 3 / 4 : 4 / 3;
        final maxHeight = MediaQuery.sizeOf(context).height * 0.55;
        final width = constraints.maxWidth.clamp(0.0, maxHeight * aspect);
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCameraArea(),
                if (actionBar != null) ...[
                  const SizedBox(height: AppSpacing.x3),
                  actionBar,
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // 2단 화면에서 스크린 리더가 읽는 순서를 정한다(작은 수가 먼저).
  // 키보드 Tab 순서는 바꾸지 않는다. 오른쪽 열(문제·목표)에는 포커스 받을
  // 요소가 없어서, 왼쪽 카메라 버튼부터 가는 기본 순서가 그대로 맞다.
  Widget _readingOrder(double order, Widget child) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: OrdinalSortKey(order),
      child: child,
    );
  }

  // 퀴즈 진행: 넓은 화면(840 이상)은 왼쪽 카메라 + 오른쪽 문제,
  // 그보다 좁으면 문제 → 카메라 → 버튼 순서다.
  Widget _buildQuizSession() {
    final camera = _buildBoundCamera(_buildQuizActionBar());
    if (AppBreakpoints.of(context) == WindowSize.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 스크린 리더는 문제(오른쪽)를 먼저, 카메라·버튼(왼쪽)을 나중에 읽는다.
          Expanded(flex: 3, child: _readingOrder(2, camera)),
          const SizedBox(width: AppSpacing.x6),
          Expanded(flex: 2, child: _readingOrder(1, _buildQuizScreen())),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildQuizScreen(),
        const SizedBox(height: AppSpacing.x4),
        camera,
      ],
    );
  }

  // 카메라 아래 액션바. 건너뛰기는 보조 버튼(48px)이다.
  Widget _buildLearningActionBar() {
    return Align(
      alignment: Alignment.centerRight,
      child: OutlinedButton.icon(
        onPressed: _handleSkipLearning,
        icon: const Icon(Icons.skip_next_rounded),
        label: const Text('건너뛰기'),
      ),
    );
  }

  Future<void> _toggleCamera() async {
    if (!isCameraOn) {
      // 카메라를 켤 때
      setState(() {
        isCameraOn = true;

        // 학습 모드 세션 설정 (카메라 켜기 시)
        if (isLearningMode && _currentSessionId == null) {
          _currentSessionId =
              'learning_${DateTime.now().millisecondsSinceEpoch}';
          _questionStartTime = DateTime.now().millisecondsSinceEpoch;
        }
      });

      // 카메라가 초기화되지 않았으면 초기화 (지연 로딩)
      if (!_isCameraInitialized && _cameraController == null) {
        await _initializeCamera();
      }

      if (useDeviceCamera) {
        // 디바이스 카메라 사용 시
        _startDeviceCameraRecognition();
      } else {
        // 서버 스트림 사용 시
        _findWorkingStreamUrl();
        _startRecognitionPolling();
      }
    } else {
      // 카메라를 끄 때 (카메라는 dispose하지 않고 재사용)
      setState(() {
        isCameraOn = false;
        _streamUnreachable = false;
      });
      _stopRecognitionPolling();
      workingStreamUrl = '';
    }
  }

  // 디바이스 카메라 인식 시작.
  // 사진을 2초마다 찍는 대신 카메라 이미지 스트림을 20fps로 솎아 150ms마다 묶어 보낸다.
  // 서버는 기기마다 서버 카메라 스트림과 같은 인식기(쌍자음·복합모음, 글자 확정)를 돌린다.
  void _startDeviceCameraRecognition() {
    final controller = _cameraController;
    if (!_isCameraInitialized || controller == null) {
      print('❌ 디바이스 카메라가 초기화되지 않았습니다');
      return;
    }

    _recognitionTimer?.cancel();
    _deviceSessionId = 'dev_${DateTime.now().microsecondsSinceEpoch}';
    _pendingDeviceFrames.clear();
    _lastDeviceFrameMs = 0;
    _lastCommitId = null; // 카메라를 켜기 전에 확정된 글자는 처리하지 않는다
    if (!controller.value.isStreamingImages) {
      controller.startImageStream(_onCameraImage);
    }
    _recognitionTimer = Timer.periodic(
      const Duration(milliseconds: 150),
      (_) => _flushDeviceFrames(),
    );
    print('✅ 디바이스 카메라 인식 시작');
  }

  // 디바이스 카메라 스트림 중지
  void _stopDeviceCameraStream() {
    final controller = _cameraController;
    if (controller != null && controller.value.isStreamingImages) {
      controller.stopImageStream();
    }
    _pendingDeviceFrames.clear();
  }

  // 카메라 프레임 한 장. 20fps(학습 데이터와 같은 간격)로 솎아 줄여 둔다.
  void _onCameraImage(CameraImage image) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastDeviceFrameMs < 50) return;
    _lastDeviceFrameMs = now;

    final description = _cameraController?.description;
    final isFront = description?.lensDirection == CameraLensDirection.front;
    // 가로로 들어온 센서 이미지는 sensorOrientation만큼 시계 방향으로 돌려 세운다.
    // 전면 카메라는 학습 데이터(웹캠 좌우 반전)와 맞추려고 좌우를 뒤집는다.
    // 실기기에서 확인이 필요하다. 틀리면 서버 환경 변수 DEVICE_CAMERA_ROTATION·DEVICE_CAMERA_MIRROR로 강제한다.
    final rotation = image.width > image.height
        ? (description?.sensorOrientation ?? 0)
        : 0;
    final frame = DeviceFramePacker.pack(
      image,
      timestampMs: now,
      rotation: rotation,
      mirror: isFront,
    );
    if (frame == null) return;
    _pendingDeviceFrames.add(frame);
    // 서버가 느리면 오래된 프레임부터 버린다(1초 분량까지만 쌓는다)
    if (_pendingDeviceFrames.length > 20) _pendingDeviceFrames.removeAt(0);
  }

  // 쌓인 프레임을 서버로 보내고, 응답(확정 글자·분석)을 서버 스트림과 같은 방식으로 반영한다.
  Future<void> _flushDeviceFrames() async {
    if (_isFetchingRecognition ||
        _pendingDeviceFrames.isEmpty ||
        _deviceSessionId == null) {
      return;
    }
    _isFetchingRecognition = true;
    final frames = List<Map<String, dynamic>>.of(_pendingDeviceFrames);
    _pendingDeviceFrames.clear();
    final target = isLearningMode && _inLesson
        ? getCurrentLearningCharacter()
        : '';
    final body = jsonEncode({
      'session': _deviceSessionId,
      'frames': frames,
      if (_lastCommitId != null) 'since': _lastCommitId,
      if (target.isNotEmpty && target != '완료') 'target': target,
    });

    try {
      final serverUrls = <String>{
        if (_deviceServerUrl != null) _deviceServerUrl!,
        if (ServerConfig.url.isNotEmpty) ServerConfig.url, // 실기기 (config/server_config.dart)
        'http://127.0.0.1:5002', // USB 디버깅 (ADB 포트 포워딩)
        'http://192.168.45.98:5002', // WiFi 연결 (노트북 실제 IP)
        'http://10.0.2.2:5002', // 에뮬레이터용
        'http://localhost:5002', // USB 디버깅 대안
      };
      for (final baseUrl in serverUrls) {
        try {
          final response = await http
              .post(
                Uri.parse('$baseUrl/api/recognition/frames/$currentLanguage'),
                headers: {'Content-Type': 'application/json'},
                body: body,
              )
              .timeout(const Duration(seconds: 2));
          if (response.statusCode == 200) {
            _deviceServerUrl = baseUrl;
            _applyRecognitionResult(
              jsonDecode(response.body) as Map<String, dynamic>,
            );
            return;
          }
        } catch (e) {
          continue;
        }
      }
      print('❌ 모든 서버에 프레임 전송 실패');
      _deviceServerUrl = null;
    } finally {
      _isFetchingRecognition = false;
    }
  }

  // 작동하는 스트림 URL 찾기 (캐싱 최적화)
  Future<void> _findWorkingStreamUrl() async {
    // 이미 작동하는 URL이 있으면 재사용 (캐싱)
    if (workingStreamUrl.isNotEmpty) {
      print('✅ 캐시된 스트림 URL 사용: $workingStreamUrl');
      return;
    }

    print('🔄 서버 스트림 URL 검색 중...');
    if (mounted) setState(() => _streamUnreachable = false);

    List<String> serverUrls = [
      if (ServerConfig.url.isNotEmpty) ServerConfig.url, // 실기기 (config/server_config.dart)
      'http://127.0.0.1:5002', // USB 디버깅 (ADB 포트 포워딩)
      'http://192.168.45.98:5002', // WiFi 연결 (노트북 실제 IP)
      'http://10.0.2.2:5002', // 에뮬레이터용
      'http://localhost:5002', // USB 디버깅 대안
    ];

    for (String baseUrl in serverUrls) {
      try {
        final testUrl = '$baseUrl/video_feed_$currentLanguage';
        final response = await http
            .head(Uri.parse(testUrl))
            .timeout(const Duration(seconds: 2)); // 타임아웃 단축

        if (response.statusCode == 200) {
          // 찾는 동안 카메라를 껐으면 결과를 버린다.
          if (!mounted || !isCameraOn) return;
          setState(() {
            workingStreamUrl = testUrl;
          });
          print('✅ 작동하는 스트림 URL 발견: $testUrl');
          return;
        }
      } catch (e) {
        // 에러 로그 최소화
        continue;
      }
    }

    print('❌ 모든 서버 URL 연결 실패');
    if (mounted && isCameraOn) setState(() => _streamUnreachable = true);
  }

  // 인식 결과 폴링 시작.
  // 서버가 글자를 확정(commit)해 두므로 150ms마다 새로 확정된 글자만 받아 온다.
  // (SSE·WebSocket 대신 폴링: Flutter 웹의 http 패키지는 응답을 스트리밍으로 읽지 못한다.)
  void _startRecognitionPolling() {
    _recognitionTimer?.cancel();
    _lastCommitId = null; // 카메라를 켜기 전에 확정된 글자는 처리하지 않는다
    _recognitionTimer = Timer.periodic(const Duration(milliseconds: 150), (
      timer,
    ) {
      _fetchRecognitionResult();
    });
  }

  // 인식 결과 폴링 중지
  void _stopRecognitionPolling() {
    _recognitionTimer?.cancel();
    _stopDeviceCameraStream();
    setState(() {
      currentRecognition = '';
      recognitionString = '';
    });
  }

  // 백엔드에서 인식 결과 가져오기 (캐시된 URL 우선 사용)
  Future<void> _fetchRecognitionResult() async {
    if (_isFetchingRecognition) return; // 150ms 간격이라 앞 요청이 끝나기 전에 다시 불릴 수 있다
    _isFetchingRecognition = true;
    try {
      final cached = workingStreamUrl.isNotEmpty
          ? workingStreamUrl.split('/video_feed')[0]
          : null;
      final serverUrls = <String>{
        if (cached != null) cached,
        if (ServerConfig.url.isNotEmpty) ServerConfig.url, // 실기기 (config/server_config.dart)
        'http://127.0.0.1:5002', // USB 디버깅 (ADB 포트 포워딩)
        'http://192.168.45.98:5002', // WiFi 연결 (노트북 실제 IP)
        'http://10.0.2.2:5002', // 에뮬레이터용
        'http://localhost:5002', // USB 디버깅 대안
      };

      for (final baseUrl in serverUrls) {
        final data = await _getRecognitionJson(
          baseUrl,
          Duration(seconds: baseUrl == cached ? 1 : 2),
        );
        if (data != null) {
          _applyRecognitionResult(data);
          return;
        }
      }
    } catch (e) {
      // 에러 무시 (연결 실패는 정상적인 상황)
    } finally {
      _isFetchingRecognition = false;
    }
  }

  // 인식 결과 JSON. 새 API가 안 되면 예전 /get_string으로 받는다.
  Future<Map<String, dynamic>?> _getRecognitionJson(
    String baseUrl,
    Duration timeout,
  ) async {
    final target = isLearningMode && _inLesson
        ? getCurrentLearningCharacter()
        : '';
    final query = <String, String>{
      if (_lastCommitId != null) 'since': '$_lastCommitId',
      if (target.isNotEmpty && target != '완료') 'target': target,
    };
    try {
      final uri = Uri.parse(
        '$baseUrl/api/recognition/current/$currentLanguage',
      ).replace(queryParameters: query.isEmpty ? null : query);
      final response = await http.get(uri).timeout(timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      // 아래 예전 API로 다시 시도
    }
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/get_string/$currentLanguage'))
          .timeout(timeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'current_character': data['current'],
          'accumulated_string': data['string'],
        };
      }
    } catch (e) {
      // 이 주소는 실패
    }
    return null;
  }

  // 인식 결과 반영. 정답 판정은 서버가 확정한 글자(commits)로만 한다.
  // 같은 글자를 들고 있는 동안 여러 번 세지 않고, 폴링 사이에 확정된 글자도 놓치지 않는다.
  void _applyRecognitionResult(Map<String, dynamic> data) {
    if (!mounted || !isCameraOn) return;
    final analysis = data['analysis'];
    setState(() {
      currentRecognition = data['current_character'] ?? '';
      recognitionString = data['accumulated_string'] ?? '';
      if (isLearningMode && analysis is Map<String, dynamic>) {
        handAnalysis = analysis;
      }
    });

    final commits = data['commits'];
    if (commits is! List) {
      // 예전 서버: 확정 글자가 없으니 지금 보이는 글자로 판정한다
      if (isQuizStarted && currentRecognition.isNotEmpty) {
        _checkQuizAnswer();
      }
      if (isLearningMode && currentRecognition.isNotEmpty) {
        _analyzeHandShape();
        _checkLearningProgress();
      }
      return;
    }

    final lastId = (data['last_commit_id'] as num?)?.toInt() ?? 0;
    // 첫 응답이거나 서버가 다시 시작돼 id가 줄었으면 기준점만 잡는다
    if (_lastCommitId == null || lastId < _lastCommitId!) {
      _lastCommitId = lastId;
      return;
    }
    for (final commit in commits) {
      final id = (commit['id'] as num).toInt();
      if (id <= _lastCommitId!) continue;
      _lastCommitId = id;
      _onLetterCommitted(commit['char'] as String);
    }
  }

  // 서버가 글자 하나를 확정했을 때
  void _onLetterCommitted(String letter) {
    print('🔤 확정: $letter');
    if (isQuizStarted) _checkQuizAnswer(letter);
    if (isLearningMode) _checkLearningProgress(committed: letter);
  }

  // 퀴즈 정답 확인. letter는 서버가 확정한 글자(없으면 지금 보이는 글자).
  void _checkQuizAnswer([String? letter]) {
    if (selectedQuizType.isEmpty ||
        showCorrectAnswer ||
        _quizTimeoutAnswer != null) {
      return;
    }
    final recognized = letter ?? currentRecognition;

    if (isSequentialQuiz) {
      // 순차 인식 퀴즈 체크
      _checkSequentialAnswer(recognized);
    } else {
      // 기존 퀴즈 체크 + 자모 분해 처리
      final currentQuestion = _getCurrentQuestion();
      if (currentQuestion == null) return;

      String correctAnswer = currentQuestion['question']!;

      // 1. 자모 분해 모드 체크 (모든 퀴즈)
      if (_currentJamoSequence != null) {
        
        // 자모 순서대로 인식 체크
        bool isWordCompleted = _checkJamoSequence(recognized);
        
        if (isWordCompleted) {
          // 단어 완성! 정답 처리
          setState(() {
            showCorrectAnswer = true;
            isAnswerCorrect = true;
            correctAnswers++;
          });
          _stopTimer();
          AppHaptics.forStatus(AppStatus.success);

          // 2초 후 다음 문제로
          _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
            _nextQuestion();
          });
        }
        // 자모가 일치하지 않으면 아무것도 하지 않음 (계속 기다림)
        
      } else {
        // 2. 기존 방식 (자모 분해 실패 시)
        if (recognized == correctAnswer) {
          // 정답!
          setState(() {
            showCorrectAnswer = true;
            isAnswerCorrect = true;
            correctAnswers++;
          });
          _stopTimer();
          AppHaptics.forStatus(AppStatus.success);

          // 2초 후 다음 문제로
          _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
            _nextQuestion();
          });
        }
      }
    }
  }

  // 순차 인식 퀴즈 정답 체크
  void _checkSequentialAnswer(String recognized) {
    if (currentSequenceStep >= expectedSequence.length || isSequenceCompleted)
      return;

    String expectedChar = expectedSequence[currentSequenceStep];

    if (recognized == expectedChar) {
      setState(() {
        currentSequenceStep++;
      });

      if (currentSequenceStep >= expectedSequence.length) {
        // 모든 단계 완료!
        setState(() {
          isSequenceCompleted = true;
          showCorrectAnswer = true;
          isAnswerCorrect = true;
          correctAnswers++;
        });

        // 2초 후 다음 문제로
        _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
          _nextQuestion();
        });
      } else {
        // 다음 단계로 진행
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ${expectedChar} 정답! 다음: ${expectedSequence[currentSequenceStep]}',
            ),
            backgroundColor: AppColors.successFg,
            duration: const Duration(seconds: 1),
          ),
        );
      }
    }
  }

  // 순차 퀴즈 시작
  void _startSequentialQuiz(String level) {
    List<String> problems;

    if (level == '고급') {
      // 고급은 실제 단어들에서 랜덤 선택
      List<String> shuffled = List.from(advancedProblemsPool)..shuffle();
      problems = shuffled.take(8).toList();
    } else {
      int count = level == '초급' ? 10 : (level == '중급' ? 10 : 8);
      problems = generateUniqueProblems(level, count);
    }

    if (problems.isEmpty) return;

    setState(() {
      isSequentialQuiz = true;
      selectedQuizType = level;
      currentQuizWord = problems[0];
      expectedSequence = decomposeHangul(currentQuizWord);
      currentSequenceStep = 0;
      isSequenceCompleted = false;
      currentQuestionIndex = 0;
      correctAnswers = 0;
      isQuizStarted = true;
      showQuizResult = false;
      timeRemaining = 30; // 순차 퀴즈는 30초
      quizStartTime = DateTime.now().toLocal(); // 퀴즈 시작 시간 기록 (로컬 타임존으로 변환)
    });

    // 생성된 문제들을 임시 저장
    _currentQuizProblems = problems;
    _startTimer();
  }

  // 인식 결과 영역. 값만 골라 RecognitionPanel에 넘긴다.
  Widget _buildRecognitionArea() {
    final target = isLearningMode ? getCurrentLearningCharacter() : null;
    final hasTarget = target != null && target != '완료';

    final RecognitionStatus status;
    if (!isCameraOn) {
      status = RecognitionStatus.idle;
    } else if (currentRecognition.isEmpty) {
      status = RecognitionStatus.recognizing;
    } else if (!hasTarget) {
      status = RecognitionStatus.recognized;
    } else if (currentRecognition == target) {
      status = RecognitionStatus.match;
    } else {
      status = RecognitionStatus.mismatch;
    }

    // 카메라가 꺼져 있으면 지난 분석 결과는 보이지 않는다.
    final analysis = isCameraOn ? handAnalysis : null;
    final isCollecting = analysis?['collecting'] == true;
    final bufferSize = (analysis?['buffer_size'] as num?)?.toInt() ?? 0;
    // 서버 스트림은 12프레임(20fps), 예전 이미지 분석은 5프레임을 모은다
    final requiredFrames =
        (analysis?['required_frames'] as num?)?.toInt() ?? 5;

    return RecognitionPanel(
      status: status,
      recognized: currentRecognition,
      target: hasTarget ? target : null,
      collectedFrames: isCollecting ? bufferSize : null,
      requiredFrames: requiredFrames,
      accuracy: isCollecting
          ? null
          : (analysis?['accuracy'] as num?)?.toDouble(),
      feedback: _getFeedbackMessage(analysis?['feedback']),
      isAnalyzing: isCameraOn && isAnalyzing,
    );
  }

  // 피드백 메시지 반환
  String _getFeedbackMessage(Map<String, dynamic>? feedback) {
    if (feedback == null) return '';
    return feedback['message'] ?? '';
  }

  // ---- 레벨 계산 도우미 ----

  // 레벨의 첫 글자 인덱스(learningSequence 기준)
  int _levelStartIndex(int level) {
    int start = 0;
    for (int i = 1; i < level; i++) {
      start += levelStructure[i]!.length;
    }
    return start;
  }

  // 학습 순서 인덱스가 속한 레벨(1–5). 범위를 벗어나면 마지막 레벨.
  int _levelOfStep(int step) {
    int end = 0;
    for (int level = 1; level <= 5; level++) {
      end += levelStructure[level]!.length;
      if (step < end) return level;
    }
    return 5;
  }

  // 레벨 안에서 완료한 글자 수
  int _completedInLevel(int level, int completedCount) {
    final size = levelStructure[level]!.length;
    return (completedCount - _levelStartIndex(level)).clamp(0, size);
  }

  // ---- 학습 홈(레벨 맵) ----

  Widget _buildLearningHome() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        // 로그인 상태가 바뀌면 진도를 다시 불러온다. 사용자마다 한 번만 자동으로
        // 시도한다(실패했을 때 빌드마다 다시 요청해 화면이 깜빡이던 문제).
        final userId = authProvider.user?.id;
        if (!authProvider.isLoggedIn) _progressAutoLoadedFor = null;
        if (authProvider.isLoggedIn &&
            userProgress == null &&
            !isLoadingProgress &&
            userId != null &&
            _progressAutoLoadedFor != userId) {
          _progressAutoLoadedFor = userId;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadUserProgress();
          });
        }

        final completedCount = _calculateCurrentStepFromProgress();
        final allDone = completedCount >= learningSequence.length;
        final currentLevel = allDone ? 6 : _levelOfStep(completedCount);
        final textTheme = Theme.of(context).textTheme;

        final summary = _buildLearningSummaryCard(
          loggedIn: authProvider.isLoggedIn,
          completedCount: completedCount,
        );

        final levels = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('레벨', style: textTheme.titleMedium),
            ),
            const SizedBox(height: AppSpacing.x3),
            for (int level = 1; level <= 5; level++) ...[
              Builder(builder: (context) {
                final size = levelStructure[level]!.length;
                final done = _completedInLevel(level, completedCount);
                final state = level < currentLevel
                    ? LevelState.completed
                    : level == currentLevel
                        ? LevelState.inProgress
                        : LevelState.locked;
                return LevelTile(
                  level: level,
                  title: _getLevelDescription(level),
                  state: state,
                  progressLabel: '$done/$size',
                  progress: done / size,
                  onTap: switch (state) {
                    // 완료한 레벨은 복습, 진행 중 레벨은 이어서 학습
                    LevelState.completed => () =>
                        _enterLesson(reviewLevel: level),
                    LevelState.inProgress => () => _enterLesson(),
                    LevelState.locked => null,
                  },
                );
              }),
              if (level < 5) const SizedBox(height: AppSpacing.x3),
            ],
          ],
        );

        // 넓은 화면: 왼쪽 요약 카드 + 오른쪽 레벨 목록
        if (AppBreakpoints.of(context) == WindowSize.expanded) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: summary),
              const SizedBox(width: AppSpacing.x6),
              Expanded(flex: 3, child: levels),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            summary,
            const SizedBox(height: AppSpacing.x6),
            levels,
          ],
        );
      },
    );
  }

  // 학습 홈 상단 요약 카드: "레벨 2 · 18/40 완료" + 주 버튼
  Widget _buildLearningSummaryCard({
    required bool loggedIn,
    required int completedCount,
  }) {
    final textTheme = Theme.of(context).textTheme;

    if (isLoadingProgress) {
      return const AppCard(
        child: SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final total = learningSequence.length;
    final allDone = completedCount >= total;
    final level = allDone ? 5 : _levelOfStep(completedCount);
    final totalScore = userProgress?['total_score'] ?? 0;

    final String title;
    if (allDone) {
      title = '모든 레벨을 마쳤어요';
    } else if (completedCount == 0) {
      title = '학습을 시작해 볼까요?';
    } else {
      title = '레벨 $level · $completedCount/$total 완료';
    }

    final String subtitle = loggedIn
        ? '총 $totalScore점 · 건너뛴 글자 ${_skippedItems.length}개'
        : '로그인하면 진행도가 저장돼요';

    final String startLabel;
    if (allDone) {
      startLabel = '레벨 1부터 복습하기';
    } else if (completedCount == 0) {
      startLabel = '학습 시작하기';
    } else {
      startLabel = '이어서 학습하기';
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.x1),
                    Text(subtitle, style: textTheme.bodySmall),
                  ],
                ),
              ),
              // 진도 초기화는 위험 액션이라 메뉴 안에 두고 확인 다이얼로그를 거친다
              if (loggedIn)
                PopupMenuButton<String>(
                  tooltip: '학습 메뉴',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (value) {
                    if (value == 'reset') _showResetProgressDialog();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'reset',
                      child: Row(
                        children: [
                          Icon(Icons.restart_alt_rounded,
                              color: AppColors.errorFg),
                          SizedBox(width: AppSpacing.x2),
                          Text(
                            '진도 초기화',
                            style: TextStyle(color: AppColors.errorFg),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.x4),
          ProgressBarLabeled(
            label: '전체 진행도',
            value: completedCount / total,
            valueLabel: '$completedCount/$total',
          ),
          const SizedBox(height: AppSpacing.x5),
          FilledButton.icon(
            onPressed: () =>
                allDone ? _enterLesson(reviewLevel: 1) : _enterLesson(),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(startLabel),
          ),
          if (!loggedIn) ...[
            const SizedBox(height: AppSpacing.x2),
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AuthScreen()),
              ),
              child: const Text('로그인'),
            ),
          ],
        ],
      ),
    );
  }

  // ---- 레슨 진행 ----

  // 레슨 시작. reviewLevel을 주면 그 레벨 복습, 없으면 이어서 학습.
  void _enterLesson({int? reviewLevel}) {
    if (reviewLevel != null) {
      _startLevelReview(reviewLevel);
    }
    setState(() {
      if (reviewLevel == null) {
        isReviewMode = false;
        reviewLevelStep = null;
      }
      isLearningMode = true;
      _inLesson = true;
      _lastAnalyzedTarget = null;
      _lessonBanner = null;
      handAnalysis = null;
    });
    _startLearningSession();
    // 쌍자음·복합모음 분석은 인식 결과 응답(analysis)에 함께 온다.
    // 예전 서버(commits 없음)일 때만 _analyzeHandShape가 시퀀스 분석 타이머를 켠다.
  }

  // 레슨 닫기: 카메라와 분석을 멈추고 레벨 맵으로 돌아간다.
  void _exitLesson() {
    if (isCameraOn) _toggleCamera();
    _stopSequenceAnalysis();
    _lessonBannerTimer?.cancel();
    setState(() {
      _inLesson = false;
      isReviewMode = false;
      reviewLevelStep = null;
      _lessonBanner = null;
      handAnalysis = null;
    });
  }

  // 한 글자 완료: 화면 안 배너 + 진동(SnackBar 대신)
  void _showLessonBanner(String message) {
    if (!mounted) return;
    AppHaptics.forStatus(AppStatus.success);
    _lessonBannerTimer?.cancel();
    setState(() => _lessonBanner = message);
    _lessonBannerTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lessonBanner = null);
    });
  }

  Widget _buildLessonView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLessonProgressBar(),
        const SizedBox(height: AppSpacing.x4),
        AnimatedSize(
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.curve,
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: 0.96, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: _lessonBanner == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    key: ValueKey(_lessonBanner),
                    padding: const EdgeInsets.only(bottom: AppSpacing.x4),
                    child: StatusBanner(
                      status: AppStatus.success,
                      title: '정답이에요',
                      message: _lessonBanner!,
                    ),
                  ),
          ),
        ),
        _buildLearningSession(),
      ],
    );
  }

  // 레슨 상단: 닫기 + "레벨 2 · 3/8" 진행 바
  Widget _buildLessonProgressBar() {
    final step = isReviewMode && reviewLevelStep != null
        ? reviewLevelStep!
        : _calculateCurrentStepFromProgress();
    final level = _levelOfStep(step.clamp(0, learningSequence.length - 1));
    final size = levelStructure[level]!.length;
    final done = (step - _levelStartIndex(level)).clamp(0, size);

    return Row(
      children: [
        IconButton(
          onPressed: _exitLesson,
          tooltip: '레슨 닫기',
          icon: const Icon(Icons.close_rounded),
        ),
        const SizedBox(width: AppSpacing.x2),
        Expanded(
          child: ProgressBarLabeled(
            label: isReviewMode ? '레벨 $level 복습' : '레벨 $level',
            value: done / size,
            valueLabel: '$done/$size',
          ),
        ),
      ],
    );
  }

  void _startLevelReview(int level) {
    // 해당 레벨의 첫 번째 문자로 이동
    setState(() {
      isReviewMode = true;
      reviewLevelStep = _levelStartIndex(level);
      isLearningMode = true; // 학습 모드도 활성화
    });
  }

  // 모든 레벨 완료 축하
  void _showAllLevelsCompletedDialog() {
    _showLevelCompleteSheet(5, allDone: true);
  }

  // 레벨 완료 축하 시트(accent 배지, 점수, 다음 레벨 버튼)
  Future<void> _showLevelCompleteSheet(
    int level, {
    bool allDone = false,
    bool review = false,
  }) async {
    if (!mounted || _levelSheetOpen) return;
    _levelSheetOpen = true;
    AppHaptics.forStatus(AppStatus.success);

    final nextLevel = (allDone || review || level >= 5) ? null : level + 1;
    final totalScore = userProgress?['total_score'] ?? 0;

    final String title;
    final String message;
    if (allDone) {
      title = '모든 레벨을 마쳤어요';
      message =
          '자음과 모음 ${learningSequence.length}개를 모두 익혔어요. 이제 퀴즈로 실력을 확인해 보세요.';
    } else if (review) {
      title = '레벨 $level 복습 완료';
      message = '${_getLevelDescription(level)}을 다시 한 번 익혔어요.';
    } else {
      title = '레벨 $level 완료';
      message = '${_getLevelDescription(level)}을 모두 익혔어요.';
    }

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x6,
              0,
              AppSpacing.x6,
              AppSpacing.x6,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: const BoxDecoration(
                          color: AppColors.accent500,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          allDone
                              ? Icons.emoji_events_rounded
                              : Icons.military_tech_rounded,
                          size: 44,
                          color: AppColors.ink900,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x4),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.x4),
                    Center(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: AppColors.accent100,
                          borderRadius: AppRadius.pillAll,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.x4,
                            vertical: AppSpacing.x2,
                          ),
                          child: Text(
                            '총 점수 $totalScore점',
                            style: textTheme.labelLarge
                                ?.copyWith(color: AppColors.accent700),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    if (nextLevel != null) ...[
                      FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, 'next'),
                        child: Text('레벨 $nextLevel 시작하기'),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                    ],
                    if (allDone) ...[
                      FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, 'quiz'),
                        child: const Text('퀴즈 풀러 가기'),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                    ],
                    if (nextLevel != null || allDone)
                      TextButton(
                        onPressed: () => Navigator.pop(sheetContext, 'map'),
                        child: const Text('레벨 맵으로'),
                      )
                    else
                      FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, 'map'),
                        child: const Text('레벨 맵으로'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    _levelSheetOpen = false;
    if (!mounted) return;
    switch (action) {
      case 'quiz':
        if (_inLesson) _exitLesson();
        _selectQuizTab();
      case 'map':
        if (_inLesson) _exitLesson();
      default:
        // 'next' 또는 시트를 그냥 닫음: 레슨을 이어 간다(다음 글자가 다음 레벨의 첫 글자)
        break;
    }
  }

  String _getLevelDescription(int level) {
    switch (level) {
      case 1:
        return '기초 자음 + 된소리 (ㄱ~ㅆ)';
      case 2:
        return '고급 자음 (ㅇ~ㅎ)';
      case 3:
        return '기본 모음 (ㅏ~ㅣ)';
      case 4:
        return '이중 모음 (ㅐ,ㅒ,ㅔ,ㅖ)';
      case 5:
        return '복합 모음 (ㅘ,ㅙ,ㅚ,ㅝ,ㅞ,ㅟ,ㅢ)';
      default:
        return '학습 중';
    }
  }

  Widget _buildRecognitionHistory() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '인식 기록',
                style: TextStyle(
                  fontSize: AppTextSize.body,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink900,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '0개',
                  style: TextStyle(fontSize: AppTextSize.caption, color: AppColors.ink500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: const Center(
              child: Text(
                '아직 인식된 수어가 없습니다',
                style: TextStyle(color: AppColors.ink500, fontSize: AppTextSize.caption),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- 퀴즈 결과 ----

  // 정확도에 따른 등급(S–D)
  static String _quizGrade(double accuracy) {
    if (accuracy >= 90) return 'S';
    if (accuracy >= 80) return 'A';
    if (accuracy >= 70) return 'B';
    if (accuracy >= 60) return 'C';
    return 'D';
  }

  // "낱말퀴즈" → "낱말퀴즈", "초급" → "초급 퀴즈"
  String get _quizTitle => selectedQuizType.endsWith('퀴즈')
      ? selectedQuizType
      : '$selectedQuizType 퀴즈';

  Widget _buildQuizResultScreen() {
    final textTheme = Theme.of(context).textTheme;
    final double accuracy =
        totalQuestions > 0 ? (correctAnswers / totalQuestions * 100) : 0;
    final grade = _quizGrade(accuracy);
    final minutes = totalTimeSpent ~/ 60;
    final seconds = totalTimeSpent % 60;
    final timeText = minutes > 0 ? '$minutes분 $seconds초' : '$seconds초';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.x8),
          child: Column(
            children: [
              // 등급 배지(accent)
              Semantics(
                label: '등급 $grade',
                excludeSemantics: true,
                child: Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.accent500,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    grade,
                    style: textTheme.displaySmall
                        ?.copyWith(color: AppColors.ink900),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x5),
              Semantics(
                header: true,
                child: Text('퀴즈 완료', style: textTheme.headlineSmall),
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                '$_quizTitle를 마쳤어요',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x4),

        // 통계 3칸
        Row(
          children: [
            Expanded(
              child: _buildStatCard('$correctAnswers/$totalQuestions', '정답'),
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(child: _buildStatCard('${accuracy.toInt()}%', '정확도')),
            const SizedBox(width: AppSpacing.x3),
            Expanded(child: _buildStatCard(timeText, '소요 시간')),
          ],
        ),
        const SizedBox(height: AppSpacing.x4),

        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('상세 결과', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.x4),
              _buildResultItem('총 문제 수', '$totalQuestions개'),
              _buildResultItem('정답 수', '$correctAnswers개'),
              _buildResultItem(
                '오답·건너뜀',
                '${totalQuestions - correctAnswers}개',
              ),
              _buildResultItem('정확도', '${accuracy.toInt()}%'),
              _buildResultItem('소요 시간', timeText, last: true),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x6),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  // 같은 모드로 퀴즈 다시 시작
                  final currentMode = selectedQuizType;
                  setState(() {
                    showQuizResult = false;
                    currentQuestionIndex = 0;
                    correctAnswers = 0;
                    totalTimeSpent = 0;
                    isQuizStarted = false;
                    _shuffledQuizData.clear();
                  });

                  // 백엔드에서 새로운 퀴즈 문제 생성
                  await _startQuizWithBackend(currentMode);
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('다시 하기'),
              ),
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  // 퀴즈 고르기 화면으로 돌아가기
                  setState(() {
                    showQuizResult = false;
                    selectedQuizType = '';
                    currentQuestionIndex = 0;
                    correctAnswers = 0;
                    totalTimeSpent = 0;
                    isQuizStarted = false;
                    _shuffledQuizData.clear();
                  });
                },
                icon: const Icon(Icons.apps_rounded),
                label: const Text('다른 퀴즈'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatCard(String value, String label) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      label: label,
      value: value,
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x4,
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: textTheme.titleMedium),
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(label, style: textTheme.labelSmall),
          ],
        ),
      ),
    );
  }

  Widget _buildResultItem(String label, String value, {bool last = false}) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.x3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textTheme.bodySmall)),
          Text(value, style: textTheme.labelLarge),
        ],
      ),
    );
  }

  // ---- 퀴즈 진행 ----

  Widget _buildQuizScreen() {
    final textTheme = Theme.of(context).textTheme;
    final status = context.status;
    final correct = showCorrectAnswer && isAnswerCorrect;
    final total = totalQuestions == 0 ? 1 : totalQuestions;
    final timeTotal = isSequentialQuiz ? 30 : 25;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 진행도 + 남은 시간
        AppCard(
          child: Row(
            children: [
              Expanded(
                child: ProgressBarLabeled(
                  label: _quizTitle,
                  value: (currentQuestionIndex + 1) / total,
                  valueLabel: '${currentQuestionIndex + 1}/$totalQuestions',
                ),
              ),
              const SizedBox(width: AppSpacing.x5),
              TimerRing(remaining: timeRemaining, total: timeTotal),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x3),

        // 시간 초과 배너(1.5초)
        if (_quizTimeoutAnswer != null) ...[
          StatusBanner(
            status: AppStatus.warning,
            icon: Icons.timer_off_outlined,
            title: '시간 초과',
            message: '정답은 $_quizTimeoutAnswer',
          ),
          const SizedBox(height: AppSpacing.x3),
        ],

        // 문제 카드
        AppCard(
          color: correct ? status.successContainer : null,
          borderColor: correct ? status.success : null,
          borderWidth: correct ? 2 : 1,
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.normal),
            child: correct
                ? _buildQuizCorrect(textTheme, status)
                : _buildQuizQuestion(textTheme),
          ),
        ),
      ],
    );
  }

  Widget _buildQuizCorrect(TextTheme textTheme, AppStatusColors status) {
    return Semantics(
      key: const ValueKey('correct'),
      container: true,
      liveRegion: true,
      child: Column(
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 56,
            color: status.success,
            semanticLabel: '정답',
          ),
          const SizedBox(height: AppSpacing.x3),
          Text(
            '정답이에요',
            style: textTheme.titleLarge?.copyWith(
              color: status.onSuccessContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            '다음 문제로 넘어가요',
            style: textTheme.bodyMedium?.copyWith(
              color: status.onSuccessContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuizQuestion(TextTheme textTheme) {
    final currentQuestion = _getCurrentQuestion();
    if (currentQuestion == null) {
      return Text(
        '문제를 불러오고 있어요',
        key: const ValueKey('loading'),
        textAlign: TextAlign.center,
        style: textTheme.bodyMedium,
      );
    }

    final hasJamo =
        _currentJamoSequence != null && _currentJamoSequence!.isNotEmpty;

    return Column(
      key: ValueKey('q$currentQuestionIndex'),
      children: [
        Text(currentQuestion['type']!, style: textTheme.labelSmall),
        const SizedBox(height: AppSpacing.x1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(currentQuestion['question']!, style: textTheme.displayMedium),
        ),
        if (hasJamo) ...[
          const SizedBox(height: AppSpacing.x3),
          _buildJamoProgressRow(),
        ],
        const SizedBox(height: AppSpacing.x4),
        Text(
          _getQuizDescription(currentQuestion),
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        ),
        // 오답은 에러로 띄우지 않는다. 계속 인식 중이라는 은은한 표시만 한다.
        if (isCameraOn) ...[
          const SizedBox(height: AppSpacing.x3),
          Semantics(
            liveRegion: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.hourglass_empty_rounded,
                  size: 16,
                  color: AppColors.ink500,
                ),
                const SizedBox(width: AppSpacing.x1),
                Flexible(
                  child: Text(
                    currentRecognition.isEmpty
                        ? '아직 인식되지 않았어요'
                        : '아직 인식되지 않았어요 · 지금 인식: $currentRecognition',
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // 카메라 아래 퀴즈 버튼: 그만하기(보조, 확인 다이얼로그) / 건너뛰기(primary 외곽선)
  Widget _buildQuizActionBar() {
    return Row(
      children: [
        Expanded(
          child: TextButton.icon(
            onPressed: _confirmStopQuiz,
            style: TextButton.styleFrom(foregroundColor: AppColors.ink700),
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('그만하기'),
          ),
        ),
        const SizedBox(width: AppSpacing.x3),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _skipCurrentProblem,
            icon: const Icon(Icons.skip_next_rounded),
            label: const Text('건너뛰기'),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmStopQuiz() async {
    final stop = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('퀴즈를 그만할까요?'),
        content: const Text('지금까지 푼 결과는 저장되지 않아요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('계속 풀기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFg),
            child: const Text('그만하기'),
          ),
        ],
      ),
    );
    if (stop != true || !mounted) return;

    _correctAnswerTimer?.cancel();
    setState(() {
      isQuizStarted = false;
      showQuizResult = false;
      selectedQuizType = '';
      currentQuestionIndex = 0;
      correctAnswers = 0;
      showCorrectAnswer = false;
      isAnswerCorrect = false;
      _stopTimer();
    });
    AppFeedback.info(context, '퀴즈를 그만했어요');
  }

  // ---- 퀴즈 고르기 ----

  Widget _buildQuizModeContent() {
    return Column(children: [_buildQuizTypeButtons()]);
  }

  Widget _buildQuizTypeButtons() {
    final textTheme = Theme.of(context).textTheme;
    final cards = [
      _buildQuizTypeCard('낱말퀴즈', '40개 문제', '한국어 자음과 모음 랜덤 퀴즈', 'ㄱ'),
      _buildQuizTypeCard('초급', '10개 문제', '받침 없는 글자 (자음 + 모음)', '1'),
      _buildQuizTypeCard('중급', '5개 문제', '받침 있는 글자 (자음 + 모음 + 받침)', '2'),
      _buildQuizTypeCard('고급', '5개 문제', '복합 모음이 포함된 글자', '3'),
    ];
    // 넓은 화면은 2열. 한 줄의 두 카드는 높이를 맞춘다.
    final columns =
        AppBreakpoints.of(context) == WindowSize.expanded ? 2 : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('퀴즈 고르기', style: textTheme.headlineSmall),
        ),
        const SizedBox(height: AppSpacing.x1),
        Text('난이도를 골라 수어 퀴즈에 도전해 보세요', style: textTheme.bodySmall),
        const SizedBox(height: AppSpacing.x5),
        for (var i = 0; i < cards.length; i += columns) ...[
          if (i > 0) const SizedBox(height: AppSpacing.x3),
          if (columns == 1)
            cards[i]
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[i]),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: i + 1 < cards.length
                        ? cards[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildQuizTypeCard(
    String type,
    String problemCount,
    String description,
    String badge,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$type, $problemCount, $description',
      excludeSemantics: true,
      child: AppCard(
        // 백엔드에서 퀴즈 문제 생성
        onTap: () => _startQuizWithBackend(type),
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Row(
          children: [
            Container(
              width: AppSizes.minTouch,
              height: AppSizes.minTouch,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.primary50,
                borderRadius: AppRadius.buttonAll,
              ),
              child: Text(
                badge,
                style: textTheme.titleMedium
                    ?.copyWith(color: AppColors.primary700),
              ),
            ),
            const SizedBox(width: AppSpacing.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.x2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(type, style: textTheme.titleMedium),
                      Text(
                        problemCount,
                        style: textTheme.labelSmall
                            ?.copyWith(color: AppColors.primary700),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x1),
                  Text(description, style: textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.ink500),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomDescription() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Text.rich는 RichText와 달리 테마 글꼴(Pretendard)을 상속한다.
          const Text.rich(
            textAlign: TextAlign.center,
            TextSpan(
              style: TextStyle(
                fontSize: AppTextSize.bodySm,
                color: AppColors.ink500,
                height: 1.5,
              ),
              children: [
                TextSpan(
                  text: 'SignTalk',
                  style: TextStyle(
                    color: AppColors.primary600, // 파란색
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextSpan(
                  text:
                      '은 한국 수어 학습을 위한 교육 플랫폼입니다. AI를 이용한 기반 인식 시스템으로 실전 같은 학습 경험을 제공합니다.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '자유로운 학습으로 가족을 다지고, 퀴즈로 실력을 검증하며, 자유로운 연습으로 완성해보세요!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppTextSize.bodySm,
              color: AppColors.ink500,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  void _showResetProgressDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('진도 초기화'),
          content: const Text(
            '학습 진도를 초기화하시겠습니까?\n'
            '모든 진도가 삭제되고 처음부터 다시 시작됩니다.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _resetProgress();
              },
              child: const Text('초기화', style: TextStyle(color: AppColors.errorFg)),
            ),
          ],
        );
      },
    );
  }

  void _resetProgress() {
    setState(() {
      userProgress = {'level': 1, 'score': 0, 'completed_lessons': []};
      currentLearningStep = 0;
      isLearningComplete = false;
    });

    AppFeedback.success(context, '진도를 초기화했어요');
  }

  // 스킵된 항목 관리를 위한 정적 메서드
  static Set<String> _skippedItems = {};

  // 백엔드 API 연동 스킵 기능 (학습 모드용)
  void _handleSkipLearning() async {
    if (isLearningMode) {
      // 학습 모드 스킵
      String currentTarget = getCurrentLearningCharacter();
      if (currentTarget != '완료') {
        try {
          // 백엔드 스킵 API 호출
          final result = await QuizService.skipQuiz(
            'ksl',
            '학습모드',
            currentTarget,
            sessionId: _currentSessionId ?? 'learning_session',
            level: _getCurrentLevel(),
            correctAnswer: currentTarget,
            responseTime:
                (DateTime.now().millisecondsSinceEpoch - _questionStartTime)
                    .toInt(),
          );

          if (result['success'] == true) {
            print('✅ 백엔드 스킵 API 성공: ${result['message']}');
          } else {
            print('❌ 백엔드 스킵 API 실패: ${result['error']}');
          }
        } catch (e) {
          print('❌ 백엔드 스킵 API 오류: $e');
        }

        // 로컬 상태 업데이트
        setState(() {
          _skippedItems.add(currentTarget);
        });

        // 스킵 후 로컬 진도 업데이트 (다음 단계로 이동)
        _updateLocalProgressForSkip(currentTarget);

        if (mounted) {
          AppFeedback.info(context, '건너뛰었어요 · 다음 글자로 넘어가요');
        }
      }
    }
  }

  // 기존 스킵 기능 (퀴즈 모드용)
  void _skipCurrentProblem() {
    if (isLearningMode) {
      // 학습 모드는 _handleSkipLearning() 사용
      _handleSkipLearning();
    } else if (isQuizStarted) {
      // 퀴즈 모드 스킵 (백엔드 API 연동)
      _handleSkipQuiz();
    }
  }

  // 퀴즈 모드 스킵 처리 (백엔드 API 연동)
  void _handleSkipQuiz() async {
    // 시간 초과 배너나 정답 표시 중에는 이미 다음 문제로 넘어가는 중이다
    if (_quizTimeoutAnswer != null || showCorrectAnswer) return;
    final currentQuestion = _getCurrentQuestion();
    if (currentQuestion != null) {
      final skippedAnswer = currentQuestion['question'] ?? '';

      try {
        // 백엔드 스킵 API 호출
        final result = await QuizService.skipQuiz(
          'ksl',
          _currentQuizMode ?? '낱말퀴즈',
          skippedAnswer,
          sessionId: _currentSessionId ?? 'quiz_session',
          level: _getCurrentLevel(),
          correctAnswer: skippedAnswer,
          responseTime:
              (DateTime.now().millisecondsSinceEpoch - _questionStartTime)
                  .toInt(),
        );

        if (result['success'] == true) {
          print('✅ 퀴즈 스킵 API 성공: ${result['message']}');
        } else {
          print('❌ 퀴즈 스킵 API 실패: ${result['error']}');
        }
      } catch (e) {
        print('❌ 퀴즈 스킵 API 오류: $e');
      }

      // 로컬 상태 업데이스트
      setState(() {
        _skippedItems.add(skippedAnswer);
      });

      if (!mounted) return;
      AppFeedback.info(context, '"$skippedAnswer" 문제를 건너뛰었어요');

      // 서버 응답을 기다리는 사이 시간 초과·정답으로 이미 넘어가고 있으면 두 번 넘기지 않는다
      if (_quizTimeoutAnswer != null || showCorrectAnswer || !isQuizStarted) {
        return;
      }
      _nextQuestion();
    }
  }

  // 백엔드 연결 실패 시 폴백 문제 생성
  List<Map<String, String>> _generateFallbackQuestions(String type) {
    switch (type) {
      case '초급':
        return [
          {'type': type, 'question': '가', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '나', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '다', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '라', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '마', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '바', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '사', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '아', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '자', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '차', 'description': '위 글자를 수어로 표현해주세요'},
        ];
      case '중급':
        return [
          {'type': type, 'question': '각', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '밥', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '집', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '물', 'description': '위 글자를 수어로 표현해주세요'},
          {'type': type, 'question': '책', 'description': '위 글자를 수어로 표현해주세요'},
        ];
      case '고급':
        return [
          {'type': type, 'question': '학교', 'description': '위 단어를 수어로 표현해주세요'},
          {'type': type, 'question': '가족', 'description': '위 단어를 수어로 표현해주세요'},
          {'type': type, 'question': '친구', 'description': '위 단어를 수어로 표현해주세요'},
          {'type': type, 'question': '선생님', 'description': '위 단어를 수어로 표현해주세요'},
          {'type': type, 'question': '공부', 'description': '위 단어를 수어로 표현해주세요'},
        ];
      default:
        return [
          {'type': type, 'question': 'ㄱ', 'description': '위 문자를 수어로 표현해주세요'},
          {'type': type, 'question': 'ㄴ', 'description': '위 문자를 수어로 표현해주세요'},
          {'type': type, 'question': 'ㄷ', 'description': '위 문자를 수어로 표현해주세요'},
          {'type': type, 'question': 'ㅏ', 'description': '위 문자를 수어로 표현해주세요'},
          {'type': type, 'question': 'ㅓ', 'description': '위 문자를 수어로 표현해주세요'},
        ];
    }
  }

  // 백엔드 API로 퀴즈 시작
  Future<void> _startQuizWithBackend(String type) async {
    try {
      print('🎯 백엔드 퀴즈 시작: $type');
      print('🔍 현재 _shuffledQuizData 상태: ${_shuffledQuizData.length}개');

      // 1. 퀴즈 세션 시작
      print('📡 1단계: 퀴즈 세션 시작 요청...');
      final sessionResult = await QuizService.startQuizSession(
        language: 'ksl',
        quizType: type,
      );
      print('📡 세션 결과: $sessionResult');

      if (sessionResult['success'] != true) {
        throw Exception('퀴즈 세션 시작 실패: ${sessionResult['error']}');
      }

      // 2. 백엔드에서 퀴즈 문제 생성
      print('📡 2단계: 퀴즈 문제 생성 요청...');
      final quizResult = await QuizService.generateQuizByMode(
        language: 'ksl',
        mode: type,
      );
      print('📡 퀴즈 생성 결과: $quizResult');

      if (quizResult['success'] != true) {
        throw Exception('퀴즈 문제 생성 실패: ${quizResult['error']}');
      }

      // 3. 백엔드 데이터로 퀴즈 시작
      final problems = quizResult['problems'] as List<dynamic>? ?? [];
      final convertedProblems = QuizService.convertProblemsToAppFormat(
        problems,
        type,
      );

      print('🔍 백엔드 응답 데이터:');
      print('  - 원본 problems: ${problems.length}개');
      print('  - 변환된 problems: ${convertedProblems.length}개');
      if (convertedProblems.isNotEmpty) {
        print('  - 첫 번째 문제: ${convertedProblems[0]}');
      }

      setState(() {
        selectedQuizType = type;
        isQuizStarted = true;
        currentQuestionIndex = 0;
        correctAnswers = 0;
        timeRemaining = 25;
        totalTimeSpent = 0;
        quizStartTime = DateTime.now();

        // 백엔드 API 연동 설정
        _currentQuizMode = type;
        _currentSessionId = sessionResult['session_id'];
        _questionStartTime = DateTime.now().millisecondsSinceEpoch;

        // 백엔드에서 받은 문제 데이터 사용
        _shuffledQuizData = convertedProblems;
      });

      _startTimer();

      print('✅ 백엔드 퀴즈 시작 성공: ${problems.length}개 문제');

      // 첫 번째 문제의 자모 분해 백그라운드 처리
      if (_shuffledQuizData.isNotEmpty) {
        _prepareJamoSequence();
      }
      print('✅ 백엔드에서 ${problems.length}개 문제를 불러옴');
    } catch (e) {
      print('❌ 백엔드 퀴즈 시작 실패: $e');

      // 백엔드 실패 시 로컬 데이터로 폴백
      setState(() {
        selectedQuizType = type;
        isQuizStarted = true;
        currentQuestionIndex = 0;
        correctAnswers = 0;
        timeRemaining = 25;
        totalTimeSpent = 0;
        quizStartTime = DateTime.now();

        // 로컬 폴백 설정
        _currentQuizMode = type;
        _currentSessionId =
            'local_quiz_${DateTime.now().millisecondsSinceEpoch}';
        _questionStartTime = DateTime.now().millisecondsSinceEpoch;

        // 로컬 데이터 사용 (모든 모드 지원)
        if (quizData.containsKey(type)) {
          _shuffledQuizData = List.from(quizData[type] ?? []);
          _shuffledQuizData.shuffle();
        } else {
          // 백엔드 전용 모드인 경우 기본 문제 생성
          _shuffledQuizData = _generateFallbackQuestions(type);
        }
      });

      _startTimer();

      if (mounted) {
        AppFeedback.info(context, '서버에 연결하지 못해 기본 문제로 시작해요');
      }
    }
  }

  // ==== 자모 분해 백그라운드 처리 함수들 ====

  /// 현재 문제의 자모 순서 준비
  Future<void> _prepareJamoSequence() async {
    final currentQuestion = _getCurrentQuestion();
    if (currentQuestion == null) return;

    final word = currentQuestion['question'] ?? '';
    print('🔤 자모 분해 준비: "$word"');

    try {
      final jamoSequence = await JamoService.decomposeWord(word);
      setState(() {
        _currentJamoSequence = jamoSequence;
        _currentJamoIndex = 0;
      });

      if (jamoSequence != null) {
        print('✅ 자모 순서 준비 완료: $word → $jamoSequence');
        print('   현재 기대 자모: ${jamoSequence[0]}');
      }
    } catch (e) {
      print('❌ 자모 분해 실패: $e');
      setState(() {
        _currentJamoSequence = null;
        _currentJamoIndex = 0;
      });
    }
  }

  /// 수어 인식 결과와 자모 순서 비교
  bool _checkJamoSequence(String recognizedJamo) {
    if (_currentJamoSequence == null || _currentJamoSequence!.isEmpty) {
      return false; // 자모 분해가 안된 경우 기존 방식으로
    }

    if (_currentJamoIndex >= _currentJamoSequence!.length) {
      return true; // 이미 모든 자모 완성
    }

    final expectedJamo = _currentJamoSequence![_currentJamoIndex];
    print('🔍 자모 비교: 인식="$recognizedJamo" vs 기대="$expectedJamo"');

    if (recognizedJamo == expectedJamo) {
      setState(() {
        _currentJamoIndex++;
      });

      print('✅ 자모 일치! 진행률: $_currentJamoIndex/${_currentJamoSequence!.length}');

      // 모든 자모 완성 확인
      if (_currentJamoIndex >= _currentJamoSequence!.length) {
        print('🎉 단어 완성! 다음 문제로 이동');
        return true; // 단어 완성
      } else {
        // 다음 자모 안내
        final nextJamo = _currentJamoSequence![_currentJamoIndex];
        print('➡️ 다음 자모: $nextJamo');

        // 화면 안 JamoChip(✓)과 안내 문구가 바뀌므로 SnackBar 대신 진동만 준다
        AppHaptics.forStatus(AppStatus.success);
        return false; // 아직 진행 중
      }
    } else {
      print('❌ 자모 불일치');
      return false;
    }
  }

  /// 다음 문제로 이동 시 자모 순서 리셋
  void _resetJamoSequence() {
    setState(() {
      _currentJamoSequence = null;
      _currentJamoIndex = 0;
    });
  }

  /// 자모 진행 상황 표시 (여러 줄 지원). 완료 ✓ / 현재(외곽선) / 대기를 JamoChip으로 구분한다.
  Widget _buildJamoProgressRow() {
    if (_currentJamoSequence == null || _currentJamoSequence!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.x2,
      runSpacing: AppSpacing.x2,
      children: List.generate(_currentJamoSequence!.length, (index) {
        final state = index < _currentJamoIndex
            ? JamoState.done
            : index == _currentJamoIndex
                ? JamoState.current
                : JamoState.pending;
        return JamoChip(jamo: _currentJamoSequence![index], state: state);
      }),
    );
  }

  /// 퀴즈 설명 텍스트 가져오기
  String _getQuizDescription(Map<String, String> currentQuestion) {
    // 자모 분해 모드인 경우 현재 기대하는 자모 표시
    if (_currentJamoSequence != null && 
        _currentJamoIndex < _currentJamoSequence!.length) {
      final currentJamo = _currentJamoSequence![_currentJamoIndex];
      return '$currentJamo 수어를 표현해주세요';
    }
    
    // 기존 방식
    return currentQuestion['description']!;
  }
}
