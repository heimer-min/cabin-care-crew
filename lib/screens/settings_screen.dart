import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import 'package:cabin_core/cabin_core.dart';
import '../services/assignment.dart';
import '../services/request_repository.dart' show CrewMember, FlightBusy;
import '../state/request_store.dart';
import '../widgets/connection_badge.dart';
import '../widgets/crew_badge.dart';
import 'my_schedule_screen.dart';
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
        content: Text('${store.flightUid} 비행을 종료하면 이번 비행의 요청 기록이 모두 지워지고 비행 시작 전 상태로 돌아갑니다.\n다시 비행 시작을 눌러 연습을 이어 갈 수 있습니다.'),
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
    _toast(error ?? '비행을 종료했습니다. 요청 기록을 지우고 비행 시작 전으로 되돌렸습니다.');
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
        ? (Icons.edit_note_rounded, _p.sub, '입력한 운항편 ${Flight.idOf(RequestStore.cleanFlightNo(_flight.text), _date)} — 아래 비행 시작을 눌러 연결')
        : switch (f?.status) {
            FlightStatus.active => (Icons.flight_takeoff_rounded, _p.good, '운항 중 · ${store.flightUid} · ${f!.tailNo}'),
            FlightStatus.closed => (Icons.flight_land_rounded, _p.sub, '종료된 비행 · ${store.flightUid}'),
            // 운항 스케줄에 등록된 운항편 (고객 앱에서 티켓 판매 중)
            FlightStatus.scheduled => (Icons.event_available_rounded, const Color(0xFFE08A00),
                '예정된 운항편 · ${store.flightUid}${_route(f!)} — 비행 시작을 누르면 운항 중'),
            FlightStatus.cancelled => (Icons.block_rounded, _p.bad, '결항된 운항편 · ${store.flightUid}'),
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

  /// 비행 시작·종료 버튼 줄
  Widget _flightButtons(RequestStore store, {required bool canStart, required bool canEnd}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _flightBusy || !canStart ? null : _start,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              icon: const Icon(Icons.flight_takeoff_rounded, size: 20),
              label: const Text('비행 시작'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            // (시연 브랜치) 비행 종료는 빨간 계열로 분명하게 — 어두운 톤에서 잘 안 보였음 (UI_SPEC 7.3)
            child: OutlinedButton.icon(
              onPressed: _flightBusy || !canEnd ? null : _end,
              style: !canEnd
                  ? OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))
                  : OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                backgroundColor: _dark ? const Color(0xFF3A1B1F) : Colors.white,
                foregroundColor: _dark ? const Color(0xFFFF9B9B) : const Color(0xFFC62828),
                side: BorderSide(color: _dark ? const Color(0xFFFF7B7B) : const Color(0xFFC62828), width: 1.5),
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              icon: const Icon(Icons.stop_circle_outlined, size: 20),
              label: const Text('비행 종료'),
            ),
          ),
        ]),
      );

  /// 배정 모드: 오늘의 비행 + 내 스케줄 (UI_SPEC 4.2-1)
  List<Widget> _assignedFlight(RequestStore store) {
    final cur = store.currentAssignment;
    return [
      _Group(title: '오늘의 비행', children: [
        if (cur == null)
          ListTile(
            leading: Icon(Icons.event_busy_rounded, color: _p.faint),
            title: const Text('연결된 비행이 없습니다', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('운영 페이지에서 배치되면 자동으로 연결됩니다.'),
          )
        else ...[
          _CurrentFlight(a: cur),
          _flightStatus(store),
          if (store.canControlFlight)
            _flightButtons(store, canStart: !store.flightActive && cur.status != FlightStatus.cancelled, canEnd: store.flightActive)
          else
            ListTile(
              dense: true,
              leading: Icon(Icons.info_outline_rounded, color: _p.faint),
              title: Text('비행 시작·종료는 사무장(${cur.purserName ?? ''})이 합니다.', style: TextStyle(color: _p.sub, fontSize: 13.5)),
            ),
        ],
      ]),
      _Group(
        title: '내 스케줄',
        footer: '운영 페이지에서 배치한 비행이 자동으로 연결됩니다. 다른 편을 누르면 그 편 보드로 바꿉니다.',
        children: [
          if (store.assignments.isEmpty)
            ListTile(
              leading: Icon(Icons.event_busy_rounded, color: _p.faint),
              title: Text('배정된 비행이 없습니다', style: TextStyle(color: _p.sub)),
            ),
          for (final a in store.assignments) _AssignmentTile(a: a, selected: a.flightUid == store.flightUid, onTap: () => store.selectAssignment(a)),
        ],
      ),
    ];
  }

  /// 사원증이 있는 구성(로그인)이면 설정 화면 전체를 어두운 톤으로 (v4.11.2)
  bool get _dark => widget.store.crewAuth != null && widget.store.crewProfile != null;
  _Pal get _p => _Pal(_dark);

  bool _photoBusy = false;

  /// 사원증 사진: 앨범에서 고르기 · 카메라로 찍기 · 기본 프로필/내 사진 전환
  Future<void> _photoMenu() async {
    final p = widget.store.crewProfile;
    if (p == null) return;
    final hasMine = p.shownPhotoPath != null; // 지금 사진이 보이고 있으면 '기본 프로필로 되돌리기'
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('사원증 사진', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('앨범에서 고르기'), onTap: () => Navigator.pop(s, 'gallery')),
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('카메라로 찍기'), onTap: () => Navigator.pop(s, 'camera')),
          if (hasMine)
            ListTile(
              leading: const Icon(Icons.account_circle_rounded),
              title: const Text('기본 프로필로 되돌리기'),
              subtitle: const Text('올린 사진을 지우고 기본 프로필로 바꿔요'),
              onTap: () => Navigator.pop(s, 'reset'),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _photoBusy = true);
    try {
      if (choice == 'reset') {
        await widget.store.resetMyPhoto();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('기본 프로필로 되돌렸어요')));
      } else {
        final x = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 900,
          maxHeight: 900,
          imageQuality: 85, // JPEG로 줄여서 올림
        );
        if (x == null) return;
        await widget.store.uploadMyPhoto(await x.readAsBytes());
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('사원증 사진을 바꿨어요')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('사진을 바꾸지 못했어요. 연결을 확인해 주세요.')));
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  void _openSchedule() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyScheduleScreen(store: widget.store)));

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final profile = store.crewProfile;
    // 사원증이 있으면 위쪽(제목 줄 + 사원증)을 검은 진열대처럼 (v4.11.1)
    final dark = _dark;
    return Scaffold(
      backgroundColor: dark ? _stage : _bg,
      appBar: AppBar(
        title: const Text('설정', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: dark ? _stage : _bg,
        foregroundColor: dark ? Colors.white : null,
        systemOverlayStyle: dark ? SystemUiOverlayStyle.light : null,
        scrolledUnderElevation: 0,
        // 닫기는 왼쪽 X(=뒤로 가기 버튼·제스처와 같음). [완료]는 직접 입력 구성에서 입력값을 저장할 때만 (2026-11-22, UI_SPEC 4.2-1)
        actions: [
          if (!store.assignedMode)
            TextButton(
              onPressed: _done,
              child: Text('완료', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: dark ? AppColors.gold : null)),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, _zoneFrom, _zoneTo, _flight, _tail]),
        builder: (context, _) => Theme(
          data: dark ? _darkTheme(Theme.of(context)) : Theme.of(context),
          child: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
          // 1) 사원증 (로그인 구성)
          if (dark) ...[
            // 화면 전체가 같은 어두운 바탕이라 사원증 영역에 따로 경계를 두지 않음 (v4.11.2)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 6),
              child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
              child: Center(
                // 화면 폭의 82%, 최대 380 — 작은 폰·큰 폰·태블릿 모두 비율대로 (v4.10.1)
                child: SizedBox(
                  width: math.min(MediaQuery.sizeOf(context).width * 0.82, 380),
                  // 증명사진 주소는 서버에서 받아 옴(없으면 이니셜) — v4.11
                  child: FutureBuilder<String?>(
                    future: store.photoUrl(profile!.shownPhotoPath),
                    builder: (context, snap) => CrewBadge(profile: profile, onSchedule: _openSchedule, photoUrl: snap.data),
                  ),
                ),
              ),
            ),
            const Center(child: Text('✨ 사원증을 손가락으로 움직여 보세요', style: TextStyle(fontSize: 12, color: Colors.white54))),
            const SizedBox(height: 6),
            // 사원증 사진 직접 바꾸기 (2026-11-22, UI_SPEC 4.2-1)
            Center(
              child: TextButton.icon(
                onPressed: _photoBusy ? null : _photoMenu,
                icon: _photoBusy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70))
                    : const Icon(Icons.photo_camera_rounded, size: 18),
                label: const Text('사진 바꾸기', style: TextStyle(fontWeight: FontWeight.w800)),
                style: TextButton.styleFrom(foregroundColor: AppPalette.heroA),
              ),
            ),
              ]),
            ),
          ],
          // 2~3) 비행
          if (store.assignedMode) ..._assignedFlight(store) else
            _Group(
              title: '운항편',
              footer: '좌석 QR에는 기체 번호만 들어 있습니다. 비행을 시작하면 그 기체의 QR로 들어온 요청이 이 운항편(편명 + 출발일)으로 연결됩니다. 다른 승무원이 같은 운항편으로 이미 시작했으면 그대로 합류합니다.',
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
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
                _flightButtons(store, canStart: !(store.flightActive && _formMatches(store)), canEnd: store.flightActive && _formMatches(store)),
              ],
            ),
          // 4) 담당 구역
          _Group(
            title: '담당 구역',
            footer: store.assignedMode ? '구역은 운영 페이지에서 정합니다.' : '비워 두면 모든 좌석의 요청을 받습니다. 구역 밖 좌석의 요청은 목록과 알림에서 빠집니다.',
            children: [
              if (store.assignedMode)
                ListTile(
                  leading: Icon(Icons.event_seat_outlined, color: _p.icon),
                  title: Text(store.unassigned ? '-' : store.currentAssignment?.zoneLabel ?? store.zoneLabel ?? '전체 좌석', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('내 담당 구역'),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Row(children: [
                    Expanded(child: _rowField(_zoneFrom, '시작 열 (예: 20)')),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('–')),
                    Expanded(child: _rowField(_zoneTo, '끝 열 (예: 35)')),
                  ]),
                ),
                ..._zoneNotes(store),
                const SizedBox(height: 8),
              ],
              ListTile(
                leading: Icon(Icons.airline_seat_recline_normal_rounded, color: _p.icon),
                title: const Text('담당 구역 배치 현황 보기', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(store.rosterMode ? '이 편 승무원 ${store.roster.length}명' : '지금 접속한 승무원 ${store.crew.length}명'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  // 직접 입력 구성만: 입력한 구역을 먼저 저장해야 배치도에 내 구역이 바로 보인다.
                  // 배정 구성(운영 페이지가 정함)에서 저장하면 듀티·좌석 문자가 지워져 '내 구역 | 전체' 전환이 사라졌다 (2026-11-22 수정)
                  if (!store.assignedMode) {
                    if (!await _zoneOk()) return;
                    await store.setZone(_row(_zoneFrom.text), _row(_zoneTo.text));
                    await store.setCrewName(_name.text);
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeatMapScreen(store: store)));
                },
              ),
            ],
          ),
          // 5) 알림
          _Group(
            title: '알림',
            footer: '새 요청과, 접수된 채 5분·10분이 지난 요청을 알려 드립니다. 시연 중에는 화면 꺼짐 방지를 켜 두세요.',
            children: [
              SwitchListTile(secondary: const Icon(Icons.notifications_active_outlined), title: const Text('새 요청 알림음'), value: store.soundOn, onChanged: store.setSoundOn),
              SwitchListTile(secondary: const Icon(Icons.light_mode_outlined), title: const Text('화면 꺼짐 방지'), value: store.keepAwake, onChanged: store.setKeepAwake),
            ],
          ),
          // 6) 목록 정리
          _Group(
            title: '목록 정리',
            footer: '이 폰의 목록에서만 숨깁니다. 승객 화면과 다른 승무원의 목록은 바뀌지 않습니다.',
            children: [
              ListTile(
                leading: const Icon(Icons.delete_sweep_outlined),
                title: const Text('완료 목록 비우기'),
                trailing: Text('${store.count(BoardFilter.done)}건', style: const TextStyle(fontWeight: FontWeight.w700)),
                enabled: store.count(BoardFilter.done) > 0,
                onTap: _confirmClearDone,
              ),
            ],
          ),
          // 7) 계정
          _Group(
            title: '계정',
            footer: store.crewAuth != null ? '이름은 계정에 등록된 이름으로 표시됩니다. 바꾸려면 관리자에게 요청하세요.' : null,
            children: [
              if (store.crewAuth != null) ...[
                ListTile(
                  leading: Icon(Icons.badge_outlined, color: _p.icon),
                  title: Text(profile?.displayName ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(profile?.crewId ?? ''),
                ),
                ListTile(
                  leading: Icon(Icons.logout_rounded, color: _p.bad),
                  title: Text('로그아웃', style: TextStyle(color: _p.bad, fontWeight: FontWeight.w700)),
                  onTap: _logout,
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: '이름', hintText: '요청 담당자로 표시', border: OutlineInputBorder()),
                  ),
                ),
            ],
          ),
          // 8) 연결 정보
          _Group(
            title: '연결 정보',
            children: [
              ListTile(dense: true, title: const Text('서버'), trailing: Text(Uri.parse(AppConfig.supabaseUrl).host.split('.').first)),
              ListTile(dense: true, title: const Text('상태'), trailing: ConnectionBadge(connection: store.connection, onDark: dark)),
              ListTile(dense: true, title: const Text('다시 연결'), leading: const Icon(Icons.refresh_rounded), onTap: store.connect),
              ListTile(dense: true, title: const Text('구성'), subtitle: Text(Flags.summary(), style: const TextStyle(fontSize: 12))),
              for (final p in Flags.problems())
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('⚠️ $p', style: const TextStyle(fontSize: 13, color: Color(0xFFD32F2F), fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          // 앱 시작 영상 켜고 끄기 (2026-11-22, UI_SPEC 4.2-1)
          _Group(
            title: '앱 시작',
            footer: '켜 두면 앱을 열 때 토리가 인사하는 짧은 영상이 나옵니다. 다음에 앱을 열 때부터 적용됩니다.',
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.movie_outlined),
                title: const Text('시작 영상'),
                value: store.introOn,
                onChanged: store.setIntroOn,
              ),
            ],
          ),
        ]),
        ),
      ),
    );
  }
}

