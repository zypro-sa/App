-- لوحة التحكم: بيانات الشركة في المستندات والتقارير، ومدة تذكير الاجتماعات
alter table org_settings add column if not exists company_name_ar text not null default 'شركة زدايبروا لخدمات وحلول الأعمال';
alter table org_settings add column if not exists company_name_en text not null default 'Zypro Business Services & Solutions Company';
alter table org_settings add column if not exists cr_number text not null default '7050191373';
alter table org_settings add column if not exists vat_number text default '311086877500003';
alter table org_settings add column if not exists city_ar text not null default 'الجبيل – المملكة العربية السعودية';
alter table org_settings add column if not exists city_en text not null default 'Jubail – Kingdom of Saudi Arabia';
alter table org_settings add column if not exists phone text not null default '920002001';
alter table org_settings add column if not exists website text not null default 'www.zypro.sa';
alter table org_settings add column if not exists email text not null default 'info@zypro.sa';
alter table org_settings add column if not exists meeting_reminder_minutes int not null default 120
  check (meeting_reminder_minutes between 15 and 1440);

create or replace function public.generate_notifications()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ksa_now   timestamp := now() at time zone 'Asia/Riyadh';
  day_start timestamptz := date_trunc('day', ksa_now) at time zone 'Asia/Riyadh';
  day_end   timestamptz := day_start + interval '1 day';
  n_before  integer;
  r record;
  u uuid;
  mins int;
  h int;
  mm int;
  en boolean;
  when_en text;
  when_ar text;
  lead int := coalesce((select meeting_reminder_minutes from org_settings where id = 1), 120);
begin
  select count(*) into n_before from notifications;

  -- اجتماع قريب (المدة من لوحة التحكم، الافتراضي ساعتان): للحضور ومنشئ الاجتماع (مرة واحدة لكل اجتماع)
  for r in
    select m.id, m.title, m.start_at, m.created_by, c.name as client
    from meetings m left join clients c on c.id = m.client_id
    where m.deleted_at is null and m.status = 'scheduled'
      and m.start_at > now() and m.start_at <= now() + make_interval(mins => lead)
  loop
    mins := greatest(1, ceil(extract(epoch from r.start_at - now()) / 60))::int;
    -- تقريب لأقرب ٥ دقائق إن زادت عن ساعة
    if mins >= 60 then mins := (round(mins / 5.0) * 5)::int; end if;
    h := mins / 60;
    mm := mins % 60;
    when_en := case
      when h = 0 then mins || ' min'
      when mm = 0 then h || case when h = 1 then ' hour' else ' hours' end
      else h || ' h ' || mm || ' min' end;
    when_ar := case
      when h = 0 then mins || ' دقيقة'
      when h = 1 and mm = 0 then 'ساعة'
      when h = 2 and mm = 0 then 'ساعتين'
      when h = 1 then 'ساعة و' || mm || ' دقيقة'
      else h || ' ساعة و' || mm || ' دقيقة' end;
    for u in
      select a.user_id from meeting_attendees a where a.meeting_id = r.id and a.user_id is not null and a.deleted_at is null
      union select r.created_by
    loop
      en := user_is_en(u);
      perform notify_user(u, 'meeting_soon',
        case when en then 'Meeting in ' || when_en else 'اجتماع بعد ' || when_ar end,
        r.title || coalesce(' · ' || r.client, ''),
        '/meetings', 'meeting', r.id, now() - make_interval(mins => lead + 60));
    end loop;
  end loop;

  -- ملخص المهام صباحًا (من ٨ ص بتوقيت السعودية، مرة يوميًا)
  if extract(hour from ksa_now) >= 8 then
    for r in
      select assignee_id,
             count(*) filter (where due_at >= day_start) as today,
             count(*) filter (where due_at < day_start) as overdue
      from tasks
      where deleted_at is null and status <> 'done' and due_at < day_end
      group by assignee_id
    loop
      en := user_is_en(r.assignee_id);
      perform notify_user(r.assignee_id, 'task_due',
        case
          when en and r.today > 0 then 'You have ' || r.today || ' tasks today'
          when en then 'You have overdue tasks'
          when r.today > 0 then 'لديك ' || r.today || ' مهام اليوم'
          else 'لديك مهام متأخرة' end,
        case
          when en and r.overdue > 0 then r.overdue || ' overdue tasks need your attention'
          when en then 'Start your day from the Tasks tab'
          when r.overdue > 0 then r.overdue || ' مهام متأخرة تحتاج متابعتك'
          else 'ابدأ يومك من تبويب المهام' end,
        '/tasks', null, null, day_start);
    end loop;
  end if;

  -- الطلبات المتأخرة (من ٩ ص، مرة يوميًا للمسؤول)
  if extract(hour from ksa_now) >= 9 then
    for r in
      select assignee_id, count(*) as n, min(title) as sample
      from requests
      where deleted_at is null and status in ('new', 'in_progress', 'waiting_client', 'on_hold')
        and due_date < (ksa_now)::date
      group by assignee_id
    loop
      en := user_is_en(r.assignee_id);
      perform notify_user(r.assignee_id, 'request_overdue',
        case
          when en and r.n = 1 then 'A request is past its due date'
          when en then r.n || ' requests are past their due date'
          when r.n = 1 then 'طلب متأخر عن موعده'
          else r.n || ' طلبات متأخرة عن موعدها' end,
        case
          when r.n = 1 then r.sample
          when en then 'Including: ' || r.sample
          else 'منها: ' || r.sample end,
        '/requests', null, null, day_start);
    end loop;
  end if;

  -- متابعات حان موعدها
  for r in
    select f.id, f.title, f.owner_id, f.due_at, f.counterpart
    from followups f
    where f.deleted_at is null and f.status = 'open' and f.due_at <= now()
  loop
    perform notify_user(r.owner_id, 'followup_due',
      case when user_is_en(r.owner_id) then 'A follow-up is due' else 'متابعة حان موعدها' end,
      r.title || coalesce(' · ' || r.counterpart, ''), '/more/followups', 'followup', r.id, r.due_at);
  end loop;

  -- عروض أسعار بلا رد منذ ٣ أيام (أسبوعيًا لمن يملك صلاحية المالية)
  for r in
    select q.id, q.number, c.name as client
    from quotes q join clients c on c.id = q.client_id
    where q.deleted_at is null and q.status = 'sent' and q.sent_at <= current_date - 3
  loop
    for u in
      select p.id from profiles p
      where p.is_active and (p.role = 'owner' or coalesce((p.permissions ->> 'finance.manage')::boolean, false))
    loop
      en := user_is_en(u);
      perform notify_user(u, 'quote_no_reply',
        case when en then 'Quote with no reply' else 'عرض سعر بلا رد' end,
        r.number || ' · ' || r.client || case when en then ' — time for a reminder' else ' — حان وقت التذكير' end,
        '/more/finance', 'quote', r.id, now() - interval '7 days');
    end loop;
  end loop;

  return (select count(*) from notifications) - n_before;
end $function$
;
