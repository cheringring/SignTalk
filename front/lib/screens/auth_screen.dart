import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/server_config.dart';
import '../main.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/widgets.dart';

class AuthScreen extends StatefulWidget {
  final bool isLogin; // true: 로그인, false: 회원가입

  const AuthScreen({super.key, this.isLogin = true});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  /// 0: 로그인, 1: 회원가입
  late int _tabIndex = widget.isLogin ? 0 : 1;

  // 로그인 폼 컨트롤러
  final _loginUsernameController = TextEditingController();
  final _loginPasswordController = TextEditingController();

  // 회원가입 폼 컨트롤러
  final _registerNicknameController = TextEditingController();
  final _registerUsernameController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _registerConfirmPasswordController = TextEditingController();

  // Focus nodes
  final _loginUsernameFocus = FocusNode();
  final _loginPasswordFocus = FocusNode();
  final _registerNicknameFocus = FocusNode();
  final _registerUsernameFocus = FocusNode();
  final _registerPasswordFocus = FocusNode();
  final _registerConfirmPasswordFocus = FocusNode();

  bool _obscureLoginPassword = true;
  bool _obscureRegisterPassword = true;
  bool _obscureConfirmPassword = true;

  // 아이디 중복 체크 상태
  bool _isCheckingUsername = false;
  bool? _isUsernameAvailable; // null: 체크 안함, true: 사용가능, false: 중복

  // 비밀번호 확인 상태
  bool _showPasswordMismatch = false;

  // 닉네임 입력 오류(입력 중 즉시 표시)
  bool _showNicknameError = false;

  @override
  void dispose() {
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    _registerNicknameController.dispose();
    _registerUsernameController.dispose();
    _registerPasswordController.dispose();
    _registerConfirmPasswordController.dispose();

    _loginUsernameFocus.dispose();
    _loginPasswordFocus.dispose();
    _registerNicknameFocus.dispose();
    _registerUsernameFocus.dispose();
    _registerPasswordFocus.dispose();
    _registerConfirmPasswordFocus.dispose();

    super.dispose();
  }

  // ───────────────────────── 서버 주소 ─────────────────────────

