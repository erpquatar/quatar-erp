# ERP Quatar Crop Science

Phần mềm quản trị cho nhà máy phân bón Quatar: kinh doanh, kho, sản xuất – QC, kế toán, danh mục, nhân sự.

- **Giao diện:** trang tĩnh (`index.html`, `app.js`, `style.css`) chạy trên GitHub Pages.
- **Dữ liệu:** Supabase (Postgres + đăng nhập + phân quyền theo vai trò, RLS trên mọi bảng).
- **Cơ sở dữ liệu:** các file migration nằm trong `db/`, chạy theo thứ tự số.

## Phiên bản 0.10 (10/12/2026)
- Cố định tiêu đề: thanh tiêu đề trang luôn ở trên cùng (cả điện thoại); dòng tiêu đề cột của mọi bảng đứng yên khi kéo dữ liệu; cột đầu ma trận quyền cố định khi kéo ngang; tiêu đề khung chi tiết (drawer) cố định.
- Điện thoại: thanh tiêu đề gọn 1 dòng; bấm ảnh đại diện để Đổi mật khẩu / Đăng xuất.

## Phiên bản 0.9 (10/12/2026)
- Phân hệ **Công việc → Giao việc** cho mọi tài khoản: mã việc tự động CV-YYMM-###, ngày giao tự động, nội dung, hạn hoàn thành, người phụ trách (chọn từ danh sách tài khoản), ghi chú, file/ảnh đính kèm (không bắt buộc, ≤10 MB, kho riêng tư `viec`).
- Người phụ trách nhận thông báo (chuông + đẩy ra điện thoại); bấm Bắt đầu / Báo hoàn thành kèm kết quả, ảnh; người giao sửa, chuyển người, hủy, mở lại; lịch sử đầy đủ.
- CEO: **Tổng hợp đầu việc** của mọi tài khoản, cảnh báo quá hạn, thống kê theo người (quá hạn, tỷ lệ đúng hạn), lọc, xuất CSV; cảnh báo quá hạn trên Tổng quan điều hành.
- SQL: db/18_tasks.sql, db/19_task_files.sql.

## Phiên bản 0.8 (10/12/2026)
- Thông báo đẩy ra điện thoại kể cả khi app đóng (Web Push): máy chủ kiểm tra 5 phút/lần, việc mới gửi ngay (6:00–21:00), việc quá 24 giờ nhắc lại 3 giờ/lần (7:00–19:00). Nút "Gửi thử" trong chuông.

## Phiên bản 0.7 (10/12/2026)
- Chuông thông báo: mỗi vai trò thấy việc đang chờ mình, việc quá 24 giờ được nhắc đỏ; CEO / Admin thấy thêm việc ách tắc của các bộ phận. Bật thông báo để nhận nhắc ra màn hình điện thoại khi app đang mở hoặc chạy nền.
- Ma trận phân quyền chỉnh trực tiếp (CEO / Admin): mỗi ô chọn tối đa 4 quyền Xem, Tạo, Sửa, Duyệt, Hủy.
- Dashboard: doanh thu theo tuần trong tháng (so kế hoạch tuần), công nợ dạng biểu đồ cột theo tuổi nợ.

## Phiên bản 0.6 (22/11/2026)
- Đủ các phân hệ: Sản xuất – QC (công thức phối trộn có phiên bản, lệnh SX + phiếu cân quét mã chặn lệch ±1%, IQC, mẫu lưu, truy xuất lô 2 chiều, bảo trì + yêu cầu sửa chữa); Kho (hàng lỗi & hủy, kiểm kê, nhập – xuất – tồn); Điều hành (chờ CEO duyệt, giá thành); Kế toán (mua hàng – PO – đề xuất mua, giao vận, xuất MISA); Kinh doanh (đi tuyến có ảnh, KPI); Nhân sự (chấm công).

## Phiên bản 0.5 (22/11/2026)
- Dashboard điều hành chạy số liệu thật: doanh thu tháng so kế hoạch, đơn mới, nợ quá hạn, đơn chờ duyệt, giá trị tồn, hàng dưới mức báo; biểu đồ doanh thu theo ngày, doanh số NVKD so mục tiêu, tuổi nợ, cảnh báo cần xử lý. CEO đặt kế hoạch doanh thu tháng và mục tiêu từng NVKD.
- Rà soát giao diện: menu, tiêu đề, ô số liệu xuống dòng, không còn chữ bị cắt trên máy tính và điện thoại.

## Phiên bản 0.4 (22/11/2026)
- Chính sách bán hàng: mỗi loại đại lý có CK tối đa chung và nhiều chương trình (điều kiện đạt → tặng hàng và/hoặc chiết khấu); lên đơn tự báo chương trình đạt, tự ghi hàng tặng; CK của chương trình đã đạt không phải chờ CEO.

## Phiên bản 0.3 (22/11/2026)
- Cài được như ứng dụng (PWA) trên Android, iPhone, máy tính: biểu tượng riêng, mở toàn màn hình.

## Phiên bản 0.2 (22/11/2026)
- Đơn hàng: lên đơn (gợi ý đại lý, sản phẩm, tự hiện địa chỉ – SĐT – dư nợ), cảnh báo vượt chính sách, GSV duyệt → Kế toán duyệt → CEO duyệt ngoại lệ → xếp xe → xuất kho FIFO → xác nhận giao → ghi hóa đơn; trả lại, sửa gửi lại, hủy có lý do; lịch sử xử lý.
- Đại lý & công nợ: dư nợ, quá hạn, hóa đơn, ghi thu tiền.
- Chính sách chiết khấu theo kỳ và loại đại lý.

## Phiên bản 0.1 (22/11/2026)
- Đăng nhập bằng tên đăng nhập; tài khoản do CEO / Admin cấp, bắt đổi mật khẩu lần đầu.
- Menu theo bộ phận, chỉ hiện phân hệ đúng quyền của vai trò.
- Danh mục đầy đủ (khách hàng, thành phẩm, NVL, bao bì, NCC, kho & vị trí, nhà xe, máy, danh mục chung): thêm, sửa, ngừng dùng, xóa khi chưa phát sinh.
- Kho: Nhập kho, Xuất kho, Điều chuyển (lưu nháp → ghi sổ → hủy có lý do), tồn kho theo mặt hàng / lô, in phiếu.
- Người dùng & phân quyền: tạo tài khoản kèm vai trò và phạm vi, khóa / mở, đặt lại mật khẩu.

Khóa Supabase trong `app.js` là khóa công khai (anon), an toàn để đưa lên web; mọi quyền được kiểm tra phía máy chủ.
