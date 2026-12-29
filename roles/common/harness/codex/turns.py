# What the user said in a conversation Codex saved (.jsonl, one entry per line, the first one a
# "session_meta"). Loaded by roles/common/plugins/user-turns; h holds the shared tools.

def mine(text):
    return '"session_meta"' in text[:4000]

def turns(text, h):
    out = []
    for line in h.lines_with(text, '"user"'):
        try:
            e = h.json.loads(line)
        except ValueError:
            continue
        p = e.get("payload") if isinstance(e, dict) else None
        if not isinstance(p, dict) or e.get("type") != "response_item":
            continue
        if p.get("type") != "message" or p.get("role") != "user":
            continue
        if p.get("id"):
            if p["id"] in h.seen:
                continue
            h.seen.add(p["id"])
        c = p.get("content")
        t = "\n".join(x.get("text") or "" for x in c if isinstance(x, dict) and x.get("type") == "input_text") if isinstance(c, list) else ""
        t = t.strip()
        # what Codex puts in as a user entry itself: the text of AGENTS.md, and text in a tag
        # (<environment_context>, <hook_prompt ...>: what a hook said)
        if t and not h.NOT_TYPED.match(t) and not t.startswith("# AGENTS.md instructions for ") and not h.re.match(r"<[a-z_]+[ >]", t):
            out.append((h.parse_time(e.get("timestamp")), t))
    return out
