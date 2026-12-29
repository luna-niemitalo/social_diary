-- Detections from other addons.
--
-- The diary watches a set of things itself (Features/<Name>/, each a
-- detection whole). An addon that watches something the diary does not --
-- a library book handed back, a reputation turned -- has nowhere to put
-- it, and the player ends up with two journals holding half an evening
-- each. This file is the way in.
--
-- What comes through it is a detection, not a note. Features/Note/ is the
-- player's own writing: custom, outranking everything, never replaced, and
-- marked on the record as theirs. An addon's observation is something it
-- saw happen, as Features/Deaths/Capture.lua sees a killer, so it enters
-- the diary ranked and chosen against the other moments of its spot rather
-- than planted above them. Filing it as hand-writing would also misstate
-- where the line came from, in a book whose worth is that it records what
-- happened.
--
-- The handshake is one global, as QuestieDB's GetLibQuestieDB is:
--
--   local diary = GetSocialDiary(1, "Marginalia")
--   if diary then
--       diary.RegisterDetection("libraryBook", {
--           icon    = "scroll",            -- one of diary.ICONS
--           label   = "Library books",     -- the ticklist's row
--           heading = "A book returned",   -- the tooltip's title
--           line    = function(rec) return "Returned " .. rec.title .. "." end,
--       })
--       diary.Detected("libraryBook", { title = "...", t = GetServerTime() })
--   end
--
-- Registering performs the real registrations on the consumer's behalf --
-- the route's list (Journey.RegisterList), the recap's moment
-- (JourneyRecap.RegisterMoment) and the mark on the plates
-- (JourneyPlate.RegisterMark) -- so a consumer never touches a registry
-- and never draws. Those registries stay the diary's own: published, they
-- would freeze every spec as a public contract and hand a third party a
-- pen inside the plate.
--
-- Hence what the API does not let a consumer choose:
--
--   * the shape of its mark. `icon` names one of the sixteen pictures the
--     diary drew for the free card (Features/Note/Icons.lua), so an outside
--     detection is drawn by the diary's own pen. Never a texture path.
--   * its rank. Every outside detection ranks at RANK and is light
--     (JourneyRecap's LIGHT): the diary's own moments always win the page,
--     and an outside one fills what is left. `order` only sorts them among
--     themselves.
--   * its words' look. `line` returns plain words, and every escape in them
--     is neutered (Words): no colours, textures or links on the page.
--
-- Everything that crosses the boundary is checked here and nowhere else,
-- and a refusal says what was expected and what came (Refuse). The interior
-- then trusts what it reads: by the time a record reaches the route it
-- holds nothing but clamped strings, finite numbers and booleans.
--
-- A consumer's detections are per character, switched on as the player
-- installed the addon deliberately: ns.Setting("external_<consumer>"),
-- registered with its default by RegisterSettingDefault so core names no
-- consumer in CHARACTER_SETTINGS (.claude/rules/settings.md).

local addonName, ns = ...

-- No L strings here: the words a player reads come from the consumer
-- (`label`, `heading`, `line`), which is the point of the API, and the
-- refusals below are read by the consumer's author, not by a player.

local External = {}
ns.External = External

-- The contract GetSocialDiary takes. Raised only when a change would break
-- a consumer written against the old one; a new optional field does not.
local CONTRACT = 1
External.CONTRACT = CONTRACT

-- Where every outside detection ranks among the plates' moments
-- (JourneyRecap's RANK): after a campfire (5.5) and before a stay (6), so
-- it is filler. Ranks are only ever compared, never counted.
local RANK = 5.7
External.RANK = RANK

-- The marks' turn (Plate.RegisterMark's `order`): after the deaths on the
-- road (60), which is where filler goes. One number for every consumer, so
-- none can draw over another by asking; they step round each other in the
-- order they registered.
local MARK_ORDER = 65

-- What a consumer may ask for, and what is clamped.
local LIMITS = {
    cap = { default = 100, min = 1, max = 300 },  -- records kept on the route
    marks = 6,          -- marks of one kind a plate draws
    text = 120,         -- bytes of any string that reaches the page
    keys = 24,          -- fields of a record kept
    list = 12,          -- entries of a list inside a record
    name = 40,          -- bytes of a consumer's or detection's name
}
External.LIMITS = LIMITS

-- The registered detections, by the kind they made (read only; tests).
local KINDS = {}
External.KINDS = KINDS

--------------------------------------------------------------------------
-- The boundary
--------------------------------------------------------------------------

-- A refusal: what was expected and what came, in the addon's own output so
-- the consumer's author sees it without a debug build (the diary's foreign
-- data rule). Returns nil and the message, which the API hands back as its
-- second return.
local function Refuse(what, expected, got)
    local message = ("%s: expected %s, got %s"):format(what, expected, tostring(got))
    ns.Print("|cffff8080" .. message .. "|r")
    return nil, message
end

-- A name a kind can be built from: letters, digits and underscores, so it
-- is safe as a table key, as a saved field and in a setting's key.
local function Named(value)
    return type(value) == "string" and #value > 0 and #value <= LIMITS.name
        and value:find("^[%w_]+$") ~= nil
