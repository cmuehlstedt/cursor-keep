import {execFileSync,spawn} from 'node:child_process';
import {readFileSync,writeFileSync,mkdirSync,mkdtempSync,existsSync,readdirSync,lstatSync,readlinkSync} from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';
import {stopChild} from './process';

// Explicitly leased runtime probe. This script never runs as part of clone creation.
const manifest=JSON.parse(readFileSync(join(import.meta.dir,'fixture-runtime.json'),'utf8'));
if(manifest.fixtureOnly!==true||!manifest.root.startsWith('/private/tmp/keep-gui-clones-'))throw Error('Untrusted fixture manifest');
function digest(path:string){const h=createHash('sha256');function visit(p:string,relative:string){const s=lstatSync(p);h.update(relative+'\0');if(s.isSymbolicLink())h.update('link:'+readlinkSync(p));else if(s.isDirectory()){for(const name of readdirSync(p).sort())visit(join(p,name),relative+'/'+name);}else h.update(readFileSync(p));h.update('\0');}visit(path,'');return h.digest('hex');}
const results=[];
for(const record of manifest.records){
 if(record.fixtureOnly!==true||!record.app.startsWith(manifest.root+'/')||record.negativeExitCode!==78||record.negativeSentinel!=='CURSOR_KEEP_FIXTURE_GUARD_REJECT')throw Error('Unproven fixture');
 if(!['native','electron'].includes(record.kind)||record.executable!==join(record.app,'Contents/MacOS',record.kind==='native'?'CursorKeep':'Electron'))throw Error('Fixture executable differs');
 const plist=join(record.app,'Contents/Info.plist');
 const pl=(key:string)=>execFileSync('/usr/bin/plutil',['-extract',key,'raw',plist],{encoding:'utf8'}).trim();
 if(pl('NativeMigrationFixtureOnly')!=='true'||pl('CFBundleIdentifier')!==record.bundleIdentifier||!record.bundleIdentifier.startsWith('com.pcbstudios.cursornotes.fixture.')||!existsSync(join(record.app,'Contents/Resources/native-migration-fixture-only')))throw Error('Fixture identity differs');
 execFileSync('/usr/bin/codesign',['--verify','--deep','--strict',record.app]);
 if(digest(record.app)!==record.fixtureBundleSHA256||digest(record.original)!==record.originalBundleSHA256)throw Error('Bundle bytes differ');
 const root=mkdtempSync('/private/tmp/keep-positive-'+record.kind+'-');
 const args=record.kind==='native'?['--fixture','--root',root,'--launch-check']:['--benchmark','--use-mock-keychain'];
 const child=spawn(record.executable,args,{env:{...process.env,CURSOR_KEEP_TEST_DIR:root},stdio:'ignore'});
 const pid=child.pid;if(!pid)throw Error('No fixture PID');
 let ready=false;
 try{
  const deadline=Date.now()+15000;
  if(record.kind==='native'){
   while(child.exitCode===null&&child.signalCode===null&&Date.now()<deadline)await Bun.sleep(20);
   ready=child.exitCode===0&&existsSync(join(root,'launch.json'))&&JSON.parse(readFileSync(join(root,'launch.json'),'utf8')).visible===true;
  }else{
   while(!existsSync(join(root,'ready'))&&child.exitCode===null&&child.signalCode===null&&Date.now()<deadline)await Bun.sleep(20);
   ready=existsSync(join(root,'ready'))&&child.exitCode===null&&child.signalCode===null;
   if(ready)process.kill(pid,0);
  }
 }finally{await stopChild(child);}
 let gone=false;try{process.kill(pid,0);}catch{gone=true;}
 const result={kind:record.kind,app:record.app,pid,root,ready,exitCode:child.exitCode,signal:child.signalCode,gone,originalUnchanged:digest(record.original)===record.originalBundleSHA256,cloneUnchanged:digest(record.app)===record.fixtureBundleSHA256};results.push(result);
 if(!ready||!gone||!result.originalUnchanged||!result.cloneUnchanged)throw Error('Positive runtime failed: '+JSON.stringify(result));
}
mkdirSync(join(import.meta.dir,'evidence'),{recursive:true});writeFileSync(join(import.meta.dir,'evidence/guard-positive.json'),JSON.stringify({fixtureOnly:true,results},null,2));console.log(JSON.stringify({fixtureOnly:true,results},null,2));
