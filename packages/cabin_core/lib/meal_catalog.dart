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
    this.localized = const {},
  });

  final int index;
  final String course; // 첫 번째 식사
  final String kind; // 한식
  final String name; // 비빔밥
  final String about; // 요리 소개
  final List<String> ingredients;
  final List<String> allergens;
  final MealText en;
  final Map<String, MealText> localized;

  /// 서버에 저장하는 값 (승객 웹과 같음)
  String get serverValue => '$course · $name';

  /// 사진 (Image.asset(meal.image, package: 'cabin_core'))
  String get image => 'assets/meals/meal-$index.webp';

  /// 지정 언어의 메뉴 문구 (없으면 영어, 한국어는 원문)
  MealText textFor(String lang) {
    if (lang == 'ko') {
      return MealText(course: course, kind: kind, name: name, about: about, ingredients: ingredients, allergens: allergens);
    }
    if (lang == 'en') return en;
    return localized[lang] ?? en;
  }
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
    localized: {
      'ja': MealText(
        course: '1回目の食事',
        kind: '韓国料理',
        name: 'ビビンバ（牛肉と野菜のまぜごはん）',
        about: '温かいご飯に、ナムル（味付け野菜）、牛肉の炒め物、目玉焼きをのせた韓国の代表的な料理です。付属のコチュジャン（甘辛い赤い味噌）とごま油を加え、全体をよく混ぜてお召し上がりください。コチュジャンは辛めなので、初めての方は少しずつ加えてください。',
        ingredients: ['ご飯', '牛肉炒め', 'ワラビ', 'キキョウの根', 'もやし', 'ほうれん草', 'ズッキーニ', '目玉焼き', 'コチュジャン', 'ごま油'],
        allergens: ['牛肉', '大豆', '小麦', '卵'],
      ),
      'zh': MealText(
        course: '第一餐',
        kind: '韩餐',
        name: '石锅拌饭（牛肉蔬菜拌饭）',
        about: '韩国代表性料理：热米饭上铺着调味蔬菜、炒牛肉和一个煎蛋。请加入附带的韩式辣酱（甜辣的红色酱料）和香油，将所有食材拌匀后食用。辣酱偏辣，第一次吃的话请一点一点加。',
        ingredients: ['米饭', '炒牛肉', '蕨菜', '桔梗根', '豆芽', '菠菜', '西葫芦', '煎蛋', '韩式辣酱', '香油'],
        allergens: ['牛肉', '大豆', '小麦', '蛋类'],
      ),
      'fr': MealText(
        course: '1er repas',
        kind: 'Coréen',
        name: 'Bibimbap (riz mélangé au bœuf et aux légumes)',
        about: 'Un plat emblématique coréen : du riz chaud garni de légumes assaisonnés, de bœuf sauté et d’un œuf au plat. Ajoutez le gochujang (pâte de piment rouge sucrée-pimentée) et l’huile de sésame, puis mélangez bien le tout avant de manger. La pâte est assez piquante : si c’est votre première fois, ajoutez-en peu à peu.',
        ingredients: ['riz blanc', 'bœuf sauté', 'fougère', 'racine de platycodon', 'germes de soja', 'épinards', 'courgette', 'œuf au plat', 'gochujang (pâte de piment)', 'huile de sésame'],
        allergens: ['Bœuf', 'Soja', 'Blé', 'Œufs'],
      ),
      'de': MealText(
        course: '1. Mahlzeit',
        kind: 'Koreanisch',
        name: 'Bibimbap (Reis mit Rindfleisch und Gemüse zum Vermischen)',
        about: 'Ein typisch koreanisches Gericht: warmer Reis mit gewürztem Gemüse, gebratenem Rindfleisch und einem Spiegelei. Geben Sie die Gochujang (süß-scharfe rote Chilipaste) und das Sesamöl dazu und vermengen Sie alles gut, bevor Sie essen. Die Paste ist eher scharf – dosieren Sie beim ersten Mal vorsichtig.',
        ingredients: ['gedämpfter Reis', 'gebratenes Rindfleisch', 'Adlerfarn', 'Ballonblumenwurzel', 'Sojasprossen', 'Spinat', 'Zucchini', 'Spiegelei', 'Gochujang (Chilipaste)', 'Sesamöl'],
        allergens: ['Rindfleisch', 'Soja', 'Weizen', 'Eier'],
      ),
      'es': MealText(
        course: '1.ª comida',
        kind: 'Coreano',
        name: 'Bibimbap (arroz mezclado con ternera y verduras)',
        about: 'Un plato típico coreano: arroz caliente con verduras aliñadas, ternera salteada y un huevo frito. Añada el gochujang (pasta de chile roja, dulce y picante) y el aceite de sésamo, y mezcle bien todo antes de comer. La pasta pica bastante, así que si es la primera vez, échela poco a poco.',
        ingredients: ['arroz blanco', 'ternera salteada', 'helecho', 'raíz de platycodon', 'brotes de soja', 'espinacas', 'calabacín', 'huevo frito', 'gochujang (pasta de chile)', 'aceite de sésamo'],
        allergens: ['Ternera', 'Soja', 'Trigo', 'Huevos'],
      ),
    },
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
    localized: {
      'ja': MealText(
        course: '1回目の食事',
        kind: '洋食',
        name: '牛肉のグヤーシュ（シチュー）とマッシュポテト',
        about: 'ハンガリー発祥の料理で、牛肉をパプリカとトマトでじっくり煮込んだ濃厚なシチューです。なめらかなマッシュポテトと一緒にどうぞ。辛くなく、コクのある味わいです。',
        ingredients: ['牛肉', '玉ねぎ', 'パプリカ', 'トマト', 'にんにく', 'じゃがいも', 'バター', '牛乳', '生クリーム'],
        allergens: ['牛肉', 'トマト', '牛乳', '小麦'],
      ),
      'zh': MealText(
        course: '第一餐',
        kind: '西餐',
        name: '匈牙利炖牛肉配土豆泥',
        about: '源自匈牙利的料理：牛肉与甜椒、番茄慢炖成浓郁的炖菜，搭配柔滑的土豆泥食用。不辣，味道醇厚。',
        ingredients: ['牛肉', '洋葱', '甜椒', '番茄', '大蒜', '土豆', '黄油', '牛奶', '鲜奶油'],
        allergens: ['牛肉', '番茄', '牛奶', '小麦'],
      ),
      'fr': MealText(
        course: '1er repas',
        kind: 'Occidental',
        name: 'Goulasch de bœuf et purée de pommes de terre',
        about: 'Un plat d’origine hongroise : du bœuf longuement mijoté avec du paprika et des tomates en un ragoût riche et copieux, servi avec une purée onctueuse. Il n’est pas piquant, avec une saveur profonde.',
        ingredients: ['bœuf', 'oignon', 'paprika', 'tomate', 'ail', 'pomme de terre', 'beurre', 'lait', 'crème fraîche'],
        allergens: ['Bœuf', 'tomate', 'lait', 'Blé'],
      ),
      'de': MealText(
        course: '1. Mahlzeit',
        kind: 'Westlich',
        name: 'Rindergulasch mit Kartoffelpüree',
        about: 'Ein Gericht aus Ungarn: Rindfleisch, lange mit Paprika und Tomaten zu einem kräftigen Eintopf geschmort, dazu cremiges Kartoffelpüree. Nicht scharf, mit tiefem, herzhaftem Geschmack.',
        ingredients: ['Rindfleisch', 'Zwiebel', 'Paprika', 'Tomate', 'Knoblauch', 'Kartoffel', 'Butter', 'Milch', 'Sahne'],
        allergens: ['Rindfleisch', 'Tomate', 'Milch', 'Weizen'],
      ),
      'es': MealText(
        course: '1.ª comida',
        kind: 'Occidental',
        name: 'Goulash de ternera con puré de patatas',
        about: 'Un plato de origen húngaro: ternera cocida lentamente con pimentón y tomate en un estofado denso y sustancioso, acompañado de suave puré de patatas. No es picante y tiene un sabor profundo.',
        ingredients: ['ternera', 'cebolla', 'pimentón', 'tomate', 'ajo', 'patata', 'mantequilla', 'leche', 'nata'],
        allergens: ['Ternera', 'tomate', 'leche', 'Trigo'],
      ),
    },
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
    localized: {
      'ja': MealText(
        course: '1回目の食事',
        kind: 'アジア料理',
        name: '豆腐カレーとご飯',
        about: '豆腐と野菜をココナッツミルク入りのカレーソースで煮込み、ご飯と一緒に食べる料理です。スパイスの香りは穏やかで、まろやかな口当たり。辛さは控えめです。',
        ingredients: ['豆腐', 'じゃがいも', 'にんじん', '玉ねぎ', 'ココナッツミルク', 'カレーソース', 'ご飯'],
        allergens: ['大豆', '小麦'],
      ),
      'zh': MealText(
        course: '第一餐',
        kind: '亚洲风味',
        name: '豆腐咖喱配米饭',
        about: '豆腐和蔬菜用加入椰奶的咖喱酱炖煮，搭配米饭食用。香料味淡雅，口感柔和，辣度较低。',
        ingredients: ['豆腐', '土豆', '胡萝卜', '洋葱', '椰奶', '咖喱酱', '米饭'],
        allergens: ['大豆', '小麦'],
      ),
      'fr': MealText(
        course: '1er repas',
        kind: 'Asiatique',
        name: 'Curry de tofu et riz',
        about: 'Du tofu et des légumes mijotés dans une sauce curry au lait de coco, servis avec du riz. Les épices sont discrètes, la texture crémeuse et le piquant doux.',
        ingredients: ['tofu', 'pomme de terre', 'carotte', 'oignon', 'lait de coco', 'sauce curry', 'riz blanc'],
        allergens: ['Soja', 'Blé'],
      ),
      'de': MealText(
        course: '1. Mahlzeit',
        kind: 'Asiatisch',
        name: 'Tofu-Curry mit Reis',
        about: 'Tofu und Gemüse in einer Currysoße mit Kokosmilch gekocht, dazu gedämpfter Reis. Mit mildem Gewürzaroma, cremiger Konsistenz und geringer Schärfe.',
        ingredients: ['Tofu', 'Kartoffel', 'Karotte', 'Zwiebel', 'Kokosmilch', 'Currysoße', 'gedämpfter Reis'],
        allergens: ['Soja', 'Weizen'],
      ),
      'es': MealText(
        course: '1.ª comida',
        kind: 'Asiático',
        name: 'Curry de tofu con arroz',
        about: 'Tofu y verduras cocidos en una salsa de curry con leche de coco, acompañados de arroz. Tiene un aroma suave de especias, textura cremosa y un picante ligero.',
        ingredients: ['tofu', 'patata', 'zanahoria', 'cebolla', 'leche de coco', 'salsa de curry', 'arroz blanco'],
        allergens: ['Soja', 'Trigo'],
      ),
    },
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
    localized: {
      'ja': MealText(
        course: '2回目の食事',
        kind: '韓国料理',
        name: 'チャプチェご飯（春雨と豚肉・野菜をのせたご飯）',
        about: 'サツマイモのでんぷんで作った透明でもちもちの春雨を、豚肉や野菜と一緒に醤油ベースのたれで炒め、ご飯にのせた韓国料理です。甘じょっぱく、辛くありません。',
        ingredients: ['春雨', '豚肉', 'ほうれん草', 'にんじん', '玉ねぎ', 'きくらげ', '醤油', 'ごま油', 'ご飯'],
        allergens: ['豚肉', '大豆', '小麦'],
      ),
      'zh': MealText(
        course: '第二餐',
        kind: '韩餐',
        name: '杂菜饭（粉丝炒猪肉蔬菜盖饭）',
        about: '用红薯淀粉制成的透明有嚼劲的粉丝，加猪肉和蔬菜以酱油调味炒制，盖在米饭上的韩国料理。甜咸适口，不辣。',
        ingredients: ['粉丝', '猪肉', '菠菜', '胡萝卜', '洋葱', '木耳', '酱油', '香油', '米饭'],
        allergens: ['猪肉', '大豆', '小麦'],
      ),
      'fr': MealText(
        course: '2e repas',
        kind: 'Coréen',
        name: 'Japchae sur riz (vermicelles au porc et aux légumes)',
        about: 'Un plat coréen : des vermicelles translucides et moelleux à base de fécule de patate douce, sautés avec du porc et des légumes dans une sauce au soja, servis sur du riz. Sucré-salé, sans piquant.',
        ingredients: ['vermicelles de patate douce', 'porc', 'épinards', 'carotte', 'oignon', 'champignon noir', 'sauce soja', 'huile de sésame', 'riz blanc'],
        allergens: ['porc', 'Soja', 'Blé'],
      ),
      'de': MealText(
        course: '2. Mahlzeit',
        kind: 'Koreanisch',
        name: 'Japchae-Reis (Glasnudeln mit Schweinefleisch und Gemüse auf Reis)',
        about: 'Ein koreanisches Gericht: zähe, durchsichtige Glasnudeln aus Süßkartoffelstärke, mit Schweinefleisch und Gemüse in einer Sojasoße gebraten und auf Reis serviert. Süßlich-salzig und nicht scharf.',
        ingredients: ['Glasnudeln', 'Schweinefleisch', 'Spinat', 'Karotte', 'Zwiebel', 'Mu-Err-Pilz', 'Sojasoße', 'Sesamöl', 'gedämpfter Reis'],
        allergens: ['Schweinefleisch', 'Soja', 'Weizen'],
      ),
      'es': MealText(
        course: '2.ª comida',
        kind: 'Coreano',
        name: 'Japchae con arroz (fideos de batata con cerdo y verduras sobre arroz)',
        about: 'Un plato coreano: fideos translúcidos y elásticos de almidón de batata, salteados con cerdo y verduras en una salsa de soja y servidos sobre arroz. Dulce y salado, sin picante.',
        ingredients: ['fideos de batata', 'cerdo', 'espinacas', 'zanahoria', 'cebolla', 'seta oreja de madera', 'salsa de soja', 'aceite de sésamo', 'arroz blanco'],
        allergens: ['cerdo', 'Soja', 'Trigo'],
      ),
    },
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
    localized: {
      'ja': MealText(
        course: '2回目の食事',
        kind: '中華料理',
        name: '牛肉の黒豆ソース炒めと卵チャーハン',
        about: '牛肉とピーマンを、発酵させた黒豆のソースで炒めた中華風の一品です。塩気があり香りが豊か。パラパラの卵チャーハンと一緒にどうぞ。',
        ingredients: ['牛肉', 'ピーマン', '玉ねぎ', 'にんにく', '黒豆ソース（発酵黒大豆）', '卵', 'ご飯', '長ねぎ'],
        allergens: ['牛肉', '大豆', '小麦', '卵'],
      ),
      'zh': MealText(
        course: '第二餐',
        kind: '中餐',
        name: '豆豉酱牛肉配蛋炒饭',
        about: '用发酵黑豆酱炒制牛肉和青椒的中式菜肴。味道偏咸、香气浓郁，搭配粒粒分明的蛋炒饭食用。',
        ingredients: ['牛肉', '青椒', '洋葱', '大蒜', '豆豉酱（发酵黑豆）', '鸡蛋', '米饭', '大葱'],
        allergens: ['牛肉', '大豆', '小麦', '蛋类'],
      ),
      'fr': MealText(
        course: '2e repas',
        kind: 'Chinois',
        name: 'Bœuf aux haricots noirs et riz cantonais à l’œuf',
        about: 'Un plat de style chinois : bœuf et poivron sautés dans une sauce de haricots noirs fermentés. Salé et très parfumé, servi avec un riz sauté à l’œuf bien égrené.',
        ingredients: ['bœuf', 'poivron', 'oignon', 'ail', 'sauce aux haricots noirs (soja noir fermenté)', 'œuf', 'riz blanc', 'ciboule'],
        allergens: ['Bœuf', 'Soja', 'Blé', 'Œufs'],
      ),
      'de': MealText(
        course: '2. Mahlzeit',
        kind: 'Chinesisch',
        name: 'Rindfleisch in Schwarze-Bohnen-Soße mit Eierreis',
        about: 'Ein Gericht nach chinesischer Art: Rindfleisch und Paprika, in einer Soße aus fermentierten schwarzen Bohnen gebraten. Würzig-salzig mit kräftigem Aroma, dazu lockerer gebratener Eierreis.',
        ingredients: ['Rindfleisch', 'Paprika (grün)', 'Zwiebel', 'Knoblauch', 'Schwarze-Bohnen-Soße (fermentierte schwarze Sojabohnen)', 'Ei', 'gedämpfter Reis', 'Frühlingszwiebel'],
        allergens: ['Rindfleisch', 'Soja', 'Weizen', 'Eier'],
      ),
      'es': MealText(
        course: '2.ª comida',
        kind: 'Chino',
        name: 'Ternera con salsa de frijoles negros y arroz frito con huevo',
        about: 'Un plato de estilo chino: ternera y pimiento salteados en una salsa de frijoles negros fermentados. Salado y muy aromático, acompañado de arroz frito con huevo suelto.',
        ingredients: ['ternera', 'pimiento', 'cebolla', 'ajo', 'salsa de frijoles negros (soja negra fermentada)', 'huevo', 'arroz blanco', 'cebolleta'],
        allergens: ['Ternera', 'Soja', 'Trigo', 'Huevos'],
      ),
    },
  ),
];