end

-- The kind an outside detection is kept under, on the route and in every
-- registry: "x_<consumer>_<name>". Prefixed, so it can never collide with
-- a kind of the diary's own, and stable, because it is a saved field.
local function Key(consumer, name)
    return ("x_%s_%s"):format(consumer, name)
end
External.Key = Key

-- Plain words, fit to go on the page: one line, clamped, and stripped of
-- every escape, so a consumer cannot colour the page, lay a texture on it
-- or plant a hyperlink. The words of a link are kept and its wrapping
-- dropped, because an item link is how an addon naturally names a thing
-- ("Returned |Hitem:2843|h[The Green Hills]|h") and the name is what
-- belongs on the page. A stray pipe left over is doubled, which shows it
-- as a pipe instead of starting an escape the diary did not write.
-- Returns nil for anything that is not a string, and for words that come
-- to nothing.
local function Plain(text)
    if type(text) ~= "string" then return nil end
    text = text
        :gsub("|H.-|h(.-)|h", "%1")           -- a link: its words, not its wrapping
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :gsub("|T.-|t", ""):gsub("|A.-|a", "")
        :gsub("|n", " ")
        :gsub("|", "||")
        :gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if text == "" then return nil end
    return ns.CutBytes(text, LIMITS.text)
end
External.Plain = Plain

-- The words a detection's record reads as, from the consumer's own `line`.
-- It is foreign code called while the page draws, so it runs in a pcall and
-- anything but a string becomes the detection's heading: a consumer's error
-- leaves a plate with a plainer line on it, never a broken page.
local function Words(spec, rec)
    if type(rec) ~= "table" then return spec.heading end
    local ok, text = pcall(spec.line, rec)
    if not ok then
        ns.Debug("external: %s's line errored: %s", spec.consumer, tostring(text))
        return spec.heading
    end
    return Plain(text) or spec.heading
end
External.Words = Words

-- A number worth saving: finite, and not the secret the client hands back
-- for a restricted map (ns.Plain).
local function Number(value)
    value = ns.Plain(value)
    if type(value) ~= "number" then return nil end
    -- Rules out inf and nan, neither of which survives a saved file.
    if value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

-- A consumer's record, copied into a table the interior may trust: scalars
-- only, strings clamped and de-escaped, one level of lists, and nothing
-- else (a function, a frame or a secret is dropped rather than saved).
-- `depth` 1 is the record itself.
local function Clean(value, depth)
    local kept, n = {}, 0
    for key, field in pairs(value) do
        if n >= LIMITS.keys then break end
        local name = (type(key) == "string" and Named(key)) and key
            or (type(key) == "number" and depth > 1 and Number(key)) or nil
        if name ~= nil then
            local out
            local kind = type(field)
            if kind == "string" then
                out = Plain(field)
            elseif kind == "number" then
                out = Number(field)
            elseif kind == "boolean" then
                out = field
            elseif kind == "table" and depth < 2 then
                out = Clean(field, depth + 1)
                -- An empty table saves nothing and reads as a hole later.
                if out and next(out) == nil then out = nil end
            end
            if out ~= nil then
                kept[name] = out
                n = n + 1
            end
        end
    end
    if depth > 1 then
        -- A list inside a record is cut to its first few, in order.
        for i = LIMITS.list + 1, #kept do kept[i] = nil end
    end
    return kept
end

--------------------------------------------------------------------------
-- Registering a detection
--------------------------------------------------------------------------

-- Checks `spec` whole before anything is registered: a half-registered kind
-- would load and then quietly do without its mark or its words
-- (tests/kinds.lua). Returns the checked spec, or nil and why.
local function Check(consumer, name, spec)
    if not Named(consumer) then
        return Refuse("a consumer's name", "letters, digits and underscores", consumer)
    end
    if not Named(name) then
        return Refuse("a detection's name", "letters, digits and underscores", name)
    end
    if type(spec) ~= "table" then
        return Refuse("a detection's spec", "a table", type(spec))
    end
    local icons = ns.NoteIcons
    if not icons or not icons.NAMES[spec.icon] then
        return Refuse(("%s's icon"):format(name), "one of the diary's own (diary.ICONS)", spec.icon)
    end
    if type(spec.line) ~= "function" then
        return Refuse(("%s's line"):format(name), "a function(record) returning words", type(spec.line))
    end
    local label, heading = Plain(spec.label), Plain(spec.heading)
    if not label then
        return Refuse(("%s's label"):format(name), "words for the ticklist's row", spec.label)
    end
    if not heading then
        return Refuse(("%s's heading"):format(name), "words for the tooltip's title", spec.heading)
    end
    local cap = Number(spec.cap) or LIMITS.cap.default
    cap = math.max(LIMITS.cap.min, math.min(LIMITS.cap.max, math.floor(cap)))
    return {
        consumer = consumer,
        name = name,
        kind = Key(consumer, name),
        icon = spec.icon,
        label = label,
        heading = heading,
        line = spec.line,
        cap = cap,
        -- Sorts the outside detections among themselves only; the page's
        -- own order is RANK's and MARK_ORDER's.
        order = Number(spec.order) or 60,
    }
