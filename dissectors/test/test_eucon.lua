-- Offline tests for eucon.lua: crafted payloads (shapes from docs/protocol-eucon.md) through the Wireshark stand-ins.
-- usage (repo root): lua dissectors/test/test_eucon.lua     V=1 prints the field trees. Exits non-zero on failure.

local dir = arg[0]:match("(.*/)") or "./"
local ws = dofile(dir .. "wsapi.lua")
dofile(dir .. "../eucon.lua")

local BRIDGE_PORT = 50777
local EXTRA_PORT = 51251                 -- the iPad's SRV port in E1
local p = ws.tables["tcp.port"][BRIDGE_PORT]

-- Payloads. Spaces are cosmetic.
local TOUCH_ON  = "82 000003 00000001 0000000c 00000001"            -- E3: obj 1 fader touch = 1
local FADER     = "82 000000 0000001b 00000009 000002ee"            -- obj 27 fader = 750 (unity)
local PAN_NEG   = "82 000000 00000001 0000002c ffffff77"            -- E5: pan gesture value -137
local NAME      = "86 000000 00000001 0000000b 0000001c 00000008" .. "2020312e33206442"   -- obj 1 param 11 "  1.3 dB"
local METERS    = "9a 01 0000 00000038"
    .. "10010000 00000001 0800300f fffff831 00ababab"               -- ch1 -19.99 dB (E6)
    .. "10030000 10000001 18000001 80000000 00000098 000000e8 000000e8"   -- ch1 GR 152 (E8)
local PLAY      = "00 06 01 00 00000001"                            -- E11 play
local GOODBYE   = "23 000000"
local KNOB      = "8d 02 00 03 00 f88d98 0000000000000000 000001f4" -- knob 3 value 500, iPad ctx
local LABEL     = "8e 67 00 01 000000000000000000000000 0000001f 00000007" .. "4c6f204761696e"   -- name 00/1 "Lo Gain"
local COUNTER   = "80 14 01 00 00000014 00000008" .. "313a30362e333133"   -- counter "1:06.313"
local LEVELS    = "95 000000 00000014 00000002 55010000 d5020000"   -- obj 1 = 85; obj 2 = 85 + clip
local SLOT      = "88 d5e105 00000018 00000002 ffffffff 00000003 00000000"
local HEARTBEAT = "03 000000"

