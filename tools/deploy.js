'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const DIST_MOD_DIR = path.join(ROOT, 'dist', 'AVCModMenu');
const UE4SS_MODS_DIR = path.resolve(ROOT, '..', 'AVDirectorLife', 'Binaries', 'Win64', 'ue4ss', 'Mods');
const TARGET_MOD_DIR = path.join(UE4SS_MODS_DIR, 'AVCModMenu');
const MODS_TXT_PATH = path.join(UE4SS_MODS_DIR, 'mods.txt');
const MOD_ENTRY = 'AVCModMenu : 1';

/**
 * Recursively copy directory contents.
 * @param {string} src - Source directory.
 * @param {string} dst - Destination directory.
 */
function copyDir(src, dst) {
  fs.mkdirSync(dst, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dst, entry.name);
    if (entry.isDirectory()) {
      copyDir(s, d);
    } else if (entry.isFile()) {
      fs.copyFileSync(s, d);
    }
  }
}

/**
 * Ensure mods.txt contains `AVCModMenu : 1` before the keybinds line without removing other entries.
 * @param {string} modsTxtPath - Path to ue4ss/Mods/mods.txt.
 */
function ensureModsTxtEntry(modsTxtPath) {
  if (!fs.existsSync(modsTxtPath)) {
    fs.writeFileSync(modsTxtPath, `${MOD_ENTRY}\n`, 'utf8');
    console.log(`[DEPLOY] Created ${modsTxtPath} with ${MOD_ENTRY}`);
    return;
  }
  const raw = fs.readFileSync(modsTxtPath, 'utf8');
  const lines = raw.split(/\r?\n/);
  const alreadyIdx = lines.findIndex((line) => /^\s*AVCModMenu\s*:/i.test(line));
  if (alreadyIdx !== -1) {
    lines[alreadyIdx] = MOD_ENTRY;
    fs.writeFileSync(modsTxtPath, lines.join('\n'), 'utf8');
    console.log(`[DEPLOY] Updated existing entry in mods.txt -> ${MOD_ENTRY}`);
    return;
  }
  const keybindsIdx = lines.findIndex((line) => /^\s*Keybinds\s*:/i.test(line));
  if (keybindsIdx !== -1) {
    lines.splice(keybindsIdx, 0, MOD_ENTRY);
  } else {
    lines.push(MOD_ENTRY);
  }
  fs.writeFileSync(modsTxtPath, lines.join('\n'), 'utf8');
  console.log(`[DEPLOY] Inserted ${MOD_ENTRY} into mods.txt`);
}

/**
 * Deploy built mod from dist/AVCModMenu to ue4ss/Mods/AVCModMenu.
 */
function main() {
  if (!fs.existsSync(DIST_MOD_DIR)) {
    console.error(`[DEPLOY] Build output missing: ${DIST_MOD_DIR}. Run npm run build first.`);
    process.exit(1);
  }
  if (!fs.existsSync(UE4SS_MODS_DIR)) {
    console.error(`[DEPLOY] UE4SS Mods directory missing: ${UE4SS_MODS_DIR}. Install UE4SS first.`);
    process.exit(1);
  }
  const preservedNames = ['glasses_config.json', 'menu_config.json'];
  const preservedFiles = {};
  for (const name of preservedNames) {
    const p = path.join(TARGET_MOD_DIR, name);
    if (fs.existsSync(p)) {
      preservedFiles[name] = fs.readFileSync(p, 'utf8');
    }
  }
  if (fs.existsSync(TARGET_MOD_DIR)) {
    fs.rmSync(TARGET_MOD_DIR, { recursive: true, force: true });
  }
  copyDir(DIST_MOD_DIR, TARGET_MOD_DIR);
  for (const name of preservedNames) {
    if (preservedFiles[name] !== undefined) {
      fs.writeFileSync(path.join(TARGET_MOD_DIR, name), preservedFiles[name], 'utf8');
      console.log(`[DEPLOY] Preserved existing ${name}`);
    }
  }
  console.log(`[DEPLOY] Copied ${DIST_MOD_DIR} -> ${TARGET_MOD_DIR}`);
  ensureModsTxtEntry(MODS_TXT_PATH);
}

main();
