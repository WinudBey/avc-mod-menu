'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const GAME_ROOT = path.resolve(ROOT, '..');
const WIN64_DIR = path.join(GAME_ROOT, 'AVDirectorLife', 'Binaries', 'Win64');
const UE4SS_DIR = path.join(WIN64_DIR, 'ue4ss');
const DIST_DIR = path.join(ROOT, 'dist');
const DIST_MOD_DIR = path.join(DIST_DIR, 'AVCModMenu');
const STAGE_DIR = path.join(DIST_DIR, '.stage_zip');

/**
 * Read package version from mod-src/package.json.
 * @returns {string} Package semantic version string.
 */
function readPackageVersion() {
  const pkgPath = path.join(ROOT, 'package.json');
  const pkg = JSON.parse(fs.readFileSync(pkgPath, 'utf8'));
  if (!pkg.version || typeof pkg.version !== 'string') {
    throw new Error('Missing valid version field in package.json');
  }
  return pkg.version;
}

/**
 * Collect all files recursively under a directory.
 * @param {string} dir - Directory path to scan.
 * @returns {string[]} Sorted list of absolute file paths.
 */
function collectFiles(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...collectFiles(full));
    } else if (entry.isFile()) {
      out.push(full);
    }
  }
  return out.sort();
}

/**
 * Verify that the release build and required UE4SS runtime files exist and contain no DEV_ONLY markers.
 */
function runPreflightChecks() {
  const mainLuaPath = path.join(DIST_MOD_DIR, 'Scripts', 'main.lua');
  if (!fs.existsSync(DIST_MOD_DIR) || !fs.existsSync(mainLuaPath)) {
    throw new Error(`Release build missing at ${DIST_MOD_DIR}. Run "npm run build:release" first.`);
  }

  const dwmapiPath = path.join(WIN64_DIR, 'dwmapi.dll');
  if (!fs.existsSync(dwmapiPath)) {
    throw new Error(`Required proxy DLL missing: ${dwmapiPath}`);
  }

  const ue4ssDllPath = path.join(UE4SS_DIR, 'UE4SS.dll');
  if (!fs.existsSync(ue4ssDllPath)) {
    throw new Error(`Required UE4SS binary missing: ${ue4ssDllPath}`);
  }

  const luaFiles = collectFiles(path.join(DIST_MOD_DIR, 'Scripts')).filter((f) => f.endsWith('.lua'));
  if (luaFiles.length === 0) {
    throw new Error('No .lua scripts found in dist/AVCModMenu/Scripts.');
  }

  for (const file of luaFiles) {
    const content = fs.readFileSync(file, 'utf8');
    if (content.includes('DEV_ONLY_START') || content.includes('DEV_ONLY_END')) {
      throw new Error(`DEV_ONLY marker found in ${path.relative(ROOT, file)}. Run "npm run build:release" before packaging.`);
    }
  }
}

/**
 * Recursively copy directory contents with optional relative-path filter.
 * @param {string} src - Source directory.
 * @param {string} dst - Destination directory.
 * @param {string} baseDir - Root directory used to compute relative paths for filtering.
 * @param {function(string, boolean): boolean} [shouldSkip] - Predicate receiving (relSlashPath, isDir).
 */
function copyDirFiltered(src, dst, baseDir, shouldSkip) {
  fs.mkdirSync(dst, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dst, entry.name);
    const rel = path.relative(baseDir, s).replace(/\\/g, '/');
    const isDir = entry.isDirectory();
    if (shouldSkip && shouldSkip(rel, isDir)) {
      continue;
    }
    if (isDir) {
      copyDirFiltered(s, d, baseDir, shouldSkip);
    } else if (entry.isFile()) {
      fs.copyFileSync(s, d);
    }
  }
}

/**
 * Validate staged mods.txt and UE4SS-settings.ini configuration before zipping.
 * @param {string} stageUe4ssDir - Staged ue4ss directory path.
 */
