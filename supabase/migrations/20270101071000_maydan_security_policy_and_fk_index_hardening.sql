-- Maydan database hardening.
-- Replace overlapping admin FOR ALL policies with explicit write policies,
-- keeping a single SELECT policy for public reads and administrator visibility.

drop policy if exists quiz_categories_admin_all on public.quiz_categories;
drop policy if exists quiz_categories_public_read on public.quiz_categories;
create policy quiz_categories_read on public.quiz_categories
for select to anon, authenticated
using (is_active or maydan_private.is_admin());
create policy quiz_categories_admin_insert on public.quiz_categories
for insert to authenticated
with check (maydan_private.is_admin());
create policy quiz_categories_admin_update on public.quiz_categories
for update to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_categories_admin_delete on public.quiz_categories
for delete to authenticated
using (maydan_private.is_admin());

drop policy if exists quiz_questions_admin_write on public.quiz_questions;
drop policy if exists quiz_questions_published_read on public.quiz_questions;
create policy quiz_questions_read on public.quiz_questions
for select to anon, authenticated
using (content_status='published' or maydan_private.is_admin());
create policy quiz_questions_admin_insert on public.quiz_questions
for insert to authenticated
with check (maydan_private.is_admin());
create policy quiz_questions_admin_update on public.quiz_questions
for update to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_questions_admin_delete on public.quiz_questions
for delete to authenticated
using (maydan_private.is_admin());

drop policy if exists quiz_tournaments_admin_write on public.quiz_tournaments;
drop policy if exists quiz_tournaments_public_read on public.quiz_tournaments;
create policy quiz_tournaments_read on public.quiz_tournaments
for select to anon, authenticated
using (status in ('registration','active','completed') or maydan_private.is_admin());
create policy quiz_tournaments_admin_insert on public.quiz_tournaments
for insert to authenticated
with check (maydan_private.is_admin());
create policy quiz_tournaments_admin_update on public.quiz_tournaments
for update to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_tournaments_admin_delete on public.quiz_tournaments
for delete to authenticated
using (maydan_private.is_admin());

-- Cover all foreign-key lookups flagged by Supabase's database advisor.
create index if not exists quiz_daily_question_assignments_question_idx
  on maydan_private.quiz_daily_question_assignments(question_id);
create index if not exists quiz_room_rounds_question_idx
  on maydan_private.quiz_room_rounds(question_id);
create index if not exists quiz_session_questions_question_idx
  on maydan_private.quiz_session_questions(question_id);
create index if not exists quiz_admin_roles_granted_by_idx
  on public.quiz_admin_roles(granted_by);
create index if not exists quiz_answers_question_idx
  on public.quiz_answers(question_id);
create index if not exists quiz_daily_challenges_category_idx
  on public.quiz_daily_challenges(category_id);
create index if not exists quiz_daily_entries_session_idx
  on public.quiz_daily_entries(session_id);
create index if not exists quiz_daily_entries_user_idx
  on public.quiz_daily_entries(user_id);
create index if not exists quiz_question_reviews_reviewer_idx
  on public.quiz_question_reviews(reviewer_id);
create index if not exists quiz_questions_created_by_idx
  on public.quiz_questions(created_by);
create index if not exists quiz_questions_reviewed_by_idx
  on public.quiz_questions(reviewed_by);
create index if not exists quiz_questions_source_idx
  on public.quiz_questions(source_id);
create index if not exists quiz_rooms_host_user_idx
  on public.quiz_rooms(host_user_id);
create index if not exists quiz_sessions_category_idx
  on public.quiz_sessions(category_id);
create index if not exists quiz_tournament_entries_user_idx
  on public.quiz_tournament_entries(user_id);
create index if not exists quiz_tournaments_category_idx
  on public.quiz_tournaments(category_id);
