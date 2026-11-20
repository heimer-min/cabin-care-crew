// (시연 브랜치) QR 사이트에서 Flutter 요청 화면을 마치고 HTML 티켓 화면으로 돌아가기 — UI_SPEC 7.5
// 웹이면 브라우저 '뒤로'(티켓 화면이 그대로 남아 있음), 앱(안드로이드·iOS)에서는 아무것도 안 함
export 'qr_nav_stub.dart' if (dart.library.js_interop) 'qr_nav_web.dart';
