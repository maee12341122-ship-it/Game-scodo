revoke all privileges on all tables in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all sequences in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all functions in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all procedures in schema maydan_legacy_archive
  from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke execute on functions from public, anon, authenticated;