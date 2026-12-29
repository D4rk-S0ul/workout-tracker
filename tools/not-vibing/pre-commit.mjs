// Git pre-commit check, called by .githooks/pre-commit. It catches commits made by any agent
// or by hand. Every commit: no CRLF, control byte or invisible character in a staged text
// file. Commits that touch code: the fast checks from config.json. CI runs the full suite.
import { execFileSync } from "node:child_process";
import { checkBoundaries, checkText, git, isDocsOnly, loadConfig, recordCheck, run } from "./lib.mjs";

const config = loadConfig();
const staged = (git(["diff", "--cached", "--name-only", "--diff-filter=ACMR"]) || "")
  .split("\n")
  .filter(Boolean);
if (staged.length === 0) process.exit(0);

const problems = [];
const stagedBytes = new Map();
for (const path of staged) {
  const buf = execFileSync("git", ["show", `:${path}`], { maxBuffer: 64 * 1024 * 1024 });
  stagedBytes.set(path, buf);
  for (const p of [...checkText(buf, config, path), ...checkBoundaries(path, buf.toString("utf8"), config)]) {
    problems.push(`${path}: ${p}`);
  }
}

// Criteria are immutable: a result can flip pass, add findings or append to weakened, but an
// existing step's criterion/criterionWritten never changes and weakened entries are append-only.
if (stagedBytes.has("steps.json")) {
  let before = null;
  try {
    before = execFileSync("git", ["show", "HEAD:steps.json"], { maxBuffer: 64 * 1024 * 1024 }).toString("utf8");
  } catch {}
  if (before !== null) {
    let oldDoc = null;
    let newDoc = null;
    try {
      oldDoc = JSON.parse(before);
    } catch {}
    try {
      newDoc = JSON.parse(stagedBytes.get("steps.json").toString("utf8"));
    } catch (error) {
      problems.push(`steps.json: not valid JSON after edit (${error.message})`);
    }
    if (oldDoc && newDoc) {
      const oldSteps = new Map((oldDoc.steps || []).map((s) => [s.id, s]));
      const newSteps = new Map((newDoc.steps || []).map((s) => [s.id, s]));
      for (const [id, oldStep] of oldSteps) {
        const newStep = newSteps.get(id);
        if (!newStep) {
          problems.push(`steps.json: step ${id} was removed; steps are append-only.`);
          continue;
        }
        if (newStep.criterion !== oldStep.criterion) {
          problems.push(`steps.json: step ${id} criterion was edited; criteria are never edited away — append to weakened instead.`);
        }
        if (newStep.criterionWritten !== oldStep.criterionWritten) {
          problems.push(`steps.json: step ${id} criterionWritten was edited; it records when the criterion was first written.`);
        }
        const oldWeakened = Array.isArray(oldStep.weakened) ? oldStep.weakened : [];
        const newWeakened = Array.isArray(newStep.weakened) ? newStep.weakened : [];
        if (
          newWeakened.length < oldWeakened.length ||
          oldWeakened.some((entry, i) => JSON.stringify(entry) !== JSON.stringify(newWeakened[i]))
        ) {
          problems.push(`steps.json: step ${id} weakened must be append-only (existing entries unchanged, new entries appended).`);
        }
      }
    }
  }
}

if (problems.length) {
  console.error(`pre-commit: refused.\n- ${problems.join("\n- ")}`);
  process.exit(1);
}

if (isDocsOnly(staged, config)) {
  console.log("pre-commit: docs only, text check passed (CI runs everything)");
  process.exit(0);
}

// The runtime of the code-commit checks is recorded, so the audit can flag a hook that has
// grown slow enough to tempt anyone into skipping it.
const started = Date.now();
const seconds = () => Math.round((Date.now() - started) / 1000);
for (const command of config.commands?.precommit || []) {
  console.log(`pre-commit: ${command}`);
  const r = run(command, { timeoutSeconds: config.precommitTimeoutSeconds || 300 });
  if (!r.ok) {
    recordCheck("precommit", { date: new Date().toISOString(), ok: false, seconds: seconds(), failed: command });
    console.error(r.output);
    console.error(`pre-commit: refused, "${command}" failed. Fix it; never skip the hook.`);
    process.exit(1);
  }
}
recordCheck("precommit", { date: new Date().toISOString(), ok: true, seconds: seconds() });
console.log(`pre-commit: passed (${seconds()} s)`);