  Future<void> _showServerUrlDialog() async {
    final controller = TextEditingController(text: ServerConfig.url);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('서버 주소'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('노트북에서 서버를 켜고, 같은 와이파이(또는 핫스팟)에 연결한 뒤 노트북 IP를 넣으세요.'),
            const SizedBox(height: AppSpacing.x4),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: '예: 172.20.10.3 또는 http://172.20.10.3:5002',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !mounted) return;
    await ServerConfig.save(saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ServerConfig.url.isEmpty
              ? '서버 주소를 지웠어요. 앱을 다시 켜 주세요.'
              : '${ServerConfig.url} 로 저장했어요. 앱을 다시 켜 주세요.',
        ),
      ),
    );
  }

  // ───────────────────────── 레이아웃 ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final expanded = AppBreakpoints.of(context) == WindowSize.expanded;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final form = _buildFormColumn(authProvider, showLogo: !expanded);
          if (!expanded) {
            return SafeArea(child: form);
          }
          return Row(
            children: [
              const Expanded(flex: 5, child: _BrandPanel()),
              Expanded(flex: 6, child: SafeArea(child: form)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFormColumn(AuthProvider authProvider, {required bool showLogo}) {
    final textTheme = Theme.of(context).textTheme;
    final isLogin = _tabIndex == 0;
    final horizontal = AppSpacing.screenHorizontal(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 상단 바: 뒤로 가기
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x2,
            vertical: AppSpacing.x2,
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: '뒤로',
                icon: const Icon(Icons.arrow_back_rounded),
                color: AppColors.ink900,
                onPressed: () => Navigator.maybePop(context),
              ),
              const Spacer(),
              // 실기기에서 노트북 서버 주소를 넣는다 (config/server_config.dart)
              IconButton(
                tooltip: '서버 주소',
                icon: const Icon(Icons.dns_rounded),
                color: AppColors.ink500,
                onPressed: _showServerUrlDialog,
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                AppSpacing.x2,
                horizontal,
                AppSpacing.x10,
              ),
              // 넓은 화면에서는 폼을 세로 가운데에, 모바일에서는 위에 둔다.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: showLogo
                      ? 0
                      : (viewport.maxHeight -
                                AppSpacing.x2 -
                                AppSpacing.x10 -
                                64)
                            .clamp(0.0, double.infinity),
                ),
                child: Align(
                  alignment: showLogo ? Alignment.topCenter : Alignment.center,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showLogo) ...[
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: BrandLogo(markSize: 32),
                          ),
                          const SizedBox(height: AppSpacing.x8),
                        ],
                        Text(
                          isLogin ? '다시 만나서 반가워요' : 'SignTalk 시작하기',
                          style: textTheme.headlineMedium,
                        ),
                        const SizedBox(height: AppSpacing.x2),
                        Text(
                          isLogin
                              ? '로그인하면 학습 진도와 퀴즈 기록이 저장돼요.'
                              : '계정을 만들고 한국 수어 지문자를 배워 보세요.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.ink500,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.x8),
                        SegmentedTabs(
                          labels: const ['로그인', '회원가입'],
                          selectedIndex: _tabIndex,
                          onChanged: (i) {
                            if (i == _tabIndex) return;
                            authProvider.clearError();
                            setState(() => _tabIndex = i);
                          },
                        ),
                        const SizedBox(height: AppSpacing.x6),
                        if (authProvider.errorMessage != null) ...[
                          StatusBanner(
                            status: AppStatus.error,
                            message: _friendlyError(authProvider.errorMessage!),
                          ),
                          const SizedBox(height: AppSpacing.x5),
                        ],
                        AnimatedSwitcher(
                          duration: AppMotion.of(context, AppMotion.normal),
                          child: KeyedSubtree(
                            key: ValueKey(_tabIndex),
                            child: isLogin
                                ? _buildLoginForm(authProvider)
                                : _buildRegisterForm(authProvider),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 서비스가 주는 개발용 오류 문구를 사용자 문구로 바꾼다.
  String _friendlyError(String raw) {
    if (raw.contains('서버 주소 연결 실패') ||
        raw.contains('네트워크') ||
        raw.contains('SocketException') ||
        raw.contains('TimeoutException')) {
      return '서버에 연결할 수 없어요. 인터넷 연결을 확인하거나 잠시 후 다시 시도해 주세요.';
    }
    // "…중 오류가 발생했습니다: Exception: …" 형태면 앞부분만 보여 준다.
    final cut = raw.indexOf(': Exception');
    return cut > 0 ? raw.substring(0, cut) : raw;
  }

  // ───────────────────────── 폼 ─────────────────────────

  Widget _buildLoginForm(AuthProvider authProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTextField(
          controller: _loginUsernameController,
          label: '아이디',
          hintText: '아이디를 입력해 주세요',
          focusNode: _loginUsernameFocus,
          nextFocusNode: _loginPasswordFocus,
          autofillHints: const [AutofillHints.username],
        ),
        const SizedBox(height: AppSpacing.x5),
        _buildTextField(
          controller: _loginPasswordController,
          label: '비밀번호',
          hintText: '비밀번호를 입력해 주세요',
          focusNode: _loginPasswordFocus,
          obscureText: _obscureLoginPassword,
          autofillHints: const [AutofillHints.password],
          onSubmitted: () => _handleLogin(authProvider),
          suffixIcon: _visibilityToggle(
            obscured: _obscureLoginPassword,
            onToggle: () =>
                setState(() => _obscureLoginPassword = !_obscureLoginPassword),
          ),
        ),
        const SizedBox(height: AppSpacing.x8),
        _buildSubmitButton(
          text: '로그인',
          isLoading: authProvider.isLoading,
          onPressed: () => _handleLogin(authProvider),
        ),
      ],
    );
  }

  Widget _buildRegisterForm(AuthProvider authProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildUsernameFieldWithCheck(),
        const SizedBox(height: AppSpacing.x5),
        _buildTextField(
          controller: _registerNicknameController,
          label: '닉네임',
          hintText: '한글, 영문, 숫자만 사용할 수 있어요',
          focusNode: _registerNicknameFocus,
          nextFocusNode: _registerPasswordFocus,
          errorText: _showNicknameError ? '닉네임에는 특수문자를 쓸 수 없어요' : null,
          onChanged: (value) {
            final invalid = value.isNotEmpty && !_validateNickname(value);
            if (invalid != _showNicknameError) {
              setState(() => _showNicknameError = invalid);
            }
          },
        ),
        const SizedBox(height: AppSpacing.x5),
        _buildTextField(
          controller: _registerPasswordController,
          label: '비밀번호',
          hintText: '5자 이상, 영문·숫자·특수문자 포함',
          focusNode: _registerPasswordFocus,
          nextFocusNode: _registerConfirmPasswordFocus,
          obscureText: _obscureRegisterPassword,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: (_) => _checkPasswordMatch(),
          suffixIcon: _visibilityToggle(
            obscured: _obscureRegisterPassword,
            onToggle: () => setState(
              () => _obscureRegisterPassword = !_obscureRegisterPassword,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x5),
        _buildTextField(
          controller: _registerConfirmPasswordController,
          label: '비밀번호 확인',
          hintText: '비밀번호를 한 번 더 입력해 주세요',
          focusNode: _registerConfirmPasswordFocus,
          obscureText: _obscureConfirmPassword,
          errorText: _showPasswordMismatch ? '비밀번호가 일치하지 않아요' : null,
          onChanged: (_) => _checkPasswordMatch(),
          onSubmitted: () => _handleRegister(authProvider),
          suffixIcon: _visibilityToggle(
            obscured: _obscureConfirmPassword,
            onToggle: () => setState(
              () => _obscureConfirmPassword = !_obscureConfirmPassword,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x8),
        _buildSubmitButton(
          text: '회원가입',
          isLoading: authProvider.isLoading,
          onPressed: () => _handleRegister(authProvider),
        ),
      ],
    );
  }

  Widget _visibilityToggle({
    required bool obscured,
    required VoidCallback onToggle,
  }) {
    return IconButton(
      tooltip: obscured ? '비밀번호 보기' : '비밀번호 숨기기',
      icon: Icon(
        obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      ),
      onPressed: onToggle,
    );
  }

  /// 라벨을 입력창 위에 두는 입력 필드. 테두리·색은 테마를 따른다.
  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    bool obscureText = false,
    Widget? suffixIcon,
    FocusNode? focusNode,
    FocusNode? nextFocusNode,
    Function(String)? onChanged,
    VoidCallback? onSubmitted,
    String? hintText,
    String? errorText,
    String? helperText,
    Color? helperColor,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.labelLarge),
        const SizedBox(height: AppSpacing.x2),
        TextField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscureText,
          keyboardType: keyboardType ?? TextInputType.text,
          autofillHints: autofillHints,
          textInputAction: nextFocusNode != null
              ? TextInputAction.next
              : TextInputAction.done,
          onChanged: onChanged,
          onSubmitted: (_) {
            if (nextFocusNode != null) {
              FocusScope.of(context).requestFocus(nextFocusNode);
            } else {
              onSubmitted?.call();
            }
          },
          decoration: InputDecoration(
            hintText: hintText,
            errorText: errorText,
            helperText: helperText,
            helperStyle: helperColor == null
                ? null
                : textTheme.bodySmall?.copyWith(
                    color: helperColor,
                    fontWeight: FontWeight.w600,
                  ),
            suffixIcon: suffixIcon,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x4,
              vertical: AppSpacing.x4,
            ),
          ),
        ),
      ],
    );
  }

  // 아이디 중복 체크가 포함된 사용자명 필드
  Widget _buildUsernameFieldWithCheck() {
    final available = _isUsernameAvailable;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildTextField(
            controller: _registerUsernameController,
            label: '아이디',
            hintText: '5–20자 영문 소문자·숫자',
            focusNode: _registerUsernameFocus,
            nextFocusNode: _registerNicknameFocus,
            autofillHints: const [AutofillHints.newUsername],
            errorText: available == false ? '이미 사용 중인 아이디예요' : null,
            helperText: available == true ? '✓ 사용할 수 있는 아이디예요' : null,
            helperColor: available == true ? AppColors.successFg : null,
            onChanged: (value) {
              // 아이디가 변경되면 중복 체크 상태 초기화
              if (_isUsernameAvailable != null) {
                setState(() => _isUsernameAvailable = null);
              }
            },
          ),
        ),
        const SizedBox(width: AppSpacing.x2),
        Padding(
          // 라벨 높이만큼 내려 입력창과 위치를 맞춘다.
          padding: const EdgeInsets.only(top: 28),
          child: OutlinedButton(
            onPressed: _isCheckingUsername ? null : _checkUsernameAvailability,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(88, AppSizes.buttonPrimary),
            ),
            child: _isCheckingUsername
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('중복확인'),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton({
    required String text,
    required bool isLoading,
    required VoidCallback onPressed,
  }) {
    return FilledButton(
      onPressed: isLoading ? null : onPressed,
      style: FilledButton.styleFrom(
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      child: isLoading
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.ink500,
              ),
            )
          : Text(text),
    );
  }

  // ───────────────────────── 로직(기존 그대로) ─────────────────────────

  // 비밀번호 일치 확인 메서드
  void _checkPasswordMatch() {
    final password = _registerPasswordController.text;
    final confirmPassword = _registerConfirmPasswordController.text;

    setState(() {
      // 비밀번호 확인 필드에 내용이 있고, 비밀번호와 다를 때만 에러 표시
      _showPasswordMismatch =
          confirmPassword.isNotEmpty && password != confirmPassword;
    });
  }

  // 닉네임 특수문자 검증 메서드
  bool _validateNickname(String nickname) {
    // 한글, 영문, 숫자, 공백만 허용 (유니코드 범위 사용)
    final RegExp validPattern = RegExp(r'^[ᄀ-ᇿ㄰-㆏가-힯a-zA-Z0-9\s]+$');
    return validPattern.hasMatch(nickname);
  }

  // 아이디 중복 체크 메서드
  Future<void> _checkUsernameAvailability() async {
    final username = _registerUsernameController.text.trim();

    if (username.isEmpty) {
      AppFeedback.error(context, '아이디를 입력해 주세요');
      return;
    }
    if (username.length < 5) {
      AppFeedback.error(context, '아이디는 5자 이상이어야 해요');
      return;
    }
    if (username.length > 20) {
      AppFeedback.error(context, '아이디는 20자 이하여야 해요');
      return;
    }

    setState(() {
      _isCheckingUsername = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final isAvailable = await authProvider.checkUsernameAvailability(
        username,
      );
      if (!mounted) return;
      setState(() {
        _isUsernameAvailable = isAvailable;
        _isCheckingUsername = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCheckingUsername = false;
      });
      AppFeedback.error(context, '중복 확인을 하지 못했어요. 잠시 후 다시 시도해 주세요');
    }
  }

  void _handleLogin(AuthProvider authProvider) async {
    // 간단한 유효성 검사
    if (_loginUsernameController.text.trim().isEmpty) {
      AppFeedback.error(context, '아이디를 입력해 주세요');
      return;
    }
    if (_loginPasswordController.text.isEmpty) {
      AppFeedback.error(context, '비밀번호를 입력해 주세요');
      return;
    }

    authProvider.clearError();
    final success = await authProvider.login(
      _loginUsernameController.text.trim(),
      _loginPasswordController.text,
    );

    if (success && mounted) {
      AppFeedback.success(context, '로그인했어요');
      // 로그인 성공 시 홈 화면으로 이동
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const SignTalkHomePage()),
        (route) => false, // 모든 이전 화면 제거
      );
    }
  }

  Future<void> _handleRegister(AuthProvider authProvider) async {
    // 빈 필드 체크
    if (_registerNicknameController.text.trim().isEmpty ||
        _registerUsernameController.text.trim().isEmpty ||
        _registerPasswordController.text.isEmpty ||
        _registerConfirmPasswordController.text.isEmpty) {
      AppFeedback.error(context, '모든 항목을 입력해 주세요');
      return;
    }

    // 닉네임 특수문자 검증
    if (!_validateNickname(_registerNicknameController.text.trim())) {
      AppFeedback.error(context, '닉네임에는 특수문자를 쓸 수 없어요');
      return;
    }

    if (_registerUsernameController.text.trim().length < 5) {
      AppFeedback.error(context, '아이디는 5자 이상이어야 해요');
      return;
    }
    // 아이디 중복 체크 확인
    if (_isUsernameAvailable != true) {
      AppFeedback.warn(context, '아이디 중복 확인을 해 주세요');
      return;
    }
    if (_registerPasswordController.text.length < 5) {
      AppFeedback.error(context, '비밀번호는 5자 이상이어야 해요');
      return;
    }
    if (_registerPasswordController.text !=
        _registerConfirmPasswordController.text) {
      AppFeedback.error(context, '비밀번호가 일치하지 않아요');
      return;
    }

    authProvider.clearError();
    final success = await authProvider.register(
      _registerUsernameController.text.trim(),
      'dummy@email.com', // 임시 이메일 (백엔드 호환성을 위해)
      _registerPasswordController.text,
      nickname: _registerNicknameController.text.trim(),
    );

    if (success && mounted) {
      AppFeedback.success(context, '회원가입을 마쳤어요');
      // 회원가입 성공 시 홈 화면으로 이동
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const SignTalkHomePage()),
        (route) => false, // 모든 이전 화면 제거
      );
    }
  }
}

