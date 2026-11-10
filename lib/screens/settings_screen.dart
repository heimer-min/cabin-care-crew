import 'package:flutter/material.dart';

import '../config.dart';
import '../services/request_repository.dart' show CrewMember;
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
  late final _name = TextEditingController(text: widget.store.crewName);
  late final _zoneFrom = TextEditingController(text: widget.store.zoneFrom?.toString() ?? '');
  late final _zoneTo = TextEditingController(text: widget.store.zoneTo?.toString() ?? '');
  late DateTime _date = widget.store.flightDate;

  @override
  void dispose() {
    _flight.dispose();
    _name.dispose();
    _zoneFrom.dispose();
    _zoneTo.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final store = widget.store;
    if (!await _zoneOk()) return;
    await store.setCrewName(_name.text);
    await store.setZone(_row(_zoneFrom.text), _row(_zoneTo.text));
    await store.changeFlight(_flight.text, date: _date);
    if (mounted) Navigator.of(context).pop();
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
      helpText: '운항일 선택',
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

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('설정'),
        actions: [TextButton(onPressed: _done, child: const Text('완료', style: TextStyle(fontWeight: FontWeight.w800)))],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, _zoneFrom, _zoneTo]),
        builder: (context, _) => ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
          const _Header('담당 항공편'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _flight,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(hintText: '예: KE123', border: OutlineInputBorder()),
            ),
          ),
          const _Footer('승객 QR 주소의 flight 값과 같아야 합니다. 예: ?flight=KE123&seat=24A'),
          ListTile(
            leading: const Icon(Icons.event_rounded),
            title: const Text('운항일'),
            trailing: Text(_dateText(_date), style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: _pickDate,
          ),
          const _Footer('같은 편명은 매일 운항하므로 날짜로 구분합니다. 운항일 0시부터 다음 날까지 들어온 요청만 표시합니다.'),
          const _Header('승무원'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(hintText: '이름 (요청 담당자로 표시)', border: OutlineInputBorder()),
            ),
          ),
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
