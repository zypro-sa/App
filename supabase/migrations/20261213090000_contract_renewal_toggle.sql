-- تنبيه التجديد اختياري (نعم/لا) لكل عقد؛ عند «لا» لا يُرسل تنبيه قبل انتهاء العقد
alter table documents add column if not exists renewal_notice boolean not null default true;

create or replace function document_notifications() returns integer
language plpgsql security definer set search_path = public as $$
declare
  today date := (now() at time zone 'Asia/Riyadh')::date;
  n_before integer;
  r record;
  u uuid;
  en boolean;
begin
  select count(*) into n_before from notifications;
  for r in
    select d.id, d.ref, d.title, d.contract_end, d.created_by, c.name as client
    from documents d left join clients c on c.id = d.client_id
    where d.deleted_at is null and d.kind = 'contract' and d.status in ('issued', 'signed')
      and d.renewal_notice
      and d.contract_end is not null
      and d.contract_end >= today
      and d.contract_end - d.renewal_notice_days <= today
  loop
    for u in
      select r.created_by union select id from profiles where role = 'owner' and is_active
    loop
      en := user_is_en(u);
      perform notify_user(u, 'contract_renewal',
        case when en then 'Contract ends on ' || to_char(r.contract_end, 'DD/MM/YYYY')
             else 'ينتهي العقد في ' || to_char(r.contract_end, 'DD/MM/YYYY') end,
        coalesce(r.ref, '') || ' · ' || coalesce(nullif(r.title, ''), '') || coalesce(' · ' || r.client, ''),
        '/more/documents/' || r.id, null, r.id, '-infinity'::timestamptz);
    end loop;
  end loop;
  return (select count(*) from notifications) - n_before;
end $$;
