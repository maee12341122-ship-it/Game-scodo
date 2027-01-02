import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'quiz_models.dart';
import 'question_bank_expansion.dart';
import 'question_bank_further.dart';
import 'question_bank_trusted_batch_20270102.dart';

abstract final class QuizQuestionBank {
  static const categories = <QuizCategory>[
    QuizCategory(
      id: 'sports',
      title: 'رياضة',
      subtitle: 'الملاعب والبطولات',
      icon: Icons.sports_soccer_rounded,
      color: Color(0xFFFF7559),
      darkColor: Color(0xFF7A3328),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'culture',
      title: 'ثقافة عامة',
      subtitle: 'معلومات توسّع أفقك',
      icon: Icons.auto_stories_rounded,
      color: Color(0xFF6178E8),
      darkColor: Color(0xFF2E3A83),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'history',
      title: 'تاريخ',
      subtitle: 'حكايات صنعت العالم',
      icon: Icons.account_balance_rounded,
      color: Color(0xFFB7834F),
      darkColor: Color(0xFF634328),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'geography',
      title: 'جغرافيا',
      subtitle: 'اكتشف العالم',
      icon: Icons.public_rounded,
      color: Color(0xFF35BFA5),
      darkColor: Color(0xFF155B50),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'science',
      title: 'علوم',
      subtitle: 'من الذرة إلى الفضاء',
      icon: Icons.science_rounded,
      color: Color(0xFF9475D5),
      darkColor: Color(0xFF4E3C7B),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'technology',
      title: 'تقنية',
      subtitle: 'عالم يتغيّر بسرعة',
      icon: Icons.memory_rounded,
      color: Color(0xFF438DAB),
      darkColor: Color(0xFF1E5267),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'arab_world',
      title: 'العالم العربي',
      subtitle: 'بلادنا وثقافتنا',
      icon: Icons.flag_rounded,
      color: Color(0xFFD9799C),
      darkColor: Color(0xFF753E52),
      questionCount: 24,
    ),
    QuizCategory(
      id: 'islamic',
      title: 'معرفة إسلامية',
      subtitle: 'معلومات موثّقة',
      icon: Icons.mosque_rounded,
      color: Color(0xFF6C9A65),
      darkColor: Color(0xFF355A32),
      questionCount: 20,
    ),
  ];

