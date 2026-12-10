-- Migration 18: phân hệ Giao việc
-- Mọi tài khoản giao việc được cho bất kỳ ai có tài khoản; người phụ trách nhận thông báo; CEO xem tổng và cảnh báo quá hạn.
create table tasks (
  id          text primary key,
  noi_dung    text not null check (length(trim(noi_dung)) > 0),
  han         timestamptz not null,
  assignee    uuid not null references profiles(id),
  created_by  uuid not null references profiles(id) default auth.uid(),
  ghi_chu     text,
  files       jsonb not null default '[]',      -- [{path, name, type, size}] trong kho file 'viec'
  status      text not null default 'moi' check (status in ('moi','dang_lam','hoan_thanh','huy')),
  ket_qua     text,                             -- người phụ trách ghi khi hoàn thành
  done_at     timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  ngay_giao   date not null default ((now() at time zone 'Asia/Ho_Chi_Minh')::date)  -- ngày giao việc, tự động, khóa không sửa
);
create index on tasks(assignee, status);
create index on tasks(created_by);
create or replace function task_lock_ngay_giao() returns trigger language plpgsql as
$$ begin new.ngay_giao := old.ngay_giao; return new; end $$;
create trigger trg_task_ngay_giao before update on tasks for each row execute function task_lock_ngay_giao();
create table task_logs (
  id        bigint generated always as identity primary key,
  task_id   text not null references tasks(id) on delete cascade,
  user_id   uuid references profiles(id) default auth.uid(),
  ts        timestamptz not null default now(),
  action    text not null,
  ghi_chu   text
);
alter table tasks enable row level security;
alter table task_logs enable row level security;
create policy r_task on tasks for select to authenticated using (assignee = auth.uid() or created_by = auth.uid() or has_role('ceo'));
create policy r_log on task_logs for select to authenticated using (exists (select 1 from tasks t where t.id = task_id and (t.assignee = auth.uid() or t.created_by = auth.uid() or has_role('ceo'))));
grant select on tasks, task_logs to authenticated;
grant select, insert, update, delete on tasks, task_logs to service_role;
revoke all on tasks, task_logs from anon;

