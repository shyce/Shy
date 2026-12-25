-- Shy.Search: search as you type. No UI here.
--
-- Shy.Search.New: an index of short texts, such as names. Words match in any order: whole, by their start, inside a
-- longer word, or with a typo.
--   local index = Shy.Search.New()
--   index:Add(id, { { text, weight }, ... })   text: without color codes. A higher weight ranks higher
--   index:Find(query) -> ids, n                best first. When nothing matches every word, the ids that match the most.
--                                              `ids` is reused by the next Find
--   index:Score(id)                            the last Find's score, or nil when it didn't list the id
--   index:Ranges(id, field, out, whole) -> out byte ranges of the last Find's words in text number `field`: from, to, ...
--                                              Reuses `out`. whole: whole words, never merged; else only the matched
--                                              letters, with ranges one letter apart merged
--   index:Size()                               how many ids it has
--   index:Ids()                                every id, in the order added. Read only
--   Shy.Search.Mark(text, ranges, open, close) the text with `open` and `close` put around each range
--   Shy.Search.Cut(text, ranges, most, out)    -> text, out: about `most` bytes around the first range, and the ranges in
--                                              the new text. The whole text when the first range is within `most` bytes
--
-- Shy.Search.Text: an index of long texts, such as every quest's description. Each field is one string that lists every
-- word once with the ids it's in, searched with string.find. Each text is also kept as word numbers, for phrases.
--   local text = Shy.Search.Text({ { field, weight, asked, source, clean }, ... })
--       asked: only searched by a term that names the field
--       source(id): returns the text. With it no word numbers are kept, and phrases are searched in the text itself
--       clean(text): turns the source's text into the text that was added, by removing "$" and the letter after it
--   text:Add(id, { [field] = text, ... })      fields can be missing. A text can be a list of texts. Errors after the
--                                              first Find, Seal, Pack or Take
--   text:Find(query, keep, rank) -> ids, n     ids that match every term and no excluded one, best first. `ids` is reused.
--                                              query: typed text or from Search.Parse. keep(id): false leaves it out.
--                                              rank(id): 0 to 16383, lower first when scores are equal (then the order
--                                              added)
--   text:Start(query, keep, rank, within)      starts a Find that Go works on. Replaces a running one. within: search only
--                                              the last Find's results. Only right when the new query can't match others
--   text:Go(ms) -> ids, n                      works on it for up to `ms` (nil: until done). nil, "working" until it's
--                                              done. nil, nil when none is running
--   text:Stop()                                cancels it
--   text:Score(id)                             the last Find's score, or nil when it didn't list the id
--   text:Field(id) -> field, all               the field that matched best, or nil. all: every word matched best there
--   text:Only(field) -> n                      how many results have that field with `all` true
--   text:Ranges(raw, out, field) -> out        byte ranges of the last Find's words in a text: from, to, ... field: skips
--                                              terms for other fields. At most MOST_RANGES ranges
--   text:Seal([most]) -> done                  prepares the index for searching. most: how many steps to do now (nil: all).
--                                              The first Find does the rest
--   text:Pack() -> packed                      the sealed index as strings, for shipping as data. Store Search.PACKED with
--                                              it, and don't Take data with another value
--   text:Take(packed[, most]) -> done          fills a new index from packed data. most: any true value does one step per
--                                              call (WORDS.TAKE texts); call it until it returns true
--   text:Size()
--   Shy.Search.Numbers(list, n[, steps]) -> text   whole numbers from 0 up as text, separated by commas. steps: store the
--                                              difference from the number before
--   Shy.Search.ReadNumbers(text, into[, steps]) -> n   reads them back
--
--   Shy.Search.Parse(typed, names) -> query    names: { [word] = field } for "word:"
--     words          each must match the start of a word, in any field ("bag" finds "bags")
--     "a phrase"     words next to each other
--     -word          excluded (also -"a phrase", -field:word)
--     a|b, a OR b    either one
--     field:word     only in that field (also field:"a phrase", field:a|b)
--   query.terms = { { field, neg, value (typed text in lower case), alts } }. Find ignores terms for fields the index
--   doesn't have, so the caller can use them as filters.
--   Shy.Search.Range(value) -> low, high       reads "20", "20-30", ">20", ">=20", "<20", "<=20" and "20+". nil for an
--                                              open end. nil, nil when it isn't a range
local Shy = Shy
local find, byte, sub, lower, gmatch, gsub, match = string.find, string.byte, string.sub, string.lower, string.gmatch,
	string.gsub, string.match
local concat, sort, floor = table.concat, table.sort, math.floor

local Search = {}
Shy.Search = Search

-- Scores for each kind of match. LONGER: added to BEGINS by how much of the word was typed. NEAR: one letter off. OFF:
-- taken off for each more. FIRST: a multiplier for a text's first word. MEMO: how many typed words are cached.
local RANK = { WHOLE = 1, BEGINS = 0.82, LONGER = 0.1, INSIDE = 0.5, NEAR = 0.42, OFF = 0.12, FIRST = 1.15, MEMO = 48 }
local WORD = "()([%w\128-\255]+)()"
local BARE = "[%w\128-\255]+"
local DOTS = "\226\128\166"
local BIG = 99
-- An occurrence of a word is packed in one number: (doc * FIELDS + text number) * 2 + 1 for a text's first word. "doc" is
-- an id's number in this file, in the order added.
local FIELDS = 64

-- How many typos are allowed in a typed word of n letters.
local function Slack(n)
	return n >= 8 and 2 or n >= 4 and 1 or 0
end

-- Edit distance (letters changed, added, dropped or swapped) between the typed letters and the start of a word. qb, wb:
-- their bytes. n, lw: their lengths. Returns the distance and how many of the word's letters it covers, or nil when it's
-- over `most`.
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

-- Texts and weights are stored per field (texts[field][doc]), so adding an id makes few tables.
function Search.New()
	return setmetatable({
		ids = {}, at = {}, texts = {}, weights = {},   -- ids[doc], at[id] = doc
		words = {}, list = {}, post = {}, bytes = {},   -- words[word] = w, list[w] = word, post[w] = occurrences (FIELDS)
		memo = {}, memoed = 0,                   -- [typed word] = its matches
		sets = {}, hits = {}, score = {}, found = {}, n = 0,
	}, Index)
end

function Index:Size() return #self.ids end
function Index:Ids() return self.ids end

