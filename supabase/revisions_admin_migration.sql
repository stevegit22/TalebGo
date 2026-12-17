-- TalebGo revision library upgrade
-- Run once in Supabase SQL Editor for an existing TalebGo database.
-- This lets admin accounts open PDFs from the admin library while keeping
-- the bucket private and student downloads restricted to published grade matches.

drop policy if exists "Admins read revision files" on storage.objects;
create policy "Admins read revision files" on storage.objects
for select to authenticated
using (
  bucket_id = 'talebgo-revisions'
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin'
  )
);
