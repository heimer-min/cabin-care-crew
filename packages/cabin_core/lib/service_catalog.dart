/// 기내 서비스 목록 — 승객 웹(passenger-web/app.js의 SERVICES)과 같은 내용.
/// 서버에는 항상 이 한국어 값(category_label·item)을 저장하고, 화면에서만 번역한다.
class ServiceCategory {
  const ServiceCategory(this.id, this.emoji, this.label, this.subtitle, this.items, {this.hasQty = false});

  final String id; // drink · comfort · meal · duty · other
  final String emoji;
  final String label;
  final String subtitle;
  final List<String> items;

  /// 항목마다 수량을 고르는 서비스 (문의 성격이면 false → 여러 개 선택, 각 1)
  final bool hasQty;
}

const serviceCatalog = [
  ServiceCategory('drink', '☕', '음료 및 다과', '물·주스·커피 등', ['생수', '탄산음료', '주스', '커피', '차', '기타 음료'], hasQty: true),
  ServiceCategory('comfort', '🛏️', '편의용품', '담요·베개 등', ['담요', '베개', '안대', '귀마개', '기타 용품'], hasQty: true),
  ServiceCategory('meal', '🍽️', '기내식 문의', '메뉴 및 식사 문의', ['제공 메뉴 문의', '식사 시점 문의', '메뉴 변경 가능 여부', '알레르기 문의', '기타 식사 문의']),
  ServiceCategory('duty', '🛍️', '면세품 문의', '상품 및 재고 문의', ['상품 정보', '재고 여부', '가격 문의', '구매 절차', '기타 문의']),
  ServiceCategory('other', '💬', '기타 요청', '그 외 필요한 사항', ['좌석·시설 문의', '기내 환경 문의', '서비스 문의', '의약품 요청', '기타']),
];

ServiceCategory? serviceById(String id) {
  for (final c in serviceCatalog) {
    if (c.id == id) return c;
  }
  return null;
}
