-- مصدر اشتراك الإشعارات (لتجاهل نسخ قديمة مثبتة من zypro-sa.github.io وتسبب تكرار الإشعار)
alter table push_subscriptions add column if not exists origin text;
