-- ترقيم العقود يبدأ من 112 (CTR-YYYY-0112) بدل 0001
create or replace function documents_serial() returns trigger
language plpgsql security definer set search_path = public as $$
declare p record;
begin
  if tg_op = 'INSERT' and new.parent_id is not null then
    select kind, serial_year, serial_no into p from documents where id = new.parent_id;
    if found and p.serial_no is not null then
      new.kind := p.kind;
      new.serial_year := p.serial_year;
      new.serial_no := p.serial_no;
      perform pg_advisory_xact_lock(hashtext('documents_serial_' || p.kind), p.serial_year * 100000 + p.serial_no);
      select coalesce(max(revision), 0) + 1 into new.revision
        from documents where kind = p.kind and serial_year = p.serial_year and serial_no = p.serial_no;
    end if;
  end if;
  if new.status <> 'draft' and new.serial_no is null then
    new.serial_year := extract(year from (now() at time zone 'Asia/Riyadh'))::int;
    perform pg_advisory_xact_lock(hashtext('documents_serial_' || new.kind), new.serial_year);
    -- العقود يبدأ ترقيمها من 112
    select coalesce(max(serial_no), case when new.kind = 'contract' then 111 else 0 end) + 1 into new.serial_no
      from documents where kind = new.kind and serial_year = new.serial_year;
    new.revision := 0;
  end if;
  if new.serial_no is not null then
    new.ref := document_prefix(new.kind) || '-' || new.serial_year || '-' || lpad(new.serial_no::text, 4, '0')
               || case when new.revision > 0 then '-v' || (new.revision + 1) else '' end;
  end if;
  return new;
end $$;
