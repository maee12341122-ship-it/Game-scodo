# Supabase — مِيدان

هذه الشجرة مخصصة لمِيدان فقط. لا تحتوي مجلدات الترحيل الحالية على مخطط Sudoku أو Mind Orbit أو مراحل الألغاز السابقة.

## قاعدة البيانات المطلوبة

استخدم مشروع Supabase جديدًا ونظيفًا باسم/مرجع مِيدان. لا تستخدم مشروع Game-scodo القديم ولا فرعًا ينسخ بياناته. التطبيق يمنع الاتصال بالمرجع السابق عمدًا.

طبّق كل الملفات في `supabase/migrations/` بالترتيب التصاعدي على مشروع مِيدان الجديد فقط. لا تحذف أو تعِد استخدام تاريخ ترحيلات قاعدة الإنتاج القديمة.

## الترحيلات الحالية

- `20270101060000_maydan_quiz_platform.sql`: الفئات والأسئلة ومصادرها ومفاتيح الإجابة الخاصة واللاعبين والجلسات والغرف والتحديات والبطولات الأساسية.
- `20270101060500_harden_maydan_helpers_and_quiz_assignment.sql`: تثبيت صلاحيات الدوال الداخلية وتعيين الأسئلة مع مفاتيح الإجابة.
- `20270101061000_quiz_content_admin_workflow.sql`: إنشاء الأسئلة ومراجعتها ونشرها عبر RPC.
- `20270101061500_quiz_room_and_profile_hardening.sql`: تدقيق صلاحيات الملفات الشخصية والغرف.
- `20270101062000_quiz_room_lifecycle.sql`: مغادرة آمنة للغرف ونقل المضيف.
- `20270101062500_enable_quiz_room_realtime.sql`: نشر تحديثات الغرف والأعضاء عبر Realtime.
- `20270101063000_content_review_separation_of_duties.sql`: منع المؤلف من اعتماد سؤاله.
- `20270101063500_quiz_room_match_engine.sql`: محرك المباراة المتصلة ومهلة الجولة الخادمية.
- `20270101064000_hide_other_players_room_answers.sql`: قصر قراءة سجل الإجابة على صاحبها.
- `20270101064500_server_authoritative_solo_quiz_timing.sql`: مهلة فردية خادمية وإعادة نتيجة كاملة عند إعادة الطلب.
- `20270101065000_provision_new_player_profiles.sql`: إنشاء ملف اللاعب وإحصاءاته عند تسجيل الحساب.
- `20270101065500_start_solo_question_timer_on_activation.sql`: بدء مؤقت السؤال الحالي فقط واستعادة الجلسة ووقت الخادم.
- `20270101066000_daily_challenge_engine.sql`: حزمة يومية مشتركة، محاولة واحدة، استئناف ومكافأة ولوحة ترتيب.
- `20270101066500_tournament_workflow.sql`: إنشاء البطولة للمشرف، التسجيل، محاولة فردية خادمية لكل لاعب، نافذة بداية ونهاية ولوحة ترتيب.

## أول إعداد إداري

بعد إنشاء أول حساب مِيدان وتأكيد بريده في Supabase Auth، امنحه دور المشرف من SQL Editor باستخدام حساب موثوق:

```sql
insert into public.quiz_admin_roles(user_id,role,granted_by)
select id,'super_admin',id
from auth.users
where lower(email)=lower('YOUR_ADMIN_EMAIL')
on conflict(user_id) do update
set role='super_admin',granted_at=now();
```

استبدل `YOUR_ADMIN_EMAIL` ببريد الحساب الذي تم التحقق منه. لا تمنح هذا الدور بناء على metadata قادم من العميل.

## محتوى الأسئلة

- السؤال المنشور يجب أن يكون له مصدر HTTPS ومراجعة مستقلة ومفتاح إجابة خاص.
- لا ترسل مفتاح الإجابة ضمن JSON السؤال.
- إضافة الأسئلة ومراجعتها ونشرها تتم عبر RPC الإداري.
- بنك Flutter المحلي نموذج تدريب فقط، ولا يمنح نقاط ترتيب عالمية.
- لا تُنشر أسئلة دينية أو معلومات متغيرة دون مراجعة مصدر مختص وتاريخ تحقق واضح.

## اختبارات SQL

نفّذ الاختبارات التالية على قاعدة مِيدان تطوير فقط، وليس على الإنتاج:

- `supabase/tests/maydan_quiz_security_test.sql`
- `supabase/tests/maydan_solo_quiz_workflow_test.sql`
- `supabase/tests/maydan_daily_challenge_workflow_test.sql`
- `supabase/tests/maydan_room_lifecycle_test.sql`
- `supabase/tests/maydan_online_match_workflow_test.sql`
- `supabase/tests/maydan_content_review_workflow_test.sql`
- `supabase/tests/maydan_tournament_workflow_test.sql`

تستخدم الاختبارات حسابات وأسئلة اصطناعية داخل معاملات تنتهي بـ rollback. لا تعتبر نجاح Flutter CI بديلًا عن تشغيل هذه الاختبارات على Supabase فعلي.

## الاتصال من التطبيق

الإعداد السحابي افتراضيًا مغلق. لا تمرر سوى `SUPABASE_URL` ومفتاح `sb_publishable_` إلى العميل. يمنع التطبيق المرجع القديم، ويرفض أي إعداد لا يحمل البيئة الصحيحة وعلم التفعيل الصريح.

لا تستخدم service-role key في تطبيق Flutter أو Web.
