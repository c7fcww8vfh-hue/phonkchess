-- ChessHintEngine.lua
-- Bộ máy gợi ý nước đi cờ vua độc lập (tương thích Luau Roblox Studio & Lua 5.1-5.4).
-- Chỉ dùng hàm chuẩn của Lua (math, table, string), không dùng API executor.
-- Dùng cho Roblox Studio (game cờ của riêng bạn hoặc luyện tập/phân tích qua mã FEN).

local ChessHintEngine = {}

local PIECE_P, PIECE_N, PIECE_B, PIECE_R, PIECE_Q, PIECE_K = 1, 2, 3, 4, 5, 6
local INF = 1000000
local MATE_SCORE = 900000

local FILES = { "a", "b", "c", "d", "e", "f", "g", "h" }
local PROMO_CHARS = { [PIECE_Q] = "q", [PIECE_R] = "r", [PIECE_B] = "b", [PIECE_N] = "n" }
local CHAR_TO_PIECE = {
	P = 1, N = 2, B = 3, R = 4, Q = 5, K = 6,
	p = -1, n = -2, b = -3, r = -4, q = -5, k = -6,
}

local MATERIAL = {
	[1] = 100,
	[2] = 320,
	[3] = 330,
	[4] = 500,
	[5] = 900,
	[6] = 20000,
}

-- Cờ quyền nhập thành (dùng số học thuần để tương thích Lua 5.1/5.4 và Luau)
local CASTLE_WK = 1
local CASTLE_WQ = 2
local CASTLE_BK = 4
local CASTLE_BQ = 8

-- Bảng điểm vị trí quân (PST) theo góc nhìn quân Trắng, từ hàng 8 xuống hàng 1
local PST = {
	[1] = {
		 0,  0,  0,  0,  0,  0,  0,  0,
		50, 50, 50, 50, 50, 50, 50, 50,
		10, 10, 20, 30, 30, 20, 10, 10,
		 5,  5, 10, 25, 25, 10,  5,  5,
		 0,  0,  0, 20, 20,  0,  0,  0,
		 5, -5,-10,  0,  0,-10, -5,  5,
		 5, 10, 10,-20,-20, 10, 10,  5,
		 0,  0,  0,  0,  0,  0,  0,  0,
	},
	[2] = {
		-50,-40,-30,-30,-30,-30,-40,-50,
		-40,-20,  0,  0,  0,  0,-20,-40,
		-30,  0, 10, 15, 15, 10,  0,-30,
		-30,  5, 15, 20, 20, 15,  5,-30,
		-30,  0, 15, 20, 20, 15,  0,-30,
		-30,  5, 10, 15, 15, 10,  5,-30,
		-40,-20,  0,  5,  5,  0,-20,-40,
		-50,-40,-30,-30,-30,-30,-40,-50,
	},
	[3] = {
		-20,-10,-10,-10,-10,-10,-10,-20,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-10,  0,  5, 10, 10,  5,  0,-10,
		-10,  5,  5, 10, 10,  5,  5,-10,
		-10,  0, 10, 10, 10, 10,  0,-10,
		-10, 10, 10, 10, 10, 10, 10,-10,
		-10,  5,  0,  0,  0,  0,  5,-10,
		-20,-10,-10,-10,-10,-10,-10,-20,
	},
	[4] = {
		 0,  0,  0,  0,  0,  0,  0,  0,
		 5, 10, 10, 10, 10, 10, 10,  5,
		-5,  0,  0,  0,  0,  0,  0, -5,
		-5,  0,  0,  0,  0,  0,  0, -5,
		-5,  0,  0,  0,  0,  0,  0, -5,
		-5,  0,  0,  0,  0,  0,  0, -5,
		-5,  0,  0,  0,  0,  0,  0, -5,
		 0,  0,  0,  5,  5,  0,  0,  0,
	},
	[5] = {
		-20,-10,-10, -5, -5,-10,-10,-20,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-10,  0,  5,  5,  5,  5,  0,-10,
		 -5,  0,  5,  5,  5,  5,  0, -5,
		  0,  0,  5,  5,  5,  5,  0, -5,
		-10,  5,  5,  5,  5,  5,  0,-10,
		-10,  0,  5,  0,  0,  0,  0,-10,
		-20,-10,-10, -5, -5,-10,-10,-20,
	},
	[6] = {
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-20,-30,-30,-40,-40,-30,-30,-20,
		-10,-20,-20,-20,-20,-20,-20,-10,
		 20, 20,  0,  0,  0,  0, 20, 20,
		 20, 30, 10,  0,  0, 10, 30, 20,
	},
}

