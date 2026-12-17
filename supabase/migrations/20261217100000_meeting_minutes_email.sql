-- إرسال ملخص المحضر للعميل بالإيميل (دالة send-minutes)
alter table meetings add column if not exists minutes_sent_at timestamptz;
alter table meetings add column if not exists minutes_sent_to text[];
alter table meetings add column if not exists minutes_sent_by uuid references profiles(id);
