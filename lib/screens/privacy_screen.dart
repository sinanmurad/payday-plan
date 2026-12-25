import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../widgets/common.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return PageFrame(
      top: const BackRow(),
      children: [
        Heading(l.privacy),
        for (final p in [l.privacy1, l.privacy5, l.privacy2, l.privacy3, l.privacy4, l.notAdvice])
          Text(p, style: const TextStyle(fontSize: 17, height: 1.5)),
      ],
    );
  }
}
