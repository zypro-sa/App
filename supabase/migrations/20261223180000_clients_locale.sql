-- لغة التواصل مع العميل: تُرسل له رسائل الجوال (والدعوات لاحقًا) بها
alter table public.clients add column if not exists locale text not null default 'ar' check (locale in ('ar', 'en'));
notify pgrst, 'reload schema';