/// 넓은 화면(≥840) 왼쪽의 브랜드 패널.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  static const _features = [
    (Icons.back_hand_outlined, '지문자 40자', '자음·모음·쌍자음까지 5단계로 배워요'),
    (Icons.videocam_outlined, '실시간 손 모양 인식', '카메라 앞에서 바로 정확도를 확인해요'),
    (Icons.quiz_outlined, '퀴즈 4종', '낱말부터 고급까지 실력을 점검해요'),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = Colors.white.withValues(alpha: 0.72);

    return ColoredBox(
      color: AppColors.ink900,
      child: Stack(
        children: [
          // 오른쪽 아래의 은은한 동심원 장식.
          const Positioned(right: -180, bottom: -180, child: BrandRings()),
          SafeArea(
            child: LayoutBuilder(
              // 창이 낮으면 스크롤, 높으면 위·아래로 벌려 배치한다.
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.x10 + AppSpacing.x2),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 2 * 48).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: IntrinsicHeight(child: _content(textTheme, muted)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(TextTheme textTheme, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandLogo(markSize: 36, inverse: true),
        const Spacer(),
        Text(
          '손으로 전하는 말,\n오늘부터 배워요',
          style: textTheme.headlineLarge?.copyWith(
            color: Colors.white,
            fontSize: 36,
            height: 1.3,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        Text(
          '한국 수어 지문자를 카메라로 연습하고\n바로 피드백을 받아 보세요.',
          style: textTheme.bodyLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: AppSpacing.x10),
        for (final (icon, title, body) in _features) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: AppRadius.buttonAll,
                ),
                child: Icon(icon, color: AppColors.accent500, size: 22),
              ),
              const SizedBox(width: AppSpacing.x4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x5),
        ],
        const Spacer(),
        Text('© SignTalk', style: textTheme.labelSmall?.copyWith(color: muted)),
      ],
    );
  }
}
