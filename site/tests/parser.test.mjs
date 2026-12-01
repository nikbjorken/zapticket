// Checks the landing page's parser against fixtures exported from the Swift app.
//   node site/tests/parser.test.mjs [path/to/index.html]
// Regenerate fixtures: ZT_EXPORT_FIXTURES=1 swift test --filter exportParityFixtures
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));
const source = readFileSync(process.argv[2] ?? join(here, "..", "index.html"), "utf8");
const block = source.match(/\/\* ZT-PARSER-BEGIN \*\/([\s\S]*?)\/\* ZT-PARSER-END \*\//);
if (!block) { console.error("✗ parser block not found"); process.exit(1); }
const ZTParser = new Function(block[1] + "\nreturn ZTParser;")();

const fx = JSON.parse(readFileSync(join(here, "parser-fixtures.json"), "utf8"));
const projects = fx.projects;
const strip = c => {
  const o = { ...c };
  if (o.project && typeof o.project === "object") o.project = o.project.shortName;
  return JSON.stringify(Object.keys(o).sort().reduce((a, k) => (a[k] = o[k], a), {}));
};

let failures = 0, checks = 0;
const expectEq = (label, got, want) => {
  checks++;
  if (JSON.stringify(got) !== JSON.stringify(want)) {
    failures++;
    console.error(`✗ ${label}\n    got:  ${JSON.stringify(got)}\n    want: ${JSON.stringify(want)}`);
  }
};

for (const c of fx.cases) {
  const name = JSON.stringify(c.input);
  expectEq(`parse(${name})`, strip(ZTParser.parse(c.input, projects)), strip(c.command));
  expectEq(`isIssueID(${name})`, ZTParser.isIssueID(c.input.trim()), c.isIssueID);
  const matches = ZTParser.matchProjects(c.matchToken, projects);
  expectEq(`matchProjects(${JSON.stringify(c.matchToken)})`, matches.map(p => p.shortName), c.matches);
  expectEq(`ghost(${JSON.stringify(c.matchToken)})`, matches[0] ? ZTParser.ghostCompletion(c.matchToken, matches[0]) : "", c.ghost);
  if ("collapsed" in c) expectEq(`collapseIssueIDSpace(${name})`, ZTParser.collapseIssueIDSpace(c.input, projects), c.collapsed);
}
for (const q of fx.queries) {
  const p = q.project ? projects.find(x => x.shortName === q.project) : null;
  expectEq(`youTrackQuery(${q.project}, ${JSON.stringify(q.text)})`, ZTParser.youTrackQuery(p, q.text), q.query);
}

console.log(failures ? `✗ ${failures} of ${checks} checks failed` : `✓ ${checks} checks match the Swift app (${fx.cases.length} inputs)`);
process.exit(failures ? 1 : 0);
