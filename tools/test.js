'use strict';

const fs = require('fs');
const path = require('path');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');

const ROOT = path.resolve(__dirname, '..');
const TESTS_DIR = path.join(ROOT, 'tests');
const SRC_DIR = path.join(ROOT, 'src');

/**
 * Collect all test_*.lua files from tests/.
 * @returns {string[]} Sorted list of test file paths.
 */
function collectTests() {
  if (!fs.existsSync(TESTS_DIR)) return [];
  return fs.readdirSync(TESTS_DIR)
    .filter((name) => name.startsWith('test_') && name.endsWith('.lua'))
    .sort()
    .map((name) => path.join(TESTS_DIR, name));
}

/**
 * Execute a single Lua test file in a fresh fengari Lua state.
 * @param {string} testFile - Absolute path to the test script.
 * @returns {boolean} True if all assertions passed.
 */
function runTestFile(testFile) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);

  const srcPattern = path.join(SRC_DIR, '?.lua').replace(/\\/g, '/');
  const pagesPattern = path.join(SRC_DIR, 'pages', '?.lua').replace(/\\/g, '/');
  const testsPattern = path.join(TESTS_DIR, '?.lua').replace(/\\/g, '/');

  const bootstrap = `
    package.path = "${srcPattern};${pagesPattern};${testsPattern};" .. package.path
    local T = {}
    T.passed = 0
    function T.assert_eq(actual, expected, msg)
      if actual ~= expected then
        error((msg or "assert_eq failed") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
      end
      T.passed = T.passed + 1
    end
    function T.assert_true(val, msg)
      if not val then
        error((msg or "assert_true failed") .. ": got " .. tostring(val), 2)
      end
      T.passed = T.passed + 1
    end
    function T.assert_false(val, msg)
      if val then
        error((msg or "assert_false failed") .. ": got " .. tostring(val), 2)
      end
      T.passed = T.passed + 1
    end
    function T.assert_match(str, pattern, msg)
      if type(str) ~= "string" or not string.match(str, pattern) then
        error((msg or "assert_match failed") .. ": '" .. tostring(str) .. "' does not match '" .. tostring(pattern) .. "'", 2)
      end
      T.passed = T.passed + 1
    end
    _G.T = T
  `;

  const code = bootstrap + '\n' + fs.readFileSync(testFile, 'utf8') + '\nreturn _G.T.passed\n';
  const loadStatus = lauxlib.luaL_loadstring(L, to_luastring(code));
  if (loadStatus !== lua.LUA_OK) {
    console.error(`[TEST LOAD FAIL] ${path.basename(testFile)}: ${lua.lua_tojsstring(L, -1)}`);
    return false;
  }

  const callStatus = lua.lua_pcall(L, 0, 1, 0);
  if (callStatus !== lua.LUA_OK) {
    console.error(`[TEST FAIL] ${path.basename(testFile)}: ${lua.lua_tojsstring(L, -1)}`);
    return false;
  }

  const count = lua.lua_tointeger(L, -1);
  console.log(`[TEST PASS] ${path.basename(testFile)} (${count} assertions)`);
  return true;
}

/**
 * Run all Lua unit tests.
 */
function main() {
  const tests = collectTests();
  if (tests.length === 0) {
    console.error('No test_*.lua files found in tests/');
    process.exit(1);
  }
  let allOk = true;
  for (const file of tests) {
    if (!runTestFile(file)) {
      allOk = false;
    }
  }
  if (!allOk) {
    process.exit(1);
  }
}

main();