function validateStagedConfig(stageUe4ssDir) {
  const modsTxtPath = path.join(stageUe4ssDir, 'Mods', 'mods.txt');
  if (!fs.existsSync(modsTxtPath)) {
    throw new Error(`Staged mods.txt missing: ${modsTxtPath}`);
  }
  const modsTxt = fs.readFileSync(modsTxtPath, 'utf8');
  if (!/^\s*AVCModMenu\s*:\s*1\b/m.test(modsTxt)) {
    throw new Error('Staged mods.txt does not contain active "AVCModMenu : 1" entry.');
  }

  const settingsPath = path.join(stageUe4ssDir, 'UE4SS-settings.ini');
  if (!fs.existsSync(settingsPath)) {
    throw new Error(`Staged UE4SS-settings.ini missing: ${settingsPath}`);
  }
  const settings = fs.readFileSync(settingsPath, 'utf8');
  const requiredSettings = [
    /^\s*ConsoleEnabled\s*=\s*0\b/m,
    /^\s*GuiConsoleEnabled\s*=\s*0\b/m,
    /^\s*bForceGUObjectArrayForIteration\s*=\s*true\b/m
  ];
  for (const pattern of requiredSettings) {
    if (!pattern.test(settings)) {
      throw new Error(`Staged UE4SS-settings.ini missing expected setting matching ${pattern}`);
    }
  }
}

/**
 * Stage all game-root drag-and-drop files under STAGE_DIR/AVDirectorLife/Binaries/Win64.
 */
function stageFiles() {
  if (fs.existsSync(STAGE_DIR)) {
    fs.rmSync(STAGE_DIR, { recursive: true, force: true });
  }
  const stageWin64 = path.join(STAGE_DIR, 'AVDirectorLife', 'Binaries', 'Win64');
  const stageUe4ss = path.join(stageWin64, 'ue4ss');
  const stageModDir = path.join(stageUe4ss, 'Mods', 'AVCModMenu');

  fs.mkdirSync(stageWin64, { recursive: true });
  fs.copyFileSync(path.join(WIN64_DIR, 'dwmapi.dll'), path.join(stageWin64, 'dwmapi.dll'));

  // Copy UE4SS runtime while excluding logs, crash dumps, and existing game-dir AVCModMenu.
  copyDirFiltered(UE4SS_DIR, stageUe4ss, UE4SS_DIR, (rel, isDir) => {
    if (isDir && rel.toLowerCase() === 'mods/avcmodmenu') {
      return true;
    }
    if (!isDir && /\.(log|dmp)$/i.test(rel)) {
      return true;
    }
    return false;
  });

  // Copy clean release build of AVCModMenu into staged Mods folder.
  copyDirFiltered(DIST_MOD_DIR, stageModDir, DIST_MOD_DIR);
  validateStagedConfig(stageUe4ss);
}

/**
 * Create a ZIP archive from STAGE_DIR using forward-slash entry paths.
 * Uses environment variables to avoid shell quoting issues with spaces in paths.
 * @param {string} stageDir - Staged root directory.
 * @param {string} zipPath - Output ZIP file path.
 */
function createZipArchive(stageDir, zipPath) {
  if (fs.existsSync(zipPath)) {
    fs.rmSync(zipPath, { force: true });
  }

  const psScript = [
    "$ErrorActionPreference = 'Stop'",
    'Add-Type -AssemblyName System.IO.Compression',
    'Add-Type -AssemblyName System.IO.Compression.FileSystem',
    '$stage = $env:PKG_STAGE_DIR',
    '$zipPath = $env:PKG_ZIP_PATH',
    '$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)',
    'try {',
    '  $files = Get-ChildItem -Path $stage -Recurse -File | Sort-Object FullName',
    '  foreach ($f in $files) {',
    "    $rel = $f.FullName.Substring($stage.Length + 1).Replace('\\', '/')",
    '    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null',
    '  }',
    '} finally {',
    '  $zip.Dispose()',
    '}'
  ].join('; ');

  execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', psScript], {
    env: {
      ...process.env,
      PKG_STAGE_DIR: stageDir,
      PKG_ZIP_PATH: zipPath
    },
    stdio: 'inherit'
  });
}

/**
 * Package release mod and UE4SS runtime into a game-root drag-and-drop ZIP archive.
 */
function main() {
  const version = readPackageVersion();
  const zipPath = path.join(DIST_DIR, `AVCModMenu-v${version}-GameRoot.zip`);

  runPreflightChecks();
  try {
    stageFiles();
    const stagedCount = collectFiles(STAGE_DIR).length;
    createZipArchive(STAGE_DIR, zipPath);
    const zipBytes = fs.statSync(zipPath).size;
    const zipMb = (zipBytes / (1024 * 1024)).toFixed(2);
    console.log(`[PACKAGE] Created ${zipPath}`);
    console.log(`[PACKAGE] Entries: ${stagedCount} | Size: ${zipBytes} bytes (${zipMb} MB)`);
  } finally {
    if (fs.existsSync(STAGE_DIR)) {
      fs.rmSync(STAGE_DIR, { recursive: true, force: true });
    }
  }
}

main();
