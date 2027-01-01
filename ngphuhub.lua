--[[
    ngphu hub - Chess Hint (bản gộp cho Delta Executor)
    - Gộp ChessHintEngine + HintMenuClient thành 1 script
    - Không cần ReplicatedStorage, không cần Roblox Studio
    - Chạy trực tiếp trong executor: loadstring(game:HttpGet("..."))()
    - Hoặc dán trực tiếp vào tab script của Delta rồi Execute
]]

-- ============================================================
-- PHẦN 1: CHESS HINT ENGINE (nhúng thẳng, không cần require)
-- ============================================================
local ChessHintEngine = (function()
    local E = {}
    local PIECE_P, PIECE_N, PIECE_B, PIECE_R, PIECE_Q, PIECE_K = 1, 2, 3, 4, 5, 6
    local INF = 1000000
    local MATE_SCORE = 900000

    local FILES = { "a", "b", "c", "d", "e", "f", "g", "h" }
    local PROMO_CHARS = { [PIECE_Q] = "q", [PIECE_R] = "r", [PIECE_B] = "b", [PIECE_N] = "n" }
    local CHAR_TO_PIECE = {
        P = 1, N = 2, B = 3, R = 4, Q = 5, K = 6,
        p = -1, n = -2, b = -3, r = -4, q = -5, k = -6,
    }

    local MATERIAL = { [1]=100, [2]=320, [3]=330, [4]=500, [5]=900, [6]=20000 }
    local CASTLE_WK, CASTLE_WQ, CASTLE_BK, CASTLE_BQ = 1, 2, 4, 8

    local PST = {
        [1] = {0,0,0,0,0,0,0,0, 50,50,50,50,50,50,50,50, 10,10,20,30,30,20,10,10,
               5,5,10,25,25,10,5,5, 0,0,0,20,20,0,0,0, 5,-5,-10,0,0,-10,-5,5,
               5,10,10,-20,-20,10,10,5, 0,0,0,0,0,0,0,0},
        [2] = {-50,-40,-30,-30,-30,-30,-40,-50, -40,-20,0,0,0,0,-20,-40,
               -30,0,10,15,15,10,0,-30, -30,5,15,20,20,15,5,-30,
               -30,0,15,20,20,15,0,-30, -30,5,10,15,15,10,5,-30,
               -40,-20,0,5,5,0,-20,-40, -50,-40,-30,-30,-30,-30,-40,-50},
        [3] = {-20,-10,-10,-10,-10,-10,-10,-20, -10,0,0,0,0,0,0,-10,
               -10,0,5,10,10,5,0,-10, -10,5,5,10,10,5,5,-10,
               -10,0,10,10,10,10,0,-10, -10,10,10,10,10,10,10,-10,
               -10,5,0,0,0,0,5,-10, -20,-10,-10,-10,-10,-10,-10,-20},
        [4] = {0,0,0,0,0,0,0,0, 5,10,10,10,10,10,10,5,
               -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5,
               -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5,
               -5,0,0,0,0,0,0,-5, 0,0,0,5,5,0,0,0},
        [5] = {-20,-10,-10,-5,-5,-10,-10,-20, -10,0,0,0,0,0,0,-10,
               -10,0,5,5,5,5,0,-10, -5,0,5,5,5,5,0,-5,
               0,0,5,5,5,5,0,-5, -10,5,5,5,5,5,0,-10,
               -10,0,5,0,0,0,0,-10, -20,-10,-10,-5,-5,-10,-10,-20},
        [6] = {-30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30,
               -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30,
               -20,-30,-30,-40,-40,-30,-30,-20, -10,-20,-20,-20,-20,-20,-20,-10,
               20,20,0,0,0,0,20,20, 20,30,10,0,0,10,30,20},
    }

    local KNIGHT_OFFSETS = {{1,2},{2,1},{2,-1},{1,-2},{-1,-2},{-2,-1},{-2,1},{-1,2}}
    local KING_OFFSETS = {{-1,-1},{0,-1},{1,-1},{-1,0},{1,0},{-1,1},{0,1},{1,1}}
    local BISHOP_DIRS = {{1,1},{1,-1},{-1,1},{-1,-1}}
    local ROOK_DIRS = {{1,0},{-1,0},{0,1},{0,-1}}

    local function hasFlag(m, f) return (math.floor(m / f) % 2) == 1 end
    local function clearFlag(m, f) if hasFlag(m, f) then return m - f end return m end
    local function toSq(f, r) return (r - 1) * 8 + f end
    local function sqFile(s) return ((s - 1) % 8) + 1 end
    local function sqRank(s) return math.floor((s - 1) / 8) + 1 end
    local function sqName(s) return FILES[sqFile(s)] .. tostring(sqRank(s)) end
    local function parseSqName(str)
        if type(str) ~= "string" or #str ~= 2 then return nil end
        local f = string.byte(str, 1) - string.byte("a") + 1
        local r = tonumber(string.sub(str, 2, 2))
        if f < 1 or f > 8 or not r or r < 1 or r > 8 or math.floor(r) ~= r then return nil end
        return toSq(f, r)
    end
    local function pieceColor(p) if p > 0 then return 1 elseif p < 0 then return -1 end return 0 end
    local function absPiece(p) if p < 0 then return -p end return p end
    local function pstBonus(ap, sq, color)
        local f, r = sqFile(sq), sqRank(sq)
        local row = (color == 1) and (9 - r) or r
        return PST[ap][(row - 1) * 8 + f]
    end

    function E.parseFEN(fen)
        if type(fen) ~= "string" then return nil, "Mã FEN không hợp lệ." end
        local trimmed = fen:match("^%s*(.-)%s*$")
        if trimmed == "" then
            trimmed = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
        end
        local parts = {}
        for tok in trimmed:gmatch("%S+") do parts[#parts + 1] = tok end
        if #parts < 2 then return nil, "Mã FEN thiếu phần vị trí quân hoặc lượt đi." end
        local board = {}
        for i = 1, 64 do board[i] = 0 end
        local ranks = {}
        for r in (parts[1] .. "/"):gmatch("([^/]*)/") do ranks[#ranks + 1] = r end
        if #ranks ~= 8 then return nil, "Mã FEN phải có đủ 8 hàng." end

        local whiteKing, blackKing = 0, 0
        for i = 1, 8 do
            local rankStr = ranks[i]
            local rank = 9 - i
            local file = 1
            for j = 1, #rankStr do
                local ch = rankStr:sub(j, j)
                local digit = tonumber(ch)
                if digit then
                    if digit < 1 or digit > 8 then return nil, "Số ô trống không hợp lệ." end
                    file = file + digit
                else
                    local p = CHAR_TO_PIECE[ch]
                    if not p then return nil, "Ký tự quân cờ không hợp lệ: " .. ch end
                    if file > 8 then return nil, "Hàng " .. rank .. " vượt quá 8 cột." end
                    local sq = toSq(file, rank)
                    board[sq] = p
                    if p == PIECE_K then
                        if whiteKing ~= 0 then return nil, "Nhiều hơn 1 vua Trắng." end
                        whiteKing = sq
                    elseif p == -PIECE_K then
                        if blackKing ~= 0 then return nil, "Nhiều hơn 1 vua Đen." end
                        blackKing = sq
                    end
                    file = file + 1
                end
            end
            if file ~= 9 then return nil, "Hàng " .. rank .. " không đủ 8 cột." end
        end
        if whiteKing == 0 or blackKing == 0 then return nil, "Phải có đủ vua Trắng và Đen." end

        local turnStr = parts[2]
        local turn
        if turnStr == "w" then turn = 1
        elseif turnStr == "b" then turn = -1
        else return nil, "Lượt đi phải là 'w' hoặc 'b'." end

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
            if not parsed then return nil, "Ô en passant không hợp lệ: " .. epStr end
            ep = parsed
        end

        return {
            board = board, turn = turn, castling = castling, ep = ep,
            halfmove = tonumber(parts[5]) or 0,
            fullmove = tonumber(parts[6]) or 1,
            kingSq = { [1] = whiteKing, [-1] = blackKing },
        }, nil
    end

    local function isSquareAttacked(state, sq, byColor)
        local board = state.board
        local f, r = sqFile(sq), sqRank(sq)
        local pawnRank = r - byColor
        if pawnRank >= 1 and pawnRank <= 8 then
            local pp = byColor * PIECE_P
            if f > 1 and board[toSq(f - 1, pawnRank)] == pp then return true end
            if f < 8 and board[toSq(f + 1, pawnRank)] == pp then return true end
        end
        local kp = byColor * PIECE_N
        for i = 1, 8 do
            local o = KNIGHT_OFFSETS[i]
            local nf, nr = f + o[1], r + o[2]
            if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
                if board[toSq(nf, nr)] == kp then return true end
            end
        end
        local kg = byColor * PIECE_K
        for i = 1, 8 do
            local o = KING_OFFSETS[i]
            local nf, nr = f + o[1], r + o[2]
            if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
                if board[toSq(nf, nr)] == kg then return true end
            end
        end
        local bp = byColor * PIECE_B
        local qp = byColor * PIECE_Q
        for i = 1, 4 do
            local d = BISHOP_DIRS[i]
            local nf, nr = f + d[1], r + d[2]
            while nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 do
                local p = board[toSq(nf, nr)]
                if p ~= 0 then
                    if p == bp or p == qp then return true end
                    break
                end
                nf, nr = nf + d[1], nr + d[2]
            end
        end
        local rp = byColor * PIECE_R
        for i = 1, 4 do
            local d = ROOK_DIRS[i]
            local nf, nr = f + d[1], r + d[2]
            while nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 do
                local p = board[toSq(nf, nr)]
                if p ~= 0 then
                    if p == rp or p == qp then return true end
                    break
                end
                nf, nr = nf + d[1], nr + d[2]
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
            captured = captured, castling = state.castling, ep = state.ep,
            halfmove = state.halfmove, fullmove = state.fullmove,
            epCapturedSq = 0, epCapturedPiece = 0,
            castleRookFrom = 0, castleRookTo = 0, movedPiece = piece,
        }
        state.ep = 0
        if absPiece(piece) == PIECE_P or captured ~= 0 then state.halfmove = 0
        else state.halfmove = state.halfmove + 1 end
        board[from] = 0
        board[to] = mv.promo and (color * mv.promo) or piece
        if mv.isEP then
            local capSq = to - color * 8
            undo.epCapturedSq = capSq
            undo.epCapturedPiece = board[capSq]
            board[capSq] = 0
        end
        if mv.isDoublePush then state.ep = from + color * 8 end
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
        if color == -1 then state.fullmove = state.fullmove + 1 end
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
        if undo.epCapturedSq ~= 0 then board[undo.epCapturedSq] = undo.epCapturedPiece end
        if undo.castleRookFrom ~= 0 then
            board[undo.castleRookFrom] = board[undo.castleRookTo]
            board[undo.castleRookTo] = 0
        end
        if absPiece(undo.movedPiece) == PIECE_K then state.kingSq[color] = mv.from end
    end

    local function addMoveIfLegal(state, list, mv)
        local us = state.turn
        local undo = makeMove(state, mv)
        if not isSquareAttacked(state, state.kingSq[us], -us) then list[#list + 1] = mv end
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
                                    addMoveIfLegal(state, moves, { from=sq, to=fwd, promo=promoSet[i], cap=0 })
                                end
                            elseif not capturesOnly then
                                addMoveIfLegal(state, moves, { from=sq, to=fwd, cap=0 })
                                if r == startRank then
                                    local fwd2 = toSq(f, r + us * 2)
                                    if board[fwd2] == 0 then
                                        addMoveIfLegal(state, moves, { from=sq, to=fwd2, isDoublePush=true, cap=0 })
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
                                            addMoveIfLegal(state, moves, { from=sq, to=capSq, promo=promoSet[i], cap=capVal })
                                        end
                                    else
                                        addMoveIfLegal(state, moves, { from=sq, to=capSq, cap=capVal })
                                    end
                                elseif state.ep ~= 0 and capSq == state.ep then
                                    addMoveIfLegal(state, moves, { from=sq, to=capSq, isEP=true, cap=PIECE_P })
                                end
                            end
                        end
                    end
                elseif ap == PIECE_N then
                    for i = 1, 8 do
                        local o = KNIGHT_OFFSETS[i]
                        local nf, nr = f + o[1], r + o[2]
                        if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
                            local to = toSq(nf, nr)
                            local target = board[to]
                            local tc = pieceColor(target)
                            if tc ~= us and (tc == -us or not capturesOnly) then
                                addMoveIfLegal(state, moves, { from=sq, to=to, cap=absPiece(target) })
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
                                    addMoveIfLegal(state, moves, { from=sq, to=to, cap=0 })
                                end
                            else
                                if pieceColor(target) == -us then
                                    addMoveIfLegal(state, moves, { from=sq, to=to, cap=absPiece(target) })
                                end
                                break
                            end
                            nf, nr = nf + d[1], nr + d[2]
                        end
                    end
                elseif ap == PIECE_K then
                    for i = 1, 8 do
                        local o = KING_OFFSETS[i]
                        local nf, nr = f + o[1], r + o[2]
                        if nf >= 1 and nf <= 8 and nr >= 1 and nr <= 8 then
                            local to = toSq(nf, nr)
                            local target = board[to]
                            local tc = pieceColor(target)
                            if tc ~= us and (tc == -us or not capturesOnly) then
                                addMoveIfLegal(state, moves, { from=sq, to=to, cap=absPiece(target) })
                            end
                        end
                    end
                    if not capturesOnly and not isSquareAttacked(state, sq, -us) then
                        if us == 1 and sq == 5 then
                            if hasFlag(state.castling, CASTLE_WK) and board[6]==0 and board[7]==0
                                and not isSquareAttacked(state, 6, -1) and not isSquareAttacked(state, 7, -1) then
                                moves[#moves + 1] = { from=5, to=7, isCastle=true, cap=0 }
                            end
                            if hasFlag(state.castling, CASTLE_WQ) and board[4]==0 and board[3]==0 and board[2]==0
                                and not isSquareAttacked(state, 4, -1) and not isSquareAttacked(state, 3, -1) then
                                moves[#moves + 1] = { from=5, to=3, isCastle=true, cap=0 }
                            end
                        elseif us == -1 and sq == 61 then
                            if hasFlag(state.castling, CASTLE_BK) and board[62]==0 and board[63]==0
                                and not isSquareAttacked(state, 62, 1) and not isSquareAttacked(state, 63, 1) then
                                moves[#moves + 1] = { from=61, to=63, isCastle=true, cap=0 }
                            end
                            if hasFlag(state.castling, CASTLE_BQ) and board[60]==0 and board[59]==0 and board[58]==0
                                and not isSquareAttacked(state, 60, 1) and not isSquareAttacked(state, 59, 1) then
                                moves[#moves + 1] = { from=61, to=59, isCastle=true, cap=0 }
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
                local c = pieceColor(p)
                local ap = absPiece(p)
                score = score + c * (MATERIAL[ap] + pstBonus(ap, sq, c))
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

    function E.perft(state, depth)
        if depth == 0 then return 1 end
        local moves = generateLegalMoves(state, false)
        if depth == 1 then return #moves end
        local total = 0
        for i = 1, #moves do
            local mv = moves[i]
            local undo = makeMove(state, mv)
            total = total + E.perft(state, depth - 1)
            unmakeMove(state, mv, undo)
        end
        return total
    end

    function E.findBestMove(state, opts)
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
                if isCancelled and isCancelled() then stopped, cancelled = true, true return true end
                if (clockFn() - startTime) >= timeBudget then stopped = true return true end
            end
            if yieldFn and (nodes % yieldEvery == 0) then
                yieldFn()
                if isCancelled and isCancelled() then stopped, cancelled = true, true return true end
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
                turn = turnAtRoot, nodes = nodes, depth = 0, cancelled = false,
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
                if score > iterBestScore then iterBestScore = score iterBestMove = mv end
                if score > alpha then alpha = score end
            end
            if not stopped and iterBestMove then
                bestMove, bestScore, completedDepth = iterBestMove, iterBestScore, d
                pvKey = moveKey(bestMove)
                if math.abs(bestScore) > MATE_SCORE - 100 then break end
            else break end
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
            from = fromStr, to = toStr,
            promotion = promoChar ~= "" and promoChar or nil,
            uci = fromStr .. toStr .. promoChar,
            score = bestScore, mateIn = mateIn,
            depth = completedDepth, nodes = nodes,
            elapsed = clockFn() - startTime,
        }
    end

    return E
end)()

-- ============================================================
-- PHẦN 2: GIAO DIỆN (dùng CoreGui cho executor - an toàn hơn PlayerGui)
-- ============================================================
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local localPlayer = Players.LocalPlayer

-- Bảng adapter tùy chọn: nếu bạn muốn tự làm game cờ trong Roblox,
-- gán BoardAdapter.getFEN để lấy FEN từ bàn cờ của bạn.
local BoardAdapter = nil

local GUI_NAME = "NgphuHubChessHintGui"
local DEFAULT_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local PROMO_NAMES_VI = { q="Hậu", r="Xe", b="Tượng", n="Mã" }

-- Xóa GUI cũ nếu chạy lại
for _, parent in ipairs({ CoreGui, localPlayer:FindFirstChild("PlayerGui") }) do
    if parent then
        local old = parent:FindFirstChild(GUI_NAME)
        if old then old:Destroy() end
    end
end

local function create(cls, props, parent)
    local inst = Instance.new(cls)
    for k, v in pairs(props) do inst[k] = v end
    if parent then inst.Parent = parent end
    return inst
end

-- Đặt GUI trong CoreGui (Delta hỗ trợ; nếu lỗi thì fallback PlayerGui)
local guiParent = CoreGui
local okCore = pcall(function() return CoreGui:GetFullName() end)
if not okCore then
    guiParent = localPlayer:WaitForChild("PlayerGui")
end

local screenGui = create("ScreenGui", {
    Name = GUI_NAME,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, guiParent)

-- Nút nổi
local openBtn = create("TextButton", {
    Name = "NutMoMenu",
    Size = UDim2.new(0, 148, 0, 38),
    Position = UDim2.new(0, 16, 0.5, -19),
    BackgroundColor3 = Color3.fromRGB(24, 27, 36),
    TextColor3 = Color3.fromRGB(242, 245, 252),
    Font = Enum.Font.GothamBold, TextSize = 14,
    Text = "ngphu hub (M)", AutoButtonColor = true,
}, screenGui)
create("UICorner", { CornerRadius = UDim.new(0, 10) }, openBtn)
create("UIStroke", { Color = Color3.fromRGB(82, 130, 235), Thickness = 1.4 }, openBtn)

-- Khung menu
local panel = create("Frame", {
    Name = "KhungMenuNgphuHub",
    Size = UDim2.new(0, 330, 0, 322),
    Position = UDim2.new(0, 16, 0.5, -161),
    BackgroundColor3 = Color3.fromRGB(20, 22, 30),
    Visible = false, Active = true,
}, screenGui)
create("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
create("UIStroke", { Color = Color3.fromRGB(72, 82, 110), Thickness = 1.2 }, panel)

local header = create("Frame", {
    Name = "ThanhTieuDe",
    Size = UDim2.new(1, 0, 0, 48),
    BackgroundColor3 = Color3.fromRGB(29, 33, 45),
    BorderSizePixel = 0, Active = true,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 12) }, header)
create("Frame", {
    Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12),
    BackgroundColor3 = Color3.fromRGB(29, 33, 45), BorderSizePixel = 0,
}, header)

create("TextLabel", {
    Size = UDim2.new(1, -60, 0, 24), Position = UDim2.new(0, 14, 0, 5),
    BackgroundTransparency = 1, Text = "ngphu hub",
    TextColor3 = Color3.fromRGB(245, 247, 255),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBold, TextSize = 17,
}, header)
create("TextLabel", {
    Size = UDim2.new(1, -60, 0, 16), Position = UDim2.new(0, 14, 0, 27),
    BackgroundTransparency = 1, Text = "Gợi ý nước đi cờ vua",
    TextColor3 = Color3.fromRGB(145, 175, 240),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamSemibold, TextSize = 11,
}, header)

local closeBtn = create("TextButton", {
    Name = "NutDong", Size = UDim2.new(0, 30, 0, 30),
    Position = UDim2.new(1, -40, 0.5, -15),
    BackgroundColor3 = Color3.fromRGB(48, 53, 70),
    TextColor3 = Color3.fromRGB(235, 238, 246),
    Font = Enum.Font.GothamBold, TextSize = 14, Text = "X",
}, header)
create("UICorner", { CornerRadius = UDim.new(0, 7) }, closeBtn)

local toggleHintBtn = create("TextButton", {
    Name = "NutBatTatGoiY", Size = UDim2.new(1, -28, 0, 36),
    Position = UDim2.new(0, 14, 0, 58),
    BackgroundColor3 = Color3.fromRGB(64, 69, 86),
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = Enum.Font.GothamBold, TextSize = 14,
    Text = "Gợi ý nước đi: TẮT",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 8) }, toggleHintBtn)

create("TextLabel", {
    Size = UDim2.new(1, -28, 0, 18), Position = UDim2.new(0, 14, 0, 104),
    BackgroundTransparency = 1, Text = "Mức độ phân tích:",
    TextColor3 = Color3.fromRGB(188, 195, 215),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamSemibold, TextSize = 12,
}, panel)

local depthFrame = create("Frame", {
    Size = UDim2.new(1, -28, 0, 30), Position = UDim2.new(0, 14, 0, 124),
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
local selectedDepth = 3

local function refreshDepthButtons()
    for d, btn in pairs(depthButtons) do
        if d == selectedDepth then
            btn.BackgroundColor3 = Color3.fromRGB(62, 128, 224)
            btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        else
            btn.BackgroundColor3 = Color3.fromRGB(38, 42, 56)
            btn.TextColor3 = Color3.fromRGB(200, 206, 224)
        end
    end
end

create("TextLabel", {
    Size = UDim2.new(1, -104, 0, 18), Position = UDim2.new(0, 14, 0, 164),
    BackgroundTransparency = 1, Text = "Thế cờ (mã FEN):",
    TextColor3 = Color3.fromRGB(188, 195, 215),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamSemibold, TextSize = 12,
}, panel)

local resetFenBtn = create("TextButton", {
    Name = "NutDatLaiFEN", Size = UDim2.new(0, 72, 0, 20),
    Position = UDim2.new(1, -86, 0, 162),
    BackgroundColor3 = Color3.fromRGB(40, 45, 60),
    TextColor3 = Color3.fromRGB(205, 214, 235),
    Font = Enum.Font.GothamSemibold, TextSize = 11, Text = "Mặc định",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 5) }, resetFenBtn)

local fenBox = create("TextBox", {
    Name = "ONhapFEN", Size = UDim2.new(1, -122, 0, 32),
    Position = UDim2.new(0, 14, 0, 186),
    BackgroundColor3 = Color3.fromRGB(13, 15, 21),
    TextColor3 = Color3.fromRGB(232, 236, 246),
    PlaceholderText = "Dán mã FEN thế cờ tại đây...",
    PlaceholderColor3 = Color3.fromRGB(122, 130, 150),
    Text = DEFAULT_FEN, ClearTextOnFocus = false,
    Font = Enum.Font.Code, TextSize = 11,
    TextTruncate = Enum.TextTruncate.AtEnd,
    TextXAlignment = Enum.TextXAlignment.Left,
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, fenBox)
create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, fenBox)
create("UIStroke", { Color = Color3.fromRGB(58, 65, 86), Thickness = 1 }, fenBox)

local analyzeBtn = create("TextButton", {
    Name = "NutPhanTich", Size = UDim2.new(0, 88, 0, 32),
    Position = UDim2.new(1, -102, 0, 186),
    BackgroundColor3 = Color3.fromRGB(44, 150, 98),
    TextColor3 = Color3.fromRGB(255, 255, 255),
    Font = Enum.Font.GothamBold, TextSize = 13, Text = "Phân tích",
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 6) }, analyzeBtn)

local resultBox = create("Frame", {
    Name = "KhungKetQua", Size = UDim2.new(1, -28, 0, 80),
    Position = UDim2.new(0, 14, 0, 228),
    BackgroundColor3 = Color3.fromRGB(29, 33, 45),
}, panel)
create("UICorner", { CornerRadius = UDim.new(0, 8) }, resultBox)

local bestMoveLabel = create("TextLabel", {
    Size = UDim2.new(1, -16, 0, 28), Position = UDim2.new(0, 8, 0, 6),
    BackgroundTransparency = 1, Text = "Gợi ý: —",
    TextColor3 = Color3.fromRGB(140, 232, 178),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBold, TextSize = 17,
}, resultBox)

local detailLabel = create("TextLabel", {
    Size = UDim2.new(1, -16, 0, 20), Position = UDim2.new(0, 8, 0, 34),
    BackgroundTransparency = 1, Text = "Bật gợi ý rồi bấm Phân tích.",
    TextColor3 = Color3.fromRGB(205, 212, 230),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.Gotham, TextSize = 12,
}, resultBox)

local statsLabel = create("TextLabel", {
    Size = UDim2.new(1, -16, 0, 18), Position = UDim2.new(0, 8, 0, 56),
    BackgroundTransparency = 1, Text = "Phím tắt: M để mở hoặc ẩn menu",
    TextColor3 = Color3.fromRGB(148, 158, 182),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.Gotham, TextSize = 11,
}, resultBox)

-- ============================================================
-- PHẦN 3: LOGIC UI + GỌI ENGINE
-- ============================================================
local menuOpen = false
local hintEnabled = false
local searchToken = 0

local function clearHintDisplay(msg)
    bestMoveLabel.Text = "Gợi ý: —"
    bestMoveLabel.TextColor3 = Color3.fromRGB(182, 190, 212)
    detailLabel.Text = msg or "Đã tắt gợi ý."
    statsLabel.Text = "Phím tắt: M để mở hoặc ẩn menu"
    if BoardAdapter and BoardAdapter.onClearHint then pcall(BoardAdapter.onClearHint) end
end

local function cancelSearch() searchToken = searchToken + 1 end

local function formatEval(res)
    if res.mateIn then
        if res.mateIn > 0 then return "Chiếu hết sau " .. tostring(res.mateIn) .. " nước" end
        return "Bị chiếu hết sau " .. tostring(-res.mateIn) .. " nước"
    end
    local cp = (res.score or 0) / 100
    if cp >= 0 then return string.format("Điểm đánh giá: +%.2f", cp) end
    return string.format("Điểm đánh giá: %.2f", cp)
end

local function formatTurn(turn)
    if turn == 1 then return "Lượt Trắng"
    elseif turn == -1 then return "Lượt Đen" end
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
        local ok, f = pcall(BoardAdapter.getFEN)
        if ok and type(f) == "string" and f ~= "" then
            fen = f
            fenBox.Text = f
        end
    end

    local state, parseErr = ChessHintEngine.parseFEN(fen)
    if not state then
        bestMoveLabel.Text = "Lỗi mã FEN"
        bestMoveLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
        detailLabel.Text = tostring(parseErr)
        statsLabel.Text = "Kiểm tra lại FEN hoặc bấm Mặc định."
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

        if myToken ~= searchToken or not hintEnabled then return end

        if not okSearch or type(res) ~= "table" then
            bestMoveLabel.Text = "Lỗi tính toán"
            bestMoveLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
            detailLabel.Text = tostring(res)
            statsLabel.Text = "Vui lòng thử lại."
            return
        end

        if res.cancelled then return end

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
            res.depth or 0, res.nodes or 0,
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

for _, opt in ipairs(depthOptions) do
    local btn = create("TextButton", {
        Size = UDim2.new(1/3, -4, 1, 0),
        BackgroundColor3 = Color3.fromRGB(38, 42, 56),
        TextColor3 = Color3.fromRGB(200, 206, 224),
        Font = Enum.Font.GothamSemibold, TextSize = 11,
        Text = opt.label,
    }, depthFrame)
    create("UICorner", { CornerRadius = UDim.new(0, 6) }, btn)
    depthButtons[opt.depth] = btn
    btn.MouseButton1Click:Connect(function()
        selectedDepth = opt.depth
        refreshDepthButtons()
        if hintEnabled then runAnalysis() end
    end)
end
refreshDepthButtons()

openBtn.MouseButton1Click:Connect(function() setMenuOpen(true) end)
closeBtn.MouseButton1Click:Connect(function() setMenuOpen(false) end)
toggleHintBtn.MouseButton1Click:Connect(function() setHintEnabled(not hintEnabled) end)
resetFenBtn.MouseButton1Click:Connect(function()
    fenBox.Text = DEFAULT_FEN
    if hintEnabled then runAnalysis() end
end)
analyzeBtn.MouseButton1Click:Connect(function()
    if not hintEnabled then setHintEnabled(true) else runAnalysis() end
end)

-- Kéo thả menu
local dragging, dragStart, startPos = false, nil, nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = panel.Position
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if not dragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- Phím tắt M
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.M then
        setMenuOpen(not menuOpen)
    end
end)

screenGui.Destroying:Connect(function()
    cancelSearch()
end)
