import 'package:flutter/material.dart';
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
import 'theme/app_theme.dart';
import 'widgets/widgets.dart';

void main() {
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
  Timer? _sequenceAnalysisTimer; // 시퀀스 분석용 타이머
  String? _lastAnalyzedTarget; // 마지막 분석 목표

  // 진도 관련 상태
  Map<String, dynamic>? userProgress;
  bool isLoadingProgress = false;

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
      setState(() {
        isLoadingProgress = false;
      });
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

  // 퀴즈 모드용 손모양 분석 및 정답 체크
  Future<void> _analyzeHandShapeForQuiz() async {
    if (!isQuizStarted || currentRecognition.isEmpty) return;

    try {
      // 현재 문제 가져오기
      final currentQuestion = _getCurrentQuestion();
      if (currentQuestion == null) return;

      final targetSign = currentQuestion['question'] ?? '';
      if (targetSign.isEmpty) return;

      // 복합모음/쌍자음 리스트
      const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];

      // 시퀀스 사인인 경우 백엔드 분석 필요
      if (sequenceSigns.contains(targetSign)) {
        final result = await RecognitionService.analyzeHandShape(
          targetSign: targetSign,
          language: 'ksl',
          imageData: null,
        );

        if (result['success']) {
          final analysis = result['analysis'];
          final isCorrect = analysis['is_correct'] == true;
          final accuracy = analysis['accuracy'] ?? 0.0;

          // 정답 조건: 정확도 80% 이상
          if (isCorrect && accuracy >= 80.0) {
            _handleCorrectAnswer();
          }
        }
      } else {
        // 일반 자모: 정적 모델 인식 결과로 판단
        if (currentRecognition == targetSign) {
          _handleCorrectAnswer();
        }
      }
    } catch (e) {
      print('퀴즈 손모양 분석 실패: $e');
    }
  }

  // 정답 처리
  void _handleCorrectAnswer() {
    if (showCorrectAnswer) return; // 이미 정답 처리됨

    setState(() {
      showCorrectAnswer = true;
      isAnswerCorrect = true;
      correctAnswers++;
    });

    // 2초 후 다음 문제로
    _correctAnswerTimer?.cancel();
    _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
      _nextQuestion();
    });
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

  // 학습 진도 체크 및 업데이트
  void _checkLearningProgress() {
    if (!isLearningMode || !_inLesson || _levelSheetOpen) return;

    // 쿨다운 체크 (3초 이내 중복 처리 방지)
    if (lastProgressUpdate != null &&
        DateTime.now().difference(lastProgressUpdate!).inSeconds < 3) {
      return;
    }

    String currentTarget = getCurrentLearningCharacter();
    
    // 복합모음/쌍자음 리스트
    const sequenceSigns = ['ㄲ', 'ㄸ', 'ㅃ', 'ㅆ', 'ㅉ', 'ㅘ', 'ㅙ', 'ㅝ', 'ㅞ'];
    
    // 복합모음/쌍자음인 경우 손모양 분석 결과로 판단
    bool isCorrect = false;
    
    if (sequenceSigns.contains(currentTarget)) {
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
        _nextQuestion();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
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
    final expanded = AppBreakpoints.of(context) == WindowSize.expanded;

    // Main content area
    final content = Padding(
              padding: const EdgeInsets.all(16.0),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    // Content based on mode
                    if (showQuizResult) ...[
                      // Quiz result screen
                      _buildQuizResultScreen(),
                    ] else if (isQuizStarted) ...[
                      // Quiz screen (문제 먼저)
                      _buildQuizScreen(),

                      const SizedBox(height: 16),

                      // Camera area (카메라 아래에)
                      _buildCameraArea(),

                      const SizedBox(height: 16),

                      // 퀴즈 모드 버튼들 (카메라 밑에)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // 퀴즈 중단 버튼
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  isQuizStarted = false;
                                  showQuizResult = false;
                                  selectedQuizType = "";
                                  currentQuestionIndex = 0;
                                  correctAnswers = 0;
                                  _timer?.cancel();
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text("퀴즈를 중단했습니다"),
                                    backgroundColor: AppColors.errorFg,
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.errorFg,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: AppShadows.card,
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.stop,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      "퀴즈 중단",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: AppTextSize.bodySm,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // 스킵 버튼
                          Expanded(
                            child: GestureDetector(
                              onTap: _skipCurrentProblem,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                margin: const EdgeInsets.only(left: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.warningFg,
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: AppShadows.card,
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.skip_next,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      "스킵",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: AppTextSize.bodySm,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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
              child: const Padding(
                padding: EdgeInsets.all(AppSpacing.x1),
                child: BrandLogo(markSize: 36),
              ),
            ),
          ),

          const Spacer(),

          // Login button
          _buildLoginButton(),
        ],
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
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('로그아웃되었습니다'),
                    backgroundColor: AppColors.warningFg,
                  ),
                );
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.gradientStart, AppColors.gradientEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person, size: 18, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    authProvider.user?.nickname ??
                        authProvider.user?.username ??
                        'Unknown',
                    style: const TextStyle(
                      fontSize: AppTextSize.bodySm,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 18,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          );
        } else {
          // 로그인되지 않은 상태
          return ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AuthScreen()),
              );
            },
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
              shadowColor: Colors.transparent,
              backgroundColor: Colors.transparent,
            ),
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.gradientStart, AppColors.gradientEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(25),
              ),
              child: Container(
                constraints: const BoxConstraints(minWidth: 100, minHeight: 40),
                alignment: Alignment.center,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.login, size: 18, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      '로그인',
                      style: TextStyle(
                        fontSize: AppTextSize.bodySm,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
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

    // 카메라는 높이 제한(화면 55%) 때문에 열보다 좁아질 수 있다.
    // 액션바가 카메라 오른쪽 끝에 맞도록 둘을 카메라 폭으로 묶는다.
    final camera = LayoutBuilder(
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
                if (hasTarget) ...[
                  const SizedBox(height: AppSpacing.x3),
                  _buildLearningActionBar(),
                ],
              ],
            ),
          ),
        );
      },
    );

    if (AppBreakpoints.of(context) == WindowSize.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: camera),
          const SizedBox(width: AppSpacing.x6),
          Expanded(
            flex: 2,
            child: Column(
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

  // 디바이스 카메라 인식 시작
  void _startDeviceCameraRecognition() {
    if (!_isCameraInitialized || _cameraController == null) {
      print('❌ 디바이스 카메라가 초기화되지 않았습니다');
      return;
    }

    // 디바이스 카메라 사용 시 이미지 캡처 및 전송 시작
    _startImageCaptureAndUpload();
    print('✅ 디바이스 카메라 인식 시작');
  }

  // 이미지 캡처 및 업로드 시작
  void _startImageCaptureAndUpload() {
    _recognitionTimer?.cancel();
    _recognitionTimer = Timer.periodic(const Duration(seconds: 2), (
      timer,
    ) async {
      await _captureAndUploadImage();
    });
  }

  // 카메라 이미지 캡처 및 서버 업로드
  Future<void> _captureAndUploadImage() async {
    if (!_isCameraInitialized || _cameraController == null) {
      return;
    }

    try {
      // 이미지 캡처
      final XFile imageFile = await _cameraController!.takePicture();

      // 서버로 이미지 업로드
      await _uploadImageToServer(imageFile);
    } catch (e) {
      print('❌ 이미지 캡처 실패: $e');
    }
  }

  // 서버로 이미지 업로드
  Future<void> _uploadImageToServer(XFile imageFile) async {
    try {
      List<String> serverUrls = [
        'http://127.0.0.1:5002', // USB 디버깅 (ADB 포트 포워딩)
        'http://192.168.45.98:5002', // WiFi 연결 (노트북 실제 IP)
        'http://10.0.2.2:5002', // 에뮬레이터용
        'http://localhost:5002', // USB 디버깅 대안
      ];

      for (String baseUrl in serverUrls) {
        try {
          var request = http.MultipartRequest(
            'POST',
            Uri.parse('$baseUrl/upload_image/$currentLanguage'),
          );

          // 이미지 파일 추가
          request.files.add(
            await http.MultipartFile.fromPath('image', imageFile.path),
          );

          var response = await request.send().timeout(
            const Duration(seconds: 5),
          );

          if (response.statusCode == 200) {
            String responseBody = await response.stream.bytesToString();
            final data = jsonDecode(responseBody);

            if (data['success']) {
              setState(() {
                currentRecognition = data['recognized_character'] ?? '';
              });

              // 퀴즈 모드일 때 정답 확인
              if (isQuizStarted && currentRecognition.isNotEmpty) {
                _checkQuizAnswer();
              }

              // 학습 모드일 때 손모양 분석 및 진도 체크
              if (isLearningMode && currentRecognition.isNotEmpty) {
                _analyzeHandShape();
                _checkLearningProgress();
              }
            }
            return;
          }
        } catch (e) {
          print('❌ $baseUrl 이미지 업로드 실패: $e');
          continue;
        }
      }

      print('❌ 모든 서버에 이미지 업로드 실패');
    } catch (e) {
      print('❌ 이미지 업로드 처리 실패: $e');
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

  // 인식 결과 폴링 시작 (간격 최적화)
  void _startRecognitionPolling() {
    _recognitionTimer?.cancel();
    _recognitionTimer = Timer.periodic(const Duration(milliseconds: 1500), (
      timer,
    ) {
      _fetchRecognitionResult();
    });
  }

  // 인식 결과 폴링 중지
  void _stopRecognitionPolling() {
    _recognitionTimer?.cancel();
    setState(() {
      currentRecognition = '';
      recognitionString = '';
    });
  }

  // 백엔드에서 인식 결과 가져오기 (캐시된 URL 우선 사용)
  Future<void> _fetchRecognitionResult() async {
    try {
      // 이미 작동하는 URL이 있으면 우선 사용
      if (workingStreamUrl.isNotEmpty) {
        String baseUrl = workingStreamUrl.split('/video_feed')[0];
        try {
          // 🆕 새로운 API 먼저 시도
          final response = await http
              .get(
                Uri.parse('$baseUrl/api/recognition/current/$currentLanguage'),
              )
              .timeout(const Duration(seconds: 1));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            setState(() {
              currentRecognition = data['current_character'] ?? '';
              recognitionString = data['accumulated_string'] ?? '';
            });

            // 퀴즈 모드일 때 손모양 분석 및 정답 확인
            if (isQuizStarted && currentRecognition.isNotEmpty) {
              _analyzeHandShapeForQuiz();
            }

            // 학습 모드일 때 손모양 분석 및 진도 체크
            if (isLearningMode && currentRecognition.isNotEmpty) {
              _analyzeHandShape();
              _checkLearningProgress();
            }
            return;
          }
        } catch (e) {
          // 새 API 실패 시 기존 API로 폴백
          try {
            final response = await http
                .get(Uri.parse('$baseUrl/get_string/$currentLanguage'))
                .timeout(const Duration(seconds: 1));

            if (response.statusCode == 200) {
              final data = jsonDecode(response.body);
              setState(() {
                currentRecognition = data['current'] ?? '';
                recognitionString = data['string'] ?? '';
              });

              if (isQuizStarted && currentRecognition.isNotEmpty) {
                _checkQuizAnswer();
              }
              if (isLearningMode && currentRecognition.isNotEmpty) {
                _analyzeHandShape();
                _checkLearningProgress();
              }
              return;
            }
          } catch (e2) {
            print('❌ 캐시된 URL 실패: $e2');
          }
        }
      }

      // 캐시된 URL이 실패하면 모든 URL 시도
      List<String> serverUrls = [
        'http://127.0.0.1:5002', // USB 디버깅 (ADB 포트 포워딩)
        'http://192.168.45.98:5002', // WiFi 연결 (노트북 실제 IP)
        'http://10.0.2.2:5002', // 에뮬레이터용
        'http://localhost:5002', // USB 디버깅 대안
      ];

      for (String baseUrl in serverUrls) {
        try {
          // 🆕 새로운 API 먼저 시도
          final response = await http
              .get(
                Uri.parse('$baseUrl/api/recognition/current/$currentLanguage'),
              )
              .timeout(const Duration(seconds: 2));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            setState(() {
              currentRecognition = data['current_character'] ?? '';
              recognitionString = data['accumulated_string'] ?? '';
            });

            if (isQuizStarted && currentRecognition.isNotEmpty) {
              _checkQuizAnswer();
            }
            if (isLearningMode && currentRecognition.isNotEmpty) {
              _analyzeHandShape();
              _checkLearningProgress();
            }
            return;
          }
        } catch (e) {
          // 새 API 실패 시 기존 API로 폴백
          try {
            final response = await http
                .get(Uri.parse('$baseUrl/get_string/$currentLanguage'))
                .timeout(const Duration(seconds: 2));

            if (response.statusCode == 200) {
              final data = jsonDecode(response.body);
              setState(() {
                currentRecognition = data['current'] ?? '';
                recognitionString = data['string'] ?? '';
              });

              if (isQuizStarted && currentRecognition.isNotEmpty) {
                _checkQuizAnswer();
              }
              if (isLearningMode && currentRecognition.isNotEmpty) {
                _analyzeHandShape();
                _checkLearningProgress();
              }
              return;
            }
          } catch (e2) {
            continue;
          }
        }
      }
    } catch (e) {
      // 에러 무시 (연결 실패는 정상적인 상황)
    }
  }

  // 퀴즈 정답 확인
  void _checkQuizAnswer() {
    if (selectedQuizType.isEmpty || showCorrectAnswer) return;

    if (isSequentialQuiz) {
      // 순차 인식 퀴즈 체크
      _checkSequentialAnswer();
    } else {
      // 기존 퀴즈 체크 + 자모 분해 처리
      final currentQuestion = _getCurrentQuestion();
      if (currentQuestion == null) return;

      String correctAnswer = currentQuestion['question']!;

      // 1. 자모 분해 모드 체크 (모든 퀴즈)
      if (_currentJamoSequence != null) {
        
        // 자모 순서대로 인식 체크
        bool isWordCompleted = _checkJamoSequence(currentRecognition);
        
        if (isWordCompleted) {
          // 단어 완성! 정답 처리
          setState(() {
            showCorrectAnswer = true;
            isAnswerCorrect = true;
            correctAnswers++;
          });

          // 2초 후 다음 문제로
          _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
            _nextQuestion();
          });
        }
        // 자모가 일치하지 않으면 아무것도 하지 않음 (계속 기다림)
        
      } else {
        // 2. 기존 방식 (자모 분해 실패 시)
        if (currentRecognition == correctAnswer) {
          // 정답!
          setState(() {
            showCorrectAnswer = true;
            isAnswerCorrect = true;
            correctAnswers++;
          });

          // 2초 후 다음 문제로
          _correctAnswerTimer = Timer(const Duration(seconds: 2), () {
            _nextQuestion();
          });
        }
      }
    }
  }

  // 순차 인식 퀴즈 정답 체크
  void _checkSequentialAnswer() {
    if (currentSequenceStep >= expectedSequence.length || isSequenceCompleted)
      return;

    String expectedChar = expectedSequence[currentSequenceStep];

    if (currentRecognition == expectedChar) {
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

    return RecognitionPanel(
      status: status,
      recognized: currentRecognition,
      target: hasTarget ? target : null,
      collectedFrames: isCollecting ? bufferSize : null,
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
        // 로그인 상태가 바뀌면 진도를 다시 불러온다
        if (authProvider.isLoggedIn &&
            userProgress == null &&
            !isLoadingProgress) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadUserProgress();
          });
        }

        final completedCount = _calculateCurrentStepFromProgress();
        final allDone = completedCount >= learningSequence.length;
        final currentLevel = allDone ? 6 : _levelOfStep(completedCount);
        final textTheme = Theme.of(context).textTheme;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildLearningSummaryCard(
              loggedIn: authProvider.isLoggedIn,
              completedCount: completedCount,
            ),
            const SizedBox(height: AppSpacing.x6),
            Text('레벨', style: textTheme.titleMedium),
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

    // 현재 학습 문자가 시퀀스 사인이면 분석 시작
    final currentChar = getCurrentLearningCharacter();
    if (RecognitionService.isSequenceSign(currentChar)) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted && _inLesson) _startSequenceAnalysis(currentChar);
      });
    }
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

  Widget _buildQuizResultScreen() {
    double accuracy = totalQuestions > 0
        ? (correctAnswers / totalQuestions * 100)
        : 0;
    int minutes = totalTimeSpent ~/ 60;
    int seconds = totalTimeSpent % 60;

    return Column(
      children: [
        // Result header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            children: [
              // Trophy icon
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.primary50,
                  borderRadius: BorderRadius.circular(40),
                ),
                child: const Icon(
                  Icons.emoji_events,
                  size: 40,
                  color: AppColors.primary600,
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                '퀴즈 완료!',
                style: TextStyle(
                  fontSize: AppTextSize.title,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink900,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                '$selectedQuizType 퀴즈를 완료했습니다',
                style: const TextStyle(fontSize: AppTextSize.body, color: AppColors.ink500),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // Stats cards
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                '$correctAnswers',
                '정답',
                AppColors.successFg,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                '${accuracy.toInt()}%',
                '정확도',
                AppColors.primary600,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                '${minutes}분${seconds}초',
                '평균 시간',
                AppColors.accent700,
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // Detailed results
        Container(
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
              const Text(
                '상세 결과',
                style: TextStyle(
                  fontSize: AppTextSize.titleSm,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink900,
                ),
              ),
              const SizedBox(height: 16),
              _buildResultItem('총 문제 수', '$totalQuestions개'),
              _buildResultItem('정답 수', '$correctAnswers개'),
              _buildResultItem('오답 수', '${totalQuestions - correctAnswers}개'),
              _buildResultItem('정확도', '${accuracy.toInt()}%'),
              _buildResultItem('소요 시간', '${minutes}분 ${seconds}초'),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Action buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  // 같은 모드로 퀴즈 다시 시작
                  String currentMode = selectedQuizType;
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
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: const BorderSide(color: AppColors.border),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.refresh, size: 18, color: AppColors.ink500),
                    SizedBox(width: 6),
                    Text(
                      '다시 하기',
                      style: TextStyle(fontSize: AppTextSize.bodySm, color: AppColors.ink500),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  // 퀴즈 모드 선택 화면으로 돌아가기
                  setState(() {
                    showQuizResult = false;
                    selectedQuizType = '';
                    currentQuestionIndex = 0;
                    correctAnswers = 0;
                    totalTimeSpent = 0;
                    isQuizStarted = false;
                    _shuffledQuizData.clear();
                    // 퀴즈 모드 선택 화면으로 돌아감
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.ink900,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.play_arrow, size: 18, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      '새 퀴즈',
                      style: TextStyle(fontSize: AppTextSize.bodySm, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatCard(String value, String label, Color color) {
    return Container(
      height: 100, // 고정 높이 설정
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center, // 중앙 정렬
        children: [
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                fontSize: AppTextSize.titleSm, // 폰트 크기 조정 (24 → 20)
                fontWeight: FontWeight.bold,
                color: color,
              ),
              textAlign: TextAlign.center,
              maxLines: 1, // 한 줄로 제한
              overflow: TextOverflow.ellipsis, // 넘치면 ... 표시
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(fontSize: AppTextSize.caption, color: color.withValues(alpha: 0.8)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildResultItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: AppTextSize.bodySm, color: AppColors.ink500),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: AppTextSize.bodySm,
              fontWeight: FontWeight.w600,
              color: AppColors.ink900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuizScreen() {
    return Column(
      children: [
        // Quiz header with progress and timer
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            children: [
              // Progress and timer row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '문제 ${currentQuestionIndex + 1} / $totalQuestions',
                    style: const TextStyle(
                      fontSize: AppTextSize.body,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink900,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 18,
                        color: timeRemaining <= 5
                            ? AppColors.errorFg
                            : AppColors.ink500,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${timeRemaining}초',
                        style: TextStyle(
                          fontSize: AppTextSize.bodySm,
                          color: timeRemaining <= 5
                              ? AppColors.errorFg
                              : AppColors.ink500,
                          fontWeight: timeRemaining <= 5
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Progress bar
              Container(
                width: double.infinity,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (currentQuestionIndex + 1) / totalQuestions,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.ink900,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Question card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          decoration: BoxDecoration(
            color: showCorrectAnswer && isAnswerCorrect
                ? AppColors.successBg
                : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: showCorrectAnswer && isAnswerCorrect
                ? Border.all(color: AppColors.successFg, width: 2)
                : null,
            boxShadow: AppShadows.card,
          ),
          child: Column(
            children: [
              // 정답 표시
              if (showCorrectAnswer && isAnswerCorrect) ...[
                Column(
                  children: [
                    const SizedBox(height: 16),
                    const Text(
                      '퀴즈 완료',
                      style: TextStyle(
                        fontSize: AppTextSize.bodySm,
                        color: AppColors.ink500,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successFg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: Colors.white,
                            size: 24,
                          ),
                          SizedBox(width: 12),
                          Text(
                            '정답입니다! 🎉',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: AppTextSize.titleSm,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '다음 문제로 이동합니다...',
                      style: TextStyle(
                        fontSize: AppTextSize.body,
                        color: AppColors.successFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // 기존 퀴즈 표시
                Builder(
                  builder: (context) {
                    final currentQuestion = _getCurrentQuestion();
                    if (currentQuestion == null) {
                      return const Text(
                        '문제를 불러오는 중...',
                        style: TextStyle(
                          fontSize: AppTextSize.body,
                          color: AppColors.ink500,
                        ),
                      );
                    }

                    return Column(
                      children: [
                        Text(
                          currentQuestion['type']!,
                          style: const TextStyle(
                            fontSize: AppTextSize.bodySm,
                            color: AppColors.ink500,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          currentQuestion['question']!,
                          style: const TextStyle(
                            fontSize: AppTextSize.glyphSm,
                            fontWeight: FontWeight.bold,
                            color: AppColors.ink900,
                          ),
                        ),
                        
                        // 자모 진행 상황 표시 (모든 퀴즈)
                        if (_currentJamoSequence != null && _currentJamoSequence!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _buildJamoProgressRow(),
                          const SizedBox(height: 8),
                        ] else ...[
                          const SizedBox(height: 8),
                        ],
                        
                        Text(
                          showCorrectAnswer && isAnswerCorrect
                              ? '정답을 맞혔습니다! 다음 문제로 이동합니다...'
                              : _getQuizDescription(currentQuestion),
                          style: TextStyle(
                            fontSize: AppTextSize.body,
                            color: showCorrectAnswer && isAnswerCorrect
                                ? AppColors.successFg
                                : AppColors.ink700,
                            fontWeight: showCorrectAnswer && isAnswerCorrect
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuizModeContent() {
    return Column(children: [_buildQuizTypeButtons()]);
  }

  Widget _buildQuizTypeButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 퀴즈 모드 선택 헤더
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.gradientStart, AppColors.gradientEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.quiz, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '퀴즈 모드 선택',
                      style: TextStyle(
                        fontSize: AppTextSize.titleSm,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '원하는 난이도를 선택하여 수어 퀴즈에 도전해보세요',
                      style: TextStyle(fontSize: AppTextSize.caption, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 퀴즈 타입 카드들
        _buildQuizTypeCard(
          '낱말퀴즈',
          '40개 문제',
          '한국어 자음과 모음 랜덤퀴즈',
          'Tr',
          AppColors.primary700,
        ),
        const SizedBox(height: 12),
        _buildQuizTypeCard(
          '초급',
          '10개 문제',
          '받침 없는 글자 (자음 + 모음)',
          '1',
          AppColors.successFg,
        ),
        const SizedBox(height: 12),
        _buildQuizTypeCard(
          '중급',
          '5개 문제',
          '받침 있는 글자 (자음 + 모음 + 받침)',
          '2',
          AppColors.primary600,
        ),
        const SizedBox(height: 12),
        _buildQuizTypeCard(
          '고급',
          '5개 문제',
          '복합 모음이 포함된 글자',
          '3',
          AppColors.errorFg,
        ),
      ],
    );
  }

  Widget _buildQuizTypeCard(
    String type,
    String problemCount,
    String description,
    String icon,
    Color color,
  ) {
    return GestureDetector(
      onTap: () async {
        // 백엔드에서 퀴즈 문제 생성
        await _startQuizWithBackend(type);
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: AppShadows.card,
        ),
        child: Row(
          children: [
            // 아이콘 부분
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  icon,
                  style: TextStyle(
                    fontSize: AppTextSize.titleSm,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            // 텍스트 부분
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        type,
                        style: const TextStyle(
                          fontSize: AppTextSize.body,
                          fontWeight: FontWeight.bold,
                          color: AppColors.ink900,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        problemCount,
                        style: TextStyle(
                          fontSize: AppTextSize.caption,
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: AppTextSize.caption,
                      color: AppColors.ink500,
                    ),
                  ),
                ],
              ),
            ),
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

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"$currentTarget"를 스킵했습니다'),
            backgroundColor: AppColors.warningFg,
            duration: const Duration(seconds: 1),
          ),
        );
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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"$skippedAnswer" 문제를 스킵했습니다'),
          backgroundColor: AppColors.warningFg,
          duration: const Duration(seconds: 1),
        ),
      );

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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('백엔드에서 ${problems.length}개 문제를 불러왔습니다'),
          backgroundColor: AppColors.successFg,
          duration: const Duration(seconds: 2),
        ),
      );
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

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('백엔드 연결 실패, 로컬 데이터로 퀴즈를 시작합니다'),
          backgroundColor: AppColors.warningFg,
          duration: const Duration(seconds: 2),
        ),
      );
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
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('정답! 다음: "$nextJamo" 수어를 표현해주세요'),
            backgroundColor: AppColors.successFg,
            duration: const Duration(seconds: 1),
          ),
        );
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

  /// 자모 진행 상황 표시 (여러 줄 지원)
  Widget _buildJamoProgressRow() {
    if (_currentJamoSequence == null || _currentJamoSequence!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8.0, // 가로 간격
      runSpacing: 8.0, // 세로 간격 (줄바꿈 시)
      children: List.generate(_currentJamoSequence!.length, (index) {
        final isCompleted = index < _currentJamoIndex;
        final isCurrent = index == _currentJamoIndex;
        
        Color backgroundColor;
        Color textColor;
        String displayText = _currentJamoSequence![index];
        
        if (isCompleted) {
          backgroundColor = AppColors.primary600; // 파란색 (완료)
          textColor = Colors.white;
        } else if (isCurrent) {
          backgroundColor = AppColors.primary600; // 파란색 (현재)
          textColor = Colors.white;
        } else {
          backgroundColor = AppColors.border; // 회색 (대기)
          textColor = AppColors.ink500;
        }
        
        return Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              displayText,
              style: TextStyle(
                fontSize: AppTextSize.titleSm,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
          ),
        );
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
