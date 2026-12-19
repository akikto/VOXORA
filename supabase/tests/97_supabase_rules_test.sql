-- Supabase refuses an UPDATE or DELETE without a WHERE when the request comes
-- from an app (extension "safeupdate"), and the plain PostgreSQL used for these
-- tests does not. So the text of every function is checked instead.

do $$
declare bad text;
begin
  select string_agg(p.proname || ': ' || trim(s.line), '; ') into bad
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    cross join lateral regexp_split_to_table(
      regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), ';') as s(line)
   where s.line ~* '\m(update\s+public\.\w+(\s+\w+)?\s+set|delete\s+from)\M'
     and s.line !~* '\mwhere\M';
  perform t.ok(bad is null, 'every UPDATE and DELETE in a function has a WHERE (' || coalesce(bad, 'all fine') || ')');
end $$;
