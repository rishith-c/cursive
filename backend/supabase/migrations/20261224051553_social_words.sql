-- "chinks in the rock" is an ordinary thing to say outdoors: the word leaves the refused list.
create or replace function private.clean(t text) returns boolean
language sql immutable set search_path = '' as $$
  select t !~* '\m(n[i1]gg(er|a)s?|f[a4]gg?[o0]ts?|k[i1]kes?|sp[i1]cs?|tr[a4]nn(y|ies)|r[e3]t[a4]rds?|cunts?|kys|kill yourself)\M';
$$;
