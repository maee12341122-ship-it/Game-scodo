-- Auth bootstrap trigger and atomic, idempotent reward operations.
-- The private schema remains unexposed; authenticated users receive USAGE only
-- so the SECURITY INVOKER public wrappers can call narrowly granted functions.
grant usage on schema private to authenticated;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_companion_id text;
begin
  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    'player_' || substring(replace(new.id::text, '-', '') from 1 for 12),
    coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), 'Player')
  )
  on conflict (id) do nothing;

  insert into public.user_settings (user_id) values (new.id)
  on conflict (user_id) do nothing;
  insert into public.player_wallets (user_id) values (new.id)
  on conflict (user_id) do nothing;
  insert into public.player_statistics (user_id) values (new.id)
  on conflict (user_id) do nothing;

  select companion_id into v_companion_id
  from public.companion_catalog
  where is_starter and is_active
  order by companion_id
  limit 1;

  if v_companion_id is not null then
    insert into public.player_companions (user_id, companion_id)
    values (new.id, v_companion_id)
    on conflict (user_id, companion_id) do nothing;

    insert into public.companion_customizations (user_id, active_companion_id)
    values (new.id, v_companion_id)
    on conflict (user_id) do nothing;
  end if;

  return new;
end;
$$;
revoke all on function private.handle_new_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created_mind_orbit on auth.users;
create trigger on_auth_user_created_mind_orbit
  after insert on auth.users
  for each row execute function private.handle_new_user();

