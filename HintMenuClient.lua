-- HintMenuClient.lua (LocalScript - đặt trong StarterPlayer > StarterPlayerScripts)
-- Menu: ngphu hub (toàn bộ tính năng & thông báo bằng tiếng Việt)
-- Yêu cầu: ModuleScript tên "ChessHintEngine" nằm trong ReplicatedStorage.
-- Chỉ sử dụng API chuẩn của Roblox Studio (không dùng hàm executor).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local okLoad, ChessHintEngine = pcall(function()
	return require(ReplicatedStorage:WaitForChild("ChessHintEngine", 10))
end)
if not okLoad or type(ChessHintEngine) ~= "table" then
	warn("[ngphu hub] Không tải được ReplicatedStorage.ChessHintEngine:", ChessHintEngine)
	return
end

-- Dọn giao diện cũ nếu script được chạy lại
local GUI_NAME = "NgphuHubChessHintGui"
local oldGui = playerGui:FindFirstChild(GUI_NAME)
if oldGui then
	oldGui:Destroy()
end

-- Adapter tùy chọn nếu bạn đang tự làm game cờ vua trong Roblox Studio:
-- local BoardAdapter = {
--     getFEN = function() return nil end,           -- trả về chuỗi FEN hiện tại của bàn cờ
--     onBestMove = function(fromSq, toSq, result) end, -- tô sáng ô gợi ý
--     onClearHint = function() end,                 -- xóa tô sáng khi tắt gợi ý
-- }
local BoardAdapter = nil

-- Trạng thái
local menuOpen = false
local hintEnabled = false
local selectedDepth = 3
local searchToken = 0 -- tăng lên để hủy ngay lượt phân tích cũ

local DEFAULT_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local PROMO_NAMES_VI = {
	q = "Hậu",
	r = "Xe",
	b = "Tượng",
	n = "Mã",
}

local function create(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local screenGui = create("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

-- Nút nổi mở menu
local openBtn = create("TextButton", {
	Name = "NutMoMenu",
	Size = UDim2.new(0, 148, 0, 38),
	Position = UDim2.new(0, 16, 0.5, -19),
	BackgroundColor3 = Color3.fromRGB(24, 27, 36),
	TextColor3 = Color3.fromRGB(242, 245, 252),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	Text = "ngphu hub (M)",
	AutoButtonColor = true,
}, screenGui)
create("UICorner", { CornerRadius = UDim.new(0, 10) }, openBtn)
create("UIStroke", { Color = Color3.fromRGB(82, 130, 235), Thickness = 1.4 }, openBtn)

-- Khung menu chính
local panel = create("Frame", {
	Name = "KhungMenuNgphuHub",
	Size = UDim2.new(0, 330, 0, 322),
	Position = UDim2.new(0, 16, 0.5, -161),
	BackgroundColor3 = Color3.fromRGB(20, 22, 30),
	Visible = false,
	Active = true,
}, screenGui)
create("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
create("UIStroke", { Color = Color3.fromRGB(72, 82, 110), Thickness = 1.2 }, panel)

-- Thanh tiêu đề (hỗ trợ kéo thả menu)
local header = create("Frame", {
	Name = "ThanhTieuDe",
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = Color3.fromRGB(29, 33, 45),
	BorderSizePixel = 0,
	Active = true,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 12) }, header)
create("Frame", {
	Size = UDim2.new(1, 0, 0, 12),
	Position = UDim2.new(0, 0, 1, -12),
	BackgroundColor3 = Color3.fromRGB(29, 33, 45),
	BorderSizePixel = 0,
}, header)

create("TextLabel", {
	Size = UDim2.new(1, -60, 0, 24),
	Position = UDim2.new(0, 14, 0, 5),
	BackgroundTransparency = 1,
	Text = "ngphu hub",
	TextColor3 = Color3.fromRGB(245, 247, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
}, header)

create("TextLabel", {
	Size = UDim2.new(1, -60, 0, 16),
	Position = UDim2.new(0, 14, 0, 27),
	BackgroundTransparency = 1,
	Text = "Gợi ý nước đi cờ vua",
	TextColor3 = Color3.fromRGB(145, 175, 240),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamSemibold,
	TextSize = 11,
}, header)

local closeBtn = create("TextButton", {
	Name = "NutDong",
	Size = UDim2.new(0, 30, 0, 30),
	Position = UDim2.new(1, -40, 0.5, -15),
	BackgroundColor3 = Color3.fromRGB(48, 53, 70),
	TextColor3 = Color3.fromRGB(235, 238, 246),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	Text = "X",
}, header)
create("UICorner", { CornerRadius = UDim.new(0, 7) }, closeBtn)

-- Nút bật / tắt gợi ý
local toggleHintBtn = create("TextButton", {
	Name = "NutBatTatGoiY",
	Size = UDim2.new(1, -28, 0, 36),
	Position = UDim2.new(0, 14, 0, 58),
	BackgroundColor3 = Color3.fromRGB(64, 69, 86),
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	Text = "Gợi ý nước đi: TẮT",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 8) }, toggleHintBtn)

-- Chọn mức độ phân tích (cân bằng tốc độ và độ mạnh, tránh giật lag)
create("TextLabel", {
	Size = UDim2.new(1, -28, 0, 18),
	Position = UDim2.new(0, 14, 0, 104),
	BackgroundTransparency = 1,
	Text = "Mức độ phân tích:",
	TextColor3 = Color3.fromRGB(188, 195, 215),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamSemibold,
	TextSize = 12,
}, panel)

local depthFrame = create("Frame", {
	Size = UDim2.new(1, -28, 0, 30),
	Position = UDim2.new(0, 14, 0, 124),
	BackgroundTransparency = 1,
}, panel)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
}, depthFrame)

