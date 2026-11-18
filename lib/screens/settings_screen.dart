import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:cabin_core/cabin_core.dart';
import '../services/assignment.dart';
import '../services/request_repository.dart' show CrewMember, FlightBusy;
import '../state/request_store.dart';
import '../widgets/connection_badge.dart';
import 'seat_map_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final RequestStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _flight = TextEditingController(text: widget.store.flight);
  late final _tail = TextEditingController(text: widget.store.tailNo);
  late final _name = TextEditingController(text: widget.store.crewName);
  late final _zoneFrom = TextEditingController(text: widget.store.zoneFrom?.toString() ?? '');
  late final _zoneTo = TextEditingController(text: widget.store.zoneTo?.toString() ?? '');
  late DateTime _date = widget.store.flightDate;
  bool _flightBusy = false; // 비행 시작·종료 처리 중

  @override
  void dispose() {
    _flight.dispose();
    _tail.dispose();
    _name.dispose();
    _zoneFrom.dispose();
    _zoneTo.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final store = widget.store;
    // 배정 모드: 운항편·구역은 운영 페이지가 정하므로 저장할 것이 없음
    if (store.assignedMode) {
      Navigator.of(context).pop();
      return;
    }
    if (!await _zoneOk()) return;
    await store.setCrewName(_name.text);
    await store.setZone(_row(_zoneFrom.text), _row(_zoneTo.text));
    await store.changeFlight(_flight.text, date: _date, tail: _tail.text);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('로그아웃할까요?'),
        content: const Text('다시 로그인해야 요청을 처리할 수 있습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('로그아웃')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).pop(); // 설정을 닫으면 앱이 로그인 화면으로 바뀐다
    await widget.store.signOut();
  }

  /// 입력한 기체·편명·출발일로 비행 시작 (같은 운항편이 이미 시작돼 있으면 합류)
  Future<void> _start() async {
    final store = widget.store;
    if (!store.assignedMode && (RequestStore.cleanFlightNo(_flight.text).length < 2 || RequestStore.cleanTailNo(_tail.text).length < 2)) {
      _toast('기체 번호와 편명을 입력해 주세요. 예: HL8250, KE901');
      return;
    }
    setState(() => _flightBusy = true);
    if (!store.assignedMode) await store.changeFlight(_flight.text, date: _date, tail: _tail.text);
    String? error;
    try {
      error = await store.startFlight();
    } on FlightBusy catch (busy) {
      // 이 기체에서 다른 운항편이 운항 중 → 확인 후 그 비행을 종료하고 시작
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('기체가 다른 비행에 연결돼 있습니다'),
          content: Text('${store.tailNo}은(는) 지금 ${busy.currentId} 운항 중입니다.\n그 비행을 종료하고 ${store.flightUid}을(를) 시작할까요?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('종료하고 시작')),
          ],
        ),
      );
      error = ok == true ? await store.startFlight(replace: true) : '비행을 시작하지 않았습니다.';
    }
    if (!mounted) return;
    setState(() => _flightBusy = false);
    if (error == null) HapticFeedback.lightImpact();
    _toast(error ?? '${store.flightUid} 비행을 시작했습니다. 이제 승객 요청을 받을 수 있습니다.');
  }

  Future<void> _end() async {
    final store = widget.store;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('비행을 종료할까요?'),
        content: Text('${store.flightUid} 비행을 종료하면 승객이 더 이상 요청을 보낼 수 없습니다.\n받은 요청 목록은 그대로 남습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('비행 종료')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _flightBusy = true);
    final error = await store.endFlight();
    if (!mounted) return;
    setState(() => _flightBusy = false);
    if (error == null) HapticFeedback.lightImpact();
    _toast(error ?? '비행을 종료했습니다.');
  }

  void _toast(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));

  /// 입력칸이 지금 연결된 운항편과 같은지 (다르면 '비행 시작'으로 새 운항편)
  bool _formMatches(RequestStore store) =>
      store.assignedMode ||
      RequestStore.cleanFlightNo(_flight.text) == store.flight &&
      RequestStore.cleanTailNo(_tail.text) == store.tailNo &&
      DateUtils.isSameDay(_date, store.flightDate);

  Widget _flightStatus(RequestStore store) {
    final f = store.flightInfo;
    final same = _formMatches(store);
    final (icon, color, text) = !same
        ? (Icons.edit_note_rounded, Colors.black54, '입력한 운항편 ${Flight.idOf(RequestStore.cleanFlightNo(_flight.text), _date)} — 아래 비행 시작을 눌러 연결')
        : switch (f?.status) {
            FlightStatus.active => (Icons.flight_takeoff_rounded, const Color(0xFF21653F), '운항 중 · ${store.flightUid} · ${f!.tailNo}'),
            FlightStatus.closed => (Icons.flight_land_rounded, Colors.black54, '종료된 비행 · ${store.flightUid}'),
            // 운항 스케줄에 등록된 운항편 (고객 앱에서 티켓 판매 중)
            FlightStatus.scheduled => (Icons.event_available_rounded, const Color(0xFFE08A00),
                '예정된 운항편 · ${store.flightUid}${_route(f!)} — 비행 시작을 누르면 운항 중'),
            FlightStatus.cancelled => (Icons.block_rounded, const Color(0xFFC62828), '결항된 운항편 · ${store.flightUid}'),
            null => (Icons.schedule_rounded, const Color(0xFFE08A00), '비행 시작 전 · ${store.flightUid}'),
          };
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14)),
    );
  }

  /// ' · ICN→NRT 09:00' (스케줄이 있을 때만)
  static String _route(Flight f) {
    if (f.origin == null || f.destination == null) return '';
    final t = f.depTime;
    return ' · ${f.origin}→${f.destination}${t == null ? '' : ' ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'}';
  }

  /// 다른 승무원과 구역이 겹치면 안내하고 저장하지 않는다
  Future<bool> _zoneOk() async {
    final conflicts = widget.store.zoneConflicts(_row(_zoneFrom.text), _row(_zoneTo.text));
    if (conflicts.isEmpty) return true;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('담당 구역이 겹칩니다'),
        content: Text('${conflicts.map(_who).join(', ')}의 구역과 겹칩니다.\n겹치지 않게 시작 열과 끝 열을 다시 입력해 주세요.'),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('확인'))],
      ),
    );
    return false;
  }

  List<Widget> _zoneNotes(RequestStore store) => _zoneNotesFor(store, _row(_zoneFrom.text), _row(_zoneTo.text));

  static String _who(CrewMember c) =>
      '${c.name.isEmpty ? '이름 없음' : c.name} 님(${c.zoneFrom ?? 1}–${c.zoneTo == null ? '끝' : '${c.zoneTo}'}열)';

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  static String _dateText(DateTime d) => '${d.year}년 ${d.month}월 ${d.day}일 (${_weekdays[d.weekday - 1]})';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 30)),
      helpText: '출발일 선택',
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// 열 번호 입력 → 1~999, 비었거나 잘못되면 null(제한 없음)
  static int? _row(String text) {
    final n = int.tryParse(text.trim());
    return n == null || n < 1 || n > 999 ? null : n;
  }

  Future<void> _confirmClearDone() async {
    final store = widget.store;
    final n = store.count(BoardFilter.done);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('완료 목록 비우기'),
        content: Text('완료된 요청 $n건을 이 폰의 목록에서 숨깁니다.\n승객 화면과 다른 승무원의 목록은 바뀌지 않습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('비우기')),
        ],
      ),
    );
    if (ok == true) await store.clearDone();
  }

  /// 배정 모드의 '내 스케줄' + '운항편' (UI_SPEC 4.2 배정 모드)
  List<Widget> _assignedFlight(RequestStore store) {
    final cur = store.currentAssignment;
    return [
      const _Header('내 스케줄'),
      if (store.assignments.isEmpty)
        const ListTile(
          leading: Icon(Icons.event_busy_rounded, color: Colors.black38),
          title: Text('배정된 비행이 없습니다. 운영 관리자에게 확인해 주세요.', style: TextStyle(color: Colors.black54)),
        ),
      for (final a in store.assignments) _AssignmentTile(a: a, selected: a.flightUid == store.flightUid, onTap: () => store.selectAssignment(a)),
      const _Footer('운영 페이지에서 배치한 비행이 자동으로 연결됩니다. 앱을 열 때와 1분마다 새로 확인합니다.'),
      if (cur != null) ...[
        const _Header('운항편'),
        _flightStatus(store),
        if (store.canControlFlight)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _flightBusy || store.flightActive || cur.status == FlightStatus.cancelled ? null : _start,
                  icon: const Icon(Icons.flight_takeoff_rounded, size: 20),
                  label: const Text('비행 시작'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _flightBusy || !store.flightActive ? null : _end,
                  icon: const Icon(Icons.flight_land_rounded, size: 20),
                  label: const Text('비행 종료'),
                ),
              ),
            ]),
          )
        else
          ListTile(
            leading: const Icon(Icons.info_outline_rounded, color: Colors.black45),
            title: Text('비행 시작·종료는 사무장(${cur.purserName ?? ''})이 합니다.', style: const TextStyle(color: Colors.black54, fontSize: 14)),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('설정'),
        actions: [TextButton(onPressed: _done, child: const Text('완료', style: TextStyle(fontWeight: FontWeight.w800)))],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, _zoneFrom, _zoneTo, _flight, _tail]),
        builder: (context, _) => ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
          if (store.assignedMode) ..._assignedFlight(store) else ...[
          const _Header('운항편'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _tail,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '기체 번호', hintText: '예: HL8250', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _flight,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '편명', hintText: '예: KE901', border: OutlineInputBorder()),
                ),
              ),
            ]),
          ),
          ListTile(
            leading: const Icon(Icons.event_rounded),
            title: const Text('출발일'),
            trailing: Text(_dateText(_date), style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: _pickDate,
          ),
          _flightStatus(store),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _flightBusy || (store.flightActive && _formMatches(store)) ? null : _start,
                  icon: const Icon(Icons.flight_takeoff_rounded, size: 20),
                  label: const Text('비행 시작'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _flightBusy || !store.flightActive || !_formMatches(store) ? null : _end,
                  icon: const Icon(Icons.flight_land_rounded, size: 20),
                  label: const Text('비행 종료'),
                ),
              ),
            ]),
          ),
          const _Footer('좌석 QR에는 기체 번호만 들어 있습니다. 비행을 시작하면 그 기체의 QR로 들어온 요청이 이 운항편(편명 + 출발일)으로 연결됩니다. 다른 승무원이 같은 운항편으로 이미 시작했으면 그대로 합류합니다.'),
          ],
          const _Header('승무원'),
          // 승무원 로그인 구성: 계정 이름(명단)과 로그아웃 / 아니면 이름 직접 입력
          if (store.crewAuth != null) ...[
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text('👤 ${store.crewProfile?.displayName ?? ''} · ${store.crewProfile?.crewId ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: TextButton(onPressed: _logout, child: const Text('로그아웃')),
            ),
            const _Footer('이름은 계정에 등록된 이름으로 표시됩니다. 바꾸려면 관리자에게 요청하세요.'),
          ] else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(hintText: '이름 (요청 담당자로 표시)', border: OutlineInputBorder()),
              ),
            ),
          if (store.assignedMode) ...[
            const _Header('담당 구역'),
            ListTile(
              leading: const Icon(Icons.event_seat_outlined),
              title: Text(store.currentAssignment?.zoneLabel ?? store.zoneLabel ?? '전체 좌석', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            const _Footer('구역은 운영 페이지에서 정합니다.'),
          ] else ...[
          const _Header('담당 구역'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: _rowField(_zoneFrom, '시작 열 (예: 20)')),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('–')),
              Expanded(child: _rowField(_zoneTo, '끝 열 (예: 35)')),
            ]),
          ),
          ..._zoneNotes(store),
          const _Footer('비워 두면 모든 좌석의 요청을 받습니다. 구역 밖 좌석의 요청은 목록과 알림에서 빠집니다.'),
          ],
          ListTile(
            leading: const Icon(Icons.airline_seat_recline_normal_rounded),
            title: const Text('담당 구역 배치 현황 보기'),
            subtitle: Text('지금 접속한 승무원 ${store.crew.length}명'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (!await _zoneOk()) return;
              // 입력한 구역을 먼저 저장해야 배치도에 내 구역이 바로 보인다
              await store.setZone(_row(_zoneFrom.text), _row(_zoneTo.text));
              await store.setCrewName(_name.text);
              if (!context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeatMapScreen(store: store)));
            },
          ),
          const _Header('알림'),
          SwitchListTile(title: const Text('새 요청 알림음'), value: store.soundOn, onChanged: store.setSoundOn),
          SwitchListTile(title: const Text('화면 꺼짐 방지'), value: store.keepAwake, onChanged: store.setKeepAwake),
          const _Footer('새 요청과, 접수된 채 5분·10분이 지난 요청을 알려 드립니다. 앱이 화면에 켜져 있는 동안 실시간으로 받으므로 시연 중에는 화면 꺼짐 방지를 켜 두세요.'),
          const _Header('목록 정리'),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('완료 목록 비우기'),
            trailing: Text('${store.count(BoardFilter.done)}건'),
            enabled: store.count(BoardFilter.done) > 0,
            onTap: _confirmClearDone,
          ),
          const _Footer('이 폰의 목록에서만 숨깁니다. 승객 화면과 다른 승무원의 목록은 바뀌지 않습니다.'),
          const _Header('연결 정보'),
          ListTile(title: const Text('서버'), trailing: Text(Uri.parse(AppConfig.supabaseUrl).host.split('.').first)),
          ListTile(
            title: const Text('상태'),
            trailing: ConnectionBadge(connection: store.connection, onDark: false),
          ),
          ListTile(title: const Text('다시 연결'), leading: const Icon(Icons.refresh), onTap: store.connect),
          ListTile(
            title: const Text('구성'),
            subtitle: Text(Flags.summary()),
          ),
          for (final p in Flags.problems())
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('⚠️ $p', style: const TextStyle(fontSize: 13, color: Color(0xFFD32F2F), fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    );
  }
}

