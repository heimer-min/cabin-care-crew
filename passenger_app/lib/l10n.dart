import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 고객 앱 문구 (docs/UI_SPEC.md 4.6). 우선 한국어·English.
/// 서버에 저장하는 값(서비스·항목 이름)은 번역하지 않는다 — 화면 글자만.
class L {
  L._();

  static const langs = [('ko', '한국어', null), ('en', 'English', null)];
  static final lang = ValueNotifier<String>('ko');
  static const _key = 'cabin-care-passenger-lang';

  static bool get en => lang.value == 'en';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getString(_key);
    final sys = PlatformDispatcher.instance.locale.languageCode;
    lang.value = saved ?? (sys == 'ko' ? 'ko' : 'en');
  }

  static Future<void> set(String v) async {
    lang.value = v;
    (await SharedPreferences.getInstance()).setString(_key, v);
  }

  static String langName(String code) => langs.firstWhere((l) => l.$1 == code).$2;

  /// 문구. {n} 같은 자리는 vars로 바꾼다
  static String t(String key, [Map<String, Object>? vars]) {
    var s = (_s[lang.value] ?? _s['ko']!)[key] ?? _s['ko']![key] ?? key;
    vars?.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  // ---------- 형식 ----------
  static const _wdKo = ['월', '화', '수', '목', '금', '토', '일'];
  static const _wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _monEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// 11월 20일 (금) / Nov 20 (Fri)
  static String date(DateTime d) =>
      en ? '${_monEn[d.month - 1]} ${d.day} (${_wdEn[d.weekday - 1]})' : '${d.month}월 ${d.day}일 (${_wdKo[d.weekday - 1]})';

  /// 날짜 칩: 11/20 (금)
  static String shortDate(DateTime d) => '${d.month}/${d.day} (${(en ? _wdEn : _wdKo)[d.weekday - 1]})';

  /// 09:05
  static String time(DateTime? t) => t == null ? '--:--' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// 2시간 25분 / 2h 25m
  static String duration(Duration d) {
    final h = d.inMinutes ~/ 60, m = d.inMinutes % 60;
    if (en) return '${h > 0 ? '${h}h ' : ''}${m}m'.trim();
    return '${h > 0 ? '$h시간 ' : ''}$m분'.trim();
  }

  /// 280,000원 / KRW 280,000
  static String price(int won) {
    final s = won.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return en ? 'KRW $s' : '$s원';
  }

  // ---------- 서비스·항목 이름 (화면에만 번역, 서버에는 한국어) ----------
  /// [이름, 설명]
  static (String, String) svc(String id) {
    final c = serviceById(id);
    if (en) return _svcEn[id] ?? (c?.label ?? id, c?.subtitle ?? '');
    return (c?.label ?? id, c?.subtitle ?? '');
  }

  static String item(String ko) => en ? (_itemEn[ko] ?? ko) : ko;

  /// 서버 값('첫 번째 식사 · 비빔밥')을 화면 언어로
  static String mealText(String? serverValue) {
    if (serverValue == null) return '';
    for (final m in mealCatalog) {
      if (m.serverValue == serverValue) return en ? '${m.en.course} · ${m.en.name}' : serverValue;
    }
    return serverValue;
  }

  static String status(RequestStatus s) => en
      ? switch (s) {
          RequestStatus.pending => 'Received',
          RequestStatus.inProgress => 'In progress',
          RequestStatus.done => 'Done',
        }
      : s.label;

  static const _svcEn = {
    'drink': ('Drinks & snacks', 'Water, juice, coffee, etc.'),
    'comfort': ('Comfort items', 'Blankets, pillows, etc.'),
    'meal': ('Meal inquiry', 'Menu & meal questions'),
    'duty': ('Duty-free inquiry', 'Products & stock'),
    'other': ('Other requests', 'Anything else you need'),
  };
  static const _itemEn = {
    '생수': 'Water',
    '탄산음료': 'Soft drink',
    '주스': 'Juice',
    '커피': 'Coffee',
    '차': 'Tea',
    '기타 음료': 'Other drink',
    '담요': 'Blanket',
    '베개': 'Pillow',
    '안대': 'Eye mask',
    '귀마개': 'Earplugs',
    '기타 용품': 'Other item',
    '제공 메뉴 문의': 'Ask about the menu',
    '식사 시점 문의': 'Ask about meal timing',
    '메뉴 변경 가능 여부': 'Can I change my meal?',
    '알레르기 문의': 'Allergy question',
    '기타 식사 문의': 'Other meal question',
    '상품 정보': 'Product info',
    '재고 여부': 'Stock availability',
    '가격 문의': 'Price inquiry',
    '구매 절차': 'How to buy',
    '기타 문의': 'Other inquiry',
    '좌석·시설 문의': 'Seat / facilities',
    '기내 환경 문의': 'Cabin environment',
    '서비스 문의': 'Service inquiry',
    '기타': 'Other',
  };

  static const Map<String, Map<String, String>> _s = {
    'ko': {
      'brandSub': 'AIRLINE',
      'loginTitle': '즐거운 여행의 시작',
      'loginDesc': '로그인하고 티켓을 확인하세요.',
      'signupTitle': '회원가입',
      'signupDesc': '가입하고 항공권을 예약하세요.',
      'email': '이메일',
      'password': '비밀번호',
      'passwordHint': '6자 이상',
      'name': '이름',
      'nameHint': '탑승객 이름으로 쓰입니다',
      'login': '로그인',
      'signup': '가입하기',
      'toSignup': '처음이신가요? 회원가입',
      'toLogin': '이미 회원이신가요? 로그인',
      'eWrong': '이메일 또는 비밀번호가 맞지 않습니다.',
      'eExists': '이미 가입된 이메일입니다.',
      'eEmail': '이메일 형식을 확인해 주세요.',
      'ePassword': '비밀번호는 6자 이상이어야 합니다.',
      'eName': '이름을 입력해 주세요.',
      'eNetwork': '연결에 실패했습니다. 네트워크를 확인해 주세요.',
      'logout': '로그아웃',
      'hello': '안녕하세요, {name}님',
      'helloNoName': '안녕하세요',
      'upcomingCount': '예정된 여행 {n}건',
      'upcoming': 'UPCOMING',
      'past': 'PAST',
      'noTickets': '아직 예약한 티켓이 없습니다',
      'noTicketsDesc': '항공편을 찾아 첫 여행을 예약해 보세요.',
      'findFlights': '✈ 항공편 찾기',
      'loadFail': '불러오지 못했습니다. 아래로 당겨 다시 시도해 주세요.',
      'seat': '좌석',
      'pnr': '예약번호',
      'whereTo': '어디로 떠나시나요?',
      'from': '출발',
      'to': '도착',
      'swap': '출발·도착 바꾸기',
      'noFlightsDay': '이 날짜에는 운항편이 없습니다.',
      'soldOut': '판매 종료',
      'pickSeat': '좌석을 선택해 주세요',
      'legendFree': '선택 가능',
      'legendMine': '선택됨',
      'legendTaken': '판매됨',
      'next': '다음',
      'seatAndPrice': '좌석 {seat} · {price}',
      'noSeatYet': '좌석을 선택해 주세요',
      'checkoutTitle': '결제 정보 확인',
      'flightNo': '편명',
      'dateLabel': '날짜',
      'route': '구간',
      'amount': '금액',
      'passenger': '탑승객 이름',
      'demoPay': '시연용 결제입니다. 실제 결제가 이루어지지 않으며 카드 정보를 받지 않습니다.',
      'pay': '결제하기 (시연)',
      'paying': '결제 중…',
      'eSeatTaken': '방금 다른 분이 이 좌석을 예약했습니다. 다른 좌석을 선택해 주세요.',
      'eNotOpen': '이 항공편은 더 이상 예약할 수 없습니다.',
      'ePayFail': '결제하지 못했습니다. 잠시 후 다시 시도해 주세요.',
      'issued': '티켓이 발급되었습니다',
      'viewTicket': '티켓 보기',
      'boardingPass': 'BOARDING PASS',
      'service': '🛎 기내 서비스 요청',
      'serviceLater': '비행이 시작되면 좌석에서 기내 서비스를 요청할 수 있습니다.',
            'serviceEnded': '종료된 비행입니다.',
      'serviceCancelled': '취소된 예약입니다.',
      'cancelBooking': '예약 취소',
      'cancelAsk': '예약을 취소할까요?',
      'close': '닫기',
      'cancelled': '예약이 취소되었습니다.',
      'eCancel': '취소할 수 없습니다. 이미 출발했거나 취소된 예약입니다.',
      'sScheduled': '예정',
      'sActive': '운항 중',
      'sClosed': '지난 여행',
      'sCancelled': '취소됨',
      'holoHint': '✨ 카드를 손가락으로 움직여 보세요',
      'aiEntry': '💬 AI에게 말로 요청하기',
      'aiEntrySub': '원하는 것을 편하게 말해 보세요. 어느 언어든 괜찮아요.',
      'aiOff': '현재 이용할 수 없습니다',
      'aiTitle': 'AI 기내 도우미',
      'aiHello': '무엇을 도와드릴까요? 필요한 것을 말씀하시거나 기내식·항공편에 대해 물어보세요.',
      'aiEx1': '커피 두 잔이랑 담요 하나요',
      'aiEx2': '비빔밥에 뭐가 들어가요?',
      'aiEx3': '도착은 몇 시예요?',
      'aiThinking': '답을 준비하고 있어요…',
      'aiRequest': 'REQUEST',
      'aiSendThis': '이대로 요청하기 →',
      'aiEmergency': '⚠️ 즉시 좌석의 승무원 호출 버튼을 눌러 주세요',
      'aiInput': '메시지를 입력하세요',
      'aiNote': 'AI 답변은 참고용입니다. 요청은 확인 버튼을 눌러야 전달됩니다.',
      'aiTooMany': '잠시 후 다시 시도해 주세요. (1분에 10번까지)',
      'aiDown': 'AI 도우미에 연결할 수 없습니다. 기존 요청 화면을 이용해 주세요.',
      'aiLogin': '다시 로그인해 주세요.',
      'svcTitle': '무엇을 도와드릴까요?',
      'svcSub': '{flight} · 좌석 {seat}',
      'cartHead': '담은 요청 {n}개',
      'cartGo': '요청 확인하기 →',
      'remove': '빼기',
      'add': '담기',
      'pickQty': '필요한 항목의 수량을 정해 주세요. 여러 항목을 함께 담을 수 있습니다.',
      'pickMulti': '문의할 내용을 선택해 주세요. 여러 개를 고를 수 있습니다.',
      'mealPickTitle': '🍽️ 문의할 메뉴',
      'mealInfo': 'ⓘ 요리 소개·재료',
      'sheetAbout': '이 요리는요',
      'sheetIng': '주요 재료',
      'sheetAll': '알레르기 유발 성분',
      'sheetNote': '※ 안내해 드리는 재료는 예시이며 실제와 다를 수 있습니다. 알레르기가 있으신 경우 승무원에게 꼭 확인해 주시기 바랍니다.',
      'aOpt': '요청 항목을 선택해 주세요.',
      'aMeal': '문의할 기내식 메뉴를 선택해 주세요.',
      'aCartFull': '한 번에 최대 10가지까지 요청할 수 있습니다.',
      'reviewTitle': '요청 내용을 확인해 주세요',
      'items': '요청 항목',
      'note': '추가 요청 사항 (선택)',
      'notePh': '예: 얼음은 빼주세요. 가능할 때 부탁드립니다.',
      'noteWarn': '※ 추가 요청 사항은 번역되지 않고 입력하신 그대로 승무원에게 전달됩니다.',
      'sendNote': '요청을 보내시면 승무원에게 바로 전달됩니다.',
      'send': '요청 보내기 →',
      'sending': '보내는 중…',
      'sent': '요청이 전달되었습니다',
      'eGone': '운항 중인 항공편이 없어 요청을 보낼 수 없습니다.',
      'eSend': '요청을 보내지 못했습니다. 네트워크를 확인하고 다시 시도해 주세요.',
      'myRequests': 'MY REQUESTS',
      'by': '담당',
      'cancelReq': '취소',
      'cancelReqAsk': '{x} 요청을 취소할까요?',
      'eCancelLate': '승무원이 이미 요청을 확인해 취소할 수 없습니다.',
      'yes': '요청 취소',
    },
    'en': {
      'brandSub': 'AIRLINE',
      'loginTitle': 'Your journey starts here',
      'loginDesc': 'Sign in to see your tickets.',
      'signupTitle': 'Create account',
      'signupDesc': 'Sign up to book your flights.',
      'email': 'Email',
      'password': 'Password',
      'passwordHint': 'At least 6 characters',
      'name': 'Name',
      'nameHint': 'Used as the passenger name',
      'login': 'Sign in',
      'signup': 'Sign up',
      'toSignup': 'New here? Create an account',
      'toLogin': 'Already a member? Sign in',
      'eWrong': 'The email or password is incorrect.',
      'eExists': 'This email is already registered.',
      'eEmail': 'Please check the email format.',
      'ePassword': 'The password must be at least 6 characters.',
      'eName': 'Please enter your name.',
      'eNetwork': 'Connection failed. Please check your network.',
      'logout': 'Sign out',
      'hello': 'Hello, {name}',
      'helloNoName': 'Hello',
      'upcomingCount': '{n} upcoming trip(s)',
      'upcoming': 'UPCOMING',
      'past': 'PAST',
      'noTickets': 'No tickets yet',
      'noTicketsDesc': 'Find a flight and book your first trip.',
      'findFlights': '✈ Find flights',
      'loadFail': 'Could not load. Pull down to try again.',
      'seat': 'Seat',
      'pnr': 'Booking ref.',
      'whereTo': 'Where are you going?',
      'from': 'From',
      'to': 'To',
      'swap': 'Swap origin and destination',
      'noFlightsDay': 'No flights on this date.',
      'soldOut': 'Closed',
      'pickSeat': 'Choose your seat',
      'legendFree': 'Available',
      'legendMine': 'Selected',
      'legendTaken': 'Taken',
      'next': 'Next',
      'seatAndPrice': 'Seat {seat} · {price}',
      'noSeatYet': 'Choose a seat',
      'checkoutTitle': 'Review & pay',
      'flightNo': 'Flight',
      'dateLabel': 'Date',
      'route': 'Route',
      'amount': 'Amount',
      'passenger': 'Passenger name',
      'demoPay': 'This is a demo payment. No real payment is made and no card details are collected.',
      'pay': 'Pay (demo)',
      'paying': 'Processing…',
      'eSeatTaken': 'Someone just booked this seat. Please choose another one.',
      'eNotOpen': 'This flight can no longer be booked.',
      'ePayFail': 'Payment failed. Please try again shortly.',
      'issued': 'Your ticket has been issued',
      'viewTicket': 'View ticket',
      'boardingPass': 'BOARDING PASS',
      'service': '🛎 Request in-flight service',
      'serviceLater': 'Once the flight starts, you can request in-flight service from your seat.',
            'serviceEnded': 'This flight has ended.',
      'serviceCancelled': 'This booking has been cancelled.',
      'cancelBooking': 'Cancel booking',
      'cancelAsk': 'Cancel this booking?',
      'close': 'Close',
      'cancelled': 'Your booking has been cancelled.',
      'eCancel': 'This booking cannot be cancelled. The flight has departed or it was already cancelled.',
      'sScheduled': 'Scheduled',
      'sActive': 'In flight',
      'sClosed': 'Past trip',
      'sCancelled': 'Cancelled',
      'holoHint': '✨ Drag the card with your finger',
      'aiEntry': '💬 Tell the AI what you need',
      'aiEntrySub': 'Just say it in your own words, in any language.',
      'aiOff': 'Not available right now',
      'aiTitle': 'AI cabin assistant',
      'aiHello': 'How can I help? Tell me what you need, or ask about meals or your flight.',
      'aiEx1': 'Two waters and an eye mask, please',
      'aiEx2': "What's in the bibimbap?",
      'aiEx3': 'When do we arrive?',
      'aiThinking': 'Preparing an answer…',
      'aiRequest': 'REQUEST',
      'aiSendThis': 'Request this →',
      'aiEmergency': '⚠️ Please press the crew call button at your seat right away',
      'aiInput': 'Type a message',
      'aiNote': 'AI answers are for reference. Nothing is sent until you confirm.',
      'aiTooMany': 'Please try again in a moment. (Up to 10 per minute)',
      'aiDown': 'Cannot reach the AI assistant. Please use the regular request screen.',
      'aiLogin': 'Please sign in again.',
      'svcTitle': 'How can we help you?',
      'svcSub': '{flight} · Seat {seat}',
      'cartHead': 'Your list ({n})',
      'cartGo': 'Review request →',
      'remove': 'Remove',
      'add': 'Add',
      'pickQty': 'Set the quantity for each item you need. You can add several items together.',
      'pickMulti': 'Choose what you would like to ask about. You can select more than one.',
      'mealPickTitle': '🍽️ Meal you are asking about',
      'mealInfo': 'ⓘ About this dish',
      'sheetAbout': 'About this dish',
      'sheetIng': 'Main ingredients',
      'sheetAll': 'Allergens',
      'sheetNote': '※ Ingredients shown are examples and may differ from the actual meal. If you have an allergy, please be sure to check with the crew.',
      'aOpt': 'Please choose a request.',
      'aMeal': 'Please choose the meal you are asking about.',
      'aCartFull': 'You can request up to 10 items at once.',
      'reviewTitle': 'Please review your request',
      'items': 'Requests',
      'note': 'Additional notes (optional)',
      'notePh': 'e.g. No ice, please. Whenever convenient.',
      'noteWarn': '※ Additional notes are not translated; the crew will see them exactly as you type them.',
      'sendNote': 'Your request will be sent to the crew right away.',
      'send': 'Send request →',
      'sending': 'Sending…',
      'sent': 'Your request has been sent',
      'eGone': 'There is no flight in service, so the request could not be sent.',
      'eSend': 'The request could not be sent. Please check your network and try again.',
      'myRequests': 'MY REQUESTS',
      'by': 'Handled by',
      'cancelReq': 'Cancel',
      'cancelReqAsk': 'Cancel this request: {x}?',
      'eCancelLate': 'The crew has already seen this request, so it cannot be cancelled.',
      'yes': 'Cancel request',
    },
  };
}
