-- رسائل الجوال التلقائية للاجتماعات: إعدادات في لوحة التحكم + أنواع الرسائل في السجل
alter table public.org_settings
  add column if not exists sms_enabled boolean not null default true,
  add column if not exists sms_team boolean not null default true,
  add column if not exists sms_thanks boolean not null default true,
  add column if not exists sms_reminder_minutes int not null default 1440 check (sms_reminder_minutes in (0, 60, 120, 180, 1440));

alter table public.meeting_sms drop constraint if exists meeting_sms_kind_check;
alter table public.meeting_sms add constraint meeting_sms_kind_check
  check (kind in ('details', 'reminder', 'created', 'rescheduled', 'postponed', 'cancelled', 'thanks'));
alter table public.meeting_sms add column if not exists audience text not null default 'client' check (audience in ('client', 'team'));

notify pgrst, 'reload schema';
