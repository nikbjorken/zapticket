/* ZT-PARSER-BEGIN */
// JavaScript port of Sources/ZapTicketCore/CommandParser.swift.
// Kept in lockstep with the app by site/tests/parser.test.mjs (fixtures exported from Swift).
const ZTParser = (() => {
  const trimWS = s => s.replace(/^[^\S\r\n]+|[^\S\r\n]+$/g, "");        // .whitespaces
  const trimAll = s => s.replace(/^\s+|\s+$/g, "");                      // .whitespacesAndNewlines
  const isAsciiLetter = c => /^[A-Za-z]$/.test(c);
  const isAsciiDigit = c => /^[0-9]$/.test(c);

  function isIssueID(text) {
    const dash = text.lastIndexOf("-");
    if (dash < 0) return false;
    const key = text.slice(0, dash), num = text.slice(dash + 1);
    if (!key.length || !isAsciiLetter(key[0])) return false;
    if (![...key].every(c => isAsciiLetter(c) || isAsciiDigit(c) || c === "_")) return false;
    return num.length > 0 && [...num].every(isAsciiDigit);
  }

  function parse(raw, projects) {
    const text = raw.replace(/^\s+/, "");
    const trimmed = trimAll(text);
    if (!trimmed) return { type: "empty" };
    if (isIssueID(trimmed)) return { type: "openIssue", id: trimmed.toUpperCase() };
    if (trimmed.startsWith("?")) return { type: "globalSearch", query: trimWS(trimmed.slice(1)) };

    const end = text.search(/[\s?:]/);
    if (end < 0) return { type: "completingProject", prefix: text };
    const token = text.slice(0, end), rest = text.slice(end);
    const project = projects.find(p => p.shortName.toLowerCase() === token.toLowerCase());
    if (!project) return { type: "unknownProject", token, rest };

    const body = trimAll(rest);
    if (!body) return { type: "project", project };
    if (body.startsWith("?")) return { type: "projectSearch", project, query: trimAll(body.slice(1)) };

    const split = body.search(/[:\n]/);
    if (split >= 0) {
      return { type: "createIssue", project,
               summary: trimWS(body.slice(0, split)), description: trimAll(body.slice(split + 1)) };
    }
    return { type: "createIssue", project, summary: body, description: "" };
  }

  function matchProjects(typed, projects, limit = 8) {
    const q = typed.toLowerCase();
    if (!q) return [];
    const scored = [];
    for (const p of projects) {
      const s = p.shortName.toLowerCase(), n = p.name.toLowerCase();
      let score;
      if (s === q) score = 0;
      else if (s.startsWith(q)) score = 1;
      else if (n.startsWith(q)) score = 2;
      else if (n.split(/[^\p{L}\p{N}]+/u).filter(Boolean).some(w => w.startsWith(q))) score = 3;
      else if (s.includes(q)) score = 4;
      else if (n.includes(q)) score = 5;
      else continue;
      scored.push({ score, p });
    }
    scored.sort((a, b) =>
      a.score - b.score ||
      a.p.shortName.length - b.p.shortName.length ||
      (a.p.shortName < b.p.shortName ? -1 : a.p.shortName > b.p.shortName ? 1 : 0));
    return scored.slice(0, limit).map(x => x.p);
  }

  function ghostCompletion(typed, project) {
    if (!typed || !project.shortName.toLowerCase().startsWith(typed.toLowerCase())
        || project.shortName.length <= typed.length) return "";
    return project.shortName.slice(typed.length);
  }

  // "XYZ -" → "XYZ-": a "-" right after a completed project key starts an issue ID.
  function collapseIssueIDSpace(text, projects, customCommands = []) {
    const leading = text.match(/^\s*/)[0];
    const rest = text.slice(leading.length);
    const end = rest.search(/[ \t]/);
    if (end < 0) return text;
    const token = rest.slice(0, end), lower = token.toLowerCase();
    if (!projects.some(p => p.shortName.toLowerCase() === lower)) return text;
    if (customCommands.some(c => c.keyword.toLowerCase() === lower)) return text;
    const after = rest.slice(end).replace(/^[ \t]+/, "");
    if (!after.startsWith("-")) return text;
    return leading + token + after;
  }

  function youTrackQuery(project, text) {
    text = trimWS(text);
    if (!project) return text;
    if (!text) return `project: ${project.shortName} sort by: updated desc`;
    return `project: ${project.shortName} ${text}`;
  }

  return { isIssueID, parse, matchProjects, ghostCompletion, youTrackQuery, collapseIssueIDSpace };
})();
/* ZT-PARSER-END */
