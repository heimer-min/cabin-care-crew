import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

/// (시연 브랜치) 담당 구역 배치 현황의 좌석 배치도 — 실제 B777-300ER 좌석 배치도와 같게 (UI_SPEC 7.3)
/// 둥근 기수(조종석 창)·꼬리·날개, 문마다 EXIT, 화장실·갤리·아기 요람, 등급별 좌석 모양,
/// 프레스티지 가운데 묶음 엇갈림, 열 번호는 동체 왼쪽 바깥, 등급(F·C·Y)은 오른쪽 바깥 괄호.
/// 좌석(열·좌석 문자·빠진 좌석)은 cabin_core 의 demoCabin 을 그대로 쓰고, 좌석마다 담당 승무원 색을 칠한다.
/// 크기는 모두 동체 폭(b)에 대한 비율이라 화면 폭이 달라도 같은 모양.
class PlaneMap extends StatelessWidget {
  const PlaneMap({super.key, required this.colorOf, required this.active});

  /// 좌석의 담당 승무원 색 (없으면 null = 담당 없음)
  final Color? Function(String seat) colorOf;

  /// 좌석별 진행 중 요청 (점으로 표시)
  final Map<String, RequestStatus> active;

  static const noZone = Color(0xFFB8C2CC);
  static const _body = Color(0xFFF7F8FA), _bodyLine = Color(0xFFD9DEE5), _wingColor = Color(0xFFEDF0F4);
  static const _side = 30.0; // 동체 양옆 바깥 (왼쪽 열 번호, 오른쪽 등급 괄호, 날개)

  CabinSection get _f => demoCabin[0];
  CabinSection get _c => demoCabin[1];
  CabinSection get _y1 => demoCabin[2];
  CabinSection get _y2 => demoCabin[3];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.clamp(0.0, 460.0);
      final b = w - 2 * _side; // 동체 폭
      final g = _Geo(b);

      // 위에서 아래로 그릴 줄들. 높이를 미리 정해 두고 열 번호·괄호·날개 위치를 계산한다
      final items = <_Item>[];
      void add(double h, Widget wd, {int? row}) => items.add(_Item(h, wd, row));

      // 기수: 조종석 창 → 갤리(가운데 조금 오른쪽) → EXIT + 화장실
      add(b * 0.50, const SizedBox());
      add(b * 0.16, _fix(g, center: [_Fix.galley], centerDx: b * 0.09));
      add(b * 0.15, _fix(g, left: [_Fix.exit], center: [_Fix.lav], right: [_Fix.exit]));
      // 일등석 F
      add(b * 0.07, _letters(g, _f, g.suiteW, g.suiteGap));
      for (final r in _f.rows) {
        add(b * 0.27, _row(g, _f, r, g.suiteW, b * 0.22, g.suiteGap, _Kind.suite), row: r);
      }
      // 프레스티지 C 앞 (가운데 묶음이 조금 앞으로)
      add(b * 0.09, _bassinets(g, [0, 1, 2], midDy: -b * 0.05)); // 가운데 요람은 앞으로 당겨진 D E F 위
      add(b * 0.06, _letters(g, _c, g.cW, g.cGap, midDy: -b * 0.05));
      for (final r in _c.rows.where((r) => r <= 8)) {
        add(b * 0.21, _row(g, _c, r, g.cW, g.cH, g.cGap, _Kind.prestige, midDy: -b * 0.055), row: r);
      }
      add(b * 0.08, _fix(g, left: [_Fix.exit], right: [_Fix.exit]));
      add(b * 0.27, _fix(g, left: [_Fix.lavStack], center: [_Fix.galley], right: [_Fix.lavAccessible], centerDy: -b * 0.02));
      // 프레스티지 C 뒤 (가운데 묶음이 조금 뒤로)
      add(b * 0.06, _bassinets(g, [0, 1, 2]));
      add(b * 0.06, _letters(g, _c, g.cW, g.cGap, midDy: b * 0.05));
      for (final r in _c.rows.where((r) => r >= 9)) {
        add(b * 0.21, _row(g, _c, r, g.cW, g.cH, g.cGap, _Kind.prestige, midDy: b * 0.05), row: r);
      }
      add(b * 0.08, _fix(g, left: [_Fix.exit], right: [_Fix.exit]));
      // 일반석 Y 앞
      add(b * 0.07, _bassinets(g, [1]));
      add(b * 0.06, _letters(g, _y1, g.yS, g.yGap));
      for (final r in _y1.rows) {
        add(b * 0.10, _row(g, _y1, r, g.yS, g.yS, g.yGap, _Kind.economy), row: r);
      }
      add(b * 0.20, _fix(g, left: [_Fix.lav], center: [_Fix.galley], right: [_Fix.lav], centerDy: b * 0.05));
      add(b * 0.08, _fix(g, left: [_Fix.exit], right: [_Fix.exit]));
      // 일반석 Y 뒤 (가운데 묶음이 살짝 앞, 52·53열은 동체가 좁아져 양쪽이 안쪽으로)
      add(b * 0.07, _bassinets(g, [1], pair: true));
      add(b * 0.06, _letters(g, _y2, g.yS, g.yGap, midDy: b * 0.03));
      for (final r in _y2.rows) {
        final inward = r == 52 ? b * 0.012 : r == 53 ? b * 0.026 : 0.0;
        add(b * 0.10, _row(g, _y2, r, g.yS, g.yS, g.yGap, _Kind.economy, midDy: -b * 0.018, inward: inward), row: r);
      }
      add(b * 0.12, _fix(g, left: [_Fix.exit], center: [_Fix.lav], right: [_Fix.exit]));
      add(b * 0.24, _fix(g, left: [_Fix.lavTall], center: [_Fix.galley], right: [_Fix.lavTall], centerDy: b * 0.03, sidePad: b * 0.12));
      add(b * 0.16, const SizedBox());

