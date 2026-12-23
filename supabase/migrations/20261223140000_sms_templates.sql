-- نصوص رسائل الجوال للاجتماعات (قابلة للتعديل من لوحة التحكم)؛ المفتاح الفارغ = النص الافتراضي في دالة send-sms
alter table public.org_settings add column if not exists sms_templates jsonb not null default '{}'::jsonb;
notify pgrst, 'reload schema';
