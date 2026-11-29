-- Shy.Search: short texts found as you type. Several words in any order. A word is found whole, by how it
-- begins, inside a longer word, or a letter or two off. Nothing here draws.
--
--   local index = Shy.Search.New()
--   index:Add(id, { { text, weight }, ... })   a thing to find and its plain texts. A heavier text ranks higher
--   index:Find(query) -> ids, n                the best first. The list is the index's own: read it before the next Find
--   index:Score(id)                            how well the last Find fits it, or nil
--   index:Ranges(id, field, out, whole) -> out where the last Find's words stand in that text: from, to, from, to.
--                                              whole: each found word from its first letter to its last, never a
--                                              part of one, and never two as one
--   index:Size()                               how many things it holds
--   Shy.Search.Mark(text, ranges, open, close) the text with each range between `open` and `close`
--   Shy.Search.Cut(text, ranges, most, out)    -> text, out: about `most` letters round the first range
--
-- Shy.Search.Text: long texts (every quest's story) found as you type. No list of every word: each field's texts
-- stand in one lower-case string, a space before every word, and a typed word is found where a word begins by the
-- string's own search. Nothing is kept per word, so it is light however much it holds.
--
--   local text = Shy.Search.Text({ { field, weight, asked }, ... })   asked: only a term that names it looks there
--   text:Add(id, { [field] = text, ... })      a thing and its texts, any of them missing. All before the first Find
--   text:Find(query, keep, rank) -> ids, n     every positive term found, no negative one; the best first. The list is
--                                              the index's own. query: Search.Parse's, or what was typed. keep(id):
--                                              false leaves it out. rank(id): 0 to 16383, the lower first of those that
--                                              score the same (then the order they were added)
--   text:Score(id)                             how well the last Find fits it
--   text:Field(id) -> field, all               the field it fits best; all: every word was found best there
--   text:Ranges(raw, out, field) -> out        where the last Find's words stand in a text as written: from, to, ...
--                                              field: the field it is (a term of another field isn't lit)
--   text:Size()
--
--   Shy.Search.Parse(typed, names) -> query    what was typed, as terms. names: { [word] = field } for "word:".
--     words          each one must be found, in any field, where a word begins ("bag" finds "bags")
--     "a phrase"     its words side by side
--     -word          none of it (-"a phrase", -field:word)
--     a|b, a OR b    either one
--     field:word     only in that field (field:"a phrase", field:a|b)
--   query.terms = { { field, neg, value (as typed, lower case), alts } }. A term whose field the index doesn't
--   have is the caller's to read (a filter): Find leaves it be.
--   Shy.Search.Range(value) -> low, high       "20" "20-30" ">20" ">=20" "<20" "<=20" "20+"; nil for an open end.
--                                              nil for something else
local Shy = Shy
local find, byte, sub, lower, gmatch, gsub, match = string.find, string.byte, string.sub, string.lower, string.gmatch,
	string.gsub, string.match
local concat, sort, floor = table.concat, table.sort, math.floor

local Search = {}
Shy.Search = Search

-- How good each kind of find is, of 1. NEAR: a letter off, less again for each letter more.
-- FIRST: a text's first word found counts for more. MEMO: typed words whose finds are kept.
local RANK = { WHOLE = 1, BEGINS = 0.82, LONGER = 0.1, INSIDE = 0.5, NEAR = 0.42, OFF = 0.12, FIRST = 1.15, MEMO = 48 }
local WORD = "()([%w\128-\255]+)()"
local DOTS = "\226\128\166"
local BIG = 99

-- How many letters off a typed word may be, by its length.
local function Slack(n)
	return n >= 8 and 2 or n >= 4 and 1 or 0
end

-- How far the typed letters are from the beginning of a word: letters changed, added, dropped or swapped.
-- Only `most` off or nearer counts. Returns how far, and how much of the word they covered.
local rowA, rowB, rowC = {}, {}, {}
local function Near(qb, n, wb, lw, most)
	local m = lw < n + most and lw or n + most
	local prev2, prev, cur = rowA, rowB, rowC
	for j = 0, m do prev[j] = j <= most and j or BIG end
	for i = 1, n do
		local lo = i - most
		if lo < 1 then lo = 1 end
		local hi = i + most
		if hi > m then hi = m end
		local least = (lo == 1 and i <= most) and i or BIG
		cur[lo - 1] = least
		local qi = qb[i]
		for j = lo, hi do
			local wj = wb[j]
			local d = prev[j - 1] + (qi == wj and 0 or 1)
			local over = prev[j] + 1
			if over < d then d = over end
			local back = cur[j - 1] + 1
			if back < d then d = back end
			if i > 1 and j > 1 and qi == wb[j - 1] and qb[i - 1] == wj then
				local swap = prev2[j - 2] + 1
				if swap < d then d = swap end
			end
			cur[j] = d
			if d < least then least = d end
		end
		if hi < m then cur[hi + 1] = BIG end
		if least > most then return nil end
		prev2, prev, cur = prev, cur, prev2
	end
	local best, upto = BIG, 0
	local lo = n - most
	if lo < 1 then lo = 1 end
	local hi = n + most
	if hi > m then hi = m end
	for j = lo, hi do
		local d = prev[j]
		if d < best or (d == best and j == lw) then best, upto = d, j end
	end
	if best > most then return nil end
	return best, upto
end

local Index = {}
Index.__index = Index

function Search.New()
	return setmetatable({
		ids = {}, at = {}, fields = {},          -- by number: its id; by id: its number; its texts
		words = {}, list = {}, post = {}, bytes = {},   -- a word's number, the words, where each stands, its letters
		memo = {}, memoed = 0,                   -- a typed word's finds
		sets = {}, hits = {}, score = {}, found = {}, n = 0,
	}, Index)
end

function Index:Size() return #self.ids end

function Index:Add(id, texts)
	local doc = #self.ids + 1
	self.ids[doc], self.at[id] = id, doc
	local fields = {}
	self.fields[doc] = fields
	for f, entry in ipairs(texts) do
		local text, weight = entry[1] or "", entry[2] or 1
		local toks = {}
		for from, word, to in gmatch(lower(text), WORD) do
			local w = self.words[word]
			if not w then
				w = #self.list + 1
				self.list[w], self.words[word], self.post[w] = word, w, {}
			end
			local post = self.post[w]
			local at = #post
			post[at + 1], post[at + 2], post[at + 3] = doc, f, #toks == 0 and 1 or 0
			local t = #toks
			toks[t + 1], toks[t + 2], toks[t + 3] = w, from, to - 1
		end
		fields[f] = { text = text, weight = weight, toks = toks }
	end
	-- (What was found before no longer holds.)
	if self.memoed > 0 then
		self.memo, self.memoed = {}, 0
	end
end

local function Bytes(self, w)
	local b = self.bytes[w]
	if not b then
		b = { byte(self.list[w], 1, -1) }
		self.bytes[w] = b
	end
	return b
end

-- Every word a typed word finds: how good the find is, and which of the word's letters it covers.
local function Matches(self, q)
	local set = self.memo[q]
	if set then return set end
	set = { q = {}, at = {}, len = {} }
	local n, most = #q, Slack(#q)
	local direct = false
	for w, word in ipairs(self.list) do
		local s = find(word, q, 1, true)
		if s == 1 then
			local lw = #word
			set.q[w] = lw == n and RANK.WHOLE or (RANK.BEGINS + RANK.LONGER * n / lw)
			set.at[w], set.len[w] = 0, n
			direct = true
		elseif s and n >= 3 then
			set.q[w], set.at[w], set.len[w] = RANK.INSIDE, s - 1, n
			direct = true
		end
	end
	-- Near words only where the typed one stands nowhere as it is: a typo, not a word begun.
	if not direct and most > 0 then
		local qb = { byte(q, 1, -1) }
		for w, word in ipairs(self.list) do
			local lw = #word
			if lw >= n - most then
				local off, upto = Near(qb, n, Bytes(self, w), lw, most)
				if off then
					set.q[w], set.at[w], set.len[w] = RANK.NEAR - RANK.OFF * (off - 1), 0, upto
				end
			end
		end
	end
	if self.memoed >= RANK.MEMO then
		self.memo, self.memoed = {}, 0
	end
	self.memo[q], self.memoed = set, self.memoed + 1
	return set
end

-- The best first; ties in the order they were added.
local scoring
local function Better(a, b)
	local sa, sb = scoring[a], scoring[b]
	if sa ~= sb then return sa > sb end
	return a < b
end

function Index:Find(query)
	local sets, hits, score, found = self.sets, self.hits, self.score, self.found
	for i = #sets, 1, -1 do sets[i] = nil end
	for doc in pairs(score) do score[doc] = nil end
	for doc in pairs(found) do found[doc] = nil end
	local seen = self.seen or {}
	self.seen = seen
	for word in pairs(seen) do seen[word] = nil end
	for _, word in gmatch(lower(query or ""), WORD) do
		if not seen[word] then
			seen[word] = true
			sets[#sets + 1] = Matches(self, word)
		end
	end
	local want = #sets
	local best = self.best or {}
	self.best = best
	local most = 0
	for t = 1, want do
		for doc in pairs(best) do best[doc] = nil end
		for w, q in pairs(sets[t].q) do
			local post = self.post[w]
			for i = 1, #post, 3 do
				local doc = post[i]
				local s = q * self.fields[doc][post[i + 1]].weight
				if post[i + 2] == 1 then s = s * RANK.FIRST end
				if s > (best[doc] or 0) then best[doc] = s end
			end
		end
		for doc, s in pairs(best) do
			score[doc] = (score[doc] or 0) + s
			local count = (found[doc] or 0) + 1
			found[doc] = count
			if count > most then most = count end
		end
	end
	-- Every word found, or with none like that, as many of them as any text has.
	local n = 0
	for doc, count in pairs(found) do
		if count == most then
			n = n + 1
			hits[n] = doc
		else
			score[doc] = nil
		end
	end
	for i = #hits, n + 1, -1 do hits[i] = nil end
	scoring = score
	sort(hits, Better)
	for i = 1, n do hits[i] = self.ids[hits[i]] end
	self.n = n
	return hits, n
end

function Index:Score(id)
	local doc = self.at[id]
	return doc and self.score[doc] or nil
end

-- A range never ends inside a letter of several bytes.
local function Whole(text, to)
	local nxt = byte(text, to + 1)
	while nxt and nxt >= 128 and nxt < 192 do
		to = to + 1
		nxt = byte(text, to + 1)
	end
	return to
end

function Index:Ranges(id, field, out, whole)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	local doc = self.at[id]
	local entry = doc and self.fields[doc][field]
	if not entry then return out end
	local toks, sets, n = entry.toks, self.sets, 0
	for i = 1, #toks, 3 do
		local w, from, to = toks[i], toks[i + 1], toks[i + 2]
		local a, b
		for t = 1, #sets do
			local set = sets[t]
			if set.q[w] then
				local s = from + set.at[w]
				local e = s + set.len[w] - 1
				if e > to then e = to end
				if not a or s < a then a = s end
				if not b or e > b then b = e end
			end
		end
		if a and whole then
			out[n + 1], out[n + 2] = from, to
			n = n + 2
		elseif a then
			b = Whole(entry.text, b)
			-- (Words side by side read as one light.)
			if n > 0 and a <= out[n] + 2 then
				if b > out[n] then out[n] = b end
			else
				out[n + 1], out[n + 2] = a, b
				n = n + 2
			end
		end
	end
	return out
end

local parts = {}
function Search.Mark(text, ranges, open, close)
	if not ranges or #ranges == 0 then return text end
	local n, at = 0, 1
	for i = 1, #ranges, 2 do
		local from, to = ranges[i], ranges[i + 1]
		parts[n + 1], parts[n + 2], parts[n + 3], parts[n + 4] = sub(text, at, from - 1), open, sub(text, from, to), close
		n, at = n + 4, to + 1
	end
	parts[n + 1] = sub(text, at)
	n = n + 1
	local marked = concat(parts, "", 1, n)
	for i = n, 1, -1 do parts[i] = nil end
	return marked
end

-- A long text cut to the stretch round what was found, at whole words, with dots where it was cut.
function Search.Cut(text, ranges, most, out)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	local long = #text
	if not ranges or #ranges == 0 or long <= most or ranges[2] <= most then
		for i = 1, ranges and #ranges or 0 do out[i] = ranges[i] end
		return text, out
	end
	local from = ranges[1] - math.floor(most / 3)
	if from < 1 then from = 1 end
	local space = find(text, " ", from, true)
	if from > 1 and space and space < ranges[1] then from = space + 1 end
	local to = from + most - 1
	if to >= long then
		to = long
	else
		local cut = to
		while cut > ranges[2] and byte(text, cut) ~= 32 do cut = cut - 1 end
		to = cut > ranges[2] and cut - 1 or Whole(text, to)
	end
	local head = from > 1 and DOTS or ""
	local shift = #head - (from - 1)
	local n = 0
	for i = 1, #ranges, 2 do
		local a, b = ranges[i], ranges[i + 1]
		if a >= from and b <= to then
			out[n + 1], out[n + 2] = a + shift, b + shift
			n = n + 2
		end
	end
	return head .. sub(text, from, to) .. (to < long and DOTS or ""), out
end

-- Long texts

-- A text as it is searched: lower case, apostrophes gone ("Sharptalon's" is "sharptalons"), every other mark a
-- space, one space between words and none round them. What is typed goes the same way.
local function Plain(text)
	text = lower(text)
	if find(text, "'", 1, true) then text = gsub(text, "'", "") end
	if find(text, "\226", 1, true) then
		text = gsub(text, "\226\128\153", "")                  -- (a curly apostrophe)
		text = gsub(text, "\226[\128\129][\128-\191]", " ")    -- (dashes, curly quotes, dots)
	end
	if find(text, "\194", 1, true) then text = gsub(text, "\194[\128-\191]", " ") end
	text = gsub(text, "[^%w\128-\255]+", " ")
	if byte(text, 1) == 32 then text = sub(text, 2) end
	if byte(text, -1) == 32 then text = sub(text, 1, -2) end
	return text
end

local Text = {}
Text.__index = Text

function Search.Text(fields)
	local self = setmetatable({
		names = {}, weights = {}, asked = {}, of = {},   -- by number: a field's name, weight, asked; by name: its number
		ids = {}, at = {},                     -- by number: a thing's id; by id: its number
		parts = {},                            -- by field: { n, texts, docs } as things are added; then { n, str, from, docs }
		mark = {}, count = {}, score = {}, why = {}, whyBest = {}, one = {}, out = {}, listed = {},   -- by thing: the last Find's
		seen = {}, best = {}, field = {}, touched = {},                                     -- by thing: one term's
		hits = {}, gen = 0, tick = 0, n = 0,
	}, Text)
	for f, entry in ipairs(fields) do
		self.names[f], self.weights[f], self.asked[f], self.of[entry[1]] = entry[1], entry[2] or 1, entry[3] == true, f
		self.parts[f] = { n = 0, texts = {}, docs = {} }
	end
	return self
end

function Text:Size() return #self.ids end

function Text:Add(id, texts)
	if self.sealed then error("Shy.Search.Text: everything is added before the first Find", 2) end
	local doc = #self.ids + 1
	self.ids[doc], self.at[id] = id, doc
	for f, name in ipairs(self.names) do
		local text = texts[name]
		if text and text ~= "" then
			local plain = Plain(text)
			if plain ~= "" then
				local part = self.parts[f]
				local n = part.n + 1
				part.n, part.texts[n], part.docs[n] = n, plain, doc
			end
		end
	end
end

-- Each field's texts in one string, " one \n two \n ... \n", and where each begins (the space before it).
local function Seal(self)
	self.sealed = true
	for _, part in ipairs(self.parts) do
		local texts, from, at = part.texts, {}, 1
		for k = 1, part.n do
			from[k] = at
			at = at + #texts[k] + 3
		end
		part.str = part.n > 0 and (" " .. concat(texts, " \n ") .. " \n") or ""
		part.from, part.texts = from, nil
	end
end

-- Where `word` next stands from `pos` at the beginning of a word: its first letter and its last. (The space before
-- it is not searched for: the string's search stops at every first letter, and spaces are everywhere.)
local function At(str, word, pos)
	while true do
		local a, b = find(str, word, pos, true)
		if not a or byte(str, a - 1) == 32 then return a, b end
		pos = a + 1
	end
end

-- One term: every thing it is found in, its best find there and the field of it. Returns how many (self.touched).
-- A find is the typed words where a word begins: whole is better, and so is one a text begins with. A thing is
-- found once a field; the rest of its text is only asked for a whole word.
local function Scan(self, term, tick)
	local seen, best, field, touched, n = self.seen, self.best, self.field, self.touched, 0
	local only = term.field and self.of[term.field]
	for f, part in ipairs(self.parts) do
		local m = part.n
		if m > 0 and (only == f or (not only and not self.asked[f])) then
			local str, from, docs, weight = part.str, part.from, part.docs, self.weights[f]
			local last = #str + 1
			for i, needle in ipairs(term.alts) do
				-- (wholeAt: the next whole find. It only moves on, so the string is read once a term.)
				local whole, pos, low, wholeAt = term.wholes[i], 1, 1, 0
				while true do
					local a, b = At(str, needle, pos)
					if not a then break end
					a = a - 1
					-- (The text it is in: the last to begin at or before it. Finds come in order, so it is after the last
					-- one, and most often near it: steps that double from there, then halves.)
					local lo, step = low, 1
					while lo + step <= m and from[lo + step] <= a do
						lo = lo + step
						step = step * 2
					end
					local hi = lo + step - 1
					if hi > m then hi = m end
					while lo < hi do
						local mid = floor((lo + hi + 1) / 2)
						if from[mid] <= a then lo = mid else hi = mid - 1 end
					end
					local stop = lo < m and from[lo + 1] or last
					local s = RANK.BEGINS
					if byte(str, b + 1) == 32 then
						s = RANK.WHOLE
					else
						if wholeAt and wholeAt < a then wholeAt = At(str, whole, a) end
						if wholeAt and wholeAt < stop then s = RANK.WHOLE end
					end
					if a == from[lo] then s = s * RANK.FIRST end
					s = s * weight
					local doc = docs[lo]
					if seen[doc] ~= tick then
						seen[doc], best[doc], field[doc] = tick, s, f
						n = n + 1
						touched[n] = doc
					elseif s > best[doc] then
						best[doc], field[doc] = s, f
					end
					pos, low = stop, lo + 1
				end
			end
		end
	end
	return n
end

-- A term this index looks for: words, in a field it has or in any.
local function Asks(self, term)
	return term.alts[1] ~= nil and (not term.field or self.of[term.field] ~= nil)
end

-- The order is sorted as numbers, the game's own sort with nothing of ours to call: each find one number, its score
-- (to a hundredth), its rank and its place in the index side by side in its bits. An index too big for that place
-- is sorted by a comparison.
local PACK = { SPAN = 16384, SCORES = 16777216 }   -- 2^14 places and ranks; 2^24 hundredths of a score
local scoreOf, rankOf
local function Ranked(a, b)
	local sa, sb = scoreOf[a], scoreOf[b]
	if sa ~= sb then return sa > sb end
	local ra, rb = rankOf[a] or 0, rankOf[b] or 0
	if ra ~= rb then return ra < rb end
	return a < b
end

local function Rank(rank, id)
	local r = rank and floor(rank(id) or 0) or 0
	if r < 0 then return 0 end
	if r >= PACK.SPAN then return PACK.SPAN - 1 end
	return r
end

function Text:Find(query, keep, rank)
	if not self.sealed then Seal(self) end
	if type(query) ~= "table" then query = Search.Parse(query) end
	local gen = self.gen + 1
	self.gen = gen
	local mark, count, score, why, whyBest, one, out = self.mark, self.count, self.score, self.why, self.whyBest, self.one, self.out
	local best, field, touched = self.best, self.field, self.touched
	local positive = 0
	for _, term in ipairs(query.terms) do
		if not term.neg and Asks(self, term) then
			positive = positive + 1
			self.tick = self.tick + 1
			for i = 1, Scan(self, term, self.tick) do
				local doc = touched[i]
				if positive == 1 then
					mark[doc], count[doc], score[doc], why[doc], whyBest[doc] = gen, 1, best[doc], field[doc], best[doc]
					one[doc] = field[doc]
				elseif mark[doc] == gen and count[doc] == positive - 1 then
					count[doc], score[doc] = positive, score[doc] + best[doc]
					if best[doc] > whyBest[doc] then why[doc], whyBest[doc] = field[doc], best[doc] end
					-- (0: the words were best found in more than one field.)
					if field[doc] ~= one[doc] then one[doc] = 0 end
				end
			end
		end
	end
	for _, term in ipairs(query.terms) do
		if term.neg and Asks(self, term) then
			self.tick = self.tick + 1
			for i = 1, Scan(self, term, self.tick) do out[touched[i]] = gen end
		end
	end
	-- (No words asked for: everything, as the caller keeps it.)
	local hits, ids, listed, n = self.hits, self.ids, self.listed, 0
	for doc = 1, #ids do
		if (positive == 0 or (mark[doc] == gen and count[doc] == positive)) and out[doc] ~= gen
			and (not keep or keep(ids[doc])) then
			if positive == 0 then score[doc], why[doc] = 0, nil end
			listed[doc] = gen
			n = n + 1
			hits[n] = doc
		end
	end
	for i = #hits, n + 1, -1 do hits[i] = nil end
	local span = PACK.SPAN
	if #ids < span then
		for i = 1, n do
			local doc = hits[i]
			local s = floor(score[doc] * 100 + 0.5)
			if s >= PACK.SCORES then s = PACK.SCORES - 1 end
			hits[i] = ((PACK.SCORES - s) * span + Rank(rank, ids[doc])) * span + doc
		end
		sort(hits)
		for i = 1, n do hits[i] = ids[hits[i] % span] end
	else
		local ranks = self.ranks or {}
		self.ranks = ranks
		for i = 1, n do ranks[hits[i]] = Rank(rank, ids[hits[i]]) end
		scoreOf, rankOf = score, ranks
		sort(hits, Ranked)
		scoreOf, rankOf = nil, nil
		for i = 1, n do hits[i] = ids[hits[i]] end
	end
	self.n, self.query = n, query
	return hits, n
end

function Text:Score(id)
	local doc = self.at[id]
	if doc and self.listed[doc] == self.gen then return self.score[doc] end
	return nil
end

function Text:Field(id)
	local doc = self.at[id]
	local f = doc and self.listed[doc] == self.gen and self.why[doc]
	if not f then return nil, false end
	return self.names[f], self.one[doc] == f
end

-- Where the last Find's words stand in a text as it is written, in order and apart: from the first letter of a
-- find's first word to the last letter typed of its last. (Nothing is kept of the texts: the caller hands one in.)
local words, starts, ends, spans = {}, {}, {}, {}
local MOST_RANGES = 32
function Text:Ranges(raw, out, field)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	local query = self.query
	if not (query and raw and raw ~= "") then return out end
	local n = 0
	for from, run, to in gmatch(raw, "()([%w\128-\255']+)()") do
		local plain = Plain(run)
		for word in gmatch(plain, "%S+") do
			n = n + 1
			words[n], starts[n], ends[n] = word, from, to - 1
		end
	end
	local found = 0
	for _, term in ipairs(query.terms) do
		if not term.neg and (not field or not term.field or term.field == field) then
			for _, list in ipairs(term.words) do
				local k = #list
				for i = 1, n - k + 1 do
					local fits = true
					for j = 1, k do
						local word, want = words[i + j - 1], list[j]
						if j < k then fits = word == want else fits = find(word, want, 1, true) == 1 end
						if not fits then break end
					end
					if fits and found < MOST_RANGES * 2 then
						local last = i + k - 1
						local to = starts[last] + #list[k] - 1
						if to > ends[last] then to = ends[last] end
						spans[found + 1], spans[found + 2] = starts[i], Whole(raw, to)
						found = found + 2
					end
				end
			end
		end
	end
	-- In order, and words side by side as one light.
	for i = 3, found, 2 do
		local a, b, j = spans[i], spans[i + 1], i - 2
		while j >= 1 and spans[j] > a do
			spans[j + 2], spans[j + 3] = spans[j], spans[j + 1]
			j = j - 2
		end
		spans[j + 2], spans[j + 3] = a, b
	end
	local kept = 0
	for i = 1, found, 2 do
		local a, b = spans[i], spans[i + 1]
		if kept > 0 and a <= out[kept] + 2 then
			if b > out[kept] then out[kept] = b end
		else
			out[kept + 1], out[kept + 2] = a, b
			kept = kept + 2
		end
	end
	for i = found, 1, -1 do spans[i] = nil end
	for i = n, 1, -1 do words[i], starts[i], ends[i] = nil, nil, nil end
	return out
end

-- Parsing what was typed

-- A piece of a term: its words as searched (found where a word begins); and with a space after, whole.
local function Alt(term, piece)
	local plain = Plain(piece)
	if plain == "" then return end
	local list = {}
	for word in gmatch(plain, "%S+") do list[#list + 1] = word end
	local n = #term.alts + 1
	term.alts[n], term.wholes[n], term.words[n] = plain, plain .. " ", list
end

function Search.Parse(typed, names)
	local query = { terms = {} }
	local terms, s = query.terms, typed or ""
	local len, i, join = #s, 1, false
	while true do
		i = find(s, "%S", i)
		if not i then break end
		local neg = false
		if byte(s, i) == 45 and find(s, "^[^%s%-]", i + 1) then neg, i = true, i + 1 end
		local field
		local name, after = match(s, "^(%a+):()", i)
		if name and names and names[lower(name)] then field, i = names[lower(name)], after end
		-- (Its pieces: a|b|"c d".)
		local pieces, quoted = {}, false
		repeat
			local piece
			if byte(s, i) == 34 then
				local close = find(s, '"', i + 1, true) or len + 1
				piece, i, quoted = sub(s, i + 1, close - 1), close + 1, true
			else
				local stop = find(s, '[%s|"]', i) or len + 1
				piece, i = sub(s, i, stop - 1), stop
			end
			pieces[#pieces + 1] = piece
			local more = byte(s, i) == 124
			if more then i = i + 1 end
		until not more
		if not (neg or field or quoted) and #pieces == 1 and pieces[1] == "OR" then
			join = true
		else
			local term = { field = field, neg = neg, value = lower(concat(pieces, "|")), alts = {}, wholes = {}, words = {} }
			for _, piece in ipairs(pieces) do Alt(term, piece) end
			local last = terms[#terms]
			if join and last and last.field == term.field and last.neg == term.neg then
				for k = 1, #term.alts do
					local n = #last.alts + 1
					last.alts[n], last.wholes[n], last.words[n] = term.alts[k], term.wholes[k], term.words[k]
				end
				last.value = last.value .. "|" .. term.value
			elseif term.alts[1] or field then
				terms[#terms + 1] = term
			end
			join = false
		end
	end
	return query
end

function Search.Range(value)
	value = gsub(value or "", "%s", "")
	local a, b = match(value, "^(%d+)%-(%d+)$")
	if a then
		a, b = tonumber(a), tonumber(b)
		if a > b then a, b = b, a end
		return a, b
	end
	local op, n = match(value, "^([<>]=?)(%d+)$")
	if op then
		n = tonumber(n)
		if op == ">" then return n + 1, nil end
		if op == ">=" then return n, nil end
		if op == "<" then return nil, n - 1 end
		return nil, n
	end
	n = match(value, "^(%d+)%+$")
	if n then return tonumber(n), nil end
	n = tonumber(match(value, "^(%d+)$") or "")
	if n then return n, n end
	return nil
end
