-- EUCON stream dissector (EuControl <-> control surface, TCP).
-- Framing mirrors bridge/eucon/framing.py exactly (lead byte decides the size, u32 big-endian lengths).
-- Field semantics follow docs/protocol-eucon.md; names ending in "?" are HYPOTHESES there.
-- Registers on TCP port 50777 (the bridge), an optional extra port (Preferences > Protocols > EUCON), and a TCP
-- heuristic for iPad sessions on ephemeral ports. Install like dcommand.lua (personal Lua plugins folder).
-- Test (from the repo root): lua dissectors/test/test_eucon.lua   (V=1 prints the field trees)

local DEFAULT_PORT = 50777
local MIN_MESSAGE_LEN = 4
local LEN_FIELD_SIZE = 4
local NEED_MORE = -1                    -- message_length(): the length field itself is not in yet
local HEURISTIC_MIN_MESSAGES = 3
local INFO_MAX_MESSAGES = 4

-- Keep in sync with bridge/eucon/framing.py.
local FIXED_LEN = {
    [0x00] = 8, [0x03] = 4, [0x04] = 4, [0x0c] = 4, [0x23] = 4, [0x0a] = 80, [0x82] = 16, [0x83] = 12, [0x8d] = 20,
    [0x90] = 52, [0x93] = 12, [0x99] = 12,
}
local LEN_FIELD = {                     -- u32 total size at this offset
    [0x80] = 4, [0x84] = 4, [0x88] = 4, [0x89] = 4, [0x87] = 4, [0x8a] = 4, [0x8b] = 4, [0x8c] = 4, [0x95] = 4,
    [0x9a] = 4, [0x9b] = 4, [0x9c] = 4, [0x9e] = 4, [0x9f] = 4, [0x0b] = 4, [0x0d] = 4,
    [0x86] = 12, [0x8e] = 16, [0x8f] = 20,
}
local HEADER_PLUS_LEN = { [0x96] = { header = 16, len_offset = 12 } }

local LEAD_STATE = 0x00                 -- [grp][idx][sub][u32 value]; group 0 never occurs aligned (doc "Framing")
local TRANSPORT_GROUP = 0x06
local COUNTER_SUB = 0x14                -- 80 14: transport counter text
local METER_CONTAINER_SUB = 0x01
local CONTAINER_HEADER_LEN = 8
local METER_RECORD_LEAD = 0x10
local METER_RECORD_LEN = { [0x01] = 20, [0x02] = 24, [0x03] = 28 }
local METER_MONO, METER_GR = 0x01, 0x03
local LEVEL_SAMPLE_OFFSETS = { [0x01] = { 17 }, [0x02] = { 17, 21 } }   -- level byte inside [00][lvl][?][?]
local GR_OBJECT_BASE = 0x10000000
local LEVEL_COUNT_OFFSET, LEVEL_ENTRIES_OFFSET, LEVEL_ENTRY_LEN = 8, 12, 4

local p = Proto("eucon", "EUCON")

local leads = {
    [0x00] = "state record", [0x03] = "heartbeat", [0x04] = "0x04?", [0x0a] = "client hello", [0x0b] = "surface reply",
    [0x0c] = "session counter", [0x0d] = "device descriptor?", [0x23] = "goodbye", [0x80] = "string",
    [0x82] = "control", [0x86] = "control text", [0x87] = "track snapshot start?", [0x88] = "slot registration",
    [0x89] = "icon/image?", [0x8d] = "knob/view", [0x8e] = "label", [0x8f] = "label/definition?",
    [0x95] = "level stream", [0x99] = "focus change", [0x9a] = "container",
}

