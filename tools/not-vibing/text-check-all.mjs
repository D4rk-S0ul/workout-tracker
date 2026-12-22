// CI: the text check over every tracked file, for commits that reached the repo without the
// pre-commit hook (another machine, a web editor, a skipped hook). Boundary rules run here too
// (review F3): a forbidden import committed from a machine without hooks fails CI, not only the hook.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { checkBoundaries, checkText, git, isBinary, loadConfig, root } from "./lib.mjs";

const config = loadConfig();
const problems = [];
for (const path of (git(["ls-files"]) || "").split("\n").filter(Boolean)) {
  const buf = readFileSync(join(root, path));
  if (isBinary(buf)) continue;
  for (const p of checkText(buf, config, path)) problems.push(`${path}: ${p}`);
  for (const p of checkBoundaries(path, buf.toString("utf8"), config)) problems.push(`${path}: ${p}`);
}
if (problems.length) {
  console.error(`text check failed:\n- ${problems.join("\n- ")}`);
  process.exit(1);
}
console.log("text check passed");
