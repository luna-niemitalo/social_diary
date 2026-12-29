# Adding your addon's detections to Social Diary

Social Diary watches a set of things itself and keeps each as a moment of
your journey: what killed you, a close call, a first, the end of a long
chain, a profession capped. If your addon watches something the diary does
not, this is how what it sees gets written in the same book, instead of
the player keeping two journals that each hold half an evening.

What comes through here is a **detection**: your addon saw something
happen, as the diary's own `Features/Deaths/Capture.lua` sees a killer. It
is ranked and chosen against the other moments of its spot. It is not a
note — `Features/Note/` is the player's own hand-writing, which outranks
everything and is never replaced — because filing an observation as
hand-writing would misstate where the line came from.

## The handshake

```lua
local diary = GetSocialDiary(1, "YourAddon")
```

`1` is the contract you wrote against, `"YourAddon"` your addon's name,
which every record you write is attributed to. You get the API, or `nil`
and a reason. Ask at `PLAYER_LOGIN`: before then the global may not exist,
and nothing says which of the two addons loads first.

The contract is raised only when a change would break an addon written
against the old one. A new optional field does not raise it.

## Registering a detection

Once, after the handshake:

```lua
diary.RegisterDetection("libraryBook", {
    icon    = "scroll",            -- one of diary.ICONS
    label   = "Library books",     -- the ticklist's row
    heading = "A book returned",   -- the tooltip's title
    line    = function(rec)        -- the words, written by you
        return ("Returned %s to the library."):format(rec.title)
    end,
    cap     = 100,                 -- optional: records kept on the route
    order   = 60,                  -- optional: sorts yours among other addons'
})
```

The diary then performs the real registrations on your behalf — the
route's list, the recap's moment, the mark on the plates — so you never
touch a registry and never draw anything.

`icon` names one of the sixteen pictures the diary drew for its free card;
`diary.ICONS` lists them (`quill`, `meeting`, `heart`, `home`, `tankard`,
`boot`, `mountain`, `scroll`, `question`, `chest`, `swords`, `skull`,
`paw`, `fish`, `hammer`, `music`). Never a texture path: an outside
detection is drawn by the diary's own pen.

`line` is yours because only your addon knows what its detection means.
The words go on the page, so write them in the diary's voice: British
English, sentence case, whole sentences, quiet — the rules are in
`.claude/skills/copywriter/SKILL.md`.

A spec is checked whole before anything registers, and a refusal says what
was expected and what came. Registering the same name again replaces it.

## Recording one

```lua
diary.Detected("libraryBook", {
    title = "The Green Hills of Stranglethorn",
    item  = itemID,
    t     = GetServerTime(),       -- optional: its own time, never ahead of now
    mapID = uiMapID, x = x, y = y, -- optional: where, else where the player is
})
```

The record's fields are yours to choose; `line` reads them back. Returns
the record as it was saved, or `nil` and a reason — nothing is written
when the player has switched your addon off, or while the route is not
being kept ("Keep my own route").

## What the boundary does to your record

Everything that crosses is checked, and the diary's interior then trusts
what it reads. Your table is never kept; a cleaned copy is:

- strings are stripped of escapes, so no colours, textures or links reach
  the page. A link's words are kept and its wrapping dropped, since an
  item link is a natural way to name a thing. Strings are clamped to 120
  bytes.
- numbers must be finite; `t` is clamped to now, because a record from the
  future sorts above everything and never ages out.
- booleans pass; functions, frames and anything else are dropped.
- a record holds at most 24 fields, and one level of lists inside it.
- `x` and `y` count only with a `mapID`, and only on a zone map.

## What you cannot choose

- **Your rank.** Every outside detection is light and ranks as filler: the
  diary's own moments always win the page, and yours fills what is left.
  `order` only sorts outside detections among themselves.
- **Your mark's shape.** The icon is one of the diary's own.
- **Your words' look.** `line` returns plain words.

These are deliberate. The registries behind this API are the diary's own,
and publishing them would freeze every spec as a public contract and hand
a third party a pen inside the plate.

## The player's switch

Each consumer gets a switch in _Settings > Integrations_, on by default
(installing your addon is the opt-in), listing what it adds. The setting
is per character, as the diary's settings are.

## Being a good guest

- Register once, at login, and record only what the player did.
- One detection a name: do not multiplex several kinds of event through
  one, or the ticklist cannot tell them apart.
- Keep `cap` honest. The default of 100 is plenty for something that
  happens once an evening.
- `line` runs while the page draws, inside a `pcall`: keep it cheap, and
  do not look anything up in it that you could have saved on the record.
