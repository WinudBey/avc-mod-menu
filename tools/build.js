'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT, 'src');
const DIST_MOD_DIR = path.join(ROOT, 'dist', 'AVCModMenu');
const DIST_SCRIPTS_DIR = path.join(DIST_MOD_DIR, 'Scripts');
const MAX_LINES = 1000;

/**
 * Recursively collect files in a directory.
 * @param {string} dir - Target directory.
 * @param {string[]} [exts] - Optional extension whitelist (e.g. ['.lua', '.js']).
 * @returns {string[]} Sorted list of absolute file paths.
 */
function collectFiles(dir, exts) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...collectFiles(full, exts));
    } else if (entry.isFile()) {
      if (!exts || exts.some((ext) => entry.name.endsWith(ext))) {
        out.push(full);
      }
    }
  }
  return out.sort();
}

/**
 * Verify that no source, test, or tool file exceeds MAX_LINES lines.
 * @param {string[]} dirs - Directories to check.
 */
function checkLineLimits(dirs) {
  const violations = [];
  for (const dir of dirs) {
    for (const file of collectFiles(dir, ['.lua', '.js'])) {
      const content = fs.readFileSync(file, 'utf8');
      const lines = content.split(/\r?\n/).length;
      if (lines > MAX_LINES) {
        violations.push({ file: path.relative(ROOT, file), lines });
      }
    }
  }
  if (violations.length > 0) {
    for (const v of violations) {
      console.error(`[LINE LIMIT] ${v.file} has ${v.lines} lines (limit: ${MAX_LINES})`);
    }
    process.exit(1);
  }
  console.log(`[BUILD] Line limit check passed (<= ${MAX_LINES} lines per file).`);
}

/**
 * Strip `-- DEV_ONLY_START` ... `-- DEV_ONLY_END` blocks from Lua code.
 * Fails if markers are unbalanced or nested.
 * @param {string} source - Original Lua source.
 * @param {string} relPath - Relative file path for error reporting.
 * @returns {string} Stripped Lua source.
 */
function stripDevOnly(source, relPath) {
  const lines = source.split(/\r?\n/);
  const result = [];
  let inBlock = false;
  for (let i = 0; i < lines.length; i += 1) {
    const trimmed = lines[i].trim();
    if (trimmed === '-- DEV_ONLY_START') {
      if (inBlock) {
        throw new Error(`Nested DEV_ONLY_START in ${relPath}:${i + 1}`);
      }
      inBlock = true;
      continue;
    }
    if (trimmed === '-- DEV_ONLY_END') {
      if (!inBlock) {
        throw new Error(`Unmatched DEV_ONLY_END in ${relPath}:${i + 1}`);
      }
      inBlock = false;
      continue;
    }
    if (!inBlock) {
      result.push(lines[i]);
    }
  }
  if (inBlock) {
    throw new Error(`Unclosed DEV_ONLY_START in ${relPath}`);
  }
  return result.join('\n');
}

/**
 * Rewrite `require("pages.x")` / `require('pages.x')` into `require("page_x")`
 * so flattened scripts load cleanly inside UE4SS regardless of package.path.
 * @param {string} source - Lua source text.
 * @returns {string} Transformed Lua source.
 */
function rewriteRequires(source) {
  return source.replace(/require\(\s*["']pages\.([A-Za-z0-9_]+)["']\s*\)/g, 'require("page_$1")');
}

/**
 * Map a source Lua path relative to src/ into its flattened dist/Scripts filename.
 * @param {string} relFromSrc - Path relative to src/ using forward slashes.
 * @returns {string} Output filename inside Scripts/.
 */
function mapDistFilename(relFromSrc) {
  const normalized = relFromSrc.replace(/\\/g, '/');
  if (normalized.startsWith('pages/')) {
    const base = path.basename(normalized);
    return `page_${base}`;
  }
  return normalized.replace(/\//g, '_');
}

/**
 * Clean and recreate a directory.
 * @param {string} dir - Directory path.
 */
function cleanDir(dir) {
  if (fs.existsSync(dir)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
  fs.mkdirSync(dir, { recursive: true });
}

/**
 * Build dist/AVCModMenu from src/.
 */
function main() {
  const isRelease = process.argv.includes('--release');
  checkLineLimits([
    path.join(ROOT, 'src'),
    path.join(ROOT, 'tests'),
    path.join(ROOT, 'tools')
  ]);

  cleanDir(DIST_MOD_DIR);
  fs.mkdirSync(DIST_SCRIPTS_DIR, { recursive: true });

  const luaFiles = collectFiles(SRC_DIR, ['.lua']);
  for (const file of luaFiles) {
    const rel = path.relative(SRC_DIR, file);
    let content = fs.readFileSync(file, 'utf8');
    if (isRelease) {
      content = stripDevOnly(content, rel);
    }
    content = rewriteRequires(content);
    const outName = mapDistFilename(rel);
    const outPath = path.join(DIST_SCRIPTS_DIR, outName);
    fs.writeFileSync(outPath, content, 'utf8');
    console.log(`[BUILD ${isRelease ? 'RELEASE' : 'DEV'}] ${rel} -> Scripts/${outName}`);
  }

  fs.writeFileSync(path.join(DIST_MOD_DIR, 'enabled.txt'), '', 'utf8');
  console.log('[BUILD] Wrote dist/AVCModMenu/enabled.txt');
}

main();
