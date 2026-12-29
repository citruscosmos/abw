# What the user said in a conversation OpenCode's plugin saved (.json, one document).
# Loaded by roles/common/plugins/user-turns; h holds the shared tools.

def turns(text, h):
    try:
        doc = h.json.loads(text)
    except ValueError:
        return []
    msgs = doc.get("messages") if isinstance(doc, dict) else doc
    out = []
    for m in msgs if isinstance(msgs, list) else []:
        if not isinstance(m, dict):
            continue
        info = m.get("info") if isinstance(m.get("info"), dict) else {}
        if (m.get("type") or m.get("role") or info.get("role")) != "user":
            continue
        t = (m["text"] if isinstance(m.get("text"), str) else h.text_of(m.get("parts"))).strip()
        when = m.get("time") if isinstance(m.get("time"), dict) else info.get("time")
        if t:
            out.append((h.parse_time(when.get("created")) if isinstance(when, dict) else None, t))
    return out
