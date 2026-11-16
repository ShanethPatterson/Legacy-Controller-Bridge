-- D-Command L2 protocol dissector (ethertype 0x885F).
-- Field semantics follow docs/protocol-dcommand.md; names ending in "?" are HYPOTHESES.
-- Install: copy to ~/.local/lib/wireshark/plugins/ (or Wireshark > About > Folders > Personal Lua Plugins).

local ETHERTYPE_DCMD = 0x885F
local HEADER_LEN = 16
local SYSEX_START = 0xF0

local p = Proto("dcmd", "D-Command")

local msg_types = {
    [0x00] = "data",
    [0x02] = "data, separate seq space?",
    [0xa0] = "ack?",
    [0xb0] = "host discovery?",
    [0xe0] = "device announce (unbound)?",
    [0xe1] = "device announce (bound to host)?",
    [0xe2] = "host session control A?",
    [0xe3] = "host session control B?",
}

local f = {
    len      = ProtoField.uint16("dcmd.len", "Length", base.DEC),
    cksum    = ProtoField.uint16("dcmd.cksum", "Checksum (16-bit sum of body)", base.HEX),
    seq      = ProtoField.uint32("dcmd.seq", "Seq", base.DEC),
    ack      = ProtoField.uint32("dcmd.ack", "Ack", base.DEC),
    rsvd     = ProtoField.uint16("dcmd.rsvd", "Reserved?", base.HEX),
    mtype    = ProtoField.uint8("dcmd.type", "Type", base.HEX, msg_types),
    count    = ProtoField.uint8("dcmd.count", "Record count", base.DEC),
    body     = ProtoField.bytes("dcmd.body", "Body"),
    peer     = ProtoField.ether("dcmd.announce.peer", "Bound host MAC?"),
    version  = ProtoField.stringz("dcmd.announce.version", "Version string"),
    name     = ProtoField.stringz("dcmd.announce.name", "Unit name"),
    sysex    = ProtoField.bytes("dcmd.sysex", "MIDI SysEx?"),
    rec      = ProtoField.bytes("dcmd.rec", "Record"),
    rec_kind = ProtoField.uint8("dcmd.rec.kind", "Kind", base.HEX),
    rec_len  = ProtoField.uint8("dcmd.rec.len", "Record length", base.DEC),
    rec_a    = ProtoField.uint8("dcmd.rec.addr_a", "Addr A (strip?)", base.HEX),
    rec_b    = ProtoField.uint8("dcmd.rec.addr_b", "Addr B (control?)", base.HEX),
    rec_val  = ProtoField.bytes("dcmd.rec.value", "Value"),
    rec_text = ProtoField.string("dcmd.rec.text", "Text?"),
    rec_delta = ProtoField.int8("dcmd.rec.delta", "Encoder delta?", base.DEC),
    rec_ring = ProtoField.uint32("dcmd.rec.ring", "LED ring bitmask?", base.HEX),
    rec_7seg = ProtoField.string("dcmd.rec.sevenseg", "7-segment glyphs?"),
    rec_fader = ProtoField.uint16("dcmd.rec.fader", "Fader position (10-bit)", base.DEC),
    meter      = ProtoField.bytes("dcmd.meter", "Meter strip slot"),
    meter_bar  = ProtoField.uint32("dcmd.meter.bar", "Bar (thermometer bitmask)", base.HEX),
    meter_peak = ProtoField.uint32("dcmd.meter.peak", "Peak hold bitmask", base.HEX),
}
p.fields = f

local ef_cksum = ProtoExpert.new("dcmd.cksum.bad", "Checksum mismatch", expert.group.CHECKSUM, expert.severity.ERROR)
local ef_walk = ProtoExpert.new("dcmd.rec.bad", "Record walk did not match length/count", expert.group.MALFORMED, expert.severity.WARN)
p.experts = { ef_cksum, ef_walk }

local KIND_TEXT = 0x05      -- [kind][len][a][b][flag][6 ASCII chars]
local TEXT_OFFSET = 5
local KIND_ENCODER = 0x02   -- len 5 unit->host: value = 0x40 + delta
local ENCODER_LEN = 5
local ENCODER_BIAS = 0x40
local KIND_RING = 0x04      -- len 8: u32 one-hot ring bitmask
local RING_LEN = 8
local KIND_FADER_POS = 0x01   -- unit->host
local KIND_FADER_MOTOR = 0x03 -- host->unit
local FADER_LEN = 6           -- [kind][len][strip][00][lo 2 bits][hi 8 bits]
local TYPE_METER = 0x02
local METER_HEADER_LEN = 4    -- body bytes before strip slot 0
local METER_STRIDE = 16       -- [bar u32][peak u32][8 bytes unknown]
local SEVENSEG_LEN = 13     -- kind 0x02 host->unit: [a][b] then glyph bytes
local SEVENSEG_FIRST = 5

-- Standard abcdefg segment encodings (bit 6 = a ... bit 0 = g).
local SEVENSEG = {
    [0x7e] = "0", [0x30] = "1", [0x6d] = "2", [0x79] = "3", [0x33] = "4",
    [0x5b] = "5", [0x5f] = "6", [0x70] = "7", [0x7f] = "8", [0x7b] = "9", [0x00] = " ",
}

