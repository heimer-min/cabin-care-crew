import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 고객 앱이 서버와 주고받는 것 — 회원(로그인·가입), 운항 스케줄, 좌석, 예약
/// 규칙(좌석 중복·본인 예약·결제 금액)은 서버 함수가 지키고, 앱은 결과만 보여 준다.
class PassengerRepository {
  PassengerRepository(this._db, {this.qr});
  final SupabaseClient _db;

  /// (시연 브랜치) 좌석 QR로 들어온 경우 — 로그인 없이 기체 번호 + 좌석으로 탑승권·요청 (UI_SPEC 7.5)
  final QrSeat? qr;

  /// QR 모드에서 지금 보여 주는 운항편 (요청 목록·실시간 구독 기준)
  Flight? _qrFlight;

  /// QR 모드 탑승권의 기종 (aircraft.model, 예: B777-300ER)
  String? qrAircraftModel;

  /// 같은 로그인으로 다른 서비스(AI 서버 등)를 부를 때
  SupabaseClient get client => _db;

  /// 예약을 사거나 취소하면 1씩 늘어남 → 내 티켓 화면이 다시 불러온다
  final bookingsChanged = ValueNotifier<int>(0);

  // ---------- 회원 ----------
  User? get user => _db.auth.currentUser;
  Stream<AuthState> get authChanges => _db.auth.onAuthStateChange;

  /// 가입할 때 넣은 이름 (탑승객 이름 기본값)
  String get displayName => (user?.userMetadata?['name'] as String?)?.trim() ?? '';

  Future<void> signIn(String email, String password) =>
      _db.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signUp(String email, String password, String name) async {
    final res = await _db.auth.signUp(email: email.trim(), password: password, data: {'name': name.trim()});
    // Supabase에서 Confirm email이 켜져 있으면 세션이 없다 → 로그인 시도로 안내
    if (res.session == null) throw const AuthException('Email not confirmed');
  }

  Future<void> signOut() => _db.auth.signOut();

  // ---------- 운항 스케줄 ----------
  /// 오늘부터 판매 중인 운항편 (스케줄이 있는 것만)
  Future<List<Flight>> upcomingFlights({bool testOnly = false}) async {
    final today = DateTime.now();
    final from = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    var q = _db.from('flights').select().gte('flight_date', from).not('origin', 'is', null);
    // 점검용 편명(ZZ…)은 고객에게 보이지 않게. 점검용 티켓을 바꿀 때만 점검용 편끼리
    q = testOnly ? q.like('flight_no', 'ZZ%') : q.not('flight_no', 'like', 'ZZ%');
    final rows = await q.order('dep_time', ascending: true).limit(500);
    return rows.map(Flight.fromJson).toList();
  }

  /// 팔린 좌석 번호 (다른 승객 정보는 오지 않음)
  Future<Set<String>> takenSeats(String flightUid) async {
    final rows = await _db.rpc('taken_seats', params: {'p_flight_uid': flightUid}) as List;
    return rows.map((e) => e.toString()).toSet();
  }

  // ---------- 예약 ----------
  /// 내 예약 (운항편 포함), 최근 산 것부터. 승객이 목록에서 지운 것(hidden_at)은 빼고
  Future<List<Booking>> myBookings() async {
    try {
      final rows = await _db.from('bookings').select('*, flight:flights(*)').isFilter('hidden_at', null).order('created_at', ascending: false);
      return rows.map(Booking.fromJson).toList();
    } on PostgrestException catch (e) {
      // DB에 숨기기 칸이 아직 없으면(v4.7 SQL 실행 전) 전부 보여 줌
      if (!e.message.contains('hidden_at')) rethrow;
      final rows = await _db.from('bookings').select('*, flight:flights(*)').order('created_at', ascending: false);
      return rows.map(Booking.fromJson).toList();
    }
  }

  /// 지난·취소·결항 티켓을 내 티켓 목록에서 지움 (예약 기록은 서버에 남음, v4.7)
  Future<void> hide(String bookingId) async {
    await _db.rpc('hide_ticket', params: {'p_id': bookingId});
    bookingsChanged.value++;
  }