      // 각 줄의 위치
      final rowY = <int, (double, double)>{};
      double y = 0;
      for (final it in items) {
        if (it.row != null) rowY[it.row!] = (y, it.h);
        y += it.h;
      }
      final total = y + 3; // 동체 테두리(1.2px) 위아래
      double top(int r) => rowY[r]!.$1;
      double bottom(int r) => rowY[r]!.$1 + rowY[r]!.$2;

      return Center(
        child: SizedBox(
          width: w,
          height: total,
          child: Stack(clipBehavior: Clip.none, children: [
            // 날개: 대략 12열 ~ 35열 옆
            Positioned(
              left: 0,
              right: 0,
              top: top(12),
              height: bottom(35) - top(12),
              child: CustomPaint(painter: _WingPainter(side: _side, color: _wingColor, line: _bodyLine)),
            ),
            // 동체
            Positioned(
              left: _side,
              width: b,
              top: 0,
              height: total,
              child: Container(
                decoration: BoxDecoration(
                  color: _body,
                  border: Border.all(color: _bodyLine, width: 1.2),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.elliptical(b / 2, b * 0.78),
                    bottom: Radius.elliptical(b / 2, b * 0.32),
                  ),
                ),
                child: Stack(children: [
                  Positioned(left: 0, right: 0, top: b * 0.13, height: b * 0.2, child: const CustomPaint(painter: _CockpitPainter())),
                  Column(children: [for (final it in items) SizedBox(height: it.h, child: it.w)]),
                ]),
              ),
            ),
            // 열 번호 (동체 왼쪽 바깥)
            for (final e in rowY.entries)
              Positioned(
                left: 0,
                width: _side - 4,
                top: e.value.$1,
                height: e.value.$2,
                child: Center(
                  child: Text('${e.key}',
                      style: TextStyle(fontSize: (b * 0.04).clamp(9.0, 12.0), fontWeight: FontWeight.w600, color: const Color(0xFF333B44))),
                ),
              ),
            // 등급 괄호 (동체 오른쪽 바깥)
            for (final (code, from, to) in const [('F', 1, 2), ('C', 7, 15), ('Y', 28, 53)])
              Positioned(
                left: _side + b + 4,
                width: _side - 4,
                top: top(from) - b * 0.04,
                height: bottom(to) - top(from) + b * 0.04,
                child: CustomPaint(painter: _BracketPainter(code: code, size: (b * 0.055).clamp(11.0, 16.0))),
              ),
          ]),
        ),
      );
    });
  }

  // ---------- 줄 하나씩 ----------
  /// 통로로 나뉜 묶음을 양 끝·가운데로 벌려 놓는다. 가운데 묶음은 위아래로 엇갈릴 수 있음(midDy)
  Widget _line(_Geo g, CabinSection sec, double seatW, double gap, Widget Function(String letter) cell, {double midDy = 0, double inward = 0}) {
    final blocks = sec.blocks;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: g.b * 0.05),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var bi = 0; bi < blocks.length; bi++)
          Transform.translate(
            offset: Offset(
              bi == 0 ? inward : (bi == blocks.length - 1 ? -inward : 0),
              bi == 1 && blocks.length == 3 ? midDy : 0,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < blocks[bi].length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                SizedBox(width: seatW, child: cell(blocks[bi][i])),
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _letters(_Geo g, CabinSection sec, double seatW, double gap, {double midDy = 0}) => Align(
        alignment: Alignment.bottomCenter,
        child: _line(
          g,
          sec,
          seatW,
          gap,
          (l) => Text(l,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: (g.b * 0.045).clamp(9.0, 13.0), fontWeight: FontWeight.w800, color: const Color(0xFF1F2933))),
          midDy: midDy,
        ),
      );

  Widget _row(_Geo g, CabinSection sec, int row, double seatW, double seatH, double gap, _Kind kind, {double midDy = 0, double inward = 0}) {
    // 일등석 칸막이는 좌석이 쓰는 통로의 반대쪽: A·D는 왼쪽 통로, E·J는 오른쪽 통로 (실제 배치도)
    bool frameLeftOf(String l) {
      final bi = sec.blocks.indexWhere((bl) => bl.contains(l));
      if (bi == 0) return true; // 창가 왼쪽 → 통로는 오른쪽
      if (bi == sec.blocks.length - 1) return false;
      final blk = sec.blocks[bi];
      return blk.indexOf(l) >= blk.length / 2; // 가운데 묶음: 왼쪽 절반은 왼쪽 통로를 써서 칸막이가 오른쪽
    }

    return Center(
      child: _line(g, sec, seatW, gap, (l) {
        if (!sec.hasSeat(row, l)) return SizedBox(height: seatH); // 실제로 없는 좌석
        final id = '$row$l';
        return _Seat(width: seatW, height: seatH, kind: kind, color: colorOf(id), status: active[id], frameLeft: frameLeftOf(l));
      }, midDy: midDy, inward: inward),
    );
  }

  /// 아기 요람 표시: 묶음 위치(0 왼쪽 · 1 가운데 · 2 오른쪽)마다 하나 (pair면 가운데에 둘)
  Widget _bassinets(_Geo g, List<int> at, {bool pair = false, double midDy = 0}) {
    final mark = SizedBox(width: g.b * 0.05, height: g.b * 0.045, child: const CustomPaint(painter: _BassinetPainter()));
    Widget slot(int i) {
      if (!at.contains(i)) return SizedBox(width: g.b * 0.05);
      if (pair && i == 1) return Row(mainAxisSize: MainAxisSize.min, children: [mark, SizedBox(width: g.b * 0.03), mark]);
      return i == 1 && midDy != 0 ? Transform.translate(offset: Offset(0, midDy), child: mark) : mark;
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: g.b * 0.15),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [slot(0), slot(1), slot(2)]),
      ),
    );
  }

  Widget _fix(_Geo g,
      {List<_Fix> left = const [], List<_Fix> center = const [], List<_Fix> right = const [], double centerDx = 0, double centerDy = 0, double? sidePad}) {
    Widget group(List<_Fix> fs) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < fs.length; i++) ...[if (i > 0) SizedBox(width: g.b * 0.01), _FixBox(fs[i], g.b)],
        ]);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sidePad ?? g.b * 0.04),
      child: Stack(alignment: Alignment.center, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [group(left), group(right)]),
        if (center.isNotEmpty) Transform.translate(offset: Offset(centerDx, centerDy), child: group(center)),
      ]),
    );
  }
}

