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
--   index:Ids()                                every id, in the order added. The list is the index's own: only read it
--   Shy.Search.Mark(text, ranges, open, close) the text with each range between `open` and `close`
--   Shy.Search.Cut(text, ranges, most, out)    -> text, out: about `most` letters round the first range
--
-- Shy.Search.Text: long texts (every quest's story) found as you type. No text is kept as written: each field's
-- words stand once in one string, each with the things it stands in, and a typed word is found among them by the
-- string's own search. Each text is kept as its words' numbers, for words typed side by side.
--
--   local text = Shy.Search.Text({ { field, weight, asked, source, clean }, ... })   asked: only a term that names it
--                                              looks there. source(id): its text, read again when asked: its texts are
--                                              not kept as numbers (words side by side are looked for there, as it is
--                                              written). clean(text): the text as added, where the source's holds marks
--                                              ("$" and the letter after it) that aren't words
--   text:Add(id, { [field] = text, ... })      a thing and its texts, any of them missing. All before the first Find.
--                                              A text can be a list of texts, read as one (not kept)
--   text:Find(query, keep, rank) -> ids, n     every positive term found, no negative one; the best first. The list is
--                                              the index's own. query: Search.Parse's, or what was typed. keep(id):
--                                              false leaves it out. rank(id): 0 to 16383, the lower first of those that
--                                              score the same (then the order they were added)
--   text:Start(query, keep, rank, within)      a Find made in turns: the same answer. within: only among what the
--                                              last answer listed (the caller's word that nothing else can be found)
--   text:Go(ms) -> ids, n | nil, "working"     works on it for up to `ms`; nil, nil when none is under way
--   text:Stop()                                drops it. A Find or Start drops it too
--   text:Score(id)                             how well the last Find fits it
--   text:Field(id) -> field, all               the field it fits best; all: every word was found best there
--   text:Only(field) -> n                      how many the last Find listed whose field that is, with all
--   text:Ranges(raw, out, field) -> out        where the last Find's words stand in a text as written: from, to, ...
--                                              field: the field it is (a term of another field isn't lit)
--   text:Seal([most]) -> done                  writes up to `most` steps of the words for searching (nil: all), a
--                                              turn's worth each; the first Find writes what is left
--   text:Pack() -> packed                      the sealed index as plain words and numbers, to be shipped made. What it
--                                              makes is Shy.Search.PACKED's: a caller says it beside what it ships
--   text:Take(packed[, most]) -> done          a new index made what was packed, its strings as they are. most: a
--                                              field a step
--   Shy.Search.Numbers(list, n[, steps]) -> text   whole numbers written plain, a comma between. steps: each as the
--                                              step from the one before. ReadNumbers(text, into[, steps]) -> n
--                                              reads them back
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
local BARE = "[%w\128-\255]+"
local DOTS = "\226\128\166"
local BIG = 99
-- Where a word stands, one number: the thing's number, the text it is in (fewer than FIELDS), and 1 for its first word.
local FIELDS = 64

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

-- A thing's texts and weights stand by field, a column each (texts[field][doc]): nothing is made a thing but the
-- places of its new words. Where a word stands in a text is read again when asked (Ranges: only rows in sight).
function Search.New()
	return setmetatable({
		ids = {}, at = {}, texts = {}, weights = {},   -- by number: its id; by id: its number; by field: texts, weights
		words = {}, list = {}, post = {}, bytes = {},   -- a word's number, the words, where each stands (FIELDS), its letters
		memo = {}, memoed = 0,                   -- a typed word's finds
		sets = {}, hits = {}, score = {}, found = {}, n = 0,
	}, Index)
end

function Index:Size() return #self.ids end
function Index:Ids() return self.ids end

-- (texts is only read: a caller may hand the same table in every time.)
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
		-- (Walked word by word, each lowered alone: a word already known makes nothing, where a lowered copy of
		-- the whole text and its walker would be thrown away at once.)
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
-- (Each step only where it changes something: a long text is copied once to lower it, and again only for what it has.)
local function Marks(run) return find(run, "[^']") and " " or "" end   -- (apostrophes alone go)
local function Plain(text)
	text = lower(text)
	if find(text, "\226", 1, true) then
		text = gsub(text, "\226\128\153", "")                  -- (a curly apostrophe)
		text = gsub(text, "\226[\128\129][\128-\191]", " ")    -- (dashes, curly quotes, dots)
	end
	if find(text, "\194", 1, true) then text = gsub(text, "\194[\128-\191]", " ") end
	if find(text, "[^%w\128-\255 ]") or find(text, "  ", 1, true) then
		text = gsub(text, "[^%w\128-\255]+", find(text, "'", 1, true) and Marks or " ")
	end
	if byte(text, 1) == 32 or byte(text, -1) == 32 then text = match(text, "^ ?(.-) ?$") end
	return text
end

-- Pieces in one string. A `..` of many at once copies each piece once; the string library's join copies a long
-- result again and again as it grows (in the game's Lua). `list` is used up.
local WIDE = 128
local Cat   -- (list, i): list[i] .. list[i + 1] .. ... .. list[i + WIDE - 1], one `..`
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

-- A field's words, each once on a line of its own, the most used first (str): the word, a tab, its number (its line),
-- a space, then the things it stands in, a comma between: each as the step from the one before, and a star after
-- one whose text begins with the word. The string begins and ends with a line break. Beside them each text as its
-- words' numbers, a space between, a line each (seq: a text met again stands once); and by thing, where its text
-- begins there (at: three bytes a thing, 0 for none; kept, not shipped). Numbers are written plain.
local WORDS = {
	DIGIT = 48, TAB = 9, LINE = 10, SPACE = 32, COMMA = 44, STAR = 42, EQUALS = 61,
	MOST = 2048,    -- words of a text kept
	FLUSH = 255,    -- bytes batched per string.char call (multiple of 3, fits inside Lua's 512-byte buffer)
	STEP = 5000,    -- numbers a step of Seal writes
	WORD = 6,       -- ... a word or text costs as many more
	PLACE = 3,      -- ... and a word placed as many
	WRITTEN = 65536,   -- numbers below this are written once while sealing
	TAKE = 2000,    -- texts a step of Take reads
	PER_TEXT = 8,   -- ... or words' places it writes, as many a text
	TOLD = 64,      -- texts told kept made plain
	LOOSE = 32,     -- letters of words typed looked for in a text as written (more: in it made plain)
	DOLLAR = 36, QUOTE = 39,
}

-- Packing stride for per-thing tables: mark holds gen*STRIDE + count (or LISTED), seen holds tick*STRIDE + (field*4 + fl),
-- why holds bestField*STRIDE + onlyField (0 when none), and flags holds ft*4 + fl.
local STRIDE, LISTED = 4096, 4095

function Search.Text(fields)
	local self = setmetatable({
		names = {}, weights = {}, scores = {}, asked = {}, of = {},   -- by number: a field's name, weight, scores, asked; by name: its number
		sources = {}, cleans = {},             -- by number: a field's source and its clean, or false
		told = {}, nTold = 0,                  -- by field and thing: a text told, made plain (WORDS.TOLD at most)
		lp = {}, sp = {}, wp = {}, mp = {}, marked = {}, nMarked = 0,   -- the words typed as patterns (Patterns)
		loose = false, strict = false, starts = false, marking = false,
		ids = {}, at = {},                     -- by number: a thing's id; by id: its number
		parts = {},                            -- by field: its words as they are added (Place); then { str }
		mark = {}, score = {}, why = {}, whyBest = {}, out = {},   -- by thing: the last Find's
		seen = {}, touched = {},                                   -- by thing: one term's (seen packs tick, field, and fl)
		flags = {}, ft = 0,                                        -- by thing: how one word stands in one field (whole 2, first 1), packed with ft
		rankAt = {}, rankWhole = {}, want = {}, pc = {}, ds = {}, lastB = {}, lastM = 0,   -- by rank: a word typed begins it (ft), is it
		hits = {}, cands = {}, gen = 0, tick = 0, n = 0,
		leadInto = { seen = {}, touched = {} },                    -- by thing: the longest word's finds
		docsA = {}, docsB = {},                -- what an answer listed: the last one's, and the one being made
		job = { alone = {} },                  -- the Find being made (Start, Go)
		alone = {},                            -- by field: how many the last answer found with every word there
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

-- A list's texts as one, a space between. (The same names come again and again: each is made once.)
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

-- A text's words in order, and each word's things, kept until the field is sealed. (Done as Seal's first steps:
-- Add only keeps the plain text.)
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

-- Sealing: each word and its things written plain, a field's words in one string; then its texts as numbers.
local buf, bn, sink = {}, 0, nil
local char, unpack, format = string.char, unpack, string.format
local function Flush()
	if bn > 0 then
		sink[#sink + 1] = char(unpack(buf, 1, bn))
		bn = 0
	end
end
-- Where a thing's text begins, by thing: three bytes, the highest first (0 to 16777215). Kept, never shipped.
local function PutAt(v)
	local c = v % 256
	v = (v - c) / 256
	local b = v % 256
	buf[bn + 1], buf[bn + 2], buf[bn + 3] = (v - b) / 256, b, c
	bn = bn + 3
	if bn >= WORDS.FLUSH then Flush() end
end
-- A whole number as written, and with a star after: each made once while words are sealed (let go of after).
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

-- Whole numbers as plain text, a comma between. steps: each as the step from the one before.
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
-- ... read back into `into`: how many.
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

-- A field's words in order of use, the most first: their ranks (rank[w]) and the words by rank (order[r]), in two
-- steps: how many words are used how often, then where each goes. (Counted out: the same order in every Lua.)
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

-- A word's line, put in `pieces`: the word, its number and its things.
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

-- By thing, where its text begins in seq (part.at), from each text's thing and place (tdoc, at: in order of things).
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

-- Pre-size the per-thing tables as dense arrays 1..n so searches never grow them as hash tables.
-- When `step` is given (1..5), pre-sizes one array per turn to avoid a single-frame allocation spike.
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

-- By rank, where its word's line begins in str (part.lineAt: three bytes a word, kept, not shipped): a text's
-- numbers are read back to words without looking for them. Up to `most` words a call (nil: all): true once done.
local function Lines(part, most)
	sink = part.lineSink or {}
	local str, at = part.str, part.lineFrom or 2
	local len, full, n = #str, WORDS.FLUSH, 0
	-- (PutAt's three bytes, written here: a field has thousands of words.)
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

-- Up to `most` more steps of it (nil: the rest), each about WORDS.STEP numbers written. True once every field is
-- sealed. A field's steps: its words counted and ranked, written with their things, then its texts as numbers.
local function Seal(self, most)
	self.closed = true
	local left = most and most * WORDS.STEP
	for f, part in ipairs(self.parts) do
		if part.words then
			if left and left <= 0 then return false end
			-- (Each text's words placed, as many as a step's numbers. Counting, ranking and each string made whole are a
			-- step's work each.)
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
				-- (A field with a source has its texts from there.)
				if self.sources[f] then part.stage = 8 end
				if left then return false end
			end
			if part.stage == 5 then
				-- (Each text's numbers made a string, so a text met again stands once.)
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
			-- (8: a field with a source, sealed. 9: its words' places, after its texts'.)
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

-- What Pack makes, by number: what was packed by another isn't taken.
Search.PACKED = 6

-- Where a thing's text stands in a field's numbers (nil: it has none there).
local function TextOf(part, doc)
	local a, b, c = byte(part.at, 3 * doc - 2, 3 * doc)
	if not c then return nil end
	local v = (a * 256 + b) * 256 + c
	return v > 0 and v or nil
end

-- By thing that has a text in a field, in order: the step from the one before, and "=" and the line of seq its text
-- is on where that text stood before (texts).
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

-- A field taken, up to `most` texts a step (nil: all): where each line of seq begins, read as texts says them; then
-- by thing, where its text begins (a step of its own). True once it is. (One field is taken at a time: the lists
-- below are its, until it is.)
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
	-- (A field with a source: its words alone.)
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
		-- ("=" comes after the digits: they are read up to 9.)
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

-- The index made what was packed (most: a few thousand texts a step). Its strings are taken as they are. True once
-- it is.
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

-- A number written at `at`, and where the next one begins.
local function Read(str, at)
	local v, c = 0, byte(str, at)
	while c >= WORDS.DIGIT do
		v = v * 10 + c - WORDS.DIGIT
		at = at + 1
		c = byte(str, at)
	end
	return v, at + 1
end

-- The words typed (self.needle) in a plain text, where a word begins: their flags (whole 2: a space or the end after;
-- first 1), nil where they don't stand there.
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

-- The words typed (self.needle) as patterns over a text as written, so it isn't made plain to be read. Loose: every
-- place they could stand (quotes and letters past 127 inside a word too). Strict, from such a place: they stand there
-- just as typed, nothing but plain marks between. Marked: they stand with a mark ("$" and a letter) or two between
-- words (self.nMarked of them; -1: too many words to say). loose false: not to be looked for so (a letter past 127,
-- or many).
-- (Letters spelled out: what %w holds past 127 goes by the machine's language.)
local RAW = {
	GAP = "[\128-\255'%$]*",                    -- what may stand inside a word
	STRICT = "[^0-9A-Za-z\128-\255'%$]+",       -- plain marks between words
	SEPS = { "[^0-9A-Za-z]+", "[^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*",
		"[^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*%$[A-Za-z][^0-9A-Za-z]*" },   -- none, one or two marks between
	FIRST = "[0-9A-Za-z\128-\255'%$]",          -- where a text's words begin
	START = "%f[0-9A-Za-z]",                    -- a place after no letter
	MARK = "%$[A-Za-z]()",                      -- a place after a mark's letter
	MARKED = 2,                                 -- most words apart looked for with marks between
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
		-- (Every way of none, one or two marks between each pair, but none at all.)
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

-- What each letter is, written: KIND.DIGIT, LETTER, UNSURE (a quote, a mark, or past 127), or 0 (a plain mark).
local KIND = { DIGIT = 1, LETTER = 2, UNSURE = 3 }
for c = 0, 255 do
	KIND[c] = (c >= 48 and c <= 57 and KIND.DIGIT) or (((c >= 65 and c <= 90) or (c >= 97 and c <= 122)) and KIND.LETTER)
		or ((c == WORDS.QUOTE or c == WORDS.DOLLAR or c >= 128) and KIND.UNSURE) or 0
end

-- Where a text's first word begins as written, past marks.
local function First(raw)
	local q = find(raw, RAW.FIRST)
	while q and byte(raw, q) == WORDS.DOLLAR do
		q = find(raw, RAW.FIRST, KIND[byte(raw, q + 1)] == KIND.LETTER and q + 2 or q + 1)
	end
	return q
end

-- One place (s) in a text as written (raw) the words typed could stand: the flags so far (fl) with it, and where its
-- first word begins (q, once asked). false: unsure there.
local function Hit(self, raw, s, fl, q)
	local LETTER, UNSURE = KIND.LETTER, KIND.UNSURE
	-- (Where a word begins: after nothing, a plain mark, or a mark with its letter.)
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
	-- (Whole: nothing after it, or a plain mark, or a mark with its letter and then those.)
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

-- The words typed in a text as written (raw): their flags as FitsIn would find them in it made plain, nil where they
-- don't stand there. false: unsure (a quote, a mark or a letter past 127 beside a find): to be made plain.
-- (Places are looked for where a word begins, past plain marks; then past a mark's letter, where there are marks.)
local function FitsRaw(self, raw)
	local loose = self.loose
	if not loose then return false end
	local marks = find(raw, "$", 1, true)
	-- (Words that stand with marks between: unsure.)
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

-- Whether the word numbered r in a field begins with the last word typed (self.lastB, its letters, self.lastM of
-- them), read off its line (part.lineAt). Kept for the look (self.rankAt: ft yes, -ft no; self.rankWhole: it is the
-- word typed).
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

-- How a thing's text in field f fits the k words typed (the first ones whole, self.near: their numbers as written, a
-- space after each; the last as it begins: its numbers marked ft): its flags (whole 2, first 1), nil where they don't
-- stand side by side. One word is read number by number; several are looked for as written, within the text's line.
-- A field with a source: in its text made plain again.
local function Fits(self, f, part, doc, k, ft)
	local source = self.sources[f]
	if source then
		-- (The last few made plain are kept: the next letter typed looks in the same.)
		local told = self.told[f]
		if not told then
			told = {}
			self.told[f] = told
		end
		local plain = told[doc]
		if plain == nil then
			-- (Read as written where that's sure: nothing is made.)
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

-- A thing found in field f: code = f * 4 + fl. Returns how many the term has found.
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


-- A Find in turns looks at the clock this often: finds, or things, between looks (a text read counts READ). FEW: the
-- most things words side by side are looked for in one by one (their texts read), not among every thing their words
-- stand in. A word alone is, up to an eighth of all, where that's cheaper. TEXT, LETTER, LIST, TOLD: about what a
-- thing's text costs to find and each of its letters to read, each letter of a word's things, and a told text read as
-- written (instructions), to choose the cheaper.
local TURN = { CHECK = 64, READ = 8, FEW = 64, TEXT = 150, LETTER = 14, LIST = 40, TOLD = 300 }
local PREPARING = "preparing"
local ENDLESS = math.huge

-- How many to go before the clock is first looked at: never, for a Find with all the time it needs.
local function Leash(job)
	return job.till == ENDLESS and ENDLESS or TURN.CHECK
end

-- The words typed as a field has them: each whole word's rank (self.want), each word the last begins marked ft.
-- Then the things to look in: `cands` as given, or those of the rarest whole word, or of every word the last begins,
-- whichever are fewer (self.pc). nil: none can fit. false: job.till passed (job holds where it stopped, again: go
-- on from there).
local function Held(job, stage, rarest, size, pos, nd, lastSize, i, at, doc, n)
	job.pStage, job.pRarest, job.pSize, job.pPos, job.pNd, job.pLast = stage, rarest, size, pos, nd, lastSize
	job.pI, job.pAt, job.pDoc, job.pN = i, at, doc, n
	return false
end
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
		-- (Looked for in each text told: only whether a word begins so.)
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
			-- (Its letters say how many things it stands in.)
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
		-- (Where the things of each word the last begins are written, and how many letters they take, read only as far
		-- as it can matter: past the rarest whole word's, its things are looked in; past `limit`, those given are; and
		-- for those given with no limit, one such word is enough.)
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

-- One term: every thing it is found in, its best find there and the field of it, into `into` (seen, best, field,
-- touched). Returns how many, or nil once job.till has passed: the job holds where it stopped, to go on from.
-- A find is the typed words where a word begins: whole is better (stood whole anywhere in that text), and so is one
-- its text begins with. A single word typed is looked for among the field's words: the things of each it begins are
-- read. Several side by side, or a word among few things (job.inside: job.list), are looked for in the ranks of
-- each of those things' texts (the things of a phrase's rarest whole word, or the few). need: only things every
-- word before was found in count (job.need of them, job.gen's).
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
				-- (Looked for in the texts of things: a phrase, or a word among few. Gone on with: job.pos is true there,
				-- PREPARING while the words are being read, a number in the words' lists. c: the next of the things; ft:
				-- the ranks' mark for these words here.)
				-- (A word alone, among more than a few things: in their texts only where that is cheaper, Prepare says.)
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
						-- (A word alone among few: their texts are read only where that is less than reading its things.)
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
						-- (A thing this term already found as well as this field could: not looked in again.)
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
					-- (at: in a word's things, nil between words; doc: the last thing read there; whole: the word is the
					-- one typed; ft: the flags' mark for this word typed in this field.)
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
							-- (Past its number.)
							while byte(str, at) >= DIGIT do at = at + 1 end
							at, doc = at + 1, 0
						end
						local c = byte(str, at)
						if c == LINE then
							-- (The next word: looked for from its line break.)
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

-- A Find is made in stages, each going on from where it stopped (self.job holds how far it got):
--   LEAD   the longest word, alone: it is found in fewest
--   TERM   the next word to look for, in the order typed (so a tie goes the same way)
--   SCAN   ... its finds: among what every word so far was found in, while that is under an eighth of the index
--   ADD    ... added up: what every word so far was found in (cands)
--   NOT    the next word that must not be there, OUT what it was found in
--   LIST   what is left and kept, PACK each one's order as a number, ORDER the numbers sorted: the answer
local STAGE = { LEAD = 1, TERM = 2, SCAN = 3, ADD = 4, NOT = 5, OUT = 6, LIST = 7, PACK = 8, ORDER = 9 }

-- A term's look begins: among the few things every word so far was found in (inside), or every thing. need: how
-- many words before it a thing must have been found by to count (nil: any thing).
local function Begin(self, job, inside, need)
	self.tick = self.tick + 1
	job.tick, job.f, job.i, job.n, job.pos, job.need = self.tick, 1, 1, 0, nil, need
	job.inside = inside and job.narrow and job.nc <= job.few and job.nc <= TURN.FEW
	job.among = inside and job.narrow and job.nc <= job.few
end

local function Look(self, job, term, into)
	return Scan(self, term, job.tick, job, into)
end

-- Each stage: true once it is done (job.stage the next), false once the clock ran out.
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
			-- (0: the words were best found in more than one field.)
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
-- (No words asked for: everything, as the caller keeps it. Words asked for: what every one was found in.)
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
		-- (Too big to pack: sorted by comparing, all at once.)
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

-- Begins a Find, to be made in turns by Go. within: only among what the last answer listed (the caller knows the
-- new words can't find anything it didn't). A Find or a Start meanwhile drops the one under way.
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

-- Works on the Find begun for up to `ms` (nil: until it is done). Its answer once whole: ids, n, as Find's. While
-- not: nil, "working". None begun, or dropped: nil, nil.
function Text:Go(ms)
	local job = self.job
	if not job.stage then return nil, nil end
	job.till = ms and debugprofilestop() + ms or ENDLESS
	while job.stage do
		if not STEP[job.stage](self, job) then return nil, "working" end
	end
	return self.hits, self.n
end

-- Drops the Find under way, if any.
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

-- How many the last Find listed with every word found best in `field` (as Field says: that field, and all).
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

-- Where the last Find's words stand in a text as it is written, in order and apart: from the first letter of a
-- find's first word to the last letter typed of its last. (Nothing is kept of the texts: the caller hands one in.)
local words, starts, ends, spans = {}, {}, {}, {}
local MOST_RANGES = 32
-- Whether the letters of raw from..to begin with `want` (whole: are it), read as lowered.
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
	-- (Only a run with an apostrophe or a letter of several bytes is folded as the index folds its texts, and kept;
	-- any other run is its own word as it stands, read where it stands: words[n] false.)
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
	-- (Past the most a text is lit in, nothing more is looked for.)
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

-- A piece of a term: its words as searched (found where a word begins), one by one, and as a word of a field's list
-- begins (a line break before it).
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
		-- (Its pieces: a|b|"c d".)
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