/// 구역 입력 아래: 겹침 경고(빨강) + 다른 승무원이 맡은 구역(회색)
List<Widget> _zoneNotesFor(RequestStore store, int? from, int? to) {
  final conflicts = store.zoneConflicts(from, to);
  final others = store.crew.where((c) => c.key != store.deviceId && c.hasZone).toList()
    ..sort((a, b) => (a.zoneFrom ?? 0).compareTo(b.zoneFrom ?? 0));
  String zone(CrewMember c) => '${c.name.isEmpty ? '이름 없음' : c.name} ${c.zoneFrom ?? 1}–${c.zoneTo ?? '끝'}열';
  return [
    if (conflicts.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text('⚠️ ${conflicts.map(zone).join(', ')}과(와) 겹칩니다. 겹치지 않게 입력해 주세요.',
            style: const TextStyle(fontSize: 13, color: Color(0xFFD32F2F), fontWeight: FontWeight.w700)),
      ),
    if (others.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text('다른 승무원 구역: ${others.map(zone).join(' · ')}',
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ),
  ];
}

Widget _rowField(TextEditingController c, String hint) => TextField(
      controller: c,
      keyboardType: TextInputType.number,
      maxLength: 3,
      decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder(), counterText: ''),
    );

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black54)),
      );
}