-- `texts` isn't kept, so the caller can reuse it.
function Index:Add(id, texts)
	local doc = #self.ids + 1
	self.ids[doc], self.at[id] = id, doc
	local words, list, posts = self.words, self.list, self.post
	for f = 1, #texts do
		local entry = texts[f]
		local text = entry[1] or ""
		local column = self.texts[f]
		if not column then
			column = {}
			self.texts[f], self.weights[f] = column, {}
		end
		column[doc], self.weights[f][doc] = text, entry[2] or 1
		local first = 1
		-- Lowered word by word: strings that already exist cost no memory, a lowered copy of the text would.
		local s, e = find(text, BARE)
		while s do
			local word = lower(sub(text, s, e))
			s, e = find(text, BARE, e + 1)
			local w = words[word]
			if not w then
				w = #list + 1
				list[w], words[word], posts[w] = word, w, {}
			end
			local post = posts[w]
			post[#post + 1] = (doc * FIELDS + f) * 2 + first
			first = 0
		end
	end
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

-- The indexed words a typed word matches, by word number: q = score, at = byte offset of the match, len = its length.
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
	-- Look for typos only when nothing contains the word as typed.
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
	local weights = self.weights
	local most = 0
	for t = 1, want do
		for doc in pairs(best) do best[doc] = nil end
		for w, q in pairs(sets[t].q) do
			local post = self.post[w]
			for i = 1, #post do
				local at = post[i]
				local first = at % 2
				at = (at - first) / 2
				local f = at % FIELDS
				local doc = (at - f) / FIELDS
				local s = q * weights[f][doc]
				if first == 1 then s = s * RANK.FIRST end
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
	-- Keep the docs that matched the most words.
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

-- Moves a range's end to the end of its UTF-8 letter.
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
	local column = doc and self.texts[field]
	local text = column and column[doc]
	if not text then return out end
	local words, sets, n = self.words, self.sets, 0
	for from, word, to in gmatch(lower(text), WORD) do
		local w = words[word]
		to = to - 1
		local a, b
		for t = 1, #sets do
			local set = sets[t]
			if w and set.q[w] then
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
			b = Whole(text, b)
			-- Merge with the range before when at most one byte is between them.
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

-- Cuts at whole words and adds dots where text was removed.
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

-- Plain(text): the searchable form of a text and of a query. Lower case, apostrophes removed ("Sharptalon's" is
-- "sharptalons"), other punctuation turned into single spaces. Each step is skipped when it would change nothing, since
-- every gsub copies the text.
local function Marks(run) return find(run, "[^']") and " " or "" end   -- "" when the run is only apostrophes
local function Plain(text)
	text = lower(text)
	if find(text, "\226", 1, true) then
		text = gsub(text, "\226\128\153", "")                  -- curly apostrophe
		text = gsub(text, "\226[\128\129][\128-\191]", " ")    -- dashes, curly quotes, dots
	end
	if find(text, "\194", 1, true) then text = gsub(text, "\194[\128-\191]", " ") end
	if find(text, "[^%w\128-\255 ]") or find(text, "  ", 1, true) then
		text = gsub(text, "[^%w\128-\255]+", find(text, "'", 1, true) and Marks or " ")
	end
	if byte(text, 1) == 32 or byte(text, -1) == 32 then text = match(text, "^ ?(.-) ?$") end
	return text
end

-- Join(list, n): like table.concat, and overwrites `list`. In the client's Lua table.concat copies a long result again
-- and again as it grows. One `..` expression with many operands copies each piece once.
local WIDE = 128
local Cat   -- Cat(list, i): list[i] .. list[i + 1] .. ... .. list[i + WIDE - 1]
do
	local terms = { "local t, i = ... return t[i]" }
	for k = 1, WIDE - 1 do terms[k + 1] = " .. t[i + " .. k .. "]" end
	Cat = loadstring(concat(terms))
end
local function Join(list, n)
	while n > 1 do
		for i = n + 1, floor((n + WIDE - 1) / WIDE) * WIDE do list[i] = "" end
		local m = 0
		for i = 1, n, WIDE do
			m = m + 1
			list[m] = Cat(list, i)
		end
		for i = m + 1, n do list[i] = nil end
		n = m
	end
	return list[1] or ""
end

local Text = {}
Text.__index = Text

-- A sealed field:
--   str      one line per word, most used first: word, tab, rank (its line number), space, then the docs it's in,
--            separated by commas. Each doc is stored as the difference from the one before. A star after it means its text
--            begins with the word. The string starts and ends with a line break.
--   seq      one line per text: its words' ranks, separated by spaces. Equal texts share a line. nil for a field with a
--            source.
--   at       three bytes per doc: where its text begins in seq, 0 for none. Not packed.
--   lineAt   three bytes per rank: where its line begins in str. Not packed.
-- "fl" in this file is how a word matched a text: 2 for a whole word, plus 1 when it's the text's first word.
local WORDS = {
	DIGIT = 48, TAB = 9, LINE = 10, SPACE = 32, COMMA = 44, STAR = 42, EQUALS = 61,   -- character codes
	MOST = 2048,    -- words kept per text
	FLUSH = 255,    -- bytes per string.char call: a multiple of 3 that fits Lua's 512-byte buffer
	STEP = 5000,    -- work units per step of Seal. Writing a number costs 1
	WORD = 6,       -- extra units per word or text
	PLACE = 3,      -- units per word placed
	WRITTEN = 65536,   -- while sealing, the text of numbers below this is cached
	TAKE = 2000,    -- texts per step of Take
	PER_TEXT = 8,   -- Take writes this many lineAt entries for the cost of one text
	TOLD = 64,      -- how many source texts are cached in plain form
	LOOSE = 32,     -- the longest query searched in a raw source text. Longer ones use its plain form
	DOLLAR = 36, QUOTE = 39,
}

-- For the numbers packed into per-doc tables: mark = gen * STRIDE + terms matched (or LISTED), seen = tick * STRIDE +
-- field * 4 + fl, why = best field * STRIDE + the only field (0 when several), flags = ft * 4 + fl.
local STRIDE, LISTED = 4096, 4095

function Search.Text(fields)
	local self = setmetatable({
		names = {}, weights = {}, scores = {}, asked = {}, of = {},   -- by field number. of[name] = its number
		sources = {}, cleans = {},             -- by field number, or false
		told = {}, nTold = 0,                  -- [field][doc]: cached plain source texts, up to WORDS.TOLD
		lp = {}, sp = {}, wp = {}, mp = {}, marked = {}, nMarked = 0,   -- the query as patterns; see Patterns
		loose = false, strict = false, starts = false, marking = false,
		ids = {}, at = {},                     -- ids[doc], at[id] = doc
		parts = {},                            -- by field: working tables until it's sealed, then str, seq, at, lineAt
		mark = {}, score = {}, why = {}, whyBest = {}, out = {},   -- by doc: the last Find
		seen = {}, touched = {},                                   -- the current term: seen by doc, and the docs it matched
		flags = {}, ft = 0,                                        -- by doc: how the current word matched. ft: its number
		-- rankAt[rank] = ft when the last typed word begins that word, -ft when not. rankWhole: it's the whole word.
		rankAt = {}, rankWhole = {}, want = {}, pc = {}, ds = {}, lastB = {}, lastM = 0,
		hits = {}, cands = {}, gen = 0, tick = 0, n = 0,
		leadInto = { seen = {}, touched = {} },                    -- the longest word's matches; see STAGE
		docsA = {}, docsB = {},                -- the docs listed by the last Find, and by the running one
		job = { alone = {} },                  -- the running Find
		alone = {},                            -- by field: the count Text:Only returns
	}, Text)
	self.into = { seen = self.seen, touched = self.touched }
	for f, entry in ipairs(fields) do
		local w = entry[2] or 1
		local base = f * 4
		self.names[f], self.weights[f], self.asked[f], self.of[entry[1]] = entry[1], w, entry[3] == true, f
		self.scores[base], self.scores[base + 1] = RANK.BEGINS * w, RANK.BEGINS * RANK.FIRST * w
		self.scores[base + 2], self.scores[base + 3] = RANK.WHOLE * w, RANK.WHOLE * RANK.FIRST * w
		self.sources[f], self.cleans[f] = entry[4] or false, entry[5] or false
		self.parts[f] = { words = {}, wid = {}, occ = {}, count = {}, uses = {}, lastDoc = {}, flat = {}, nflat = 0,
			tdoc = {}, tstop = {}, ntext = 0, pieces = {}, stage = 0, next = 1, lines = 0, plains = {}, pdoc = {} }
	end
	return self
end

function Text:Size() return #self.ids end

-- A list of texts as one plain text.
local pieces = {}
local function Joined(list)
	local n = 0
	for _, text in ipairs(list) do
		local plain = text ~= "" and Plain(text) or ""
		if plain ~= "" then
			n = n + 1
			pieces[n] = plain
		end
	end
	local joined = n == 1 and pieces[1] or concat(pieces, " ", 1, n)
	for i = n, 1, -1 do pieces[i] = nil end
	return joined
end

-- Splits a plain text into word numbers and records which docs each word is in. Runs in Seal, not in Add.
local function Place(part, plain, doc)
	local wid, words, occ, count, uses, lastDoc, flat = part.wid, part.words, part.occ, part.count, part.uses,
		part.lastDoc, part.flat
	local n, place, pos, last = part.nflat, 0, 1, #plain
	while true do
		local stop = find(plain, " ", pos, true)
		local word = sub(plain, pos, (stop or last + 1) - 1)
		local w = wid[word]
		if not w then
			w = #words + 1
			words[w], wid[word], occ[w], count[w], uses[w] = word, w, {}, 0, 0
		end
		n = n + 1
		flat[n], uses[w] = w, uses[w] + 1
		if lastDoc[w] ~= doc then
			local c = count[w] + 1
			count[w], lastDoc[w], occ[w][c] = c, doc, doc * 2 + (place == 0 and 1 or 0)
		end
		place = place + 1
		if not stop or place == WORDS.MOST then break end
		pos = stop + 1
	end
	local t = part.ntext + 1
	part.nflat, part.ntext, part.tdoc[t], part.tstop[t] = n, t, doc, n
end

function Text:Add(id, texts)
	if self.closed then error("Shy.Search.Text: everything is added before the first Find", 2) end
	local doc = #self.ids + 1
	self.ids[doc], self.at[id] = id, doc
	for f, name in ipairs(self.names) do
		local text = texts[name]
		if text and text ~= "" then
			local plain = type(text) == "table" and Joined(text) or Plain(text)
			if plain ~= "" then
				local part = self.parts[f]
				local k = #part.plains + 1
				part.plains[k], part.pdoc[k] = plain, doc
			end
		end
	end
end

-- Sealing. The byte buffer `buf` collects bytes and Flush adds them to `sink` as a string.
local buf, bn, sink = {}, 0, nil
local char, unpack, format = string.char, unpack, string.format
local function Flush()
	if bn > 0 then
		sink[#sink + 1] = char(unpack(buf, 1, bn))
		bn = 0
	end
end
-- Writes a number from 0 to 16777215 as three bytes, highest first.
local function PutAt(v)
	local c = v % 256
	v = (v - c) / 256
	local b = v % 256
	buf[bn + 1], buf[bn + 2], buf[bn + 3] = (v - b) / 256, b, c
	bn = bn + 3
	if bn >= WORDS.FLUSH then Flush() end
end
-- Numbers as text, without and with a star. Cached while sealing.
local written, starred, items = {}, {}, {}
local function Num(v)
	local s = written[v]
	if not s then
		s = format("%d", v)
		if v < WORDS.WRITTEN then written[v] = s end
	end
	return s
end
local function Starred(v)
	local s = starred[v]
	if not s then
		s = Num(v) .. "*"
		if v < WORDS.WRITTEN then starred[v] = s end
	end
	return s
end

-- Errors on a negative or fractional number (with steps: on a list that isn't in ascending order).
function Search.Numbers(list, n, steps)
	local out, last = {}, 0
	for k = 1, n do
		local v = list[k]
		local put = steps and v - last or v
		if put < 0 or put % 1 ~= 0 then error("Shy.Search.Numbers: can't write " .. tostring(v), 2) end
		out[k] = format("%d", put)
		last = v
	end
	return concat(out, ",", 1, n)
end
function Search.ReadNumbers(text, into, steps)
	local n, last, at, len = 0, 0, 1, #text
	local DIGIT = WORDS.DIGIT
	while at <= len do
		local c = byte(text, at)
		if c >= DIGIT and c <= 57 then
			local v = c - DIGIT
			at = at + 1
			c = byte(text, at)
			while c and c >= DIGIT and c <= 57 do
				v = v * 10 + c - DIGIT
				at = at + 1
				c = byte(text, at)
			end
			if steps then
				v = v + last
				last = v
			end
			n = n + 1
			into[n] = v
		end
		at = at + 1
	end
	return n
end

-- Ranks a field's words by how often they're used, most first: rank[w] and order[rank] = w. A counting sort in two steps,
-- because table.sort orders ties differently between Lua versions.
local function Counted(part)
	local uses, n, most = part.uses, #part.words, 0
	for w = 1, n do
		if uses[w] > most then most = uses[w] end
	end
	local first = {}
	for u = 1, most do first[u] = 0 end
	for w = 1, n do first[uses[w]] = first[uses[w]] + 1 end
	part.first, part.most = first, most
end
local function ByUse(part)
	local uses, n, first = part.uses, #part.words, part.first
	local r = 1
	for u = part.most, 1, -1 do
		local c = first[u]
		first[u] = r
		r = r + c
	end
	part.first = nil
	local order, rank = {}, {}
	for w = 1, n do
		local u = uses[w]
		local at = first[u]
		first[u] = at + 1
		order[at], rank[w] = w, at
	end
	part.order, part.rank = order, rank
end

-- Adds a word's line of str to `pieces`. r: its rank. o, c: its occurrences and their count.
local function Record(pieces, word, r, o, c)
	local last = 0
	for i = 1, c do
		local v = o[i]
		local first = v % 2
		local doc = (v - first) / 2
		items[i] = first == 1 and Starred(doc - last) or Num(doc - last)
		last = doc
	end
	pieces[#pieces + 1] = "\n" .. word .. "\t" .. Num(r) .. " " .. concat(items, ",", 1, c)
end

-- Builds part.at. tdoc[t], at[t]: text t's doc and its place in seq, in order of docs.
local spotsSink = {}
local function Spots(part, tdoc, at, n)
	sink = spotsSink
	local doc = 0
	for t = 1, n do
		for _ = doc + 1, tdoc[t] - 1 do PutAt(0) end
		PutAt(at[t])
		doc = tdoc[t]
	end
	Flush()
	part.at = Join(sink, #sink)
	wipe(spotsSink)
	sink = nil
end

-- Fills the per-doc tables for 1..n, so a search never grows them as hash tables. step (1 to 5): fill only that one, to
-- spread the allocation over several frames. Returns true once all are filled.
local DENSE_FIELDS = { "mark", "score", "why", "seen", "flags" }
local function Dense(self, step)
	local n = #self.ids
	if self.sized == n then return true end
	if step then
		local t = self[DENSE_FIELDS[step]]
		for i = 1, n do t[i] = 0 end
		if step < #DENSE_FIELDS then return false end
		self.sized = n
		return true
	end
	self.sized = n
	local mark, score, why, seen, flags = self.mark, self.score, self.why, self.seen, self.flags
	for i = 1, n do
		mark[i], score[i], why[i], seen[i], flags[i] = 0, 0, 0, 0, 0
	end
	return true
end

-- Builds part.lineAt, up to `most` words per call (nil: all). Returns true when done.
local function Lines(part, most)
	sink = part.lineSink or {}
	local str, at = part.str, part.lineFrom or 2
	local len, full, n = #str, WORDS.FLUSH, 0
	-- PutAt is inlined here for speed.
	while at <= len do
		if most and n >= most then
			Flush()
			part.lineSink, part.lineFrom, sink = sink, at, nil
			return false
		end
		n = n + 1
		local c = at % 256
		local v = (at - c) / 256
		local b = v % 256
		buf[bn + 1], buf[bn + 2], buf[bn + 3] = (v - b) / 256, b, c
		bn = bn + 3
		if bn >= full then Flush() end
		at = find(str, "\n", at, true) + 1
	end
	Flush()
	part.lineAt = Join(sink, #sink)
	part.lineSink, part.lineFrom, sink = nil, nil, nil
	return true
end

-- Does up to `most` steps of sealing (nil: all). Returns true once every field is sealed. part.stage:
--   0 split the texts into words   1, 2 rank the words   3, 4 write and join str   5, 6 write and join seq
--   7 build at   8 skip seq, for a field with a source   9 build lineAt
-- With `most`, each stage ends the call, since any of them can be a full step's work.
local function Seal(self, most)
	self.closed = true
	local left = most and most * WORDS.STEP
	for f, part in ipairs(self.parts) do
		if part.words then
			if left and left <= 0 then return false end
			if part.stage == 0 then
				local plains, pdoc = part.plains, part.pdoc
				for t = part.next, #plains do
					if left and left <= 0 then
						part.next = t
						return false
					end
					local nflat = part.nflat
					Place(part, plains[t], pdoc[t])
					plains[t] = false
					left = left and left - WORDS.PLACE * (part.nflat - nflat) - WORDS.WORD
				end
				part.plains, part.pdoc, part.stage = nil, nil, 1
				if left then return false end
			end
			if part.stage == 1 then
				Counted(part)
				part.stage = 2
				if left then return false end
			end
			if part.stage == 2 then
				ByUse(part)
				part.stage, part.next = 3, 1
				if left then return false end
			end
			if part.stage == 3 then
				local words, occ, count, order, pieces = part.words, part.occ, part.count, part.order, part.pieces
				for r = part.next, #order do
					if left and left <= 0 then
						part.next = r
						return false
					end
					local w = order[r]
					Record(pieces, words[w], r, occ[w], count[w])
					left = left and left - count[w] - WORDS.WORD
					occ[w] = nil
				end
				pieces[#pieces + 1] = "\n"
				part.stage = 4
				if left then return false end
			end
			if part.stage == 4 then
				part.str = Join(part.pieces, #part.pieces)
				part.pieces, part.stage, part.next, part.textAt, part.len, part.kept = {}, 5, 1, {}, 0, {}
				if self.sources[f] then part.stage = 8 end
				if left then return false end
			end
			if part.stage == 5 then
				-- kept[ranks]: where that line already is in seq, so equal texts share it.
				local flat, rank, tstop, at, kept = part.flat, part.rank, part.tstop, part.textAt, part.kept
				for t = part.next, part.ntext do
					if left and left <= 0 then
						part.next = t
						return false
					end
					local from, m = t > 1 and tstop[t - 1] + 1 or 1, 0
					for k = from, tstop[t] do
						m = m + 1
						items[m] = Num(rank[flat[k]])
					end
					local ranks = concat(items, " ", 1, m)
					local where = kept[ranks]
					if not where then
						local pieces = part.pieces
						local n = #pieces
						where = part.len + 1
						kept[ranks], part.len, part.lines = where, part.len + #ranks + 1, part.lines + 1
						pieces[n + 1], pieces[n + 2] = ranks, "\n"
					end
					at[t] = where
					left = left and left - (tstop[t] - from + 1) - WORDS.WORD
				end
				part.stage = 6
				if left then return false end
			end
			if part.stage == 6 then
				part.seq = Join(part.pieces, #part.pieces)
				part.pieces, part.kept, part.stage = nil, nil, 7
				if left then return false end
			end
			if part.stage == 7 then
				Spots(part, part.tdoc, part.textAt, part.ntext)
				part.stage = 9
				if left then return false end
			end
			if part.stage == 9 and not Lines(part, left and left / WORDS.PLACE) then return false end
			part.words, part.wid, part.occ, part.count, part.uses, part.lastDoc, part.flat = nil, nil, nil, nil, nil, nil, nil
			part.tdoc, part.tstop, part.order, part.rank, part.pieces, part.kept, part.len = nil, nil, nil, nil, nil, nil, nil
			part.stage, part.next, part.ntext, part.nflat, part.textAt, part.most = nil, nil, nil, nil, nil, nil
			if left then return false end
		end
	end
	if not self.denseAt then
		wipe(written)
		wipe(starred)
		wipe(items)
	end
	if most then
		local step = (self.denseAt or 0) + 1
		if not Dense(self, step) then
			self.denseAt = step
			return false
		end
		self.denseAt = nil
	else
		Dense(self)
		self.denseAt = nil
	end
	self.sealed = true
	return true
end

function Text:Seal(most) return self.sealed or Seal(self, most) end

-- The version of Pack's format. Raise it when the format changes.
Search.PACKED = 6

-- Where a doc's text begins in part.seq, or nil.
local function TextOf(part, doc)
	local a, b, c = byte(part.at, 3 * doc - 2, 3 * doc)
	if not c then return nil end
	local v = (a * 256 + b) * 256 + c
	return v > 0 and v or nil
end

-- part.at as text, for Pack: each doc with a text in this field, as the difference from the one before. "=n" is added
-- when the text is on line n of seq, which an earlier doc already used; otherwise it's on the next new line.
local function Texts(part, things)
	local out, n, lineOf, lines, last = {}, 0, {}, 0, 0
	for doc = 1, things do
		local at = TextOf(part, doc)
		if at then
			local line = lineOf[at]
			n = n + 1
			if line then
				out[n] = format("%d=%d", doc - last, line)
			else
				lines = lines + 1
				lineOf[at] = lines
				out[n] = format("%d", doc - last)
			end
			last = doc
		end
	end
	return concat(out, ",", 1, n)
end

function Text:Pack()
	Seal(self)
	local packed = { ids = Search.Numbers(self.ids, #self.ids, true), parts = {} }
	for f, part in ipairs(self.parts) do
		packed.parts[f] = { str = part.str, seq = part.seq, texts = part.seq and Texts(part, #self.ids) }
	end
	return packed
end

-- Fills one field from packed data, up to `most` texts per call (nil: all). Returns true when done. part.tStage: 1 read
-- `texts`, 2 build at, 3 build lineAt. The lists below belong to the field being read.
local starts, tdoc, tat = {}, {}, {}
local function TakePart(part, from, most)
	if part.tStage == 3 then
		if not Lines(part, most and most * WORDS.PER_TEXT) then return false end
		part.tStage = nil
		return true
	end
	if part.tStage == 2 then
		Spots(part, tdoc, tat, part.tN)
		part.tStage, part.tAt, part.tDoc, part.tLine, part.tN = 3, nil, nil, nil, nil
		return false
	end
	local texts, seq = from.texts, from.seq
	-- A field with a source has no seq.
	if not seq then
		part.str = from.str
		return true
	end
	local n, at, doc, lines, line = part.tN or 0, part.tAt or 1, part.tDoc or 0, part.lines or 0, part.tLine or 1
	local len, stop = #texts, most and n + most
	local DIGIT, NINE = WORDS.DIGIT, WORDS.DIGIT + 9
	while at <= len do
		if stop and n >= stop then
			part.tStage, part.tAt, part.tDoc, part.lines, part.tLine, part.tN = 1, at, doc, lines, line, n
			return false
		end
		local v, c = 0, byte(texts, at)
		-- Needs the check against "9", because "=" is a higher character code.
		while c and c >= DIGIT and c <= NINE do
			v = v * 10 + c - DIGIT
			at = at + 1
			c = byte(texts, at)
		end
		at = at + 1
		local where
		if c == WORDS.EQUALS then
			local was = 0
			c = byte(texts, at)
			while c and c >= DIGIT and c <= NINE do
				was = was * 10 + c - DIGIT
				at = at + 1
				c = byte(texts, at)
			end
			at = at + 1
			where = starts[was]
		else
			lines = lines + 1
			starts[lines], where = line, line
			line = find(seq, "\n", line, true) + 1
		end
		doc, n = doc + v, n + 1
		tdoc[n], tat[n] = doc, where
	end
	part.str, part.seq, part.lines = from.str, seq, lines
	if most then
		part.tStage, part.tN = 2, n
		return false
	end
	Spots(part, tdoc, tat, n)
	Lines(part)
	part.tStage, part.tAt, part.tDoc, part.tLine, part.tN = nil, nil, nil, nil, nil
	return true
end

function Text:Take(packed, most)
	if self.sealed then return true end
	local f = self.taking
	if not f then
		self.closed = true
		local ids, at = self.ids, self.at
		for doc = 1, Search.ReadNumbers(packed.ids, ids, true) do at[ids[doc]] = doc end
		for _, part in ipairs(self.parts) do
			for key in pairs(part) do part[key] = nil end
		end
		f = 1
		if most then
			self.taking = f
			return false
		end
	end
	while f <= #self.parts do
		local done = TakePart(self.parts[f], packed.parts[f], most and WORDS.TAKE)
		if done then
			f = f + 1
			self.taking = f
		end
		if most then return false end
	end
	if not self.denseAt then
		wipe(starts)
		wipe(tdoc)
		wipe(tat)
	end
	if most then
		local step = (self.denseAt or 0) + 1
		if not Dense(self, step) then
			self.denseAt = step
			return false
		end
		self.denseAt = nil
	else
		Dense(self)
		self.denseAt = nil
	end
	self.taking = nil
	self.sealed = true
	return true
end

-- Reads the number at `at`. Returns it and the position after the character that ends it.
local function Read(str, at)
	local v, c = 0, byte(str, at)
	while c >= WORDS.DIGIT do
		v = v * 10 + c - WORDS.DIGIT
		at = at + 1
		c = byte(str, at)
	end
	return v, at + 1
end

-- Looks for the typed words (self.needle) in a plain text, at the start of a word. Returns fl (see WORDS), or nil.
local function FitsIn(plain, needle)
	local at, fl = 1, nil
	while true do
		local a, b = find(plain, needle, at, true)
		if not a then return fl end
		if a == 1 or byte(plain, a - 1) == WORDS.SPACE then
			fl = fl or 0
			local c = byte(plain, b + 1)
			if (not c or c == WORDS.SPACE) and fl < 2 then fl = fl + 2 end
			if a == 1 and fl % 2 == 0 then fl = fl + 1 end
			if fl == 3 then return fl end
		end
		at = a + 1
	end
end

-- Searching a source's raw text. Making a text plain copies it, so the typed words are first looked for in the raw text
-- with Lua patterns. Only when that can't give a sure answer is the plain form made. A "mark" is a "$" and the letter
-- after it, which the plain form doesn't have.
--
-- Patterns(self, needle) builds them from the typed words:
--   self.loose     every place that could match; quotes and bytes over 127 may be inside a word. false: don't search the
--                  raw text (the query is too long or has bytes over 127)
--   self.strict    anchored at such a place: matches exactly as typed, with only punctuation between words
--   self.marked    patterns for words with one or two marks between them. nMarked: how many; -1: too many words
--   self.starts, self.marking   loose at the start of a word, and right after a mark
-- The patterns list letters instead of using %w, which depends on the computer's locale for bytes over 127.
local RAW = {
	GAP = "[\128-\255'%$]*",                    -- allowed inside a word
	STRICT = "[^0-9A-Za-z\128-\255'%$]+",       -- punctuation between words
	SEPS = { "[^0-9A-Za-z]+", "[^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*",
		"[^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*" },   -- between words: no mark, one, two
	FIRST = "[0-9A-Za-z\128-\255'%$]",          -- the first character of a text's first word
	START = "%f[0-9A-Za-z]",                    -- the start of a word
	MARK = "%$[A-Za-z]()",                      -- a mark, capturing the position after it
	MARKED = 2,                                 -- the most gaps between words that `marked` covers
}
local function Patterns(self, needle)
	local m, words, strict, piece, n, p = #needle, self.lp, self.sp, self.wp, 0, 0
	self.loose, self.strict, self.nMarked = false, false, 0
	if m > WORDS.LOOSE then return end
	for i = 1, m + 1 do
		local c = byte(needle, i)
		if not c or c == WORDS.SPACE then
			n = n + 1
			words[n], strict[n] = concat(piece, RAW.GAP, 1, p), concat(piece, "", 1, p)
			p = 0
		elseif c >= 128 then
			return
		else
			p = p + 1
			piece[p] = c >= 97 and c <= 122 and "[" .. char(c - 32, c) .. "]" or char(c)
		end
	end
	self.loose, self.strict = concat(words, RAW.SEPS[1], 1, n), "^" .. concat(strict, RAW.STRICT, 1, n)
	self.starts, self.marking = RAW.START .. self.loose, RAW.MARK .. self.loose
	local slots = n - 1
	if slots > RAW.MARKED then
		self.nMarked = -1
	elseif slots > 0 then
		-- Every combination of separators except "no mark" everywhere. `code` is the combination in base 3.
		local marked, parts = self.marked, self.mp
		for code = 1, 3 ^ slots - 1 do
			local x, q = code, 0
			for j = 1, n do
				q = q + 1
				parts[q] = words[j]
				if j < n then
					local d = x % 3
					x = (x - d) / 3
					q = q + 1
					parts[q] = RAW.SEPS[d + 1]
				end
			end
			marked[code] = concat(parts, "", 1, q)
		end
		self.nMarked = 3 ^ slots - 1
	end
end

-- KIND[byte]: DIGIT, LETTER, UNSURE (an apostrophe, "$" or a byte over 127), or 0 for punctuation and spaces.
local KIND = { DIGIT = 1, LETTER = 2, UNSURE = 3 }
for c = 0, 255 do
	KIND[c] = (c >= 48 and c <= 57 and KIND.DIGIT) or (((c >= 65 and c <= 90) or (c >= 97 and c <= 122)) and KIND.LETTER)
		or ((c == WORDS.QUOTE or c == WORDS.DOLLAR or c >= 128) and KIND.UNSURE) or 0
end

-- Where a raw text's first word begins, skipping marks.
local function First(raw)
	local q = find(raw, RAW.FIRST)
	while q and byte(raw, q) == WORDS.DOLLAR do
		q = find(raw, RAW.FIRST, KIND[byte(raw, q + 1)] == KIND.LETTER and q + 2 or q + 1)
	end
	return q
end

-- Checks one possible match at s in a raw text. fl: the flags found so far. q: where the first word begins, nil until
-- it's needed. Returns both updated, or false when it can't be sure.
local function Hit(self, raw, s, fl, q)
	local LETTER, UNSURE = KIND.LETTER, KIND.UNSURE
	-- A word begins at the start of the text, or after punctuation or a mark.
	local p = s > 1 and byte(raw, s - 1) or nil
	local kind = KIND[p]
	if p == WORDS.DOLLAR then
		if KIND[byte(raw, s)] == LETTER then return fl, q end
	elseif kind == LETTER or kind == KIND.DIGIT then
		if not (kind == LETTER and s > 2 and byte(raw, s - 2) == WORDS.DOLLAR) then return fl, q end
		local before = s > 3 and KIND[byte(raw, s - 3)]
		if before and before ~= 0 then return false end
	elseif kind == UNSURE then
		return false
	end
	local _, e = find(raw, self.strict, s)
	if not e then return false end
	fl = fl or 0
	-- A whole word ends at the end of the text or before punctuation, with or without a mark in between.
	local after = byte(raw, e + 1)
	if after == WORDS.DOLLAR and KIND[byte(raw, e + 2)] == LETTER then after = byte(raw, e + 3) end
	kind = KIND[after]
	if not kind or kind == 0 then
		if fl < 2 then fl = fl + 2 end
	elseif kind == UNSURE then
		return false
	end
	if fl % 2 == 0 then
		q = q or First(raw)
		kind = KIND[byte(raw, q)]
		if q == s then
			fl = fl + 1
		elseif kind ~= LETTER and kind ~= KIND.DIGIT then
			return false
		end
	end
	return fl, q
end

-- Looks for the typed words in a raw text. Returns what FitsIn returns for its plain form, or false when it can't be sure
-- (an apostrophe, a mark or a byte over 127 next to a match). Then the caller uses the plain form.
local function FitsRaw(self, raw)
	local loose = self.loose
	if not loose then return false end
	local marks = find(raw, "$", 1, true)
	local nm = self.nMarked
	if nm ~= 0 and marks then
		if nm < 0 then return false end
		local marked = self.marked
		for j = 1, nm do
			if find(raw, marked[j]) then return false end
		end
	end
	local at, fl, q = 1, nil, nil
	while true do
		local s = find(raw, self.starts, at)
		if not s then break end
		fl, q = Hit(self, raw, s, fl, q)
		if fl == false or fl == 3 then return fl end
		at = s + 1
	end
	if not marks then return fl end
	at = 1
	while true do
		local _, _, s = find(raw, self.marking, at)
		if not s then return fl end
		fl, q = Hit(self, raw, s, fl, q)
		if fl == false or fl == 3 then return fl end
		at = s
	end
end

-- True when the word with rank r begins with the last typed word (self.lastB: its bytes, self.lastM: how many). Caches the
-- answer for this ft in rankAt and rankWhole.
local function Starts(self, part, r, ft)
	local rankAt = self.rankAt
	local was = rankAt[r]
	if was == ft then return true end
	if was == -ft then return false end
	local a, b, c = byte(part.lineAt, 3 * r - 2, 3 * r)
	local at, s, lb, m = (a * 256 + b) * 256 + c - 1, part.str, self.lastB, self.lastM
	for i = 1, m do
		if byte(s, at + i) ~= lb[i] then
			rankAt[r] = -ft
			return false
		end
	end
	rankAt[r], self.rankWhole[r] = ft, byte(s, at + m + 1) == WORDS.TAB
	return true
end

-- Looks for the k typed words next to each other in a doc's text. Returns fl (see WORDS), or nil. All but the last must be
-- whole words. self.near: their ranks as written in seq, with a space after each.
local function Fits(self, f, part, doc, k, ft)
	local source = self.sources[f]
	if source then
		-- Plain forms are cached, since the next letter typed searches the same texts.
		local told = self.told[f]
		if not told then
			told = {}
			self.told[f] = told
		end
		local plain = told[doc]
		if plain == nil then
			local raw, clean = source(self.ids[doc]), self.cleans[f]
			if not raw or raw == "" then return nil end
			local fl = FitsRaw(self, raw)
			if fl ~= false then return fl end
			if clean then raw = clean(raw) end
			plain = raw and raw ~= "" and Plain(raw) or false
			if self.nTold >= WORDS.TOLD then
				for _, each in pairs(self.told) do wipe(each) end
				self.nTold = 0
			end
			told[doc], self.nTold = plain, self.nTold + 1
		end
		return plain and plain ~= "" and FitsIn(plain, self.needle) or nil
	end
	local at = TextOf(part, doc)
	if not at then return nil end
	local s, rankAt, rankWhole, DIGIT = part.seq, self.rankAt, self.rankWhole, WORDS.DIGIT
	local fl
	if k == 1 then
		local c, p = byte(s, at), 1
		while true do
			local r = 0
			while c >= DIGIT do
				r = r * 10 + c - DIGIT
				at = at + 1
				c = byte(s, at)
			end
			local was = rankAt[r]
			if was == ft or (was ~= -ft and Starts(self, part, r, ft)) then
				fl = fl or 0
				if rankWhole[r] and fl < 2 then fl = fl + 2 end
				if p == 1 and fl % 2 == 0 then fl = fl + 1 end
				if fl == 3 then return fl end
			end
			if c == WORDS.LINE then return fl end
			at, p = at + 1, p + 1
			c = byte(s, at)
		end
	end
	local near, seek, from = self.near, self.seek, at
	while true do
		local _, b = find(s, seek, from)
		if not b then return fl end
		local a = b - #near + 1
		if a == at or byte(s, a - 1) == WORDS.SPACE then
			local r, x = 0, b + 1
			local c = byte(s, x)
			while c >= DIGIT do
				r = r * 10 + c - DIGIT
				x = x + 1
				c = byte(s, x)
			end
			if Starts(self, part, r, ft) then
				fl = fl or 0
				if rankWhole[r] and fl < 2 then fl = fl + 2 end
				if a == at and fl % 2 == 0 then fl = fl + 1 end
				if fl == 3 then return fl end
			end
		end
		from = a + 1
	end
end

-- Records a match (code = field * 4 + fl) if it's the doc's best for this term. Returns how many docs the term matched.
local function Found(into, scores, doc, code, tickBase, n)
	local seen = into.seen
	local was = seen[doc]
	if not was or was < tickBase then
		seen[doc] = tickBase + code
		n = n + 1
		into.touched[n] = doc
	elseif scores[code] > scores[was - tickBase] then
		seen[doc] = tickBase + code
	end
	return n
end


-- CHECK: how many docs to read between looks at the clock. READ: how many docs reading one text counts as. FEW: with this
-- many candidates or fewer, their texts are searched one by one. The rest are estimated costs in instructions, for
-- choosing between reading texts and reading a word's doc list. TEXT: finding a text. LETTER: each letter of it. LIST:
-- each letter of a doc list. TOLD: searching a raw source text.
local TURN = { CHECK = 64, READ = 8, FEW = 64, TEXT = 150, LETTER = 14, LIST = 40, TOLD = 300 }
local PREPARING = "preparing"
local ENDLESS = math.huge

-- How many docs until the first look at the clock. Never when there's no time limit.
local function Leash(job)
	return job.till == ENDLESS and ENDLESS or TURN.CHECK
end

-- Saves Prepare's locals in the job so it can continue next time. Returns false.
local function Held(job, stage, rarest, size, pos, nd, lastSize, i, at, doc, n)
	job.pStage, job.pRarest, job.pSize, job.pPos, job.pNd, job.pLast = stage, rarest, size, pos, nd, lastSize
	job.pI, job.pAt, job.pDoc, job.pN = i, at, doc, n
	return false
end
-- Gets ready to search texts for the typed words `list`: sets self.near, self.seek and the query patterns, and picks the
-- docs to search. Those are `cands` when given, else the docs of the rarest whole word or of every word the last one
-- begins, whichever are fewer.
--   again: continue after a false.   told: the field has a source.
--   limit: stop measuring doc lists past this many letters.
-- Returns the docs, their count and the letters measured. nil: nothing can match. false: out of time.
local function Prepare(self, job, str, list, ft, cands, nc, again, told, limit)
	local k, ds, pc = #list, self.ds, self.pc
	local stage, rarest, size, pos, nd, lastSize, i, at, doc, n
	if not again then
		local last, lb = list[k], self.lastB
		for j = 1, #last do lb[j] = byte(last, j) end
		self.lastM = #last
	end
	if again then
		stage, rarest, size, pos, nd, lastSize = job.pStage, job.pRarest, job.pSize, job.pPos, job.pNd, job.pLast
		i, at, doc, n = job.pI, job.pAt, job.pDoc, job.pN
	elseif told and cands and not limit then
		-- The source texts will be searched, so only check that the field has these words at all.
		self.needle = concat(list, " ", 1, k)
		Patterns(self, self.needle)
		for j = 1, k - 1 do
			if not find(str, "\n" .. list[j] .. "\t", 1, true) then return nil end
		end
		if not find(str, "\n" .. list[k], 1, true) then return nil end
		return cands, nc
	else
		if told then
			self.needle = concat(list, " ", 1, k)
			Patterns(self, self.needle)
		end
		local want = self.want
		for j = 1, k - 1 do
			local a = find(str, "\n" .. list[j] .. "\t", 1, true)
			if not a then return nil end
			local from
			want[j], from = Read(str, a + #list[j] + 2)
			-- A doc list's length in letters stands in for how many docs it has.
			local stop = find(str, "\n", from, true)
			if not size or stop - from < size then rarest, size = from, stop - from end
		end
		if k > 1 then
			self.near = concat(want, " ", 1, k - 1) .. " "
			self.seek = "^[^\n]-" .. self.near
		end
		stage, pos, nd, lastSize = 1, 1, 0, 0
	end
	local till, left = job.till, Leash(job)
	if stage == 1 then
		-- Stage 1: find the doc list of each word the last typed word begins (ds) and add up their lengths. Stop early
		-- once they're longer than the rarest whole word's or `limit`. With cands and no limit one word is enough.
		local line, enough = "\n" .. list[k], size or limit
		while true do
			left = left - 1
			if left <= 0 then
				if debugprofilestop() > till then return Held(job, 1, rarest, size, pos, nd, lastSize) end
				left = TURN.CHECK
			end
			local a = find(str, line, pos, true)
			if not a then break end
			local b = a + #line
			local _
			_, pos = Read(str, (byte(str, b) == WORDS.TAB and b or find(str, "\t", b, true)) + 1)
			nd = nd + 1
			ds[nd] = pos
			lastSize = lastSize + find(str, "\n", pos, true) - pos
			if (cands and not limit) or (enough and lastSize >= enough) then break end
		end
		if nd == 0 then return nil end
		if cands then return cands, nc, lastSize end
		if size and size <= lastSize then ds[1], nd = rarest, 1 end
		stage, i, at, doc, n = 2, 1, ds[1], 0, 0
	end
	-- Stage 2: read the docs from those lists into pc.
	local DIGIT, LINE, STAR, COMMA = WORDS.DIGIT, WORDS.LINE, WORDS.STAR, WORDS.COMMA
	while i <= nd do
		local c = byte(str, at)
		if c == LINE then
			i, doc = i + 1, 0
			at = ds[i]
		else
			left = left - 1
			if left <= 0 then
				if debugprofilestop() > till then return Held(job, 2, rarest, size, pos, nd, lastSize, i, at, doc, n) end
				left = TURN.CHECK
			end
			local v = 0
			while c >= DIGIT do
				v = v * 10 + c - DIGIT
				at = at + 1
				c = byte(str, at)
			end
			if c == STAR then
				at = at + 1
				c = byte(str, at)
			end
			if c == COMMA then at = at + 1 end
			doc = doc + v
			n = n + 1
			pc[n] = doc
		end
	end
	return pc, n
end

-- Searches one term in every field and writes each doc's best match to `into` (seen, touched). Returns how many docs
-- matched, or nil when out of time; the job then holds where to continue.
-- There are two ways to search. A single word is looked up in str, and the doc lists of the words it begins are read. A
-- phrase, or a word when few candidates are left, is searched in each candidate's text instead (Prepare, Fits).
-- job.need: only count docs that matched this many earlier terms.
-- job.pos, when continuing: true in the candidates' texts, PREPARING in Prepare, a number in str.
local function Scan(self, term, tick, job, into)
	local seen, touched, n, scores = into.seen, into.touched, job.n, self.scores
	local flags = self.flags
	local need, mark = job.need, self.mark
	local wantMark = need and (job.gen * STRIDE + need)
	local tickBase = tick * STRIDE
	local only = term.field and self.of[term.field]
	local parts, alts, till, left = self.parts, term.alts, job.till, Leash(job)
	local fromF, fromI = job.f, job.i
	local DIGIT, LINE, STAR, COMMA = WORDS.DIGIT, WORDS.LINE, WORDS.STAR, WORDS.COMMA
	for f = fromF, #parts do
		local part = parts[f]
		local str = part.str
		if str ~= "" and (only == f or (not only and not self.asked[f])) then
			local fieldBase = f * 4
			local most = scores[fieldBase + 3]
			for i = f == fromF and fromI or 1, #alts do
				local list = term.words[i]
				-- check: search the candidates' texts. c: the next candidate.
				local told = self.sources[f] ~= false
				local alone = not list[2] and (job.inside or job.among)
				local check = job.pos == true or job.pos == PREPARING
					or (job.pos == nil and (list[2] ~= nil or job.inside or alone))
				local cands, nc, c, ft = nil, 0, 1, nil
				if check then
					if job.pos == true then
						cands, nc, c, ft, job.pos = job.cands, job.cn, job.c, job.ft, nil
					else
						local again = job.pos == PREPARING
						if again then
							ft = job.ft
						else
							ft = self.ft + 1
							self.ft = ft
						end
						job.pos = nil
						local letters, limit = nil, nil
						-- For a single word: the doc list length at which reading the texts becomes cheaper.
						if alone and told then
							limit = job.nc * TURN.TOLD / TURN.LIST
						elseif alone then
							part.avg = part.avg or #part.seq / math.max(1, part.lines)
							limit = job.nc * (TURN.TEXT + TURN.LETTER * part.avg) / TURN.LIST
						end
						cands, nc, letters = Prepare(self, job, str, list, ft, (job.inside or alone) and job.list, job.nc,
							again, told, limit)
						if cands == false then
							job.f, job.i, job.pos, job.ft, job.n = f, i, PREPARING, ft, n
							return nil
						end
						if cands and alone then check = letters > limit end
					end
				end
				if check then
					local k = #list
					while cands and c <= nc do
						left = left - 1
						if left <= 0 then
							if debugprofilestop() > till then
								job.f, job.i, job.pos, job.cands, job.cn, job.c, job.ft, job.n = f, i, true, cands, nc, c, ft, n
								return nil
							end
							left = TURN.CHECK
						end
						local doc = cands[c]
						-- Skip a doc that already matched as well as this field could.
						local wasSeen = seen[doc]
						if (not wantMark or mark[doc] == wantMark)
							and not (wasSeen and wasSeen >= tickBase and scores[wasSeen - tickBase] >= most) then
							left = left - TURN.READ
							local fl = Fits(self, f, part, doc, k, ft)
							if fl then
								n = Found(into, scores, doc, fieldBase + fl, tickBase, n)
							end
						end
						c = c + 1
					end
				else
					local line = term.lines[i]
					local size = #line
					-- at: the position in a word's doc list, nil between words. doc: the last doc read. whole: this word is
					-- exactly the typed one.
					local pos, at, doc, whole, ft = 1, nil, 0, false, nil
					if job.pos then
						pos, at, doc, whole, ft, job.pos = job.pos, job.inAt, job.doc, job.whole, job.ft, nil
					else
						ft = self.ft + 1
						self.ft = ft
					end
					local flagBase = ft * 4
					while true do
						left = left - 1
						if left <= 0 then
							if debugprofilestop() > till then
								job.f, job.i, job.pos, job.inAt, job.doc, job.whole, job.ft, job.n = f, i, pos, at, doc, whole, ft, n
								return nil
							end
							left = TURN.CHECK
						end
						if not at then
							local a = find(str, line, pos, true)
							if not a then break end
							local b = a + size
							whole = byte(str, b) == 9
							at = (whole and b or find(str, "\t", b, true)) + 1
							-- Skip its rank.
							while byte(str, at) >= DIGIT do at = at + 1 end
							at, doc = at + 1, 0
						end
						local c = byte(str, at)
						if c == LINE then
							pos, at = at, nil
						else
							local v, first = 0, 0
							while c >= DIGIT do
								v = v * 10 + c - DIGIT
								at = at + 1
								c = byte(str, at)
							end
							if c == STAR then
								first = 1
								at = at + 1
								c = byte(str, at)
							end
							if c == COMMA then at = at + 1 end
							doc = doc + v
							local prev = flags[doc]
							local fresh = prev < flagBase
							local had = fresh and 0 or prev - flagBase
							local fl = had
							if whole and fl < 2 then fl = fl + 2 end
							if first == 1 and fl % 2 == 0 then fl = fl + 1 end
							if (fresh or fl ~= had) and (not wantMark or mark[doc] == wantMark) then
								flags[doc] = flagBase + fl
								local code = fieldBase + fl
								local was = seen[doc]
								if not was or was < tickBase then
									seen[doc] = tickBase + code
									n = n + 1
									touched[n] = doc
								elseif scores[code] > scores[was - tickBase] then
									seen[doc] = tickBase + code
								end
							end
						end
					end
				end
			end
		end
	end
	return n
end

-- True when the term has words to search, and its field (if it names one) is in this index.
local function Asks(self, term)
	return term.alts[1] ~= nil and (not term.field or self.of[term.field] ~= nil)
end

-- Results are sorted as plain numbers, which is much faster than a comparison function. Each number packs the score (in
-- hundredths), the rank and the doc. An index with SPAN docs or more uses the comparison function (Ranked).
local PACK = { SPAN = 16384, SCORES = 16777216 }   -- SPAN: the limit for docs and ranks. SCORES: for hundredths of a score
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

-- The stages of a Find. Each can stop and continue; self.job holds its progress.
--   LEAD   search the longest term first, since it likely matches the fewest docs
--   TERM   take the next term, in the order typed
--   SCAN   search it, only in the docs that matched so far when they're under an eighth of the index
--   ADD    add up the scores and keep the docs that matched every term so far (cands)
--   NOT    take the next excluded term
--   OUT    search it and mark the docs it matched
--   LIST   list the docs that are left and pass keep()
--   PACK   turn each into a number to sort by
--   ORDER  sort, and turn the numbers back into ids
local STAGE = { LEAD = 1, TERM = 2, SCAN = 3, ADD = 4, NOT = 5, OUT = 6, LIST = 7, PACK = 8, ORDER = 9 }

-- Resets the job for a Scan. inside: allow searching only the current candidates' texts. need: see Scan.
local function Begin(self, job, inside, need)
	self.tick = self.tick + 1
	job.tick, job.f, job.i, job.n, job.pos, job.need = self.tick, 1, 1, 0, nil, need
	job.inside = inside and job.narrow and job.nc <= job.few and job.nc <= TURN.FEW
	job.among = inside and job.narrow and job.nc <= job.few
end

local function Look(self, job, term, into)
	return Scan(self, term, job.tick, job, into)
end

-- STEP[stage](self, job): returns true when the stage is done and job.stage is the next one, false when out of time.
local STEP = {}
STEP[STAGE.LEAD] = function(self, job)
	local lead = self.leadInto
	local n = Look(self, job, job.lead, lead)
	if not n then return false end
	local docs = lead.touched
	for i = #docs, n + 1, -1 do docs[i] = nil end
	if n <= job.few then sort(docs) end
	job.leadN, job.leadTick, job.list, job.nc, job.narrow, job.stage = n, job.tick, docs, n, true, STAGE.TERM
	return true
end
STEP[STAGE.TERM] = function(self, job)
	local terms = job.query.terms
	for t = job.t + 1, #terms do
		local term = terms[t]
		if not term.neg and Asks(self, term) then
			job.t, job.term, job.positive, job.at, job.kept = t, term, job.positive + 1, 1, 0
			if term == job.lead then
				local lead = self.leadInto
				job.found, job.docs, job.seens, job.scanBase = job.leadN, lead.touched, lead.seen, job.leadTick * STRIDE
				job.stage = STAGE.ADD
			else
				Begin(self, job, true, job.positive > 1 and job.positive - 1 or nil)
				job.stage = STAGE.SCAN
			end
			return true
		end
	end
	job.t, job.stage = 0, STAGE.NOT
	return true
end
STEP[STAGE.SCAN] = function(self, job)
	local n = Look(self, job, job.term, self.into)
	if not n then return false end
	job.found, job.docs, job.seens, job.scanBase, job.stage = n, self.touched, self.seen, job.tick * STRIDE, STAGE.ADD
	return true
end
STEP[STAGE.ADD] = function(self, job)
	local mark, score, why, whyBest, cands, scores = self.mark, self.score, self.why, self.whyBest, self.cands, self.scores
	local docs, seens, scanBase = job.docs, job.seens, job.scanBase
	local genBase, positive, kept = job.gen * STRIDE, job.positive, job.kept
	local wantMark, nextMark = genBase + positive - 1, genBase + positive
	local left, till = Leash(job), job.till
	for i = job.at, job.found do
		left = left - 1
		if left == 0 then
			if debugprofilestop() > till then
				job.at, job.kept = i, kept
				return false
			end
			left = TURN.CHECK
		end
		local doc = docs[i]
		if positive == 1 then
			local code = seens[doc] - scanBase
			local b, f = scores[code], (code - code % 4) / 4
			mark[doc], score[doc], why[doc] = nextMark, b, f * STRIDE + f
			kept = kept + 1
			cands[kept] = doc
		elseif mark[doc] == wantMark then
			local code = seens[doc] - scanBase
			local b, f = scores[code], (code - code % 4) / 4
			local prev = score[doc]
			local wb = positive == 2 and prev or whyBest[doc]
			local w = why[doc]
			local oneF = w % STRIDE
			local whyF = (w - oneF) / STRIDE
			if b > wb then whyF, wb = f, b end
			whyBest[doc] = wb
			-- 0: the terms matched best in different fields.
			if f ~= oneF then oneF = 0 end
			mark[doc], score[doc], why[doc] = nextMark, prev + b, whyF * STRIDE + oneF
			kept = kept + 1
			cands[kept] = doc
		end
	end
	for i = #cands, kept + 1, -1 do cands[i] = nil end
	if kept <= job.few then sort(cands) end
	job.list, job.nc, job.narrow, job.stage = cands, kept, true, STAGE.TERM
	return true
end
STEP[STAGE.NOT] = function(self, job)
	local terms = job.query.terms
	for t = job.t + 1, #terms do
		local term = terms[t]
		if term.neg and Asks(self, term) then
			job.t, job.term, job.found = t, term, nil
			Begin(self, job)
			job.stage = STAGE.OUT
			return true
		end
	end
	local alone = job.alone
	for f = 1, #self.names do alone[f] = 0 end
	job.at, job.n, job.stage = 1, 0, STAGE.LIST
	return true
end
STEP[STAGE.OUT] = function(self, job)
	if not job.found then
		local n = Scan(self, job.term, job.tick, job, self.into)
		if not n then return false end
		job.found, job.at = n, 1
	end
	local out, touched, gen = self.out, self.touched, job.gen
	local left, till = Leash(job), job.till
	for i = job.at, job.found do
		left = left - 1
		if left == 0 then
			if debugprofilestop() > till then
				job.at = i
				return false
			end
			left = TURN.CHECK
		end
		out[touched[i]] = gen
	end
	job.stage = STAGE.NOT
	return true
end
-- A query with no positive terms lists every doc.
STEP[STAGE.LIST] = function(self, job)
	local mark, out, hits, ids, score, why = self.mark, self.out, self.hits, self.ids, self.score, self.why
	local docs, alone = self.lastDocs == self.docsA and self.docsB or self.docsA, job.alone
	local positive, gen, keep, list, n = job.positive, job.gen, job.keep, job.list, job.n
	local wantMark, listedMark = gen * STRIDE + positive, gen * STRIDE + LISTED
	local last = positive == 0 and #ids or job.nc
	local left, till = Leash(job), job.till
	for i = job.at, last do
		left = left - 1
		if left == 0 then
			if debugprofilestop() > till then
				job.at, job.n = i, n
				return false
			end
			left = TURN.CHECK
		end
		local doc = positive == 0 and i or list[i]
		if (positive == 0 or mark[doc] == wantMark) and out[doc] ~= gen
			and (not keep or keep(ids[doc])) then
			if positive == 0 then score[doc], why[doc] = 0, 0 end
			mark[doc] = listedMark
			n = n + 1
			hits[n], docs[n] = doc, doc
			local w = why[doc]
			if w > 0 then
				local oneF = w % STRIDE
				if oneF > 0 and (w - oneF) / STRIDE == oneF then alone[oneF] = alone[oneF] + 1 end
			end
		end
	end
	for i = #hits, n + 1, -1 do hits[i] = nil end
	for i = #docs, n + 1, -1 do docs[i] = nil end
	job.n, job.at, job.docsNext, job.stage = n, 1, docs, STAGE.PACK
	return true
end
STEP[STAGE.PACK] = function(self, job)
	local hits, ids, score, rank, n, span = self.hits, self.ids, self.score, job.rank, job.n, PACK.SPAN
	if #ids >= span then
		-- Too many docs to pack: sort here, in one go.
		local ranks = self.ranks or {}
		self.ranks = ranks
		for i = 1, n do ranks[hits[i]] = Rank(rank, ids[hits[i]]) end
		scoreOf, rankOf = score, ranks
		sort(hits, Ranked)
		scoreOf, rankOf = nil, nil
		for i = 1, n do hits[i] = ids[hits[i]] end
		job.sorted, job.at, job.stage = true, n + 1, STAGE.ORDER
		return true
	end
	local left, till = Leash(job), job.till
	for i = job.at, n do
		left = left - 1
		if left == 0 then
			if debugprofilestop() > till then
				job.at = i
				return false
			end
			left = TURN.CHECK
		end
		local doc = hits[i]
		local s = floor(score[doc] * 100 + 0.5)
		if s >= PACK.SCORES then s = PACK.SCORES - 1 end
		hits[i] = ((PACK.SCORES - s) * span + Rank(rank, ids[doc])) * span + doc
	end
	job.sorted, job.at, job.stage = false, 1, STAGE.ORDER
	return true
end
STEP[STAGE.ORDER] = function(self, job)
	local hits, ids, n, span = self.hits, self.ids, job.n, PACK.SPAN
	if not job.sorted then
		sort(hits)
		job.sorted = true
	end
	local left, till = Leash(job), job.till
	for i = job.at, n do
		left = left - 1
		if left == 0 then
			if debugprofilestop() > till then
				job.at = i
				return false
			end
			left = TURN.CHECK
		end
		hits[i] = ids[hits[i] % span]
	end
	self.n, self.query, self.lastDocs, self.lastN = n, job.query, job.docsNext, n
	for f = 1, #self.names do self.alone[f] = job.alone[f] end
	job.stage = nil
	return true
end

function Text:Start(query, keep, rank, within)
	if not self.sealed then Seal(self) end
	if type(query) ~= "table" then query = Search.Parse(query) end
	local gen = self.gen + 1
	self.gen = gen
	local job = self.job
	job.query, job.keep, job.rank, job.gen, job.few = query, keep, rank, gen, #self.ids / 8
	job.t, job.positive, job.n, job.at, job.leadN = 0, 0, 0, 1, 0
	job.narrow, job.list, job.nc = false, nil, 0
	if within and self.lastN then
		local docs = self.lastDocs
		if self.lastN <= job.few then sort(docs) end
		job.narrow, job.list, job.nc = true, docs, self.lastN
	end
	local lead, leadLength, firstLength = nil, 0, nil
	for _, term in ipairs(query.terms) do
		if not term.neg and Asks(self, term) then
			local length = ENDLESS
			for _, alt in ipairs(term.alts) do if #alt < length then length = #alt end end
			firstLength = firstLength or length
			if length > leadLength then lead, leadLength = term, length end
		end
	end
	if lead and leadLength <= firstLength then lead = nil end
	job.lead = lead
	if lead then
		Begin(self, job, true)
		job.stage = STAGE.LEAD
	else
		job.stage = STAGE.TERM
	end
end

function Text:Go(ms)
	local job = self.job
	if not job.stage then return nil, nil end
	job.till = ms and debugprofilestop() + ms or ENDLESS
	while job.stage do
		if not STEP[job.stage](self, job) then return nil, "working" end
	end
	return self.hits, self.n
end

function Text:Stop()
	self.job.stage = nil
end

function Text:Find(query, keep, rank)
	self:Start(query, keep, rank)
	return self:Go()
end

function Text:Score(id)
	local doc = self.at[id]
	if doc and self.mark[doc] == self.gen * STRIDE + LISTED then return self.score[doc] end
	return nil
end

function Text:Only(field)
	local f = self.of[field]
	return f and self.alone[f] or 0
end

function Text:Field(id)
	local doc = self.at[id]
	local w = doc and self.mark[doc] == self.gen * STRIDE + LISTED and self.why[doc]
	if not w or w == 0 then return nil, false end
	local oneF = w % STRIDE
	local f = (w - oneF) / STRIDE
	return self.names[f], oneF == f
end

-- Text:Ranges. A range runs from the start of a match's first word to the last typed letter of its last word.
local words, starts, ends, spans = {}, {}, {}, {}
local MOST_RANGES = 32
-- True when raw[from..to], lowered, begins with `want`. whole: when it equals `want`.
local function Begins(raw, from, to, want, whole)
	local m = #want
	if to - from + 1 < m or (whole and to - from + 1 ~= m) then return false end
	for i = 1, m do
		local c = byte(raw, from + i - 1)
		if c >= 65 and c <= 90 then c = c + 32 end
		if c ~= byte(want, i) then return false end
	end
	return true
end
function Text:Ranges(raw, out, field)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	local query = self.query
	if not (query and raw and raw ~= "") then return out end
	-- words[n] is a word's plain form, made only when it has an apostrophe or a byte over 127. false: compare the raw
	-- bytes with Begins, which makes no strings.
	local n = 0
	local at = 1
	while true do
		local from, to = find(raw, "[%w\128-\255']+", at)
		if not from then break end
		at = to + 1
		if find(raw, "^%w*[\128-\255']", from) then
			local plain = Plain(sub(raw, from, to))
			local pos = 1
			while true do
				local a, b = find(plain, "%S+", pos)
				if not a then break end
				n = n + 1
				words[n], starts[n], ends[n] = sub(plain, a, b), from, to
				pos = b + 1
			end
		else
			n = n + 1
			words[n], starts[n], ends[n] = false, from, to
		end
	end
	local found, most = 0, MOST_RANGES * 2
	for _, term in ipairs(query.terms) do
		if found >= most then break end
		if not term.neg and (not field or not term.field or term.field == field) then
			for _, list in ipairs(term.words) do
				local k = #list
				for i = 1, n - k + 1 do
					local fits = true
					for j = 1, k do
						local w, want = i + j - 1, list[j]
						local word = words[w]
						if not word then
							fits = Begins(raw, starts[w], ends[w], want, j < k)
						elseif j < k then
							fits = word == want
						else
							fits = find(word, want, 1, true) == 1
						end
						if not fits then break end
					end
					if fits then
						local last = i + k - 1
						local to = starts[last] + #list[k] - 1
						if to > ends[last] then to = ends[last] end
						spans[found + 1], spans[found + 2] = starts[i], Whole(raw, to)
						found = found + 2
						if found >= most then break end
					end
				end
				if found >= most then break end
			end
		end
	end
	-- Sort the ranges, then merge those that touch or are one byte apart.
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

-- Adds one alternative to a term: alts = its plain text, words = its words, lines = how its line in str begins.
local parsePieces = {}
local function Alt(term, piece)
	local plain = Plain(piece)
	if plain == "" then return end
	local list
	local stop = find(plain, " ", 1, true)
	if not stop then
		list = { plain }
	else
		list = {}
		local pos, m = 1, 0
		while true do
			m = m + 1
			list[m] = sub(plain, pos, stop and stop - 1 or nil)
			if not stop then break end
			pos = stop + 1
			stop = find(plain, " ", pos, true)
		end
	end
	local n = #term.alts + 1
	term.alts[n], term.lines[n], term.words[n] = plain, "\n" .. plain, list
end

function Search.Parse(typed, names)
	local query = { terms = {} }
	local terms, s = query.terms, typed or ""
	local len, i, join = #s, 1, false
	if len == 0 then return query end
	local hasColon = names and find(s, ":", 1, true) ~= nil or false
	while true do
		i = find(s, "%S", i)
		if not i then break end
		local neg = false
		if byte(s, i) == 45 then
			local b2 = byte(s, i + 1)
			if b2 and b2 ~= 45 and b2 ~= 32 and (b2 < 9 or b2 > 13) then neg, i = true, i + 1 end
		end
		local field
		if hasColon then
			local name, after = match(s, "^(%a+):()", i)
			if name then
				local mapped = names[lower(name)]
				if mapped then field, i = mapped, after end
			end
		end
		-- Alternatives: a|b|"c d".
		local pn, quoted = 0, false
		repeat
			local piece
			if byte(s, i) == 34 then
				local close = find(s, '"', i + 1, true) or len + 1
				piece, i, quoted = sub(s, i + 1, close - 1), close + 1, true
			else
				local stop = find(s, '[%s|"]', i) or len + 1
				piece, i = sub(s, i, stop - 1), stop
			end
			pn = pn + 1
			parsePieces[pn] = piece
			local more = byte(s, i) == 124
			if more then i = i + 1 end
		until not more
		if not (neg or field or quoted) and pn == 1 and parsePieces[1] == "OR" then
			join = true
		else
			local val = lower(pn == 1 and parsePieces[1] or concat(parsePieces, "|", 1, pn))
			local last = join and terms[#terms]
			if last and last.field == field and last.neg == neg then
				for k = 1, pn do Alt(last, parsePieces[k]) end
				last.value = last.value .. "|" .. val
			else
				local term = { field = field, neg = neg, value = val, alts = {}, lines = {}, words = {} }
				for k = 1, pn do Alt(term, parsePieces[k]) end
				if term.alts[1] or field then terms[#terms + 1] = term end
			end
			join = false
		end
		for k = pn, 1, -1 do parsePieces[k] = nil end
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
