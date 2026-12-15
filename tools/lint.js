'use strict';

const fs = require('fs');
const path = require('path');
const { lua, lauxlib } = require('fengari');

const ROOT = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT, 'src');

/**
 * Recursively collect all .lua files under a directory.
 * @param {string} dir - Directory path to scan.
 * @returns {string[]} List of absolute file paths.
 */
function collectLuaFiles(dir) {
  const results = [];
  if (!fs.existsSync(dir)) return results;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectLuaFiles(full));
    } else if (entry.isFile() && entry.name.endsWith('.lua')) {
      results.push(full);
    }
  }
  return results;
}

/**
 * Compile a single Lua source file using fengari's luaL_loadstring to verify syntax.
 * @param {string} filePath - Absolute path to the Lua file.
 * @returns {string|null} Error message or null on success.
 */
function lintLuaFile(filePath) {
  const code = fs.readFileSync(filePath, 'utf8');
  const L = lauxlib.luaL_newstate();
  const status = lauxlib.luaL_loadstring(L, fengariToBytes(code));
  if (status !== lua.LUA_OK) {
    const err = lua.lua_tojsstring(L, -1);
    return err || 'Unknown Lua syntax error';
  }
  return null;
}

/**
 * Convert a UTF-8 JS string to a fengari-compatible Uint8Array.
 * @param {string} str - Input string.
 * @returns {Uint8Array} Encoded bytes.
 */
function fengariToBytes(str) {
  const { to_luastring } = require('fengari');
  return to_luastring(str);
}

/**
 * Entry point for linting all Lua files in src/.
 */
function main() {
  const files = collectLuaFiles(SRC_DIR);
  if (files.length === 0) {
    console.error('No Lua files found in src/');
    process.exit(1);
  }
  let hasError = false;
  for (const file of files) {
    const rel = path.relative(ROOT, file);
    const err = lintLuaFile(file);
    if (err) {
      console.error(`[LINT FAIL] ${rel}: ${err}`);
      hasError = true;
    } else {
      console.log(`[LINT OK]   ${rel}`);
    }
  }
  if (hasError) {
    process.exit(1);
  }
}

main();
