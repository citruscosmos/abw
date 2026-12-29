# What the user said in a conversation Claude Code saved (.jsonl, one entry per line).
# Loaded by roles/common/plugins/user-turns; h holds the shared tools.
# A turn is an entry of type "user", or, when it was sent while the agent was at work, an
# attachment of type "queued_command" (some of these come again as a user entry a little later).
# Newer versions say who an entry is from (origin.kind); without it, the text decides.

def turns(text, h):
    # what the page of an artifact puts in front of what the user wrote there
    view = h.re.compile(r"\s*<artifact-view-context\b[^>]*>.*?</artifact-view-context>\s*", h.re.S)

    def said(e, origin, content):  # the text the user wrote, or ""
        kind = origin.get("kind") if isinstance(origin, dict) else None
        if kind not in (None, "human"):
            return ""
        t = h.text_of(content).strip()
        while view.match(t):
            t = t[view.match(t).end():]
        return "" if kind is None and h.NOT_TYPED.match(t) else t.strip()

    def entries(word):
        for line in h.lines_with(text, word):
            try:
                e = h.json.loads(line)
            except ValueError:
                continue
            if isinstance(e, dict) and not (e.get("isMeta") or e.get("isSidechain") or e.get("isCompactSummary")):
                yield e

    def new(*ids):
        ids = [i for i in ids if i]
        if any(i in h.seen for i in ids):
            return False
        h.seen.update(ids)
        return True

    queued = []
    for e in entries('"queued_command"'):
        a = e.get("attachment")
        if e.get("type") != "attachment" or not isinstance(a, dict) or a.get("type") != "queued_command":
            continue
        if a.get("isMeta") or a.get("commandMode") not in (None, "prompt"):
            continue
        t = said(e, a.get("origin"), a.get("prompt"))
        if t and new(e.get("uuid"), a.get("source_uuid")):
            queued.append((h.parse_time(e.get("timestamp")), t))
    out = []
    for e in entries('"user"'):
        if e.get("type") != "user" or not new(e.get("uuid")):
            continue
        msg = e.get("message") if isinstance(e.get("message"), dict) else {}
        t = said(e, e.get("origin"), msg.get("content"))
        if not t:
            continue
        when = h.parse_time(e.get("timestamp"))
        for q in queued:  # the same turn again, within ten minutes
            if q[1] == t and q[0] and when and 0 <= (when - q[0]).total_seconds() <= 600:
                queued.remove(q)
                break
        out.append((when, t))
    out += queued
    if queued and all(w for w, _ in out):
        out.sort(key=lambda x: x[0])
    return out