local failures, checks = 0, 0
local function check(label, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(string.format("FAIL %s: got %s, want %s", label, tostring(got), tostring(want)))
    end
end

local function dissect(hex, dissector)
    ws.experts = {}
    local bytes = ws.from_hex(hex)
    local pinfo, tree = { cols = {} }, ws.tree()
    local consumed = (dissector or p.dissector)(ws.range(bytes), pinfo, tree)
    return tree, pinfo, consumed, #bytes
end

local function vals(tree, abbr)
    local out = {}
    for _, v in ipairs(ws.values(tree, abbr)) do out[#out + 1] = tostring(v) end
    return table.concat(out, ",")
end

-- (a) two messages in one segment
do
    local tree, pinfo, consumed, len = dissect(TOUCH_ON .. FADER)
    check("a: messages", #tree.children, 2)
    check("a: consumed", consumed, len)
    check("a: params", vals(tree, "eucon.param"), "12,9")
    check("a: values", vals(tree, "eucon.value"), "1,750")
    check("a: info", pinfo.cols.info, "control obj 1 fader touch = 1; control obj 27 fader = 750")
    check("a: no desegment", pinfo.desegment_len, nil)
end

-- (b) a message split across segments
do
    local name = NAME:gsub(" ", "")
    local _, pinfo = dissect(name:sub(1, 2 * 10))                       -- length field (offset 12) not in yet
    check("b: one-more-segment", pinfo.desegment_len, DESEGMENT_ONE_MORE_SEGMENT)
    check("b: offset 0", pinfo.desegment_offset, 0)
    local tree
    tree, pinfo = dissect(FADER .. name:sub(1, 2 * 22))                 -- whole 0x82, then 22 of the 28-byte 0x86
    check("b: first message decoded", vals(tree, "eucon.value"), "750")
    check("b: offset after 0x82", pinfo.desegment_offset, 16)
    check("b: bytes still needed", pinfo.desegment_len, 6)
    tree, pinfo = dissect(name)                                         -- reassembled
    check("b: reassembled text", vals(tree, "eucon.text"), "  1.3 dB")
end

-- (c) 0x82 fader + signed value
do
    local tree = dissect(FADER)
    check("c: flags", vals(tree, "eucon.flags"), "0")
    check("c: obj", vals(tree, "eucon.obj"), "27")
    check("c: param", vals(tree, "eucon.param"), "9")
    check("c: value", vals(tree, "eucon.value"), "750")
    check("c: signed pan", vals(dissect(PAN_NEG), "eucon.value"), "-137")
end

-- (d) 0x86 name
do
    local tree, pinfo = dissect(NAME)
    check("d: len", vals(tree, "eucon.len"), "28")
    check("d: obj", vals(tree, "eucon.obj"), "1")
    check("d: param", vals(tree, "eucon.text.param"), "11")
    check("d: strlen", vals(tree, "eucon.strlen"), "8")
    check("d: text", vals(tree, "eucon.text"), "  1.3 dB")
    check("d: info", pinfo.cols.info, 'control text obj 1 fader readout "  1.3 dB"')
end

-- (e) 0x9a meter container
do
    local tree, pinfo = dissect(METERS)
    check("e: sub", vals(tree, "eucon.sub"), "1")
    check("e: record kinds", vals(tree, "eucon.meter.kind"), "1,3")
    check("e: objects", vals(tree, "eucon.meter.obj"), "1,268435457")
    check("e: level", vals(tree, "eucon.meter.level"), "-1999")
    check("e: level byte", vals(tree, "eucon.meter.sample"), "171")
    check("e: gain reduction", vals(tree, "eucon.meter.gr"), "152")
    check("e: info", pinfo.cols.info, "container meters, 2 records")
    check("e: no experts", #ws.experts, 0)
end

-- other decoded types
do
    local tree, pinfo = dissect(PLAY .. GOODBYE .. KNOB .. LABEL .. COUNTER .. LEVELS .. SLOT)
    check("x: messages", #tree.children, 7)
    check("x: transport", vals(tree, "eucon.transport"), "1")
    check("x: transport sub", vals(tree, "eucon.transport.sub"), "0")
    check("x: lead", vals(tree, "eucon.lead"), "0,35,141,142,128,149,136")
    check("x: knob kind", vals(tree, "eucon.knob.kind"), "2")
    check("x: knob ctx", vals(tree, "eucon.knob.ctx"), tostring(0xf88d98))
    check("x: knob/label idx", vals(tree, "eucon.idx"), "3,1")
    check("x: texts", vals(tree, "eucon.text"), "Lo Gain,1:06.313")
    check("x: counter mode", vals(tree, "eucon.counter_mode"), "1")
    check("x: levels", vals(tree, "eucon.levels.level"), "85,85")
    check("x: clip", vals(tree, "eucon.levels.clip"), "false,true")
    check("x: level objs", vals(tree, "eucon.levels.obj"), "1,2")
    check("x: slot", vals(tree, "eucon.slot.type") .. "/" .. vals(tree, "eucon.slot"), "2/3")
    check("x: info truncated", pinfo.cols.info,
        'state record transport play command = 1; goodbye; knob/view value grp 0 idx 3 = 500; label name 00/1 "Lo Gain" (+3 more)')
end

-- unknown lead: rest shown raw with an expert note
do
    local tree, pinfo, consumed, len = dissect(FADER .. "7f010203")
    check("u: messages", #tree.children, 2)
    check("u: consumed", consumed, len)
    check("u: expert", ws.experts[1], "eucon.unframed")
    check("u: info", pinfo.cols.info, "control obj 27 fader = 750; unframed 0x7f")
end

-- heuristic: >= 3 framed messages, zero fill rejected; accepted payloads bind the conversation
do
    local heur = ws.heuristics.tcp
    local function accepts(hex)
        local pinfo = { cols = {} }
        local ok = heur(ws.range(ws.from_hex(hex)), pinfo, ws.tree())
        return ok, pinfo
    end
    local ok, pinfo = accepts(TOUCH_ON .. FADER .. NAME)
    check("h: three messages", ok, true)
    check("h: conversation bound", pinfo.conversation, p)
    check("h: two messages", (accepts(TOUCH_ON .. FADER)), false)
    check("h: heartbeat only", (accepts(HEARTBEAT)), false)
    check("h: zero fill", (accepts(string.rep("00", 64))), false)
    check("h: unknown lead", (accepts("7f" .. string.rep("01", 40))), false)
    check("h: split third message", (accepts(TOUCH_ON .. FADER .. NAME:sub(1, 30))), false)
end

-- port registration and the extra-port preference
do
    check("p: default port", ws.tables["tcp.port"][BRIDGE_PORT], p)
    p.prefs.extra_port = EXTRA_PORT
    p.prefs_changed()
    check("p: extra port", ws.tables["tcp.port"][EXTRA_PORT], p)
    p.prefs.extra_port = 0
    p.prefs_changed()
    check("p: extra port removed", ws.tables["tcp.port"][EXTRA_PORT], nil)
    check("p: default kept", ws.tables["tcp.port"][BRIDGE_PORT], p)
end

print(string.format("eucon: %d checks, %d failures", checks, failures))
os.exit(failures == 0 and 0 or 1)
