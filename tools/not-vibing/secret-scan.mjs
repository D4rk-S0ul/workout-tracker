// The secret scan the AGENTS.md never-rule names ("No signing identities, Apple credentials,
// personal data in repo ... enforced by CI secret scan + .gitignore"; review F3). Scans every
// tracked text file for credential-shaped patterns and forbids signing-artifact extensions.
// High-signal patterns on purpose: a scan that cries wolf trains people to ignore it. The
// extension list mirrors the Edit deny rules in .claude/settings.json. Patterns are written so
// this file does not match them; if you add a pattern, run the script to confirm.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { isBinary, root } from "./lib.mjs";

const PATTERNS = [
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, "private key block"],
  [/\bAKIA[0-9A-Z]{16}\b/, "AWS access key id"],
  [/\bgh[pousr]_[A-Za-z0-9]{36,}\b/, "GitHub token"],
  [/\bgithub_pat_[A-Za-z0-9_]{22,}\b/, "GitHub App token"],
  [/\bxox[baprs]-[A-Za-z0-9-]{10,}\b/, "Slack token"],
  [/\bsk_(live|test)_[A-Za-z0-9]{16,}\b/, "Stripe secret key"],
  [/\bApple (Development|Distribution|Developer ID|iPhone Distribution)\s*:/, "Apple signing identity"],
];
const SECRET_EXT = /\.(p12|p8|pfx|mobileprovision|keystore|jks|pem)$/i;

const files = (execFileSync("git", ["ls-files"], { cwd: root, encoding: "utf8" }) || "")
  .split("\n")
  .filter(Boolean);
const problems = [];
for (const path of files) {
  if (SECRET_EXT.test(path)) {
    problems.push(`${path}: signing/credential artifact extension`);
    continue;
  }
  let buf;
  try {
    buf = readFileSync(join(root, path));
  } catch {
    continue; // deleted between ls-files and read
  }
  if (isBinary(buf)) continue;
  buf
    .toString("utf8")
    .split("\n")
    .forEach((line, i) => {
      for (const [re, name] of PATTERNS) if (re.test(line)) problems.push(`${path}:${i + 1}: ${name}`);
    });
}
if (problems.length) {
  console.error(`secret scan failed:\n- ${problems.join("\n- ")}`);
  process.exit(1);
}
console.log(`secret scan passed (${files.length} tracked files)`);
