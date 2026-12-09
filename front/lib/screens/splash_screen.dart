import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'auth_selection_screen.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BrandScaffold(
      message: '손으로 나누는 대화, 지금 시작해 보세요.',
      actions: [
        BrandPrimaryButton(
          label: '시작하기',
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => const AuthSelectionScreen(),
              ),
            );
          },
        ),
      ],
    );
  }
}