  /// (시연 브랜치) QR 모드의 탑승권: 그 기체의 운항 중 → 없으면 예정 운항편 + 시연 좌석의 탑승객 이름(demo_seats)
  Future<Booking> qrBooking() async {
    final q = qr!;
    final rows = await _db.from('flights').select().eq('tail_no', q.tail).inFilter('status', ['active', 'scheduled']).order('dep_time', ascending: true) as List;
    if (rows.isEmpty) throw StateError('NO_FLIGHT');
    final j = rows.firstWhere((r) => r['status'] == 'active', orElse: () => rows.first) as Map<String, dynamic>;
    final f = Flight.fromJson(j);
    _qrFlight = f;
    try {
      final a = await _db.from('aircraft').select('model').eq('tail_no', q.tail).limit(1) as List;
      if (a.isNotEmpty) qrAircraftModel = a.first['model'] as String?;
    } catch (_) {}
    Map<String, dynamic>? seatRow;
    try {
      final s = await _db.from('demo_seats').select('passenger_name, pnr').eq('seat', q.seat).limit(1) as List;
      if (s.isNotEmpty) seatRow = s.first as Map<String, dynamic>;
    } catch (_) {}
    final name = (seatRow?['passenger_name'] as String?)?.trim() ?? '';
    return Booking(
      id: 'qr-${q.seat}',
      pnr: (seatRow?['pnr'] as String?) ?? '------',
      flightUid: f.id,
      seat: q.seat,
      passengerName: name,
      price: 0,
      cancelled: false,
      createdAt: DateTime.now(),
      flight: f,
    );
  }

  Future<Booking> bookingById(String id) async => qr != null ? qrBooking() :
      Booking.fromJson(await _db.from('bookings').select('*, flight:flights(*)').eq('id', id).single());

  /// 티켓 사기. 실패하면 BookingError
  Future<Booking> book(String flightUid, String seat, String name) async {
    try {
      final row = await _db.rpc('book_ticket', params: {'p_flight_uid': flightUid, 'p_seat': seat, 'p_name': name});
      bookingsChanged.value++;
      return await bookingById((row as Map)['id'] as String);
    } on PostgrestException catch (e) {
      throw BookingError.from(e.message);
    }
  }

  /// 예약을 같은 구간(출발·도착 공항)의 다른 편·좌석으로 변경 (예약번호 그대로). 결항편이거나 출발 전 예정 편 (v4.7). 실패하면 BookingError
  Future<Booking> rebook(String bookingId, String flightUid, String seat) async {
    try {
      await _db.rpc('rebook_ticket', params: {'p_id': bookingId, 'p_flight_uid': flightUid, 'p_seat': seat});
      bookingsChanged.value++;
      return await bookingById(bookingId);
    } on PostgrestException catch (e) {
      throw BookingError.from(e.message);
    }
  }

  /// 바꿀 수 있는 편: 같은 출발·도착 공항(편명은 달라도 됨), 앞으로 14일 안, 아직 출발 전 예정 편
  Future<List<Flight>> rebookOptions(Booking b) async {
    final old = b.flight;
    if (old == null) return [];
    final now = DateTime.now(), until = now.add(const Duration(days: 14));
    return (await upcomingFlights(testOnly: old.flightNo.startsWith('ZZ')))
        .where((f) =>
            f.id != old.id &&
            f.origin == old.origin &&
            f.destination == old.destination &&
            f.scheduled &&
            (f.depTime == null || (f.depTime!.isAfter(now) && f.depTime!.isBefore(until))))
        .toList();
  }

  Future<void> cancel(String bookingId) async {
    try {
      await _db.rpc('cancel_ticket', params: {'p_id': bookingId});
      bookingsChanged.value++;
    } on PostgrestException catch (e) {
      throw BookingError.from(e.message);
    }
  }
  // ---------- 운항 상태 (실시간) ----------
  /// 이 운항편이 시작·종료되면 알림. (재)연결될 때도 한 번 알려서 놓친 변경을 보충
  void Function() watchFlight(String flightUid, void Function() onChange) {
    final ch = _db
        .channel('flight-$flightUid-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'flights',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: flightUid),
          callback: (_) => onChange(),
        )
        .subscribe((s, _) {
          if (s == RealtimeSubscribeStatus.subscribed) onChange();
        });
    return () => _db.removeChannel(ch);
  }

  // ---------- 기내 서비스 요청 (티켓) ----------
  /// 이 티켓으로 보낸 요청 (최근 순)
  Future<List<CabinRequest>> myRequests(String bookingId) async {
    final q = qr, f = _qrFlight;
    if (q != null) {
      // QR 모드: 이 좌석에서 이번 비행이 시작된 뒤 보낸 요청
      if (f == null || !f.active) return const [];
      var query = _db.from('requests').select().eq('flight_uid', f.id).eq('seat', q.seat);
      if (f.startedAt != null) query = query.gte('created_at', f.startedAt!.toUtc().toIso8601String());
      final rows = await query.order('created_at', ascending: false).limit(50);
      return rows.map(CabinRequest.fromJson).toList();
    }
    final rows = await _db.from('requests').select().eq('booking_id', bookingId).order('created_at', ascending: false).limit(50);
    return rows.map(CabinRequest.fromJson).toList();
  }