local control_params = {
    [2] = "subscribe", [3] = "meter enable", [9] = "fader", [12] = "fader touch", [13] = "mute", [14] = "solo",
    [15] = "rec enable", [17] = "focus", [18] = "select", [19] = "input monitor", [20] = "automation",
    [27] = "track colour?", [44] = "pan", [46] = "pan touch", [47] = "right pan", [65] = "pan position",
    [89] = "reset",
}
local text_params = {
    [8] = "track name", [11] = "fader readout", [30] = "track number", [45] = "pan text", [48] = "right pan text",
}
local knob_kinds = {
    [0x00] = "touch", [0x01] = "push/page", [0x02] = "value", [0x06] = "0x06 (plug-in page?)", [0x08] = "select",
    [0x09] = "in", [0x0a] = "0x0a (view?)", [0x0b] = "enter channel", [0x64] = "position",
}
local label_subs = { [0x66] = "value text", [0x67] = "name" }
local state_groups = { [TRANSPORT_GROUP] = "transport" }
local transport_buttons = { [0x01] = "play", [0x02] = "stop", [0x03] = "fast forward", [0x04] = "rewind", [0x06] = "loop" }
local transport_subs = { [0x00] = "command", [0x01] = "state" }
local slot_types = { [2] = "fader strips?", [3] = "knobs?" }
local meter_kinds = { [0x01] = "mono level", [0x02] = "stereo level?", [0x03] = "gain reduction" }

local f = {
    lead        = ProtoField.uint8("eucon.lead", "Lead", base.HEX, leads),
    len         = ProtoField.uint32("eucon.len", "Length", base.DEC),
    payload_len = ProtoField.uint32("eucon.payload_len", "Payload length", base.DEC),
    raw         = ProtoField.bytes("eucon.raw", "Data"),
    flags       = ProtoField.uint24("eucon.flags", "Flags (meaning unknown)", base.HEX),
    obj         = ProtoField.uint32("eucon.obj", "Object", base.DEC),
    param       = ProtoField.uint32("eucon.param", "Parameter", base.DEC, control_params),
    value       = ProtoField.int32("eucon.value", "Value", base.DEC),
    text_param  = ProtoField.uint32("eucon.text.param", "Parameter", base.DEC, text_params),
    strlen      = ProtoField.uint32("eucon.strlen", "String length", base.DEC),
    text        = ProtoField.string("eucon.text", "Text"),
    sub         = ProtoField.uint8("eucon.sub", "Sub", base.HEX),
    counter_mode = ProtoField.uint8("eucon.counter_mode", "Counter mode? (00 bars|beats, 01 min:sec)", base.HEX),
    knob_kind   = ProtoField.uint8("eucon.knob.kind", "Kind", base.HEX, knob_kinds),
    grp         = ProtoField.uint8("eucon.grp", "Group", base.HEX),
    idx         = ProtoField.uint8("eucon.idx", "Index", base.DEC),
    ctx         = ProtoField.uint24("eucon.knob.ctx", "Context (surface handle?)", base.HEX),
    label_sub   = ProtoField.uint8("eucon.label.sub", "Sub", base.HEX, label_subs),
    rec_grp     = ProtoField.uint8("eucon.rec.grp", "Group", base.HEX, state_groups),
    rec_idx     = ProtoField.uint8("eucon.rec.idx", "Index", base.HEX),
    rec_sub     = ProtoField.uint8("eucon.rec.sub", "Sub", base.HEX),
    rec_value   = ProtoField.uint32("eucon.rec.value", "Value", base.DEC),
    transport   = ProtoField.uint8("eucon.transport", "Transport button", base.HEX, transport_buttons),
    transport_sub = ProtoField.uint8("eucon.transport.sub", "Direction", base.HEX, transport_subs),
    meter       = ProtoField.bytes("eucon.meter", "Meter record"),
    meter_kind  = ProtoField.uint8("eucon.meter.kind", "Kind", base.HEX, meter_kinds),
    meter_obj   = ProtoField.uint32("eucon.meter.obj", "Object", base.HEX),
    meter_level = ProtoField.int32("eucon.meter.level", "Level (1/100 dB)", base.DEC),
    meter_sample = ProtoField.uint8("eucon.meter.sample", "Level byte (2 x stream level + 1)", base.DEC),
    meter_gr    = ProtoField.uint32("eucon.meter.gr", "Gain reduction (255 = none)", base.DEC),
    level_count = ProtoField.uint32("eucon.levels.count", "Count", base.DEC),
    level       = ProtoField.bytes("eucon.levels.entry", "Level entry"),
    level_value = ProtoField.uint8("eucon.levels.level", "Level (85 = -20 dBFS, 127 = 0 dBFS)", base.DEC, nil, 0x7f),
    level_clip  = ProtoField.bool("eucon.levels.clip", "Clip", 8, nil, 0x80),
    level_obj   = ProtoField.uint8("eucon.levels.obj", "Object", base.DEC),
    slot_id     = ProtoField.uint24("eucon.slot.id", "View id (surface-chosen)", base.HEX),
    slot_type   = ProtoField.uint32("eucon.slot.type", "Type", base.DEC, slot_types),
    slot_flag   = ProtoField.uint32("eucon.slot.flag", "Flag (ffffffff or 0)", base.HEX),
    slot        = ProtoField.uint32("eucon.slot", "Slot", base.DEC),
}
p.fields = f

