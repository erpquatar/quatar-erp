-- Migration 19 (chỉ chạy trên Supabase): kho file đính kèm cho đầu việc
-- Đường dẫn: <user_id>/<mã việc hoặc 'moi'>/<tên file>. Người tải lên ghi vào thư mục của mình;
-- người giao, người phụ trách và CEO xem được file của đầu việc chứa đường dẫn đó.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('viec', 'viec', false, 10485760, array['image/jpeg','image/png','image/webp','image/heic','application/pdf',
  'application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','text/plain'])
on conflict (id) do nothing;
create policy viec_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'viec' and (storage.foldername(name))[1] = auth.uid()::text);
create policy viec_read on storage.objects for select to authenticated
  using (bucket_id = 'viec' and ((storage.foldername(name))[1] = auth.uid()::text or public.has_role('ceo')
    or exists (select 1 from public.tasks t where (t.assignee = auth.uid() or t.created_by = auth.uid())
               and t.files @> jsonb_build_array(jsonb_build_object('path', storage.objects.name)))));
create policy viec_delete on storage.objects for delete to authenticated
  using (bucket_id = 'viec' and (storage.foldername(name))[1] = auth.uid()::text);