  /// 이 티켓 요청의 상태가 바뀌면 알림 (승무원이 확인·완료)
  void Function() watchRequests(String bookingId, void Function() onChange) {
    final qrFlight = _qrFlight;
    final ch = _db
        .channel('req-$bookingId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'requests',
          filter: qr != null && qrFlight != null
              ? PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'flight_uid', value: qrFlight.id)
              : PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'booking_id', value: bookingId),
          callback: (_) => onChange(),
        )
        .subscribe((s, _) {
          if (s == RealtimeSubscribeStatus.subscribed) onChange();
        });
    return () => _db.removeChannel(ch);
  }

  /// 요청 보내기. 좌석·운항편·기체·이름은 서버가 티켓 값으로 채우고,
  /// 요약 칸(category·item…)도 서버가 items로 다시 계산한다 → 여기서는 첫 줄만 넣어 둠
  /// 품절·제공 중단 목록 (못 받으면 빈 목록 — 서버가 보낼 때 다시 막음)
  Future<Unavailable> unavailable() async {
    try {
      final rows = await _db.from('catalog_status').select('kind, category, name') as List;
      return Unavailable(
        items: {for (final r in rows) if (r['kind'] == 'item') '${r['category']}|${r['name']}'},
        meals: {for (final r in rows) if (r['kind'] == 'meal') r['name'] as String},
      );
    } catch (_) {
      return Unavailable.none;
    }
  }

  Future<CabinRequest> sendRequest(Booking b, List<RequestLine> lines, String? note) async {
    final first = lines.first;
    try {
      final row = await _db.from('requests').insert({
        // QR 모드: 예약 대신 기체 번호 + 좌석 → 서버 트리거가 운항 중 운항편을 붙임 (승객 웹과 같은 길)
        if (qr != null) 'tail_no': qr!.tail else 'booking_id': b.id,
        'seat': b.seat,
        'category': first.category,
        'category_label': first.categoryLabel,
        'item': first.item,
        'quantity': first.quantity,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
        'items': [
          for (final l in lines)
            {'category': l.category, 'category_label': l.categoryLabel, 'item': l.item, 'quantity': l.quantity, 'meal': l.meal},
        ],
      }).select().single();
      return CabinRequest.fromJson(row);
    } on PostgrestException catch (e) {
      final off = RegExp(r'ITEM_UNAVAILABLE:(.+)').firstMatch(e.message);
      if (off != null) throw ItemUnavailable(off.group(1)!.trim());
      throw e.message.contains('NO_ACTIVE_FLIGHT') ? RequestError.noFlight : RequestError.other;
    }
  }

  /// 승무원이 확인하기 전(접수됨)일 때만 취소. 취소했으면 true
  Future<bool> cancelRequest(String id) async {
    final rows = await _db.from('requests').delete().eq('id', id).eq('status', 'pending').select();
    return rows.isNotEmpty;
  }
}

enum RequestError implements Exception { noFlight, other }

/// 보내려던 항목이 그 사이 품절됨 (서버 ITEM_UNAVAILABLE:<이름>, v4 5단계). [name]은 한국어 항목 이름 또는 기내식 값
class ItemUnavailable implements Exception {
  const ItemUnavailable(this.name);
  final String name;
}

/// 지금 제공하지 않는 항목 (운영 페이지의 품절·제공 중단, public.catalog_status)
class Unavailable {
  const Unavailable({this.items = const {}, this.meals = const {}});
  static const none = Unavailable();
  final Set<String> items; // 'drink|커피'
  final Set<String> meals; // '첫 번째 식사 · 비빔밥'
  bool item(String category, String name) => items.contains('$category|$name');
  bool meal(String value) => meals.contains(value);
}

/// 서버 함수가 돌려준 이유 (SEAT_TAKEN 등)
enum BookingError implements Exception {
  seatTaken,
  notOpen,
  cannotCancel,
  other;

  static BookingError from(String msg) => msg.contains('SEAT_TAKEN')
      ? seatTaken
      : msg.contains('FLIGHT_NOT_OPEN')
          ? notOpen
          : msg.contains('CANNOT_CANCEL')
              ? cannotCancel
              : other;
}

/// (시연 브랜치) 좌석 QR 값 — ?tail=HL8250&seat=30C
class QrSeat {
  const QrSeat(this.tail, this.seat);
  final String tail;
  final String seat;

  static final _seatRe = RegExp(r'^[1-9][0-9]{0,2}[A-Z]$');

  /// 주소에서 읽기. 둘 다 올바를 때만
  static QrSeat? fromUri(Uri u) {
    final tail = (u.queryParameters['tail'] ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
    final seat = (u.queryParameters['seat'] ?? '').toUpperCase().replaceAll(RegExp(r'\s'), '');
    if (tail.isEmpty || tail.length > 10 || !_seatRe.hasMatch(seat)) return null;
    return QrSeat(tail, seat);
  }
}