local ef_unframed = ProtoExpert.new("eucon.unframed", "Unknown lead byte: cannot frame the rest of the segment",
    expert.group.MALFORMED, expert.severity.WARN)
local ef_short = ProtoExpert.new("eucon.short", "Message shorter than its layout", expert.group.MALFORMED,
    expert.severity.WARN)
local ef_walk = ProtoExpert.new("eucon.meter.bad", "Meter records did not fill the container", expert.group.MALFORMED,
    expert.severity.WARN)
p.experts = { ef_unframed, ef_short, ef_walk }

-- Size of the message at `off`: its length (may run past the buffer), NEED_MORE, or nil (unknown lead / bad length).
local function message_length(tvb, off)
    local lead, avail = tvb(off, 1):uint(), tvb:len() - off
    if FIXED_LEN[lead] then return FIXED_LEN[lead] end
    local n
    local hp = HEADER_PLUS_LEN[lead]
    if LEN_FIELD[lead] then
        if avail < LEN_FIELD[lead] + LEN_FIELD_SIZE then return NEED_MORE end
        n = tvb(off + LEN_FIELD[lead], LEN_FIELD_SIZE):uint()
    elseif hp then
        if avail < hp.header then return NEED_MORE end
        n = hp.header + tvb(off + hp.len_offset, LEN_FIELD_SIZE):uint()
    else
        return nil
    end
    return n >= MIN_MESSAGE_LEN and n or nil
end

local function name(table_, v, fmt) return table_[v] or string.format(fmt or "0x%02x", v) end

-- [u32 strlen][text] at strlen_off; returns the text (control characters blanked for the summary).
local function add_text(m, t, strlen_off)
    local text_off = strlen_off + LEN_FIELD_SIZE
    t:add(f.strlen, m(strlen_off, LEN_FIELD_SIZE))
    local n = math.min(m(strlen_off, LEN_FIELD_SIZE):uint(), m:len() - text_off)
    if n <= 0 then return "" end
    t:add(f.text, m(text_off, n))
    return (m(text_off, n):stringz():gsub("%c", " "))
end

local function dissect_meters(m, t)
    local off, count = CONTAINER_HEADER_LEN, 0
    while off + 2 <= m:len() and m(off, 1):uint() == METER_RECORD_LEAD do
        local kind = m(off + 1, 1):uint()
        local rlen = METER_RECORD_LEN[kind]
        if not rlen or off + rlen > m:len() then break end
        local r = m(off, rlen)
        local rt = t:add(f.meter, r)
        rt:add(f.meter_kind, r(1, 1))
        rt:add(f.meter_obj, r(4, 4))
        local obj = r(4, 4):uint()
        if kind == METER_GR then
            rt:add(f.meter_gr, r(16, 4))
            rt:append_text(string.format(" GR obj %d = %d", obj - GR_OBJECT_BASE, r(16, 4):uint()))
        else
            if kind == METER_MONO then
                rt:add(f.meter_level, r(12, 4))
                rt:append_text(string.format(" obj %d %.2f dB", obj, r(12, 4):int() / 100))
            end
            for _, so in ipairs(LEVEL_SAMPLE_OFFSETS[kind]) do rt:add(f.meter_sample, r(so, 1)) end
        end
        off, count = off + rlen, count + 1
    end
    if off ~= m:len() then
        t:add(f.raw, m(off))
        t:add_proto_expert_info(ef_walk)
    end
    return string.format("meters, %d records", count)