create or replace function private.purchase_cosmetic(p_item_id text, p_idempotency_key uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_item public.shop_catalog%rowtype;
  v_balance bigint;
  v_existing public.purchase_history%rowtype;
  v_purchase_id uuid := gen_random_uuid();
  v_companion_id text;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_idempotency_key is null or p_item_id is null or length(trim(p_item_id)) = 0 then
    raise exception 'invalid_purchase_request' using errcode = '22023';
  end if;

  select * into v_existing from public.purchase_history
  where user_id = v_user_id and idempotency_key = p_idempotency_key;
  if found then
    return jsonb_build_object('success', true, 'already_processed', true,
      'purchase_id', v_existing.purchase_id, 'item_id', v_existing.item_id);
  end if;

  select * into v_item from public.shop_catalog
  where item_id = p_item_id and is_active = true for share;
  if not found then
    raise exception 'item_unavailable' using errcode = 'P0002';
  end if;

  select available_balance into v_balance from public.player_wallets
  where user_id = v_user_id for update;
  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  if exists (
    select 1 from public.player_inventory
    where user_id = v_user_id and item_id = p_item_id
  ) and not v_item.is_stackable then
    raise exception 'item_already_owned' using errcode = '23505';
  end if;
  if v_balance < v_item.coin_price then
    raise exception 'insufficient_balance' using errcode = '22003';
  end if;

  update public.player_wallets
  set available_balance = available_balance - v_item.coin_price, updated_at = now()
  where user_id = v_user_id;

  if v_item.coin_price > 0 then
    insert into public.wallet_ledger
      (transaction_id, user_id, amount, transaction_type, source, reference_id, idempotency_key)
    values
      (gen_random_uuid(), v_user_id, -v_item.coin_price, 'purchase', 'shop',
       p_item_id, p_idempotency_key);
  end if;

  insert into public.player_inventory (user_id, item_id, quantity)
  values (v_user_id, p_item_id, 1)
  on conflict (user_id, item_id)
  do update set quantity = public.player_inventory.quantity + 1
  where v_item.is_stackable;

  if v_item.category = 'companion' then
    v_companion_id := regexp_replace(p_item_id, '_companion$', '');
    if not exists (
      select 1 from public.companion_catalog
      where companion_id = v_companion_id and is_active
    ) then
      raise exception 'companion_catalog_item_mismatch' using errcode = '23503';
    end if;
    insert into public.player_companions (user_id, companion_id)
    values (v_user_id, v_companion_id)
    on conflict (user_id, companion_id) do nothing;
  end if;

  insert into public.purchase_history
    (purchase_id, user_id, item_id, amount_paid, idempotency_key, status)
  values (v_purchase_id, v_user_id, p_item_id, v_item.coin_price, p_idempotency_key, 'confirmed');

  return jsonb_build_object('success', true, 'already_processed', false,
    'purchase_id', v_purchase_id, 'item_id', p_item_id,
    'balance_after', v_balance - v_item.coin_price);
end;
$$;

create or replace function public.purchase_cosmetic(p_item_id text, p_idempotency_key uuid)
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.purchase_cosmetic(p_item_id, p_idempotency_key); $$;
revoke all on function private.purchase_cosmetic(text, uuid) from public, anon;
grant execute on function private.purchase_cosmetic(text, uuid) to authenticated;
revoke all on function public.purchase_cosmetic(text, uuid) from public, anon;
grant execute on function public.purchase_cosmetic(text, uuid) to authenticated;

create or replace function private.claim_task_reward(p_user_task_id uuid, p_idempotency_key uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_task public.user_tasks%rowtype;
  v_template public.task_templates%rowtype;
  v_wallet_balance bigint;
  v_existing public.task_reward_claims%rowtype;
  v_claim_id uuid := gen_random_uuid();
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_user_task_id is null or p_idempotency_key is null then
    raise exception 'invalid_claim_request' using errcode = '22023';
  end if;

  select * into v_existing from public.task_reward_claims
  where user_id = v_user_id
    and (user_task_id = p_user_task_id or idempotency_key = p_idempotency_key);
  if found then
    return jsonb_build_object('success', true, 'already_processed', true, 'claim_id', v_existing.claim_id);
  end if;

  select * into v_task from public.user_tasks
  where user_task_id = p_user_task_id and user_id = v_user_id for update;
  if not found or v_task.status <> 'completed' or v_task.current_value < v_task.target_value then
    raise exception 'task_not_claimable' using errcode = 'P0001';
  end if;

  select * into v_template from public.task_templates
  where task_template_id = v_task.task_template_id;
  select available_balance into v_wallet_balance from public.player_wallets
  where user_id = v_user_id for update;
  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  insert into public.task_reward_claims
    (claim_id, user_id, user_task_id, idempotency_key, reward_xp, reward_coins)
  values
    (v_claim_id, v_user_id, p_user_task_id, p_idempotency_key,
     v_template.reward_xp, v_template.reward_coins);

  update public.player_wallets
  set available_balance = available_balance + v_template.reward_coins, updated_at = now()
  where user_id = v_user_id;
  update public.profiles
  set experience = experience + v_template.reward_xp, updated_at = now()
  where id = v_user_id;

  if v_template.reward_coins > 0 then
    insert into public.wallet_ledger
      (transaction_id, user_id, amount, transaction_type, source, reference_id, idempotency_key)
    values
      (gen_random_uuid(), v_user_id, v_template.reward_coins, 'task_reward',
       'task', p_user_task_id::text, gen_random_uuid());
  end if;
  update public.user_tasks set status = 'claimed', claimed_at = now()
  where user_task_id = p_user_task_id and user_id = v_user_id;

  return jsonb_build_object('success', true, 'already_processed', false,
    'claim_id', v_claim_id, 'reward_xp', v_template.reward_xp,
    'reward_coins', v_template.reward_coins,
    'balance_after', v_wallet_balance + v_template.reward_coins);
end;
$$;

create or replace function public.claim_task_reward(p_user_task_id uuid, p_idempotency_key uuid)
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.claim_task_reward(p_user_task_id, p_idempotency_key); $$;
revoke all on function private.claim_task_reward(uuid, uuid) from public, anon;
grant execute on function private.claim_task_reward(uuid, uuid) to authenticated;
revoke all on function public.claim_task_reward(uuid, uuid) from public, anon;
grant execute on function public.claim_task_reward(uuid, uuid) to authenticated;

insert into public.game_catalog (game_id,title_ar,title_en,description_ar,description_en,category,icon_key,display_order)
values
('sudoku','سودوكو','Sudoku','ألغاز الأرقام والمنطق','Number placement logic puzzles','numbers','grid',1),
('nonogram','نونوجرام','Nonogram','اكشف الصورة من أرقام الصفوف والأعمدة','Reveal pixel art using row and column clues','visual_logic','image',2),
('kakuro','كاكورو','Kakuro','اجمع الأرقام دون تكرار داخل المجموعات','Cross sums with unique digits per run','numbers','sum',3),
('futoshiki','فوتوشيكي','Futoshiki','املأ الشبكة مع احترام علاقات الأكبر والأصغر','Latin square with inequality constraints','numbers','compare',4),
('shikaku','شيكاكو','Shikaku','قسّم اللوحة إلى مستطيلات بمساحات محددة','Partition the grid into numbered rectangles','spatial','rectangle',5),
('battleships','السفن الحربية','Battleships','اكتشف مواقع السفن من مؤشرات الصفوف والأعمدة','Deduce fleet placement from row and column counts','deduction','ship',6),
('skyscrapers','ناطحات السحاب','Skyscrapers','استنتج ارتفاعات المباني من مؤشرات الرؤية','Solve building heights from visibility clues','numbers','city',7),
('sokoban','سوكوبان','Sokoban','ادفع الصناديق إلى الأهداف دون الانحشار','Push crates onto goals without deadlocking','spatial','box',8),
('rush_hour','ساعة الذروة','Rush Hour','حرّك المركبات لإخراج السيارة المستهدفة','Slide vehicles to clear the target car','spatial','car',9),
('laser_lab','مختبر الليزر','Laser Lab','وجّه أشعة الضوء باستخدام المرايا والعناصر البصرية','Route laser beams using mirrors and optical pieces','physics_logic','laser',10),
('tangram','تانغرام','Tangram','كوّن الأشكال باستخدام القطع الهندسية','Build silhouettes from geometric pieces','spatial','shapes',11),
('memory_match','تطابق الذاكرة','Memory Match','اعثر على أزواج البطاقات المتطابقة','Find matching hidden card pairs','memory','cards',12)
on conflict (game_id) do nothing;

insert into public.companion_catalog
  (companion_id,name_ar,name_en,description_ar,description_en,asset_path,animation_manifest,rarity,coin_price,is_starter)
values
('nouri','نوري','Nouri','رفيق ذكي يحب حل الألغاز','A clever companion who loves puzzles','assets/characters/nouri','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','common',0,true),
('mimi','ميمي','Mimi','رفيقة مرحة ومليئة بالطاقة','A cheerful, energetic companion','assets/characters/mimi','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','common',0,true),
('sakin','ساكن','Sakin','رفيق هادئ ومتزن','A calm and steady companion','assets/characters/sakin','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','uncommon',120,false),
('rahal','رحّال','Rahal','مغامر يعشق التحديات','An explorer who loves challenges','assets/characters/rahal','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','rare',250,false),
('orbit_bot','أوربت بوت','Orbit Bot','روبوت مساعد صغير','A compact helper robot','assets/characters/orbit_bot','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','epic',500,false),
('zill','ظِل','Zill','رفيق غامض من عالم الألغاز','A mysterious companion from the puzzle realm','assets/characters/zill','{"idle":"idle","thinking":"thinking","celebration":"celebration","happy":"happy","sad":"sad","talking":"talking"}','legendary',900,false)
on conflict (companion_id) do nothing;

insert into public.shop_catalog
  (item_id,title_ar,title_en,description_ar,description_en,category,rarity,coin_price,asset_path)
values
('nouri_companion','نوري','Nouri','شخصيتك الذكية الأولى','Your first clever companion','companion','common',0,'assets/characters/nouri'),
('mimi_companion','ميمي','Mimi','شخصية مرحة','Cheerful companion','companion','common',0,'assets/characters/mimi'),
('orbit_blue_hat','قبعة المدار الزرقاء','Orbit Blue Cap','قبعة زرقاء للرفيق','Blue companion cap','hat','uncommon',80,'assets/cosmetics/orbit_blue_hat'),
('star_glasses','نظارات النجوم','Star Glasses','نظارات بشكل النجوم','Star shaped glasses','glasses','rare',140,'assets/cosmetics/star_glasses'),
('aurora_effect','تأثير الشفق','Aurora Effect','تأثير احتفال مميز','Special celebration effect','effect','epic',300,'assets/cosmetics/aurora_effect'),
('deep_space_bg','خلفية الفضاء العميق','Deep Space Background','خلفية فضائية','Space themed background','background','rare',180,'assets/cosmetics/deep_space_bg')
on conflict (item_id) do nothing;

insert into public.achievement_catalog
  (achievement_id,title_ar,title_en,description_ar,description_en,condition_type,target_value,tier,reward_xp,reward_coins)
values
('first_victory','أول انتصار','First Victory','أكمل أول مرحلة','Complete your first stage','verified_stages',1,'bronze',25,10),
('sudoku_master','خبير السودوكو','Sudoku Master','أكمل 50 مرحلة سودوكو','Complete 50 Sudoku stages','game_stages:sudoku',50,'gold',150,75),
('number_genius','عبقري الأرقام','Number Genius','أكمل 100 لغز رقمي','Complete 100 number puzzles','number_stages',100,'gold',200,100),
('logic_detective','المحقق المنطقي','Logic Detective','جرّب خمس ألعاب منطقية','Play five logic games','distinct_games',5,'silver',80,30),
('puzzle_explorer','مستكشف الألغاز','Puzzle Explorer','جرّب جميع الألعاب الأساسية','Try all core games','distinct_games',12,'gold',180,80),
('perfect_solver','الحل المثالي','Perfect Solver','أكمل مرحلة بثلاث نجوم','Complete a stage with three stars','three_star_stages',1,'silver',50,25),
('no_mistakes','بلا أخطاء','No Mistakes','أكمل عشر مراحل دون أخطاء','Complete ten stages without errors','zero_error_stages',10,'gold',120,60),
('speed_solver','الحل السريع','Speed Solver','أكمل عشر مراحل ضمن الوقت المحدد','Complete ten time-target stages','timed_stages',10,'silver',90,40),
('seven_day_streak','سلسلة سبعة أيام','Seven Day Streak','العب سبعة أيام متتالية','Play on seven consecutive days','streak_days',7,'gold',150,70),
('puzzle_collector','جامع الألغاز','Puzzle Collector','اجمع 100 نجمة','Collect 100 stars','stars',100,'gold',150,75),
('social_champion','بطل اجتماعي','Social Champion','أكمل خمسة تحديات موثقة','Complete five verified challenges','verified_challenges',5,'diamond',250,120),
('legendary_mind','العقل الأسطوري','Legendary Mind','أكمل 500 مرحلة موثقة','Complete 500 verified stages','verified_stages',500,'legendary',1000,500)
on conflict (achievement_id) do nothing;

insert into public.task_templates
  (task_template_id,title_ar,title_en,description_ar,description_en,cadence,task_type,target_value,reward_xp,reward_coins)
values
('daily_play_sudoku','العب سودوكو','Play Sudoku','العب مرحلة سودوكو واحدة','Play one Sudoku stage','daily','game_completed:sudoku',1,15,5),
('daily_try_two_games','جرّب لعبتين','Try Two Games','أكمل مرحلتين من لعبتين مختلفتين','Complete stages in two different games','daily','distinct_games',2,25,10),
('daily_three_stars','ثلاث نجوم','Three Stars','احصل على ثلاث نجوم في مرحلة','Earn three stars on a stage','daily','three_star_stages',1,20,10),
('weekly_twenty_five','خمسة وعشرون مرحلة','Twenty Five Stages','أكمل 25 مرحلة','Complete 25 stages','weekly','verified_stages',25,100,50),
('weekly_six_games','ست ألعاب','Six Games','العب ست ألعاب مختلفة','Play six different games','weekly','distinct_games',6,120,60),
('weekly_hard_five','خمسة ألغاز صعبة','Five Hard Puzzles','أكمل خمس مراحل متقدمة أو خبيرة','Complete five advanced or expert stages','weekly','hard_stages',5,140,70)
on conflict (task_template_id) do nothing;
