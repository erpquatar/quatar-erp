-- Migration 15: thông báo đẩy (Web Push) ra điện thoại kể cả khi app đóng
-- push_subscriptions: thiết bị đã bật thông báo; push_state: chống gửi trùng; pending_tasks(): việc đang chờ từng người.
create table push_subscriptions (
  endpoint   text primary key,
  user_id    uuid not null references profiles(id) on delete cascade,
  p256dh     text not null,
  auth       text not null,
  ua         text,
  created_at timestamptz not null default now(),
  last_ok    timestamptz
);
alter table push_subscriptions enable row level security;
create policy own_sel on push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy own_ins on push_subscriptions for insert to authenticated with check (user_id = auth.uid());
create policy own_upd on push_subscriptions for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy own_del on push_subscriptions for delete to authenticated using (user_id = auth.uid());
grant select, insert, update, delete on push_subscriptions to authenticated, service_role;
revoke all on push_subscriptions from anon;

create table push_state (
  user_id     uuid primary key references profiles(id) on delete cascade,
  last_keys   text[] not null default '{}',
  last_remind timestamptz
);
alter table push_state enable row level security;
grant select, insert, update, delete on push_state to service_role;
revoke all on push_state from anon, authenticated;

-- Việc đang chờ một người (cùng logic chuông thông báo trong app). Mỗi việc: k = khóa, t = nội dung, old = quá 24 giờ.
create or replace function pending_tasks(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as
$$ declare p profiles; r jsonb := '[]'; begin
  select * into p from profiles where id = p_user and active;
  if p.id is null then return r; end if;
  -- đơn hàng theo vai trò
  select r || coalesce(jsonb_agg(jsonb_build_object('k', 'o:' || o.id || ':' || o.status, 'old', o.created_at < now() - interval '24 hours',
     't', 'Đơn ' || o.id || ' · ' || d.ten || ' ' || case o.status when 'cho_gsv' then 'chờ GSV duyệt' when 'cho_kt' then 'chờ Kế toán duyệt' when 'cho_ceo' then 'chờ CEO duyệt ngoại lệ'
        when 'cho_xuat' then 'chờ xếp xe' when 'xep_xe' then 'chờ xuất kho' when 'da_xuat' then 'chờ xác nhận đã giao' when 'da_giao' then 'chờ ghi hóa đơn' when 'tra_lai' then 'bị trả lại – cần sửa' end)), '[]')
    into r
    from orders o join dealers d on d.id = o.dealer_id
   where (p.role = 'ceo' and o.status = 'cho_ceo')
      or (p.role = 'gsv' and o.status = 'cho_gsv' and d.vung = p.vung)
      or (p.role = 'ke_toan' and o.status in ('cho_kt','cho_xuat','da_xuat','da_giao'))
      or (p.role = 'to_truong' and o.status = 'xep_xe')
      or (o.status = 'tra_lai' and (o.created_by = p.id or o.nvkd_id = p.id or (p.role = 'dai_ly' and o.dealer_id = p.dealer_id)));
  if p.role = 'ceo' then
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'l:' || id, 'old', created_at < now() - interval '24 hours', 't', 'Lệnh SX ' || id || ' chờ CEO duyệt')), '[]') into r from production_orders where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'd:' || id, 'old', ts < now() - interval '24 hours', 't', 'Hàng lỗi ' || id || ' (' || coalesce(de_xuat,'') || ') chờ CEO duyệt')), '[]') into r from defects where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'k:' || id, 'old', mo_luc < now() - interval '24 hours', 't', 'Kiểm kê ' || ky || ' chờ CEO duyệt')), '[]') into r from stocktakes where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'oc:' || id || ':' || status, 'old', true, 't', 'Ách tắc: đơn ' || id || ' ' || case status when 'cho_gsv' then 'chờ GSV duyệt' when 'cho_kt' then 'chờ Kế toán duyệt' when 'cho_xuat' then 'chờ xếp xe' when 'xep_xe' then 'chờ xuất kho' when 'da_xuat' then 'chờ xác nhận giao' else 'chờ ghi hóa đơn' end || ' quá 24 giờ')), '[]') into r
      from orders where status in ('cho_gsv','cho_kt','cho_xuat','xep_xe','da_xuat','da_giao') and created_at < now() - interval '24 hours';
  end if;
  if p.role = 'ke_toan' then
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'p:' || id, 'old', created_at < now() - interval '24 hours', 't', 'PO ' || id || ' chờ đặt NCC')), '[]') into r from purchase_orders where status = 'de_nghi';
  end if;
  if p.role = 'to_truong' then
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'lc:' || id, 'old', coalesce(duyet_luc, created_at) < now() - interval '24 hours', 't', 'Lệnh SX ' || id || case status when 'cho_can' then ' chờ cân' else ' đang cân dở' end)), '[]') into r from production_orders where status in ('cho_can','dang_can');
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'q:' || id, 'old', ts < now() - interval '24 hours', 't', 'IQC lô ' || lot_code || ' chờ lấy mẫu')), '[]') into r from iqc_checks where status = 'cho_lay_mau';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'dp:' || id, 'old', ts < now() - interval '24 hours', 't', 'Hàng lỗi ' || id || ' chờ đề xuất xử lý')), '[]') into r from defects where status = 'cho_de_xuat';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'kd:' || id, 'old', mo_luc < now() - interval '48 hours', 't', 'Kiểm kê ' || ky || ' chưa gửi duyệt')), '[]') into r from stocktakes where status = 'dang_dem';
  end if;
  return r;
end $$;
revoke execute on function pending_tasks(uuid) from public, anon, authenticated;
grant execute on function pending_tasks(uuid) to service_role;