const _bg = Color(0xFFF2F4F7);
const _stage = Color(0xFF0B0F15); // 어두운 톤 바탕 (사원증이 떠 있는 곳)
const _cardDark = Color(0xFF161C25); // 어두운 톤의 묶음 카드

/// 설정 화면 색 (밝은 톤 / 어두운 톤, v4.11.2)
class _Pal {
  const _Pal(this.dark);
  final bool dark;
  factory _Pal.of(BuildContext context) => _Pal(Theme.of(context).brightness == Brightness.dark);
  Color get ink => dark ? Colors.white : AppColors.navy;
  Color get sub => dark ? const Color(0xFFA3AFBE) : Colors.black54;
  Color get faint => dark ? const Color(0xFF6E7A89) : Colors.black38;
  Color get icon => dark ? const Color(0xFF9CC0E4) : AppColors.navy;
  Color get good => dark ? const Color(0xFF5DD39E) : const Color(0xFF21653F);
  Color get bad => dark ? const Color(0xFFFF7B7B) : const Color(0xFFC62828);
  Color get card => dark ? _cardDark : Colors.white;
  Color get line => dark ? const Color(0xFF242C38) : const Color(0xFFE9EDF2);
  Color get title => dark ? const Color(0xFF8C98A8) : const Color(0xFF5B6C7E);
  Color get footer => dark ? const Color(0xFF6E7A89) : Colors.black45;
}

