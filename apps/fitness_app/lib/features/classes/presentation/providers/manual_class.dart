/// A class the ATHLETE builds themselves (not programmed by a box). It lives
/// only on the device while they run it — nothing is sent to the server.
///
/// A manual class is just an ordered list of timed segments. Each segment has a
/// countdown of [durationSeconds]; a value of 0 means "libre" (count up, e.g.
/// For Time with no cap). The player walks them with the same timer UX as the
/// programmed class player.
class ManualSegment {
  ManualSegment({
    required this.label,
    required this.durationSeconds,
    this.note,
  });

  String label;
  int durationSeconds; // 0 => count up (libre / por tiempo)
  String? note;

  bool get isCountUp => durationSeconds <= 0;

  ManualSegment copy() =>
      ManualSegment(label: label, durationSeconds: durationSeconds, note: note);
}

class ManualClass {
  ManualClass({required this.title, required this.segments});

  String title;
  final List<ManualSegment> segments;

  int get totalSeconds =>
      segments.fold(0, (a, s) => a + (s.durationSeconds > 0 ? s.durationSeconds : 0));
}

/// mm:ss formatting shared by the manual builder and player.
String formatClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final m = (s ~/ 60).toString().padLeft(2, '0');
  final ss = (s % 60).toString().padLeft(2, '0');
  return '$m:$ss';
}
