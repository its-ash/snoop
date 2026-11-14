/// The outcome of one scan, shown as a pill on the home checklist.
library;

enum Verdict {
  /// Not run yet.
  notRun,

  /// Nothing suspicious in what this scan can see. Never a guarantee.
  clear,

  /// Something worth a look.
  review,

  /// A strong sign. Check the spot in person.
  alert,
}

/// A scan's verdict plus a one line explanation.
class ScanSummary {
  const ScanSummary(this.verdict, this.text);

  static const none = ScanSummary(Verdict.notRun, 'Not run yet');

  final Verdict verdict;
  final String text;

  /// The more worrying of two verdicts.
  static Verdict worst(Iterable<Verdict> all) {
    var w = Verdict.notRun;
    for (final v in all) {
      if (v.index > w.index) w = v;
    }
    return w;
  }
}
