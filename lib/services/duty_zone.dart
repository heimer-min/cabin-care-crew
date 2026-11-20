/// 듀티 코드와 담당 구역 (시연 브랜치, UI_SPEC 7.3)
/// 구역 = 열 범위(from–to) + 좌석 문자(seats, 비면 그 열 전체). 예: YAL = 28–42열 A·B·C·D
class DutyZone {
  const DutyZone({this.from, this.to, this.seats, this.duty});

  final int? from;
  final int? to;

  /// 좌석 문자 묶음 'ABCD' (null = 열 전체)
  final String? seats;

  /// 듀티 코드 'YAL' (null = 없음)
  final String? duty;

  static const none = DutyZone();

  bool get hasZone => from != null || to != null;

  /// 열·문자가 모두 맞으면 내 구역. 구역이 없으면 모든 좌석
  bool coversSeat(String seat) {
    if (!hasZone) return true;
    final row = rowOf(seat);
    if (from != null && row < from!) return false;
    if (to != null && row > to!) return false;
    final s = seats;
    return s == null || s.isEmpty || s.contains(letterOf(seat));
  }

  /// 구역이 있는 승무원만 좌석을 맡는다 (배치 현황 색칠용)
  bool owns(String seat) => hasZone && coversSeat(seat);

  /// 다른 구역과 겹치는지 (열이 겹치고 문자도 겹칠 때)
  bool overlaps(DutyZone o) {
    if (!hasZone || !o.hasZone) return false;
    final a1 = from ?? 1, a2 = to ?? 999, b1 = o.from ?? 1, b2 = o.to ?? 999;
    if (a1 > b2 || b1 > a2) return false;
    final x = seats, y = o.seats;
    if (x == null || x.isEmpty || y == null || y.isEmpty) return true;
    return x.split('').any(y.contains);
  }

  /// '28–42열 A–D' / '1–2열' / '20열~' / '전체 좌석'
  String get rangeLabel {
    if (!hasZone) return '전체 좌석';
    final rows = from != null && to != null ? '$from–$to열' : (from != null ? '$from열~' : '~$to열');
    final s = seats;
    return s == null || s.isEmpty ? rows : '$rows ${lettersLabel(s)}';
  }

  /// 'YAL · 28–42열 A–D' (듀티가 없으면 범위만)
  String get label => duty == null || duty!.isEmpty ? rangeLabel : '$duty · $rangeLabel';

  /// 'ABCD' → 'A–D', 'EFHJK' → 'E–K', 'A' → 'A'
  static String lettersLabel(String s) => s.length <= 1 ? s : '${s[0]}–${s[s.length - 1]}';

  static int rowOf(String seat) => int.tryParse(RegExp(r'^\d+').stringMatch(seat) ?? '') ?? 0;
  static String letterOf(String seat) => seat.isEmpty ? '' : seat.substring(seat.length - 1);

  /// 비교용
  String get signature => '$from|$to|$seats|$duty';

  @override
  bool operator ==(Object other) => other is DutyZone && other.signature == signature;

  @override
  int get hashCode => signature.hashCode;
}

/// 부사무장(AP)의 이코노미 지원: 일반석 요청이 접수됨으로 이만큼 지나면 AP 목록·알림에도 (UI_SPEC 7.3)
const backupMinutes = 3;

/// 전체 좌석 요청을 볼 수 있는 듀티 (객실 총괄·부사무장)
const overviewDuties = {'PURSER', 'AP'};
