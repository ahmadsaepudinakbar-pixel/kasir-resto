-- Hanya membaca susunan database, tidak mengubah apa pun dan tidak mengambil isi data
select jsonb_pretty(jsonb_build_object(
  'kolom', (select jsonb_agg(concat_ws(' | ', table_name, column_name, data_type, is_nullable, column_default)
              order by table_name, ordinal_position)
            from information_schema.columns where table_schema = 'public'),
  'fungsi', (select jsonb_agg(pg_get_functiondef(p.oid))
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prokind = 'f'),
  'aturan', (select jsonb_agg(to_jsonb(x)) from pg_policies x where schemaname in ('public','storage')),
  'trigger', (select jsonb_agg(pg_get_triggerdef(t.oid))
              from pg_trigger t join pg_class c on c.oid = t.tgrelid
              join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'public' and not t.tgisinternal)
)) as hasil;
