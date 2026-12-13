-- Hanya membaca aturan akses, tidak mengubah apa pun
select jsonb_pretty(coalesce(jsonb_agg(to_jsonb(p)), '[]'::jsonb)) as hasil
from (
  select schemaname, tablename, policyname, cmd, roles, qual, with_check
  from pg_policies
  where schemaname in ('public', 'storage')
  order by schemaname, tablename, policyname
) p;