class _Item {
  const _Item(this.h, this.w, this.row);
  final double h;
  final Widget w;
  final int? row;
}

/// 동체 폭에 대한 좌석 크기들
class _Geo {
  _Geo(this.b);
  final double b;
  double get suiteW => b * 0.13;
  double get suiteGap => b * 0.018; // 가운데 D·E 사이 이중 칸막이
  double get cW => b * 0.105;
  double get cH => b * 0.10;
  double get cGap => b * 0.007;
  double get yS => b * 0.074;
  double get yGap => b * 0.012;
}

enum _Kind { suite, prestige, economy }

enum _Fix { lav, lavStack, lavTall, lavAccessible, galley, exit }

/// 화장실·갤리(회색 칸 + 아이콘), EXIT(빨간 표)
class _FixBox extends StatelessWidget {
  const _FixBox(this.kind, this.b);
  final _Fix kind;
  final double b;

  @override
  Widget build(BuildContext context) {
    const ic = Color(0xFF5E6873), bg = Color(0xFFE2E6EB);
    final icon = (b * 0.055).clamp(11.0, 18.0);
    Widget cell(double w, double h, List<IconData> icons) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(b * 0.015)),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [for (final i in icons) Icon(i, size: icon, color: ic)]),
        );
    return switch (kind) {
      _Fix.exit => Container(
          padding: EdgeInsets.symmetric(horizontal: b * 0.022, vertical: b * 0.006),
          color: const Color(0xFFE0161E),
          child: Text('EXIT',
              style: TextStyle(color: Colors.white, fontSize: (b * 0.034).clamp(8.0, 11.0), fontWeight: FontWeight.w800, letterSpacing: 0.8)),
        ),
      _Fix.lav => cell(b * 0.17, b * 0.12, const [Icons.wc_rounded]),
      _Fix.lavTall => cell(b * 0.11, b * 0.17, const [Icons.wc_rounded]),
      _Fix.lavAccessible => cell(b * 0.19, b * 0.15, const [Icons.wc_rounded, Icons.accessible_rounded]),
      _Fix.lavStack => Column(mainAxisSize: MainAxisSize.min, children: [
          cell(b * 0.19, b * 0.115, const [Icons.wc_rounded]),
          SizedBox(height: b * 0.012),
          cell(b * 0.19, b * 0.115, const [Icons.wc_rounded]),
        ]),
      _Fix.galley => cell(b * 0.17, b * 0.16, const [Icons.restaurant_rounded]),
    };
  }
}