  static final questions = <QuizQuestion>[
    // Sports
    const QuizQuestion(id: 'sp-001', categoryId: 'sports', prompt: 'من فاز بكأس العالم لكرة القدم 2022؟', options: ['فرنسا', 'الأرجنتين', 'كرواتيا', 'البرازيل'], correctIndex: 1, explanation: 'تُوّج المنتخب الأرجنتيني باللقب في قطر 2022.', sourceLabel: 'FIFA — Qatar 2022'),
    const QuizQuestion(id: 'sp-002', categoryId: 'sports', prompt: 'كم لاعبًا يبدأ بهم فريق كرة السلة داخل الملعب؟', options: ['4', '5', '6', '7'], correctIndex: 1, explanation: 'يتكوّن كل فريق داخل الملعب من خمسة لاعبين.', sourceLabel: 'قواعد FIBA لكرة السلة'),
    const QuizQuestion(id: 'sp-003', categoryId: 'sports', prompt: 'على أي أرضية تُقام بطولة ويمبلدون تقليديًا؟', options: ['ترابية', 'صلبة', 'عشبية', 'رملية'], correctIndex: 2, explanation: 'ويمبلدون هي بطولة التنس الكبرى المعروفة بملاعب العشب.', sourceLabel: 'Wimbledon — البطولة الرسمية'),
    const QuizQuestion(id: 'sp-004', categoryId: 'sports', prompt: 'في أي مدينة يقع مقر الاتحاد الدولي لكرة القدم FIFA؟', options: ['زيورخ', 'باريس', 'لندن', 'روما'], correctIndex: 0, explanation: 'يقع مقر FIFA في زيورخ بسويسرا.', sourceLabel: 'FIFA — About'),
    const QuizQuestion(id: 'sp-005', categoryId: 'sports', prompt: 'كم حلقة توجد في الشعار الأولمبي؟', options: ['4', '5', '6', '7'], correctIndex: 1, explanation: 'الشعار الأولمبي يتكوّن من خمس حلقات متشابكة.', sourceLabel: 'International Olympic Committee'),
    // Culture
    const QuizQuestion(id: 'cu-001', categoryId: 'culture', prompt: 'من كتب مسرحية «روميو وجولييت»؟', options: ['تشارلز ديكنز', 'ويليام شكسبير', 'فيكتور هوغو', 'تولستوي'], correctIndex: 1, explanation: 'روميو وجولييت من أشهر مآسي ويليام شكسبير.', sourceLabel: 'Royal Shakespeare Company'),
    const QuizQuestion(id: 'cu-002', categoryId: 'culture', prompt: 'من رسم لوحة الموناليزا؟', options: ['بابلو بيكاسو', 'كلود مونيه', 'ليوناردو دافنشي', 'فان غوخ'], correctIndex: 2, explanation: 'رسم ليوناردو دافنشي اللوحة في عصر النهضة الإيطالية.', sourceLabel: 'متحف اللوفر'),
    const QuizQuestion(id: 'cu-003', categoryId: 'culture', prompt: 'كم عدد حروف الأبجدية العربية في ترتيبها الحديث؟', options: ['26', '27', '28', '29'], correctIndex: 2, explanation: 'تتكوّن الأبجدية العربية الشائعة من 28 حرفًا.', sourceLabel: 'مراجع اللغة العربية'),
    const QuizQuestion(id: 'cu-004', categoryId: 'culture', prompt: 'في أي مدينة يوجد المقر الرئيسي لليونسكو؟', options: ['جنيف', 'باريس', 'نيويورك', 'فيينا'], correctIndex: 1, explanation: 'يقع مقر منظمة اليونسكو في العاصمة الفرنسية باريس.', sourceLabel: 'UNESCO — Headquarters'),
    const QuizQuestion(id: 'cu-005', categoryId: 'culture', prompt: 'ما الآلة الموسيقية التي تحتوي عادةً على 88 مفتاحًا؟', options: ['الكمان', 'العود', 'البيانو', 'الفلوت'], correctIndex: 2, explanation: 'يحتوي البيانو القياسي الحديث على 88 مفتاحًا.', sourceLabel: 'مراجع الموسيقى والآلات'),
    // History
    const QuizQuestion(id: 'hi-001', categoryId: 'history', prompt: 'من هو أول خلفاء الدولة العباسية؟', options: ['أبو جعفر المنصور', 'أبو العباس السفاح', 'هارون الرشيد', 'المأمون'], correctIndex: 1, explanation: 'أبو العباس عبد الله السفاح هو أول خلفاء الدولة العباسية.', sourceLabel: 'الموسوعة البريطانية — Abbasid Caliphate'),
    const QuizQuestion(id: 'hi-002', categoryId: 'history', prompt: 'من الخليفة الذي أسّس مدينة بغداد المدورة؟', options: ['هارون الرشيد', 'المأمون', 'أبو جعفر المنصور', 'المعتصم'], correctIndex: 2, explanation: 'بدأ أبو جعفر المنصور بناء بغداد سنة 762م تقريبًا.', sourceLabel: 'مراجع تاريخ بغداد'),
    const QuizQuestion(id: 'hi-003', categoryId: 'history', prompt: 'في أي عام سقطت غرناطة وانتهى الحكم الإسلامي فيها؟', options: ['1215م', '1453م', '1492م', '1517م'], correctIndex: 2, explanation: 'دخلت قوات الملوك الكاثوليك غرناطة عام 1492م.', sourceLabel: 'مراجع تاريخ الأندلس'),
    const QuizQuestion(id: 'hi-004', categoryId: 'history', prompt: 'أي حضارة قديمة ارتبطت بمدينة ماتشو بيتشو؟', options: ['المايا', 'الإنكا', 'الرومان', 'الفينيقيون'], correctIndex: 1, explanation: 'ماتشو بيتشو موقع أثري شهير لحضارة الإنكا في بيرو.', sourceLabel: 'UNESCO World Heritage'),
    const QuizQuestion(id: 'hi-005', categoryId: 'history', prompt: 'ما اسم الطريق التجاري التاريخي الذي ربط الصين بمناطق غرب آسيا وأوروبا؟', options: ['طريق البخور', 'طريق الحرير', 'طريق الذهب', 'طريق التوابل فقط'], correctIndex: 1, explanation: 'طريق الحرير شبكة طرق تجارية تاريخية واسعة.', sourceLabel: 'UNESCO — Silk Roads'),
    // Geography
    const QuizQuestion(id: 'ge-001', categoryId: 'geography', prompt: 'ما عاصمة الأردن؟', options: ['إربد', 'عمّان', 'العقبة', 'الزرقاء'], correctIndex: 1, explanation: 'عمّان هي عاصمة المملكة الأردنية الهاشمية.', sourceLabel: 'المراجع الجغرافية الرسمية'),
    const QuizQuestion(id: 'ge-002', categoryId: 'geography', prompt: 'ما أكبر قارات العالم مساحة؟', options: ['أفريقيا', 'أوروبا', 'آسيا', 'أمريكا الجنوبية'], correctIndex: 2, explanation: 'آسيا هي أكبر القارات مساحةً وسكانًا.', sourceLabel: 'مراجع الجغرافيا العالمية'),
    const QuizQuestion(id: 'ge-003', categoryId: 'geography', prompt: 'في أي سلسلة جبلية تقع قمة إيفرست؟', options: ['الألب', 'الأنديز', 'الهيمالايا', 'الأطلس'], correctIndex: 2, explanation: 'تقع قمة إيفرست ضمن سلسلة جبال الهيمالايا.', sourceLabel: 'National Geographic'),
    const QuizQuestion(id: 'ge-004', categoryId: 'geography', prompt: 'إلى أي بحر يصب نهر النيل؟', options: ['البحر الأحمر', 'البحر المتوسط', 'بحر العرب', 'بحر قزوين'], correctIndex: 1, explanation: 'يصب نهر النيل في البحر المتوسط عبر دلتا النيل.', sourceLabel: 'مراجع جغرافية الأنهار'),
    const QuizQuestion(id: 'ge-005', categoryId: 'geography', prompt: 'ما عاصمة المغرب؟', options: ['الدار البيضاء', 'مراكش', 'فاس', 'الرباط'], correctIndex: 3, explanation: 'الرباط هي العاصمة الرسمية للمملكة المغربية.', sourceLabel: 'المراجع الرسمية للمملكة المغربية'),
    // Science
    const QuizQuestion(id: 'sc-001', categoryId: 'science', prompt: 'ما الصيغة الكيميائية للماء؟', options: ['CO2', 'H2O', 'O2', 'NaCl'], correctIndex: 1, explanation: 'يتكوّن جزيء الماء من ذرتي هيدروجين وذرة أكسجين.', sourceLabel: 'مراجع الكيمياء الأساسية'),
    const QuizQuestion(id: 'sc-002', categoryId: 'science', prompt: 'ما الوحدة الأساسية لبناء الكائنات الحية؟', options: ['النسيج', 'العضو', 'الخلية', 'الجزيء'], correctIndex: 2, explanation: 'الخلية هي الوحدة التركيبية والوظيفية الأساسية للحياة.', sourceLabel: 'مراجع علم الأحياء'),
    const QuizQuestion(id: 'sc-003', categoryId: 'science', prompt: 'كم عدد حجرات قلب الإنسان؟', options: ['حجرتان', 'ثلاث حجرات', 'أربع حجرات', 'خمس حجرات'], correctIndex: 2, explanation: 'يتكوّن القلب البشري من أذينين وبطينين.', sourceLabel: 'مراجع التشريح البشري'),
    const QuizQuestion(id: 'sc-004', categoryId: 'science', prompt: 'ما الغاز الأكثر وفرة في الغلاف الجوي للأرض؟', options: ['الأكسجين', 'النيتروجين', 'ثاني أكسيد الكربون', 'الهيدروجين'], correctIndex: 1, explanation: 'يشكّل النيتروجين نحو 78% من الغلاف الجوي الجاف.', sourceLabel: 'NASA — Earth Atmosphere'),
    const QuizQuestion(id: 'sc-005', categoryId: 'science', prompt: 'ما الكوكب المعروف بالكوكب الأحمر؟', options: ['الزهرة', 'المشتري', 'المريخ', 'عطارد'], correctIndex: 2, explanation: 'يبدو المريخ أحمر بسبب أكاسيد الحديد في تربته.', sourceLabel: 'NASA — Mars'),
    // Technology
    const QuizQuestion(id: 'te-001', categoryId: 'technology', prompt: 'ما الوظيفة الأساسية للغة HTML؟', options: ['تنسيق الألوان فقط', 'بناء هيكل صفحات الويب', 'إدارة قواعد البيانات', 'ضغط الصور'], correctIndex: 1, explanation: 'HTML تحدد بنية ومحتوى صفحة الويب.', sourceLabel: 'MDN Web Docs'),
    const QuizQuestion(id: 'te-002', categoryId: 'technology', prompt: 'ما المقصود بالاختصار CPU؟', options: ['وحدة المعالجة المركزية', 'وحدة تخزين خارجية', 'بطاقة شبكة', 'ذاكرة رسومية'], correctIndex: 0, explanation: 'CPU هي وحدة المعالجة المركزية في الحاسوب.', sourceLabel: 'مراجع بنية الحاسوب'),
    const QuizQuestion(id: 'te-003', categoryId: 'technology', prompt: 'أي نظام تشغيل مفتوح المصدر واسع الاستخدام؟', options: ['Linux', 'iOS', 'Windows Phone', 'DOS فقط'], correctIndex: 0, explanation: 'Linux عائلة أنظمة تشغيل مفتوحة المصدر.', sourceLabel: 'The Linux Foundation'),
    const QuizQuestion(id: 'te-004', categoryId: 'technology', prompt: 'ما التقنية المستخدمة في الاتصال اللاسلكي قصير المدى بين الأجهزة؟', options: ['Bluetooth', 'HDMI', 'SATA', 'VGA'], correctIndex: 0, explanation: 'Bluetooth معيار للاتصال اللاسلكي قصير المدى.', sourceLabel: 'Bluetooth SIG'),
    const QuizQuestion(id: 'te-005', categoryId: 'technology', prompt: 'ما معنى AI في مجال التقنية؟', options: ['التخزين التلقائي', 'الذكاء الاصطناعي', 'واجهة التطبيقات', 'معالجة الصور فقط'], correctIndex: 1, explanation: 'AI اختصار Artificial Intelligence.', sourceLabel: 'مراجع علوم الحاسوب'),
    // Arab World
    const QuizQuestion(id: 'ar-001', categoryId: 'arab_world', prompt: 'في أي دولة تقع مدينة البتراء الأثرية؟', options: ['مصر', 'الأردن', 'تونس', 'عُمان'], correctIndex: 1, explanation: 'تقع البتراء في جنوب الأردن وهي موقع تراث عالمي.', sourceLabel: 'UNESCO — Petra'),
    const QuizQuestion(id: 'ar-002', categoryId: 'arab_world', prompt: 'ما الحضارة اليمنية القديمة المرتبطة بمملكة مأرب وسدها؟', options: ['السبئية', 'الآشورية', 'القرطاجية', 'الإغريقية'], correctIndex: 0, explanation: 'ارتبط سد مأرب ومناطق واسعة من اليمن القديم بمملكة سبأ.', sourceLabel: 'مراجع آثار الجزيرة العربية'),
    const QuizQuestion(id: 'ar-003', categoryId: 'arab_world', prompt: 'في أي دولة تقع مدينة قرطاج الأثرية؟', options: ['الجزائر', 'ليبيا', 'تونس', 'المغرب'], correctIndex: 2, explanation: 'تقع قرطاج قرب العاصمة التونسية.', sourceLabel: 'UNESCO — Carthage'),
    const QuizQuestion(id: 'ar-004', categoryId: 'arab_world', prompt: 'ما المضيق الذي يفصل بين اليمن وجيبوتي؟', options: ['هرمز', 'باب المندب', 'جبل طارق', 'البوسفور'], correctIndex: 1, explanation: 'يقع مضيق باب المندب بين جنوب البحر الأحمر وخليج عدن.', sourceLabel: 'مراجع جغرافية البحار'),
    const QuizQuestion(id: 'ar-005', categoryId: 'arab_world', prompt: 'ما المدينة المعروفة بلقب «مدينة الألف مئذنة»؟', options: ['القاهرة', 'دمشق', 'بغداد', 'الرباط'], correctIndex: 0, explanation: 'اشتهرت القاهرة بهذا اللقب لكثرة مساجدها ومآذنها التاريخية.', sourceLabel: 'مراجع التراث العمراني المصري'),
    // Islamic
    const QuizQuestion(id: 'is-001', categoryId: 'islamic', prompt: 'كم عدد سور القرآن الكريم؟', options: ['110', '112', '114', '116'], correctIndex: 2, explanation: 'عدد سور القرآن الكريم 114 سورة.', sourceLabel: 'المصحف الشريف'),
    const QuizQuestion(id: 'is-002', categoryId: 'islamic', prompt: 'ما أول ما نزل من القرآن الكريم بحسب المشهور؟', options: ['سورة الفاتحة', 'أول آيات سورة العلق', 'سورة الإخلاص', 'آية الكرسي'], correctIndex: 1, explanation: 'أول ما نزل: «اقرأ باسم ربك الذي خلق» من سورة العلق.', sourceLabel: 'صحيح البخاري — بدء الوحي'),
    const QuizQuestion(id: 'is-003', categoryId: 'islamic', prompt: 'إلى أي مدينة هاجر النبي محمد ﷺ؟', options: ['الطائف', 'القدس', 'المدينة المنورة', 'دمشق'], correctIndex: 2, explanation: 'هاجر النبي ﷺ من مكة إلى المدينة المنورة.', sourceLabel: 'السيرة النبوية'),
    const QuizQuestion(id: 'is-004', categoryId: 'islamic', prompt: 'كم عدد الصلوات المفروضة في اليوم والليلة؟', options: ['ثلاث', 'أربع', 'خمس', 'ست'], correctIndex: 2, explanation: 'الصلوات المفروضة خمس صلوات في اليوم والليلة.', sourceLabel: 'صحيح مسلم — كتاب الإيمان'),
    const QuizQuestion(id: 'is-005', categoryId: 'islamic', prompt: 'ما الشهر الذي يصوم فيه المسلمون شهر رمضان؟', options: ['الشهر السابع', 'الشهر الثامن', 'الشهر التاسع', 'الشهر العاشر'], correctIndex: 2, explanation: 'رمضان هو الشهر التاسع في التقويم الهجري.', sourceLabel: 'التقويم الهجري'),
    ...ExpandedQuizQuestionBank.questions,
    ...FurtherQuizQuestionBank.questions,
    ...TrustedSourceQuizQuestionBank.questions,
  ];

