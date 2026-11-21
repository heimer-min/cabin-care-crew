import 'dart:math' as math;

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../services/ai_client.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import '../widgets/my_requests.dart';
import 'ai_chat_screen.dart';

const _maxLines = 10;

/// 기내 서비스 요청 — 승객 웹과 같은 담기 흐름, 좌석은 티켓 좌석으로 고정 (UI_SPEC 4.6.2)
class ServiceScreen extends StatefulWidget {
  const ServiceScreen({super.key, required this.repo, required this.booking});
  final PassengerRepository repo;
  final Booking booking;

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  final List<RequestLine> _cart = [];

  /// AI 기내 도우미 (스위치 FEATURE_AI_CHAT). null = 확인 중, false = 쓸 수 없음
  late final AiClient? _ai = Flags.aiChat ? AiClient(widget.repo.client) : null;
  bool? _aiOk;

  /// 품절·제공 중단 (서비스 화면을 열 때와 보내기에서 돌아올 때 새로 받음)
  Unavailable _off = Unavailable.none;
  Future<void> _loadOff() async {
    final off = await widget.repo.unavailable();
    if (mounted) setState(() => _off = off);
  }

  @override
  void initState() {
    super.initState();
    _loadOff();
    // (시연 브랜치) 좌석 QR도 회원과 같이 /health로 켬 — 서버가 기체·좌석으로 받음 (UI_SPEC 7.5)
    _ai?.available().then((ok) {
      if (mounted) setState(() => _aiOk = ok);
    });
  }

  Future<void> _openAi(BuildContext from) async {
    final sent = await pushExpand<bool>(from, AiChatScreen(repo: widget.repo, ai: _ai!, booking: widget.booking), radius: 16);
    if (sent == true && mounted) Navigator.of(context).pop(true);
  }

  /// 서비스 하나를 고르는 시트. 고른 대로 그 서비스의 줄을 교체한다(다시 열면 담은 값이 채워짐)
  Future<void> _pick(ServiceCategory c) async {
    final result = await showModalBottomSheet<List<RequestLine>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PickSheet(category: c, current: _cart.where((l) => l.category == c.id).toList(), off: _off),
    );
    if (result == null || !mounted) return;
    final others = _cart.where((l) => l.category != c.id).toList();
    if (others.length + result.length > _maxLines) {
      toast(context, L.t('aCartFull'));
      return;
    }
    final at = _cart.indexWhere((l) => l.category == c.id);
    setState(() {
      final pos = at < 0 ? others.length : at;
      _cart
        ..clear()
        ..addAll([...others.take(pos), ...result, ...others.skip(pos)]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroHeader(
            leading: const BackButton(color: AppPalette.onHero),
            title: L.t('svcTitle'),
            subtitle: L.t('svcSub', {'flight': b.flight?.flightNo ?? '', 'seat': b.seat}),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MyRequestsPanel(repo: widget.repo, booking: b), // (시연 브랜치) 내 요청·처리 단계 (UI_SPEC 7.5)
              if (_ai != null) ...[_aiEntry(), const SizedBox(height: 14)],
              if (_cart.isNotEmpty) ...[_cartBox(), const SizedBox(height: 14)],
              _tiles(),
              const SizedBox(height: 16),
              _emergencyAlert(),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _emergencyAlert() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFFF8E9), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(L.t('emergencyTitle'), style: const TextStyle(color: Color(0xFF735626), fontSize: 12.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(L.t('emergencyBody'), style: const TextStyle(color: Color(0xFF735626), fontSize: 12.5, height: 1.6)),
        ]),
      );

  /// 💬 AI에게 말로 요청하기 (쓸 수 없으면 흐리게 + 안내, 나머지 화면은 그대로)
  Widget _aiEntry() {
    final ok = _aiOk == true;
    return Opacity(
      opacity: ok ? 1 : 0.55,
      child: Builder(builder: (c) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: ok ? () => _openAi(c) : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.navy, width: 1.5)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(L.t('aiEntry'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 3),
                  Text(
                    _aiOk == false ? L.t('aiOff') : L.t('aiEntrySub'),
                    style: TextStyle(fontSize: 12, color: _aiOk == false ? const Color(0xFFB71C1C) : Colors.black54),
                  ),
                ]),
              ),
              if (_aiOk == null)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                const Icon(Icons.chevron_right_rounded, color: Colors.black38),
            ]),
          ),
        ),
      )),
    );
  }

  Widget _cartBox() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppColors.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('MY LIST', style: TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
          const SizedBox(height: 2),
          Text(L.t('cartHead', {'n': _cart.length}), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy)),
          for (var i = 0; i < _cart.length; i++) LineRow(line: _cart[i], onRemove: () => setState(() => _cart.removeAt(i))),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              final sent = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => ReviewScreen(repo: widget.repo, booking: widget.booking, lines: _cart)),
              );
              if (sent == true && mounted) Navigator.of(context).pop(true);
              if (sent != true) _loadOff(); // 품절로 거절됐을 수 있음
            },
            child: Text(L.t('cartGo')),
          ),
        ]),
      );

  Widget _tiles() {
    Widget tile(ServiceCategory c, {bool wide = false}) {
      final n = _cart.where((l) => l.category == c.id).fold(0, (a, l) => a + l.quantity);
      final (name, sub) = L.svc(c.id);
      final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1C2D40))),
        const SizedBox(height: 4),
        Text(sub, style: const TextStyle(fontSize: 11, color: Color(0xFF66788B), height: 1.4)),
      ]);
      return Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            _pick(c);
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 14, 13, 14),
            constraints: BoxConstraints(minHeight: wide ? 0 : 118),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line)),
            child: Stack(children: [
              wide
                  ? Row(children: [Text(c.emoji, style: const TextStyle(fontSize: 29)), const SizedBox(width: 12), Expanded(child: text)])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.emoji, style: const TextStyle(fontSize: 29)),
                      const SizedBox(height: 10),
                      text,
                    ]),
              if (n > 0)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(12)),
                    alignment: Alignment.center,
                    child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    final cats = serviceCatalog;
    final rows = <Widget>[];
    for (var i = 0; i + 1 < cats.length; i += 2) {
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: tile(cats[i])),
        const SizedBox(width: 10),
        Expanded(child: tile(cats[i + 1])),
      ]));
      rows.add(const SizedBox(height: 10));
    }
    // 홀수면 마지막 타일은 한 줄 전체·가로 배치 (승객 웹과 같음)
    if (cats.length.isOdd) rows.add(tile(cats.last, wide: true));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// 담은 요청 한 줄: ☕ 음료 및 다과 · 커피 ×2 (+ ↳ 메뉴) + 빼기