class _Footer extends StatelessWidget {
  const _Footer(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(text, style: const TextStyle(fontSize: 12, color: Colors.black45)),
      );
}

/// 내 스케줄 한 줄: 'KE901 · 11/19 (목) 09:00' / 'ICN→NRT · HL8250 · 21–40열' + 배지
class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({required this.a, required this.selected, required this.onTap});
  final CrewAssignment a;
  final bool selected;
  final VoidCallback onTap;

  static const _w = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final d = a.flightDate, t = a.depTime;
    final time = t == null ? '' : ' ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final (label, fg, bg) = switch (a.status) {
      FlightStatus.scheduled => ('예정', const Color(0xFF215A8C), const Color(0xFFE3EFFA)),
      FlightStatus.active => ('운항 중', const Color(0xFF21653F), const Color(0xFFE4F4EA)),
      FlightStatus.closed => ('종료', const Color(0xFF68798B), const Color(0xFFEEF1F4)),
      FlightStatus.cancelled => ('결항', const Color(0xFFC62828), const Color(0xFFFDECEC)),
    };
    Widget badge(String text, Color fg, Color bg) => Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
          child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800)),
        );
    return Container(
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEAF3FA) : null,
        border: Border(left: BorderSide(color: selected ? AppColors.navy : Colors.transparent, width: 4)),
      ),
      child: ListTile(
        onTap: onTap,
        title: Text('${a.flightNo} · ${d.month}/${d.day} (${_w[d.weekday - 1]})$time', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('${a.origin ?? ''}${a.origin == null ? '' : '→'}${a.destination ?? ''} · ${a.tailNo} · ${a.zoneLabel}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (a.isPurser) badge('사무장', const Color(0xFF8A6116), const Color(0xFFF6EEDC)),
          badge(label, fg, bg),
        ]),
      ),
    );
  }
}