/// 조종석 창 네 개
class _CockpitPainter extends CustomPainter {
  const _CockpitPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFFDDE2E8);
    final cx = s.width / 2, h = s.height;
    // 가운데 두 장(크게) + 바깥 두 장(작게, 아래로)
    for (final side in [-1.0, 1.0]) {
      final inner = Path()
        ..moveTo(cx + side * s.width * 0.012, h * 0.10)
        ..lineTo(cx + side * s.width * 0.11, h * 0.35)
        ..lineTo(cx + side * s.width * 0.11, h * 0.62)
        ..lineTo(cx + side * s.width * 0.012, h * 0.38)
        ..close();
      final outer = Path()
        ..moveTo(cx + side * s.width * 0.135, h * 0.42)
        ..lineTo(cx + side * s.width * 0.20, h * 0.62)
        ..lineTo(cx + side * s.width * 0.20, h * 0.86)
        ..lineTo(cx + side * s.width * 0.135, h * 0.68)
        ..close();
      canvas.drawPath(inner, p);
      canvas.drawPath(outer, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 아기 요람 (작은 검은 요람)
class _BassinetPainter extends CustomPainter {
  const _BassinetPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFF15191E);
    final w = s.width, h = s.height;
    canvas.drawRRect(RRect.fromLTRBR(0, h * 0.58, w, h, Radius.circular(h * 0.12)), p); // 바닥
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.08, h * 0.52)
        ..lineTo(w * 0.08, h * 0.12)
        ..arcToPoint(Offset(w * 0.58, h * 0.52), radius: Radius.circular(w * 0.5))
        ..close(),
      p,
    ); // 덮개
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 날개: 동체 옆에서 뒤로 젖혀진 사다리꼴 + 플랩 선 (양쪽)
class _WingPainter extends CustomPainter {
  const _WingPainter({required this.side, required this.color, required this.line});
  final double side;
  final Color color, line;

  @override
  void paint(Canvas canvas, Size s) {
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke;
    for (final left in [true, false]) {
      final edge = left ? side + 1 : s.width - side - 1, tip = left ? -side * 0.6 : s.width + side * 0.6;
      final path = Path()
        ..moveTo(edge, 0)
        ..lineTo(tip, s.height * 0.62)
        ..lineTo(tip, s.height * 0.70)
        ..lineTo(edge, s.height * 0.86)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
      canvas.drawLine(Offset(edge, s.height * 0.80), Offset((edge + tip) / 2, s.height * 0.75), stroke); // 뒷전 플랩 선
    }
  }

  @override
  bool shouldRepaint(covariant _WingPainter old) => old.side != side || old.color != color;
}

/// 등급 괄호: 세로 선 + 위아래 짧은 가로 선 + 가운데 등급 글자
class _BracketPainter extends CustomPainter {
  const _BracketPainter({required this.code, required this.size});
  final String code;
  final double size;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFF6B7480)
      ..strokeWidth = 1;
    const x = 4.0;
    canvas.drawLine(Offset.zero, const Offset(x, 0), p);
    canvas.drawLine(const Offset(x, 0), Offset(x, s.height), p);
    canvas.drawLine(Offset(0, s.height), Offset(x, s.height), p);
    final tp = TextPainter(
      text: TextSpan(text: code, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: const Color(0xFF1F2933))),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x + 5, s.height / 2 - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _BracketPainter old) => old.code != code || old.size != size;
}

