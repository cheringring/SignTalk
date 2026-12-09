import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'auth_screen.dart';

class AuthSelectionScreen extends StatelessWidget {
  const AuthSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BrandScaffold(
      message: '수어 학습을 시작하려면\n로그인이 필요해요.',
      actions: [
        BrandPrimaryButton(
          label: '로그인',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const AuthScreen(isLogin: true),
              ),
            );
          },
        ),
        BrandSecondaryButton(
          label: '회원가입',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const AuthScreen(isLogin: false),
              ),
            );
          },
        ),
      ],
    );
  }
}