-- Tạo đầu việc (mã tự động CV-yymm-###)
create or replace function create_task(p_noi_dung text, p_han timestamptz, p_assignee uuid, p_ghi_chu text default null, p_files jsonb default '[]') returns text
language plpgsql security definer set search_path = public as
$$ declare v_id text; begin
  if my_role() is null then raise exception 'Chưa đăng nhập' using errcode = '42501'; end if;
  if coalesce(trim(p_noi_dung),'') = '' then raise exception 'Nhập nội dung đầu việc'; end if;
  if p_han is null then raise exception 'Chọn thời gian hoàn thành'; end if;
  if not exists (select 1 from profiles where id = p_assignee and active) then raise exception 'Người phụ trách không có tài khoản đang hoạt động'; end if;
  v_id := next_no('CV-' || to_char(now() at time zone 'Asia/Ho_Chi_Minh', 'YYMM'), 3);
  insert into tasks(id, noi_dung, han, assignee, created_by, ghi_chu, files) values (v_id, trim(p_noi_dung), p_han, p_assignee, auth.uid(), nullif(trim(p_ghi_chu),''), coalesce(p_files,'[]'));
  insert into task_logs(task_id, action, ghi_chu) values (v_id, 'Giao việc', (select ho_ten from profiles where id = p_assignee));
  return v_id;
end $$;

-- Cập nhật đầu việc. Người giao / CEO: sửa nội dung, hạn, người phụ trách, ghi chú, file, hủy, mở lại.
-- Người phụ trách: chuyển Đang làm / Hoàn thành (kèm kết quả, file kết quả).
create or replace function update_task(p_id text, p jsonb) returns void
language plpgsql security definer set search_path = public as
$$ declare t tasks; owner boolean; doer boolean; st text := p->>'status'; begin
  select * into t from tasks where id = p_id for update;
  if t.id is null then raise exception 'Không tìm thấy đầu việc %', p_id; end if;
  owner := t.created_by = auth.uid() or has_role('ceo');
  doer := t.assignee = auth.uid();
  if not (owner or doer) then raise exception 'Không có quyền với đầu việc này' using errcode = '42501'; end if;
  if (p ? 'noi_dung' or p ? 'han' or p ? 'assignee' or p ? 'ghi_chu') and not owner then raise exception 'Chỉ người giao việc hoặc CEO được sửa nội dung, hạn, người phụ trách'; end if;
  if st = 'huy' and not owner then raise exception 'Chỉ người giao việc hoặc CEO được hủy'; end if;
  if st in ('dang_lam','hoan_thanh') and not (doer or owner) then raise exception 'Không có quyền'; end if;
  if p ? 'assignee' and not exists (select 1 from profiles where id = (p->>'assignee')::uuid and active) then raise exception 'Người phụ trách không hợp lệ'; end if;
  update tasks set
    noi_dung = coalesce(nullif(trim(p->>'noi_dung'),''), noi_dung),
    han      = coalesce((p->>'han')::timestamptz, han),
    assignee = coalesce((p->>'assignee')::uuid, assignee),
    ghi_chu  = case when p ? 'ghi_chu' then nullif(trim(p->>'ghi_chu'),'') else ghi_chu end,
    files    = case when p ? 'files' then p->'files' else files end,
    ket_qua  = case when p ? 'ket_qua' then nullif(trim(p->>'ket_qua'),'') else ket_qua end,
    status   = coalesce(st, status),
    done_at  = case when st = 'hoan_thanh' then now() when st in ('moi','dang_lam') then null else done_at end,
    updated_at = now()
  where id = p_id;
  insert into task_logs(task_id, action, ghi_chu) values (p_id,
    case st when 'dang_lam' then 'Bắt đầu làm' when 'hoan_thanh' then 'Hoàn thành' when 'huy' then 'Hủy đầu việc' when 'moi' then 'Mở lại' else
      case when p ? 'assignee' and (p->>'assignee')::uuid <> t.assignee then 'Chuyển người phụ trách' else 'Cập nhật' end end,
    coalesce(p->>'log', case when p ? 'assignee' and (p->>'assignee')::uuid <> t.assignee then (select ho_ten from profiles where id = (p->>'assignee')::uuid) end, p->>'ket_qua'));
end $$;
revoke execute on function create_task(text, timestamptz, uuid, text, jsonb), update_task(text, jsonb) from public, anon;
grant execute on function create_task(text, timestamptz, uuid, text, jsonb), update_task(text, jsonb) to authenticated, service_role;

-- Menu: mọi vai trò có "Việc của tôi"; CEO có thêm "Tổng hợp đầu việc"
insert into role_modules(role, module, quyen) values
 ('ceo','tasks','X,T,S'),('gsv','tasks','X,T,S'),('nvkd','tasks','X,T,S'),('ke_toan','tasks','X,T,S'),('to_truong','tasks','X,T,S'),('dai_ly','tasks','X,T,S'),('ceo','tasks_all','X,S')
on conflict (role, module) do nothing;

-- Thông báo đẩy: thêm việc được giao, việc quá hạn (CEO thấy toàn bộ), việc mình giao đã xong
create or replace function pending_tasks(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as
$$ declare p profiles; r jsonb := '[]'; begin
  select * into p from profiles where id = p_user and active;
  if p.id is null then return r; end if;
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
  -- việc được giao cho tôi
  select r || coalesce(jsonb_agg(jsonb_build_object('k', 't:' || t.id, 'old', t.han < now(),
     't', 'Việc ' || t.id || ': ' || left(t.noi_dung, 80) || case when t.han < now() then ' – QUÁ HẠN ' else ' – hạn ' end || to_char(t.han at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'))), '[]') into r
    from tasks t where t.assignee = p.id and t.status in ('moi','dang_lam');
  -- việc tôi giao đã hoàn thành (3 ngày gần nhất)
  select r || coalesce(jsonb_agg(jsonb_build_object('k', 'td:' || t.id, 'old', false, 't', 'Việc ' || t.id || ' đã hoàn thành: ' || left(t.noi_dung, 60) || ' (' || (select ho_ten from profiles where id = t.assignee) || ')')), '[]') into r
    from tasks t where t.created_by = p.id and t.assignee <> p.id and t.status = 'hoan_thanh' and t.done_at > now() - interval '3 days';
  if p.role = 'ceo' then
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'l:' || id, 'old', created_at < now() - interval '24 hours', 't', 'Lệnh SX ' || id || ' chờ CEO duyệt')), '[]') into r from production_orders where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'd:' || id, 'old', ts < now() - interval '24 hours', 't', 'Hàng lỗi ' || id || ' (' || coalesce(de_xuat,'') || ') chờ CEO duyệt')), '[]') into r from defects where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'k:' || id, 'old', mo_luc < now() - interval '24 hours', 't', 'Kiểm kê ' || ky || ' chờ CEO duyệt')), '[]') into r from stocktakes where status = 'cho_ceo';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'oc:' || id || ':' || status, 'old', true, 't', 'Ách tắc: đơn ' || id || ' ' || case status when 'cho_gsv' then 'chờ GSV duyệt' when 'cho_kt' then 'chờ Kế toán duyệt' when 'cho_xuat' then 'chờ xếp xe' when 'xep_xe' then 'chờ xuất kho' when 'da_xuat' then 'chờ xác nhận giao' else 'chờ ghi hóa đơn' end || ' quá 24 giờ')), '[]') into r
      from orders where status in ('cho_gsv','cho_kt','cho_xuat','xep_xe','da_xuat','da_giao') and created_at < now() - interval '24 hours';
    select r || coalesce(jsonb_agg(jsonb_build_object('k', 'tq:' || t.id, 'old', true, 't', 'Việc quá hạn ' || t.id || ' · ' || pr.ho_ten || ': ' || left(t.noi_dung, 60))), '[]') into r
      from tasks t join profiles pr on pr.id = t.assignee where t.status in ('moi','dang_lam') and t.han < now() and t.assignee <> p.id;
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
