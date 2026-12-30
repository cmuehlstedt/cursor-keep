import {mkdirSync,writeFileSync,existsSync,rmSync} from 'node:fs';
import {join,resolve} from 'node:path';
import {execFileSync} from 'node:child_process';
const root=resolve(import.meta.dir,'../..'),native=join(root,'native'),version='2.0.0';
function run(command:string,args:string[]){return execFileSync(command,args,{cwd:root,encoding:'utf8',stdio:['ignore','pipe','pipe']});}
export async function buildLegacyHelper(out:string) {
  const source = join(import.meta.dir, 'node_modules/electron/dist/Electron.app');
  if (!existsSync(source)) throw Error('Install optional tools/legacy-migration dependencies first.');
  const bundle = join(out,'Cursor Keep Legacy Migration.app');
  if (existsSync(bundle)) rmSync(bundle,{recursive:true});
  run('/usr/bin/ditto',[source,bundle]);
  const app = join(bundle,'Contents/Resources/app'); mkdirSync(app,{recursive:true});
  const result = await Bun.build({entrypoints:[join(import.meta.dir,'main.ts')],target:'node',format:'cjs',external:['electron']});
  if (!result.success) throw Error(result.logs.join('\n'));
  writeFileSync(join(app,'migration.cjs'), await result.outputs[0].text());
  writeFileSync(join(app,'package.json'), JSON.stringify({name:'cursor-notes',productName:'Cursor Notes',version,main:'migration.cjs'}));
  const info = join(bundle,'Contents/Info.plist');
  for (const [key,value] of Object.entries({CFBundleDisplayName:'Cursor Keep Legacy Migration',CFBundleName:'Cursor Notes',CFBundleIdentifier:'com.pcbstudios.cursornotes.migration',CFBundleShortVersionString:version,CFBundleVersion:'20000'})) run('/usr/libexec/PlistBuddy',['-c',`Set :${key} ${value}`,info]);
  run('/usr/bin/xattr',['-cr',bundle]);
  run('/usr/bin/codesign',['--force','--deep','--sign','-',bundle]);
  run('/usr/bin/codesign',['--verify','--strict','--deep',bundle]);
  const signature = Bun.spawnSync(['/usr/bin/codesign','-d','--verbose=4',bundle]);
  const cdhash = signature.stderr.toString().match(/^CDHash=([0-9a-f]{40})$/m)?.[1];
  if (!cdhash) throw Error('Could not pin migration utility identity');
  writeFileSync(join(native,'Sources/CursorKeep/BridgeTrust.json'),JSON.stringify({cdhash}));
  return true;
}