/// 좌석 하나: 담당 승무원 색, 진행 중 요청이면 오른쪽 위에 점
class _Seat extends StatelessWidget {
  const _Seat({required this.width, required this.height, required this.kind, required this.color, required this.status, this.frameLeft = true});

  final double width, height;
  final _Kind kind;
  final Color? color;
  final RequestStatus? status;
  final bool frameLeft; // 일등석 칸막이 세로 선이 왼쪽인지 (객실 왼쪽 절반 좌석)

  @override
  Widget build(BuildContext context) {
    final c = color ?? PlaneMap.noZone;
    final dot = (width < height ? width : height) * (kind == _Kind.economy ? 0.42 : 0.30);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: CustomPaint(painter: _SeatPainter(kind: kind, color: c, assigned: color != null, frameLeft: frameLeft))),
        if (status != null)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(color: status!.color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
            ),
          ),
      ]),
    );
  }
}

class _SeatPainter extends CustomPainter {
  const _SeatPainter({required this.kind, required this.color, required this.assigned, required this.frameLeft});
  final _Kind kind;
  final Color color;
  final bool assigned, frameLeft;

  @override
  void paint(Canvas canvas, Size s) {
    final fill = Paint()..color = color.withValues(alpha: assigned ? (kind == _Kind.economy ? 0.30 : 0.80) : 0.25);
    final line = Paint()
      ..color = assigned ? Color.lerp(color, Colors.black, 0.25)! : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = kind == _Kind.economy ? 1.1 : 1.2;
    switch (kind) {
      case _Kind.economy:
        final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * 0.16));
        canvas.drawRRect(r, fill);
        canvas.drawRRect(r.deflate(0.5), line);
      case _Kind.prestige:
        _chair(canvas, Offset.zero & s, fill, line);
      case _Kind.suite:
        // 칸막이: 위 선 + 바깥쪽 세로 선, 위쪽 가운데 화면 막대
        final frame = Paint()
          ..color = const Color(0xFF7D8793)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1;
        final x0 = s.width * 0.03, x1 = s.width * 0.97, y0 = s.height * 0.04, y1 = s.height * 0.94, rr = s.width * 0.14;
        final fp = Path();
        if (frameLeft) {
          fp
            ..moveTo(x1, y0)
            ..lineTo(x0 + rr, y0)
            ..quadraticBezierTo(x0, y0, x0, y0 + rr)
            ..lineTo(x0, y1);
        } else {
          fp
            ..moveTo(x0, y0)
            ..lineTo(x1 - rr, y0)
            ..quadraticBezierTo(x1, y0, x1, y0 + rr)
            ..lineTo(x1, y1);
        }
        canvas.drawPath(fp, frame);
        canvas.drawRRect(
          RRect.fromLTRBR(s.width * 0.32, s.height * 0.10, s.width * 0.68, s.height * 0.16, Radius.circular(s.height * 0.03)),
          Paint()..color = const Color(0xFF7D8793),
        );
        _chair(canvas, Rect.fromLTWH(s.width * 0.16, s.height * 0.24, s.width * 0.68, s.height * 0.70), fill, line);
    }
  }

  /// 위에서 본 안락의자: 등받이(위) + 방석 + 양쪽 팔걸이
  void _chair(Canvas canvas, Rect r, Paint fill, Paint line) {
    final w = r.width, h = r.height;
    final back = RRect.fromLTRBR(r.left + w * 0.12, r.top, r.right - w * 0.12, r.top + h * 0.62, Radius.circular(w * 0.22));
    final seat = RRect.fromLTRBR(r.left + w * 0.16, r.top + h * 0.40, r.right - w * 0.16, r.bottom, Radius.circular(w * 0.16));
    final armL = RRect.fromLTRBR(r.left, r.top + h * 0.38, r.left + w * 0.2, r.bottom - h * 0.02, Radius.circular(w * 0.1));
    final armR = RRect.fromLTRBR(r.right - w * 0.2, r.top + h * 0.38, r.right, r.bottom - h * 0.02, Radius.circular(w * 0.1));
    for (final p in [back, armL, armR, seat]) {
      canvas.drawRRect(p, fill);
      canvas.drawRRect(p, line);
    }
  }

  @override
  bool shouldRepaint(covariant _SeatPainter old) => old.kind != kind || old.color != color || old.assigned != assigned || old.frameLeft != frameLeft;
}
