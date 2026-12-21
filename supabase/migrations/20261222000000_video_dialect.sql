-- اللهجة الافتراضية للتعليق الصوتي العربي في فيديو التسويق: فصحى (Azure) أو سعودية (ElevenLabs، صوت فهد)
alter table public.org_settings
  add column if not exists video_dialect text not null default 'msa' check (video_dialect in ('msa', 'saudi'));
notify pgrst, 'reload schema';
