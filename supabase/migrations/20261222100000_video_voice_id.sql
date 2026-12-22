-- الصوت الافتراضي من حساب ElevenLabs للتعليق السعودي (فارغ = صوت فهد)
alter table public.org_settings
  add column if not exists video_voice_id text not null default '' check (video_voice_id ~ '^[A-Za-z0-9]{0,40}$');
notify pgrst, 'reload schema';
