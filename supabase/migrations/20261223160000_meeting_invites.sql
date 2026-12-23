-- دعوات الاجتماع بالبريد مع تأكيد الحضور (تأكيد / طلب تأجيل / اعتذار)
-- لكل مستلم رمز خاص في رابط الرد؛ الكتابة من دالة meeting-invite فقط، والقراءة لمن يرى الاجتماع.
create table if not exists public.meeting_invites (
  id uuid primary key default gen_random_uuid(),
  meeting_id uuid not null references public.meetings(id) on delete cascade,
  contact_id uuid references public.contacts(id) on delete set null,
  name text,
  email text not null,
  token uuid not null unique default gen_random_uuid(),
  response text not null default 'pending' check (response in ('pending', 'accepted', 'reschedule', 'declined')),
  note text,
  responded_at timestamptz,
  sent_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.profiles(id),
  unique (meeting_id, email)
);
create index if not exists meeting_invites_meeting_idx on public.meeting_invites (meeting_id);

alter table public.meeting_invites enable row level security;
drop policy if exists meeting_invites_select on public.meeting_invites;
create policy meeting_invites_select on public.meeting_invites for select to authenticated
  using (exists (select 1 from public.meetings m where m.id = meeting_id));

alter table public.org_settings add column if not exists email_invites boolean not null default true;

notify pgrst, 'reload schema';