/// 어두운 톤 테마: 글자 흰색, 강조 밝은 파랑, 스위치·입력칸도 어두운 바탕에 맞게
ThemeData _darkTheme(ThemeData base) {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.navy, brightness: Brightness.dark)
      .copyWith(primary: const Color(0xFF5A93CF), onPrimary: Colors.white, surface: _cardDark, onSurface: Colors.white);
  return base.copyWith(
    brightness: Brightness.dark,
    colorScheme: scheme,
    textTheme: base.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
    listTileTheme: const ListTileThemeData(textColor: Colors.white, iconColor: Color(0xFF9CC0E4)),
    dividerColor: const Color(0xFF242C38),
  );
}

/// 설정 묶음: 위 작은 제목 + 둥근 흰 카드(줄 사이 구분선) + 아래 설명 (UI_SPEC 4.2-1)
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children, this.footer});
  final String title;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(Divider(height: 1, indent: 16, endIndent: 16, color: p.line));
      items.add(children[i]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 22, 28, 8),
        child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.title, letterSpacing: 0.3)),
      ),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(16),
          border: p.dark ? Border.all(color: const Color(0xFF1F2733)) : null,
          boxShadow: p.dark ? null : const [BoxShadow(color: Color(0x0A102B48), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Material(type: MaterialType.transparency, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)),
      ),
      if (footer != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
          child: Text(footer!, style: TextStyle(fontSize: 12, color: p.footer, height: 1.45)),
        ),
    ]);
  }
}