end

-- Each decoder adds fields after the lead/length and returns a short summary. min = shortest valid message.
local decoders = {
    [0x82] = { min = 16, fn = function(m, t)
        t:add(f.flags, m(1, 3))
        t:add(f.obj, m(4, 4))
        t:add(f.param, m(8, 4))
        t:add(f.value, m(12, 4))
        return string.format("obj %d %s = %d", m(4, 4):uint(), name(control_params, m(8, 4):uint(), "param %d"),
            m(12, 4):int())
    end },
    [0x86] = { min = 20, fn = function(m, t)
        t:add(f.obj, m(4, 4))
        t:add(f.text_param, m(8, 4))
        local text = add_text(m, t, 16)
        return string.format('obj %d %s "%s"', m(4, 4):uint(), name(text_params, m(8, 4):uint(), "param %d"), text)
    end },
    [0x8d] = { min = 20, fn = function(m, t)
        t:add(f.knob_kind, m(1, 1))
        t:add(f.grp, m(2, 1))
        t:add(f.idx, m(3, 1))
        t:add(f.ctx, m(5, 3))
        t:add(f.value, m(16, 4))
        return string.format("%s grp %d idx %d = %d", name(knob_kinds, m(1, 1):uint()), m(2, 1):uint(),
            m(3, 1):uint(), m(16, 4):int())
    end },
    [0x8e] = { min = 24, fn = function(m, t)
        t:add(f.label_sub, m(1, 1))
        t:add(f.grp, m(2, 1))
        t:add(f.idx, m(3, 1))
        local text = add_text(m, t, 20)
        return string.format('%s %02x/%d "%s"', name(label_subs, m(1, 1):uint()), m(2, 1):uint(), m(3, 1):uint(), text)
    end },
    [0x80] = { min = 12, fn = function(m, t)
        local sub = m(1, 1):uint()
        t:add(f.sub, m(1, 1))
        if sub == COUNTER_SUB then t:add(f.counter_mode, m(2, 1)) end
        local text = add_text(m, t, 8)
        return string.format('%s"%s"', sub == COUNTER_SUB and "counter " or "", text)
    end },
    [LEAD_STATE] = { min = 8, fn = function(m, t)
        local grp = m(1, 1):uint()
        t:add(f.rec_grp, m(1, 1))
        if grp == TRANSPORT_GROUP then
            t:add(f.transport, m(2, 1))
            t:add(f.transport_sub, m(3, 1))
            t:add(f.rec_value, m(4, 4))
            return string.format("transport %s %s = %d", name(transport_buttons, m(2, 1):uint()),
                name(transport_subs, m(3, 1):uint()), m(4, 4):uint())
        end
        t:add(f.rec_idx, m(2, 1))
        t:add(f.rec_sub, m(3, 1))
        t:add(f.rec_value, m(4, 4))
        return string.format("%02x %02x %02x = %d", grp, m(2, 1):uint(), m(3, 1):uint(), m(4, 4):uint())
    end },
    [0x9a] = { min = CONTAINER_HEADER_LEN, fn = function(m, t)
        t:add(f.sub, m(1, 1))
        if m(1, 1):uint() == METER_CONTAINER_SUB then return dissect_meters(m, t) end
        if m:len() > CONTAINER_HEADER_LEN then t:add(f.raw, m(CONTAINER_HEADER_LEN)) end
        return string.format("sub 0x%02x", m(1, 1):uint())
    end },
    [0x95] = { min = LEVEL_ENTRIES_OFFSET, fn = function(m, t)
        t:add(f.level_count, m(LEVEL_COUNT_OFFSET, 4))
        local count = math.min(m(LEVEL_COUNT_OFFSET, 4):uint(), math.floor((m:len() - LEVEL_ENTRIES_OFFSET) / LEVEL_ENTRY_LEN))
        for i = 0, count - 1 do
            local e = m(LEVEL_ENTRIES_OFFSET + i * LEVEL_ENTRY_LEN, LEVEL_ENTRY_LEN)
            local et = t:add(f.level, e)
            et:add(f.level_value, e(0, 1))
            et:add(f.level_clip, e(0, 1))
            et:add(f.level_obj, e(1, 1))
        end
        return string.format("%d levels", count)
    end },
    [0x88] = { min = 24, fn = function(m, t)
        t:add(f.slot_id, m(1, 3))
        t:add(f.slot_type, m(8, 4))
        t:add(f.slot_flag, m(12, 4))
        t:add(f.slot, m(16, 4))
        return string.format("view %06x %s slot %d", m(1, 3):uint(), name(slot_types, m(8, 4):uint(), "type %d"),
            m(16, 4):uint())
    end },
}

