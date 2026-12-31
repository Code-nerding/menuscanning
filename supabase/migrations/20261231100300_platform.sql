-- Supabase-specific: live updates and image storage.

alter publication supabase_realtime add table public.orders, public.notifications;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('menu-media', 'menu-media', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

-- Objects are stored as <restaurant_id>/<file>. Reads use the public URL and
-- need no policy; listing, writing and deleting are limited to managers.
create policy "managers read menu media" on storage.objects for select to authenticated
  using (bucket_id = 'menu-media' and (storage.foldername(name))[1] in
    (select id::text from app_private.my_restaurant_ids('manager') id));
create policy "managers upload menu media" on storage.objects for insert to authenticated
  with check (bucket_id = 'menu-media' and (storage.foldername(name))[1] in
    (select id::text from app_private.my_restaurant_ids('manager') id));
create policy "managers delete menu media" on storage.objects for delete to authenticated
  using (bucket_id = 'menu-media' and (storage.foldername(name))[1] in
    (select id::text from app_private.my_restaurant_ids('manager') id));
