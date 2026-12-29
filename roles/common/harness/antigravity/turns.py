# What the user said in a conversation Antigravity saved (.jsonl, one step per line, each with
# a "step_index"). Loaded by roles/common/plugins/user-turns; h holds the shared tools.

def mine(text):
    return '"step_index"' in text[:4000]

def turns(text, h):
    out = []
    for line in h.lines_with(text, '"USER_INPUT"'):
        try:
            e = h.json.loads(line)
        except ValueError:
            continue
        if not isinstance(e, dict) or e.get("type") != "USER_INPUT":
            continue
        c = e.get("content") if isinstance(e.get("content"), str) else ""
        # what was typed is inside <USER_REQUEST>; the rest is what Antigravity adds
        m = h.re.search(r"<USER_REQUEST>\n?(.*?)\n?</USER_REQUEST>", c, h.re.S)
        t = (m.group(1) if m else c).strip()
        key = (e.get("step_index"), e.get("created_at"), t)
        if key in h.seen:
            continue
        h.seen.add(key)
        if t and not h.NOT_TYPED.match(t):
            out.append((h.parse_time(e.get("created_at")), t))
    return out
