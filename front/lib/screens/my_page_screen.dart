import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/progress_service.dart';
import '../services/auth_service.dart';
import '../services/quiz_service.dart';
import '../widgets/widgets.dart';
// import '../main.dart'; // 충돌 방지를 위해 제거

class MyPageScreen extends StatefulWidget {
  const MyPageScreen({super.key});

  @override
  State<MyPageScreen> createState() => _MyPageScreenState();
}

class _MyPageScreenState extends State<MyPageScreen> {
  Map<String, dynamic>? userProgress;
  bool isLoadingProgress = false;
  bool isEditingNickname = false;
  final TextEditingController _nicknameController = TextEditingController();
  bool showQuizStats = false; // 퀴즈 통계 표시 여부
  Map<String, dynamic>? quizStatistics; // 퀴즈 통계 데이터
  bool isLoadingQuizStats = false;
  String? _nicknameError; // 닉네임 입력 오류(입력창 아래에 보여 준다)

  @override
  void initState() {
    super.initState();
    _loadUserProgress();
    _loadQuizStatistics();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _loadUserProgress() async {
    setState(() {
      isLoadingProgress = true;
    });

    try {
      final progress = await ProgressService.getProgress('ksl');
      if (progress['success']) {
        setState(() {
          userProgress = progress['progress'];
        });
      }
    } catch (e) {
      print('진도 불러오기 실패: $e');
    } finally {
      setState(() {
        isLoadingProgress = false;
      });
    }
  }

  // 퀴즈 통계 불러오기 (백엔드 API 연동)
  Future<void> _loadQuizStatistics() async {
    setState(() {
      isLoadingQuizStats = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      if (!authProvider.isLoggedIn) {
        print('❌ 로그인되지 않음 - 퀴즈 통계 로드 불가');
        return;
      }

      final authService = AuthService();
      final token = await authService.getToken();

      if (token == null) {
        print('❌ 토큰 없음 - 퀴즈 통계 로드 불가');
        return;
      }

      print('📊 백엔드에서 퀴즈 통계 로드 중...');

      // 백엔드 퀴즈 통계 API 호출
      final result = await QuizService.getQuizStatistics('ksl');

      if (result['success']) {
        final statistics = result['statistics'] ?? {};
        final levelBreakdown = result['level_breakdown'] ?? [];

        print('✅ 퀴즈 통계 로드 성공');
        print('   - 총 퀴즈: ${statistics['total_quizzes']}');
        print('   - 정답: ${statistics['correct_quizzes']}');
        print('   - 정확도: ${statistics['accuracy']}%');

        // 레벨별 통계를 모드별로 변환
        final modeStats = {
          '낱말퀴즈': {
            'attempts': 0,
            'correct': 0,
            'total_questions': 0,
            'accuracy': 0.0,
            'has_data': false,
          },
          '초급': {
            'attempts': 0,
            'correct': 0,
            'total_questions': 0,
            'accuracy': 0.0,
            'has_data': false,
          },
          '중급': {
            'attempts': 0,
            'correct': 0,
            'total_questions': 0,
            'accuracy': 0.0,
            'has_data': false,
          },
          '고급': {
            'attempts': 0,
            'correct': 0,
            'total_questions': 0,
            'accuracy': 0.0,
            'has_data': false,
          },
        };

        // 레벨 매핑 (백엔드 레벨 -> 모드명)
        final levelToMode = {1: '낱말퀴즈', 2: '초급', 3: '중급', 4: '고급'};

        for (var levelData in levelBreakdown) {
          final level = levelData['level'];
          final mode = levelToMode[level];

          if (mode != null) {
            modeStats[mode] = {
              'attempts': levelData['session_count'] ?? 0, // 세션 횟수로 변경
              'correct': levelData['correct_answers'] ?? 0,
              'total_questions': levelData['total_questions'] ?? 0,
              'accuracy': levelData['accuracy'] ?? 0.0,
              'has_data': (levelData['session_count'] ?? 0) > 0,
            };

            print(
              '   - $mode: 시도 ${levelData['session_count']}회, 정답 ${levelData['correct_answers']}/${levelData['total_questions']} (${levelData['accuracy']}%)',
            );
          }
        }

        setState(() {
          quizStatistics = {
            'total_sessions': statistics['total_quizzes'] ?? 0,
            'total_quizzes': statistics['total_quizzes'] ?? 0,
            'correct_quizzes': statistics['correct_quizzes'] ?? 0,
            'average_accuracy': statistics['accuracy'] ?? 0.0,
            'mode_statistics': modeStats,
          };
        });
      } else {
        print('❌ 퀴즈 통계 API 호출 실패: ${result['error']}');

        // 실패 시 빈 데이터 설정
        setState(() {
          quizStatistics = {
            'total_sessions': 0,
            'mode_statistics': {
              '낱말퀴즈': {
                'attempts': 0,
                'correct': 0,
                'total_questions': 0,
                'accuracy': 0.0,
                'has_data': false,
              },
              '초급': {
                'attempts': 0,
                'correct': 0,
                'total_questions': 0,
                'accuracy': 0.0,
                'has_data': false,
              },
              '중급': {
                'attempts': 0,
                'correct': 0,
                'total_questions': 0,
                'accuracy': 0.0,
                'has_data': false,
              },
              '고급': {
                'attempts': 0,
                'correct': 0,
                'total_questions': 0,
                'accuracy': 0.0,
                'has_data': false,
              },
            },
          };
        });
      }
    } catch (e) {
      print('❌ 퀴즈 통계 로드 실패: $e');

      // 오류 시 빈 데이터 설정
      setState(() {
        quizStatistics = {
          'total_sessions': 0,
          'mode_statistics': {
            '낱말퀴즈': {
              'attempts': 0,
              'correct': 0,
              'total_questions': 0,
              'accuracy': 0.0,
              'has_data': false,
            },
            '초급': {
              'attempts': 0,
              'correct': 0,
              'total_questions': 0,
              'accuracy': 0.0,
              'has_data': false,
            },
            '중급': {
              'attempts': 0,
              'correct': 0,
              'total_questions': 0,
              'accuracy': 0.0,
              'has_data': false,
            },
            '고급': {
              'attempts': 0,
              'correct': 0,
              'total_questions': 0,
              'accuracy': 0.0,
              'has_data': false,
            },
          },
        };
      });
    } finally {
      setState(() {
        isLoadingQuizStats = false;
      });
    }
  }

  // 닉네임 수정 시작
  void _startEditingNickname(String currentNickname) {
    setState(() {
      isEditingNickname = true;
      _nicknameError = null;
      _nicknameController.text = currentNickname;
    });
  }

  // 닉네임 수정 취소
  void _cancelEditingNickname() {
    setState(() {
      isEditingNickname = false;
      _nicknameError = null;
      _nicknameController.clear();
    });
  }

  // 닉네임 수정 저장. 입력 오류는 SnackBar 대신 입력창 아래 문구로 보여 준다.
  Future<void> _saveNickname() async {
    final newNickname = _nicknameController.text.trim();

    if (newNickname.isEmpty) {
      setState(() => _nicknameError = '닉네임을 입력해 주세요');
      return;
    }

    if (newNickname.length < 2 || newNickname.length > 10) {
      setState(() => _nicknameError = '닉네임은 2–10자로 입력해 주세요');
      return;
    }

    try {
      final authService = AuthService();
      final token = await authService.getToken();
      if (!mounted) return;

      if (token == null) {
        AppFeedback.error(context, '로그인이 풀렸어요. 다시 로그인해 주세요');
        return;
      }

      // 여기서는 로컬에서만 업데이트 (실제로는 백엔드 API 호출 필요)
      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      // 사용자 정보 업데이트
      if (authProvider.user != null) {
        final updatedUser = authProvider.user!.copyWith(nickname: newNickname);
        authProvider.updateUser(updatedUser);
      }

      setState(() {
        isEditingNickname = false;
        _nicknameError = null;
      });

      AppFeedback.success(context, '닉네임을 바꿨어요 · $newNickname');

      _nicknameController.clear();
    } catch (e) {
      print('닉네임 변경 실패: $e');
      if (!mounted) return;
      AppFeedback.error(context, '닉네임을 바꾸지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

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
    2: ['ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'], // 고급 자음 (8개)
    3: ['ㅏ', 'ㅑ', 'ㅓ', 'ㅕ', 'ㅗ', 'ㅛ', 'ㅜ', 'ㅠ', 'ㅡ', 'ㅣ'], // 기본 모음 (10개)
    4: ['ㅐ', 'ㅒ', 'ㅔ', 'ㅖ'], // 이중 모음 (4개)
    5: ['ㅘ', 'ㅙ', 'ㅚ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅢ'], // 복합 모음 (7개)
  };

  String _getLevelDescription(int level) {
    switch (level) {
      case 1:
        return '기초 자음 + 된소리 (ㄱ~ㅆ) 11개';
      case 2:
        return '고급 자음 (ㅇ~ㅎ) 8개';
      case 3:
        return '기본 모음 (ㅏ~ㅣ) 10개';
      case 4:
        return '이중 모음 (ㅐ,ㅒ,ㅔ,ㅖ) 4개';
      case 5:
        return '복합 모음 (ㅘ,ㅙ,ㅚ,ㅝ,ㅞ,ㅟ,ㅢ) 7개';
      default:
        return '학습 중';
    }
  }

  double _calculateProgressPercentage() {
    if (userProgress == null) return 0.0;

    final completedLessons = List<String>.from(
      userProgress!['completed_lessons'] ?? [],
    );
    const totalLessons = 40; // 전체 학습 항목 수 (11+8+10+4+7=40)

    return (completedLessons.length / totalLessons * 100).clamp(0.0, 100.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '뒤로',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('마이페이지'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Center(
          // 넓은 화면에서 카드가 한없이 늘어나지 않게 폭을 묶는다.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildProfileCard(),
                const SizedBox(height: AppSpacing.x4),
                _buildProgressCard(),
                const SizedBox(height: AppSpacing.x4),
                _buildLevelProgressCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 프로필 카드. 그라데이션 대신 흰 카드 + primary 아바타.
  Widget _buildProfileCard() {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final textTheme = Theme.of(context).textTheme;
        final user = authProvider.user;
        final nickname = user?.nickname ?? user?.username ?? 'Unknown';

        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.primary50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person,
                  size: 36,
                  color: AppColors.primary700,
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              if (isEditingNickname)
                _buildNicknameEditor()
              else ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 닉네임 수정 버튼과 균형을 맞추는 빈칸.
                    const SizedBox(width: AppSizes.minTouch),
                    Flexible(
                      child: Text(
                        nickname,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '닉네임 수정',
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.ink700,
                      ),
                      onPressed: () => _startEditingNickname(nickname),
                    ),
                  ],
                ),
                Text(
                  '@${user?.username ?? 'unknown'}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.ink500,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildNicknameEditor() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nicknameController,
            autofocus: true,
            maxLength: 10,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveNickname(),
            onChanged: (_) {
              if (_nicknameError != null) {
                setState(() => _nicknameError = null);
              }
            },
            decoration: InputDecoration(
              labelText: '닉네임',
              hintText: '2–10자',
              errorText: _nicknameError,
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _cancelEditingNickname,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, AppSizes.buttonPrimary),
                  ),
                  child: const Text('취소'),
                ),
              ),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: FilledButton(
                  onPressed: _saveNickname,
                  child: const Text('저장'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProgressCard() {
    if (isLoadingProgress) {
      return const AppCard(
        padding: EdgeInsets.all(AppSpacing.x6),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final progressPercentage = _calculateProgressPercentage();
    final currentLevel = userProgress?['level'] ?? 1;
    final totalScore = userProgress?['total_score'] ?? 0;
    final completedLessons = List<String>.from(
      userProgress?['completed_lessons'] ?? [],
    );

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('학습 진도', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.x4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildSummaryValue('현재 레벨', '레벨 $currentLevel')),
              const SizedBox(width: AppSpacing.x4),
              Expanded(child: _buildSummaryValue('총 점수', '$totalScore점')),
            ],
          ),
          // 레벨 설명은 반쪽 칸에서 어색하게 줄바꿈되어 전체 폭으로 뺐다.
          Text(
            _getLevelDescription(currentLevel),
            style: textTheme.bodySmall?.copyWith(color: AppColors.ink500),
          ),
          const SizedBox(height: AppSpacing.x5),
          ProgressBarLabeled(
            label: '전체 진도',
            value: progressPercentage / 100,
            valueLabel:
                '${completedLessons.length}/40 · ${progressPercentage.toStringAsFixed(0)}%',
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryValue(String label, String value) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: AppColors.ink500),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            value,
            style: textTheme.titleLarge?.copyWith(color: AppColors.ink900),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelProgressCard() {
    final completedLessons = List<String>.from(
      userProgress?['completed_lessons'] ?? [],
    );

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 탭 accent는 SegmentedTabs의 primary 하나로 통일한다.
          SegmentedTabs(
            labels: const ['레벨별 진도', '퀴즈 통계'],
            icons: const [Icons.school_outlined, Icons.quiz_outlined],
            selectedIndex: showQuizStats ? 1 : 0,
            onChanged: (index) {
              final quiz = index == 1;
              if (quiz == showQuizStats) return;
              setState(() => showQuizStats = quiz);
              // 퀴즈 통계 탭으로 바꿀 때 데이터 새로고침
              if (quiz) _loadQuizStatistics();
            },
          ),
          const SizedBox(height: AppSpacing.x4),
          if (!showQuizStats)
            for (var level = 1; level <= 5; level++) ...[
              if (level > 1) const SizedBox(height: AppSpacing.x3),
              _buildLevelRow(level, completedLessons),
            ]
          else
            _buildQuizStatsContent(),
        ],
      ),
    );
  }

  // 레벨 한 줄. 상태는 색만이 아니라 글자(완료 / 진행 중 / 시작 전)로도 보여 준다.
  Widget _buildLevelRow(int level, List<String> completedLessons) {
    final textTheme = Theme.of(context).textTheme;
    final status = context.status;
    final levelItems = levelStructure[level] ?? [];
    final completedInLevel = levelItems
        .where((item) => completedLessons.contains(item))
        .length;
    final progressInLevel = levelItems.isEmpty
        ? 0.0
        : completedInLevel / levelItems.length;
    final complete =
        levelItems.isNotEmpty && completedInLevel == levelItems.length;
    final reviewCount = _calculateReviewCount(level, completedLessons);

    final (String stateText, Color stateFg, Color stateBg) = complete
        ? ('완료', status.success, status.successContainer)
        : completedInLevel > 0
        ? ('진행 중', AppColors.primary700, AppColors.primary50)
        : ('시작 전', AppColors.ink500, AppColors.bg);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.x4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: complete
                      ? status.successContainer
                      : AppColors.primary50,
                  shape: BoxShape.circle,
                ),
                child: ExcludeSemantics(
                  child: complete
                      ? Icon(
                          Icons.check_rounded,
                          size: 22,
                          color: status.success,
                        )
                      : Text(
                          '$level',
                          style: textTheme.titleMedium?.copyWith(
                            color: AppColors.primary700,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.x3),
              // 설명이 길면 줄바꿈한다(360폭에서 넘치지 않게).
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('레벨 $level', style: textTheme.titleMedium),
                    Text(
                      _getLevelDescription(level),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.ink500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.x2,
                  vertical: AppSpacing.x1,
                ),
                decoration: BoxDecoration(
                  color: stateBg,
                  borderRadius: AppRadius.pillAll,
                ),
                child: Text(
                  stateText,
                  style: textTheme.labelSmall?.copyWith(
                    color: stateFg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x3),
          ProgressBarLabeled(
            label: reviewCount > 0 ? '완료한 글자 · 복습 $reviewCount회' : '완료한 글자',
            value: progressInLevel,
            valueLabel: '$completedInLevel/${levelItems.length}',
            color: complete ? status.success : null,
          ),
        ],
      ),
    );
  }

  // 퀴즈모드 통계 내용 빌드
  Widget _buildQuizStatsContent() {
    if (isLoadingQuizStats) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.x8),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildQuizStatCard(
          '낱말퀴즈',
          '40개 문제',
          '자음과 모음 (된소리 포함)',
          Icons.text_fields,
        ),
        const SizedBox(height: AppSpacing.x3),
        _buildQuizStatCard(
          '초급',
          '10개 문제',
          '받침 없는 글자 (된소리 포함)',
          Icons.looks_one_outlined,
        ),
        const SizedBox(height: AppSpacing.x3),
        _buildQuizStatCard('중급', '5개 문제', '받침 있는 글자', Icons.looks_two_outlined),
        const SizedBox(height: AppSpacing.x3),
        _buildQuizStatCard('고급', '5개 문제', '단어 표현', Icons.looks_3_outlined),
      ],
    );
  }

  // 개별 퀴즈 통계 카드. 난이도별 범주 색(초록·주황·빨강)은 상태색과 헷갈려 없앴다.
  Widget _buildQuizStatCard(
    String title,
    String problemCount,
    String description,
    IconData icon,
  ) {
    final textTheme = Theme.of(context).textTheme;

    // 실제 퀴즈 통계 데이터 가져오기
    final modeStats = quizStatistics?['mode_statistics']?[title];
    final attempts = modeStats?['attempts'] ?? 0;
    final correct = modeStats?['correct'] ?? 0;
    final accuracy = modeStats?['accuracy'] ?? 0.0;
    final hasData = modeStats?['has_data'] ?? false;

    // 데이터가 있는지 확인
    final displayAttempts = hasData ? attempts : 0;
    final displayCorrect = hasData ? correct : 0;
    final displayAccuracy = hasData ? accuracy : 0.0;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.x4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: AppColors.primary50,
              borderRadius: BorderRadius.all(Radius.circular(AppRadius.chip)),
            ),
            child: Icon(icon, color: AppColors.primary700, size: 22),
          ),
          const SizedBox(width: AppSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(title, style: textTheme.titleMedium)),
                    Text(
                      problemCount,
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.ink500,
                      ),
                    ),
                  ],
                ),
                Text(
                  description,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.ink500),
                ),
                const SizedBox(height: AppSpacing.x3),
                Wrap(
                  spacing: AppSpacing.x6,
                  runSpacing: AppSpacing.x2,
                  children: [
                    _buildStatItem('시도', '$displayAttempts회'),
                    _buildStatItem('정답', '$displayCorrect개'),
                    _buildStatItem(
                      '정확도',
                      '${(displayAccuracy as num).toStringAsFixed(1)}%',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 통계 항목. 라벨 13pt, 값 굵게.
  Widget _buildStatItem(String label, String value) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: AppColors.ink500),
          ),
          Text(
            value,
            style: textTheme.labelLarge?.copyWith(color: AppColors.ink900),
          ),
        ],
      ),
    );
  }

  // 복습 횟수 계산 함수
  int _calculateReviewCount(int level, List<String> completedLessons) {
    final levelItems = levelStructure[level] ?? [];
    final completedInLevel = levelItems
        .where((item) => completedLessons.contains(item))
        .length;

    // 복습 횟수는 완료된 항목 수를 기반으로 추정
    // 예: 레벨 1이 완전히 완료되면 1회 복습으로 간주
    if (completedInLevel == 0) return 0;
    if (completedInLevel == levelItems.length) {
      // 완전히 완료된 레벨은 최소 1회 복습
      return 1 + (completedLessons.length ~/ 10); // 전체 진도에 따라 추가 복습 횟수 계산
    }
    return 0; // 진행 중인 레벨은 아직 복습 횟수 0
  }
}