local KNIGHT_OFFSETS = {
	{ 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 },
	{ -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 },
}
local KING_OFFSETS = {
	{ -1, -1 }, { 0, -1 }, { 1, -1 },
	{ -1,  0 },            { 1,  0 },
	{ -1,  1 }, { 0,  1 }, { 1,  1 },
}
local BISHOP_DIRS = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local ROOK_DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function hasFlag(mask, flag)
	return (math.floor(mask / flag) % 2) == 1
end

local function clearFlag(mask, flag)
	if hasFlag(mask, flag) then
		return mask - flag
	end
	return mask
end

local function toSq(file, rank)
	return (rank - 1) * 8 + file
end

local function sqFile(sq)
	return ((sq - 1) % 8) + 1
end

local function sqRank(sq)
	return math.floor((sq - 1) / 8) + 1
end

local function sqName(sq)
	return FILES[sqFile(sq)] .. tostring(sqRank(sq))
end

local function parseSqName(str)
	if type(str) ~= "string" or #str ~= 2 then
		return nil
	end
	local f = string.byte(str, 1) - string.byte("a") + 1
	local r = tonumber(string.sub(str, 2, 2))
	if f < 1 or f > 8 or not r or r < 1 or r > 8 or math.floor(r) ~= r then
		return nil
	end
	return toSq(f, r)
end

local function pieceColor(p)
	if p > 0 then return 1 elseif p < 0 then return -1 end
	return 0
end

local function absPiece(p)
	if p < 0 then return -p end
	return p
end

local function pstBonus(ap, sq, color)
	local f = sqFile(sq)
	local r = sqRank(sq)
	local row = (color == 1) and (9 - r) or r
	return PST[ap][(row - 1) * 8 + f]
end