class LineRow extends StatelessWidget {
  const LineRow({super.key, required this.line, this.onRemove});
  final RequestLine line;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${line.emoji} ${L.svc(line.category).$1} · ${L.item(line.item)}${line.quantity > 1 ? ' ×${line.quantity}' : ''}',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              if (line.meal != null) Text('↳ ${L.mealText(line.meal)}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
          if (onRemove != null)
            TextButton(
              onPressed: onRemove,
              child: Text(L.t('remove'), style: const TextStyle(color: Colors.black54, decoration: TextDecoration.underline)),
            ),
        ]),
      );
}

/// 서비스 하나의 항목 고르기 (음료·편의용품: 항목별 수량 / 문의: 여러 개 선택 / 기내식: 메뉴도)
class _PickSheet extends StatefulWidget {
  const _PickSheet({required this.category, required this.current, this.off = Unavailable.none});
  final ServiceCategory category;
  final List<RequestLine> current;
  final Unavailable off; // 품절·제공 중단 (고를 수 없음)

  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  late final Map<String, int> _picks = {for (final l in widget.current) l.item: l.quantity};
  late Meal? _meal = () {
    final v = widget.current.where((l) => l.meal != null).map((l) => l.meal).firstOrNull;
    final m = mealCatalog.where((m) => m.serverValue == v).firstOrNull;
    return m != null && widget.off.meal(m.serverValue) ? null : m; // 그 사이 제공 중단된 메뉴는 풀어 둠
  }();

  bool _soldOut(String x) => c.hasQty && widget.off.item(c.id, x);

  /// 시트 안에서 보이는 안내 (하단 알림은 시트에 가려져 보이지 않으므로)
  String? _error;

  ServiceCategory get c => widget.category;

