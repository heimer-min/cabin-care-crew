import 'dart:js_interop';

@JS('history.length')
external int get _historyLength;

@JS('history.back')
external void _back();

@JS('location.replace')
external void _replace(JSString url);

/// 브라우저 '뒤로' → HTML 티켓 화면(그대로 남아 있음). 기록이 없으면(주소로 바로 열었으면) [fallback]으로
void backToTicket(String fallback) {
  if (_historyLength > 1) {
    _back();
  } else {
    _replace(fallback.toJS);
  }
}
