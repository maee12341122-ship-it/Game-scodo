# Supabase — مِيدان

هذه الشجرة تحتوي تاريخ قاعدة Game scode السابق، وترحيل عزل بياناته، ثم مخطط مِيدان. قرار مالك المنتج هو إعادة استخدام المشروع الحالي نفسه:
- Project ref: `culfutvnfyouaibyphtu`
- URL: `https://culfutvnfyouaibyphtu.supabase.co`
- Region: `eu-west-1`

تم نقل مخطط اللعبة القديم من `public` إلى `maydan_legacy_archive`، وإزالة صلاحيات `PUBLIC/anon/authenticated` عنه، وإزالته من Realtime publication. لا توجد جداول الألغاز القديمة ضمن واجهة التطبيق العامة. لا تُنشئ مشروعاً جديداً ولا تعِد تفعيل صلاحيات الأرشيف.

تحتوي `supabase/migrations/` على 52 ترحيلاً تاريخياً، يليها ترحيل الأرشفة ثم ترحيلات مِيدان والتحصين. أعِد تشغيلها على قاعدة محلية/اختبارية معزولة فقط، ولا تشغّل اختبارات المعاملات على قاعدة المشروع الفعلية.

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
- `20270101070000_daily_challenge_engine.sql`: حزمة يومية مشتركة، محاولة واحدة، استئناف ومكافأة ولوحة ترتيب.
- `20270101070500_tournament_workflow.sql`: إنشاء البطولة للمشرف، التسجيل، محاولة فردية خادمية لكل لاعب، نافذة بداية ونهاية ولوحة ترتيب.
- `20270101071000_maydan_security_policy_and_fk_index_hardening.sql`: توحيد سياسات SELECT، عزل عمليات الكتابة للمشرفين، وفهرسة كل المفاتيح الخارجية التي كشفها المدقق.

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

تستخدم الاختبارات حسابات وأسئلة اصطناعية داخل معاملات تنتهي بـ rollback. يشغّل GitHub Actions اختبارات SQL هذه على Supabase محلي معزول بعد إعادة بناء تاريخ Game scode القديم ثم ترحيل الأرشفة ومِيدان. لا تشغّل اختبارات التدفقات على قاعدة المشروع الحالية لأنها ليست بيئة اختبار.

## الاتصال من التطبيق

الإعداد السحابي افتراضيًا مغلق في Preview. يُسمح بالاتصال بالمرجع `culfutvnfyouaibyphtu` فقط، مع HTTPS ومفتاح `sb_publishable_` وتفعيل صريح وبيئة `development` أو `production`. لا تستخدم مفاتيح anon القديمة أو service-role في العميل.

لا تستخدم service-role key في تطبيق Flutter أو Web.


## اسم المشروع في لوحة Supabase

الاتصال الحالي لا يوفر إجراء لتغيير اسم المشروع الظاهر. غيّره من [إعدادات المشروع العامة](https://supabase.com/dashboard/project/culfutvnfyouaibyphtu/settings/general) إلى `Maydan`. تغيير الاسم الظاهر لا يغيّر Project ref أو URL.
