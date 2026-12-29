-- Another addon's detections (Core/External.lua): the handshake, what the
-- boundary refuses, and what reaches the route once it is through.
--
-- Everything a consumer hands in is foreign data, so every check here is
-- about the boundary holding: a bad spec registers nothing at all (a
-- half-registered kind loads and then quietly does without its mark), and
-- a record is saved as clamped scalars or not at all.

local T = ...
local mock = T.mock
local Section, Check, Eq = T.Section, T.Check, T.Eq
local ns = T.Boot()

local External = ns.External
local Journey, Recap, Plate = ns.Journey, ns.JourneyRecap, ns.UI.JourneyPlate

-- A spec that passes, which each case below spoils one field of. NONE
-- takes a field away, which a nil in the table could not say (pairs skips
-- it, so the field would keep its good value and the case prove nothing).
local NONE = {}
local function Spec(fields)
    local spec = {
        icon = "scroll",
        label = "Library books",
        heading = "A book returned",
        line = function(rec) return "Returned " .. tostring(rec.title) .. "." end,
    }
    for key, value in pairs(fields or {}) do
        spec[key] = value ~= NONE and value or nil
    end
    return spec
end

-- The addon's chat output while `fn` runs: a refusal prints one line, and
-- the test must not fill the log with them.
local said = {}
local Print = ns.Print
ns.Print = function(msg, ...) said[#said + 1] = select("#", ...) > 0 and msg:format(...) or msg end
local function Quiet(fn)
    said = {}
    local result, why = fn()
    return result, why, #said
end

--------------------------------------------------------------------------
Section("the handshake")

Check(GetSocialDiary ~= nil, "the diary publishes no way in")

local api = GetSocialDiary(External.CONTRACT, "Marginalia")
Check(type(api) == "table", "a consumer on the current contract is turned away")
Check(type(api.RegisterDetection) == "function", "the API has no RegisterDetection")
Check(type(api.Detected) == "function", "the API has no Detected")
Eq(api.CONTRACT, External.CONTRACT, "the API does not say which contract it is")
Check(#api.ICONS > 0, "the API publishes no icons to choose from")
Check(api.ICONS[1] ~= nil and ns.NoteIcons.NAMES[api.ICONS[1]] ~= nil,
    "a published icon is not one the diary draws")

-- The contract is the whole point of the handshake: an addon written
-- against a later one must be told, not handed an API that has moved.
local later, why = Quiet(function() return GetSocialDiary(External.CONTRACT + 1, "Marginalia") end)
Check(later == nil, "a consumer on an unknown contract is let in")
Check(type(why) == "string" and why:find(tostring(External.CONTRACT), 1, true) ~= nil,
    "the refusal does not say which contract the diary speaks")

Check(Quiet(function() return GetSocialDiary(External.CONTRACT, "has a space") end) == nil,
    "a consumer name that cannot be a kind is let in")
Check(Quiet(function() return GetSocialDiary(External.CONTRACT) end) == nil,
    "a consumer with no name is let in")

--------------------------------------------------------------------------
Section("a spec is checked whole before anything registers")

local function Refused(what, fields)
    local before = {}
    for kind in pairs(External.KINDS) do before[kind] = true end
    local result, _, lines = Quiet(function() return api.RegisterDetection("refused", Spec(fields)) end)
    Check(result == nil, what .. " registers")
    Check(lines == 1, what .. " does not say what was expected (" .. tostring(lines) .. " lines)")
    -- Nothing half done: no kind, and no registry carrying it.
    local kind = External.Key("Marginalia", "refused")
    Check(before[kind] or External.KINDS[kind] == nil, what .. " leaves a kind behind")
    Check(before[kind] or Journey.LISTS[kind] == nil, what .. " leaves a list behind")
    Check(before[kind] or Recap.MOMENTS[kind] == nil, what .. " leaves a moment behind")
    Check(before[kind] or Plate.MARKS[kind] == nil, what .. " leaves a mark behind")
end

Refused("an icon the diary does not draw", { icon = "Interface\\Icons\\INV_Misc_Book_09" })
Refused("no icon at all", { icon = NONE })
Refused("no line", { line = NONE })
Refused("a line that is not a function", { line = "Returned a book." })
Refused("no label", { label = NONE })
Refused("a label of nothing but spaces", { label = "   " })
Refused("no heading", { heading = NONE })

Check(Quiet(function() return api.RegisterDetection("has a space", Spec()) end) == nil,
    "a detection name that cannot be a kind registers")
Check(Quiet(function() return api.RegisterDetection("books", "not a table") end) == nil,
    "a spec that is not a table registers")

--------------------------------------------------------------------------
Section("registering performs the registrations")

local spec = api.RegisterDetection("libraryBook", Spec())
local KIND = External.Key("Marginalia", "libraryBook")
Check(spec ~= nil, "a good spec is refused")
Eq(spec.kind, KIND, "the kind is not namespaced to its consumer")

-- The route's list, the recap's moment and the mark on the plates: the
-- three a feature of the diary's own registers for itself.
Check(Journey.LISTS[KIND] ~= nil, "no list on the route")
Eq(Journey.LISTS[KIND].cap, External.LIMITS.cap.default, "the list has no cap")
local moment = Recap.MOMENTS[KIND]
Check(moment ~= nil, "no moment in the recap")
Eq(moment.list, KIND, "the moment gathers from another list")
Eq(moment.entry, KIND, "the moment gathers into no entry of its own")
Eq(Recap.RANK[KIND], External.RANK, "an outside detection does not rank where it is told to")
Eq(Recap.LIGHT[KIND], true, "an outside detection is not light")
Check(Plate.MARKS[KIND] ~= nil, "no mark on the plates")
Eq(type(Plate.MARKS[KIND].draw), "function", "the mark cannot be drawn")

-- The settings key exists with its default, so a player can switch one
-- consumer off without touching the others.
Eq(ns.Setting(External.SettingKey("Marginalia")), true, "the consumer has no switch")

-- Everything tests/kinds.lua demands of a feature's registration, asked of
-- an outside one here: that file boots the addon with no consumer in it, so
-- a kind registered at runtime is invisible to it and would otherwise go
-- unchecked.
Eq(type(moment.entry), "string", "the moment gathers into no entry")
Check(moment.list ~= nil and Journey.LISTS[moment.list] ~= nil, "the moment gathers from no list")
Check(moment.field ~= nil, "the moment puts its record in no field")
Eq(type(Recap.RANK[KIND]), "number", "the kind has no rank")
local mark = Plate.MARKS[KIND]
Check(type(mark.cap) == "number" and mark.count ~= nil, "the mark has no cap or count")
Eq(Plate.CAP[mark.count], mark.cap, "the mark's cap is not in CAP")
Eq(type(mark.tip), "function", "the mark has no words under the mouse")
-- The mark draws the icon the consumer named, through the diary's own pen,
-- and does it with no record at all: the picker draws every kind before
-- anything has happened.
local drew = nil
local Draw = ns.NoteIcons.Draw
ns.NoteIcons.Draw = function(_, key) drew = key end
local ok = pcall(mark.draw, {}, 10, 20, nil, nil)
ns.NoteIcons.Draw = Draw
Check(ok, "the mark errors when asked to draw without a record")
Eq(drew, "scroll", "the mark does not draw the icon the consumer named")

-- A second consumer is its own kind, and neither can speak for the other.
local other = GetSocialDiary(External.CONTRACT, "OtherAddon")
Check(other.RegisterDetection("libraryBook", Spec()) ~= nil, "a second consumer cannot register")
Check(External.Key("OtherAddon", "libraryBook") ~= KIND, "two consumers share one kind")
Check(Journey.LISTS[External.Key("OtherAddon", "libraryBook")] ~= nil, "the second has no list")

--------------------------------------------------------------------------
Section("a detection reaches the route")

-- A route only exists once it has been captured once (Journey.Begin), as
-- it does in the client the first time the character is read.
ns.db.settings.keepRoute = true
local j = Journey.Mine() or Journey.Begin(ns.ownGUID, ns.Now(), 12, 1434)
Check(j ~= nil, "the character has no route to write on")
j[KIND] = nil

local now = ns.Now()
local rec = api.Detected("libraryBook", { title = "The Green Hills of Stranglethorn",
    item = 2843, mapID = 1434, x = 0.52, y = 0.41, t = now - 60 })
Check(rec ~= nil, "a detection is not written")
local kept = Journey.List(j, KIND)
Eq(#kept, 1, "the route does not hold it")
Eq(kept[1].title, "The Green Hills of Stranglethorn", "its title is not saved")
Eq(kept[1].item, 2843, "its item is not saved")
Eq(kept[1].t, now - 60, "its own time is not kept")

-- Unregistered, and a record that is not a table: refused, with a line.
local gone, _, lines = Quiet(function() return api.Detected("neverRegistered", { title = "x" }) end)
Check(gone == nil, "an unregistered detection is written")
Eq(lines, 1, "an unregistered detection says nothing")
Check(Quiet(function() return api.Detected("libraryBook", "not a table") end) == nil,
    "a record that is not a table is written")

--------------------------------------------------------------------------
Section("what the boundary does to a record")

j[KIND] = nil
local ahead = api.Detected("libraryBook", { title = "Tomorrow", t = ns.Now() + 10000 })
Check(ahead.t <= ns.Now(), "a record from the future keeps its time")

j[KIND] = nil
api.Detected("libraryBook", {
    title = "|cffff0000Red|r |TInterface\\Icons\\X:16|t",
    link = "|cffffffff|Hitem:2843|h[The Green Hills]|h|r",
    line = ("long"):rep(200),
    fn = function() end,
    deep = { nested = { deeper = true } },
    people = { { name = "Ilyaara" } },
})
local one = Journey.List(j, KIND)[1]
Eq(one.title, "Red", "an escape reaches the page")
Check(one.title:find("|", 1, true) == nil, "a pipe reaches the page")
-- An item link is how an addon names a thing: its words are kept.
Eq(one.link, "[The Green Hills]", "a link's words are not what is kept")
Check(#one.line <= External.LIMITS.text, "a long string is not clamped")
Check(one.fn == nil, "a function is saved")
-- Two levels in, nothing: a record is scalars and one level of lists.
Check(one.deep == nil or one.deep.nested == nil, "a record nests without limit")

-- The consumer's own words, through its `line`, are plain and one line.
local words = External.Words(spec, { title = "A |cffff0000Book|r\nand more" })
Check(words:find("|", 1, true) == nil, "the words carry an escape")
Check(words:find("\n", 1, true) == nil, "the words carry a newline")
-- A lone pipe is shown as one, never left to start an escape.
Eq(External.Words(spec, { title = "a | b" }), "Returned a || b.", "a stray pipe is not doubled")

-- A `line` that errors leaves the page with the heading, not a hole.
local angry = api.RegisterDetection("angry", Spec({ line = function() error("no") end }))
Eq(External.Words(angry, { title = "x" }), angry.heading, "a consumer's error is not caught")
-- One that returns something other than words, likewise.
local mute = api.RegisterDetection("mute", Spec({ line = function() return 42 end }))
Eq(External.Words(mute, { title = "x" }), mute.heading, "a line that is not words is used")

--------------------------------------------------------------------------
Section("the player's switch and the route's")

j[KIND] = nil
ns.SetSetting(External.SettingKey("Marginalia"), false)
Check(api.Detected("libraryBook", { title = "Off" }) == nil, "a switched-off consumer still writes")
Eq(#Journey.List(j, KIND), 0, "a switched-off consumer left a record")
ns.SetSetting(External.SettingKey("Marginalia"), true)

-- The other consumer is untouched by that switch.
local otherKind = External.Key("OtherAddon", "libraryBook")
j[otherKind] = nil
Check(other.Detected("libraryBook", { title = "Still on" }) ~= nil,
    "switching one consumer off switched another off")

-- The route not kept: nothing is written, as a feature's own capture does.
j[KIND] = nil
ns.db.settings.keepRoute = false
Check(api.Detected("libraryBook", { title = "Unkept" }) == nil, "a detection is written off the route")
Eq(#Journey.List(j, KIND), 0, "a record was left on an unkept route")
ns.db.settings.keepRoute = true

--------------------------------------------------------------------------
Section("the list's cap")

j[KIND] = nil
local capped = api.RegisterDetection("capped", Spec({ cap = 3 }))
local cappedKind = capped.kind
j[cappedKind] = nil
for i = 1, 6 do api.Detected("capped", { title = "book " .. i }) end
Eq(#Journey.List(j, cappedKind), 3, "the cap does not hold")
Eq(Journey.List(j, cappedKind)[1].title, "book 4", "the oldest did not go first")

-- A cap outside the limits is clamped, never taken as asked.
local huge = api.RegisterDetection("huge", Spec({ cap = 1e9 }))
Eq(Journey.LISTS[huge.kind].cap, External.LIMITS.cap.max, "a huge cap is taken as asked")
local tiny = api.RegisterDetection("tiny", Spec({ cap = -5 }))
Eq(Journey.LISTS[tiny.kind].cap, External.LIMITS.cap.min, "a negative cap is taken as asked")

ns.Print = Print