local depthButtons = {}
local depthOptions = {
	{ depth = 2, label = "Nhanh (2)" },
	{ depth = 3, label = "Cân bằng (3)" },
	{ depth = 4, label = "Sâu (4)" },
}

local function refreshDepthButtons()
	for depth, btn in pairs(depthButtons) do
		if depth == selectedDepth then
			btn.BackgroundColor3 = Color3.fromRGB(62, 128, 224)
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		else
			btn.BackgroundColor3 = Color3.fromRGB(38, 42, 56)
			btn.TextColor3 = Color3.fromRGB(200, 206, 224)
		end
	end
end

-- Nhập mã FEN và nút khôi phục vị trí ban đầu
create("TextLabel", {
	Size = UDim2.new(1, -104, 0, 18),
	Position = UDim2.new(0, 14, 0, 164),
	BackgroundTransparency = 1,
	Text = "Thế cờ (mã FEN):",
	TextColor3 = Color3.fromRGB(188, 195, 215),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamSemibold,
	TextSize = 12,
}, panel)

local resetFenBtn = create("TextButton", {
	Name = "NutDatLaiFEN",
	Size = UDim2.new(0, 72, 0, 20),
	Position = UDim2.new(1, -86, 0, 162),
	BackgroundColor3 = Color3.fromRGB(40, 45, 60),
	TextColor3 = Color3.fromRGB(205, 214, 235),
	Font = Enum.Font.GothamSemibold,
	TextSize = 11,
	Text = "Mặc định",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 5) }, resetFenBtn)

local fenBox = create("TextBox", {
	Name = "ONhapFEN",
	Size = UDim2.new(1, -122, 0, 32),
	Position = UDim2.new(0, 14, 0, 186),
	BackgroundColor3 = Color3.fromRGB(13, 15, 21),
	TextColor3 = Color3.fromRGB(232, 236, 246),
	PlaceholderText = "Dán mã FEN thế cờ tại đây...",
	PlaceholderColor3 = Color3.fromRGB(122, 130, 150),
	Text = DEFAULT_FEN,
	ClearTextOnFocus = false,
	Font = Enum.Font.Code,
	TextSize = 11,
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextXAlignment = Enum.TextXAlignment.Left,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, fenBox)
create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, fenBox)
create("UIStroke", { Color = Color3.fromRGB(58, 65, 86), Thickness = 1 }, fenBox)

local analyzeBtn = create("TextButton", {
	Name = "NutPhanTich",
	Size = UDim2.new(0, 88, 0, 32),
	Position = UDim2.new(1, -102, 0, 186),
	BackgroundColor3 = Color3.fromRGB(44, 150, 98),
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	Text = "Phân tích",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, analyzeBtn)

-- Khung hiển thị kết quả gợi ý
local resultBox = create("Frame", {
	Name = "KhungKetQua",
	Size = UDim2.new(1, -28, 0, 80),
	Position = UDim2.new(0, 14, 0, 228),
	BackgroundColor3 = Color3.fromRGB(29, 33, 45),
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 8) }, resultBox)

local bestMoveLabel = create("TextLabel", {
	Size = UDim2.new(1, -16, 0, 28),
	Position = UDim2.new(0, 8, 0, 6),
	BackgroundTransparency = 1,
	Text = "Gợi ý: —",
	TextColor3 = Color3.fromRGB(140, 232, 178),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
}, resultBox)

