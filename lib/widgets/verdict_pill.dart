import 'package:flutter/material.dart';
import 'package:theme/theme.dart';

import '../core/verdict.dart';

/// Theme status for a verdict.
UiStatus verdictStatus(Verdict v) => switch (v) {
      Verdict.notRun => UiStatus.neutral,
      Verdict.clear => UiStatus.success,
      Verdict.review => UiStatus.warning,
      Verdict.alert => UiStatus.danger,
    };

/// Short pill text for a verdict.
String verdictLabel(Verdict v) => switch (v) {
      Verdict.notRun => 'Not run',
      Verdict.clear => 'Nothing found',
      Verdict.review => 'Check',
      Verdict.alert => 'Found',
    };

class VerdictPill extends StatelessWidget {
  const VerdictPill(this.verdict, {super.key});

  final Verdict verdict;

  @override
  Widget build(BuildContext context) => UiStatusPill(verdictLabel(verdict), status: verdictStatus(verdict));
}

/// A line of small muted text, used for hints under controls.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.text.bodySmall?.copyWith(color: context.colors.textMuted));
}
