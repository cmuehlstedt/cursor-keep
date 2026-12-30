import {execFileSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,readFileSync,writeFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {runtimePaths} from './runtime';

const native=import.meta.dir, metadata=JSON.parse(readFileSync(join(native,'artifacts/build.json'),'utf8'));
const runtime=runtimePaths();
const dmg=join(native,`artifacts/Cursor-Keep-${metadata.version}-${metadata.builtArchitecture}-preview.dmg`);
const temporary=mkdtempSync('/private/tmp/keep-dmg-verification-'), mount=join(temporary,'mounted');mkdirSync(mount);
function run(command:string,args:string[]){return execFileSync(command,args,{encoding:'utf8',stdio:['ignore','pipe','pipe']});}
function hash(path:string){return createHash('sha256').update(readFileSync(path)).digest('hex');}
run('/usr/bin/hdiutil',['attach','-readonly','-nobrowse','-mountpoint',mount,dmg]);
try {
  const app=join(mount,'Cursor Keep.app'), contents=join(app,'Contents');
  run('/usr/bin/codesign',['--verify','--deep','--strict',app]);
  const version=run('/usr/bin/plutil',['-extract','CFBundleShortVersionString','raw',join(contents,'Info.plist')]).trim();
  const identifier=run('/usr/bin/plutil',['-extract','CFBundleIdentifier','raw',join(contents,'Info.plist')]).trim();
  const result:Record<string,boolean>={dmgChecksum:hash(dmg)===metadata.sha256,version:version===metadata.version,bundleIdentifier:identifier===metadata.bundleIdentifier,executable:hash(join(contents,'MacOS/CursorKeep'))===hash(join(runtime.nativeApp,'Contents/MacOS/CursorKeep')),icon:hash(join(contents,'Resources/App.icns'))===hash(join(runtime.nativeApp,'Contents/Resources/App.icns'))};
  function noElectron(path:string):boolean{return readdirSync(path,{withFileTypes:true}).every(entry=>!/electron|helper\.app/i.test(entry.name)&&(!entry.isDirectory()||noElectron(join(path,entry.name))));}
  result.noElectronInNativeBundle=noElectron(app);
  const libraries=run('/usr/bin/otool',['-L',join(contents,'MacOS/CursorKeep')]).split('\n').slice(1).map(line=>line.trim().split(' ')[0]).filter(Boolean);
  result.systemLibrariesOnly=libraries.length>0&&libraries.every(path=>path.startsWith('/System/Library/')||path.startsWith('/usr/lib/'));
  const files=metadata.files as {name:string;sha256:string}[];
  result['allContainerChecksums']=files.every(file=>hash(join(native,'artifacts',file.name))===file.sha256);
  const zip=files.find(file=>file.name.endsWith('.app.zip'))!;
  const extracted=join(temporary,'extracted');mkdirSync(extracted);
  run('/usr/bin/ditto',['-x','-k',join(native,'artifacts',zip.name),extracted]);
  const zippedApp=join(extracted,'Cursor Keep.app');run('/usr/bin/codesign',['--verify','--deep','--strict',zippedApp]);
  result['zipExecutable']=hash(join(zippedApp,'Contents/MacOS/CursorKeep'))===hash(join(runtime.nativeApp,'Contents/MacOS/CursorKeep'));
  const helperFile=files.find(file=>file.name.startsWith('Cursor-Keep-Legacy-Migration-'));
  if(helperFile){
    const helperMount=join(temporary,'helper');mkdirSync(helperMount);
    run('/usr/bin/hdiutil',['verify',join(native,'artifacts',helperFile.name)]);
    run('/usr/bin/hdiutil',['attach','-readonly','-nobrowse','-mountpoint',helperMount,join(native,'artifacts',helperFile.name)]);
    try{
      const helperApp=join(helperMount,'Cursor Keep Legacy Migration.app');run('/usr/bin/codesign',['--verify','--deep','--strict',helperApp]);
      result['helperExecutable']=hash(join(helperApp,'Contents/MacOS/Electron'))===hash(join(runtime.helperApp!,'Contents/MacOS/Electron'));
      result['helperCodeResources']=hash(join(helperApp,'Contents/_CodeSignature/CodeResources'))===hash(join(runtime.helperApp!,'Contents/_CodeSignature/CodeResources'));
    }finally{run('/usr/bin/hdiutil',['detach',helperMount]);}
  }
  writeFileSync(join(native,'evidence/package-verification.json'),JSON.stringify(result,null,2));console.log(JSON.stringify(result));
  if(!Object.values(result).every(Boolean))process.exitCode=1;
}finally{run('/usr/bin/hdiutil',['detach',mount]);}