local detailLabel = create("TextLabel", {
	Size = UDim2.new(1, -16, 0, 20),
	Position = UDim2.new(0, 8, 0, 34),
	BackgroundTransparency = 1,
	Text = "Bật gợi ý rồi bấm Phân tích.",
	TextColor3 = Color3.fromRGB(205, 212, 230),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.Gotham,
	TextSize = 12,
}, resultBox)

local statsLabel = create("TextLabel", {
	Size = UDim2.new(1, -16, 0, 18),
	Position = UDim2.new(0, 8, 0, 56),
	BackgroundTransparency = 1,
	Text = "Phím tắt: M để mở hoặc ẩn menu",
	TextColor3 = Color3.fromRGB(148, 158, 182),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.Gotham,
	TextSize = 11,
}, resultBox)

local function clearHintDisplay(msg)
	bestMoveLabel.Text = "Gợi ý: —"
	bestMoveLabel.TextColor3 = Color3.fromRGB(182, 190, 212)
	detailLabel.Text = msg or "Đã tắt gợi ý."
	statsLabel.Text = "Phím tắt: M để mở hoặc ẩn menu"
	if BoardAdapter and BoardAdapter.onClearHint then
		pcall(BoardAdapter.onClearHint)
	end
end

local function cancelSearch()
	searchToken = searchToken + 1
end

local function formatEval(res)
	if res.mateIn then
		if res.mateIn > 0 then
			return "Chiếu hết sau " .. tostring(res.mateIn) .. " nước"
		end
		return "Bị chiếu hết sau " .. tostring(-res.mateIn) .. " nước"
	end
	local cp = (res.score or 0) / 100
	if cp >= 0 then
		return string.format("Điểm đánh giá: +%.2f", cp)
	end
	return string.format("Điểm đánh giá: %.2f", cp)
end

local function formatTurn(turn)
	if turn == 1 then
		return "Lượt Trắng"
	elseif turn == -1 then
		return "Lượt Đen"
	end
	return ""
end

local function runAnalysis()
	if not hintEnabled then
		clearHintDisplay("Hãy bật gợi ý trước khi phân tích.")
		return
	end

	cancelSearch()
	local myToken = searchToken

	local fen = fenBox.Text
	if BoardAdapter and BoardAdapter.getFEN then
		local okAdapter, adapterFen = pcall(BoardAdapter.getFEN)
		if okAdapter and type(adapterFen) == "string" and adapterFen ~= "" then
			fen = adapterFen
			fenBox.Text = adapterFen
		end
	end

	local state, parseErr = ChessHintEngine.parseFEN(fen)
	if not state then
		bestMoveLabel.Text = "Lỗi mã FEN"
		bestMoveLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
		detailLabel.Text = tostring(parseErr)
		statsLabel.Text = "Hãy kiểm tra lại chuỗi FEN hoặc bấm Mặc định."
		return
	end

	bestMoveLabel.Text = "Đang tính toán..."
	bestMoveLabel.TextColor3 = Color3.fromRGB(255, 222, 130)
	detailLabel.Text = formatTurn(state.turn) .. " | Đang tìm nước đi tốt nhất"
	statsLabel.Text = "Độ sâu tối đa: " .. tostring(selectedDepth)

	task.spawn(function()
		local okSearch, res = pcall(function()
			return ChessHintEngine.findBestMove(state, {
				maxDepth = selectedDepth,
				timeBudget = (selectedDepth >= 4) and 0.9 or 0.45,
				yieldEvery = 1200,
				yieldFn = task.wait,
				clockFn = os.clock,
				isCancelled = function()
					return (not hintEnabled) or (myToken ~= searchToken)
				end,
			})
		end)

		if myToken ~= searchToken or not hintEnabled then
			return
		end

		if not okSearch or type(res) ~= "table" then
			bestMoveLabel.Text = "Lỗi tính toán"
			bestMoveLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
			detailLabel.Text = tostring(res)
			statsLabel.Text = "Vui lòng thử lại."
			return
		end

		if res.cancelled then
			return
		end

		if res.status == "checkmate" then
			bestMoveLabel.Text = "Chiếu hết!"
			bestMoveLabel.TextColor3 = Color3.fromRGB(255, 168, 102)
			detailLabel.Text = formatTurn(res.turn) .. " không còn nước đi hợp lệ."
			statsLabel.Text = "Ván đấu đã kết thúc."
			return
		elseif res.status == "stalemate" then
			bestMoveLabel.Text = "Hòa cờ (hết nước đi)"
			bestMoveLabel.TextColor3 = Color3.fromRGB(214, 218, 228)
			detailLabel.Text = formatTurn(res.turn) .. " không còn nước đi hợp lệ."
			statsLabel.Text = "Ván đấu hòa."
			return
		end

		local promoSuffix = ""
		if res.promotion then
			promoSuffix = " (phong " .. (PROMO_NAMES_VI[res.promotion] or string.upper(res.promotion)) .. ")"
		end

		bestMoveLabel.Text = string.format("Gợi ý: %s → %s%s", res.from, res.to, promoSuffix)
		bestMoveLabel.TextColor3 = Color3.fromRGB(130, 236, 174)
		detailLabel.Text = formatTurn(res.turn) .. " | " .. formatEval(res)
		statsLabel.Text = string.format(
			"Độ sâu %d | %d nút | %dms",
			res.depth or 0,
			res.nodes or 0,
			math.floor((res.elapsed or 0) * 1000)
		)

		if BoardAdapter and BoardAdapter.onBestMove then
			pcall(BoardAdapter.onBestMove, res.from, res.to, res)
		end
	end)
