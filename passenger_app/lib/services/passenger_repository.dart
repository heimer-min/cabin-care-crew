import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 고객 앱이 서버와 주고받는 것 — 회원(로그인·가입), 운항 스케줄, 좌석, 예약
/// 규칙(좌석 중복·본인 예약·결제 금액)은 서버 함수가 지키고, 앱은 결과만 보여 준다.
class PassengerRepository {
  PassengerRepository(this._db);
  final SupabaseClient _db;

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
  Future<List<Flight>> upcomingFlights() async {
    final today = DateTime.now();
    final from = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final rows = await _db
        .from('flights')
        .select()
        .gte('flight_date', from)
        .not('origin', 'is', null)
        .not('flight_no', 'like', 'ZZ%') // 점검용 편명(ZZ…)은 고객에게 보이지 않게
        .order('dep_time', ascending: true)
        .limit(500);
    return rows.map(Flight.fromJson).toList();
  }

  /// 팔린 좌석 번호 (다른 승객 정보는 오지 않음)
  Future<Set<String>> takenSeats(String flightUid) async {
    final rows = await _db.rpc('taken_seats', params: {'p_flight_uid': flightUid}) as List;
    return rows.map((e) => e.toString()).toSet();
  }

  // ---------- 예약 ----------
  /// 내 예약 (운항편 포함), 최근 산 것부터
  Future<List<Booking>> myBookings() async {
    final rows = await _db.from('bookings').select('*, flight:flights(*)').order('created_at', ascending: false);
    return rows.map(Booking.fromJson).toList();
  }

  Future<Booking> bookingById(String id) async =>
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

  Future<void> cancel(String bookingId) async {
    try {
      await _db.rpc('cancel_ticket', params: {'p_id': bookingId});
      bookingsChanged.value++;
    } on PostgrestException catch (e) {
      throw BookingError.from(e.message);
    }
  }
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