end

-- The setting that switches one consumer's detections off.
local function SettingKey(consumer)
    return "external_" .. consumer
end
External.SettingKey = SettingKey

-- Declares a detection and performs its registrations. Registering the same
-- kind again replaces it, so a consumer reloading its own definition is not
-- an error (the registries themselves say the same).
function External.Register(consumer, name, spec)
    local checked, why = Check(consumer, name, spec)
    if not checked then return nil, why end

    local kind = checked.kind
    KINDS[kind] = checked
    ns.RegisterSettingDefault(SettingKey(consumer), true)

    ns.Journey.RegisterList(kind, { cap = checked.cap })

    ns.JourneyRecap.RegisterMoment(kind, {
        order = checked.order,
        list = kind,
        field = "detection",
        rank = RANK,
        light = true,
    })

    local icons = ns.NoteIcons
    ns.UI.JourneyPlate.RegisterMark(kind, {
        order = MARK_ORDER,
        cap = LIMITS.marks,
        count = kind,
        radius = icons.MARK.radius,
        halo = icons.MARK.halo,
        hover = icons.MARK.halo,
        -- The record is the spot's first moment's, or nil in the picker,
        -- where the icon alone still draws.
        draw = function(kit, x, y, _, _)
            icons.Draw(kit, checked.icon, x, y)
        end,
        tip = function(m)
            return checked.heading, { Words(checked, m and m.detection) }
        end,
        label = function(rec, m)
            return Words(checked, rec or (m and m.detection))
        end,
    })

    ns.Debug("external: %s registered %s", consumer, kind)
    return checked
end

--------------------------------------------------------------------------
-- Recording one
--------------------------------------------------------------------------

-- Writes a detection on the logged-in character's route, where it is kept
-- (Journey.Kept) and the consumer is switched on. Returns the record as it
-- was saved, or nil and why.
function External.Detected(consumer, name, record)
    local checked = KINDS[Key(consumer, name)]
    if not checked then
        return Refuse(("a detection of %s's"):format(tostring(consumer)),
            "a name registered with RegisterDetection", name)
    end
    if type(record) ~= "table" then
        return Refuse(("%s's record"):format(name), "a table", type(record))
    end
    if ns.Setting(SettingKey(consumer)) == false then return nil, "switched off" end

    local j = ns.Journey.Kept()
    if not j then return nil, "the route is not kept" end

    local rec = Clean(record, 1)
    -- Its own time, never ahead of the clock: a record from the future
    -- sorts above everything and never ages out.
    local now = ns.Now()
    local t = Number(record.t)
    rec.t = (t and t > 0 and t <= now) and t or now

    -- Where the consumer says it happened, else where the character is.
    -- A spot needs its map: x and y alone place nothing.
    local mapID, x, y = Number(record.mapID), Number(record.x), Number(record.y)
    local where = mapID and { mapID = mapID, x = x, y = y } or ns.Where()
    rec.mapID, rec.x, rec.y = nil, nil, nil

    return ns.Journey.Append(j, checked.kind, rec, where)
end

-- Every consumer that registered, by name, each with the words of the
-- detections it brought: the Integrations page's list, and the only place
-- a player is told which addons write here (UI/Settings/Sections/
-- Integrations.lua).
function External.Consumers()
    local by, list = {}, {}
    for _, spec in pairs(KINDS) do
        local one = by[spec.consumer]
        if not one then
            one = { consumer = spec.consumer, labels = {} }
            by[spec.consumer] = one
            list[#list + 1] = one
        end
        one.labels[#one.labels + 1] = spec.label
    end
    for _, one in ipairs(list) do table.sort(one.labels) end
    table.sort(list, function(a, b) return a.consumer < b.consumer end)
    return list
end

--------------------------------------------------------------------------
-- The handshake
--------------------------------------------------------------------------

-- The API handed to a consumer. One table a consumer, closed over its name,
-- so nothing it calls can speak for another addon.
local function API(consumer)
    local api = {}

    api.CONTRACT = CONTRACT
    -- The pictures a detection may wear, each a word (Features/Note/Icons.lua).
    api.ICONS = {}
    for i, key in ipairs(ns.NoteIcons and ns.NoteIcons.KEYS or {}) do api.ICONS[i] = key end

    function api.RegisterDetection(name, spec)
        return External.Register(consumer, name, spec)
    end

    function api.Detected(name, record)
        return External.Detected(consumer, name, record)
    end

    return api
end

-- The way in, for an addon that wants its detections in this diary.
-- `contract` is the version it was written against, `consumer` its own
-- addon name, which every record it writes is attributed to. Returns the
-- API, or nil and why.
function GetSocialDiary(contract, consumer)
    if contract ~= CONTRACT then
        return Refuse("the diary's contract", tostring(CONTRACT), contract)
    end
    if not Named(consumer) then
        return Refuse("a consumer's name", "its addon's name", consumer)
    end
    return API(consumer)
end