end

local function setHintEnabled(enabled)
	hintEnabled = enabled
	if hintEnabled then
		toggleHintBtn.Text = "Gợi ý nước đi: BẬT"
		toggleHintBtn.BackgroundColor3 = Color3.fromRGB(42, 152, 94)
		runAnalysis()
	else
		toggleHintBtn.Text = "Gợi ý nước đi: TẮT"
		toggleHintBtn.BackgroundColor3 = Color3.fromRGB(64, 69, 86)
		cancelSearch()
		clearHintDisplay("Đã tắt gợi ý.")
	end
end

local function setMenuOpen(open)
	menuOpen = open
	panel.Visible = menuOpen
	openBtn.Visible = not menuOpen
end

-- Khởi tạo các nút mức độ phân tích
for _, opt in ipairs(depthOptions) do
	local btn = create("TextButton", {
		Size = UDim2.new(1/3, -4, 1, 0),
		BackgroundColor3 = Color3.fromRGB(38, 42, 56),
		TextColor3 = Color3.fromRGB(200, 206, 224),
		Font = Enum.Font.GothamSemibold,
		TextSize = 11,
		Text = opt.label,
	}, depthFrame)
	create("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
	depthButtons[opt.depth] = btn
	btn.MouseButton1Click:Connect(function()
		selectedDepth = opt.depth
		refreshDepthButtons()
		if hintEnabled then
			runAnalysis()
		end
	end)
end
refreshDepthButtons()

-- Kết nối sự kiện nút bấm
openBtn.MouseButton1Click:Connect(function() setMenuOpen(true) end)
closeBtn.MouseButton1Click:Connect(function() setMenuOpen(false) end)
toggleHintBtn.MouseButton1Click:Connect(function() setHintEnabled(not hintEnabled) end)
resetFenBtn.MouseButton1Click:Connect(function()
	fenBox.Text = DEFAULT_FEN
	if hintEnabled then
		runAnalysis()
	end
end)
analyzeBtn.MouseButton1Click:Connect(function()
	if not hintEnabled then
		setHintEnabled(true)
	else
		runAnalysis()
	end
end)

-- Kéo thả khung menu bằng thanh tiêu đề (hỗ trợ chuột & cảm ứng)
local dragging = false
local dragStart = nil
local startPos = nil

local dragBeginConn = header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = panel.Position
	end
end)

local dragEndConn = UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

local dragMoveConn = UserInputService.InputChanged:Connect(function(input)
	if not dragging then return end
	if input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch then
		local delta = input.Position - dragStart
		panel.Position = UDim2.new(
			startPos.X.Scale,
			startPos.X.Offset + delta.X,
			startPos.Y.Scale,
			startPos.Y.Offset + delta.Y
		)
	end
end)

-- Phím tắt M để mở hoặc ẩn menu
local inputConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.M then
		setMenuOpen(not menuOpen)
	end
end)

-- Dọn toàn bộ kết nối khi giao diện bị xóa
screenGui.Destroying:Connect(function()
	cancelSearch()
	if inputConn then inputConn:Disconnect() end
	if dragBeginConn then dragBeginConn:Disconnect() end
	if dragEndConn then dragEndConn:Disconnect() end
	if dragMoveConn then dragMoveConn:Disconnect() end
end)
