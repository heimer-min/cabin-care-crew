/// 기내식 메뉴 (시연용 예시) — 승객 웹(passenger-web/app.js MEALS, i18n.js)과 같은 내용.
/// 서버에는 한국어 `'$course · $name'`을 저장한다(예: '첫 번째 식사 · 비빔밥'). 사진은 이 패키지의 assets/meals/.
/// 이 파일은 승객 웹 데이터에서 만들었다 — 메뉴를 바꾸면 웹과 함께 바꿀 것.
class Meal {
  const Meal({
    required this.index,
    required this.course,
    required this.kind,
    required this.name,
    required this.about,
    required this.ingredients,
    required this.allergens,
    required this.en,
  });

  final int index;
  final String course; // 첫 번째 식사
  final String kind; // 한식
  final String name; // 비빔밥
  final String about; // 요리 소개
  final List<String> ingredients;
  final List<String> allergens;
  final MealText en;

  /// 서버에 저장하는 값 (승객 웹과 같음)
  String get serverValue => '$course · $name';

  /// 사진 (Image.asset(meal.image, package: 'cabin_core'))
  String get image => 'assets/meals/meal-$index.webp';
}

class MealText {
  const MealText({
    required this.course,
    required this.kind,
    required this.name,
    required this.about,
    required this.ingredients,
    required this.allergens,
  });
  final String course, kind, name, about;
  final List<String> ingredients, allergens;
}

const mealCatalog = [
  Meal(
    index: 0,
    course: '첫 번째 식사',
    kind: '한식',
    name: '비빔밥',
    about: '따뜻한 쌀밥 위에 데친·볶은 나물, 볶은 소고기, 달걀 프라이를 올린 한국의 대표 요리입니다. 함께 나오는 고추장(매콤달콤한 붉은 양념)과 참기름을 넣고 모든 재료를 골고루 비벼서 드세요. 고추장은 매운 편이라 처음이라면 조금씩 넣어 보세요.',
    ingredients: ['쌀밥', '소고기 볶음', '고사리', '도라지', '콩나물', '시금치', '애호박', '달걀 프라이', '고추장', '참기름'],
    allergens: ['쇠고기', '대두', '밀', '난류(달걀)'],
    en: MealText(
      course: '1st meal',
      kind: 'Korean',
      name: 'Bibimbap (mixed rice with beef and vegetables)',
      about: 'A signature Korean dish: warm rice topped with seasoned vegetables, stir-fried beef and a fried egg. Add the gochujang (a sweet and spicy red chili paste) and sesame oil, then mix everything together before eating. The paste can be spicy, so add a little at a time if it is your first try.',
      ingredients: [
        'steamed rice',
        'stir-fried beef',
        'bracken fern',
        'bellflower root',
        'soybean sprouts',
        'spinach',
        'zucchini',
        'fried egg',
        'gochujang (chili paste)',
        'sesame oil',
      ],
      allergens: ['Beef', 'Soy', 'Wheat', 'Egg'],
    ),
  ),
  Meal(
    index: 1,
    course: '첫 번째 식사',
    kind: '양식',
    name: '소고기 스튜(굴라시)와 으깬 감자',
    about: '헝가리에서 유래한 요리로, 소고기를 파프리카와 토마토에 푹 끓인 진한 스튜입니다. 부드러운 으깬 감자와 함께 먹으며, 맵지 않고 풍미가 깊습니다.',
    ingredients: ['소고기', '양파', '파프리카', '토마토', '마늘', '감자', '버터', '우유', '생크림'],
    allergens: ['쇠고기', '토마토', '우유', '밀'],
    en: MealText(
      course: '1st meal',
      kind: 'Western',
      name: 'Beef goulash with mashed potatoes',
      about: 'A dish from Hungary: beef slowly stewed with paprika and tomato into a rich, hearty stew, served with soft mashed potatoes. It is not spicy, with a deep, savory flavor.',
      ingredients: ['beef', 'onion', 'paprika', 'tomato', 'garlic', 'potato', 'butter', 'milk', 'fresh cream'],
      allergens: ['Beef', 'tomato', 'milk', 'Wheat'],
    ),
  ),
  Meal(
    index: 2,
    course: '첫 번째 식사',
    kind: '아시아식',
    name: '두부커리와 쌀밥',
    about: '두부와 채소를 코코넛 밀크가 들어간 카레 소스에 끓여 쌀밥과 함께 먹는 요리입니다. 향신료 향이 은은하고 부드러우며, 맵기는 순한 편입니다.',
    ingredients: ['두부', '감자', '당근', '양파', '코코넛 밀크', '카레 소스', '쌀밥'],
    allergens: ['대두', '밀'],
    en: MealText(
      course: '1st meal',
      kind: 'Asian',
      name: 'Tofu curry with rice',
      about: 'Tofu and vegetables simmered in a curry sauce made with coconut milk and served with steamed rice. It has a gentle spice aroma, a creamy texture and a mild heat.',
      ingredients: ['tofu', 'potato', 'carrot', 'onion', 'coconut milk', 'curry sauce', 'steamed rice'],
      allergens: ['Soy', 'Wheat'],
    ),
  ),
  Meal(
    index: 3,
    course: '두 번째 식사',
    kind: '한식',
    name: '잡채밥',
    about: '고구마 전분으로 만든 투명하고 쫄깃한 면(당면)을 간장 양념에 돼지고기·채소와 볶아 밥 위에 올린 한국 요리입니다. 달콤짭짤하고 맵지 않습니다.',
    ingredients: ['당면', '돼지고기', '시금치', '당근', '양파', '목이버섯', '간장', '참기름', '쌀밥'],
    allergens: ['돼지고기', '대두', '밀'],
    en: MealText(
      course: '2nd meal',
      kind: 'Korean',
      name: 'Japchae rice (glass noodles with pork and vegetables on rice)',
      about: 'A Korean dish of chewy, translucent sweet-potato starch noodles stir-fried with pork and vegetables in a soy-based sauce, served over rice. Sweet and savory, and not spicy.',
      ingredients: ['glass noodles', 'pork', 'spinach', 'carrot', 'onion', 'wood ear mushroom', 'soy sauce', 'sesame oil', 'steamed rice'],
      allergens: ['pork', 'Soy', 'Wheat'],
    ),
  ),
  Meal(
    index: 4,
    course: '두 번째 식사',
    kind: '중식',
    name: '블랙빈소스의 소고기 요리와 달걀 볶음밥',
    about: '소고기와 피망을 발효시킨 검은콩 소스로 볶은 중국식 요리입니다. 짭짤하고 향이 진하며, 고슬고슬한 달걀볶음밥과 함께 먹습니다.',
    ingredients: ['소고기', '피망', '양파', '마늘', '블랙빈 소스(발효 검은콩)', '달걀', '쌀밥', '대파'],
    allergens: ['쇠고기', '대두', '밀', '난류(달걀)'],
    en: MealText(
      course: '2nd meal',
      kind: 'Chinese',
      name: 'Beef in black bean sauce with egg fried rice',
      about: 'A Chinese-style dish of beef and bell pepper stir-fried in a sauce made from fermented black beans. Salty with a strong aroma, served with fluffy egg fried rice.',
      ingredients: [
        'beef',
        'bell pepper',
        'onion',
        'garlic',
        'black bean sauce (fermented black soybeans)',
        'egg',
        'steamed rice',
        'green onion',
      ],
      allergens: ['Beef', 'Soy', 'Wheat', 'Egg'],
    ),
  ),
];