local function dissect_message(m, root)
    local lead = m(0, 1):uint()
    local t = root:add(p, m)
    t:add(f.lead, m(0, 1))
    if LEN_FIELD[lead] then t:add(f.len, m(LEN_FIELD[lead], LEN_FIELD_SIZE)) end
    if HEADER_PLUS_LEN[lead] then t:add(f.payload_len, m(HEADER_PLUS_LEN[lead].len_offset, LEN_FIELD_SIZE)) end
    local d = decoders[lead]
    local detail
    if d and m:len() >= d.min then
        detail = d.fn(m, t)
    else
        if d then t:add_proto_expert_info(ef_short) end
        if m:len() > 1 then t:add(f.raw, m(1)) end
    end
    local summary = name(leads, lead) .. (detail and (" " .. detail) or "")
    t:append_text(string.format(", %s (%d B)", summary, m:len()))
    return summary
end

function p.dissector(tvb, pinfo, root)
    local off, total, summaries = 0, tvb:len(), {}
    while off < total do
        local n = message_length(tvb, off)
        if n == NEED_MORE or (n and off + n > total) then
            pinfo.desegment_offset = off
            pinfo.desegment_len = n == NEED_MORE and DESEGMENT_ONE_MORE_SEGMENT or off + n - total
            break
        end
        if not n then
            local t = root:add(p, tvb(off))
            t:add(f.lead, tvb(off, 1))
            t:add(f.raw, tvb(off))
            t:add_proto_expert_info(ef_unframed)
            summaries[#summaries + 1] = string.format("unframed 0x%02x", tvb(off, 1):uint())
            break
        end
        summaries[#summaries + 1] = dissect_message(tvb(off, n), root)
        off = off + n
    end
    if #summaries > 0 then
        pinfo.cols.protocol = "EUCON"
        local shown = { table.unpack(summaries, 1, math.min(#summaries, INFO_MAX_MESSAGES)) }
        local more = #summaries - #shown
        pinfo.cols.info = table.concat(shown, "; ") .. (more > 0 and string.format(" (+%d more)", more) or "")
    end
    return total
end

-- Accept a payload whose first HEURISTIC_MIN_MESSAGES messages frame completely (cf. find_sync in analysis/eucon.py).
local function heuristic(tvb, pinfo, root)
    local off = 0
    for _ = 1, HEURISTIC_MIN_MESSAGES do
        if off >= tvb:len() then return false end
        local n = message_length(tvb, off)
        if not n or n == NEED_MORE or off + n > tvb:len() then return false end
        -- zero-filled data frames as 0x00 records; real ones never have group 0
        if tvb(off, 1):uint() == LEAD_STATE and tvb(off + 1, 1):uint() == 0 then return false end
        off = off + n
    end
    pinfo.conversation = p
    p.dissector(tvb, pinfo, root)
    return true
end

p.prefs.extra_port = Pref.uint("Extra TCP port", 0,
    "Also decode this TCP port as EUCON (0 = none). Surfaces listen on the port they advertise as _EuConProxy._tcp")

local tcp_port = DissectorTable.get("tcp.port")
local extra_port = 0
function p.prefs_changed()
    if extra_port ~= 0 then tcp_port:remove(extra_port, p) end
    extra_port = p.prefs.extra_port
    if extra_port ~= 0 then tcp_port:add(extra_port, p) end
    tcp_port:add(DEFAULT_PORT, p)       -- in case the extra port was the default one
end

tcp_port:add(DEFAULT_PORT, p)
p:register_heuristic("tcp", heuristic)
