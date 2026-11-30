// Builds site/index.html from index.template.html + parser.src.js (one self-contained file).
//   node site/build.mjs
import { readFileSync, writeFileSync } from "node:fs";
import { gzipSync } from "node:zlib";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));
const template = readFileSync(join(here, "index.template.html"), "utf8");
const parser = readFileSync(join(here, "parser.src.js"), "utf8").trim();
if (!template.includes("/*@PARSER@*/")) throw new Error("parser placeholder missing in template");

const html = template.replace("/*@PARSER@*/", () => parser);
writeFileSync(join(here, "index.html"), html);
const kb = n => (n / 1024).toFixed(1);
console.log(`✓ site/index.html — ${kb(Buffer.byteLength(html))} KB (${kb(gzipSync(html).length)} KB gzipped)`);