  void _done() {
    final chosen = c.items.where((x) => (_picks[x] ?? 0) > 0 && !_soldOut(x)).toList();
    if (chosen.isEmpty && widget.current.isEmpty) {
      setState(() => _error = 'aOpt');
      return;
    }
    if (c.id == 'meal' && chosen.isNotEmpty && _meal == null) {
      setState(() => _error = 'aMeal');
      return;
    }
    Navigator.of(context).pop([
      for (final x in chosen)
        RequestLine(
          category: c.id,
          categoryLabel: c.label,
          item: x,
          quantity: c.hasQty ? _picks[x]! : 1,
          meal: c.id == 'meal' ? _meal!.serverValue : null,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L.lang,
        builder: (context, _, _) {
          final (name, _) = L.svc(c.id);
          final safeBottom = math.max(MediaQuery.paddingOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom);
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 0, 18, 8), children: [
                  Text('${c.emoji} $name', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 4),
                  Text(L.t(c.hasQty ? 'pickQty' : 'pickMulti'), style: const TextStyle(fontSize: 13, color: Color(0xFF68798B), height: 1.6)),
                  if (c.id == 'meal') ..._meals(),
                  const SizedBox(height: 12),
                  for (final x in c.items) c.hasQty ? _qtyRow(x) : _toggle(x),
                ]),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                  child: Text('⚠️ ${L.t(_error!)}', style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 16 + safeBottom),
                child: FilledButton(onPressed: _done, child: Text(L.t('add'))),
              ),
            ]),
          );
        },
      );

  Widget _qtyRow(String x) {
    if (_soldOut(x)) return _soldOutRow(x);
    final n = _picks[x] ?? 0;
    void set(int v) {
      HapticFeedback.selectionClick();
      setState(() {
        _picks[x] = v.clamp(0, 10);
        _error = null;
      });
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: n > 0 ? AppPalette.selectedBg : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: n > 0 ? AppPalette.selectedLine : const Color(0xFFD1DCE7), width: n > 0 ? 2 : 1),
      ),
      child: Row(children: [
        Expanded(
          child: InkWell(
            onTap: n == 0 ? () => set(1) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Text(L.item(x), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
        _round('−', n > 0 ? () => set(n - 1) : null),
        SizedBox(width: 30, child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800))),
        _round('+', n < 10 ? () => set(n + 1) : null),
        const SizedBox(width: 6),
      ]),
    );
  }

  /// 품절 줄: 흐리게 + '품절' 알약, 누를 수 없음 (UI_SPEC 6.12)
  Widget _soldOutRow(String x) => Opacity(
        opacity: 0.5,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFD1DCE7))),
          child: Row(children: [
            Expanded(child: Text(L.item(x), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFEEF1F4), borderRadius: BorderRadius.circular(20)),
              child: Text(L.t('soldOutItem'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF68798B))),
            ),
          ]),
        ),
      );

  Widget _round(String t, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.all(3),
        child: SizedBox(
          width: 40,
          height: 40,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(40, 40), backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text(t, style: const TextStyle(fontSize: 20)),
          ),
        ),
      );

  Widget _toggle(String x) {
    final on = (_picks[x] ?? 0) > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          setState(() {
            _picks[x] = on ? 0 : 1;
            _error = null;
          });
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: on ? AppPalette.selectedBg : Colors.white,
          side: BorderSide(color: on ? AppPalette.selectedLine : const Color(0xFFD1DCE7), width: on ? 2 : 1),
          foregroundColor: const Color(0xFF1C2D40),
        ),
        child: Text('${on ? '✓ ' : ''}${L.item(x)}', style: TextStyle(fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
      ),
    );
  }

  /// 기내식 메뉴 사진 카드 (가로 스크롤, 누르면 선택, ⓘ 요리 소개·재료)
  List<Widget> _meals() => [
        const SizedBox(height: 12),
        Text(L.t('mealPickTitle'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF17365D))),
        const SizedBox(height: 8),
        SizedBox(
          height: 206,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: mealCatalog.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final m = mealCatalog[i];
              final mt = m.textFor(L.lang.value);
              final sel = _meal?.index == m.index;
              final off = widget.off.meal(m.serverValue);
              return Container(
                width: 150,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: sel ? AppPalette.selectedLine : const Color(0xFFDBE4ED), width: sel ? 2.5 : 1.5),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: InkWell(
                      onTap: off
                          ? null
                          : () => setState(() {
                                _meal = m;
                                _error = null;
                              }),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Stack(children: [
                          Image.asset(m.image, package: 'cabin_core', height: 98, width: 150, fit: BoxFit.cover),
                          if (sel)
                            const Positioned(right: 6, top: 6, child: Icon(Icons.check_circle_rounded, color: Color(0xFF17365D))),
                          if (off)
                            Positioned.fill(
                              child: Container(
                                color: const Color(0xB3EEF1F4),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.all(6),
                                child: Text(L.t('mealOff'), textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF3B4B5C))),
                              ),
                            ),
                        ]),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(9, 7, 9, 0),
                          child: Text('${mt.course} · ${mt.kind}',
                              style: const TextStyle(fontSize: 10, color: Color(0xFF315C86))),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(9, 3, 9, 0),
                          child: Text(mt.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.35)),
                        ),
                      ]),
                    ),
                  ),
                  InkWell(
                    onTap: () => _info(m),
                    child: Container(
                      color: const Color(0xFFF6F9FC),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      alignment: Alignment.center,
                      child: Text(L.t('mealInfo'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF315C86))),
                    ),
                  ),
                ]),
              );
            },
          ),
        ),
      ];

  void _info(Meal m) {
    final mt = m.textFor(L.lang.value);
    Widget chips(List<String> xs, {bool warn = false}) => Wrap(spacing: 6, runSpacing: 6, children: [
          for (final x in xs)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: warn ? const Color(0xFFFFF4DC) : const Color(0xFFEEF3F8), borderRadius: BorderRadius.circular(20)),
              child: Text(x, style: TextStyle(fontSize: 12, color: warn ? const Color(0xFF8A6116) : const Color(0xFF2C3E50), fontWeight: warn ? FontWeight.w700 : FontWeight.w400)),
            ),
        ]);
    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
          child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.blue)),
        );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (s) {
        final safeBottom = math.max(MediaQuery.paddingOf(s).bottom, MediaQuery.viewPaddingOf(s).bottom);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(s).height * 0.88),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            Image.asset(m.image, package: 'cabin_core', height: 200, fit: BoxFit.cover),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 18 + safeBottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(mt.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.4)),
                if (!L.ko) Text(m.name, style: const TextStyle(fontSize: 12, color: Color(0xFF68798B))),
                label(L.t('sheetAbout')),
                Text(mt.about, style: const TextStyle(fontSize: 13, height: 1.75, color: Color(0xFF34475A))),
                label(L.t('sheetIng')),
                chips(mt.ingredients),
                label(L.t('sheetAll')),
                chips(mt.allergens, warn: true),
                const SizedBox(height: 14),
                Text(L.t('sheetNote'), style: const TextStyle(fontSize: 11, color: Color(0xFF68798B), height: 1.6)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _meal = m;
                      _error = null;
                    });
                    Navigator.pop(s);
                  },
                  child: Text(L.t('sheetPick')),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => Navigator.pop(s), child: Text(L.t('close'))),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// 요청 내용 확인 → 보내기 (담기 화면과 AI 도우미의 요청 카드가 함께 씀)
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.repo, required this.booking, required this.lines});
  final PassengerRepository repo;
  final Booking booking;
  final List<RequestLine> lines;

  @override
  State<ReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends State<ReviewScreen> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await widget.repo.sendRequest(widget.booking, widget.lines, _note.text);
      if (mounted) Navigator.of(context).pop(true);
    } on ItemUnavailable catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final meal = mealCatalog.where((m) => m.serverValue == e.name).firstOrNull;
      toast(context, L.t('eUnavailable', {'x': meal != null ? meal.textFor(L.lang.value).name : L.item(e.name)}));
      Navigator.of(context).pop(false); // 서비스 화면으로 돌아가 목록을 새로 받음
    } on RequestError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, L.t(e == RequestError.noFlight ? 'eGone' : 'eSend'));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, L.t('eSend'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking, f = b.flight;
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroHeader(leading: const BackButton(color: AppPalette.onHero), title: L.t('reviewTitle')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFF6F9FC), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${L.t('flightNo')}: ${f?.flightNo ?? ''}${f == null ? '' : ' (${L.date(f.flightDate)})'}', style: const TextStyle(fontSize: 14, height: 1.9)),
                  Text('${L.t('seat')}: ${b.seat}', style: const TextStyle(fontSize: 14, height: 1.9)),
                  Text(L.t('items'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.9)),
                  for (final l in widget.lines) LineRow(line: l),
                ]),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _note,
                maxLength: 300,
                maxLines: 3,
                decoration: InputDecoration(labelText: L.t('note'), hintText: L.t('notePh'), border: const OutlineInputBorder(), filled: true, fillColor: Colors.white),
              ),
              if (!L.ko) Text(L.t('noteWarn'), style: const TextStyle(fontSize: 11, color: Color(0xFF68798B))),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFFFF8E9), borderRadius: BorderRadius.circular(12)),
                child: Text(L.t('sendNote'), style: const TextStyle(color: Color(0xFF735626), fontSize: 12.5)),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _send, child: Text(L.t(_busy ? 'sending' : 'send'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
