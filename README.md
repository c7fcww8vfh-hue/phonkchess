# ngphu hub — Gợi ý nước đi cờ vua (Roblox Studio / Luau)

Bộ gợi ý nước đi cờ vua độc lập viết bằng **Luau chuẩn** (chỉ dùng API chính thức của Roblox Studio, không dùng hàm executor), giao diện **100% tiếng Việt** với tên menu **ngphu hub**.

## Cấu trúc tệp
- `ChessHintEngine.lua`: `ModuleScript` — Bộ máy tính nước đi tốt nhất (Iterative Deepening, Negamax Alpha-Beta, Quiescence, MVV-LVA, bảng điểm vị trí quân PST, kiểm tra hợp lệ mã FEN, hỗ trợ nhập thành, bắt tốt qua đường và phong cấp).
- `HintMenuClient.lua`: `LocalScript` — Menu **ngphu hub** (nút nổi & phím tắt `M`, kéo thả được bằng chuột/cảm ứng, công tắc bật/tắt gợi ý, chọn mức độ phân tích, ô nhập mã FEN, nút khôi phục mặc định và khung hiển thị kết quả chi tiết).

## Cách cài đặt trong Roblox Studio
1. Tạo một `ModuleScript` tên `ChessHintEngine` trong `ReplicatedStorage` và dán nội dung từ `ChessHintEngine.lua`.
2. Tạo một `LocalScript` tên `HintMenuClient` trong `StarterPlayer > StarterPlayerScripts` và dán nội dung từ `HintMenuClient.lua`.
3. Nhấn **Play** trong Roblox Studio:
   - Bấm nút **ngphu hub (M)** ở cạnh trái màn hình hoặc nhấn phím `M` để mở/đóng menu.
   - Bật công tắc **Gợi ý nước đi: BẬT** để kích hoạt phân tích.
   - Chọn mức độ phân tích: **Nhanh (2)**, **Cân bằng (3)** hoặc **Sâu (4)**.
   - Dán mã **FEN** của thế cờ cần phân tích (hoặc bấm **Mặc định** để quay về thế cờ khai cuộc) rồi bấm **Phân tích**.

## Chống lag & chống lỗi
- Tự động giới hạn thời gian tìm kiếm (`timeBudget`) và nhường khung hình (`task.wait()`) mỗi `1200` nút để giữ FPS mượt.
- Hủy ngay lập tức lượt phân tích đang chạy khi tắt gợi ý hoặc khi người dùng bấm phân tích thế cờ mới (`searchToken`).
- Bọc `pcall` cho thao tác nạp module, phân tích và callback adapter; kiểm tra chặt chẽ dữ liệu đầu vào FEN.
- Tự động dọn toàn bộ kết nối sự kiện khi giao diện bị hủy.

## Tích hợp với game cờ vua của riêng bạn
Trong `HintMenuClient.lua`, bạn có thể gán bảng `BoardAdapter` để lấy mã FEN trực tiếp từ bàn cờ của bạn và tô sáng nước đi gợi ý:

```lua
local BoardAdapter = {
	getFEN = function()
		return nil -- trả về chuỗi FEN hiện tại của bàn cờ bạn
	end,
	onBestMove = function(fromSq, toSq, result)
		-- tô sáng ô đi (fromSq) và ô đến (toSq)
	end,
	onClearHint = function()
		-- xóa tô sáng khi tắt gợi ý
	end,
}
```