  static const dailyCategory = QuizCategory(
    id: 'mixed',
    title: 'تحدي اليوم',
    subtitle: 'أسئلة من كل الميادين',
    icon: Icons.bolt_rounded,
    color: Color(0xFF17223B),
    darkColor: Color(0xFF17223B),
    questionCount: 5,
  );

  static QuizCategory categoryById(String id) {
    if (id == 'mixed') return dailyCategory;
    return categories.firstWhere(
      (category) => category.id == id,
      orElse: () => categories[1],
    );
  }

  static List<QuizQuestion> byCategory(String id, {int? difficulty}) {
    final result = (id == 'mixed'
            ? questions
            : questions.where((question) => question.categoryId == id))
        .where((question) =>
            difficulty == null || question.difficulty == difficulty)
        .toList(growable: false);
    return List<QuizQuestion>.unmodifiable(result);
  }

  static List<QuizQuestion> forTraining(
    String categoryId, {
    int difficultyMode = 0,
  }) {
    final source = byCategory(categoryId);
    return List<QuizQuestion>.unmodifiable(source.where((question) {
      switch (difficultyMode) {
        case 1:
          return question.difficulty <= 2;
        case 2:
          return question.difficulty >= 3 && question.difficulty <= 4;
        case 3:
          return question.difficulty >= 4;
        default:
          return true;
      }
    }));
  }

  static QuizQuestion? questionById(String id) {
    for (final question in questions) {
      if (question.id == id) return question;
    }
    return null;
  }

  static QuizQuestion? partyQuestion(
    String categoryId,
    int points, {
    Set<String> excludedIds = const <String>{},
  }) {
    final level = (points ~/ 100).clamp(1, 5).toInt();
    final candidates = byCategory(categoryId, difficulty: level)
        .where((question) => !excludedIds.contains(question.id))
        .toList(growable: false);
    if (candidates.isEmpty) return null;
    return candidates[Random().nextInt(candidates.length)];
  }
}