local function decode_7seg(r)
    local out = {}
    for i = 0, r:len() - 1 do out[#out + 1] = SEVENSEG[r(i, 1):uint()] or "?" end
    return table.concat(out)
end

local function dissect_records(body, tree, count)
    local off, n = 0, 0
    while off + 2 <= body:len() do
        local rlen = body(off + 1, 1):uint()
        if rlen < 2 or off + rlen > body:len() then break end
        local r = body(off, rlen)
        local rt = tree:add(f.rec, r)
        rt:add(f.rec_kind, r(0, 1))
        rt:add(f.rec_len, r(1, 1))
        if rlen >= 4 then
            rt:add(f.rec_a, r(2, 1))
            rt:add(f.rec_b, r(3, 1))
        end
        if rlen > 4 then rt:add(f.rec_val, r(4)) end
        local kind = r(0, 1):uint()
        if kind == KIND_TEXT and rlen > TEXT_OFFSET then
            rt:add(f.rec_text, r(TEXT_OFFSET))
            rt:append_text(string.format(' "%s"', r(TEXT_OFFSET):string()))
        elseif kind == KIND_ENCODER and rlen == ENCODER_LEN then
            local delta = r(4, 1):uint() - ENCODER_BIAS
            rt:add(f.rec_delta, r(4, 1), delta)
            rt:append_text(string.format(" delta %+d", delta))
        elseif kind == KIND_ENCODER and rlen == SEVENSEG_LEN then
            local glyphs = decode_7seg(r(SEVENSEG_FIRST))
            rt:add(f.rec_7seg, r(SEVENSEG_FIRST), glyphs)
            rt:append_text(string.format(' 7seg "%s"', glyphs))
        elseif (kind == KIND_FADER_POS or kind == KIND_FADER_MOTOR) and rlen == FADER_LEN then
            local pos = r(5, 1):uint() * 4 + r(4, 1):uint()
            rt:add(f.rec_fader, r(4, 2), pos)
            rt:append_text(string.format(" %s %d/1023", kind == KIND_FADER_POS and "fader" or "motor", pos))
        elseif kind == KIND_RING and rlen == RING_LEN then
            rt:add(f.rec_ring, r(4, 4))
        end
        off, n = off + rlen, n + 1
    end
    if off ~= body:len() or n ~= count then tree:add_proto_expert_info(ef_walk) end
end

local function dissect_meters(body, tree)
    local strip = 0
    for off = METER_HEADER_LEN, body:len() - METER_STRIDE, METER_STRIDE do
        local slot = body(off, METER_STRIDE)
        local bar, peak = slot(0, 4):uint(), slot(4, 4):uint()
        if bar ~= 0 or peak ~= 0 then
            local st = tree:add(f.meter, slot)
            st:append_text(string.format(" strip %d", strip))
            st:add(f.meter_bar, slot(0, 4))
            st:add(f.meter_peak, slot(4, 4))
        end
        strip = strip + 1
    end
end

local function dissect_announce(body, tree)
    tree:add(f.peer, body(0, 6))
    local voff = 14
    local version = body(voff):stringz()
    tree:add(f.version, body(voff, #version + 1))
    local noff = voff + #version + 1
    if noff < body:len() then tree:add(f.name, body(noff)) end
end

function p.dissector(tvb, pinfo, root)
    if tvb:len() < HEADER_LEN then return 0 end
    local len = tvb(0, 2):uint()
    if len < HEADER_LEN or len > tvb:len() then return 0 end
    pinfo.cols.protocol = "D-CMD"

    local t = root:add(p, tvb(0, len))
    local mtype, count = tvb(14, 1):uint(), tvb(15, 1):uint()
    local body = tvb(HEADER_LEN, len - HEADER_LEN)

    t:add(f.len, tvb(0, 2))
    local ck = t:add(f.cksum, tvb(2, 2))
    local sum = 0
    for i = 0, body:len() - 1 do sum = sum + body(i, 1):uint() end
    if sum % 0x10000 ~= tvb(2, 2):uint() then ck:add_proto_expert_info(ef_cksum) end
    t:add(f.seq, tvb(4, 4))
    t:add(f.ack, tvb(8, 4))
    t:add(f.rsvd, tvb(12, 2))
    t:add(f.mtype, tvb(14, 1))
    t:add(f.count, tvb(15, 1))

    pinfo.cols.info = string.format("%s seq=%d ack=%d n=%d",
        msg_types[mtype] or string.format("type 0x%02x", mtype), tvb(4, 4):uint(), tvb(8, 4):uint(), count)

    if body:len() == 0 then return len end
    local bt = t:add(f.body, body)
    if mtype == 0xe0 or mtype == 0xe1 then
        dissect_announce(body, bt)
    elseif mtype == 0x00 and body(0, 1):uint() == SYSEX_START then
        bt:add(f.sysex, body)
    elseif mtype == 0x00 then
        dissect_records(body, bt, count)
    elseif mtype == TYPE_METER then
        dissect_meters(body, bt)
    end
    return len
end

DissectorTable.get("ethertype"):add(ETHERTYPE_DCMD, p)
