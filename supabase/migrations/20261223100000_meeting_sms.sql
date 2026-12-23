-- سجل رسائل SMS للعملاء عن الاجتماعات (تفاصيل الموعد والتذكير المجدول لدى «تقنيات»)
-- الكتابة من دالة send-sms فقط (service role)؛ القراءة لمن يرى الاجتماع.
create table if not exists public.meeting_sms (
  id uuid primary key default gen_random_uuid(),
  meeting_id uuid not null references public.meetings(id) on delete cascade,
  kind text not null check (kind in ('details', 'reminder')),
  phones text[] not null default '{}',
  body text not null default '',
  status text not null check (status in ('sent', 'scheduled', 'cancelled', 'failed')),
  taqnyat_id text,
  scheduled_at timestamptz,
  error text,
  created_at timestamptz not null default now(),
  created_by uuid references public.profiles(id)
);
create index if not exists meeting_sms_meeting_idx on public.meeting_sms (meeting_id, created_at desc);

alter table public.meeting_sms enable row level security;
drop policy if exists meeting_sms_select on public.meeting_sms;
create policy meeting_sms_select on public.meeting_sms for select to authenticated
  using (exists (select 1 from public.meetings m where m.id = meeting_id));

notify pgrst, 'reload schema';