-- Phân tích chuỗi FEN an toàn. Trả về (state, nil) hoặc (nil, thôngBáoLỗi).
function ChessHintEngine.parseFEN(fen)
	if type(fen) ~= "string" then
		return nil, "Mã FEN không hợp lệ (phải là chuỗi ký tự)."
	end
	local trimmed = fen:match("^%s*(.-)%s*$")
	if trimmed == "" then
		trimmed = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
	end

	local parts = {}
	for token in trimmed:gmatch("%S+") do
		parts[#parts + 1] = token
	end
	if #parts < 2 then
		return nil, "Mã FEN thiếu phần vị trí quân hoặc lượt đi."
	end

	local board = {}
	for i = 1, 64 do board[i] = 0 end

	local ranks = {}
	for r in (parts[1] .. "/"):gmatch("([^/]*)/") do
		ranks[#ranks + 1] = r
	end
	if #ranks ~= 8 then
		return nil, "Mã FEN phải có đủ 8 hàng."
	end

	local whiteKing, blackKing = 0, 0
	for i = 1, 8 do
		local rankStr = ranks[i]
		local rank = 9 - i
		local file = 1
		for j = 1, #rankStr do
			local ch = rankStr:sub(j, j)
			local digit = tonumber(ch)
			if digit then
				if digit < 1 or digit > 8 then
					return nil, "Số ô trống trong mã FEN không hợp lệ."
				end
				file = file + digit
			else
				local p = CHAR_TO_PIECE[ch]
				if not p then
					return nil, "Ký tự quân cờ không hợp lệ: " .. ch
				end
				if file > 8 then
					return nil, "Hàng " .. tostring(rank) .. " vượt quá 8 cột."
				end
				local sq = toSq(file, rank)
				board[sq] = p
				if p == PIECE_K then
					if whiteKing ~= 0 then return nil, "Bàn cờ có nhiều hơn 1 vua Trắng." end
					whiteKing = sq
				elseif p == -PIECE_K then
					if blackKing ~= 0 then return nil, "Bàn cờ có nhiều hơn 1 vua Đen." end
					blackKing = sq
				end
				file = file + 1
			end
		end
		if file ~= 9 then
			return nil, "Hàng " .. tostring(rank) .. " không đủ 8 cột."
		end
	end

	if whiteKing == 0 or blackKing == 0 then
		return nil, "Bàn cờ phải có đủ vua Trắng và vua Đen."
	end

	local turnStr = parts[2]
	local turn
	if turnStr == "w" then
		turn = 1
	elseif turnStr == "b" then
		turn = -1
	else
		return nil, "Lượt đi trong mã FEN phải là 'w' (Trắng) hoặc 'b' (Đen)."
	end

	local castling = 0
	local cStr = parts[3] or "-"
	if cStr ~= "-" then
		for j = 1, #cStr do
			local ch = cStr:sub(j, j)
			if ch == "K" then castling = hasFlag(castling, CASTLE_WK) and castling or (castling + CASTLE_WK)
			elseif ch == "Q" then castling = hasFlag(castling, CASTLE_WQ) and castling or (castling + CASTLE_WQ)
			elseif ch == "k" then castling = hasFlag(castling, CASTLE_BK) and castling or (castling + CASTLE_BK)
			elseif ch == "q" then castling = hasFlag(castling, CASTLE_BQ) and castling or (castling + CASTLE_BQ)
			else return nil, "Quyền nhập thành không hợp lệ: " .. ch end
		end
	end

	local ep = 0
	local epStr = parts[4] or "-"
	if epStr ~= "-" then
		local parsed = parseSqName(epStr)
		if not parsed then
			return nil, "Ô bắt tốt qua đường (en passant) không hợp lệ: " .. epStr
		end
		ep = parsed
	end

	return {
		board = board,
		turn = turn,
		castling = castling,
		ep = ep,
		halfmove = tonumber(parts[5]) or 0,
		fullmove = tonumber(parts[6]) or 1,
		kingSq = { [1] = whiteKing, [-1] = blackKing },
	}, nil
end

local function isSquareAttacked(state, sq, byColor)
	local board = state.board
	local f = sqFile(sq)
	local r = sqRank(sq)

	-- Kiểm tra quân tốt tấn công
	local pawnRank = r - byColor
	if pawnRank >= 1 and pawnRank <= 8 then
		local pawnPiece = byColor * PIECE_P
		if f > 1 and board[toSq(f - 1, pawnRank)] == pawnPiece then return true end
		if f < 8 and board[toSq(f + 1, pawnRank)] == pawnPiece then return true end
	end

	-- Kiểm tra quân mã tấn công
	local knightPiece = byColor * PIECE_N
	for i = 1, 8 do
		local off = KNIGHT_OFFSETS[i]
		local nf, nr = f + off[1], r + off[2]
		if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
			if board[toSq(nf, nr)] == knightPiece then return true end
		end
	end

	-- Kiểm tra quân vua tấn công
	local kingPiece = byColor * PIECE_K
	for i = 1, 8 do
		local off = KING_OFFSETS[i]
		local nf, nr = f + off[1], r + off[2]
		if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
			if board[toSq(nf, nr)] == kingPiece then return true end
		end
	end

	-- Kiểm tra tượng / hậu theo đường chéo
	local bishopPiece = byColor * PIECE_B
	local queenPiece = byColor * PIECE_Q
	for i = 1, 4 do
		local d = BISHOP_DIRS[i]
		local nf, nr = f + d[1], r + d[2]
		while nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 do
			local p = board[toSq(nf, nr)]
			if p ~= 0 then
				if p == bishopPiece or p == queenPiece then return true end
				break
			end
			nf = nf + d[1]
			nr = nr + d[2]
		end
	end

	-- Kiểm tra xe / hậu theo hàng ngang, cột dọc
	local rookPiece = byColor * PIECE_R
	for i = 1, 4 do
		local d = ROOK_DIRS[i]
		local nf, nr = f + d[1], r + d[2]
		while nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 do
			local p = board[toSq(nf, nr)]
			if p ~= 0 then
				if p == rookPiece or p == queenPiece then return true end
				break
			end
			nf = nf + d[1]
			nr = nr + d[2]
		end
	end

	return false
end

local function makeMove(state, mv)
	local board = state.board
	local from, to = mv.from, mv.to
	local piece = board[from]
	local captured = board[to]
	local color = state.turn

	local undo = {
		captured = captured,
		castling = state.castling,
		ep = state.ep,
		halfmove = state.halfmove,
		fullmove = state.fullmove,
		epCapturedSq = 0,
		epCapturedPiece = 0,
		castleRookFrom = 0,
		castleRookTo = 0,
		movedPiece = piece,
	}

	state.ep = 0
	if absPiece(piece) == PIECE_P or captured ~= 0 then
		state.halfmove = 0
	else
		state.halfmove = state.halfmove + 1
	end

	board[from] = 0
	board[to] = mv.promo and (color * mv.promo) or piece

	-- Bắt tốt qua đường (en passant)
	if mv.isEP then
		local capSq = to - color * 8
		undo.epCapturedSq = capSq
		undo.epCapturedPiece = board[capSq]
		board[capSq] = 0
	end

	-- Tốt tiến 2 ô thiết lập ô en passant
	if mv.isDoublePush then
		state.ep = from + color * 8
	end

	-- Di chuyển xe khi nhập thành
	if mv.isCastle then
		local rFrom, rTo
		if to == 7 then rFrom, rTo = 8, 6
		elseif to == 3 then rFrom, rTo = 1, 4
		elseif to == 63 then rFrom, rTo = 64, 62
		elseif to == 59 then rFrom, rTo = 57, 60 end
		board[rTo] = board[rFrom]
		board[rFrom] = 0
		undo.castleRookFrom = rFrom
		undo.castleRookTo = rTo
	end

	-- Cập nhật vị trí vua và quyền nhập thành
	if absPiece(piece) == PIECE_K then
		state.kingSq[color] = to
		if color == 1 then
			state.castling = clearFlag(clearFlag(state.castling, CASTLE_WK), CASTLE_WQ)
		else
			state.castling = clearFlag(clearFlag(state.castling, CASTLE_BK), CASTLE_BQ)
		end
	end

	if from == 1 or to == 1 then state.castling = clearFlag(state.castling, CASTLE_WQ) end
	if from == 8 or to == 8 then state.castling = clearFlag(state.castling, CASTLE_WK) end
	if from == 57 or to == 57 then state.castling = clearFlag(state.castling, CASTLE_BQ) end
	if from == 64 or to == 64 then state.castling = clearFlag(state.castling, CASTLE_BK) end

	if color == -1 then
		state.fullmove = state.fullmove + 1
	end
	state.turn = -color
	return undo
end

local function unmakeMove(state, mv, undo)
	local board = state.board
	local color = -state.turn
	state.turn = color
	state.castling = undo.castling
	state.ep = undo.ep
	state.halfmove = undo.halfmove
	state.fullmove = undo.fullmove

	board[mv.from] = undo.movedPiece
	board[mv.to] = undo.captured

	if undo.epCapturedSq ~= 0 then
		board[undo.epCapturedSq] = undo.epCapturedPiece
	end
	if undo.castleRookFrom ~= 0 then
		board[undo.castleRookFrom] = board[undo.castleRookTo]
		board[undo.castleRookTo] = 0
	end
	if absPiece(undo.movedPiece) == PIECE_K then
		state.kingSq[color] = mv.from
	end
end

local function addMoveIfLegal(state, list, mv)
	local us = state.turn
	local undo = makeMove(state, mv)
	if not isSquareAttacked(state, state.kingSq[us], -us) then
		list[#list + 1] = mv
	end
	unmakeMove(state, mv, undo)
end

local function generateLegalMoves(state, capturesOnly)
	local board = state.board
	local us = state.turn
	local moves = {}
	local promoSet = capturesOnly and { PIECE_Q } or { PIECE_Q, PIECE_R, PIECE_B, PIECE_N }

	for sq = 1, 64 do
		local p = board[sq]
		if pieceColor(p) == us then
			local ap = absPiece(p)
			local f, r = sqFile(sq), sqRank(sq)

			if ap == PIECE_P then
				local nr = r + us
				local promoRank = (us == 1) and 8 or 1
				local startRank = (us == 1) and 2 or 7

				if nr >= 1 and nr <= 8 then
					local fwd = toSq(f, nr)
					if board[fwd] == 0 then
						if nr == promoRank then
							for i = 1, #promoSet do
								addMoveIfLegal(state, moves, { from = sq, to = fwd, promo = promoSet[i], cap = 0 })
							end
						elseif not capturesOnly then
							addMoveIfLegal(state, moves, { from = sq, to = fwd, cap = 0 })
							if r == startRank then
								local fwd2 = toSq(f, r + us * 2)
								if board[fwd2] == 0 then
									addMoveIfLegal(state, moves, { from = sq, to = fwd2, isDoublePush = true, cap = 0 })
								end
							end
						end
					end

					for df = -1, 1, 2 do
						local nf = f + df
						if nf >= 1 and nf <= 8 then
							local capSq = toSq(nf, nr)
							local target = board[capSq]
							if pieceColor(target) == -us then
								local capVal = absPiece(target)
								if nr == promoRank then
									for i = 1, #promoSet do
										addMoveIfLegal(state, moves, { from = sq, to = capSq, promo = promoSet[i], cap = capVal })
									end
								else
									addMoveIfLegal(state, moves, { from = sq, to = capSq, cap = capVal })
								end
							elseif state.ep ~= 0 and capSq == state.ep then
								addMoveIfLegal(state, moves, { from = sq, to = capSq, isEP = true, cap = PIECE_P })
							end
						end
					end
				end

			elseif ap == PIECE_N then
				for i = 1, 8 do
					local off = KNIGHT_OFFSETS[i]
					local nf, nr = f + off[1], r + off[2]
					if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
						local to = toSq(nf, nr)
						local target = board[to]
						local tc = pieceColor(target)
						if tc ~= us and (tc == -us or not capturesOnly) then
							addMoveIfLegal(state, moves, { from = sq, to = to, cap = absPiece(target) })
						end
					end
				end

			elseif ap == PIECE_B or ap == PIECE_R or ap == PIECE_Q then
				local dirs = (ap == PIECE_B) and BISHOP_DIRS or ((ap == PIECE_R) and ROOK_DIRS or KING_OFFSETS)
				for i = 1, #dirs do
					local d = dirs[i]
					local nf, nr = f + d[1], r + d[2]
					while nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 do
						local to = toSq(nf, nr)
						local target = board[to]
						if target == 0 then
							if not capturesOnly then
								addMoveIfLegal(state, moves, { from = sq, to = to, cap = 0 })
							end
						else
							if pieceColor(target) == -us then
								addMoveIfLegal(state, moves, { from = sq, to = to, cap = absPiece(target) })
							end
							break
						end
						nf = nf + d[1]
						nr = nr + d[2]
					end
				end

			elseif ap == PIECE_K then
				for i = 1, 8 do
					local off = KING_OFFSETS[i]
					local nf, nr = f + off[1], r + off[2]
					if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
						local to = toSq(nf, nr)
						local target = board[to]
						local tc = pieceColor(target)
						if tc ~= us and (tc == -us or not capturesOnly) then
							addMoveIfLegal(state, moves, { from = sq, to = to, cap = absPiece(target) })
						end
					end
				end

				-- Nhập thành
				if not capturesOnly and not isSquareAttacked(state, sq, -us) then
					if us == 1 and sq == 5 then
						if hasFlag(state.castling, CASTLE_WK) and board[6] == 0 and board[7] == 0
							and not isSquareAttacked(state, 6, -1) and not isSquareAttacked(state, 7, -1) then
							moves[#moves + 1] = { from = 5, to = 7, isCastle = true, cap = 0 }
						end
						if hasFlag(state.castling, CASTLE_WQ) and board[4] == 0 and board[3] == 0 and board[2] == 0
							and not isSquareAttacked(state, 4, -1) and not isSquareAttacked(state, 3, -1) then
							moves[#moves + 1] = { from = 5, to = 3, isCastle = true, cap = 0 }
						end
					elseif us == -1 and sq == 61 then
						if hasFlag(state.castling, CASTLE_BK) and board[62] == 0 and board[63] == 0
							and not isSquareAttacked(state, 62, 1) and not isSquareAttacked(state, 63, 1) then
							moves[#moves + 1] = { from = 61, to = 63, isCastle = true, cap = 0 }
						end
						if hasFlag(state.castling, CASTLE_BQ) and board[60] == 0 and board[59] == 0 and board[58] == 0
							and not isSquareAttacked(state, 60, 1) and not isSquareAttacked(state, 59, 1) then
							moves[#moves + 1] = { from = 61, to = 59, isCastle = true, cap = 0 }
						end
					end
				end
			end
		end
	end

	return moves
end

local function evaluate(state)
	local board = state.board
	local score = 0
	for sq = 1, 64 do
		local p = board[sq]
		if p ~= 0 then
			local color = pieceColor(p)
			local ap = absPiece(p)
			score = score + color * (MATERIAL[ap] + pstBonus(ap, sq, color))
		end
	end
	return score * state.turn
end

local function moveKey(mv)
	return mv.from * 1000 + mv.to * 10 + (mv.promo or 0)
end

local function sortMoves(state, moves, pvKey)
	for i = 1, #moves do
		local mv = moves[i]
		if pvKey and moveKey(mv) == pvKey then
			mv._ord = 1000000
		else
			local s = 0
			if mv.cap and mv.cap > 0 then
				s = s + 10000 + MATERIAL[mv.cap] * 10 - MATERIAL[absPiece(state.board[mv.from])]
			end
			if mv.promo then s = s + 9000 + MATERIAL[mv.promo] end
			if mv.isCastle then s = s + 60 end
			mv._ord = s
		end
	end
	table.sort(moves, function(a, b) return a._ord > b._ord end)
end

-- Hàm đếm nước đi hợp lệ (dùng để kiểm thử độ chính xác luật cờ)
function ChessHintEngine.perft(state, depth)
	if depth == 0 then return 1 end
	local moves = generateLegalMoves(state, false)
	if depth == 1 then return #moves end
	local total = 0
	for i = 1, #moves do
		local mv = moves[i]
		local undo = makeMove(state, mv)
		total = total + ChessHintEngine.perft(state, depth - 1)
		unmakeMove(state, mv, undo)
	end
	return total
end

-- Tìm nước đi tốt nhất bằng Iterative Deepening + Alpha-Beta + Quiescence
function ChessHintEngine.findBestMove(state, opts)
	opts = opts or {}
	local maxDepth = math.max(1, math.min(4, opts.maxDepth or 3))
	local timeBudget = opts.timeBudget or 0.45
	local yieldFn = opts.yieldFn
	local yieldEvery = opts.yieldEvery or 1200
	local isCancelled = opts.isCancelled
	local clockFn = opts.clockFn or os.clock

	local startTime = clockFn()
	local nodes, stopped, cancelled = 0, false, false
	local turnAtRoot = state.turn

	local function checkStop()
		nodes = nodes + 1
		if nodes % 256 == 0 then
			if isCancelled and isCancelled() then
				stopped, cancelled = true, true
				return true
			end
			if (clockFn() - startTime) >= timeBudget then
				stopped = true
				return true
			end
		end
		if yieldFn and (nodes % yieldEvery == 0) then
			yieldFn()
			if isCancelled and isCancelled() then
				stopped, cancelled = true, true
				return true
			end
		end
		return stopped
	end

	local function quiescence(alpha, beta, qDepth)
		if checkStop() then return 0 end
		local standPat = evaluate(state)
		if standPat >= beta then return beta end
		if standPat > alpha then alpha = standPat end
		if qDepth <= 0 then return alpha end

		local captures = generateLegalMoves(state, true)
		sortMoves(state, captures, nil)
		for i = 1, #captures do
			local mv = captures[i]
			local gain = (mv.cap and MATERIAL[mv.cap] or 0) + (mv.promo and MATERIAL[mv.promo] or 0) + 180
			if standPat + gain >= alpha then
				local undo = makeMove(state, mv)
				local score = -quiescence(-beta, -alpha, qDepth - 1)
				unmakeMove(state, mv, undo)
				if stopped then return 0 end
				if score >= beta then return beta end
				if score > alpha then alpha = score end
			end
		end
		return alpha
	end

	local function negamax(depth, alpha, beta, ply)
		if checkStop() then return 0 end
		if depth == 0 then return quiescence(alpha, beta, 3) end

		local moves = generateLegalMoves(state, false)
		if #moves == 0 then
			if isSquareAttacked(state, state.kingSq[state.turn], -state.turn) then
				return -MATE_SCORE + ply
			end
			return 0
		end

		sortMoves(state, moves, nil)
		local best = -INF
		for i = 1, #moves do
			local mv = moves[i]
			local undo = makeMove(state, mv)
			local score = -negamax(depth - 1, -beta, -alpha, ply + 1)
			unmakeMove(state, mv, undo)
			if stopped then return 0 end
			if score > best then best = score end
			if score > alpha then alpha = score end
			if alpha >= beta then break end
		end
		return best
	end

	local rootMoves = generateLegalMoves(state, false)
	if #rootMoves == 0 then
		local inCheck = isSquareAttacked(state, state.kingSq[state.turn], -state.turn)
		return {
			status = inCheck and "checkmate" or "stalemate",
			turn = turnAtRoot,
			nodes = nodes,
			depth = 0,
			cancelled = false,
		}
	end

	local bestMove, bestScore, completedDepth, pvKey = rootMoves[1], 0, 0, nil
	for d = 1, maxDepth do
		sortMoves(state, rootMoves, pvKey)
		local iterBestMove, iterBestScore = nil, -INF
		local alpha, beta = -INF, INF

		for i = 1, #rootMoves do
			local mv = rootMoves[i]
			local undo = makeMove(state, mv)
			local score = -negamax(d - 1, -beta, -alpha, 1)
			unmakeMove(state, mv, undo)
			if stopped then break end
			if score > iterBestScore then
				iterBestScore = score
				iterBestMove = mv
			end
			if score > alpha then alpha = score end
		end

		if not stopped and iterBestMove then
			bestMove, bestScore, completedDepth = iterBestMove, iterBestScore, d
			pvKey = moveKey(bestMove)
			if math.abs(bestScore) > MATE_SCORE - 100 then break end
		else
			break
		end
	end

	local mateIn = nil
	if bestScore > MATE_SCORE - 100 then
		mateIn = math.ceil((MATE_SCORE - bestScore) / 2)
	elseif bestScore < -MATE_SCORE + 100 then
		mateIn = -math.ceil((MATE_SCORE + bestScore) / 2)
	end

	local promoChar = bestMove.promo and PROMO_CHARS[bestMove.promo] or ""
	local fromStr, toStr = sqName(bestMove.from), sqName(bestMove.to)
	return {
		status = cancelled and "cancelled" or "ok",
		cancelled = cancelled,
		turn = turnAtRoot,
		from = fromStr,
		to = toStr,
		promotion = promoChar ~= "" and promoChar or nil,
		uci = fromStr .. toStr .. promoChar,
		score = bestScore,
		mateIn = mateIn,
		depth = completedDepth,
		nodes = nodes,
		elapsed = clockFn() - startTime,
	}
end

return ChessHintEngine