/// 오늘의 비행 요약: 'KE723 · 11/20 (금) 10:30' / 'ICN → KIX · HL7788' + 내 역할·구역
class _CurrentFlight extends StatelessWidget {
  const _CurrentFlight({required this.a});
  final CrewAssignment a;

  static const _w = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    final d = a.flightDate, t = a.depTime;
    final time = t == null ? '' : ' ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: AppPalette.hero,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.flight_rounded, color: AppPalette.onHero),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a.flightNo} · ${d.month}/${d.day} (${_w[d.weekday - 1]})$time',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _Pal.of(context).ink)),
            Text('${a.origin ?? ''}${a.origin == null ? '' : ' → '}${a.destination ?? ''} · ${a.tailNo} · ${a.isPurser ? '★ 사무장' : (a.dutyCode == 'AP' ? '부사무장' : '승무원')} · ${a.zoneLabel}',
                style: TextStyle(fontSize: 13, color: _Pal.of(context).sub)),
          ]),
        ),
      ]),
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
        color: selected ? (_Pal.of(context).dark ? const Color(0xFF1D2A3A) : const Color(0xFFEAF3FA)) : null,
        border: Border(left: BorderSide(color: selected ? (_Pal.of(context).dark ? AppColors.gold : AppColors.navy) : Colors.transparent, width: 4)),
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
