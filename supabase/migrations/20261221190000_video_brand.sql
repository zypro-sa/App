-- هوية الفيديو الثابتة (لوحة التحكم ← هوية الفيديو): اللون، الدعوة، سطر الختام وعبارته، وإظهار التواصل في التذييل
alter table public.org_settings
  add column if not exists video_accent text not null default '#18C894'
    check (video_accent ~ '^#[0-9A-Fa-f]{6}$'),
  add column if not exists video_cta_ar text not null default 'اطلب الخدمة الآن',
  add column if not exists video_cta_en text not null default 'Request the service now',
  add column if not exists video_tagline_ar text not null default 'لخدمات وحلول الأعمال',
  add column if not exists video_tagline_en text not null default 'Business Services & Solutions',
  add column if not exists video_outro_vo_ar text not null default '',
  add column if not exists video_outro_vo_en text not null default '',
  add column if not exists video_show_contact boolean not null default true;

notify pgrst, 'reload schema';
